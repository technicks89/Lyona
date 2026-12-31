#!/bin/sh
# Covers scripts/webapp-launch: the general web-app dispatcher, and its
# special-cased ChatGPT hotkey compatibility path (Super+A prefers an
# installed native desktop app; scripts/dwm-quickshell-launcher launches
# this script only as the fallback, with DWM_CHATGPT_WEB_FALLBACK=1 set so
# the fallback doesn't call back into the launcher and recurse).

set -eu

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"
make_workspace

home=$work/home
apps=$home/.local/share/applications
mkdir -p "$apps"

native_log=$work/native.log
browser_log=$work/browser.log

stub_command xdg-settings <<'SH'
#!/bin/sh
[ "${DWM_TEST_XDG_FAIL:-0}" != 1 ] || exit 1
printf '%s\n' "${DWM_TEST_BROWSER_DESKTOP:-helium.desktop}"
SH

cat >"$work/bin/dwm-quickshell-launcher" <<SH
#!/bin/sh
printf '%s\n' "\$*" >>"$native_log"
SH
chmod +x "$work/bin/dwm-quickshell-launcher"

cat >"$work/bin/test-browser" <<SH
#!/bin/sh
printf '%s\n' "\$*" >>"$browser_log"
SH
chmod +x "$work/bin/test-browser"
# A browser at a path containing a space -- the case an unquoted `$(...)`
# in the original one-liner would have word-split.
ln -s "$work/bin/test-browser" "$work/bin/test browser"

cat >"$apps/helium.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Test Browser
Exec=$work/bin/test-browser %U
DESKTOP

cat >"$apps/brave-quoted.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Quoted Test Browser
Exec="$work/bin/test browser" %U
DESKTOP

cat >"$apps/brave-escaped.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Escaped Test Browser
Exec=$work/bin/test\\ browser %U
DESKTOP

stub_command flatpak <<'SH'
#!/bin/sh
SH
cat >"$apps/brave-wrapper.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Wrapped Test Browser
Exec=flatpak run com.example.Browser %U
DESKTOP

run_webapp() {
	# Never the browsers this computer has.
	HOME="$home" PATH="$work/bin:/usr/bin:/bin" XDG_DATA_DIRS="$work/system-share" \
		"$repo/scripts/webapp-launch" "$@"
}

# ── the ChatGPT hotkey path: native-first, web only as an explicit fallback ──

run_webapp https://chatgpt.com
assert_line "$native_log" 'launch-chatgpt'
assert_no_file "$browser_log" 'a bare chatgpt.com launch must prefer the native helper'

run_webapp https://chatgpt.com/
assert_equals 2 "$(grep -Fxc 'launch-chatgpt' "$native_log")" \
	'the trailing-slash form must also route natively'
assert_no_file "$browser_log"

# Extra arguments mean this isn't the plain hotkey invocation -- go straight
# to the browser, since the native desktop app takes no arguments.
run_webapp https://chatgpt.com --incognito
assert_line "$browser_log" '--app=https://chatgpt.com --incognito'
assert_equals 2 "$(grep -Fxc 'launch-chatgpt' "$native_log")" \
	'an argument-bearing call must not also touch the native helper'

# The fallback env guard: what dwm-quickshell-launcher itself sets when the
# native app isn't installed. Must not recurse back into the launcher.
DWM_CHATGPT_WEB_FALLBACK=1 run_webapp https://chatgpt.com --new-window
assert_line "$browser_log" '--app=https://chatgpt.com --new-window'
assert_equals 2 "$(grep -Fxc 'launch-chatgpt' "$native_log")" \
	'the fallback guard must skip the native helper entirely'

# A partial installation without the native-first helper still opens the web app.
mv "$work/bin/dwm-quickshell-launcher" "$work/dwm-quickshell-launcher.disabled"
run_webapp https://chatgpt.com/
assert_line "$browser_log" '--app=https://chatgpt.com/'
mv "$work/dwm-quickshell-launcher.disabled" "$work/bin/dwm-quickshell-launcher"

# ── ordinary web apps: always the browser, never the ChatGPT special case ──

run_webapp https://example.com --incognito
assert_line "$browser_log" '--app=https://example.com --incognito'

DWM_TEST_XDG_FAIL=1 run_webapp https://example.net
assert_line "$browser_log" '--app=https://example.net'

