#!/usr/bin/env bash
set -euo pipefail

# #273: scripts/lyona-reconcile-user, the per-user changes install.sh and
# lyona-update (through make install-user) share.
# - The profile is recorded with --profile, read back without it, and inferred
#   for an account installed before it was recorded.
# - hotkeys.toml lines that are still an earlier release's default move to this
#   release's, after a backup; a line the user changed is kept; the added "Quit
#   dwm now" line only goes in when its chord is free; a second run changes
#   nothing; a symlinked file is left alone.
# - install.sh and make install-user both run it.

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"
make_workspace

reconcile=$repo/scripts/lyona-reconcile-user
table=$repo/scripts/hotkeys-migrations
mkdir -p "$work/bin"
# xdg-mime: logs defaults, writes them to mimeapps.list and answers queries
# from it, as dwm-default-apps checks after setting one (#276).
cat >"$work/bin/xdg-mime" <<'EOF'
#!/bin/sh
list=$XDG_CONFIG_HOME/mimeapps.list
case $1 in
default)
	[ -z "${STUB_MIME_FAIL:-}" ] || exit 1
	printf '%s\n' "$2" >>"$TEST_DIR/xdg-mime.log"
	printf '[Default Applications]\n%s=%s\n' "$3" "$2" >"$list"
	;;
query)
	[ -f "$list" ] && sed -n "s|^$3=||p" "$list"
	;;
esac
exit 0
EOF
chmod +x "$work/bin/xdg-mime"
# The system's commands without quickshell, so the profile inference sees only
# the stub below when it is there.
mkdir -p "$work/sysbin"
for command_path in /usr/bin/*; do
	[[ ${command_path##*/} == quickshell ]] || ln -s "$command_path" "$work/sysbin/${command_path##*/}"
done

home=$work/home
# lyona's AppImage handler, as make install-system puts it in the data dirs.
mkdir -p "$home/.local/share/applications"
printf '[Desktop Entry]\nType=Application\nName=AppImage\nExec=true %%f\nNoDisplay=true\nMimeType=application/vnd.appimage;\n' \
	>"$home/.local/share/applications/lyona-appimage.desktop"
run() { # ARGS...: the reconcile step for the scratch account
	env -i HOME="$home" PATH="$work/bin:$work/sysbin" TEST_DIR="$work" \
		${STUB_MIME_FAIL:+STUB_MIME_FAIL=1} ${LYONA_INSTALL_WARNINGS_FILE:+LYONA_INSTALL_WARNINGS_FILE="$LYONA_INSTALL_WARNINGS_FILE"} \
		XDG_CONFIG_HOME="$home/.config" XDG_DATA_HOME="$home/.local/share" XDG_STATE_HOME="$home/.local/state" \
		"$reconcile" "$@"
}
record=$home/.local/state/lyona/install-profile

# ── the profile ─────────────────────────────────────────────────────────
mkdir -p "$home"
run --profile core >"$work/out" 2>&1 || fail "--profile core failed: $(cat "$work/out")"
[[ $(cat "$record") == core ]] || fail 'the profile was not recorded'
run >"$work/out" 2>&1 || fail "reading the profile back failed: $(cat "$work/out")"
grep -q 'No install profile' "$work/out" && fail 'a recorded profile was inferred instead'
status=0
run --profile bogus >/dev/null 2>&1 || status=$?
[[ $status == 2 ]] || fail "an unknown profile was not refused with exit 2 ($status)"

rm -f "$record"
run >"$work/out" 2>&1
grep -Fq 'treating it as core' "$work/out" || fail "an unrecorded account without Quickshell is not core: $(cat "$work/out")"
printf '#!/bin/sh\n' >"$work/bin/quickshell"
chmod +x "$work/bin/quickshell"
run >"$work/out" 2>&1
grep -Fq 'treating it as recommended' "$work/out" || fail "an unrecorded account with Quickshell is not recommended: $(cat "$work/out")"
grep -Fq 'AppImages open with lyona-appimage' "$work/out" || fail "a recommended account did not get the AppImage handler: $(cat "$work/out")"
[[ ! -e $record ]] || fail 'an inferred profile was recorded as if it had been chosen'
rm -f "$work/bin/quickshell"

