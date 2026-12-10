#!/usr/bin/env bash
# shellcheck disable=SC2016 # the stand-ins' bodies expand when they run
set -euo pipefail

# The laptop lid and the built-in display (#549): dwm-settings-display lid-sync
# applies the lid rules from the whole state (xrandr, logind's LidClosed, the
# layout dwm-display-setup captures, what it recorded, the kept layout), and
# dwm-lid-watch runs it at the start and after lid and drm events. Everything
# that would touch a display or a bus is a stand-in.

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"
make_workspace
helper=$repo/scripts/dwm-settings-display
watch=$repo/scripts/dwm-lid-watch

# xrandr: the query from the case, and --output calls logged.
stub_command xrandr <<'SH'
#!/bin/sh
case " $* " in
*" --output "*) printf 'xrandr %s\n' "$*" >>"$STUB_DIR/calls" ;;
*) cat "$STUB_DIR/query" ;;
esac
SH
stub_command busctl <<'SH'
#!/bin/sh
printf 'b %s\n' "$(cat "$STUB_DIR/lid")"
SH
stub_command logger <<'SH'
#!/bin/sh
printf '%s\n' "$*" >>"$STUB_DIR/logged"
SH
stub_command xrdb <<'SH'
#!/bin/sh
exit 0
SH
# autorandr only where a case puts one in its own bin.
cat >"$work/setup" <<'SH'
#!/bin/sh
case $1 in
capture) cat "$STUB_DIR/current" ;;
apply)
	[ ! -e "$STUB_DIR/apply-fails" ] || exit 1
	cp "$2" "$STUB_DIR/applied"
	printf 'apply\n' >>"$STUB_DIR/calls"
	;;
capabilities) printf 'display-capability-protocol\t1\n' ;;
*) exit 0 ;;
esac
SH
cat >"$work/picom" <<'SH'
#!/bin/sh
case $1 in
status) printf '{"running": true}\n' ;;
*) printf 'picom %s\n' "$1" >>"$STUB_DIR/calls" ;;
esac
SH
chmod +x "$work/setup" "$work/picom"

# Fixtures. eDP-1 1920x1200 (preferred), HDMI-1 2560x1440, DP-1 1920x1080.
edp_modes='   1920x1200     60.00*+  48.00
   1280x800      60.00'
hdmi_modes='   2560x1440     59.95 +
   1920x1080     60.00'
dp_modes='   1920x1080     60.00 +'

new_case() { # NAME LID(true|false)
	case_dir=$work/$1
	mkdir -p "$case_dir/run" "$case_dir/config/lyona" "$case_dir/state" "$case_dir/bin" "$case_dir/home"
	chmod 700 "$case_dir/run"
	printf '%s\n' "$2" >"$case_dir/lid"
	: >"$case_dir/calls"
}
marker() { printf '%s\n' "$case_dir/run/dwm-settings-display/lid-off"; }
run_lid() { # ARGS...: the helper as the session would run it
	env PATH="$case_dir/bin:$work/bin:$PATH" STUB_DIR="$case_dir" DISPLAY=:99 HOME="$case_dir/home" \
		XDG_RUNTIME_DIR="$case_dir/run" XDG_CONFIG_HOME="$case_dir/config" XDG_STATE_HOME="$case_dir/state" \
		DWM_DISPLAY_SETUP="$work/setup" DWM_DISPLAY_PICOM_HELPER="$work/picom" \
		DWM_DISPLAY_KEPT_LAYOUT="$case_dir/kept.conf" DWM_DPI_RESOURCES="$case_dir/dpi.Xresources" \
		DWM_XSETTINGS_CONFIG="$case_dir/xsettingsd.conf" \
		"$helper" "$@"
}
expect_applied() { # LINE...: the layout applied, exactly
	printf '%s\n' "$@" >"$case_dir/expected"
	[[ -f $case_dir/applied ]] || fail "$case_name: nothing was applied" "$case_dir/out"
	cmp -s "$case_dir/applied" "$case_dir/expected" || {
		diff "$case_dir/expected" "$case_dir/applied" >&2 || :
		fail "$case_name: the wrong layout was applied"
	}
	grep -Fxq 'picom stop' "$case_dir/calls" || fail "$case_name: Picom was not stopped around the change" "$case_dir/calls"
}
expect_result() { # WORD...
	grep -Fxq "$(printf 'lid-sync\t%s' "$*" | sed 's/ /\t/g')" "$case_dir/out" ||
		fail "$case_name: expected lid-sync $*" "$case_dir/out"
}

# 1. Lid closed, docked: the built-in display goes off, the external becomes
# primary, and what was on is recorded.
case_name='lid closed, docked'
new_case closed-docked true
printf '%s\n' 'Screen 0: minimum 8 x 8, current 4480 x 1440, maximum 32767 x 32767' \
	'eDP-1 connected primary 1920x1200+0+0 (normal left inverted right x axis y axis) 300mm x 190mm' "$edp_modes" \
	'HDMI-1 connected 2560x1440+1920+0 (normal left inverted right x axis y axis) 600mm x 340mm' "$hdmi_modes" \
	'DP-1 disconnected (normal left inverted right x axis y axis)' >"$case_dir/query"
printf '%s\n' 'eDP-1 --primary --mode 1920x1200 --rate 60.00 --pos 0x0 --rotate normal' \
	'HDMI-1 --mode 2560x1440 --rate 59.95 --pos 1920x0 --rotate normal' >"$case_dir/current"
