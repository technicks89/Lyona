#!/usr/bin/env bash
# What network printers need, in one place (#620, #623): the installer, the
# image builders and System Health's repair all read it from here. Sourced
# (bash), never run.

# cups and avahi are installed with the desktop, but their packages enable
# nothing. cups.socket starts CUPS at its first use, cups.path at boot when it
# has work, and avahi-daemon finds the printers.
# shellcheck disable=SC2034 # read by the scripts that source this
LYONA_PRINTING_UNITS=(cups.socket cups.path avahi-daemon.service)

# Whether the hosts: line of nsswitch.conf resolves .local names, which a
# network printer is addressed by. Prints set (an mdns entry), off, or custom:
# no line, none with the resolve or dns entry that mDNS goes before, or an mdns
# entry after resolve, whose "not found" ends the lookup before it.
lyona_mdns_hosts_state() {
	awk '
		/^[[:space:]]*hosts:/ && !seen {
			seen = 1
			sub(/#.*/, "")
			state = "custom"
			for (i = 2; i <= NF; i++) {
				if ($i ~ /^mdns/) { state = resolve ? "custom" : "set"; break }
				if ($i == "resolve") resolve = 1
				if ($i == "resolve" || $i == "dns") state = "off"
			}
		}
		END { print seen ? state : "custom" }
	' "${LYONA_NSSWITCH_CONF:-/etc/nsswitch.conf}" 2>/dev/null || printf 'custom\n'
}

# lyona_mdns_hosts_add [COMMAND...]: adds the mDNS entry to an "off" hosts:
# line, running cp and sed through COMMAND (sudo, or a root helper's own
# runner). mdns4_minimal answers only .local names, over IPv4: the variant that
# also asks for IPv6 waits 5 seconds for each printer that has no IPv6 record.
# It goes before resolve and dns, whose "not found" would end the lookup, and
# after files, which Arch lists only after resolve: its own "not found" would
# hide a .local name in /etc/hosts, and let the network answer for it. The
# first backup is kept, and a symbolic link is followed, not replaced.
lyona_mdns_hosts_add() {
	local conf=${LYONA_NSSWITCH_CONF:-/etc/nsswitch.conf}
	[[ -e $conf.lyona.bak ]] || "$@" cp -p -- "$conf" "$conf.lyona.bak" || return 1
	"$@" sed -i --follow-symlinks -E '0,/^[[:space:]]*hosts:/{/^[[:space:]]*hosts:/{
		s/[[:space:]](resolve|dns)([[:space:]]|$)/ mdns4_minimal [NOTFOUND=return]&/
		/[[:space:]:]files[[:space:]].*mdns4_minimal/!s/ mdns4_minimal/ files&/
	}}' "$conf"
}
