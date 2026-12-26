#!/usr/bin/env python3
"""Map GNOME Shell theme foreground colours to one colour.

Only the `color:` property is touched (never `background-color`,
`border-color`, ...). Accent / warning / error backgrounds are left alone,
but white, black and dark-grey foreground literals (including
`-st-accent-fg-color`) are all remapped so no white/black text remains.

Usage: patch_shell_theme.py <gnome-shell.css> [#aa79f7]
"""
import re
import sys

PATH = sys.argv[1]
COLOR = sys.argv[2] if len(sys.argv) > 2 else "#aa79f7"
CR, CG, CB = (int(COLOR[i:i + 2], 16) for i in (1, 3, 5))

# Literal foreground colours used by the shell theme (light and dark).
LITERALS = {
    # Light / white foregrounds
    "#ffffff", "#fafafb", "#f4f7fb", "#b2b2b4", "#9b9b9d",
    "#dedee4", "#a7b7c4", "#f2f2f2", "#e8e8e8", "#cccccc",
    "#c1c1ce", "#b3b3b3", "#afafb1", "#a8a8aa", "#a5a5b7",
    "#6e7a8a", "white",
    # Black / dark foregrounds (checked toggles, login button, etc.)
    "#000000", "#000", "#0a0e16", "#2e2e33", "#222226",
    "#141414", "#1a1a1a", "#111111", "#333333", "black",
}

# Text-colour expressions that wrap a foreground literal.
EXPRESSION_HEXES = (
    "#ffffff", "#fafafb", "#000000", "#0a0e16", "#2e2e33",
    "-st-accent-fg-color",
)

# rgba(r, g, b, ...) foreground values that map to our colour, keeping alpha.
RGBA_PREFIXES = (
    "rgba(255, 255, 255,",
    "rgba(250, 250, 251,",
    "rgba(0, 0, 0,",
)


def convert(value: str) -> str:
    suffix = ""
    core = value.strip()
    if core.endswith("!important"):
        core = core[:-len("!important")].strip()
        suffix = " !important"

    low = core.lower()
    if low in LITERALS:
        return COLOR + suffix

    for prefix in RGBA_PREFIXES:
        if low.startswith(prefix):
            # everything from the alpha value onwards, including the closing ')'
            rest = core[core.index(",", core.index(",", core.index(",") + 1) + 1) + 1:]
            return f"rgba({CR}, {CG}, {CB},{rest}{suffix}"

    for old in EXPRESSION_HEXES:
        for fn in ("st-transparentize", "st-lighten", "st-darken"):
            prefix = f"{fn}({old},"
            if low.startswith(prefix):
                return f"{fn}({COLOR}," + core[len(prefix):] + suffix

    if low == "-st-accent-fg-color":
        return COLOR + suffix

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