run_lid lid-sync >"$case_dir/out" 2>&1 || fail "$case_name: lid-sync failed" "$case_dir/out"
expect_result applied rules
expect_applied 'eDP-1 --off' 'HDMI-1 --mode 2560x1440 --rate 59.95 --pos 1920x0 --rotate normal --primary'
printf '%s\n' 'HDMI-1 eDP-1 ' 'eDP-1 --primary --mode 1920x1200 --rate 60.00 --pos 0x0 --rotate normal' >"$case_dir/expected"
cmp -s "$(marker)" "$case_dir/expected" || fail "$case_name: the built-in display was not recorded" "$(marker)"
grep -q 'picom start' "$case_dir/calls" || fail "$case_name: Picom was not started again" "$case_dir/calls"

# 2. Then the lid opens with the same monitor: back where it was, primary again.
case_name='lid opened, same monitors'
printf 'false\n' >"$case_dir/lid"
command cp -f "$case_dir/applied" "$case_dir/current"
rm -f "$case_dir/applied"
: >"$case_dir/calls"
run_lid lid-sync >"$case_dir/out" 2>&1 || fail "$case_name: lid-sync failed" "$case_dir/out"
expect_applied 'eDP-1 --primary --mode 1920x1200 --rate 60.00 --pos 0x0 --rotate normal' \
	'HDMI-1 --mode 2560x1440 --rate 59.95 --pos 1920x0 --rotate normal'
[[ ! -e $(marker) ]] || fail "$case_name: the record was left behind"

# 3. Turned off by hand, docked, lid open: it stays off.
case_name='off by hand, docked'
new_case by-hand false
sed 's/^eDP-1 connected primary 1920x1200+0+0/eDP-1 connected/; s/^HDMI-1 connected 2560x1440+1920+0/HDMI-1 connected primary 2560x1440+0+0/' \
	"$work/closed-docked/query" >"$case_dir/query"
printf '%s\n' 'eDP-1 --off' 'HDMI-1 --primary --mode 2560x1440 --rate 59.95 --pos 0x0 --rotate normal' >"$case_dir/current"
run_lid lid-sync >"$case_dir/out" 2>&1 || fail "$case_name: lid-sync failed" "$case_dir/out"
expect_result unchanged
[[ ! -e $case_dir/applied ]] || fail "$case_name: a built-in display turned off by hand was turned on"
# ... and closing and opening the lid does not change that.
printf 'true\n' >"$case_dir/lid"
run_lid lid-sync >"$case_dir/out" 2>&1
printf 'false\n' >"$case_dir/lid"
run_lid lid-sync >"$case_dir/out" 2>&1
[[ ! -e $case_dir/applied ]] || fail "$case_name: the lid turned on a built-in display turned off by hand" "$case_dir/applied"

# 4. ... until the last monitor is unplugged: it comes back, and the unplugged
# output X still has on is turned off with it.
case_name='last monitor unplugged'
printf '%s\n' 'Screen 0: minimum 8 x 8, current 2560 x 1440, maximum 32767 x 32767' \
	'eDP-1 connected (normal left inverted right x axis y axis) 300mm x 190mm' "$edp_modes" \
	'HDMI-1 disconnected primary 2560x1440+0+0 (normal left inverted right x axis y axis) 0mm x 0mm' >"$case_dir/query"
printf '%s\n' 'eDP-1 --off' >"$case_dir/current"
run_lid lid-sync >"$case_dir/out" 2>&1 || fail "$case_name: lid-sync failed" "$case_dir/out"
expect_applied 'eDP-1 --mode 1920x1200 --rate 60.00 --pos 0x0 --rotate normal --primary'
grep -Fxq 'xrandr --output HDMI-1 --off' "$case_dir/calls" ||
	fail "$case_name: the unplugged output was left on" "$case_dir/calls"

# 5. Lid closed when the last monitor goes: enabled again, for logind's suspend.
case_name='lid closed, monitor unplugged'
new_case closed-unplugged true
printf '%s\n' 'Screen 0: minimum 8 x 8, current 2560 x 1440, maximum 32767 x 32767' \
	'eDP-1 connected (normal left inverted right x axis y axis) 300mm x 190mm' "$edp_modes" \
	'HDMI-1 disconnected (normal left inverted right x axis y axis) 0mm x 0mm' >"$case_dir/query"
printf '%s\n' 'eDP-1 --off' >"$case_dir/current"
mkdir -p "${case_dir}/run/dwm-settings-display" && chmod 700 "$case_dir/run/dwm-settings-display"
printf '%s\n' 'HDMI-1 eDP-1 ' 'eDP-1 --primary --mode 1280x800 --rate 60.00 --pos 2560x0 --rotate normal' >"$(marker)"
run_lid lid-sync >"$case_dir/out" 2>&1 || fail "$case_name: lid-sync failed" "$case_dir/out"
expect_applied 'eDP-1 --mode 1280x800 --rate 60.00 --pos 0x0 --rotate normal --primary'
[[ ! -e $(marker) ]] || fail "$case_name: the record was left behind"

# 6. Monitors plugged in with the lid closed (or at login): they come on side
# by side, the first one primary, and the built-in display goes off.
case_name='plugged in with the lid closed'
new_case plugged-closed true
printf '%s\n' 'Screen 0: minimum 8 x 8, current 1920 x 1200, maximum 32767 x 32767' \
	'eDP-1 connected primary 1920x1200+0+0 (normal left inverted right x axis y axis) 300mm x 190mm' "$edp_modes" \
	'HDMI-1 connected (normal left inverted right x axis y axis) 600mm x 340mm' "$hdmi_modes" \
	'DP-1 connected (normal left inverted right x axis y axis) 530mm x 300mm' "$dp_modes" >"$case_dir/query"
