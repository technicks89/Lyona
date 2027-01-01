#!/usr/bin/env bash
set -euo pipefail

# This fixture verifies files, never the developer's live desktop services.
export DISPLAY='' DBUS_SESSION_BUS_ADDRESS=''
export DWM_APPEARANCE_TRANSACTIONAL=1

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

TEST_REPO="$WORK_DIR/repo"
TEST_HOME="$WORK_DIR/home"
XDG_CONFIG_HOME="$TEST_HOME/.config"
XDG_DATA_HOME="$TEST_HOME/.local/share"
XDG_CONFIG_DIRS="$WORK_DIR/etc-xdg"
OWNER_TMPDIR="$WORK_DIR/owner-tmp"
mkdir -p "$OWNER_TMPDIR"
mkdir -p "$OWNER_TMPDIR/bin"
cat >"$OWNER_TMPDIR/bin/fc-cache" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >>"${DWM_TEST_FC_CACHE_LOG:?}"
EOF
chmod 755 "$OWNER_TMPDIR/bin/fc-cache"
OWNER="$(id -un)"
if [[ $(id -u) -eq 0 ]]; then
	command -v runuser >/dev/null 2>&1 || {
		printf 'runuser is required for root-run install preservation tests.\n' >&2
		exit 1
	}
	getent passwd nobody >/dev/null 2>&1 || {
		printf 'The nobody fixture user is required for root-run tests.\n' >&2
		exit 1
	}
	OWNER=nobody
fi
OWNER_GROUP="$(id -gn "$OWNER")"

run_as_owner() {
	if [[ $(id -u) -eq 0 ]]; then
		runuser -u "$OWNER" -- env \
			TMPDIR="$OWNER_TMPDIR" \
			PATH="$OWNER_TMPDIR/bin:$PATH" \
			DWM_TEST_FC_CACHE_LOG="$WORK_DIR/fc-cache.log" \
			"$@"
	else
		env TMPDIR="$OWNER_TMPDIR" \
			PATH="$OWNER_TMPDIR/bin:$PATH" \
			DWM_TEST_FC_CACHE_LOG="$WORK_DIR/fc-cache.log" \
			"$@"
	fi
}

grep -Fq 'Start LightDM now (optional): sudo systemctl start lightdm.service' \
	"$repo/install.sh"
grep -Fq "sudo make install-system \\" "$repo/install.sh"
grep -Fq "make install-user \\" "$repo/install.sh"
if grep -Fq "sudo make install \\" "$repo/install.sh"; then
	printf 'Installer still runs the user installation stage as root.\n' >&2
	exit 1
fi
grep -Fq "runuser -u \"\$\$target_user\" -- env -u DBUS_SESSION_BUS_ADDRESS \\" \
	"$repo/Makefile"
grep -Fq "HOME=\"\${USER_HOME}\" XDG_RUNTIME_DIR=\"/run/user/\$\$target_uid\" \\" \
	"$repo/Makefile"
grep -Fq "\$(MAKE) install-user " "$repo/Makefile"
grep -Fq 'dwm.desktop not found (run '\''./install.sh'\'')' \
	"$repo/scripts/check-deps.sh"
grep -Fq 'Run: make && sudo make install-system && make install-user' \
	"$repo/scripts/check-deps.sh"
if grep -Eq 'sudo make install($|[[:space:]&;])' "$repo/scripts/check-deps.sh"; then
	printf 'Dependency check still recommends a root user-install stage.\n' >&2
	exit 1
fi
if grep -Eq 'sudo chown (-R|--recursive)' "$repo/install.sh"; then
	printf 'Installer uses a broad recursive ownership repair.\n' >&2
	exit 1
fi
MAKE_DATABASE=$(make -qp -C "$repo" 2>/dev/null || true)
if awk '$1 == "install-system:" || $1 == "install:" { for (i = 2; i <= NF; i++) if ($i == "all") found = 1 } END { exit !found }' \
	<<<"$MAKE_DATABASE"; then
	printf 'The privileged system install still rebuilds user-owned sources.\n' >&2
	exit 1
fi
grep -Fq "runuser -u \"\${OWNER}\" -- env HOME=\"\${USER_HOME}\" \$(MAKE) all" \
	"$repo/Makefile"
grep -Fq 'dwm is not built. Run make before install-system.' "$repo/Makefile"
grep -Fq 'dwm build input is missing:' "$repo/Makefile"
grep -Fq 'dwm is stale. Run make before install-system.' "$repo/Makefile"
INSTALL_USER_RECIPE=$(sed -n '/^install-user:/,/^uninstall:/p' "$repo/Makefile")
if ! grep -Fq "@test \"\$\$(id -u)\" -ne 0" <<<"$INSTALL_USER_RECIPE"; then
	printf 'Unprivileged user install does not reject direct root invocation.\n' >&2
	exit 1