# ── Exec= line parsing: quoted and backslash-escaped paths ──

DWM_TEST_BROWSER_DESKTOP=brave-quoted.desktop run_webapp https://quoted.example
assert_line "$browser_log" '--app=https://quoted.example'

DWM_TEST_BROWSER_DESKTOP=brave-escaped.desktop run_webapp https://escaped.example
assert_line "$browser_log" '--app=https://escaped.example'

# ── non-http(s) URL schemes ──

run_webapp file:///home/user/dashboard.html
assert_line "$browser_log" '--app=file:///home/user/dashboard.html'

run_webapp mailto:user@example.com
assert_line "$browser_log" '--app=mailto:user@example.com'

# ── rejections ──

# #629: a browser that cannot be given --app opens the page the ordinary way.
stub_command xdg-open <<SH
#!/bin/sh
[ "\${DWM_TEST_OPEN_FAIL:-0}" != 1 ] || exit 3
printf '%s\n' "\$*" >>"$work/open.log"
SH
stub_command notify-send <<SH
#!/bin/sh
printf '%s\n' "\$*" >>"$work/notify.log"
SH
DWM_TEST_BROWSER_DESKTOP=brave-wrapper.desktop run_webapp https://wrapped.example 2>"$work/wrapper.err"
assert_contains "$work/wrapper.err" 'unsupported browser wrapper'
assert_line "$work/open.log" 'https://wrapped.example'
mv "$apps/helium.desktop" "$work/helium.aside"
DWM_TEST_BROWSER_DESKTOP=librewolf.desktop run_webapp https://gemini.example --new-window
assert_line "$work/open.log" 'https://gemini.example'
sed 's/^Name=.*/Name=Chromium/' "$work/helium.aside" >"$apps/chromium.desktop"
DWM_TEST_BROWSER_DESKTOP=librewolf.desktop run_webapp https://chromium.example
assert_line "$browser_log" '--app=https://chromium.example'
# A wrapped browser that is not the default does not keep it from one that works.
cp "$apps/brave-wrapper.desktop" "$apps/helium.desktop"
DWM_TEST_BROWSER_DESKTOP=librewolf.desktop run_webapp https://beside-wrapper.example 2>/dev/null
assert_line "$browser_log" '--app=https://beside-wrapper.example'
rm "$apps/helium.desktop"
mkdir -p "$work/system-share/applications"
mv "$apps/chromium.desktop" "$work/system-share/applications/"
DWM_TEST_BROWSER_DESKTOP=librewolf.desktop run_webapp https://system.example
assert_line "$browser_log" '--app=https://system.example'
rm "$work/system-share/applications/chromium.desktop"
mv "$work/helium.aside" "$apps/helium.desktop"
# A default browser that is gone, and one whose entry was left behind.
DWM_TEST_BROWSER_DESKTOP=chromium.desktop run_webapp https://gone.example
assert_line "$browser_log" '--app=https://gone.example'
printf '[Desktop Entry]\nType=Application\nName=Gone\nExec=%s/gone %%U\n' "$work" >"$apps/chromium.desktop"
DWM_TEST_BROWSER_DESKTOP=chromium.desktop run_webapp https://stale.example
assert_line "$browser_log" '--app=https://stale.example'
rm "$apps/chromium.desktop"
mv "$apps/helium.desktop" "$work/helium.aside"
if DWM_TEST_OPEN_FAIL=1 DWM_TEST_BROWSER_DESKTOP=librewolf.desktop run_webapp https://none.example 2>"$work/none.err"; then
	fail 'webapp-launch reported success although nothing opened the page'
fi
assert_contains "$work/notify.log" 'No browser could open the page https://none.example'
DWM_TEST_BROWSER_DESKTOP=librewolf.desktop run_webapp HTTPS://Upper.example/Path
assert_line "$work/open.log" 'HTTPS://Upper.example/Path'
# Only a web page goes to the default browser: xdg-open would start any program
# for another kind of address.
if DWM_TEST_BROWSER_DESKTOP=librewolf.desktop run_webapp file:///home/user/page.html 2>"$work/file.err"; then
	fail 'webapp-launch reported success for an address nothing opened'
fi
assert_contains "$work/notify.log" 'No browser could open the page file:///home/user/page.html'
if grep -Fq 'file:' "$work/open.log"; then fail 'webapp-launch gave a file to xdg-open'; fi
mv "$work/helium.aside" "$apps/helium.desktop"

