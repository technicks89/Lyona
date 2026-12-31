#!/usr/bin/env bash
# One part of "make check". The full suite runs each part on a runner of its own
# (full-suite.yml), one target at a time, so no test shares its processors with
# another.
#
# Usage: scripts/ci-part.sh PART
#          print the targets of part 1, 2 or 3, in the order of make check
#        scripts/ci-part.sh PART run
#          run them, each through scripts/run-tests; every one is run, and the
#          exit status is 1 when any failed
set -euo pipefail

# As many as full-suite.yml and scripts/ci-suite-passed.sh have
# (tests/test-ci-gates.sh).
parts=3

if [[ ! ${1:-} =~ ^[1-9]$ ]] || (($1 > parts)) || (($# > 2)) || [[ ${2:-run} != run ]]; then
	sed -n '/^# Usage:/,/^set /p' "$0" | sed '$d; s/^# \{0,1\}//' >&2
	exit 2
fi
repo=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
# shellcheck source=scripts/ci-schedule.sh
source "$repo/scripts/ci-schedule.sh"

# The Makefile's own check recipe. Every part starts with a clean build.
first=(clean all)
mapfile -t recipe < <(awk '/^check:/{f=1;next} f&&/^\t\$\(MAKE\) /{print $2} f&&!/^\t/{f=0}' "$repo/Makefile")
targets=()
for target in "${recipe[@]}"; do
	[[ " ${first[*]} " == *" $target "* ]] || targets+=("$target")
done
((${#targets[@]} > 0)) || {
	printf 'the check recipe is empty\n' >&2
	exit 1
}
schedule=$(ci_schedule "$parts" "$repo/tests/check-durations" "${targets[@]}")
mine=("${first[@]}")
for target in "${targets[@]}"; do
	! grep -Fxq "$1 $target" <<<"$schedule" || mine+=("$target")
done
if (($# == 1)); then
	printf '%s\n' "${mine[@]}"
	exit 0
fi

cd -- "$repo"
failed=()
for target in "${mine[@]}"; do
	printf '==> make %s\n' "$target"
	start=$SECONDS
	result=PASS
	scripts/run-tests make "$target" || {
		result=FAIL
		failed+=("$target")
	}
	printf '%s %s %ss\n' "$result" "$target" "$((SECONDS - start))"
done
((${#failed[@]} == 0)) || {
	printf '\n%d of %d target(s) failed: %s\n' "${#failed[@]}" "${#mine[@]}" "${failed[*]}"
	exit 1
}