fi
if grep -Eq '(^|[[:space:]])chown([[:space:]]|$)' <<<"$INSTALL_USER_RECIPE"; then
	printf 'Unprivileged user install still attempts to change ownership.\n' >&2
	exit 1
fi
if grep -Fq 'DWM_INSTALL_OWNER=' <<<"$INSTALL_USER_RECIPE"; then
	printf 'Unprivileged user install requests owner-setting helper behavior.\n' >&2
	exit 1
fi
if grep -E 'cp[[:space:]].*-a' <<<"$INSTALL_USER_RECIPE" |
	grep -Fv -- '--no-preserve=ownership' >/dev/null; then
	printf 'Unprivileged user install preserves source ownership during a copy.\n' >&2
	exit 1
fi

PROBE_OWNER=$(id -un)
if [[ $PROBE_OWNER == root ]] && getent passwd nobody >/dev/null 2>&1; then
	PROBE_OWNER=nobody
fi
PROBE_HOME=$(getent passwd "$PROBE_OWNER" | cut -d: -f6)
OWNER_HOME_MAKEFILE="$WORK_DIR/owner-home.mk"
{
	printf 'include %s/Makefile\n' "$repo"
	cat <<'EOF'
print-owner-home:
	@printf '%s\n' "${USER_HOME}"
EOF
} >"$OWNER_HOME_MAKEFILE"
RESOLVED_OWNER_HOME=$(env -u SUDO_USER -u USER_HOME -u XDG_CONFIG_HOME \
	-u XDG_DATA_HOME USER=root make -s --no-print-directory -C "$repo" \
	-f "$OWNER_HOME_MAKEFILE" \
	print-owner-home OWNER="$PROBE_OWNER")
if [[ $RESOLVED_OWNER_HOME != "$PROBE_HOME" ]]; then
	printf 'OWNER home resolution mismatch: expected %s, got %s.\n' \
		"$PROBE_HOME" "$RESOLVED_OWNER_HOME" >&2
	exit 1
fi
EXPLICIT_OWNER_HOME=$(env -u SUDO_USER -u XDG_CONFIG_HOME -u XDG_DATA_HOME \
	USER=root make -s --no-print-directory -C "$repo" -f "$OWNER_HOME_MAKEFILE" \
	print-owner-home OWNER="$PROBE_OWNER" USER_HOME="$WORK_DIR/explicit-home")
if [[ $EXPLICIT_OWNER_HOME != "$WORK_DIR/explicit-home" ]]; then
	printf 'Explicit USER_HOME override mismatch: expected %s, got %s.\n' \
		"$WORK_DIR/explicit-home" "$EXPLICIT_OWNER_HOME" >&2
	exit 1
fi

mkdir -p "$TEST_REPO"
tar -C "$repo" \
	--exclude='./.git' \
	--exclude='./docs/node_modules' \
	--exclude='./docs/dist' \
	--exclude='./docs/.astro' \
	--exclude='./release' \
	--exclude='./dwm' \
	--exclude='./*.o' \
	-cf - . | tar -C "$TEST_REPO" -xf -
test -f "$TEST_REPO/config.h" || cp "$TEST_REPO/config.def.h" "$TEST_REPO/config.h"
if [[ $(id -u) -eq 0 ]]; then
	if make -C "$TEST_REPO" install \
		OWNER=root USER_HOME="$WORK_DIR/root-home" \
		PREFIX="$WORK_DIR/root-prefix" \
		XSESSIONSDIR="$WORK_DIR/root-xsessions" \
		SYSTEMDUSERDIR="$WORK_DIR/root-systemd-user" \
		>"$WORK_DIR/root-install-rejection.log" 2>&1; then
		printf 'Direct root install unexpectedly succeeded.\n' >&2
		exit 1
	fi
	grep -Fq 'Refusing to install user files as root.' \
		"$WORK_DIR/root-install-rejection.log"
	if [[ -e $WORK_DIR/root-prefix || -e $WORK_DIR/root-xsessions ||
		-e $WORK_DIR/root-systemd-user || -e $WORK_DIR/root-home ]]; then
		printf 'Rejected root install wrote files before its preflight.\n' >&2
		exit 1
	fi
fi
rm -f "$TEST_REPO/dwm"
if make -C "$TEST_REPO" install-system \
	DESTDIR="$WORK_DIR/stale-stage" >"$WORK_DIR/unbuilt-install.log" 2>&1; then
	printf 'System install accepted a missing dwm binary.\n' >&2
	exit 1