printf '%s\n' 'eDP-1 --primary --mode 1920x1200 --rate 60.00 --pos 0x0 --rotate normal' 'HDMI-1 --off' 'DP-1 --off' >"$case_dir/current"
run_lid lid-sync >"$case_dir/out" 2>&1 || fail "$case_name: lid-sync failed" "$case_dir/out"
expect_applied 'eDP-1 --off' 'HDMI-1 --mode 2560x1440 --rate 59.95 --pos 0x0 --rotate normal --primary' \
	'DP-1 --mode 1920x1080 --rate 60.00 --pos 2560x0 --rotate normal'

# 7. Lid opened at another desk (other monitors than when it closed), nothing
# kept: centred below the primary.
case_name='lid opened, other monitors'
new_case other-desk false
printf '%s\n' 'Screen 0: minimum 8 x 8, current 2560 x 1440, maximum 32767 x 32767' \
	'eDP-1 connected (normal left inverted right x axis y axis) 300mm x 190mm' "$edp_modes" \
	'HDMI-1 connected primary 2560x1440+0+0 (normal left inverted right x axis y axis) 600mm x 340mm' "$hdmi_modes" >"$case_dir/query"
printf '%s\n' 'eDP-1 --off' 'HDMI-1 --primary --mode 2560x1440 --rate 59.95 --pos 0x0 --rotate normal' >"$case_dir/current"
mkdir -p "$case_dir/run/dwm-settings-display" && chmod 700 "$case_dir/run/dwm-settings-display"
printf '%s\n' 'DP-2 eDP-1 ' 'eDP-1 --primary --mode 1920x1200 --rate 60.00 --pos 0x0 --rotate normal' >"$(marker)"
run_lid lid-sync >"$case_dir/out" 2>&1 || fail "$case_name: lid-sync failed" "$case_dir/out"
expect_applied 'eDP-1 --mode 1920x1200 --rate 60.00 --pos 320x1440 --rotate normal' \
	'HDMI-1 --primary --mode 2560x1440 --rate 59.95 --pos 0x0 --rotate normal'

# 8. ... but a kept layout for these monitors, with the built-in display on,
# comes first.
case_name='lid opened, kept layout'
rm -f "$case_dir/applied"
: >"$case_dir/calls"
printf '%s\n' 'DP-2 eDP-1 ' 'eDP-1 --primary --mode 1920x1200 --rate 60.00 --pos 0x0 --rotate normal' >"$(marker)"
printf '%s\n' 'HDMI-1 --primary --mode 2560x1440 --rate 59.95 --pos 0x0 --rotate normal' \
	'eDP-1 --mode 1920x1200 --rate 60.00 --pos 2560x240 --rotate normal' >"$case_dir/kept.conf"
run_lid lid-sync >"$case_dir/out" 2>&1 || fail "$case_name: lid-sync failed" "$case_dir/out"
expect_result applied kept
cmp -s "$case_dir/applied" "$case_dir/kept.conf" || fail "$case_name: the kept layout was not applied" "$case_dir/applied"

# 9. Lid closed, no monitor, built-in display on: logind's to handle.
case_name='lid closed, undocked'
new_case undocked true
printf '%s\n' 'Screen 0: minimum 8 x 8, current 1920 x 1200, maximum 32767 x 32767' \
	'eDP-1 connected primary 1920x1200+0+0 (normal left inverted right x axis y axis) 300mm x 190mm' "$edp_modes" >"$case_dir/query"
printf '%s\n' 'eDP-1 --primary --mode 1920x1200 --rate 60.00 --pos 0x0 --rotate normal' >"$case_dir/current"
run_lid lid-sync >"$case_dir/out" 2>&1 || fail "$case_name: lid-sync failed" "$case_dir/out"
expect_result unchanged
[[ ! -s $case_dir/calls ]] || fail "$case_name: the layout was touched" "$case_dir/calls"

# 10. No built-in display (a desktop): nothing to do.
case_name='no built-in display'
new_case desktop true
printf '%s\n' 'Screen 0: minimum 8 x 8, current 2560 x 1440, maximum 32767 x 32767' \
	'HDMI-1 connected primary 2560x1440+0+0 (normal left inverted right x axis y axis) 600mm x 340mm' "$hdmi_modes" >"$case_dir/query"
run_lid lid-sync >"$case_dir/out" 2>&1 || fail "$case_name: lid-sync failed" "$case_dir/out"
expect_result no-built-in

# 11. follow_lid=false turns it off; lid-set writes the key, keeps the others,
# and turning it on applies the rules at once.
case_name='turned off'
new_case off true
command cp -f "$work/closed-docked/query" "$case_dir/query"
printf '%s\n' 'eDP-1 --primary --mode 1920x1200 --rate 60.00 --pos 0x0 --rotate normal' \
	'HDMI-1 --mode 2560x1440 --rate 59.95 --pos 1920x0 --rotate normal' >"$case_dir/current"
printf '%s\n' '# mine' 'other=1' 'follow_lid = false' >"$case_dir/config/lyona/display.conf"
run_lid lid-sync >"$case_dir/out" 2>&1 || fail "$case_name: lid-sync failed" "$case_dir/out"
expect_result disabled
[[ ! -e $case_dir/applied ]] || fail "$case_name: lid-sync acted while turned off"
run_lid lid-set on >"$case_dir/out" 2>&1 || fail "$case_name: lid-set on failed" "$case_dir/out"
printf '%s\n' '# mine' 'other=1' 'follow_lid=true' >"$case_dir/expected"
cmp -s "$case_dir/config/lyona/display.conf" "$case_dir/expected" ||
	fail "$case_name: lid-set on did not write the key alone" "$case_dir/config/lyona/display.conf"
