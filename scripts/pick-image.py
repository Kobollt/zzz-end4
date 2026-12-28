#!/usr/bin/env python3
"""Choose one local image using the user's native file-manager dialog.

A file manager's ordinary --select command only highlights a supplied file; it
cannot return a new user selection. Nautilus >= 47 exposes its own real picker
via the FileChooser implementation. Dolphin's equivalent is KDialog (the KDE
file dialog with Plasma integration, otherwise Qt's built-in dialog).
"""
import os
from pathlib import Path
import shutil
import subprocess
import sys
import uuid
from urllib.parse import unquote, urlsplit

IMAGE_EXTENSIONS = ("jpg", "jpeg", "png", "webp")
WALLPAPER_EXTENSIONS = IMAGE_EXTENSIONS + (
    "avif", "bmp", "svg", "gif", "mp4", "webm", "mkv", "avi", "mov"
)
NAUTILUS = "org.gnome.Nautilus"
PORTAL = "org.freedesktop.portal.Desktop"
DESKTOP_PATH = "/org/freedesktop/portal/desktop"
IMPLEMENTATION = "org.freedesktop.impl.portal.FileChooser"
FILE_CHOOSER = "org.freedesktop.portal.FileChooser"


class Unavailable(Exception):
    """No compatible backend was available; trying a different one is safe."""


class Cancelled(Exception):
    """The user declined selection; never open a second picker."""


class PickerError(Exception):
    """The backend failed after the request or returned an invalid selection."""


def command_value(argv):
    try:
        return subprocess.run(argv, capture_output=True, text=True, timeout=3,
                              check=True).stdout.strip()
    except (OSError, ValueError, subprocess.SubprocessError):
        return ""


def start_directory(mode, supplied=None):
    if supplied and os.path.isabs(supplied) and os.path.isdir(supplied):
        return Path(supplied)
    pictures = Path(command_value(["xdg-user-dir", "PICTURES"]) or Path.home() / "Pictures")
    candidates = []
    if mode == "avatar":
        candidates.append(pictures / "avatars")
    if mode == "wallpaper":
        candidates.extend((pictures / "Wallpapers" / "showcase", pictures / "Wallpapers"))
    candidates.extend((pictures, Path.home()))
    return next((p for p in candidates if p.is_absolute() and p.is_dir()), Path.home())


def backend_order(default=None, desktop=None, available=shutil.which):
    default = (default if default is not None else
               command_value(["xdg-mime", "query", "default", "inode/directory"])).lower()
    desktop = (desktop if desktop is not None else
               os.environ.get("XDG_CURRENT_DESKTOP", "")).lower()
    # Respect the actual preferred manager, even if running a different compositor.
    kde_first = "dolphin" in default or ("nautilus" not in default and
                                           any(x in desktop for x in ("kde", "plasma")))
    priority = ("kdialog", "nautilus") if kde_first else ("nautilus", "kdialog")
    return [backend for backend in (*priority, "zenity") if available(backend)] + ["portal"]


def local_path(value, extensions):
    if not isinstance(value, str) or not value:
        raise PickerError("Empty file selection")
    path = Path(value)
    # stdout is one path followed by a newline. Do not accept ambiguous output,
    # non-local locations, directories, or a stale/unsupported file.
    if (not path.is_absolute() or "\n" in value or "\r" in value or "\0" in value
            or path.suffix.lower().lstrip(".") not in extensions or not path.is_file()):
        raise PickerError("Selected path is not a supported local file")
    return str(path)


def selected_uri(response, results, extensions):
    if response == 1:
        raise Cancelled()
    if response != 0:
        raise PickerError("File chooser did not complete successfully")
    uris = results.get("uris", [])
    if not isinstance(uris, list) or len(uris) != 1:
        raise PickerError("Expected exactly one selected file")
    try:
        uri = urlsplit(uris[0])
        if uri.scheme != "file" or uri.netloc not in ("", "localhost") or uri.query or uri.fragment:
            raise ValueError("non-local URI")
        value = unquote(uri.path, encoding="utf-8", errors="strict")
    except (ValueError, TypeError, UnicodeError) as error:
        raise PickerError("The chooser returned a non-local or invalid URI") from error
    return local_path(value, extensions)


