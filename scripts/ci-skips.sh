#!/usr/bin/env bash
# What a test run skipped (#631). A test that lacks something it needs prints
# "SKIP: REASON" and passes, so a package missing from CI would hide it. CI
# fails on any skip that tests/allowed-skips does not name.
#
# Usage: scripts/ci-skips.sh list LOG...
#          print the reason of each skip in the logs
#        scripts/ci-skips.sh check ARCH LOG...
#          fail, naming them, on the skips ARCH is not allowed
#        scripts/ci-skips.sh run ARCH LOG COMMAND...
#          run COMMAND, showing its output and keeping it in LOG, and fail when
#          it fails or LOG has such a skip
set -euo pipefail

usage() {
	sed -n '/^# Usage:/,/^set /p' "$0" | sed '$d; s/^# \{0,1\}//' >&2
	exit 2
}

allowed=${0%/*}/../tests/allowed-skips

# "SKIP: REASON", also after a test's name, and Python's "OK (skipped=N)".
list_skips() {
	sed -nE -e 's/^([A-Za-z0-9_.-]+: )?SKIP: +(.*)$/\2/p' \
		-e 's/^OK \((.*, )?skipped=([0-9]+)(,.*)?\)$/\2 Python test case(s)/p' -- "$@" | LC_ALL=C sort -u
}

# tests/allowed-skips has an architecture (or "any") and a reason on each line.
check_skips() {
	local arch=$1 reason unexpected=0
	shift
	while IFS= read -r reason; do
		if grep -Fxq -e "any $reason" -e "$arch $reason" -- "$allowed"; then
			printf 'Skipped, as expected: %s\n' "$reason"
		else
			printf 'Skipped, but not in tests/allowed-skips for %s: %s\n' "$arch" "$reason" >&2
			unexpected=1
		fi
	done < <(list_skips "$@")
	return "$unexpected"
}

(($# >= 2)) || usage
mode=$1
shift
case $mode in
list) list_skips "$@" ;;
check | run)
	arch=$1
	shift
	[[ $arch =~ ^(x86_64|aarch64)$ ]] || usage
	if [[ $mode == check ]]; then
		(($# >= 1)) || usage
		check_skips "$arch" "$@"
	else
		(($# >= 2)) || usage
		log=$1
		shift
		status=0
		"$@" 2>&1 | tee -- "$log" || status=${PIPESTATUS[0]}
		check_skips "$arch" "$log" || ((status != 0)) || status=1
		exit "$status"
	fi
	;;
*) usage ;;
esac
