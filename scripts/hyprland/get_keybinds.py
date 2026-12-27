#!/usr/bin/env -S python3 -B
import argparse
import re
import os
import json
from typing import Optional

from pathlib import Path
from edit_keybind import DEFAULT, binding_span, custom_fields

HIDE_MARKERS = ["[hidden]", "# [hidden]"]

parser = argparse.ArgumentParser(description='Hyprland Lua keybind reader')
parser.add_argument('--path', type=str, default="$HOME/.config/hypr/hyprland/keybinds.lua")


content_lines = []
reading_line = 0


class KeyBinding(dict):
    def __init__(self, mods, key, dispatcher, params, comment):
        self["mods"]       = mods
        self["key"]        = key
        self["dispatcher"] = dispatcher
        self["params"]     = params
        self["comment"]    = comment


class Section(dict):
    def __init__(self, children, keybinds, name):
        self["children"] = children
        self["keybinds"] = keybinds
        self["name"]     = name


def read_content(path: str) -> str:
    expanded = os.path.expanduser(os.path.expandvars(path))
    if not os.access(expanded, os.R_OK):
        return "error"
    with open(expanded, "r") as f:
        return f.read()


def parse_key_string(key_str: str):
    """Parse 'SUPER + SHIFT + Q' into (['SUPER', 'SHIFT'], 'Q')"""
    known_mods = {"SUPER", "SHIFT", "CTRL", "ALT", "META", "SUPER_L", "SUPER_R"}
    parts = [p.strip() for p in key_str.split("+")]
    mods, key = [], ""
    for p in parts:
        if p.upper() in known_mods:
            mods.append(p)
        else:
            key = p
    return mods, key

def autogenerate_comment(dispatcher: str, params: str = "") -> str:
    d = dispatcher.lower()
    if "exec_cmd" in d or "exec" in d:
        for command, label in [
            ("wpctl set-volume @DEFAULT_AUDIO_SINK@ 2%+", "Volume up"),
            ("wpctl set-volume @DEFAULT_AUDIO_SINK@ 2%-", "Volume down"),
            ("wpctl set-mute @DEFAULT_SINK@ toggle", "Toggle mute"),
            ("playerctl play-pause", "Play / pause"),
            ("playerctl previous", "Previous track"),
            ("playerctl next", "Next track"),
            ("wlogout -p layer-shell", "Session menu"),
            ("killall ags agsv1", "Restart shell"),
        ]:
            if command in params:
                return label
        if any(x in params for x in ["qsIsAlive", "qsIpcCall", "qsScripts", "hyprScripts", "grimhyprctl", "mediaNextCommand", ".."]):
            return ""
        return "Execute: {}".format(params[:60] + "..." if len(params) > 60 else params)

def is_hidden(line: str) -> bool:
    for marker in HIDE_MARKERS:
        if marker in line:
            return True
    return False


def parse_lua_bind(line: str, override_comment: str = "") -> Optional[KeyBinding]:
    """
    Handles:
      hl.bind("SUPER + Q", hl.dsp.window.close(), {description = "Close"})
      hl.bind("SUPER + Q", function() ... end, {description = "..."})
    """
    if is_hidden(line):
        return None

    m = re.match(r'\s*hl\.bind\s*\(\s*"([^"]+)"\s*,\s*(.*)', line, re.DOTALL)
    if not m:
        return None

    key_str = m.group(1).strip()
    rest    = m.group(2)

    # Extract description from options table
    desc_match = re.search(r'description\s*=\s*("(?:[^"\\]|\\.)*")', rest)
    comment = override_comment
    if desc_match and not comment:
        try:
            comment = json.loads(desc_match[1])
        except ValueError:
            comment = desc_match[1][1:-1]

    if is_hidden(rest) or is_hidden(comment):
        return None

    # Extract dispatcher name
    disp_match = re.match(r'(hl\.dsp\.[a-zA-Z_.]+)', rest)
    if disp_match:
        dispatcher = disp_match.group(1)
        # Extract params inside dispatcher call parens
        params_match = re.search(r'hl\.dsp\.[a-zA-Z_.]+\(([^)]*)\)', rest)
        params = params_match.group(1).strip() if params_match else ""
    elif rest.strip().startswith("function"):
        dispatcher = "function"
        params     = ""
    else:
        dispatcher = rest.split(",")[0].strip()
        params     = ""

    if not comment:
        comment = autogenerate_comment(dispatcher, params)

    if not comment:
        if dispatcher == "hl.dsp.global":
            action = params.strip('"').removeprefix("quickshell:")
            comment = re.sub(r"(?<=[a-z])(?=[A-Z])", " ", action).capitalize()
        elif dispatcher.startswith("hl.dsp."):
            action = dispatcher.removeprefix("hl.dsp.").replace(".", " ").replace("_", " ")
            detail = re.search(r'(direction|workspace|mode)\s*=\s*"([^"]+)"', params)
            if detail:
                value = detail[2]
                if detail[1] == "direction":
                    value = {"l": "left", "r": "right", "u": "up", "d": "down"}.get(value, value)
                action += " · " + value
            comment = action.capitalize()
        else:
            script = re.search(r'/apps/([\w-]+)\.lua', rest)
            comment = "Launch " + script[1].capitalize() if script else "Lua action"

    mods, key = parse_key_string(key_str)
    return KeyBinding(mods, key, dispatcher, params, comment)


