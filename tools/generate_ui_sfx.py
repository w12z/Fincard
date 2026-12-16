"""Render the original Fincard sound bank offline. No samples or dependencies."""
from __future__ import annotations

import argparse
import math
from pathlib import Path
import random
import struct
import wave

RATE = 44100
OUT = Path(__file__).resolve().parents[1] / "assets" / "audio" / "sfx"
D = 293.6648  # D4. Link notes in the game use the same major pentatonic scale.


class Sound:
    """A stereo layer mixer with short resonances, filtered noise and early reflections."""

    def __init__(self, duration, seed):
        self.length = round(duration * RATE)
        self.left = [0.0] * self.length
        self.right = [0.0] * self.length
        self.rng = random.Random(seed)

    def add(self, offset, signal, pan=0):
        start = round(offset * RATE)
        left, right = math.sqrt(1 - pan), math.sqrt(1 + pan)
        for i, value in enumerate(signal, start):
            if i >= self.length:
                break
            self.left[i] += value * left
            self.right[i] += value * right

    def ring(self, start, hz, level, decay, pan=0, attack=.001, bend=0, glide=.025):
        # Exponential pitch fall for a felt hammer, stamp or resonating wood surface.
        length = min(round(7 * decay * RATE), self.length - round(start * RATE))
        def signal():
            for i in range(length):
                t = i / RATE
                phase = hz * t + bend * glide * (1 - math.exp(-t / glide))
                yield level * math.sin(math.tau * phase) * math.exp(-t / decay) * min(1, t / attack)
        self.add(start, signal(), pan)

    def brush(self, start, duration, level, lo, hi, pan=0, attack=.12, rough=.26):
        # Band-limited friction, with irregular grains as paper fibres pass the edge.
        slow = 1 - math.exp(-math.tau * lo / RATE)
        fast = 1 - math.exp(-math.tau * hi / RATE)
        def signal():
            low = high = texture = 0.0
            count = round(duration * RATE)
            for i in range(count):
                x = i / count
                value = self.rng.uniform(-1, 1)
                high += fast * (value - high)
                low += slow * (value - low)
                texture += .023 * (self.rng.uniform(-1, 1) - texture)
                env = min(x / attack, (1 - x) / (1 - attack))
                yield (high - low) * env**1.5 * level * max(.12, 1 + rough * 14 * texture)
        self.add(start, signal(), pan)

    def wood(self, t, pitch, gain, pan=0):
        for ratio, amp, decay in [(1, .8, .032), (1.6, .37, .019), (2.74, .25, .013), (5.4, .1, .009)]:
            self.ring(t, pitch * ratio, gain * amp, decay, pan, .0006, pitch * .27, .004)
        self.brush(t, .032, .7 * gain, 580, 5900, pan, .06)

    def key(self, t, hz, gain, decay, pan=0, bright=.35):
        # A damped tine, struck against a small hollow wooden resonator.
        self.ring(t, hz, gain, decay, pan, .002, 6, .014)
        self.ring(t, hz * 2.004, .42 * gain, decay * .53, pan, .001)
        self.ring(t, hz * 3.012, .16 * gain, decay * .46, pan, .002)
        self.ring(t, hz * 4.07, gain * bright, decay * .26, pan)
        self.ring(t, hz * 6.2, gain * bright * .55, .012, pan)
        self.brush(t, .026, .37 * gain, 1700, 7200, pan, .05)

    def coin(self, t, hz, amount, pan):
        for ratio, amp, decay in [(1, 1, .08), (1.492, .7, .043), (2.23, .32, .038), (3.71, .2, .018)]:
            self.ring(t, hz * ratio, amount * amp, decay, pan, .0006)
        self.brush(t, .021, .94 * amount, 1800, 9500, pan, .04)

    def stamp(self, strength=1):
        self.wood(.002, 176, strength, -.08)
        self.ring(.005, 82, strength * .8, .062, 0, .003, 63, .013)
        self.wood(.018, 410, strength * .30, .14)
        self.brush(.009, .068, .48 * strength, 780, 5800, .11, .09)

    def save(self, name, ceiling, room):
        # Discrete reflections only. No feedback loop, no reverb buildup across plays.
        reflections = [(.009, .36), (.016, .32), (.027, .24), (.041, .22),
                       (.056, .16), (.081, .13), (.101, .09), (.127, .07)]
        l, r = self.left[:], self.right[:]
        for index, (delay, amp) in enumerate(reflections):
            src, dest = (l, self.right) if index % 2 else (r, self.left)
            shift = int(delay * RATE)
            for j in range(self.length - shift):
                dest[j + shift] += room * amp * src[j]
        # Tame the very shortest transients, retaining headroom for simultaneous cards.
        for channel in [self.left, self.right]:
            bias = 0.0
            for i, v in enumerate(channel):
                bias += .0019 * (v - bias)
                fade = min(1, i / (.001 * RATE), (self.length - i - 1) / (.012 * RATE))
                channel[i] = math.tanh((v - bias) * .94) * fade
        peak = max(max(map(abs, ch)) for ch in (self.left, self.right))
        scale = 32767 * 10 ** (ceiling / 20) / peak
        data = [round(v * scale) for pair in zip(self.left, self.right) for v in pair]
        with wave.open(str(OUT / name), "wb") as f:
            f.setparams((2, 2, RATE, 0, "NONE", "not compressed"))
            f.writeframes(struct.pack(f"<{len(data)}h", *data))
        print(f"{name:24} {self.length/RATE:4.2f}s  {ceiling:3} dBFS")


