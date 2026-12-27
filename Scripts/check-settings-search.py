#!/usr/bin/env python3
"""Checks that the search field of the settings window finds every row of every pane.

    python3 Scripts/check-settings-search.py

Reads the source, not the running app: the panes and the rows they show, and the names the search
knows (`keywords` and `homes` in SettingsView.swift, and the switches of FeatureCatalog). Prints
each row whose own name does not lead to its pane, and exits with 1 if there is one. Rows whose
name is put together while Perch runs are left out, and so are the headings over the rows.
"""
import pathlib
import re
import sys
import unicodedata

SOURCES = pathlib.Path(__file__).resolve().parent.parent / "Sources" / "Perch"
TEXT = r'"((?:[^"\\]|\\.)*)"'
# A row's name is its first argument, or the one called title.
ROW = re.compile(r"\b(?:(?:Toggle|Settings|Picker|Slider|Choice|Permission|Folder|ToolKey|AppList)Rows?|pick)\(\s*(?:id: \"\w+\",\s*)?(?:title:\s*)?" + TEXT + r"\s*[,)]")
TOGGLE = re.compile(r'\bFeatureToggle\("([\w.]+)"(\s*\+)?')
# Pictures of tiles and players, which have menus of their own but no rows.
PICTURE = re.compile(r"(Tile|Preview|Player|Stage|Art)$")
# Rows that say how things are for the moment, not settings.
STATES = {"Every part of Perch has a switch", "Downloading", "Speaking needs the speech model", "Grape.app is open too"}


def plain(text):
    """As localizedStandardContains compares: no case, no accents."""
    text = unicodedata.normalize("NFD", text.replace('\\"', '"').lower())
    return "".join(c for c in text if not unicodedata.combining(c))


def block(text, start):
    """The text from `start` to the brace that closes at the start of a line of the same depth."""
    indent = re.match(r"[ ]*", text[text.rfind("\n", 0, start) + 1:]).group()
    return text[start:text.index("\n" + indent + "}", start)]


def views(sources):
    """Every SwiftUI view of the app, by name."""
    found = {}
    head = re.compile(r"^(?:private |fileprivate )?struct (\w+)(?:<[^>{]*>)?: [^\n{]*\bView\b[^\n]*\{", re.M)
    for text in sources.values():
        for match in head.finditer(text):
            found[match.group(1)] = block(text, match.start())
    return found


def shown(name, all_views, seen):
    """The source of a view and of the views it is made of."""
    if name in seen or name not in all_views or name == "FeatureToggle" or PICTURE.search(name):
        return ""
    seen.add(name)
    text = all_views[name]
    return text + "".join(shown(part, all_views, seen) for part in re.findall(r"\b([A-Z]\w+)\s*[({]", text))


def cases(text, start, value):
    return dict(re.findall(r"case \.(\w+): return " + value, block(text, text.index(start)), re.S))


def catalogue(sources):
    """Each switch of the catalogue with its name and its group."""
    found = {}
    group = ""
    token = re.compile(
        r'FeatureGroup\(id: "([\w.]+)"|\bid: "([\w.]+)",\s*title: ' + TEXT + r'|\btool\("(\w+)", ' + TEXT + r'|\bnotice\("(\w+)", ' + TEXT
    )
    for text in sources.values():
        if "FeatureGroup(" not in text:
            continue
        for new, ident, title, tool, tool_title, notice, notice_title in token.findall(text):
            if new:
                group = new
            elif ident:
                found[ident] = (title, group)
            elif tool:
                found["tool." + tool] = (tool_title, group)
            else:
                found["notice." + notice] = (notice_title, group)
    return found


def main():
    sources = {path.name: path.read_text() for path in SOURCES.glob("*.swift")}
    settings = sources["SettingsView.swift"]
    titles = cases(settings, "var title: String {", TEXT)
    keywords = {pane: re.findall(TEXT, words) for pane, words in cases(settings, "var keywords: [String] {", r"\[(.*?)\]").items()}
    homes = dict(re.findall(r'"([\w.]+)": \.(\w+)', settings[settings.index("let homes: "):].split("\n    ]", 1)[0]))
    switches = catalogue(sources)
    panes = re.findall(r"case \.(\w+): (\w+)\(\)", block(settings, settings.index("private var paneBody")))
    all_views = views(sources)

    names = {pane: [titles[pane]] + keywords[pane] for pane, _ in panes}
    for ident, (title, group) in switches.items():
        names[homes.get(ident, homes.get(group, "features"))].append(title)

    problems = []
    rows = 0
    for pane, view in panes:
        text = shown(view, all_views, set())
        wanted = ROW.findall(text)
        for ident, more in TOGGLE.findall(text):
            if more:
                continue
            if ident not in switches:
                problems.append(f"{titles[pane]}: no switch is called {ident}")
                continue
            title, group = switches[ident]
            wanted.append(title)
            if homes.get(ident, homes.get(group, "features")) != pane:
                problems.append(f'{titles[pane]}: shows the switch "{title}", but `homes` does not say so ({ident})')
        for row in dict.fromkeys(wanted):
            if row in STATES or "\\(" in row:
                continue
            rows += 1
            if not any(plain(row) in plain(name) for name in names[pane]):
                problems.append(f'{titles[pane]}: the search does not find "{row}"')
    for problem in problems:
        print(problem)
    print(f"{rows} rows in {len(panes)} panes, {len(problems)} not found")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