[[ -e $case_dir/applied ]] || fail "$case_name: turning it on did not apply the rules"
run_lid lid-set off >"$case_dir/out" 2>&1 || fail "$case_name: lid-set off failed" "$case_dir/out"
grep -Fxq 'follow_lid=false' "$case_dir/config/lyona/display.conf" || fail "$case_name: lid-set off did not write false"
if run_lid lid-set maybe >"$case_dir/out" 2>&1; then fail "$case_name: lid-set accepted 'maybe'"; fi

# 12. A saved autorandr profile that matches takes over; the built-in display
# it turns off is still recorded, so lid open brings it back without one.
case_name='autorandr profile'
new_case autorandr true
command cp -f "$work/closed-docked/query" "$case_dir/query"
printf '%s\n' 'eDP-1 --primary --mode 1920x1200 --rate 60.00 --pos 0x0 --rotate normal' \
	'HDMI-1 --mode 2560x1440 --rate 59.95 --pos 1920x0 --rotate normal' >"$case_dir/current"
cat >"$case_dir/bin/autorandr" <<'SH'
#!/bin/sh
case $1 in
--detected) cat "$STUB_DIR/detected" 2>/dev/null ;;
--change)
	printf 'autorandr %s\n' "$*" >>"$STUB_DIR/calls"
	[ ! -e "$STUB_DIR/autorandr-partial" ] || { cp "$STUB_DIR/autorandr-partial" "$STUB_DIR/current"; exit 1; }
	[ ! -e "$STUB_DIR/autorandr-fails" ] || exit 1
	;;
esac
SH
chmod +x "$case_dir/bin/autorandr"
printf 'docked-closed\n' >"$case_dir/detected"
run_lid lid-sync >"$case_dir/out" 2>&1 || fail "$case_name: lid-sync failed" "$case_dir/out"
expect_result autorandr
grep -Fxq 'autorandr --change' "$case_dir/calls" || fail "$case_name: autorandr was not run" "$case_dir/calls"
[[ ! -e $case_dir/applied ]] || fail "$case_name: lid-sync applied its own layout over autorandr's"
[[ -s $(marker) ]] || fail "$case_name: the built-in display autorandr turned off was not recorded"
# No profile matches: the rules again (with autorandr installed).
: >"$case_dir/detected"
rm -f "$(marker)"
run_lid lid-sync >"$case_dir/out" 2>&1 || fail "$case_name: lid-sync failed" "$case_dir/out"
expect_result applied rules
# No profile matches, but there is a "default" one: autorandr.service would
# apply it (--default default), and lid-sync is the only owner, so lid-sync
# applies it (#579). In ~/.autorandr when that folder exists.
for profiles in "$case_dir/config/autorandr" "$case_dir/home/.autorandr"; do
	mkdir -p "$profiles/default"
	: >"$case_dir/calls"
	rm -f "$case_dir/applied"
	run_lid lid-sync >"$case_dir/out" 2>&1 || fail "$case_name: lid-sync failed" "$case_dir/out"
	expect_result autorandr
	grep -Fxq 'autorandr --change --default default' "$case_dir/calls" ||
		fail "$case_name: the default profile was not applied ($profiles)" "$case_dir/calls"
	[[ ! -e $case_dir/applied ]] || fail "$case_name: lid-sync applied its own layout over the default profile"
	rm -rf "$profiles/default"
done
# A "default" that links to a virtual profile (horizontal) counts too (in
# ~/.autorandr, which the loop left).
ln -s horizontal "$case_dir/home/.autorandr/default"
: >"$case_dir/calls"
run_lid lid-sync >"$case_dir/out" 2>&1 || fail "$case_name: lid-sync failed" "$case_dir/out"
expect_result autorandr
grep -Fxq 'autorandr --change --default default' "$case_dir/calls" ||
	fail "$case_name: a default linked to a virtual profile was not applied" "$case_dir/calls"
rm -f "$case_dir/home/.autorandr/default"
# autorandr fails to apply the profile: the lid rules apply instead, and the
# failure is logged, not reported as the profile (#579).
printf 'docked-closed\n' >"$case_dir/detected"
: >"$case_dir/autorandr-fails"
: >"$case_dir/calls"
rm -f "$case_dir/applied" "$(marker)" "$case_dir/logged"
run_lid lid-sync >"$case_dir/out" 2>&1 || fail "$case_name: lid-sync failed" "$case_dir/out"
expect_result applied rules
grep -Fq 'autorandr --change failed (1)' "$case_dir/logged" ||
	fail "$case_name: the failed autorandr was not logged" "$case_dir/logged"
rm -f "$case_dir/autorandr-fails"
# autorandr changes part of the layout, then fails: the rules work from the
# layout it left, not the one read before. Here the monitor, off before, is
# on at 1920x1080: it stays so, and only the built-in display goes off.
printf '%s\n' 'eDP-1 --primary --mode 1920x1200 --rate 60.00 --pos 0x0 --rotate normal' 'HDMI-1 --off' >"$case_dir/current"
printf '%s\n' 'eDP-1 --primary --mode 1920x1200 --rate 60.00 --pos 0x0 --rotate normal' \
	'HDMI-1 --mode 1920x1080 --rate 60.00 --pos 1920x0 --rotate normal' >"$case_dir/autorandr-partial"
