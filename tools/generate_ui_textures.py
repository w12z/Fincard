"""Generate archival UI textures through the configured packyimage provider.

Reads the provider settings (base URL + key) from the local OpenCode config and
never prints credentials or signed URLs. Output lands in assets/ui/.
"""

import argparse
import base64
from io import BytesIO
import json
import os
from pathlib import Path
import re
import sys
import time
import urllib.error
import urllib.request

ROOT = Path(__file__).resolve().parents[1]
TOOLS_DIR = Path(__file__).resolve().parent
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))
from compress_images import save_compressed_webp

OUTPUT = ROOT / "assets" / "ui"
CONFIG = Path.home() / ".config" / "opencode" / "opencode.jsonc"
PROVIDER = "packyimage"
MODELS = ["gpt-image-2.6-flare", "gpt-image-2.6-sunburst"]

STYLE = (
    " Style: late-19th-century fiscal ledger and engraved banknote materiality, aged cotton paper"
    " and matte vellum, subtle engraving dots and paper fibre grain, warm flat lighting, strictly"
    " top-down flat scan, perfectly squared composition. Absolutely no text, no letters, no numerals,"
    " no stamp wording, no watermark, no people, no hands."
)

# name -> (prompt, request size, target size, post-process)
TEXTURES = {
    "paper": (
        "A full-bleed sheet of aged cotton ledger paper covering the entire frame edge to edge, warm"
        " parchment beige, very subtle fibre grain, a few faint foxing specks, soft even tone with no"
        " vignette, no sheet edges, no border, no frame, no fold creases, no shadow, no background"
        " visible anywhere, the surface completely blank." + STYLE,
        "1024x1024", (1280, 1280), "plain",
    ),
    "paper_panel": (
        "A full-bleed aged ledger sheet covering the entire frame edge to edge, warm parchment beige,"
        " a thin engraved double-line ink border inset from the edge with very small restrained corner"
        " marks, faint foxing, no vignette, no shadow, no background visible, the centre completely"
        " blank and clean." + STYLE,
        "1024x1024", (1280, 1280), "plain",
    ),
    "desk": (
        "A full-bleed dark walnut desk surface covering the entire frame edge to edge, deep brown,"
        " very fine low-contrast straight wood grain, matte, evenly lit with no vignette, no plank"
        " seams, no frame, no objects, nothing on it at all." + STYLE,
        "1024x1024", (1280, 1280), "plain",
    ),
    "card_stock": (
        "A blank vintage banknote-style card face in portrait orientation filling the whole frame,"
        " aged cream paper, a very thin engraved ink border line close to all four edges, no corner"
        " ornaments, a large completely blank clean centre." + STYLE,
        "1024x1536", (512, 768), "plain",
    ),
    "seal": (
        "One round dark crimson wax seal seen from directly above, dried glossy wax with a slightly"
        " irregular raised rim and an embossed concentric ring, the centre smooth and blank with no"
        " symbol, isolated on a plain flat pure white background." + STYLE,
        "1024x1024", (256, 256), "key_white",
    ),
    "brass": (
        "A brushed brass plate filling the whole frame, warm oxidised gold, fine horizontal brushing,"
        " darker patina near the edges, no border, no rivets, the surface completely blank." + STYLE,
        "1024x1024", (256, 256), "plain",
    ),
}


def load_settings():
    """Return every credential that could serve the image endpoint."""
    raw = CONFIG.read_text(encoding="utf-8")
    raw = re.sub(r"/\*.*?\*/", "", raw, flags=re.S)
    raw = re.sub(r"(?m)^\s*//.*$", "", raw)
    raw = re.sub(r"(?m)\s+//.*$", "", raw)
    config = json.loads(raw)
    providers = config.get("providers") or config.get("provider") or {}
    candidates = []
    # The image models are declared on packyimage, but the gateway may only
    # accept the sibling key, so both are offered and the first that
    # authenticates is kept.
    for name in (PROVIDER, "packyapi"):
        provider = providers.get(name)
        if not provider:
            continue
        settings = provider.get("settings", {})
        if settings.get("baseURL") and settings.get("apiKey"):
            candidates.append((name, settings["baseURL"].rstrip("/"), settings["apiKey"]))
    if not candidates:
        raise RuntimeError("no packy provider credentials found in the OpenCode config")
    return candidates