# A warning reaches install.sh's closing list through the file it exports
# (#290), as well as stderr.
rm -f "$home/.config/mimeapps.list"
LYONA_INSTALL_WARNINGS_FILE=$work/install-warnings
: >"$LYONA_INSTALL_WARNINGS_FILE"
STUB_MIME_FAIL=1 run --profile recommended >"$work/out" 2>&1 || :
grep -Fq '[WARN] AppImages have no default handler' "$work/out" || fail "the failed handler was not a warning: $(cat "$work/out")"
grep -Fxq 'AppImages have no default handler; open them with lyona-appimage open FILE.' "$LYONA_INSTALL_WARNINGS_FILE" ||
	fail "the warning did not reach install.sh's list: $(cat "$LYONA_INSTALL_WARNINGS_FILE")"
unset LYONA_INSTALL_WARNINGS_FILE

# ── the hotkeys migration ───────────────────────────────────────────────
hotkeys=$home/.config/lyona/hotkeys.toml
mkdir -p "${hotkeys%/*}"
# The first two old defaults from the table, the old Super+Shift+Q, one of them
# changed by the user, and a binding of the user's own.
mapfile -t olds < <(sed -n 's/^- //p' "$table")
old_quit=$(sed -n 's/^- \(.*desc="Quit dwm".*\)$/\1/p' "$table" | head -n 1)
[[ -n $old_quit ]] || fail 'the table has no old Super+Shift+Q line'
edited=${olds[1]/desc=\"/desc=\"My }
own='  { mod="SUPER",            key="z",       desc="Mine",                    func="spawn",       cmd="true" },'
printf '%s\n' '# my hotkeys' "${olds[0]}" "$edited" "$old_quit" "$own" >"$hotkeys"
chmod 640 "$hotkeys"
before=$(cat "$hotkeys")
run --profile core >"$work/out" 2>&1 || fail "the migration failed: $(cat "$work/out")"
new0=$(grep -A1 -Fx -- "- ${olds[0]}" "$table" | sed -n '2s/^+ //p')
grep -Fxq -- "$new0" "$hotkeys" || fail "an old default was not moved to this release's: $(cat "$hotkeys")"
grep -Fxq -- "${olds[0]}" "$hotkeys" && fail 'the old default line is still there'
grep -Fxq -- "$edited" "$hotkeys" || fail 'a line the user changed was not kept'
grep -Fxq -- "$own" "$hotkeys" || fail "the user's own binding was not kept"
grep -Fxq '# my hotkeys' "$hotkeys" || fail "the user's comment was not kept"
grep -Fq 'desc="Log out (asks first)"' "$hotkeys" || fail 'the old Super+Shift+Q was not migrated'
grep -Fq 'desc="Quit dwm now"' "$hotkeys" || fail 'the direct quit was not added on its free chord'
[[ $(stat -c %a "$hotkeys") == 640 ]] || fail "the file's mode changed to $(stat -c %a "$hotkeys")"
set -- "$hotkeys".bak.*
[[ -f $1 && $(cat "$1") == "$before" ]] || fail 'the previous hotkeys.toml was not backed up as it was'
grep -Fq 'Moved 2 key binding(s)' "$work/out" || fail "the migration was not reported: $(cat "$work/out")"

# A second run: nothing changes, no new backup.
after=$(cat "$hotkeys")
run --profile core >"$work/out" 2>&1
[[ $(cat "$hotkeys") == "$after" ]] || fail 'a second run changed hotkeys.toml'
set -- "$hotkeys".bak.*
[[ $# == 1 ]] || fail "a second run made another backup: $*"
grep -Fq 'Moved' "$work/out" && fail 'a second run reported a migration'

# The direct quit's chord already bound to something else: not added.
rm -f "$hotkeys".bak.*
taken='  { mod="SUPER CTRL SHIFT", key="q",       desc="Mine too",                func="spawn",       cmd="true" },'
printf '%s\n' "$old_quit" "$taken" >"$hotkeys"
run --profile core >/dev/null 2>&1
grep -Fq 'desc="Quit dwm now"' "$hotkeys" && fail 'the direct quit was added over a chord the user had bound'
grep -Fxq -- "$taken" "$hotkeys" || fail "the user's binding on that chord was not kept"

# #629: Super+Ctrl+L locks, unless it is taken, however the binding is written.
old_suspend=$(sed -n 's/^- \(.*systemctl suspend.*\)$/\1/p' "$table" | tail -n 1)
[[ -n $old_suspend ]] || fail 'the table has no old Suspend line'
printf '%s\n' "$old_suspend" >"$hotkeys"
run --profile core >/dev/null 2>&1
grep -Fq '"suspend", "--notify"' "$hotkeys" || fail 'the old Suspend line was not migrated'
grep -Fq 'desc="Lock the screen"' "$hotkeys" || fail 'the lock key was not added on its free chord'
for taken_mod in '"SUPER CTRL"' '"CTRL SUPER"' '"ControlMask MODKEY"' '["CTRL", "SUPER"]'; do
	for taken_key in l L; do
		printf '%s\n' "$old_suspend" "  { mod=$taken_mod, key=\"$taken_key\", desc=\"Mine\", func=\"spawn\", cmd=\"true\" }," >"$hotkeys"
		run --profile core >/dev/null 2>&1
		! grep -Fq 'desc="Lock the screen"' "$hotkeys" ||
			fail "the lock key was added over the user's binding with mod=$taken_mod key=$taken_key"
	done
done
# With Alt as dwm's main key, Ctrl+Alt+L is Super+Ctrl+L; without, it is not.
alt_l='  { mod="CTRL ALT", key="l", desc="Mine", func="spawn", cmd="true" },'
lock_added() { # beside the user's Ctrl+Alt+L
	printf '%s\n' "$old_suspend" "$alt_l" >"$hotkeys"
	run --profile core >/dev/null 2>&1
	grep -Fxq -- "$alt_l" "$hotkeys" || fail "the user's Ctrl+Alt+L was not kept"
	grep -Fq 'desc="Lock the screen"' "$hotkeys"
}
lock_added || fail "Ctrl+Alt+L kept the lock key out while Super is dwm's main key"
# The saved answers, as keep-build-answers.sh gets them from an Alt config.h.
sed 's/^\(#define MODKEY[[:space:]]*\)Mod4Mask/\1Mod1Mask/' "$repo/config.def.h" >"$work/alt-config.h"
grep -Eq '^#define MODKEY[[:space:]]+Mod1Mask' "$work/alt-config.h" || fail 'the config.h fixture has no Alt main key'
"$repo/scripts/configure-build.sh" --derive "$work/alt-config.h" --template "$repo/config.def.h" >"$work/alt-build.conf"
cp "$work/alt-build.conf" "${hotkeys%/*}/build.conf"
! lock_added || fail "the lock key was added over Ctrl+Alt+L with Alt as dwm's main key (build.conf)"
rm "${hotkeys%/*}/build.conf"
cp "$work/alt-config.h" "${hotkeys%/*}/config.h"
! lock_added || fail "the lock key was added over Ctrl+Alt+L with Alt as dwm's main key (config.h)"
# As in the build, build.conf counts only without a config.h.
cp "$work/alt-build.conf" "${hotkeys%/*}/build.conf"
cp "$repo/config.def.h" "${hotkeys%/*}/config.h"
lock_added || fail 'build.conf decided the main key beside a config.h'
rm "${hotkeys%/*}/build.conf"
rm "${hotkeys%/*}/config.h"

# A symlinked hotkeys.toml is the user's arrangement: left alone.
rm -f "$hotkeys" "$hotkeys".bak.*
printf '%s\n' "${olds[0]}" >"$work/linked.toml"
ln -s "$work/linked.toml" "$hotkeys"
run --profile core >/dev/null 2>&1
[[ -L $hotkeys && $(cat "$work/linked.toml") == "${olds[0]}" ]] || fail 'a symlinked hotkeys.toml was changed'

# Super+V for clipboard history (#469): added after the launcher when free,
# never over a binding the user has on Super+V.
rm -f "$hotkeys" "$hotkeys".bak.*
launcher=$(grep -F 'desc="App launcher"' "$repo/config/hotkeys.toml")
clipboard=$(grep -F 'desc="Clipboard history"' "$repo/config/hotkeys.toml")
printf '%s\n' "${olds[0]}" >"$hotkeys"
run --profile core >/dev/null 2>&1
for line in "$launcher" "$clipboard"; do
	grep -Fxq -- "$line" "$hotkeys" || fail "an old launcher line did not reach today's, with Super+V, in one run: $(cat "$hotkeys")"
done
after=$(cat "$hotkeys")
run --profile core >/dev/null 2>&1
[[ $(cat "$hotkeys") == "$after" ]] || fail 'a second run changed hotkeys.toml after adding Super+V'
mine_v='  { mod="SUPER",            key="v",       desc="Paste",                   func="spawn",       cmd="true" },'
printf '%s\n' "$launcher" "$mine_v" >"$hotkeys"
run --profile core >"$work/out" 2>&1
grep -Fq 'desc="Clipboard history"' "$hotkeys" && fail 'Super+V was added over a binding the user had on it'
# #529: and it says so, pointing to the command menu.
grep -Fq 'hotkeys.toml has no key for clipboard history' "$work/out" ||
	fail "no notice that clipboard history has no key: $(cat "$work/out")"
printf '%s\n' "$launcher" "$clipboard" >"$hotkeys"
run --profile core >"$work/out" 2>&1
grep -Fq 'no key for clipboard history' "$work/out" && fail 'the notice came with the key in place'
# A commented-out binding binds nothing: the notice still comes.
printf '%s\n' "$launcher" "$mine_v" "# $clipboard" >"$hotkeys"
run --profile core >"$work/out" 2>&1
grep -Fq 'no key for clipboard history' "$work/out" || fail 'a commented-out clipboard binding hid the notice'
# #582: the same for Ctrl+Alt+Tab, when the migration could not add it.
control=$(grep -F 'desc="Control center"' "$repo/config/hotkeys.toml")
panel=$(grep -F 'desc="Keyboard to the panel"' "$repo/config/hotkeys.toml")
mine_tab='  { mod="CTRL ALT",         key="Tab",     desc="Mine",                    func="spawn",       cmd="true" },'
printf '%s\n' "$launcher" "$clipboard" "$control" "$mine_tab" >"$hotkeys"
run --profile core >"$work/out" 2>&1
grep -Fq 'desc="Keyboard to the panel"' "$hotkeys" && fail 'Ctrl+Alt+Tab was added over a binding the user had on it'
grep -Fq 'hotkeys.toml has no key to move the keyboard onto the panel' "$work/out" ||
	fail "no notice that the panel keyboard has no key: $(cat "$work/out")"
printf '%s\n' "$launcher" "$clipboard" "$control" "$panel" >"$hotkeys"
run --profile core >"$work/out" 2>&1
grep -Fq 'no key to move the keyboard onto the panel' "$work/out" && fail 'the panel notice came with the key in place'
# Any spacing in the command's array counts; a comment holding the arguments
# binds nothing.
compact='  { mod="CTRL ALT", key="Tab", desc="Panel", func="spawn", exec=["lyona-shell","panel" ,"keyboard"] },'
printf '%s\n' "$launcher" "$clipboard" "$control" "$compact" >"$hotkeys"
run --profile core >"$work/out" 2>&1
grep -Fq 'no key to move the keyboard onto the panel' "$work/out" && fail 'a compact panel binding was not seen'
printf '%s\n' "$launcher" "$clipboard" "$control" "$mine_tab # was \"panel\", \"keyboard\"" >"$hotkeys"
run --profile core >"$work/out" 2>&1
grep -Fq 'no key to move the keyboard onto the panel' "$work/out" || fail 'an inline comment hid the panel notice'
printf '%s\n' "$launcher" "$mine_v" >"$hotkeys"
grep -Fxq -- "$mine_v" "$hotkeys" || fail "the user's Super+V was not kept"
# Written with spaces around "=", it is the same chord.
spaced_v='  { mod = "SUPER", key = "v", desc = "Paste", func = "spawn", cmd = "true" },'
printf '%s\n' "$launcher" "$spaced_v" >"$hotkeys"
run --profile core >/dev/null 2>&1
grep -Fq 'desc="Clipboard history"' "$hotkeys" && fail 'Super+V was added over a spaced binding the user had on it'
grep -Fxq -- "$spaced_v" "$hotkeys" || fail "the user's spaced Super+V was not kept"

# Every line the table replaces with is a binding in today's default.
while IFS= read -r line; do
	grep -Fxq -- "$line" "$repo/config/hotkeys.toml" || fail "the table installs a line that is not in config/hotkeys.toml: $line"
done < <(sed -n 's/^+?\{0,1\} //p' "$table")

# ── rules for the shell's own windows (#469, #471) ──────────────────────
rules=$home/.config/lyona/window-rules.toml
additions=$repo/scripts/window-rules-additions
mine_rule='  { title="dwm clipboard",            isfloating=0 },'
printf '%s\n' '# my rules' 'rules = [' '  { class="Gimp", isfloating=1 },' "$mine_rule" ']' >"$rules"
chmod 640 "$rules"
before=$(cat "$rules")
run --profile core >"$work/out" 2>&1
grep -Fq 'title="dwm hidden network"' "$rules" || fail "a missing shell window rule was not added: $(cat "$rules")"
grep -Fxq -- "$mine_rule" "$rules" || fail "the user's own rule for a shell window was not kept"
[[ $(grep -c 'title="dwm clipboard"' "$rules") == 1 ]] || fail 'a rule was added for a title the user already has'
[[ $(tail -n 1 "$rules") == ']' ]] || fail "the rules were not added inside the list: $(cat "$rules")"
for line in '  { class="Gimp", isfloating=1 },' '# my rules'; do
	grep -Fxq -- "$line" "$rules" || fail "the user's line was not kept: $line"
done
[[ $(stat -c %a "$rules") == 640 ]] || fail "the file's mode changed to $(stat -c %a "$rules")"
set -- "$rules".bak.*
[[ -f $1 && $(cat "$1") == "$before" ]] || fail 'the previous window-rules.toml was not backed up as it was'
grep -Fq 'Added 3 rule(s)' "$work/out" || fail "the addition was not reported: $(cat "$work/out")"
after=$(cat "$rules")
run --profile core >"$work/out" 2>&1
[[ $(cat "$rules") == "$after" ]] || fail 'a second run changed window-rules.toml'
grep -Fq 'Added' "$work/out" && fail 'a second run reported an addition'
# A rule written with spaces around "=" names its title just the same.
rm -f "$rules" "$rules".bak.*
spaced_rule='  { title = "dwm clipboard", isfloating = 0 },'
printf '%s\n' 'rules = [' "$spaced_rule" ']' >"$rules"
run --profile core >/dev/null 2>&1
grep -Fq 'title="dwm clipboard"' "$rules" && fail "a rule was added for a title the user names with spaces: $(cat "$rules")"
grep -Fxq -- "$spaced_rule" "$rules" || fail "the user's spaced rule was not kept"
grep -Fq 'title="dwm hidden network"' "$rules" || fail 'the other missing rule was not added'
# The terminals' rules have no title: they are keyed by class (#552). A rule the
# user has for that class is kept and not doubled.
rm -f "$rules" "$rules".bak.*
own_terminal='  { class="com.mitchellh.ghostty", isterminal=0 },'
printf '%s\n' 'rules = [' "$own_terminal" ']' >"$rules"
run --profile core >/dev/null 2>&1
grep -Fxq -- "$own_terminal" "$rules" || fail "the user's own Ghostty rule was not kept"
[[ $(grep -c 'class="com.mitchellh.ghostty"' "$rules") == 1 ]] || fail "a Ghostty rule was added beside the user's: $(cat "$rules")"
grep -Fq 'class="Xfce4-terminal", isterminal=1' "$rules" || fail "the xfce4-terminal rule was not added: $(cat "$rules")"
# A rule for that class with a title counts too: a class rule added after it
# would override its fields for those windows.
rm -f "$rules" "$rules".bak.*
titled_terminal='  { class="com.mitchellh.ghostty", title="work", isterminal=0 },'
printf '%s\n' 'rules = [' "$titled_terminal" ']' >"$rules"
run --profile core >/dev/null 2>&1
grep -Fxq -- "$titled_terminal" "$rules" || fail "the user's titled Ghostty rule was not kept"
[[ $(grep -c 'class="com.mitchellh.ghostty"' "$rules") == 1 ]] || fail "a Ghostty rule was added beside the user's titled one: $(cat "$rules")"
grep -Fq 'title="dwm hidden network"' "$rules" || fail "the shell window rules were not added beside it: $(cat "$rules")"
# dwm matches a class as a substring: class="ghostty" already covers Ghostty.
rm -f "$rules" "$rules".bak.*
short_terminal='  { class="ghostty", isterminal=0 },'
printf '%s\n' 'rules = [' "$short_terminal" ']' >"$rules"
run --profile core >/dev/null 2>&1
grep -Fq 'com.mitchellh.ghostty' "$rules" && fail "a Ghostty rule was added though class=\"ghostty\" covers it: $(cat "$rules")"
grep -Fq 'class="Xfce4-terminal", isterminal=1' "$rules" || fail "the xfce4-terminal rule was not added beside it: $(cat "$rules")"
# A symlinked file is left alone, with a warning.
rm -f "$rules" "$rules".bak.*
printf '%s\n' 'rules = [' ']' >"$work/rules-target"
ln -s "$work/rules-target" "$rules"
run --profile core >"$work/out" 2>&1
[[ -L $rules && $(cat "$work/rules-target") == $'rules = [\n]' ]] || fail 'a symlinked window-rules.toml was changed'
grep -Fq 'is a symlink, so new rules were not added' "$work/out" || fail "no warning for a symlinked window-rules.toml: $(cat "$work/out")"
rm -f "$rules" "$work/rules-target"
# A file without a one-rule-per-line list is left as it is, with a warning.
rm -f "$rules" "$rules".bak.*
printf '%s\n' 'rules = [ { class="Gimp", isfloating=1 } ]' >"$rules"
run --profile core >"$work/out" 2>&1
[[ $(cat "$rules") == 'rules = [ { class="Gimp", isfloating=1 } ]' ]] || fail 'a file without the list was changed'
grep -Fq 'Add the rules in' "$work/out" || fail "no warning for a file without the list: $(cat "$work/out")"
# Every addition is a rule the shipped default has, and every shell window title has a rule there.
while IFS= read -r line; do
	grep -Fxq -- "$line" "$repo/config/window-rules.toml" || fail "an addition is not in config/window-rules.toml: $line"
done < <(grep -vE '^[[:space:]]*(#|$)' "$additions")
while IFS= read -r title; do
	grep -Fq "title=\"$title\"" "$repo/config/window-rules.toml" ||
		fail "the shell window \"$title\" has no rule in config/window-rules.toml"
done < <(grep -rhoE '^[[:space:]]*title: "dwm [^"]+"' "$repo/config/quickshell" | sed 's/.*title: "\(.*\)"/\1/' | sort -u)

# ── the terminal (#552) ─────────────────────────────────────────────────
# The old default terminal moves to dwm-terminal; a terminal the user named
# stays.
rm -f "$hotkeys" "$hotkeys".bak.*
printf '%s\n' '[vars]' 'terminal = "alacritty"' >"$hotkeys"
run --profile core >/dev/null 2>&1
grep -Fxq 'terminal = "dwm-terminal"' "$hotkeys" || fail "the old terminal default was not moved: $(cat "$hotkeys")"
[[ $(grep -Fxc 'terminal = "dwm-terminal"' "$repo/config/hotkeys.toml") == 1 ]] ||
	fail 'the shipped hotkeys.toml does not name dwm-terminal as the migration does'
printf '%s\n' '[vars]' 'terminal = "kitty"' >"$hotkeys"
run --profile core >/dev/null 2>&1
grep -Fxq 'terminal = "kitty"' "$hotkeys" || fail "a terminal the user chose was changed: $(cat "$hotkeys")"
rm -f "$hotkeys" "$hotkeys".bak.*

# Thunar's seeded Open Terminal Here moves from Alacritty to dwm-terminal, as
# the shipped action is now; an action the user changed is left alone.
uca=$home/.config/Thunar/uca.xml
mkdir -p "${uca%/*}"
# The action as install-user seeded it before 2026.12.
cat >"$uca" <<'XML'
<?xml version="1.0" encoding="UTF-8"?>
<actions>
  <action>
    <icon>utilities-terminal</icon>
    <name>Open Terminal Here</name>
    <unique-id>lyona-open-terminal-here</unique-id>
    <command>alacritty --working-directory %f</command>
    <description>Open Alacritty in this directory</description>
    <patterns>*</patterns>
    <startup-notify/>
    <directories/>
  </action>
</actions>
XML
chmod 640 "$uca"
seeded=$(cat "$uca")
out=$(run --profile core 2>&1)
cmp -s "$uca" "$repo/config/Thunar/uca.xml" || fail "the seeded Thunar action was not moved: $(cat "$uca")"
[[ $(stat -c %a "$uca") == 640 ]] || fail "uca.xml's mode changed to $(stat -c %a "$uca")"
set -- "$uca".bak.*
[[ -f $1 && $(cat "$1") == "$seeded" ]] || fail 'the previous uca.xml was not backed up as it was'
grep -Fq 'Open Terminal Here now opens dwm-terminal' <<<"$out" || fail "the Thunar move was not said: $out"
after=$(cat "$uca")
run --profile core >/dev/null 2>&1
[[ $(cat "$uca") == "$after" ]] || fail 'a second run changed uca.xml'
rm -f "$uca".bak.*
printf '%s\n' "${seeded//--working-directory %f/--working-directory %f -o font.size=14}" >"$uca"
edited=$(cat "$uca")
run --profile core >/dev/null 2>&1
[[ $(cat "$uca") == "$edited" ]] || fail 'a Thunar action the user changed was moved'
# A copy of the action with its own unique-id is the user's: left as it is,
# while the seeded one beside it moves.
rm -f "$uca".bak.*
copy=$(sed -n '/<action>/,/<\/action>/p' <<<"$seeded" | sed 's/lyona-open-terminal-here/my-copy/')
printf '%s\n' "${seeded%</actions>}$copy" '</actions>' >"$uca"
run --profile core >/dev/null 2>&1
grep -Fq '<unique-id>my-copy</unique-id>' "$uca" || fail 'the user copy was dropped'
[[ $(grep -c 'alacritty --working-directory %f' "$uca") == 1 ]] || fail "the user's copy of the action was moved: $(cat "$uca")"
[[ $(grep -c 'Open Alacritty in this directory' "$uca") == 1 ]] || fail "the user's copy lost its description: $(cat "$uca")"
grep -Fq 'exec dwm-terminal' "$uca" || fail "the seeded action beside the copy was not moved: $(cat "$uca")"
rm -f "$uca" "$uca".bak.*
# Only the copy has the old command (the seeded action was edited): nothing
# changes, and nothing is backed up or reported.
printf '%s\n' "${seeded%</actions>}$copy" '</actions>' |
	sed '0,/alacritty --working-directory %f/s//alacritty -o font.size=14 --working-directory %f/' >"$uca"
edited=$(cat "$uca")
out=$(run --profile core 2>&1)
[[ $(cat "$uca") == "$edited" ]] || fail "an edited seeded action was changed: $(cat "$uca")"
set -- "$uca".bak.*
[[ ! -e $1 ]] || fail 'uca.xml was backed up with nothing changed'
grep -Fq 'Open Terminal Here now opens' <<<"$out" && fail "a Thunar move was reported with nothing changed: $out"
rm -f "$uca" "$uca".bak.*

# ── wiring ───────────────────────────────────────────────────────────────
grep -Fq 'scripts/lyona-reconcile-user' "$repo/Makefile" || fail 'make install-user does not run lyona-reconcile-user'
# A failure is a warning there too, so the rest of install-user (stamp-user) runs.
grep -A1 -F 'scripts/lyona-reconcile-user ||' "$repo/Makefile" | grep -F 'Warning:' >/dev/null ||
	fail 'make install-user stops when lyona-reconcile-user fails'
# shellcheck disable=SC2016 # the literal text
grep -Fq 'profile) "$2/scripts/lyona-reconcile-user" --profile "$3" ;;' "$repo/scripts/lyona-user-setup.sh" ||
	fail 'the account steps do not record the profile'
[[ $(grep -cE '^[[:space:]]+run_user_step profile$' "$repo/install.sh") == 2 ]] ||
	fail 'install.sh does not record the profile in both the recommended and the core path'

printf 'Reconcile user state (profile, defaults, hotkeys and window rules migration): PASS\n'
