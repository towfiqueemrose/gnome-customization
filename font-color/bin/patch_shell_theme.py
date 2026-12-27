#!/usr/bin/env python3
"""Map GNOME Shell / extension foreground colours to one colour, drop text shadows.

Only `color:` and `text-shadow:` properties are touched (never
`background-color`, `border-color`, ...). Every white, black or grey foreground
literal is remapped -- including `!important` rules in Blur My Shell and
`rgba(...)` / `st-darken(...)` expressions. Chromatic semantic colours (error
red, success green, warning amber, accent purple) are left alone.

Usage: patch_shell_theme.py <stylesheet.css> [#87b9fb]
"""
import re
import sys

PATH = sys.argv[1]
COLOR = sys.argv[2] if len(sys.argv) > 2 else "#87b9fb"
CR, CG, CB = (int(COLOR[i:i + 2], 16) for i in (1, 3, 5))

NAMED = {"white", "black", "-st-accent-fg-color", "-st-accent-color"}
RGB_RE = re.compile(
    r"^rgba?\(\s*(\d{1,3})\s*,\s*(\d{1,3})\s*,\s*(\d{1,3})\s*(,.*)?\)$",
    re.IGNORECASE,
)
HEX_RE = re.compile(r"^#([0-9a-f]{3}|[0-9a-f]{6})$", re.IGNORECASE)
FUNC_RE = re.compile(r"^(st-[a-z]+)\((.*)\)$", re.IGNORECASE)
ACHROMATIC_TOLERANCE = 32


def is_achromatic(rgb) -> bool:
    return max(rgb) - min(rgb) <= ACHROMATIC_TOLERANCE


def convert_core(core: str) -> str:
    low = core.lower()
    if low in NAMED:
        return COLOR

    hex_match = HEX_RE.match(core)
    if hex_match:
        digits = hex_match.group(1)
        if len(digits) == 3:
            rgb = tuple(int(c * 2, 16) for c in digits)
        else:
            rgb = tuple(int(digits[i:i + 2], 16) for i in (0, 2, 4))
        if is_achromatic(rgb):
            return COLOR
        return core

    rgb_match = RGB_RE.match(core)
    if rgb_match:
        rgb = tuple(int(rgb_match.group(i)) for i in (1, 2, 3))
        if is_achromatic(rgb):
            rest = rgb_match.group(4) or ""
            if rest:
                return f"rgba({CR}, {CG}, {CB}{rest})"
            return COLOR
        return core

    func_match = FUNC_RE.match(core)
    if func_match:
        fn, args = func_match.groups()
        # Split only top-level commas so nested st-*() calls work.
        parts = []
        depth = 0
        start = 0
        for i, ch in enumerate(args):
            if ch == "(":
                depth += 1
            elif ch == ")":
                depth -= 1
            elif ch == "," and depth == 0:
                parts.append(args[start:i])
                start = i + 1
        parts.append(args[start:])
        if parts:
            new_first = convert_core(parts[0].strip())
            if new_first != parts[0].strip():
                parts[0] = new_first
                return f"{fn}({', '.join(parts)})"
    return core


def convert(value: str) -> str:
    suffix = ""
    core = value.strip()
    if core.lower().endswith("!important"):
        core = core[:-len("!important")].strip()
        suffix = " !important"
    new = convert_core(core)
    return (new + suffix) if new != core else value


def main() -> int:
    with open(PATH, encoding="utf-8") as fh:
        lines = fh.readlines()

    changed = 0
    shadows = 0
    out = []
    for line in lines:
        match = re.match(r"^(\s*color:\s*)([^;]+)(;.*)$", line)
        if match:
            old = match.group(2)
            new = convert(old)
            if new != old:
                changed += 1
                line = line[:match.start(2)] + new + line[match.end(2):]
        shadow = re.match(r"^(\s*text-shadow:\s*)([^;]+)(;.*)$", line)
        if shadow and shadow.group(2).strip().lower() != "none":
            shadows += 1
            line = shadow.group(1) + "none" + shadow.group(3)
        out.append(line)

    if changed or shadows:
        with open(PATH, "w", encoding="utf-8") as fh:
            fh.writelines(out)
    print(f"[font-color] {PATH}: {changed} foreground(s) -> {COLOR}, {shadows} text-shadow(s) removed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
