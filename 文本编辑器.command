#!/bin/zsh
set -eu
cd "${0:A:h}"
export PATH="$HOME/.devenv/bin:$PATH"
engine="${GODOT:-$(command -v godot || true)}"
if [[ -z "$engine" ]]; then
  engine="/Applications/Godot.app/Contents/MacOS/Godot"
fi
if [[ ! -x "$engine" ]]; then
  echo "找不到 Godot 4.7。请在 GODOT 环境变量中指定可执行文件。"
  exit 1
fi
if [[ ! -f .godot/global_script_class_cache.cfg ]]; then
  "$engine" --headless --path . --import
fi
exec "$engine" --path . --script res://tools/text_editor/main.gd "$@"