rm -f "$case_dir/applied" "$(marker)"
run_lid lid-sync >"$case_dir/out" 2>&1 || fail "$case_name: lid-sync failed" "$case_dir/out"
expect_applied 'eDP-1 --off' 'HDMI-1 --mode 1920x1080 --rate 60.00 --pos 1920x0 --rotate normal --primary'
rm -f "$case_dir/autorandr-partial"
: >"$case_dir/detected"
# ~/.autorandr hides the XDG folder, as autorandr has it.
mkdir -p "$case_dir/config/autorandr/default"
: >"$case_dir/calls"
run_lid lid-sync >"$case_dir/out" 2>&1 || fail "$case_name: lid-sync failed" "$case_dir/out"
expect_result applied rules
rm -rf "$case_dir/config/autorandr" "$case_dir/home/.autorandr"

# 13. A Settings preview holds the display: busy (75), nothing touched.
case_name='preview running'
new_case preview true
command cp -f "$work/closed-docked/query" "$case_dir/query"
command cp -f "$work/closed-docked/current" "$case_dir/current"
mkdir -p "$case_dir/run/dwm-settings-display" && chmod 700 "$case_dir/run/dwm-settings-display"
printf 'display-1\n' >"$case_dir/run/dwm-settings-display/current"
status=0
run_lid lid-sync >"$case_dir/out" 2>&1 || status=$?
[[ $status == 75 ]] || fail "$case_name: lid-sync exited $status, not 75" "$case_dir/out"
[[ ! -e $case_dir/applied ]] || fail "$case_name: lid-sync changed the layout under a preview"

# 14. discover says whether the rules are on and the machine has a built-in display.
case_name='discover'
new_case discover false
command cp -f "$work/closed-docked/query" "$case_dir/query"
run_lid discover >"$case_dir/out" 2>&1 || fail "$case_name: discover failed" "$case_dir/out"
grep -Fxq "$(printf 'lid\ttrue\t1')" "$case_dir/out" || fail "$case_name: no lid line" "$case_dir/out"
command cp -f "$work/desktop/query" "$case_dir/query"
printf 'follow_lid=false\n' >"$case_dir/config/lyona/display.conf"
run_lid discover >"$case_dir/out" 2>&1 || fail "$case_name: discover failed" "$case_dir/out"
grep -Fxq "$(printf 'lid\tfalse\t0')" "$case_dir/out" || fail "$case_name: wrong lid line" "$case_dir/out"

# 15. Lid closed, one monitor on, a second one plugged in: it comes on, right
# of the first; turned off by hand afterwards, it stays off.
case_name='second monitor, lid closed'
new_case second true
printf '%s\n' 'Screen 0: minimum 8 x 8, current 2560 x 1440, maximum 32767 x 32767' \
	'eDP-1 connected (normal left inverted right x axis y axis) 300mm x 190mm' "$edp_modes" \
	'HDMI-1 connected primary 2560x1440+0+0 (normal left inverted right x axis y axis) 600mm x 340mm' "$hdmi_modes" \
	'DP-1 connected (normal left inverted right x axis y axis) 530mm x 300mm' "$dp_modes" >"$case_dir/query"
printf '%s\n' 'eDP-1 --off' 'HDMI-1 --primary --mode 2560x1440 --rate 59.95 --pos 0x0 --rotate normal' 'DP-1 --off' >"$case_dir/current"
mkdir -p "$case_dir/run/dwm-settings-display" && chmod 700 "$case_dir/run/dwm-settings-display"
printf 'HDMI-1 eDP-1 \n' >"$case_dir/run/dwm-settings-display/lid-seen"
run_lid lid-sync >"$case_dir/out" 2>&1 || fail "$case_name: lid-sync failed" "$case_dir/out"
expect_applied 'eDP-1 --off' 'HDMI-1 --primary --mode 2560x1440 --rate 59.95 --pos 0x0 --rotate normal' \
	'DP-1 --mode 1920x1080 --rate 60.00 --pos 2560x0 --rotate normal'
rm -f "$case_dir/applied"
run_lid lid-sync >"$case_dir/out" 2>&1 || fail "$case_name: lid-sync failed" "$case_dir/out"
expect_result unchanged
[[ ! -e $case_dir/applied ]] || fail "$case_name: a monitor turned off by hand was turned on" "$case_dir/applied"

# 16. The layout already right, but an unplugged output is still on: it goes.
case_name='stale output, layout unchanged'
new_case stale false
printf '%s\n' 'Screen 0: minimum 8 x 8, current 4480 x 1440, maximum 32767 x 32767' \
	'eDP-1 connected primary 1920x1200+0+0 (normal left inverted right x axis y axis) 300mm x 190mm' "$edp_modes" \
	'HDMI-1 disconnected 2560x1440+1920+0 (normal left inverted right x axis y axis) 0mm x 0mm' >"$case_dir/query"
printf '%s\n' 'eDP-1 --primary --mode 1920x1200 --rate 60.00 --pos 0x0 --rotate normal' >"$case_dir/current"
run_lid lid-sync >"$case_dir/out" 2>&1 || fail "$case_name: lid-sync failed" "$case_dir/out"
expect_result applied rules
grep -Fxq 'xrandr --output HDMI-1 --off' "$case_dir/calls" ||
	fail "$case_name: the unplugged output was left on" "$case_dir/calls"