def paren_delta(line):
    code = re.sub(r""""(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|--.*""", "", line)
    return code.count("(") - code.count(")")


def get_binds_recursive(current_content: Section, scope: int) -> Section:
    global content_lines, reading_line

    category = current_content["name"]
    while reading_line < len(content_lines):
        line = content_lines[reading_line]
        heading = re.match(r'^--\s+#+\s*!?\s*([A-Za-z].*)$', line)
        if heading:
            category = heading[1].strip()
            category = {"Switching": "Workspaces", "Workspace": "Workspaces"}.get(category, category)
        elif line.strip() == "-- Media & System":
            category = "Media"
        elif line.strip() == "-- Fallback/Session":
            category = "System"

        # ── Section headings ──────────────────────────────────────────
        # --##! Title  (scope 2)
        # --###! Title (scope 3)
        heading_match = re.match(r'^(-+#+)!\s*(.*)', line)
        if heading_match:
            heading_scope = heading_match.group(1).count("#")
            section_name  = heading_match.group(2).strip()
            if heading_scope <= scope:
                reading_line -= 1
                return current_content
            reading_line += 1
            current_content["children"].append(
                get_binds_recursive(Section([], [], section_name), heading_scope)
            )
            reading_line += 1
            continue

        # ── Special comment bind: --#/# hl.bind(...) ─────────────────
        # Used for loop-generated binds that need a custom label
        # e.g.: --#/# bind = SUPER + ←/↑/→/↓,, -- Focus in direction
        comment_bind_match = re.match(r'^--#/#\s*(.*)', line)
        if comment_bind_match:
            rest = comment_bind_match.group(1).strip()
            # It might be a descriptive comment like "bind = SUPER + ←, -- Focus left"
            # Extract the comment after "--"
            comment_part = ""
            if " -- " in rest:
                comment_part = rest.split(" -- ", 1)[1].strip()
                if is_hidden(comment_part):
                    reading_line += 1
                    continue
            # Try to parse as hl.bind if it starts with hl.bind
            if rest.startswith("hl.bind"):
                kb = parse_lua_bind(rest, override_comment=comment_part)
                if kb:
                    current_content["keybinds"].append(kb)
            elif comment_part:
                # It's a descriptive placeholder like "bind = SUPER + ←/→ -- Focus in direction"
                # Extract key hint from before " -- "
                key_hint = rest.split(" -- ")[0].strip()
                # Build a synthetic KeyBinding for display
                kb = KeyBinding([], key_hint, "comment", "", comment_part)
                current_content["keybinds"].append(kb)
            reading_line += 1
            continue

        # ── Normal hl.bind(...) ───────────────────────────────────────
        if re.match(r'\s*hl\.bind\s*\(', line):
            # Handle multiline binds by collecting until closing paren+bracket
            full_line = line
            depth = paren_delta(full_line)
            lookahead = reading_line + 1
            while depth > 0 and lookahead < len(content_lines):
                next_line = content_lines[lookahead]
                full_line += " " + next_line.strip()
                depth += paren_delta(next_line)
                lookahead += 1

            # Check trailing comment for hidden marker
            # e.g. ) -- # [hidden]
            if is_hidden(full_line):
                reading_line = lookahead
                continue

            kb = parse_lua_bind(full_line)
            if kb:
                kb["category"] = "Custom" if current_content["name"] else category or "Shell"
                kb["line"] = reading_line
                span = binding_span(content_lines, reading_line)
                if span:
                    kb["deleteRevision"] = span[1]
                marker = DEFAULT.match(content_lines[reading_line - 1]) if reading_line else None
                if marker:
                    kb["defaultChord"] = marker[1]
                kb["chord"] = re.match(r'\s*hl\.bind\s*\(\s*"([^"]+)"', line).group(1)
                current_content["keybinds"].append(kb)
            reading_line = lookahead
            continue

        reading_line += 1

    return current_content


def parse_keys(path: str) -> Section:
    global content_lines, reading_line
    raw = read_content(path)
    if raw == "error":
        return Section([], [], "error")
    content_lines = raw.splitlines()
    reading_line  = 0
    section = get_binds_recursive(Section([], [], ""), 0)
    if Path(path).parent.name == "custom":
        def enrich(node):
            for bind in node["keybinds"]:
                bind["category"] = "Custom"
                if "line" in bind:
                    bind.update(custom_fields(Path(path), content_lines[bind["line"]]))
            for child in node["children"]:
                enrich(child)
        enrich(section)
    return section


if __name__ == "__main__":
    args = parser.parse_args()
    result = parse_keys(args.path)
    print(json.dumps(result))