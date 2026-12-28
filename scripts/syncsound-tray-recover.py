#!/usr/bin/env python3
"""Repair the existing Linux SyncSound SNI after a shell/watcher restart.

The installed app can outlive the watcher without re-registering. Never launch
an app, call menu/playback methods, or register unrelated status-notifier items.
"""

import json
import re
import subprocess
import time

DBUS = "org.freedesktop.DBus"
DBUS_PATH = "/org/freedesktop/DBus"
APP = "app.syncsound"
ITEM_PATH = "/StatusNotifierItem"
ITEM_IFACE = "org.kde.StatusNotifierItem"
ITEM_ID = "com.syncsound.SyncSound"
WATCHER = "org.kde.StatusNotifierWatcher"
WATCHER_PATH = "/StatusNotifierWatcher"
REGISTERED = "RegisteredStatusNotifierItems"
DONE, RETRY = True, False


class BusError(Exception):
    pass


class Bus:
    def _run(self, *args):
        try:
            output = subprocess.run(
                ["busctl", "--user", "--json=short", "--timeout=1s", *args],
                check=True, capture_output=True, text=True, timeout=2,
            ).stdout
            return json.loads(output)["data"] if output.strip() else None
        except (OSError, ValueError, KeyError, subprocess.SubprocessError) as exc:
            raise BusError from exc

    def call(self, service, path, interface, method, *args):
        return self._run("call", service, path, interface, method, *args)

    def get(self, service, path, interface, prop):
        return self._run("get-property", service, path, interface, prop)


def _pid(bus, service):
    return bus.call(DBUS, DBUS_PATH, DBUS, "GetConnectionUnixProcessID", "s", service)[0]


def _owner(bus, service):
    return bus.call(DBUS, DBUS_PATH, DBUS, "GetNameOwner", "s", service)[0]


def _registered(bus):
    return set(bus.get(WATCHER, WATCHER_PATH, WATCHER, REGISTERED))


def _already_registered(items, service, owner):
    # The watcher accepts a well-known name or the unique sender's object path.
    return any(s in items for s in (service, owner, service + ITEM_PATH, owner + ITEM_PATH))


def recover_once(bus):
    try:
        pid = _pid(bus, APP)
    except BusError:
        return DONE  # The app is not running. No background polling.
    if not isinstance(pid, int) or pid <= 0:
        return DONE

    try:
        names = bus.call(DBUS, DBUS_PATH, DBUS, "ListNames")[0]
        items = _registered(bus)
    except BusError:
        return RETRY  # Watcher may still be starting.

    pattern = re.compile(r"org\.kde\.StatusNotifierItem-" + str(pid) + r"-\d+")
    candidates = []
    for service in sorted(n for n in names if pattern.fullmatch(n)):
        try:
            # Never trust a similarly named service: verify the current PID,
            # object interface, and application-specific Id before registering.
            if _pid(bus, service) != pid or bus.get(service, ITEM_PATH, ITEM_IFACE, "Id") != ITEM_ID:
                continue
            owner = _owner(bus, service)
            if not re.fullmatch(r":\d+(?:\.\d+)+", owner):
                continue
            if _already_registered(items, service, owner):
                return DONE
            candidates.append((service, owner))
        except BusError:
            continue

    if not candidates:
        return RETRY  # The app can be publishing its item during startup.
    if len(candidates) != 1:
        return DONE  # Don't guess between ambiguous items.

    service, owner = candidates[0]
    try:
        if _pid(bus, APP) != pid or _pid(bus, service) != pid or _owner(bus, service) != owner:
            return DONE  # Process disappeared/replaced during the query.
        if bus.get(service, ITEM_PATH, ITEM_IFACE, "Id") != ITEM_ID:
            return DONE
        if _already_registered(_registered(bus), service, owner):
            return DONE
        # Register using the unique name, matching the canonical entry used
        # when the actual app registers by object path. This makes concurrent
        # app/watcher registration idempotent, not two aliases for one item.
        bus.call(WATCHER, WATCHER_PATH, WATCHER, "RegisterStatusNotifierItem", "s", owner)
        return DONE
    except BusError:
        return RETRY


def main():
    bus = Bus()
    for attempt in range(5):
        if recover_once(bus) == DONE:
            break
        if attempt != 4:
            time.sleep(0.35)


if __name__ == "__main__":
    main()
