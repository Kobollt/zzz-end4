#!/usr/bin/env python3
"""Apply the shared Lock Screen clock plate to the existing stock Hyprlock.

This never alters the user's hyprlock.conf. A recognizable shipped Clock/Date
pair is replaced only in a private, temporary sibling config for one launch;
custom configurations keep their existing behavior. The actual provider and
its authentication remain Hyprlock, not this presentation helper.
"""
from __future__ import annotations

import argparse
import datetime as dt
import html
import locale
import os
from pathlib import Path
import re
import shlex
import stat
import subprocess
import sys
import tempfile

SCRIPT = Path(__file__).resolve()
STOCK = SCRIPT.parent.parent / "dotfiles/.config/hypr/hyprlock.in"
LANGUAGE = re.compile(r"(?:C|[A-Za-z]{2,3}(?:[_-][A-Za-z]{2,4})?(?:\.[A-Za-z0-9_-]+)?(?:@[A-Za-z0-9_-]+)?)\Z")
MARKER = re.compile(r"(?ms)^[ \t]*label\s*\{\s*# (Clock|Date)\s*\n.*?^[ \t]*\}[ \t]*(?:\n|$)")


def clean_language(value: str) -> str:
    return value if LANGUAGE.fullmatch(value) else "C"


def config_home() -> Path:
    config = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
    return config if config.is_absolute() else Path.home() / ".config"


def normalized(block: str) -> str:
    return "\n".join(line.strip() for line in block.splitlines() if line.strip()).replace("$TIME12", "$TIME")


def formats(value: str) -> tuple[str, bool]:
    # Qt has an internal CLDR locale database; stock Hyprlock commands use
    # the system's installed libc locales. Graceful English/system fallback
    # if this UI locale isn't installed, no locale generation or global change.
    language = clean_language(value).replace("-", "_")
    candidates = [language] if language == "C" else [language + ".UTF-8", language]
    for candidate in candidates + ["", "C"]:
        try:
            locale.setlocale(locale.LC_TIME, candidate)
            break
        except locale.Error:
            continue
    us = language == "C" or language.lower().startswith("en_us")
    return language, us


def dynamic_text(kind: str, language: str, now: dt.datetime | None = None) -> str:
    _, us = formats(language)
    now = now or dt.datetime.now()
    if kind == "month":
        return html.escape(now.strftime("%B %Y").upper())
    if kind == "date":
        value = f"{now.strftime('%B')} {now.day}" if us else f"{now.day} {now.strftime('%B')}"
        return html.escape(value)
    if kind == "sticker-date":
        value = f"{now.strftime('%a')}, {now.strftime('%B')} {now.day}" if us else f"{now.strftime('%a')}, {now.day} {now.strftime('%B')}"
        return html.escape(value.upper())
    if kind == "weekday":
        return html.escape(now.strftime("%A").upper())
    if kind == "sun-moon":
        return "☀" if 6 <= now.hour < 18 else "☾"
    if kind == "week":
        # Sunday for US, Monday for the common ISO-week locales. This is a
        # stock text approximation of Qt's seven rounded calendar tiles.
        offset = (now.weekday() + 1) % 7 if us else now.weekday()
        first = now.date() - dt.timedelta(days=offset)
        weekdays, dates = [], []
        for i in range(7):
            day = first + dt.timedelta(days=i)
            current = day == now.date()
            fg = "#191a19" if current else "#b9e7ae" if day.weekday() >= 5 else "#f4f1e9"
            bg = ' background="#b9e7ae"' if current else ""
            def cell(text: str) -> str:
                return f'<span foreground="{fg}"{bg}>{html.escape(text.center(5))}</span>'
            weekdays.append(cell(day.strftime("%a").upper()[:3]))
            dates.append(cell(day.strftime("%d")))
        return "<b>" + "".join(weekdays) + "\n" + "".join(dates) + "</b>"
    raise ValueError("unsupported clock text")


def command(kind: str, language: str) -> str:
    # Shell syntax is generated from fixed arguments only. Hyprlang expands
    # '#' and '$' even in config values; fall back rather than emit such a path.
    if any(c in str(SCRIPT) for c in "\r\n\x00#${}"):
        raise ValueError("unsupported helper path")
    return "cmd[update:60000] " + shlex.join(["python3", str(SCRIPT), "--text", kind, "--language", clean_language(language)])


def shape(w: int, h: int, x: int, y: int, radius: int, color: str, *, z: int = 1,
          rotate: int = 0, border: int = 0, border_color: str = "191a19FF") -> str:
    return f'''shape {{
    monitor =
    size = {w}, {h}
    color = rgba({color})
    rounding = {radius}
    border_size = {border}
    border_color = rgba({border_color})
    position = {x}, {y}
    halign = center
    valign = top
    rotate = {rotate}
    zindex = {z}
}}
'''


def label(text: str, size: int, x: int, y: int, color: str = "f4f1e9FF", *,
          family: str = "$font_family_clock", rotate: int = 0) -> str:
    return f'''label {{
    monitor =
    text = {text}
    color = rgba({color})
    font_size = {size}
    font_family = {family}
    position = {x}, {y}
    halign = center
    valign = top
    rotate = {rotate}
    text_align = center
    zindex = 3
}}
'''