# 17. Lid opened, the layout fails to apply: the record stays for the next try.
case_name='apply failed, record kept'
new_case apply-fails false
command cp -f "$work/closed-docked/query" "$case_dir/query"
sed -i 's/^eDP-1 connected primary 1920x1200+0+0/eDP-1 connected/' "$case_dir/query"
printf '%s\n' 'eDP-1 --off' 'HDMI-1 --primary --mode 2560x1440 --rate 59.95 --pos 1920x0 --rotate normal' >"$case_dir/current"
mkdir -p "$case_dir/run/dwm-settings-display" && chmod 700 "$case_dir/run/dwm-settings-display"
printf '%s\n' 'HDMI-1 eDP-1 ' 'eDP-1 --primary --mode 1920x1200 --rate 60.00 --pos 0x0 --rotate normal' >"$(marker)"
: >"$case_dir/apply-fails"
if run_lid lid-sync >"$case_dir/out" 2>&1; then fail "$case_name: lid-sync did not fail"; fi
expect_result failed
[[ -s $(marker) ]] || fail "$case_name: the record went with the failed apply"
rm -f "$case_dir/apply-fails"
run_lid lid-sync >"$case_dir/out" 2>&1 || fail "$case_name: lid-sync failed" "$case_dir/out"
expect_applied 'eDP-1 --primary --mode 1920x1200 --rate 60.00 --pos 0x0 --rotate normal' \
	'HDMI-1 --mode 2560x1440 --rate 59.95 --pos 1920x0 --rotate normal'
[[ ! -e $(marker) ]] || fail "$case_name: the record was left behind after the apply"
# The kept-layout branch keeps it too.
printf '%s\n' 'DP-9 eDP-1 ' 'eDP-1 --primary --mode 1920x1200 --rate 60.00 --pos 0x0 --rotate normal' >"$(marker)"
printf '%s\n' 'HDMI-1 --primary --mode 2560x1440 --rate 59.95 --pos 0x0 --rotate normal' \
	'eDP-1 --mode 1920x1200 --rate 60.00 --pos 2560x240 --rotate normal' >"$case_dir/kept.conf"
: >"$case_dir/apply-fails"
if run_lid lid-sync >"$case_dir/out" 2>&1; then fail "$case_name: lid-sync (kept) did not fail"; fi
[[ -s $(marker) ]] || fail "$case_name: the record went with the failed kept layout"
rm -f "$case_dir/apply-fails"

# 18. lid-set on during a preview: deferred, and run when the preview ends.
case_name='turned on during a preview'
new_case deferred true
command cp -f "$work/closed-docked/query" "$case_dir/query"
printf '%s\n' 'eDP-1 --primary --mode 1920x1200 --rate 60.00 --pos 0x0 --rotate normal' \
	'HDMI-1 --mode 2560x1440 --rate 59.95 --pos 1920x0 --rotate normal' >"$case_dir/current"
printf 'follow_lid=false\n' >"$case_dir/config/lyona/display.conf"
mkdir -p "$case_dir/run/dwm-settings-display" && chmod 700 "$case_dir/run/dwm-settings-display"
printf 'display-1\n' >"$case_dir/run/dwm-settings-display/current"
run_lid lid-set on >"$case_dir/out" 2>&1 || fail "$case_name: lid-set on failed" "$case_dir/out"
grep -Fxq "$(printf 'lid\ttrue\tdeferred')" "$case_dir/out" || fail "$case_name: not reported as deferred" "$case_dir/out"
[[ ! -e $case_dir/applied ]] || fail "$case_name: applied under the preview"
run_lid discard display-1 >"$case_dir/out" 2>&1 || fail "$case_name: discard failed" "$case_dir/out"
for _ in $(seq 100); do
	[[ -e $case_dir/applied ]] && break
	sleep 0.05
done
expect_applied 'eDP-1 --off' 'HDMI-1 --mode 2560x1440 --rate 59.95 --pos 1920x0 --rotate normal --primary'
[[ ! -e $case_dir/run/dwm-settings-display/lid-pending ]] || fail "$case_name: the pending mark was left behind"

# ── dwm-lid-watch ────────────────────────────────────────────────────────
# dbus-monitor and udevadm follow feed files the test appends to; xprop stays
# until "x-alive" goes; the helper logs each lid-sync, and exits 75 while
# "busy" exists.
wdir=$work/watch
mkdir -p "$wdir/bin" "$wdir/run" "$wdir/drm/card1-eDP-1" "$wdir/drm/card1-HDMI-A-1"
chmod 700 "$wdir/run"
: >"$wdir/dbus-feed"
: >"$wdir/udev-feed"
: >"$wdir/x-alive"
cat >"$wdir/bin/dbus-monitor" <<'SH'
#!/bin/sh
printf '%s\n' "$*" >"$STUB_DIR/dbus-args"
exec tail -n +1 -f "$STUB_DIR/dbus-feed"
SH
cat >"$wdir/bin/udevadm" <<'SH'
#!/bin/sh
exec tail -n +1 -f "$STUB_DIR/udev-feed"
SH
cat >"$wdir/bin/xprop" <<'SH'
#!/bin/sh
while [ -e "$STUB_DIR/x-alive" ]; do sleep 0.05; done
SH
cat >"$wdir/helper" <<'SH'
#!/bin/sh
printf '%s\n' "$*" >>"$STUB_DIR/syncs"
if [ -e "$STUB_DIR/busy" ]; then printf 'lid-sync\tbusy\n'; exit 75; fi
printf 'lid-sync\tunchanged\n'
SH
chmod +x "$wdir/bin/"* "$wdir/helper"
syncs() { [[ -f $wdir/syncs ]] && wc -l <"$wdir/syncs" || echo 0; }
wait_syncs() { # N: up to 5 s for N lid-syncs
	for _ in $(seq 100); do
		[[ $(syncs) -ge $1 ]] && return 0
		sleep 0.05
	done
	fail "dwm-lid-watch: expected $1 lid-syncs, saw $(syncs)"
}
run_watch() {
	env PATH="$wdir/bin:$work/bin:$PATH" STUB_DIR="$wdir" DISPLAY=:99 XDG_RUNTIME_DIR="$wdir/run" \
		DWM_LID_WATCH_DRM_DIR="$wdir/drm" DWM_LID_WATCH_HELPER="$wdir/helper" DWM_LID_WATCH_SETTLE=0.2 DWM_LID_WATCH_RETRY=0.5 \
		"$watch"
}
run_watch &
watcher=$!
cleanup_add "kill $watcher 2>/dev/null || :"
wait_syncs 1
grep -Fq "sender='org.freedesktop.login1'" "$wdir/dbus-args" || fail 'dwm-lid-watch: not watching logind' "$wdir/dbus-args"
# A second watcher on the display exits at once.
timeout 5 env PATH="$wdir/bin:$work/bin:$PATH" STUB_DIR="$wdir" DISPLAY=:99 XDG_RUNTIME_DIR="$wdir/run" \
	DWM_LID_WATCH_DRM_DIR="$wdir/drm" DWM_LID_WATCH_HELPER="$wdir/helper" "$watch" ||
	fail 'dwm-lid-watch: a second watcher did not exit'
