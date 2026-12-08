#!/usr/bin/python3
"""Qualify fixed firewall unit status reads without contacting the host system bus.

Sync Sprint 2 S2-02 (D-5): parametrized over all three real firewall units
(firewalld/ufw/nftables) FirewallUnitRead can read, not just firewalld --
ported from upstream's system-firewalld-read-bus.py, which hardcoded
"firewalld.service" throughout. Renamed (not just extended) because every
assertion here now needs the selected kind's own real unit name.
"""

import os
import sys
import time
from unittest import mock

os.environ["DBUS_SYSTEM_BUS_ADDRESS"] = os.environ["DBUS_SESSION_BUS_ADDRESS"]
from gi.repository import Gio, GLib

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import lyona_provider  # noqa: E402  (the package beside the launcher; S12-16)
provider = vars(lyona_provider.load(sys.argv[1]))
kind = sys.argv[2]
unit, label = provider["FIREWALL_UNITS"][kind]
bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
name = "org.freedesktop.systemd1"
path = "/org/freedesktop/systemd1"
mode = "active"
held = []
calls = []
manager = Gio.DBusNodeInfo.new_for_xml("""
<node><interface name="org.freedesktop.systemd1.Manager">
<method name="GetUnit"><arg type="s" direction="in"/><arg type="o" direction="out"/></method>
<method name="GetUnitFileState"><arg type="s" direction="in"/><arg type="s" direction="out"/></method>
<method name="ListUnitsByNames"><arg type="as" direction="in"/><arg type="a(ssssssouso)" direction="out"/></method>
</interface></node>""").interfaces[0]
# Modes in which the unit is not loaded: GetUnit fails, and only its unit file
# is read, never ListUnitsByNames, which would load it (#548).
UNLOADED = {"absent": None, "unloaded": "disabled", "unloaded-masked": "masked"}


def reply(invocation, active="active"):
    load = "not-found" if mode == "absent" else "loaded"
    state = "inactive" if mode == "absent" else active
    description = "x" * 70000 if mode == "oversized" else "Fixture firewall"
    escaped = unit.replace(".", "_2e")
    row = (unit, description, load, state, "dead", "", path + "/unit/" + escaped, 0, "", "/")
    invocation.return_value(GLib.Variant(provider["UNIT_REPLY_TYPE"], ([row],)))


def called(_bus, _sender, object_path, interface, method, args, invocation):
    assert (object_path, interface) == (path, name + ".Manager")
    calls.append((method, args.unpack()))
    if method == "GetUnit":
        assert args.unpack() == (unit,)
        if mode == "stall":
            held.append(invocation)
        elif mode == "denied":
            invocation.return_dbus_error("org.freedesktop.DBus.Error.AccessDenied", "Private fixture detail")
        elif mode in UNLOADED:
            invocation.return_dbus_error(name + ".NoSuchUnit", "Private fixture detail")
        else:
            invocation.return_value(GLib.Variant("(o)", (path + "/unit/" + unit.replace(".", "_2e"),)))
        return
    if method == "GetUnitFileState":
        assert args.unpack() == (unit,) and mode in UNLOADED, (mode, method)
        if UNLOADED[mode] is None:
            invocation.return_dbus_error("org.freedesktop.DBus.Error.FileNotFound", "Private fixture detail")
        else:
            invocation.return_value(GLib.Variant("(s)", (UNLOADED[mode],)))
        return
    assert method == "ListUnitsByNames" and args.unpack() == ([unit],) and mode not in UNLOADED, (mode, method)
    if mode == "missing":
        # Unloaded between GetUnit and this read.
        invocation.return_dbus_error(name + ".NoSuchUnit", "Private fixture detail")
    else:
        reply(invocation, "bad\nstate" if mode == "malformed" else mode)


def read_status():
    start = len(calls)
    reader = provider["FirewallUnitRead"](kind)
    with mock.patch.dict(provider["read_firewall_status"].__globals__,
            FirewallUnitRead=lambda _kind: reader):
        result = provider["read_firewall_status"](kind)
    sent = [method for method, _args in calls[start:]]
    assert sent == (["GetUnit"] if mode in ("stall", "denied") else
                    ["GetUnit", "GetUnitFileState"] if mode in UNLOADED else
                    ["GetUnit", "ListUnitsByNames"]), (mode, sent)
    assert reader.done and reader.cancellable.is_cancelled()
    assert not bus.is_closed()
    assert "Private fixture detail" not in repr(result)
    return reader, result


registration = 0
try:
    answer = bus.call_sync("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
        "RequestName", GLib.Variant("(su)", (name, 0)), GLib.VariantType.new("(u)"),
        Gio.DBusCallFlags.NONE, 3000, None)
    assert answer.unpack() == (1,)
    registration = bus.register_object(path, manager, called, None, None)
    for mode, status, value in (("active", "available", "enabled"), ("inactive", "available", "disabled"),
            ("failed", "partial", "unknown"), ("activating", "partial", "unknown"),
            ("absent", "unsupported", "unknown"), ("missing", "unsupported", "unknown"),
            ("unloaded", "available", "disabled"), ("unloaded-masked", "available", "disabled"),
            ("denied", "unavailable", "unknown"), ("malformed", "partial", "unknown"),
            ("oversized", "partial", "unknown")):
        _reader, result = read_status()
        assert (result.status, result.value) == (status, value), (kind, mode, result)
    mode = "stall"
    started = time.monotonic()
    reader, result = read_status()
    assert 9.5 <= time.monotonic() - started < 15
    assert (result.status, result.value, result.error_code) == ("unavailable", "unknown", "timeout")
    assert len(held) == 1
    saved = reader.failure
    mode = "active"
    held.pop().return_value(GLib.Variant("(o)", (path + "/unit/" + unit.replace(".", "_2e"),)))
    _fresh, result = read_status()
    assert result.value == "enabled"
    assert reader.failure is saved and reader.value is None
    print(f"Private-bus {kind} reads: PASS (fixed query, unloaded unit read without loading, states, failures, deadline, late reply, shared bus)")
finally:
    for invocation in held:
        invocation.return_dbus_error("org.freedesktop.DBus.Error.NoReply", "Fixture cleanup")
    if registration:
        bus.unregister_object(registration)
