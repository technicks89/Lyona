#!/bin/sh
set -eu

# Runs every QML unit test, tests/qml/tst_*.qml, under Qt's qmltestrunner on
# the offscreen platform. They test the pure JavaScript and QML helpers
# (DwmStateWindows.js's workspace split, #550, the overview filter, the
# protocol parsers and others) with no display and no Quickshell. Before this
# target nothing ran them. qmltestrunner comes with qt6-declarative, the
# qml-development package group that check-quickshell-qml already needs.

repo=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)

# Qt 6's own bin directories first; qmltestrunner prints no version to check.
find_qmltestrunner() {
	for candidate in qmltestrunner-qt6 \
		"$(qmake6 -query QT_INSTALL_BINS 2>/dev/null || :)/qmltestrunner" \
		/usr/lib64/qt6/bin/qmltestrunner /usr/lib/qt6/bin/qmltestrunner \
		/usr/lib/*/qt6/bin/qmltestrunner qmltestrunner; do
		command -v "$candidate" >/dev/null 2>&1 || continue
		printf '%s\n' "$candidate"
		return 0
	done
	return 1
}

runner=$(find_qmltestrunner) || {
	printf 'qml unit: no Qt 6 qmltestrunner found; install qt6-declarative\n' >&2
	exit 1
}

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

cd "$repo"
failed=
count=0
for test_file in tests/qml/tst_*.qml; do
	[ -f "$test_file" ] || continue
	count=$((count + 1))
	status=0
	QT_QPA_PLATFORM=offscreen timeout --signal=TERM --kill-after=5 120 \
		"$runner" -input "$test_file" >"$work/out" 2>&1 || status=$?
	totals=$(grep -E '^Totals: ' "$work/out" || :)
	# A run with no Totals line, or one with failures, fails even at exit 0.
	case $totals in
	*" 0 failed,"*) ;;
	*) [ "$status" -ne 0 ] || status=1 ;;
	esac
	if [ "$status" -ne 0 ]; then
		printf 'qml unit: %s FAILED (exit %s)\n' "$test_file" "$status" >&2
		grep -E '^(FAIL!|   (Actual|Expected|Loc)|QWARN)' "$work/out" >&2 || tail -20 "$work/out" >&2
		failed="$failed $test_file"
	else
		printf 'qml unit: %s: %s\n' "$test_file" "${totals#Totals: }"
	fi
done

[ "$count" -gt 0 ] || {
	printf 'qml unit: no tests/qml/tst_*.qml files found\n' >&2
	exit 1
}
[ -z "$failed" ] || {
	printf 'qml unit: failed:%s\n' "$failed" >&2
	exit 1
}
printf 'QML unit tests: PASS (%s files)\n' "$count"
