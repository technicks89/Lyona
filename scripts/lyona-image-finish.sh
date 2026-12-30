#!/usr/bin/env bash
set -euo pipefail

# The last system settings of an install image (#625), run as root inside the
# new system, on stdin of its bash, by the install medium's postinstall and the
# Raspberry Pi image's builder. install.sh has enabled the services it knows
# by then (Bluetooth, printing): this is what only an image decides for the
# user, that the machine boots to lyona's login screen.

# lyona's session alone, in the login screen's list.
find /usr/share/xsessions -mindepth 1 -maxdepth 1 -type f ! -name dwm.desktop -delete 2>/dev/null || :
find /usr/share/wayland-sessions -mindepth 1 -maxdepth 1 -type f -delete 2>/dev/null || :
if systemctl -q list-unit-files lightdm.service >/dev/null 2>&1; then
	systemctl enable lightdm.service
fi
systemctl enable power-profiles-daemon.service 2>/dev/null || :
systemctl set-default graphical.target