if run_webapp 2>"$work/missing.err"; then
	fail 'webapp-launch accepted a missing URL'
fi
assert_contains "$work/missing.err" 'usage: webapp-launch URL'

for invalid_url in '' chatgpt.com 'https://' 'https:///' 'https://chatgpt.com/bad path'; do
	if run_webapp "$invalid_url" 2>"$work/invalid.err"; then
		fail "webapp-launch accepted invalid URL: $invalid_url"
	fi
	assert_contains "$work/invalid.err" 'invalid web app URL'
done

# ── the launcher's own recursion guard ──

assert_contains "$repo/scripts/dwm-quickshell-launcher" \
	'DWM_CHATGPT_WEB_FALLBACK=1 webapp-launch https://chatgpt.com'

# ── webapp-create writes a spec-quoted Exec line (Sync Sprint 12 S12-18) ──
#
# The expected lines were checked against GLib: its key-file reader and shell
# parser give back exactly the URL as one argument.
create_home=$work/create-home
mkdir -p "$create_home"
check_exec() { # URL EXPECTED-EXEC
	HOME=$create_home "$repo/scripts/webapp-create" create 'Quote Test' "$1" '' launcher-x >/dev/null
	actual=$(sed -n 's/^Exec=//p' "$create_home/.local/share/applications/quote-test.desktop")
	[ "$actual" = "$2" ] || fail "webapp-create wrote Exec=$actual for $1, expected Exec=$2"
}
check_exec 'https://example.com/' 'launcher-x https://example.com/'
# Without a browser of its own, it starts with the launcher Lyona has.
HOME=$create_home "$repo/scripts/webapp-create" create 'Default Test' https://example.com/ '' >/dev/null
assert_line "$create_home/.local/share/applications/default-test.desktop" 'Exec=webapp-launch https://example.com/'
[ -x "$repo/scripts/webapp-launch" ] || fail 'there is no webapp-launch'
check_exec 'https://example.com/?a=1&b=2' 'launcher-x "https://example.com/?a=1&b=2"'
# shellcheck disable=SC2016 # literal $ and backquote, the characters under test
check_exec 'https://e.com/$x"y`z' 'launcher-x "https://e.com/\\$x\\"y\\`z"'
check_exec 'https://e.com/%20' 'launcher-x https://e.com/%%20'
check_exec 'https://e.com/back\slash' 'launcher-x "https://e.com/back\\\\slash"'
# The wget fallback, like curl's, fetches the icon over HTTPS only.
grep -Fq 'wget -q --https-only' "$repo/scripts/webapp-create" ||
	fail 'webapp-create fetches icons with wget without --https-only'

# Exercise both downloader branches without using the network or host curl.
for downloader in curl wget; do
	download_bin="$work/download-$downloader"
	mkdir -p "$download_bin"
	for utility in mkdir tr sed cat rm; do
		ln -s "$(command -v "$utility")" "$download_bin/$utility"
	done
	cat >"$download_bin/$downloader" <<'SH'
#!/bin/sh
while [ "$#" -gt 0 ]; do
	case "$1" in
	-o | -O)
		shift
		printf 'downloaded bytes' >"$1"
		;;
	esac
	shift
done
exit "${DOWNLOAD_STATUS:?}"
SH
	chmod +x "$download_bin/$downloader"
	for status in 0 1; do
		PATH="$download_bin" HOME="$create_home" DOWNLOAD_STATUS=$status \
			"$repo/scripts/webapp-create" create 'Icon Test' 'https://example.com' \
			'https://example.com/icon.png' launcher-x >"$work/icon.out" 2>&1 ||
			fail "webapp-create failed with $downloader status $status"
		icon_file="$create_home/.local/share/icons/icon-test.png"
		desktop_file="$create_home/.local/share/applications/icon-test.desktop"
		if [ "$status" = 0 ]; then
			[ -s "$icon_file" ] || fail "$downloader success lost the icon"
			assert_line "$desktop_file" "Icon=$icon_file"
		else
			[ ! -e "$icon_file" ] || fail "$downloader failure left a partial icon"
			assert_line "$desktop_file" 'Icon='
			assert_contains "$work/icon.out" 'continuing without an icon'
		fi
	done
done

printf 'Legacy ChatGPT web-app compatibility: PASS\n'