def paper(s, kind):
    if kind == "card_deal":
        for i in range(3):
            t = i * .056
            s.brush(t, .142, .8, 670, 5600, -.22 + i * .22, .36, .55)
            s.wood(t + .033, 415 + i * 24, .13)
    elif kind == "card_play":
        s.brush(0, .19, 1, 530, 6800, -.16, .29, .55)
        s.brush(.027, .202, .9, 110, 1650, .19, .47)
        s.brush(.009, .06, .43, 1200, 7800, -.22, .19)
    elif kind == "card_replay":
        s.brush(0, .21, 1.1, 300, 6300, .23, .61)
        s.brush(.045, .185, .84, 180, 2200, -.2, .43)
        s.key(.025, D, .23, .048, .2)
        s.key(.095, D * 1.5, .23, .056, -.2)
    else:  # closing a folder
        s.brush(0, .177, 1, 155, 4300, -.12, .42, .49)
        s.wood(.132, 122, .64)
        s.brush(.129, .095, .56, 80, 2100, .14)
        s.wood(.172, 235, .2, .21)


def accent(s, kind):
    s.stamp(.79)
    s.ring(.003, D / 4, 1.05, .124, 0, .004, 78, .021)
    s.ring(.005, D / 2, .66, .133, 0, .003, 15, .017)
    s.brush(.001, .214, .57, 90, 2800, 0, .07)
    if kind == "chain_hit":
        s.key(.009, D, .58, .077, -.18)
        s.key(.024, D * 1.5, .34, .069, .19)
        return
    # A brief, common resolution. Each route has its own acoustic signature.
    s.key(.004, D * 2, .37, .118, -.12)
    s.key(.016, D * 3, .22, .12, .22)
    if kind == "chain_launch":
        # Broad, slightly detuned brass fifth, with the air of a port whistle.
        for pitch, pan in [(D / 2, -.27), (D * .751, .27)]:
            for harmonic, amp in enumerate([.51, .34, .22, .13, .07, .05], 1):
                s.ring(.022, pitch * harmonic, amp, .196, pan, .066, -9 * harmonic, .031)
        s.brush(.006, .58, .56, 110, 2100, .14, .21)
        s.coin(.092, D * 4, .15, -.28)
        s.ring(.114, D * .75, .39, .26, -.12, .068, -8, .035)
        s.ring(.134, D * 1.5, .31, .20, .34, .075, -16, .035)
    elif kind == "chain_payday":
        # Rolled, hand-struck major sixth with a light wooden bounce.
        for i, ratio in enumerate((1, 1.26, 1.5, 2, 2.52, 3)):
            t = .009 + i * .047
            s.key(t, D * ratio, .65 - i * .031, .148, -.45 + i * .17, .15)
            s.wood(t, D * ratio / 2, .28)
        s.brush(.08, .28, .2, 3000, 9000, -.31, .45)
    elif kind == "chain_clearing":
        # Telegraph escapement and a cascade of struck brass.
        for i, ratio in enumerate((3, 4, 5, 6, 8)):
            t = [.014, .052, .093, .16, .247][i]
            pan = -.48 + .24 * i
            s.wood(t, 629, .36, pan)
            s.coin(t, D * ratio, .34 - i * .019, pan)
        s.key(.136, D * 1.26, .38, .15, .17)
        s.ring(.19, D * 4, .30, .204, -.22)
        s.ring(.191, D * 4.014, .21, .12, .28)
    else:
        s.key(.046, D * 2.52, .41, .135, .34)
        s.key(.098, D * 3, .32, .132, -.34)
        s.coin(.034, D * 4, .16, -.18)


