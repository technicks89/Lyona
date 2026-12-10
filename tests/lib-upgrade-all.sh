# shellcheck shell=bash
# shellcheck disable=SC2016 # stub bodies are written literally
# shellcheck disable=SC2154 # work, bin and test_name come from the sourcing test
#
# Shared by the lyona-upgrade-all tests (#563, #564): fake tools on PATH, a
# private HOME and XDG_CONFIG_HOME, and assertions on the commands run.
# Source after lib.sh, make_workspace and the root check; needs $bin.

log=$work/log
sudo_log=$work/sudo-log
out=$work/out
fake=$work/fake
# Tools in a folder the user cannot write: as pacman or the AUR installs
# them, in /usr/bin. Self-updating steps leave these to the system step.
sysbin=$work/sysbin
mkdir -p "$fake" "$work/home"
# Extra NAME=VALUE pairs for the next run (VIRTUAL_ENV and the like).
extra_env=()

# A fresh set of fake tools and config for each case.
reset() {
	[[ ! -d $sysbin ]] || chmod 700 "$sysbin"
	rm -rf "$fake" "$sysbin" "${work:?}/xdg" "${work:?}/home" "$log" "$out" "$sudo_log" "${work:?}/sudo-cached"
	mkdir -p "$fake" "$sysbin" "$work/xdg/lyona" "$work/home"
	: >"$log"
	extra_env=()
	# sudo records itself, then runs the command with the fake PATH. Its own
	# cache check (-N -n -v) and sudo -k (#581) go to $sudo_log instead; the
	# check says nothing is cached unless $work/sudo-cached exists.
	sudo_stub
}

sudo_stub() {
	{
		printf '#!/bin/sh
'
		printf 'case "$*" in
'
		printf '"-N -n -v") printf "%%s\\n" "sudo -N -n -v" >>"%s"; [ -e "%s" ]; exit ;;
' "$sudo_log" "$work/sudo-cached"
		printf '"-k") printf "%%s\\n" "sudo -k" >>"%s"; exit 0 ;;
' "$sudo_log"
		printf 'esac
'
		printf 'printf "%%s\n" "${0##*/}${*:+ $*}" >>"%s"
' "$log"
		printf 'case $1 in -v) exit 0 ;; -E) shift ;; esac; exec "$@"
'
	} >"$fake/sudo"
	chmod +x "$fake/sudo"
}

# tool NAME [BODY]: a fake that logs "NAME ARGS" and then runs BODY.
tool() {
	tool_in "$fake" "$@"
}

# system_tool NAME [BODY]: the same, in the read-only system folder.
system_tool() {
	chmod 700 "$sysbin"
	tool_in "$sysbin" "$@"
	chmod 555 "$sysbin"
}

tool_in() {
	local dir=$1 name=$2
	{
		printf '#!/bin/sh\n'
		printf 'printf "%%s\\n" "${0##*/}${*:+ $*}" >>"%s"\n' "$log"
		printf '%s\n' "${3:-}"
	} >"$dir/$name"
	chmod +x "$dir/$name"
}

config() {
	cat >"$work/xdg/lyona/upgrade-all.toml"
}

# run ARGS...: the program, in a clean environment; sets $status.
run() {
	status=0
	/usr/bin/env -i HOME="$work/home" XDG_CONFIG_HOME="$work/xdg" PATH="$fake:$sysbin" \
		LYONA_UPGRADE_ALL_TEST_ROOT_PATH="$fake:$sysbin" "${extra_env[@]}" \
		"$bin" --no-ask-retry --notify-end never "$@" </dev/null >"$out" 2>&1 || status=$?
}

expect_status() {
	[[ $status -eq $1 ]] && return 0
	printf '%s: expected exit %s, got %s\n' "$test_name" "$1" "$status" >&2
	lyona_show_file "$out"
	exit 1
}

# expect_log LINE...: the log is exactly these lines, in order.
expect_log() {
	local expected
	expected=$(printf '%s\n' "$@")
	[[ $(cat "$log") == "$expected" ]] && return 0
	printf '%s: commands differ\n  expected:\n%s\n  actual:\n%s\n' "$test_name" \
		"$(printf '%s\n' "$@" | sed 's/^/    /')" "$(sed 's/^/    /' "$log")" >&2
	lyona_show_file "$out"
	exit 1
}

check_json() {
	tool lyona-update "case \$1 in check) printf '%s\\n' '$1' ;; esac"
}

# listed_available WHERE: how many of the steps catalog.cpp marks Implemented
# with WHERE ("phase 3b, #565") --list-steps (in $out) lists as available.
# The phase stays in the catalog; the list says what a step updates (#582).
listed_available() {
	local name count=0
	while IFS= read -r name; do
		grep -q "^$name"$'\tavailable\t' "$out" && count=$((count + 1))
	done < <(sed -n 's/^\t\t{"\([a-z0-9_]*\)", Coverage::Implemented, "'"$1"'"},$/\1/p' \
		"$repo/lyona-upgrade-all/src/catalog.cpp")
	printf '%s\n' "$count"
}
