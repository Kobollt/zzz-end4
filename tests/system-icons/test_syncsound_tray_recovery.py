import importlib.util
import pathlib
import unittest

script = pathlib.Path(__file__).resolve().parents[2] / "scripts/syncsound-tray-recover.py"
spec = importlib.util.spec_from_file_location("recover", script)
r = importlib.util.module_from_spec(spec)
spec.loader.exec_module(r)


class FakeBus:
    name = "org.kde.StatusNotifierItem-123-1"
    owner = ":1.42"

    def __init__(self):
        self.names = [self.name, "org.kde.StatusNotifierItem-900-1"]
        self.app_alive = True
        self.watcher_ready = True
        self.service_pid = 123
        self.item_id = r.ITEM_ID
        self.registered = []
        self.registrations = []

    def call(self, service, path, interface, method, *args):
        if method == "GetConnectionUnixProcessID":
            if args[-1] == r.APP:
                if not self.app_alive:
                    raise r.BusError
                return [123]
            return [self.service_pid]
        if method == "GetNameOwner":
            return [self.owner]
        if method == "ListNames":
            return [self.names]
        if method == "RegisterStatusNotifierItem":
            self.registrations.append(args[-1])
            self.registered.append(args[-1] + r.ITEM_PATH)
            return None
        raise AssertionError(method)

    def get(self, service, path, interface, prop):
        if prop == r.REGISTERED:
            if not self.watcher_ready:
                raise r.BusError
            return self.registered
        if prop == "Id":
            return self.item_id
        raise AssertionError(prop)


class RecoveryTests(unittest.TestCase):
    def test_existing_missing_item_repaired_without_duplicate(self):
        bus = FakeBus()
        self.assertTrue(r.recover_once(bus))
        self.assertEqual(bus.registrations, [bus.owner])
        self.assertTrue(r.recover_once(bus))
        self.assertEqual(bus.registrations, [bus.owner])

    def test_already_registered_named_or_unique(self):
        for item in (FakeBus.name, FakeBus.owner):
            bus = FakeBus()
            bus.registered = [item + r.ITEM_PATH]
            self.assertTrue(r.recover_once(bus))
            self.assertEqual(bus.registrations, [])

    def test_absent_app_is_noop(self):
        bus = FakeBus()
        bus.app_alive = False
        self.assertTrue(r.recover_once(bus))
        self.assertEqual(bus.registrations, [])

    def test_watcher_still_starting_retries(self):
        bus = FakeBus()
        bus.watcher_ready = False
        self.assertFalse(r.recover_once(bus))
        self.assertEqual(bus.registrations, [])
        bus.watcher_ready = True
        self.assertTrue(r.recover_once(bus))
        self.assertEqual(bus.registrations, [bus.owner])

    def test_wrong_pid_not_registered(self):
        bus = FakeBus()
        bus.service_pid = 456
        self.assertFalse(r.recover_once(bus))
        self.assertEqual(bus.registrations, [])

    def test_wrong_sni_id_not_registered(self):
        bus = FakeBus()
        bus.item_id = "other"
        self.assertFalse(r.recover_once(bus))
        self.assertEqual(bus.registrations, [])

    def test_ambiguous_items_refused(self):
        bus = FakeBus()
        bus.names.append("org.kde.StatusNotifierItem-123-2")
        self.assertTrue(r.recover_once(bus))
        self.assertEqual(bus.registrations, [])

    def test_unrelated_notifier_not_touched(self):
        bus = FakeBus()
        bus.names = ["org.kde.StatusNotifierItem-900-1"]
        self.assertFalse(r.recover_once(bus))
        self.assertEqual(bus.registrations, [])


if __name__ == "__main__":
    unittest.main()