# Another logind property: nothing.
printf '%s\n' 'signal time=1 sender=:1.6 -> destination=(null destination) path=/org/freedesktop/login1; interface=org.freedesktop.DBus.Properties; member=PropertiesChanged' \
	'   string "BlockInhibited"' >>"$wdir/dbus-feed"
sleep 0.6
[[ $(syncs) == 1 ]] || fail "dwm-lid-watch: an unrelated property ran lid-sync ($(syncs))"
# The lid: once for a burst.
printf '%s\n' 'signal time=2 sender=:1.6 -> destination=(null destination) path=/org/freedesktop/login1; interface=org.freedesktop.DBus.Properties; member=PropertiesChanged' \
	'         string "LidClosed"' '         variant             boolean true' >>"$wdir/dbus-feed"
printf '%s\n' 'UDEV  [100.000001] change   /devices/pci0000:00/0000:00:08.1/drm/card1 (drm)' >>"$wdir/udev-feed"
wait_syncs 2
sleep 0.6
[[ $(syncs) == 2 ]] || fail "dwm-lid-watch: one burst ran lid-sync $(syncs) times, not once more"
# A monitor plugged in alone.
printf '%s\n' 'UDEV  [101.000001] change   /devices/pci0000:00/0000:00:08.1/drm/card1 (drm)' >>"$wdir/udev-feed"
wait_syncs 3
# Busy (a preview): tried again until it is not.
: >"$wdir/busy"
printf '%s\n' 'UDEV  [102.000001] change   /devices/pci0000:00/0000:00:08.1/drm/card1 (drm)' >>"$wdir/udev-feed"
wait_syncs 5
rm -f "$wdir/busy"
before=$(syncs)
wait_syncs $((before + 1))
sleep 1.2
[[ $(syncs) == $((before + 1)) ]] || fail "dwm-lid-watch: kept retrying after a sync went through ($(syncs))"
# The display goes: the watcher ends, and takes its monitors with it.
rm -f "$wdir/x-alive"
for _ in $(seq 100); do
	kill -0 "$watcher" 2>/dev/null || break
	sleep 0.05
done
! kill -0 "$watcher" 2>/dev/null || fail 'dwm-lid-watch did not end with its display'
sleep 0.2
! pgrep -f "tail -n \+1 -f $wdir/" >/dev/null || fail 'dwm-lid-watch left its monitors running'

# No built-in display (a desktop: no eDP, LVDS or DSI connector): the watcher
# exits at once, starting nothing (#579).
mkdir -p "$wdir/desktop-drm/card0-DP-1" "$wdir/desktop-drm/card0-HDMI-A-1"
rm -f "$wdir/syncs" "$wdir/dbus-args"
: >"$wdir/x-alive"
timeout 5 env PATH="$wdir/bin:$work/bin:$PATH" STUB_DIR="$wdir" DISPLAY=:98 XDG_RUNTIME_DIR="$wdir/run" \
	DWM_LID_WATCH_DRM_DIR="$wdir/desktop-drm" DWM_LID_WATCH_HELPER="$wdir/helper" "$watch" ||
	fail 'dwm-lid-watch: did not exit at once without a built-in display'
[[ ! -e $wdir/syncs && ! -e $wdir/dbus-args ]] || fail 'dwm-lid-watch: ran without a built-in display'
[[ ! -e $wdir/run/lyona-lid-watch._98.lock ]] || fail 'dwm-lid-watch: took the lock without a built-in display'
for connector in card1-LVDS-1 card0-DSI-1; do
	rm -rf "$wdir/one-drm" && mkdir -p "$wdir/one-drm/$connector"
	rm -f "$wdir/syncs"
	env PATH="$wdir/bin:$work/bin:$PATH" STUB_DIR="$wdir" DISPLAY=:97 XDG_RUNTIME_DIR="$wdir/run" \
		DWM_LID_WATCH_DRM_DIR="$wdir/one-drm" DWM_LID_WATCH_HELPER="$wdir/helper" DWM_LID_WATCH_SETTLE=0.1 \
		"$watch" &
	one=$!
	wait_syncs 1
	kill "$one" 2>/dev/null || :
	wait "$one" 2>/dev/null || :
