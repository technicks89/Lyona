# Connectivity Provider Protocol

The shared Network and Bluetooth models consume tab-separated, append-only
records from `dwm-quickshell-network snapshot` and
`dwm-quickshell-controls bluetooth-snapshot`. The first record must be:

```text
connectivity-protocol<TAB>1<TAB>minor
```

Consumers require major version `1`, ignore the minor version, ignore unknown
record types, and ignore trailing fields. They reject a missing header, another
major version, or a known record missing a required field. Empty required
fields use `-`; record text must not contain tabs or newlines.

## Common record

`provider` requires domain, availability, capability class, and detail:

```text
provider<TAB>network|bluetooth<TAB>available|restricted|unavailable<TAB>read-only|delegated<TAB>detail
```

Availability describes readable state. The capability class independently
states whether Settings is only reading state or may request a fixed action.
A provider failure affects only its owning Settings section.

## Network records

- `network-device`: interface, type, state, active connection.
- `network-profile`: name, UUID, NetworkManager type, active yes/no, interface.
- `wifi-network`: active marker, BSSID, SSID, signal, security, channel,
  interface.

NetworkManager state uses explicit `nmcli --terse --escape yes -f ...` fields.
Wi-Fi scans are bounded to 10 seconds, profile and Wi-Fi activation to 90
seconds, and disconnect/forget to 15 seconds. Enterprise, advanced, and VPN
editing remains delegated to `nm-connection-editor`.

A hidden network (#471) is joined with `wifi-connect-hidden IFNAME SSID
open|wpa-psk|sae [--password-stdin]`: the interface must be a Wi-Fi device
NetworkManager lists, the name 1 to 32 bytes without control characters, and a
WPA/WPA2 password 8 to 63 characters or 64 hexadecimal digits. It creates a
profile with `802-11-wireless.hidden yes` and activates it within the same 90
seconds; a profile that does not connect is deleted, and the first line of
stderr says why (a wrong password, or no network answering). Other security
kinds are the editor's.

`connect-saved IFNAME SSID [UUID --password-stdin]` (#629) joins a listed network with the profile
saved for it, the one used last when there are several. It exits 20 when none
is saved and 21 when its password was refused; the models then ask for the
password. With 21 it prints `saved<TAB>UUID`, the profile it used, and the models
run it again with that UUID and the password on stdin, which NetworkManager saves
in that profile; after 20, `wifi-connect` makes one. When a network does not connect, the first line of stderr says why in
plain words, and what NetworkManager said follows.

`connect UUID [--password-stdin]` starts a saved profile, with the password on
stdin when one is given. A Wi-Fi profile whose password is refused exits 21 and
prints `network<TAB>IFNAME<TAB>SECURITY<TAB>SSID` on stdout, IFNAME empty when the
profile is bound to no adapter; the models then ask for the password and run it
again with it.

Secured Wi-Fi secrets, a hidden network's included, cross the QML/helper
boundary only on stdin. The helper
creates a mode-0600 `nmcli --passwd-file`, clears the QML value after writing,
and removes the file on success, failure, timeout, cancellation, or signal.

## Bluetooth records

- `bluetooth-support`: daemon, adapter, or operations; state; detail.
- `bluetooth-adapter`: object path, address, alias, powered, discovering,
  pairable.
- `bluetooth-device`: object path, canonical address, alias, paired, trusted,
  connected, adapter object path.

Bluetooth state comes from BlueZ `ObjectManager.GetManagedObjects` through
`busctl --json=short`; `jq` transforms that D-Bus JSON into the protocol. Fixed
actions use `bluetoothctl`, validate a canonical device address, and preserve
that identity through progress and failure state. Discovery is bounded and
always requests `scan off` during normal exit, failure, cancellation, or a
signal.

While a device is paired, `bluetooth-code<TAB>CODE` on stdout is the code to
type on it. A pairing or connection that fails gives a plain reason on the first
line of stderr, and what `bluetoothctl` said after it (#629).

## Lifecycle

The panel and Settings receive the same root-scoped Network and Bluetooth
models. One root NetworkManager monitor, and Quickshell's own BlueZ tracking, drive
shared refreshes. Settings does not add another long-lived monitor. Closing a
popup or a Settings section stops only the Bluetooth scan it started; a snapshot
goes on, as the panel shows its state.
A connection or pairing that has begun finishes, and a failure, or the code to
type, is then a notification; **Cancel** ends `bluetooth-pair`, which has BlueZ
cancel the pairing and exits 130. Closing the shell also
terminates the root subscriptions. The long-lived shell helpers bind their
child commands to the originating Quickshell process identity (PID plus process
start time), so even an ungraceful shell exit cannot leave an `nmcli monitor`
or media subscription behind.