fi
grep -Fq 'dwm is not built. Run make before install-system.' \
	"$WORK_DIR/unbuilt-install.log"
test ! -e "$WORK_DIR/stale-stage"
# One object per source in the Makefile's SRC, so a new source file (#280)
# needs no change here.
dwm_objects=$(sed -n 's/^SRC[[:space:]]*=[[:space:]]*//p' "$repo/Makefile" | sed 's/\.c\b/.o/g')
[[ -n $dwm_objects ]] || {
	printf 'No SRC line in the Makefile.\n' >&2
	exit 1
}
for object in $dwm_objects; do
	install -Dm644 /dev/null "$TEST_REPO/$object"
done
# The object fixtures are newer than the copied TOML reader.
touch "$TEST_REPO/lyona-toml"
install -Dm755 /bin/true "$TEST_REPO/dwm"
for input in tomlparser.o util.o config.h config.mk Makefile; do
	touch -r "$TEST_REPO/lyona-toml" -d '+1 second' "$TEST_REPO/$input"
	touch -r "$TEST_REPO/$input" "$TEST_REPO/dwm"
	if make -C "$TEST_REPO" install-system \
		DESTDIR="$WORK_DIR/stale-stage" >"$WORK_DIR/stale-toml-install.log" 2>&1; then
		printf 'System install accepted a TOML reader older than %s.\n' "$input" >&2
		exit 1
	fi
	grep -Fq 'lyona-toml is stale. Run make before install-system.' \
		"$WORK_DIR/stale-toml-install.log"
	test ! -e "$WORK_DIR/stale-stage"
	touch -r "$TEST_REPO/lyona-toml" "$TEST_REPO/$input"
done
touch "$TEST_REPO/dwm"
mv "$TEST_REPO/config.h" "$TEST_REPO/config.h.saved"
if make -C "$TEST_REPO" install-system \
	DESTDIR="$WORK_DIR/stale-stage" >"$WORK_DIR/missing-input-install.log" 2>&1; then
	printf 'System install accepted a missing build input.\n' >&2
	exit 1
fi
grep -Fq 'dwm build input is missing: config.h. Run make before install-system.' \
	"$WORK_DIR/missing-input-install.log"
test ! -e "$WORK_DIR/stale-stage"
mv "$TEST_REPO/config.h.saved" "$TEST_REPO/config.h"
sleep 1
touch "$TEST_REPO/drw.o"
if make -C "$TEST_REPO" install-system \
	DESTDIR="$WORK_DIR/stale-stage" >"$WORK_DIR/stale-object-install.log" 2>&1; then
	printf 'System install accepted an object newer than dwm.\n' >&2
	exit 1
fi
grep -Fq 'dwm is stale. Run make before install-system.' \
	"$WORK_DIR/stale-object-install.log"
test ! -e "$WORK_DIR/stale-stage"
touch "$TEST_REPO/dwm"
sleep 1
touch "$TEST_REPO/dwm.c"
if make -C "$TEST_REPO" install-system \
	DESTDIR="$WORK_DIR/stale-stage" >"$WORK_DIR/stale-install.log" 2>&1; then
	printf 'System install accepted a stale dwm binary.\n' >&2
	exit 1
fi
grep -Fq 'dwm is stale. Run make before install-system.' \
	"$WORK_DIR/stale-install.log"
test ! -e "$WORK_DIR/stale-stage"
mkdir -p \
	"$XDG_CONFIG_HOME/lyona" \
	"$XDG_CONFIG_HOME/picom" \
	"$XDG_CONFIG_HOME/Thunar" \
	"$XDG_CONFIG_HOME/quickshell" \
	"$XDG_CONFIG_HOME/autostart" \
	"$XDG_CONFIG_HOME/systemd/user/default.target.wants" \
	"$XDG_CONFIG_DIRS/autostart" \
	"$XDG_DATA_HOME"

