#!/usr/bin/env python3
"""Map GNOME Shell theme foreground colours to one colour.

Only the `color:` property is touched (never `background-color`,
`border-color`, ...). Accent / warning / error colours are left alone so
semantic colours keep working.

Usage: patch_shell_theme.py <gnome-shell.css> [#RRGGBB]
"""
import re
import sys

PATH = sys.argv[1]
COLOR = sys.argv[2] if len(sys.argv) > 2 else "#8F73BB"
CR, CG, CB = (int(COLOR[i:i + 2], 16) for i in (1, 3, 5))

# Literal foreground colours used by the Nebula-Glass shell theme.
# Dark-on-light text (#2e2e33 checked toggles, #0A0E16 login button) is
# intentionally absent: it sits on a light surface and needs the contrast.
LITERALS = {
    "#ffffff", "#fafafb", "#f4f7fb", "#b2b2b4", "#9b9b9d",
    "#dedee4", "#a7b7c4", "#f2f2f2", "#e8e8e8", "#cccccc",
    "#c1c1ce", "#b3b3b3", "#afafb1", "#a8a8aa", "#a5a5b7",
    "#6e7a8a", "white",
}

# Text-colour expressions that wrap one of the light foregrounds.
EXPRESSION_HEXES = ("#ffffff", "#fafafb")


def convert(value: str) -> str:
    suffix = ""
    core = value.strip()
    if core.endswith("!important"):
        core = core[:-len("!important")].strip()
        suffix = " !important"

    low = core.lower()
    if low in LITERALS:
        return COLOR + suffix

    if low.startswith("rgba(255, 255, 255,"):
        rest = core[core.index(",", core.index(",", core.index(",") + 1) + 1) + 1:]
        return f"rgba({CR}, {CG}, {CB},{rest}{suffix}"
    if low.startswith("rgba(250, 250, 251,"):
        rest = core[core.index(",", core.index(",", core.index(",") + 1) + 1) + 1:]
        return f"rgba({CR}, {CG}, {CB},{rest}{suffix}"

    for old in EXPRESSION_HEXES:
        for fn in ("st-transparentize", "st-lighten", "st-darken"):
            prefix = f"{fn}({old},"
            if low.startswith(prefix):
                return f"{fn}({COLOR}," + core[len(prefix):] + suffix

    return value


def main() -> int:
    with open(PATH, encoding="utf-8") as fh:
        lines = fh.readlines()

    changed = 0
    out = []
    for line in lines:
        match = re.match(r"^(\s*color:\s*)([^;]+)(;.*)$", line)
        if match:
            old = match.group(2)
            new = convert(old)
            if new != old:
                changed += 1
                # Splice only the value so the rest of the line (including the
                # newline) is preserved verbatim.
                line = line[:match.start(2)] + new + line[match.end(2):]
        out.append(line)

    if changed:
        with open(PATH, "w", encoding="utf-8") as fh:
            fh.writelines(out)
    print(f"[font-color] shell theme: {changed} colour value(s) -> {COLOR}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