def gio_modules():
    try:
        from gi.repository import Gio, GLib
        return Gio, GLib
    except (ImportError, ValueError) as error:
        raise Unavailable("PyGObject is unavailable") from error


def dbus_options(GLib, directory, extensions):
    filters = [(0, "*." + ext) for ext in extensions]
    filters += [(0, "*." + ext.upper()) for ext in extensions]
    label = "Wallpapers" if extensions == WALLPAPER_EXTENSIONS else "Images"
    current_filter = (label, filters)
    return {
        "modal": GLib.Variant("b", True),
        "multiple": GLib.Variant("b", False),
        "directory": GLib.Variant("b", False),
        "current_folder": GLib.Variant("ay", list(os.fsencode(directory) + b"\0")),
        "filters": GLib.Variant("a(sa(us))", [current_filter]),
        "current_filter": GLib.Variant("(sa(us))", current_filter),
    }


def session_bus(Gio, GLib):
    try:
        return Gio.bus_get_sync(Gio.BusType.SESSION)
    except GLib.Error as error:
        raise Unavailable("No session D-Bus") from error


def native_nautilus(directory, title, extensions):
    Gio, GLib = gio_modules()
    bus = session_bus(Gio, GLib)
    flags = Gio.DBusCallFlags.NONE
    # Probe its private implementation interface before opening anything.
    # Older Nautilus builds may exist without the chooser implementation.
    try:
        xml = bus.call_sync(NAUTILUS, DESKTOP_PATH,
                            "org.freedesktop.DBus.Introspectable", "Introspect",
                            None, GLib.VariantType.new("(s)"), flags,
                            8000, None).unpack()[0]
    except GLib.Error as error:
        raise Unavailable("Nautilus file chooser is not available") from error
    if IMPLEMENTATION not in xml:
        raise Unavailable("Nautilus does not expose a file chooser")
    sender = bus.get_unique_name().lstrip(":").replace(".", "_")
    handle = f"{DESKTOP_PATH}/request/{sender}/zzz_{uuid.uuid4().hex}"
    opts = dbus_options(GLib, directory, extensions)
    try:
        response, results = bus.call_sync(
            NAUTILUS, DESKTOP_PATH, IMPLEMENTATION, "OpenFile",
            GLib.Variant("(osssa{sv})", (handle, "org.quickshell", "", title, opts)),
            GLib.VariantType.new("(ua{sv})"), flags, 2147483647, None).unpack()
    except GLib.Error as error:
        remote = Gio.DBusError.get_remote_error(error)
        if remote in ("org.freedesktop.DBus.Error.ServiceUnknown",
                       "org.freedesktop.DBus.Error.UnknownMethod",
                       "org.freedesktop.DBus.Error.UnknownObject",
                       "org.freedesktop.DBus.Error.UnknownInterface"):
            raise Unavailable("Nautilus file chooser is not supported") from error
        raise PickerError("Nautilus chooser failed") from error
    return selected_uri(response, results, extensions)