printf '%s\n' '/* local config marker */' >"$TEST_REPO/config.h"
printf '%s\n' '# existing xinitrc marker' >"$TEST_HOME/.xinitrc"
printf '%s\n' '# existing hotkeys marker' >"$XDG_CONFIG_HOME/lyona/hotkeys.toml"
cp "$TEST_REPO/config/themes.toml" "$XDG_CONFIG_HOME/lyona/themes.toml"
printf '%s\n' '# existing themes marker' >>"$XDG_CONFIG_HOME/lyona/themes.toml"
printf '%s\n' '# existing rules marker' >"$XDG_CONFIG_HOME/lyona/window-rules.toml"
printf '%s\n' '# existing picom marker' >"$XDG_CONFIG_HOME/picom/picom.conf"
printf '%s\n' '<!-- existing Thunar actions marker -->' >"$XDG_CONFIG_HOME/Thunar/uca.xml"
printf '%s\n' '# unrelated user service marker' >"$XDG_CONFIG_HOME/systemd/user/custom.service"
cat >"$XDG_CONFIG_HOME/autostart/picom.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Custom compositor
Exec=custom-picom
OnlyShowIn=XFCE;
EOF
cat >"$XDG_CONFIG_DIRS/autostart/light-locker.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Vendor screen locker
Exec=light-locker --lock-after-screensaver=5
OnlyShowIn=MATE;X-DWM;XFCE;dwm;
AutostartCondition=GSettings org.mate.lockdown disable-lock-screen
EOF
cat >"$XDG_CONFIG_DIRS/autostart/polkit-mate-authentication-agent-1.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Vendor PolicyKit agent
Exec=/usr/libexec/polkit-mate-authentication-agent-1
NotShowIn=GNOME;KDE;
X-MATE-Autostart-Phase=Initialization
EOF
cat >"$XDG_CONFIG_HOME/systemd/user/dwm-graphical-session.service" <<'EOF'
[Unit]
Description=DWM Graphical Session
BindsTo=graphical-session.target
Wants=graphical-session.target xdg-desktop-autostart.target
After=basic.target
[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/bin/true
[Install]
WantedBy=default.target
EOF
ln -s ../dwm-graphical-session.service \
	"$XDG_CONFIG_HOME/systemd/user/default.target.wants/dwm-graphical-session.service"
ln -s ../wm-graphical-session.service \
	"$XDG_CONFIG_HOME/systemd/user/default.target.wants/wm-graphical-session.service"
printf '%s\n' '// stale quickshell marker' >"$XDG_CONFIG_HOME/quickshell/shell.qml"
printf '%s\n' 'stale quickshell file' >"$XDG_CONFIG_HOME/quickshell/stale.txt"

snapshot_file() {
	local path=$1
	local output=$2

	sha256sum "$path" | awk '{ print $1 }' >"$output"
}

assert_preserved() {
	local label=$1
	local path=$2
	local expected=$3
	local actual="$WORK_DIR/$label.after"

	snapshot_file "$path" "$actual"
	if ! cmp -s "$expected" "$actual"; then
		printf 'Install did not preserve %s: %s\n' "$label" "$path" >&2
		exit 1
	fi
}

snapshot_file "$TEST_REPO/config.h" "$WORK_DIR/config-h.before"
snapshot_file "$TEST_HOME/.xinitrc" "$WORK_DIR/xinitrc.before"
snapshot_file "$XDG_CONFIG_HOME/lyona/hotkeys.toml" "$WORK_DIR/hotkeys.before"
snapshot_file "$XDG_CONFIG_HOME/lyona/themes.toml" "$WORK_DIR/themes.before"
snapshot_file "$XDG_CONFIG_HOME/lyona/window-rules.toml" "$WORK_DIR/window-rules.before"
snapshot_file "$XDG_CONFIG_HOME/picom/picom.conf" "$WORK_DIR/picom.before"
snapshot_file "$XDG_CONFIG_HOME/Thunar/uca.xml" "$WORK_DIR/thunar-uca.before"
snapshot_file "$XDG_CONFIG_HOME/autostart/picom.desktop" "$WORK_DIR/picom-autostart.before"
snapshot_file "$XDG_CONFIG_HOME/systemd/user/custom.service" "$WORK_DIR/custom-service.before"

# An older install's per-user copy of the scripts and defaults, beside a file of
# the user's own (Sync Sprint 12 S12-13 step 4).
mkdir -p "$XDG_DATA_HOME/lyona/scripts" "$XDG_DATA_HOME/lyona/config"
printf 'old\n' >"$XDG_DATA_HOME/lyona/scripts/autostart.sh"
printf 'old\n' >"$XDG_DATA_HOME/lyona/config/hotkeys.toml"
printf 'mine\n' >"$XDG_DATA_HOME/lyona/user-note.txt"

if [[ $(id -u) -eq 0 ]]; then
	chown -R "$OWNER:$OWNER_GROUP" "$WORK_DIR"
fi

for _ in 1 2; do
	run_as_owner env HOME="$TEST_HOME" make -C "$TEST_REPO" install-user \
		USER_HOME="$TEST_HOME" \
		OWNER="$OWNER" \
		XDG_CONFIG_HOME="$XDG_CONFIG_HOME" \
		XDG_CONFIG_DIRS="$XDG_CONFIG_DIRS" \
		XDG_DATA_HOME="$XDG_DATA_HOME" \
		XDG_STATE_HOME="$TEST_HOME/.local/state"
done

# UPDATE-001: install-user writes a provenance stamp, and running install-user
# twice (the loop just above) replaces it rather than appending -- a doubled
# LYONA_VERSION line would mean the second run appended instead of the atomic
# mktemp-then-mv replace the Makefile's stamp-user target uses.
STATE_STAMP="$TEST_HOME/.local/state/lyona/install.state"
assert_file "$STATE_STAMP"
test "$(stat -c %a "$STATE_STAMP")" = 600
test "$(grep -Fc 'LYONA_VERSION=' "$STATE_STAMP")" -eq 1
grep -Fq "LYONA_DATA_DIR=$XDG_DATA_HOME/lyona" "$STATE_STAMP"
grep -Fq "LYONA_CONFIG_DIR=$XDG_CONFIG_HOME" "$STATE_STAMP"

# The per-user copy is gone; the system copy is the only runtime source. The
# user's own file beside it is kept.
for stale_tree in "$XDG_DATA_HOME/lyona/scripts" "$XDG_DATA_HOME/lyona/config"; do
	if [[ -e $stale_tree ]]; then
		printf 'install-user left the per-user copy %s\n' "$stale_tree" >&2
		exit 1
	fi
done
grep -Fqx mine "$XDG_DATA_HOME/lyona/user-note.txt"

assert_preserved config-h "$TEST_REPO/config.h" "$WORK_DIR/config-h.before"
assert_preserved xinitrc "$TEST_HOME/.xinitrc" "$WORK_DIR/xinitrc.before"
assert_preserved hotkeys "$XDG_CONFIG_HOME/lyona/hotkeys.toml" "$WORK_DIR/hotkeys.before"
assert_preserved themes "$XDG_CONFIG_HOME/lyona/themes.toml" "$WORK_DIR/themes.before"
assert_preserved window-rules "$XDG_CONFIG_HOME/lyona/window-rules.toml" "$WORK_DIR/window-rules.before"
assert_preserved picom "$XDG_CONFIG_HOME/picom/picom.conf" "$WORK_DIR/picom.before"
assert_preserved thunar-uca "$XDG_CONFIG_HOME/Thunar/uca.xml" \
	"$WORK_DIR/thunar-uca.before"
assert_preserved picom-autostart "$XDG_CONFIG_HOME/autostart/picom.desktop" \
	"$WORK_DIR/picom-autostart.before"
assert_preserved custom-service "$XDG_CONFIG_HOME/systemd/user/custom.service" "$WORK_DIR/custom-service.before"

if [ -e "$XDG_CONFIG_HOME/systemd/user/dwm-graphical-session.service" ] ||
	[ -e "$XDG_CONFIG_HOME/systemd/user/default.target.wants/dwm-graphical-session.service" ] ||
	[ -e "$XDG_CONFIG_HOME/systemd/user/default.target.wants/wm-graphical-session.service" ]; then
	printf 'Makefile install did not migrate legacy graphical-session startup.\n' >&2
	exit 1
fi

SESSION_UNIT="$XDG_CONFIG_HOME/systemd/user/wm-graphical-session.service"
if ! cmp -s "$TEST_REPO/config/systemd/user/wm-graphical-session.service" "$SESSION_UNIT"; then
	printf 'Install did not seed the static graphical-session unit.\n' >&2
	exit 1
fi
# The system units beside it are install-system's: a copy here does nothing, and
# a rollback, which does not know of it, leaves it behind.
seeded=$(find "$XDG_CONFIG_HOME/systemd" -mindepth 1 -maxdepth 1 ! -name user)
if [[ -n $seeded ]]; then
	printf 'Install copied system units into the account:\n%s\n' "$seeded" >&2
	exit 1
fi
if grep -q '^WantedBy=default.target$' "$SESSION_UNIT"; then
	printf 'Installed graphical-session unit would start before DISPLAY import.\n' >&2
	exit 1
fi

if ! cmp -s "$TEST_REPO/config/quickshell/shell.qml" "$XDG_CONFIG_HOME/quickshell/shell.qml"; then
	printf 'Install did not refresh managed Quickshell config.\n' >&2
	exit 1
fi
if [ -e "$XDG_CONFIG_HOME/quickshell/stale.txt" ]; then
	printf 'Install did not replace managed Quickshell config directory.\n' >&2
	exit 1
fi
# #461: the new tree is built beside the live one and swapped in, never copied
# into an emptied directory under the running shell, and nothing is left over.
for leftover in .quickshell.new .quickshell.old; do
	if [ -e "$XDG_CONFIG_HOME/$leftover" ]; then
		printf 'Install left %s behind.\n' "$XDG_CONFIG_HOME/$leftover" >&2
		exit 1
	fi
done
# shellcheck disable=SC2016 # the recipe's and script's own text, not an expansion
if grep -Fq 'rm -rf "${CFG_DIR}/quickshell"' <<<"$INSTALL_USER_RECIPE" ||
	! grep -Fq 'scripts/replace-quickshell-config.sh config/quickshell "${CFG_DIR}/quickshell"' <<<"$INSTALL_USER_RECIPE" ||
	! grep -Fq 'mv --exchange -T "$staged" "$target"' "$repo/scripts/replace-quickshell-config.sh"; then
	printf 'Install does not swap the managed Quickshell config in whole.\n' >&2
	exit 1
fi
# Where the filesystem cannot exchange, two renames still replace it.
mkdir -p "$WORK_DIR/no-exchange"
cat >"$WORK_DIR/no-exchange/mv" <<'EOF'
#!/bin/sh
[ "$1" != --exchange ] || exit 1
exec /usr/bin/mv "$@"
EOF
chmod 755 "$WORK_DIR/no-exchange/mv"
printf '%s\n' 'stale quickshell file' >"$XDG_CONFIG_HOME/quickshell/stale.txt"
run_as_owner env PATH="$WORK_DIR/no-exchange:$OWNER_TMPDIR/bin:$PATH" HOME="$TEST_HOME" make -C "$TEST_REPO" install-user \
	USER_HOME="$TEST_HOME" \
	OWNER="$OWNER" \
	XDG_CONFIG_HOME="$XDG_CONFIG_HOME" \
	XDG_CONFIG_DIRS="$XDG_CONFIG_DIRS" \
	XDG_DATA_HOME="$XDG_DATA_HOME" \
	XDG_STATE_HOME="$TEST_HOME/.local/state" >"$WORK_DIR/no-exchange.log" 2>&1 || {
		cat "$WORK_DIR/no-exchange.log" >&2
		printf 'Install failed where the filesystem cannot exchange.\n' >&2
		exit 1
	}
if [ -e "$XDG_CONFIG_HOME/quickshell/stale.txt" ] ||
	! cmp -s "$TEST_REPO/config/quickshell/shell.qml" "$XDG_CONFIG_HOME/quickshell/shell.qml" ||
	[ -e "$XDG_CONFIG_HOME/.quickshell.new" ] || [ -e "$XDG_CONFIG_HOME/.quickshell.old" ]; then
	printf 'Install did not replace the managed Quickshell config with two renames.\n' >&2
	exit 1
fi

LOCKER_OVERRIDE="$XDG_CONFIG_HOME/autostart/light-locker.desktop"
grep -Fqx 'Exec=light-locker --lock-after-screensaver=5' "$LOCKER_OVERRIDE"
grep -Fqx 'OnlyShowIn=MATE;XFCE;' "$LOCKER_OVERRIDE"
grep -Fqx 'AutostartCondition=GSettings org.mate.lockdown disable-lock-screen' \
	"$LOCKER_OVERRIDE"
if grep -q '^NotShowIn=' "$LOCKER_OVERRIDE"; then
	printf 'OnlyShowIn override must not also contain NotShowIn.\n' >&2
	exit 1
fi

POLKIT_OVERRIDE="$XDG_CONFIG_HOME/autostart/polkit-mate-authentication-agent-1.desktop"
grep -Fqx 'Exec=/usr/libexec/polkit-mate-authentication-agent-1' "$POLKIT_OVERRIDE"
if grep -q '^OnlyShowIn=' "$POLKIT_OVERRIDE"; then
	printf 'NotShowIn override must not also contain OnlyShowIn.\n' >&2
	exit 1
fi
grep -Fqx 'X-MATE-Autostart-Phase=Initialization' "$POLKIT_OVERRIDE"
grep -Fqx 'NotShowIn=GNOME;KDE;X-DWM;' "$POLKIT_OVERRIDE"
test "$(grep -o 'X-DWM;' "$POLKIT_OVERRIDE" | wc -l)" -eq 1
test "$(stat -c %U "$LOCKER_OVERRIDE")" = "$OWNER"
test "$(stat -c %U "$POLKIT_OVERRIDE")" = "$OWNER"
test "$(stat -c %U "$XDG_CONFIG_HOME/autostart")" = "$OWNER"

FRESH_HOME="$WORK_DIR/fresh-home"
FRESH_CONFIG_HOME="$FRESH_HOME/.config"
FRESH_DATA_HOME="$FRESH_HOME/.local/share"
FRESH_CONFIG_DIRS="$WORK_DIR/fresh-etc-xdg"
mkdir -p "$FRESH_CONFIG_DIRS/autostart"
if [[ $(id -u) -eq 0 ]]; then
	chown -R "$OWNER:$OWNER_GROUP" "$FRESH_CONFIG_DIRS"
fi
run_as_owner env HOME="$FRESH_HOME" make -C "$TEST_REPO" install-user \
	USER_HOME="$FRESH_HOME" \
	OWNER="$OWNER" \
	XDG_CONFIG_HOME="$FRESH_CONFIG_HOME" \
	XDG_CONFIG_DIRS="$FRESH_CONFIG_DIRS" \
	XDG_DATA_HOME="$FRESH_DATA_HOME" \
	XDG_STATE_HOME="$FRESH_HOME/.local/state"

if [[ $(wc -l <"$WORK_DIR/fc-cache.log") -ne 4 ]]; then
	printf 'Expected one font-cache refresh per user install.\n' >&2
	exit 1
fi
# #250: never a forced rebuild of every font cache.
if grep -Fq -- '-f' "$WORK_DIR/fc-cache.log"; then
	printf 'A user install forced a full font-cache rebuild (fc-cache -f).\n' >&2
	exit 1
fi
cmp "$TEST_REPO/config/Thunar/uca.xml" "$FRESH_CONFIG_HOME/Thunar/uca.xml"
# A fresh account gets no per-user copy at all (S12-13).
[[ ! -e $FRESH_DATA_HOME/lyona/scripts && ! -e $FRESH_DATA_HOME/lyona/config ]]
# Sync Sprint 12 S12-11: the polkit action templates (system files, @PREFIX@ not
# yet expanded) are not seeded into ~/.config. The systemd user unit is, because
# autostart starts wm-graphical-session.service from there.
if [[ -e $FRESH_CONFIG_HOME/polkit ]]; then
	printf 'install-user seeded the polkit action templates into %s\n' "$FRESH_CONFIG_HOME/polkit" >&2
	exit 1
fi
cmp "$TEST_REPO/config/systemd/user/wm-graphical-session.service" \
	"$FRESH_CONFIG_HOME/systemd/user/wm-graphical-session.service"
# Sync Sprint 12 S12-02 (decision D-18): lyona-update builds releases with
# ~/.config/lyona/config.h. install-user never seeds a plain copy of the default
# (it would only go stale), copies a customised checkout config.h once, and never
# overwrites one that is already there.
# (The fresh home above got a copy: this test's checkout config.h carries a marker.)
cmp "$TEST_REPO/config.h" "$FRESH_CONFIG_HOME/lyona/config.h"
install_into() {
	run_as_owner env HOME="$1" make -C "$TEST_REPO" install-user \
		USER_HOME="$1" OWNER="$OWNER" \
		XDG_CONFIG_HOME="$1/.config" XDG_CONFIG_DIRS="$FRESH_CONFIG_DIRS" \
		XDG_DATA_HOME="$1/.local/share" XDG_STATE_HOME="$1/.local/state" \
		>"$WORK_DIR/config-h-install.log" 2>&1
}
cp -p "$TEST_REPO/config.h" "$WORK_DIR/config.h.saved"
cp -p "$TEST_REPO/config.def.h" "$TEST_REPO/config.h"
install_into "$WORK_DIR/default-config-home"
test ! -e "$WORK_DIR/default-config-home/.config/lyona/config.h"
CUSTOM_HOME="$WORK_DIR/custom-config-home"
printf '/* lyona-test: customised */\n' >>"$TEST_REPO/config.h"
install_custom() { install_into "$CUSTOM_HOME"; }
install_custom
cmp "$TEST_REPO/config.h" "$CUSTOM_HOME/.config/lyona/config.h"
printf '/* lyona-test: edited by the user */\n' >>"$CUSTOM_HOME/.config/lyona/config.h"
cp -p "$CUSTOM_HOME/.config/lyona/config.h" "$WORK_DIR/user-config.h"
install_custom
cmp "$WORK_DIR/user-config.h" "$CUSTOM_HOME/.config/lyona/config.h"
cp -p "$WORK_DIR/config.h.saved" "$TEST_REPO/config.h"
# shellcheck disable=SC2016 # the literal action, $1 included
grep -Fqx '    <command>sh -c '\''cd -- "$1" &amp;&amp; exec dwm-terminal'\'' sh %f</command>' \
	"$FRESH_CONFIG_HOME/Thunar/uca.xml"
# S12-13: install-user creates no per-user data directory, so only the
# directories it does create (config, and .local via the state stamp) are checked.
for user_path in \
	"$FRESH_HOME/.local" \
	"$FRESH_CONFIG_HOME" \
	"$FRESH_CONFIG_HOME/lyona"; do
	test "$(stat -c %U "$user_path")" = "$OWNER"
	test "$(stat -c %G "$user_path")" = "$OWNER_GROUP"
done

EMPTY_CONFIG_HOME="$WORK_DIR/empty-config"
EMPTY_CONFIG_DIRS="$WORK_DIR/empty-etc-xdg"
mkdir -p "$EMPTY_CONFIG_DIRS/autostart"
HOME="$TEST_HOME" XDG_CONFIG_HOME="$EMPTY_CONFIG_HOME" \
	XDG_CONFIG_DIRS="$EMPTY_CONFIG_DIRS" \
	DWM_INSTALL_OWNER="$OWNER" \
	"$TEST_REPO/scripts/seed-autostart-overrides.sh"
if find "$EMPTY_CONFIG_HOME/autostart" -type f -print -quit | grep . >/dev/null; then
	printf 'Autostart override created without a matching vendor entry.\n' >&2
	exit 1
fi
test "$(stat -c %U "$EMPTY_CONFIG_HOME/autostart")" = "$OWNER"

cat >"$EMPTY_CONFIG_DIRS/autostart/light-locker.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=DWM-only fixture
Exec=light-locker
OnlyShowIn=X-DWM;dwm;
EOF
cat >"$EMPTY_CONFIG_DIRS/autostart/polkit-mate-authentication-agent-1.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Invalid fixture
Exec=polkit-mate-authentication-agent-1
OnlyShowIn=MATE;
NotShowIn=GNOME;
EOF
# autorandr's entry runs --default default, which fails without that profile;
# autostart.sh runs autorandr itself in dwm sessions.
cat >"$EMPTY_CONFIG_DIRS/autostart/autorandr.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Autorandr
Exec=/usr/bin/autorandr -c --default default
EOF
HOME="$TEST_HOME" XDG_CONFIG_HOME="$EMPTY_CONFIG_HOME" \
	XDG_CONFIG_DIRS="$EMPTY_CONFIG_DIRS" DWM_INSTALL_OWNER="$OWNER" \
	"$TEST_REPO/scripts/seed-autostart-overrides.sh"
grep -Fqx 'NotShowIn=X-DWM;' "$EMPTY_CONFIG_HOME/autostart/autorandr.desktop"
grep -Fqx 'OnlyShowIn=' "$EMPTY_CONFIG_HOME/autostart/light-locker.desktop"
test ! -e "$EMPTY_CONFIG_HOME/autostart/polkit-mate-authentication-agent-1.desktop"

# UPDATE-001: a failed install-user must leave no stamp claiming success.
# stamp-user is the last recipe line, so any earlier failure -- here, a
# regular file obstructing the ~/.config/lyona mkdir (install-user no longer
# creates the data directory, S12-13) -- aborts before it runs.
FAIL_HOME="$WORK_DIR/fail-home"
FAIL_CONFIG_HOME="$FAIL_HOME/.config"
FAIL_DATA_HOME="$FAIL_HOME/.local/share"
FAIL_CONFIG_DIRS="$WORK_DIR/fail-etc-xdg"
mkdir -p "$FAIL_CONFIG_HOME" "$FAIL_DATA_HOME" "$FAIL_CONFIG_DIRS/autostart"
: >"$FAIL_CONFIG_HOME/lyona"
if [[ $(id -u) -eq 0 ]]; then
	chown -R "$OWNER:$OWNER_GROUP" "$FAIL_HOME" "$FAIL_CONFIG_DIRS"
fi
if run_as_owner env HOME="$FAIL_HOME" make -C "$TEST_REPO" install-user \
	USER_HOME="$FAIL_HOME" \
	OWNER="$OWNER" \
	XDG_CONFIG_HOME="$FAIL_CONFIG_HOME" \
	XDG_CONFIG_DIRS="$FAIL_CONFIG_DIRS" \
	XDG_DATA_HOME="$FAIL_DATA_HOME" \
	XDG_STATE_HOME="$FAIL_HOME/.local/state" >"$WORK_DIR/failed-install-user.log" 2>&1; then
	printf 'install-user succeeded despite an obstructed config directory.\n' >&2
	cat "$WORK_DIR/failed-install-user.log" >&2
	exit 1
fi
assert_no_file "$FAIL_HOME/.local/state/lyona/install.state"

printf 'Repeated install preservation: PASS\n'