def clock_plate(style: int, language: str, time_token: str) -> str:
    if style not in (0, 1, 2) or time_token not in ("$TIME", "$TIME12"):
        raise ValueError("invalid clock plate")
    time = "<b>" + time_token + "</b>"
    if style == 0:  # Week
        return ("# ZZZ shared clock plate: Week\n" + shape(540, 116, 0, -6, 24, "191a19FF", border=1, border_color="424442FF") +
                label("<i>" + time + "</i>", 32, -166, -21) +
                label(command("month", language), 14, -166, -79, "b9e7aeFF") +
                label(command("week", language), 11, 98, -32, family="Monospace"))
    if style == 1:  # Stickers
        return ("# ZZZ shared clock plate: Stickers\n" + shape(308, 107, -5, -20, 22, "b9e7aeFF", rotate=-3, border=5) +
                shape(274, 40, 4, -105, 10, "191a19FF", z=2) +
                label("<i>" + time + "</i>", 42, -4, -26, "191a19FF", rotate=-3) +
                label(command("sticker-date", language), 15, 4, -113))
    # Time of day
    return ("# ZZZ shared clock plate: Time of day\n" + shape(444, 96, 6, -22, 48, "191a19FF", border=4, border_color="080908FF") +
            shape(106, 106, -175, -17, 53, "101110FF", z=2) +
            shape(94, 94, -175, -23, 47, "b9e7aeFF", z=2, border=3, border_color="43483fFF") +
            label(command("sun-moon", language), 43, -175, -38, "191a19FF", family="Sans") +
            label(time, 28, -16, -41) +
            label(command("weekday", language), 12, 144, -39, "b9e7aeFF") +
            label(command("date", language), 16, 144, -67))


def derive(text: str, style: int, language: str, stock: str | None = None) -> str | None:
    # Only replace an unambiguous exact shipped pair. A user's custom clock,
    # custom marker, additional clock block, or modified position stays intact.
    stock = STOCK.read_text() if stock is None else stock
    found = list(MARKER.finditer(text))
    reference = {m.group(1): normalized(m.group()) for m in MARKER.finditer(stock)}
    if len(found) != 2 or [m.group(1) for m in found] != ["Clock", "Date"] or len(reference) != 2:
        return None
    if any(normalized(m.group()) != reference[m.group(1)] for m in found):
        return None
    time_token = "$TIME12" if "$TIME12" in found[0].group() else "$TIME"
    new_plate = clock_plate(style, language, time_token)
    # Keep every other line byte-for-byte, including auth/user/includes and
    # custom non-clock widgets. Keep the temporary file in the same directory
    # because relative `source` directives are resolved there.
    return text[:found[0].start()] + new_plate + text[found[0].end():found[1].start()] + text[found[1].end():]


def read_owned(path: Path) -> str:
    if path.is_symlink():
        raise ValueError("symlinked custom config")
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_CLOEXEC | os.O_NONBLOCK)
    with os.fdopen(fd, "rb") as stream:
        info = os.fstat(stream.fileno())
        if not stat.S_ISREG(info.st_mode) or info.st_uid != os.getuid() or info.st_size > 256 * 1024:
            raise ValueError("custom config")
        data = stream.read(256 * 1024 + 1)
    if len(data) > 256 * 1024:
        raise ValueError("oversize config")
    return data.decode("utf-8")


def provider_running() -> bool:
    try:
        return subprocess.run(["pidof", "hyprlock"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0
    except OSError:
        return False


def launch(style: int, language: str) -> int:
    # Same existing provider selection and duplicate lock guard. Never
    # invoke or prepare a competing provider, authentication or power action.
    if provider_running():
        return 0
    path = config_home() / "hypr/hyprlock.conf"
    temporary: Path | None = None
    try:
        try:
            output = derive(read_owned(path), style, language)
            if output is not None:
                parent = path.parent.stat()
                if path.parent.is_symlink() or parent.st_uid != os.getuid() or parent.st_mode & 0o022:
                    raise ValueError("unsafe config directory")
                fd, name = tempfile.mkstemp(prefix=".zzz-clock-", suffix=".conf", dir=path.parent)
                temporary = Path(name)
                with os.fdopen(fd, "w", encoding="utf-8") as stream:
                    stream.write(output)
        except (OSError, UnicodeError, ValueError):
            # Never prevent a secure lock because appearance generation was
            # unavailable. Use the existing stock Hyprlock configuration.
            if temporary is not None:
                temporary.unlink(missing_ok=True)
                temporary = None
        args = ["hyprlock"] + (["--config", str(temporary)] if temporary is not None else [])
        status = subprocess.run(args).returncode
        # If a stock build lacks an appearance feature, still attempt the
        # unchanged configured provider once. Never start a second locker.
        if temporary is not None and status != 0 and not provider_running():
            return subprocess.run(["hyprlock"]).returncode
        return status
    finally:
        if temporary is not None:
            temporary.unlink(missing_ok=True)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--launch", action="store_true", help="launch the selected existing Hyprlock provider")
    mode.add_argument("--text", choices=("week", "month", "date", "sticker-date", "weekday", "sun-moon"), help="render a fixed date/weekday label only")
    mode.add_argument("--preview-config", type=Path, help="print a derived configuration without launching anything")
    parser.add_argument("--style", type=int, choices=(0, 1, 2), default=2)
    parser.add_argument("--language", default="C")
    args = parser.parse_args()
    if args.text:
        print(dynamic_text(args.text, args.language))
        return 0
    if args.preview_config:
        result = derive(read_owned(args.preview_config), args.style, args.language)
        if result is None:
            print("Custom clock config preserved", file=sys.stderr)
            return 1
        print(result, end="")
        return 0
    return launch(args.style, args.language)


if __name__ == "__main__":
    sys.exit(main())