def render(name, duration, ceiling, room, seed):
    s = Sound(duration, seed)
    if name in ("card_play", "card_deal", "card_replay", "turn_settle"):
        paper(s, name)
    elif name == "card_land":
        s.stamp(.7)
    elif name == "chain_tick":
        s.wood(.001, 213, .37, -.08)
        s.key(.003, D, .89, .075, .11, .46)
        s.coin(.003, D * 4, .11, -.23)
    elif name == "chain_lift":
        s.brush(0, .343, .61, 150, 1900, -.2, .89)
        s.brush(.066, .278, .27, 1200, 5300, .27, .86)
        for ratio, pan in [(1, -.35), (1.5, .35)]:
            s.add(0, (.077 * (i / 15000) ** 2 * math.sin(math.tau * D * ratio *
                      (i / RATE + 1.47 * (i / RATE)**2)) for i in range(15000)), pan)
    elif name.startswith("chain_"):
        accent(s, name)
    elif name == "effect_arrive":
        s.wood(.003, 490, .4)
        s.key(.003, D * 2, .38, .033, .06, .12)
    elif name == "ui_click":
        s.wood(.001, 361, .51, -.07)
        s.wood(.015, 578, .24, .07)
    elif name == "payout":
        s.key(.002, D * 2, .45, .042, -.11)
        s.coin(.012, D * 3, .3, .12)
        s.coin(.055, D * 4, .18, .23)
    else:
        notes = {
            "reward_gain": [1.5, 2, 2.52],
            "event_alert": [1, 1.5],
            "victory": [1, 1.26, 1.5, 2, 3],
            "defeat": [1, .89, .75, .5],
        }[name]
        s.wood(.002, 220, .5)
        for i, ratio in enumerate(notes):
            t = i * (.076 if name == "reward_gain" else .144)
            s.key(t, D * ratio, .65, .13 if "event" in name else .18, (-1)**i * .19, .2)
            s.ring(t, D * ratio / 2, .38, .17, 0, .01)
        if name in ("victory", "reward_gain"):
            s.coin(t + .018, D * 4, .14, .24)
    s.save(name + ".wav", ceiling, room)


# Seconds, peak dBFS and room send. Peaks leave space for six concurrent voices.
BANK = {
    "ui_click": (.09, -18, .09), "card_play": (.26, -14, .09),
    "card_deal": (.27, -16, .08), "card_land": (.18, -14, .18),
    "card_replay": (.28, -15, .22), "effect_arrive": (.20, -20, .26),
    "chain_tick": (.31, -14, .36), "chain_lift": (.35, -19, .37),
    "chain_hit": (.43, -11, .34), "chain_burst": (.72, -9, .51),
    "chain_launch": (.90, -9, .53), "chain_payday": (.84, -9, .51),
    "chain_clearing": (.83, -9, .54), "payout": (.32, -18, .32),
    "turn_settle": (.27, -15, .12), "reward_gain": (.68, -14, .39),
    "event_alert": (.60, -16, .27), "victory": (1.18, -12, .54),
    "defeat": (1.05, -15, .41),
}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--only", nargs="+", choices=[name + ".wav" for name in BANK])
    args = parser.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    for name, settings in BANK.items():
        if not args.only or name + ".wav" in args.only:
            render(name, *settings, seed=sum(map(ord, name)))


if __name__ == "__main__":
    main()