def native_command(backend, directory, title, extensions):
    patterns = " ".join("*." + ext for ext in (*extensions, *(x.upper() for x in extensions)))
    label = "Wallpapers" if extensions == WALLPAPER_EXTENSIONS else "Images"
    start = str(directory) + os.sep
    if backend == "kdialog":
        # With KDE platform integration this is KFileWidget/KIO, the same
        # browsing stack as Dolphin. Otherwise KDialog uses its Qt dialog.
        argv = ["kdialog", "--getopenfilename", start, f"{label} ({patterns})",
                "--title", title]
    else:
        argv = ["zenity", "--file-selection", f"--filename={start}",
                f"--file-filter={label} | {patterns}", f"--title={title}"]
    try:
        result = subprocess.run(argv, capture_output=True, text=True, check=False)
    except OSError as error:
        raise Unavailable(f"{backend} is unavailable") from error
    except UnicodeError as error:
        raise PickerError("The chooser returned an invalid filename") from error
    if result.returncode == 1:
        raise Cancelled()
    if result.returncode != 0:
        raise PickerError(f"{backend} failed")
    return local_path(result.stdout.removesuffix("\n"), extensions)


def public_portal(directory, title, extensions):
    """Last resort: regular XDG portal; honor whichever backend the user configured."""
    Gio, GLib = gio_modules()
    bus = session_bus(Gio, GLib)
    flags = Gio.DBusCallFlags.NONE
    opts = dbus_options(GLib, directory, extensions)
    token = "zzz_" + uuid.uuid4().hex
    opts["handle_token"] = GLib.Variant("s", token)
    loop = GLib.MainLoop()
    selected_handle = None
    outcome = None

    def responded(_bus, _sender, path, _interface, _member, parameters):
        nonlocal outcome
        if path == selected_handle:
            outcome = parameters.unpack()
            loop.quit()

    def owner_changed(_bus, _sender, _path, _interface, _member, parameters):
        nonlocal outcome
        _name, _old, new = parameters.unpack()
        if selected_handle and not new:
            outcome = (2, {})
            loop.quit()

    # Subscribe before calling OpenFile so an immediate response is not lost.
    subscription = bus.signal_subscribe(
        PORTAL, "org.freedesktop.portal.Request", "Response", None, None,
        Gio.DBusSignalFlags.NONE, responded)
    owner_subscription = bus.signal_subscribe(
        "org.freedesktop.DBus", "org.freedesktop.DBus", "NameOwnerChanged",
        "/org/freedesktop/DBus", PORTAL, Gio.DBusSignalFlags.NONE, owner_changed)
    try:
        try:
            selected_handle = bus.call_sync(
                PORTAL, DESKTOP_PATH, FILE_CHOOSER, "OpenFile",
                GLib.Variant("(ssa{sv})", ("", title, opts)),
                GLib.VariantType.new("(o)"), flags, 12000, None).unpack()[0]
        except GLib.Error as error:
            raise Unavailable("Public file chooser portal is unavailable") from error
        loop.run()
        return selected_uri(*outcome, extensions)
    finally:
        bus.signal_unsubscribe(subscription)
        bus.signal_unsubscribe(owner_subscription)


def choose(mode, supplied=None):
    extensions = WALLPAPER_EXTENSIONS if mode == "wallpaper" else IMAGE_EXTENSIONS
    title = {"avatar": "Choose avatar", "wall": "Choose image",
             "wallpaper": "Choose wallpaper", "banner": "Choose banner image"}[mode]
    directory = start_directory(mode, supplied)
    for backend in backend_order():
        try:
            if backend == "nautilus":
                return native_nautilus(directory, title, extensions)
            if backend == "portal":
                return public_portal(directory, title, extensions)
            return native_command(backend, directory, title, extensions)
        except Unavailable:
            # Only retry if the backend could not offer a picker. Never retry
            # after an explicit cancellation or an invalid selection.
            continue
    raise Unavailable("No compatible image picker installed")


def main(argv):
    if not argv or argv[0] not in ("avatar", "wall", "wallpaper", "banner"):
        print("Usage: pick-image.sh {avatar|wall|wallpaper|banner} [directory]", file=sys.stderr)
        return 2
    try:
        path = choose(argv[0], argv[1] if len(argv) > 1 else None)
        print(path)
        return 0
    except Cancelled:
        return 1
    except Unavailable as error:
        print(error, file=sys.stderr)
        return 127
    except PickerError as error:
        print(error, file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
