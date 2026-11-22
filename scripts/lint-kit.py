#!/usr/bin/env python3
"""Keep popout bodies on the kit.

A popout body may be assembled only from the shared parts and the named
instruments, and may state no size, dim, spacing or height of its own:
those come from Theme. This reads every `Popout { }` block in the root
QML files, and the body files that sit inside popouts, and reports what
breaks either rule. Exit status 1 when anything does.

    scripts/lint-kit.py            # from the repo root
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent

KIT = {
    "Popout", "KeyValueRow", "PopReading", "PopLevel", "PopItem", "PopSwitch",
    "PopAction", "Segmented", "Drawer", "Divider", "SectionLabel", "PopText",
}
# atoms that go in a part's slots, and the flow types that hold parts
ATOMS = {"LucideIcon", "RingIcon", "Badge", "StateDot", "Repeater", "Loader", "Row"}
# drawn things with a body of their own; each is one file, built from tokens
INSTRUMENTS = {
    "Calendar", "ThreatRibbon", "StormMap", "VoiceNow", "VoiceMark", "ReaderPanel", "VoicePicker",
    "NetGraph", "TempGraph", "PresenceGraph", "BatteryGraph", "TorSpark",
}
ALLOWED = KIT | ATOMS | INSTRUMENTS

# files that are a popout's body without being inside a `Popout { }` block
BODY_FILES = ["ReaderPanel.qml", "VoicePicker.qml", "VoiceNow.qml"]

TYPE = re.compile(r"^\s*(?:\w+:\s*)?([A-Z]\w*)\s*\{")
NUMBER = re.compile(r"(?<![\w.])(size|dim|spacing|height|font\.pixelSize)\s*:\s*-?\d")
RAW_ALPHA = re.compile(r"Qt\.alpha\(")


def popout_blocks(lines):
    i = 0
    while i < len(lines):
        if re.match(r"\s*Popout \{", lines[i]):
            depth, j = 0, i
            while True:
                depth += lines[j].count("{") - lines[j].count("}")
                j += 1
                if depth <= 0:
                    break
            yield i, j
            i = j
        else:
            i += 1


def check(path, lines, start, end, types=True):
    for n in range(start, end):
        line = lines[n].split("//")[0]
        where = f"{path.name}:{n + 1}"
        m = TYPE.match(line)
        if types and m and m.group(1) not in ALLOWED:
            yield f"{where}: {m.group(1)} is not a kit part or a named instrument"
        if NUMBER.search(line):
            yield f"{where}: a number where a Theme token belongs: {line.strip()}"
        if RAW_ALPHA.search(line):
            yield f"{where}: a one-off alpha; use a Theme color: {line.strip()}"


def main():
    problems = []
    for path in sorted(ROOT.glob("*.qml")):
        if path.name == "Popout.qml":
            continue
        lines = path.read_text().split("\n")
        for start, end in popout_blocks(lines):
            problems += check(path, lines, start, end)
    for name in BODY_FILES:
        path = ROOT / name
        lines = path.read_text().split("\n")
        problems += check(path, lines, 0, len(lines), types=False)
    for p in problems:
        print(p)
    print(f"{len(problems)} problem{'s' if len(problems) != 1 else ''}" if problems else "kit lint: clean")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
