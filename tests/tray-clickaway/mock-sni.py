#!/usr/bin/env python3
"""Isolated synthetic StatusNotifierItem and DBusMenu for the real tray QML."""
import dbus
import dbus.service
from dbus.mainloop.glib import DBusGMainLoop
from gi.repository import GLib

DBusGMainLoop(set_as_default=True)
bus = dbus.SessionBus()
name = dbus.service.BusName("org.kde.StatusNotifierItem.qa", bus)
SNI = "org.kde.StatusNotifierItem"
MENU = "com.canonical.dbusmenu"


def props(**kwargs):
    return dbus.Dictionary(kwargs, signature="sv")


class Item(dbus.service.Object):
    @dbus.service.method("org.freedesktop.DBus.Properties", in_signature="s", out_signature="a{sv}")
    def GetAll(self, interface):
        return props(Category="ApplicationStatus", Id="zzz-qa", Title="Synthetic tray test",
                     Status="Active", IconName="applications-system", Menu=dbus.ObjectPath("/MenuBar"),
                     ItemIsMenu=dbus.Boolean(False), WindowId=dbus.UInt32(0),
                     ToolTip=dbus.Struct(("", dbus.Array([], signature="(iiay)"), "Synthetic", ""),
                                         signature="sa(iiay)ss"))

    @dbus.service.method(SNI, in_signature="ii")
    def Activate(self, x, y):
        print("QA_SNI_ACTIVATE", flush=True)

    @dbus.service.method(SNI, in_signature="ii")
    def ContextMenu(self, x, y):
        pass


labels = {1: "Synthetic command", 2: "Synthetic submenu", 3: "Synthetic nested command"}

def node(i, children=None):
    properties = props()
    if i:
        properties = props(label=labels[i], enabled=dbus.Boolean(True), visible=dbus.Boolean(True))
        if i == 2:
            properties["children-display"] = "submenu"
    return dbus.Struct((dbus.Int32(i), properties,
                        dbus.Array(children or [], signature="v")), signature="ia{sv}av", variant_level=1)


class Menu(dbus.service.Object):
    @dbus.service.method("org.freedesktop.DBus.Properties", in_signature="s", out_signature="a{sv}")
    def GetAll(self, interface):
        return props(Version=dbus.UInt32(4), TextDirection="ltr", Status="normal",
                     IconThemePath=dbus.Array([], signature="s"))

    @dbus.service.method(MENU, in_signature="iias", out_signature="u(ia{sv}av)")
    def GetLayout(self, parent, depth, names):
        layout = node(2, [node(3)]) if parent == 2 else node(0, [node(1), node(2, [node(3)])])
        return dbus.UInt32(1), layout

    @dbus.service.method(MENU, in_signature="i", out_signature="b")
    def AboutToShow(self, item):
        return False

    @dbus.service.method(MENU, in_signature="aias", out_signature="a(ia{sv})")
    def GetGroupProperties(self, ids, names):
        return [(dbus.Int32(i), props(label=labels.get(i, ""))) for i in ids]

    @dbus.service.method(MENU, in_signature="isvu")
    def Event(self, item, event, data, timestamp):
        if event == "clicked":
            print("QA_SNI_CLICK", item, flush=True)


item = Item(name, "/StatusNotifierItem")
menu = Menu(name, "/MenuBar")

def register():
    try:
        watcher = bus.get_object("org.kde.StatusNotifierWatcher", "/StatusNotifierWatcher")
        watcher.RegisterStatusNotifierItem("org.kde.StatusNotifierItem.qa",
                                          dbus_interface="org.kde.StatusNotifierWatcher")
        return False
    except dbus.DBusException:
        return True

GLib.timeout_add(100, register)
GLib.MainLoop().run()