def post_process(image, size, mode):
    from PIL import Image, ImageOps

    fitted = ImageOps.fit(image.convert("RGB"), size, Image.Resampling.LANCZOS)
    if mode == "key_white":
        rgba = fitted.convert("RGBA")
        pixels = rgba.load()
        for y in range(rgba.size[1]):
            for x in range(rgba.size[0]):
                r, g, b, _ = pixels[x, y]
                if r > 232 and g > 232 and b > 232:
                    pixels[x, y] = (r, g, b, 0)
        return rgba
    return fitted


def request_image(prompt, request_size, credentials, provider):
    """Try each model and credential; 401/503 mean "not usable", not "failed"."""
    if provider == "glm":
        key = os.environ.get("ZHIPU_API_KEY")
        if not key:
            raise RuntimeError("ZHIPU_API_KEY is not set")
        attempts = [("zhipu", "https://open.bigmodel.cn/api/paas/v4", key, "glm-image", "1280x1280")]
    else:
        attempts = [(name, base, key, model, request_size) for model in MODELS for name, base, key in credentials]
    last = "no attempt"
    for name, base_url, key, model, size in attempts:
        payload = json.dumps({"model": model, "prompt": prompt, "size": size, "n": 1}).encode()
        request = urllib.request.Request(base_url + "/images/generations", data=payload, headers={
            "Authorization": "Bearer " + key, "Content-Type": "application/json",
        })
        for attempt in range(4):
            try:
                with urllib.request.urlopen(request, timeout=300) as response:
                    return json.load(response), name, model
            except urllib.error.HTTPError as error:
                body = error.read()
                if error.code == 401:
                    last = f"{name}: HTTP 401"
                    break
                if error.code == 503:
                    last = f"{model} via {name}: HTTP 503"
                    break
                if error.code == 429 and attempt < 3:
                    time.sleep(20 * (attempt + 1))
                    continue
                detail = ""
                try:
                    detail = str(json.loads(body).get("error", {}).get("message", ""))[:160]
                except (ValueError, AttributeError):
                    detail = ""
                raise RuntimeError(f"HTTP {error.code} {detail}") from None
            except (TimeoutError, urllib.error.URLError):
                raise RuntimeError("request failed; not retried to avoid duplicate charges") from None
    raise RuntimeError(f"no model/credential served the request ({last})")


def generate(name, credentials, overwrite, provider):
    prompt, request_size, target_size, mode = TEXTURES[name]
    target = OUTPUT / f"{name}.webp"
    if target.exists() and not overwrite:
        print(f"{name}: exists, skipped", flush=True)
        return name, None
    result, used, model = request_image(prompt, request_size, credentials, provider)
    entry = result["data"][0]
    if entry.get("b64_json"):
        image_data = base64.b64decode(entry["b64_json"])
    elif entry.get("url", "").startswith("https://"):
        with urllib.request.urlopen(entry["url"], timeout=120) as response:
            image_data = response.read()
    else:
        raise RuntimeError(f"{name}: response contained no image payload")
    from PIL import Image

    with Image.open(BytesIO(image_data)) as image:
        save_compressed_webp(post_process(image, target_size, mode), target)
    return name, {"model": model, "provider": used, "prompt": prompt, "size": list(target_size)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--overwrite", action="store_true")
    parser.add_argument("--only", nargs="*")
    parser.add_argument("--provider", choices=["packy", "glm"], default="packy",
                        help="packy = configured gpt-image models, glm = project ZHIPU key")
    args = parser.parse_args()
    credentials = load_settings() if args.provider == "packy" else []
    from PIL import Image  # Resolve the dependency before paid requests.

    names = list(TEXTURES)
    if args.only:
        unknown = set(args.only) - set(names)
        if unknown:
            parser.error("Unknown textures: " + ", ".join(sorted(unknown)))
        names = [name for name in names if name in args.only]
    manifest_path = OUTPUT / "manifest.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8")) if manifest_path.exists() else {}
    failed = False
    for name in names:
        try:
            _, entry = generate(name, credentials, args.overwrite, args.provider)
            if entry:
                manifest[name] = entry
                temporary = manifest_path.with_suffix(".json.part")
                temporary.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
                temporary.replace(manifest_path)
                print(f"{name}: generated", flush=True)
        except Exception as error:
            failed = True
            print(str(error) if isinstance(error, RuntimeError) else f"{name}: {type(error).__name__}", flush=True)
    if failed:
        raise SystemExit(1)
    print(f"UI textures ready: {len(names)}", flush=True)


if __name__ == "__main__":
    main()