done

# A lid-sync still running when the session ends goes with the watcher, and
# so does what it started (#579): when the display goes, and when the watcher
# is stopped (TERM or HUP at logout).
cat >"$wdir/slow-helper" <<'SH'
#!/bin/sh
printf '%s\n' "$$" >"$STUB_DIR/slow.pid"
sleep 120 &
printf '%s\n' "$!" >"$STUB_DIR/slow-child.pid"
wait
SH
chmod +x "$wdir/slow-helper"
for ending in display TERM HUP; do
	rm -f "$wdir/slow.pid" "$wdir/slow-child.pid"
	: >"$wdir/x-alive"
	env PATH="$wdir/bin:$work/bin:$PATH" STUB_DIR="$wdir" DISPLAY=:96 XDG_RUNTIME_DIR="$wdir/run" \
		DWM_LID_WATCH_DRM_DIR="$wdir/drm" DWM_LID_WATCH_HELPER="$wdir/slow-helper" DWM_LID_WATCH_SETTLE=0.1 \
		"$watch" &
	slow_watcher=$!
	cleanup_add "kill $slow_watcher 2>/dev/null || :"
	for _ in $(seq 100); do
		[[ -s $wdir/slow-child.pid ]] && break
		sleep 0.05
	done
	[[ -s $wdir/slow-child.pid ]] || fail "dwm-lid-watch ($ending): lid-sync never started"
	slow=$(cat "$wdir/slow.pid") slow_child=$(cat "$wdir/slow-child.pid")
	cleanup_add "kill $slow $slow_child 2>/dev/null || :"
	case $ending in
	display) rm -f "$wdir/x-alive" ;;
	*) kill -"$ending" "$slow_watcher" ;;
	esac
	for _ in $(seq 100); do
		kill -0 "$slow_watcher" 2>/dev/null || kill -0 "$slow" 2>/dev/null || kill -0 "$slow_child" 2>/dev/null || break
		sleep 0.05
	done
	! kill -0 "$slow_watcher" 2>/dev/null || fail "dwm-lid-watch ($ending): the watcher kept running"
	! kill -0 "$slow" 2>/dev/null || fail "dwm-lid-watch ($ending): left its lid-sync running"
	! kill -0 "$slow_child" 2>/dev/null || fail "dwm-lid-watch ($ending): left what lid-sync started running"
	wait "$slow_watcher" 2>/dev/null || :
done

# The real lid-sync, with an autorandr that hangs: it runs under timeout,
# which would put itself in a process group of its own unless --foreground.
# Stopping the watcher must still end it and autorandr (#579).
case_name='watcher stop, timed autorandr'
new_case timed true
command cp -f "$work/closed-docked/query" "$case_dir/query"
command cp -f "$work/closed-docked/current" "$case_dir/current"
cat >"$case_dir/bin/autorandr" <<'SH'
#!/bin/sh
case $1 in
--detected) echo docked-closed ;;
--change) printf '%s\n' "$$" >"$STUB_DIR/autorandr.pid"; exec sleep 120 ;;
esac
SH
chmod +x "$case_dir/bin/autorandr"
{
	printf '#!/bin/sh\n'
	printf 'exec env PATH=%q STUB_DIR=%q DISPLAY=:99 HOME=%q XDG_RUNTIME_DIR=%q XDG_CONFIG_HOME=%q XDG_STATE_HOME=%q ' \
		"$case_dir/bin:$work/bin:$PATH" "$case_dir" "$case_dir/home" "$case_dir/run" "$case_dir/config" "$case_dir/state"
	printf 'DWM_DISPLAY_SETUP=%q DWM_DISPLAY_PICOM_HELPER=%q DWM_DISPLAY_KEPT_LAYOUT=%q DWM_DPI_RESOURCES=%q ' \
		"$work/setup" "$work/picom" "$case_dir/kept.conf" "$case_dir/dpi.Xresources"
	printf 'DWM_XSETTINGS_CONFIG=%q %q "$@"\n' "$case_dir/xsettingsd.conf" "$helper"
} >"$case_dir/real-helper"
chmod +x "$case_dir/real-helper"
: >"$wdir/x-alive"
env PATH="$wdir/bin:$work/bin:$PATH" STUB_DIR="$wdir" DISPLAY=:95 XDG_RUNTIME_DIR="$wdir/run" \
	DWM_LID_WATCH_DRM_DIR="$wdir/drm" DWM_LID_WATCH_HELPER="$case_dir/real-helper" DWM_LID_WATCH_SETTLE=0.1 \
	"$watch" &
timed_watcher=$!
cleanup_add "kill $timed_watcher 2>/dev/null || :"
for _ in $(seq 200); do
	[[ -s $case_dir/autorandr.pid ]] && break
	sleep 0.05
done
[[ -s $case_dir/autorandr.pid ]] || fail "$case_name: lid-sync never ran autorandr --change"
hung=$(cat "$case_dir/autorandr.pid")
cleanup_add "kill $hung 2>/dev/null || :"
kill -TERM "$timed_watcher"
for _ in $(seq 100); do
	kill -0 "$hung" 2>/dev/null || break
	sleep 0.05
done
! kill -0 "$hung" 2>/dev/null || fail "$case_name: autorandr, run under timeout, outlived the watcher"
wait "$timed_watcher" 2>/dev/null || :

printf 'Laptop lid and built-in display: PASS\n'
