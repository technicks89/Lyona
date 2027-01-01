#!/usr/bin/env bash
set -euo pipefail

# What stops a run or a release that would only look green (#631):
# - scripts/ci-skips.sh fails on a skipped test that tests/allowed-skips does
#   not name;
# - scripts/ci-suite-passed.sh, before a release, wants every job of the full
#   suite green for the same files;
# - scripts/ci-archlinuxarm-image.sh refuses a root filesystem signed too long
#   ago.
# With stubs for gh, curl, gpg and docker: no network, no container.

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"
make_workspace
mkdir -p "$work/bin"

# ── skips ─────────────────────────────────────────────────────────────────
skips=$repo/scripts/ci-skips.sh
kak='the real Kakoune case (kak is not installed)'
arm='shellcheck is not packaged for aarch64; the x86_64 job runs it'
printf '%s\n' "SKIP: $kak" 'Something: PASS' >"$work/fine.log"
printf 'test-x: SKIP: Xvfb is unavailable\n' >"$work/bad.log"
printf 'Ran 9 tests in 1s\n\nOK (skipped=2)\n' >"$work/python.log"
printf 'printf "SKIP: quoted"\nLYONA_SKIP=1\nOK\n' >"$work/none.log"
[[ $("$skips" list "$work/bad.log" "$work/python.log") == $'2 Python test case(s)\nXvfb is unavailable' ]] ||
	fail "the skips were listed as: $("$skips" list "$work/bad.log" "$work/python.log")"
[[ -z $("$skips" list "$work/none.log") ]] || fail 'a line that is no skip was listed'
"$skips" check x86_64 "$work/fine.log" >/dev/null || fail 'an allowed skip was refused'
"$skips" check aarch64 "$work/none.log" || fail 'a log without skips was refused'
for log in bad python; do
	if "$skips" check x86_64 "$work/$log.log" >"$work/out" 2>&1; then fail "the skips of $log.log passed"; fi
	grep -Fq 'not in tests/allowed-skips for x86_64' "$work/out" || fail "the refusal says: $(cat "$work/out")"
done
printf 'SKIP: %s\n' "$arm" >"$work/arm.log"
"$skips" check aarch64 "$work/arm.log" >/dev/null || fail "aarch64's own skip was refused"
if "$skips" check x86_64 "$work/arm.log" >/dev/null 2>&1; then fail "aarch64's skip passed on x86_64"; fi
# The command's own failure, a refused skip, and a clean run.
status=0
"$skips" run x86_64 "$work/run.log" sh -c 'echo shown; exit 3' >"$work/out" 2>&1 || status=$?
[[ $status == 3 ]] || fail "a command that failed with 3 gave $status"
for log in out run.log; do
	grep -Fxq shown "$work/$log" || fail "the command's output is not in $log"
done
status=0
"$skips" run x86_64 "$work/run.log" echo 'SKIP: python tkinter is unavailable' >/dev/null 2>&1 || status=$?
[[ $status == 1 ]] || fail "a run with a refused skip gave $status"
"$skips" run x86_64 "$work/run.log" true || fail 'a clean run failed'
# A log that cannot be read, or was not written whole, is no clean run.
if "$skips" check x86_64 "$work/no-such.log" >/dev/null 2>&1; then fail 'a missing log passed'; fi
mkdir "$work/tee"
# shellcheck disable=SC2016 # the stub's own argument
printf '#!/bin/sh\ncat >"$2"\nexit 1\n' >"$work/tee/tee"
chmod +x "$work/tee/tee"
if PATH="$work/tee:$PATH" "$skips" run x86_64 "$work/run.log" echo shown >/dev/null 2>&1; then
	fail 'a log that was cut short passed'
fi
status=0
PATH="$work/tee:$PATH" "$skips" run x86_64 "$work/run.log" sh -c 'exit 3' >/dev/null 2>&1 || status=$?
[[ $status == 3 ]] || fail "a command that failed with 3, its log cut short, gave $status"
# Each allowed reason is one a test or the Makefile still prints.
while read -r _ reason; do
	# shellcheck disable=SC2016 # as the Makefile has it
	pattern=${reason//aarch64;/'$$(uname -m);'}
	grep -rFq -e "SKIP: $reason" -e "SKIP: $pattern" "$repo/tests" "$repo/Makefile" --exclude="${0##*/}" ||
		fail "tests/allowed-skips names a skip nothing prints: $reason"
done < <(grep -Ev '^(#|$)' "$repo/tests/allowed-skips")
# Every test that exits 77 says why in that form.
while IFS= read -r file; do
	grep -q 'SKIP: ' "$file" || fail "${file#"$repo"/} skips without a SKIP: line"
done < <(grep -lE 'exit 77|SystemExit\(77\)' "$repo"/tests/*.sh "$repo"/tests/*.py)

# So does a test that leaves out a part of itself: ci-skips.sh reads no other form.
if grep -nE '(printf|echo|print\().*[Ss]kipping ' "$repo"/tests/*.sh "$repo"/tests/*.py | grep -v "/${0##*/}:"; then
	fail 'a test says it skips something without a SKIP: line'
fi

# ── the release gate ──────────────────────────────────────────────────────
# gh api, with the JSON GitHub answers and the query given to --jq run on it: a
# commit is the file commit-SHA; the runs are the file runs and, only with
# --paginate, the second page runs-2; a run's jobs are jobs-ID and, only with
# filter=all, those of its earlier attempts, jobs-ID-earlier. The releases' own
# runs are the file own-runs, when there is one. A missing file is a failed
# lookup, and so is asking for completed runs only: that hides a run while a job
# of it runs again. Each time the runs are asked for, the file next, when there
# is one, is run first: what changed on GitHub meanwhile.
cat >"$work/bin/gh" <<'STUB'
#!/bin/sh
path=$2 query=. paginate=
shift 2
while [ $# -gt 0 ]; do
	case $1 in
	--jq) query=$2 && shift ;;
	--paginate) paginate=1 ;;
	*) exit 9 ;;
	esac
	shift
done
case $path in
*/git/commits/*) set -- "$STUB_DIR/commit-${path##*/}" ;;
*status=*) exit 9 ;;
*/workflows/build-iso.yml/runs*)
	if [ -f "$STUB_DIR/own-runs" ]; then
		set -- "$STUB_DIR/own-runs"
	else
		echo '{"workflow_runs": []}' | jq -r "$query"
		exit
	fi
	;;
*/workflows/full-suite.yml/runs*)
	if [ -f "$STUB_DIR/next" ]; then STUB_DIR=$STUB_DIR sh "$STUB_DIR/next"; fi
	set -- "$STUB_DIR/runs"
	if [ -n "$paginate" ] && [ -f "$STUB_DIR/runs-2" ]; then set -- "$@" "$STUB_DIR/runs-2"; fi
	;;
*/actions/runs/*/jobs*)
	run=${path%/jobs*}
	set -- "$STUB_DIR/jobs-${run##*/}"
	case $path in *filter=all*) [ ! -f "$1-earlier" ] || set -- "$@" "$1-earlier" ;; esac
	;;
*) exit 9 ;;
esac
exec jq -r "$query" "$@"
STUB
chmod +x "$work/bin/gh"
here=$(printf '1%.0s' {1..40}) branch=$(printf '2%.0s' {1..40}) other=$(printf '3%.0s' {1..40}) gone=$(printf '4%.0s' {1..40})
passed() { env PATH="$work/bin:$PATH" STUB_DIR="$work" GH_REPO=owner/lyona "$repo/scripts/ci-suite-passed.sh" "${1:-$here}" >"$work/out" 2>&1; }
# gate STATUS [MINUTES]: what a release asks first, which may wait, gives STATUS.
gate() {
	local status=0
	env PATH="$work/bin:$PATH" STUB_DIR="$work" GH_REPO=owner/lyona LYONA_SUITE_POLL=0.1 \
		timeout 30 "$repo/scripts/ci-suite-passed.sh" --wait "${2:-9}" "$here" >"$work/out" 2>&1 || status=$?
	[[ $status == "$1" ]] || fail "the gate gave $status, not $1: $(cat "$work/out")"
}
# "ID COMMIT [MINUTE [STATUS]]" lines, and "CONCLUSION JOB[@MINUTE[+RAN]]" lines, as
# GitHub's JSON. A run changed last, and a job finished, at that minute: without
# one, the run's number, and the argument or 10. The job ran for RAN minutes, or 1.
runs_json() {
	jq -Rn '{workflow_runs: [inputs | split(" ") |
		{id: (.[0] | tonumber), head_sha: .[1], status: (.[3] // "completed"),
			updated_at: "2027-01-01T00:\(.[2] // .[0]):30Z"}]}'
}
jobs_json() {
	jq -Rn --arg minute "${1:-10}" '{jobs: [inputs | capture("^(?<conclusion>[a-z_]+) (?<name>[^@]*)(@(?<at>[0-9]+)([+](?<ran>[0-9]+))?)?$") |
		"2027-01-01T00:\(.at // $minute):00Z" as $end | (.ran // "1" | tonumber * 60) as $ran |
		if .conclusion == "running" then {conclusion: null, name, completed_at: null, started_at: $end}
		else {conclusion, name, completed_at: $end, started_at: ($end | fromdate - $ran | todate)} end]}'
}
echo '{"tree": {"sha": "tree-a"}}' | tee "$work/commit-$here" >"$work/commit-$branch"
echo '{"tree": {"sha": "tree-b"}}' >"$work/commit-$other"
all='make check (xorg, part 1)
make check (xorg, part 2)
make check (xorg, part 3)
make check (xlibre, part 1)
make check (xlibre, part 2)
make check (xlibre, part 3)
make check (aarch64, part 1)
make check (aarch64, part 2)
make check (aarch64, part 3)
display helper security (root, disposable container)
update helper backups (root, disposable container)
clang build'
green="success ${all//$'\n'/$'\n'success }"
jobs_json <<<"$green" >"$work/jobs-10"
runs_json <<<"10 $here" >"$work/runs"
passed || fail "a green suite at the commit was refused: $(cat "$work/out")"
printf '10 %s\n' "$gone" "$branch" | runs_json >"$work/runs"
passed || fail "a green suite for the same files was refused: $(cat "$work/out")"
printf '10 %s\n' "$gone" "$other" | runs_json >"$work/runs"
if passed; then fail 'a green suite for other files was accepted'; fi
# The green run can be past the first page of runs.
runs_json <<<"10 $here" >"$work/runs-2"
passed || fail "a green suite on the second page of runs was refused: $(cat "$work/out")"
rm "$work/runs-2"
runs_json </dev/null >"$work/runs"
if passed; then fail 'a commit with no suite was accepted'; fi
grep -Fq 'Full suite (manual)' "$work/out" || fail "the refusal does not say what to run: $(cat "$work/out")"
# One job missing, or there but not green, is refused and named; a second run
# can supply it.
runs_json <<<"10 $here" >"$work/runs"
for conclusion in missing failure cancelled skipped; do
	sed -e "s/^success \(make check (xlibre, part 2)\)/$conclusion \1/" -e '/^missing /d' <<<"$green" | jobs_json >"$work/jobs-10"
	if passed; then fail "a suite whose XLibre job is $conclusion was accepted"; fi
	grep -Fq ': make check (xlibre, part 2)' "$work/out" || fail "the $conclusion job is not named: $(cat "$work/out")"
done
jobs_json 11 <<<'success make check (xlibre, part 2)' >"$work/jobs-11"
printf '%s\n' "11 $branch" "10 $here" | runs_json >"$work/runs"
passed || fail "two runs together were refused: $(cat "$work/out")"
# The newest result counts: a job that failed after it had passed is refused,
# until it passes again. A cancelled one says nothing either way.
for conclusion in failure timed_out; do
	jobs_json 12 <<<"$conclusion clang build" >"$work/jobs-12"
	jobs_json <<<"$green" >"$work/jobs-10"
	printf '%s\n' "12 $here" "10 $here" | runs_json >"$work/runs"
	if passed; then fail "a job with a newer $conclusion was accepted"; fi
	grep -Fq 'clang build (run 12)' "$work/out" || fail "the refusal does not name the run: $(cat "$work/out")"
	printf '%s\n' "13 $here" "12 $here" "10 $here" | runs_json >"$work/runs"
	jobs_json 13 <<<'success clang build' >"$work/jobs-13"
	passed || fail "a job that passed again was refused: $(cat "$work/out")"
	# Run again by itself, it keeps its older run, which GitHub lists later.
	jobs_json <<<"${green/%success clang build/success clang build@20}" >"$work/jobs-10"
	jobs_json 12 <<<"${green/%success clang build/$conclusion clang build}" >"$work/jobs-12"
	printf '%s\n' "12 $here" "10 $here 20" | runs_json >"$work/runs"
	passed || fail "a job run again in an older run was refused: $(cat "$work/out")"
	jobs_json <<<"${green/%success clang build/$conclusion clang build@20}" >"$work/jobs-10"
	jobs_json 12 <<<"$green" >"$work/jobs-12"
	if passed; then fail "a $conclusion on running a job again was accepted"; fi
	jobs_json <<<"$green" >"$work/jobs-10"
done
jobs_json 12 <<<'cancelled clang build' >"$work/jobs-12"
printf '%s\n' "12 $here" "10 $here" | runs_json >"$work/runs"
passed || fail "a cancelled job took a green one away: $(cat "$work/out")"
# One that hung until its time limit is reported as cancelled too.
jobs_json 12 <<<'cancelled clang build@12+9' >"$work/jobs-12"
passed || fail "a job cancelled after 9 minutes took a green one away: $(cat "$work/out")"
jobs_json 12 <<<'cancelled clang build@12+10' >"$work/jobs-12"
if passed; then fail 'a job that ran until its time limit was ignored'; fi
grep -Fq 'is a failure (cancelled): clang build (run 12)' "$work/out" || fail "the refusal does not say why: $(cat "$work/out")"
jobs_json 12 <<<'cancelled clang build' >"$work/jobs-12"
# Not when it was run again after a failure: that still is its newest result.
jobs_json 12 <<<'failure clang build' >"$work/jobs-12-earlier"
if passed; then fail 'a cancelled rerun hid the failure before it'; fi
grep -Fq 'clang build (run 12)' "$work/out" || fail "the refusal does not name the run: $(cat "$work/out")"
rm "$work/jobs-12-earlier"
# Older runs are not looked up once every job has its result.
printf '%s\n' "10 $here" "9 $here 09" | runs_json >"$work/runs"
passed || fail "a run that is not needed was looked up: $(cat "$work/out")"
printf '%s\n' "11 $branch" "10 $here" | runs_json >"$work/runs"
# A lookup that fails is no pass.
rm "$work/jobs-11"
if passed; then fail 'a failed job lookup passed'; fi
rm "$work/runs"
if passed; then fail 'a failed run lookup passed'; fi
if passed main; then fail 'a name was accepted as a commit'; fi

# What a release asks before it starts the suite itself: 0 is a pass, 3 is no
# result, so run it, and 1 stops the release.
runs_json </dev/null >"$work/runs"
gate 3
if grep -Fq '::error::' "$work/out"; then fail "no result yet is reported as an error: $(cat "$work/out")"; fi
runs_json <<<"10 $here" >"$work/runs"
jobs_json <<<"$green" >"$work/jobs-10"
gate 0
jobs_json <<<"${green/%success clang build/failure clang build}" >"$work/jobs-10"
gate 1
grep -Fq 'is a failure (failure): clang build (run 10)' "$work/out" || fail "the refusal says: $(cat "$work/out")"
# A cancelled suite, or a run of one target, is no result.
jobs_json <<<"${green//success /cancelled }" >"$work/jobs-10"
gate 3
jobs_json <<<'success make check-docs (xorg, part 1)' >"$work/jobs-10"
gate 3
# One in progress is waited for, and its result is used; also when it has no jobs
# yet, and when the job it runs again had failed.
running=${green/%success clang build/running clang build}
for before in '' "$running" "$running"$'\nfailure clang build'; do
	for after in success:0 failure:1 cancelled:3; do
		runs_json <<<"10 $here 10 in_progress" >"$work/runs"
		jobs_json <<<"$before" >"$work/jobs-10"
		if [[ -z $before ]]; then echo '{"jobs": []}' >"$work/jobs-10"; fi
		runs_json <<<"10 $here 20" >"$work/runs-done"
		jobs_json 20 <<<"${green/%success clang build/${after%:*} clang build}" >"$work/jobs-done"
		# Done the third time it is looked up.
		cat >"$work/next" <<'NEXT'
echo x >>"$STUB_DIR/asked"
[ "$(wc -l <"$STUB_DIR/asked")" -lt 3 ] || { cp "$STUB_DIR/runs-done" "$STUB_DIR/runs"; cp "$STUB_DIR/jobs-done" "$STUB_DIR/jobs-10"; }
NEXT
		gate "${after#*:}"
		[[ $(wc -l <"$work/asked") == 3 ]] || fail "the gate asked $(wc -l <"$work/asked") times, not 3"
		[[ $(grep -Fc 'Waiting for full suite run 10:' "$work/out") == 1 ]] || fail "the wait is not said once: $(cat "$work/out")"
		rm "$work/asked" "$work/next"
	done
done
# It gives up after its time, and does not run a second suite beside that one.
runs_json <<<"10 $here 10 in_progress" >"$work/runs"
jobs_json <<<"$running" >"$work/jobs-10"
gate 1 0
grep -Fq 'run 10 is not done' "$work/out" || fail "giving up says: $(cat "$work/out")"
# Not waited for: a job that failed, whatever else still runs; a run that cannot
# supply what is missing; one for other files.
jobs_json <<<"${running/#success/failure}" >"$work/jobs-10"
gate 1
jobs_json <<<'running make check-docs (xorg, part 1)' >"$work/jobs-10"
gate 3
printf '10 %s 10 in_progress\n' "$other" | runs_json >"$work/runs"
gate 3
# A lookup that fails while it waits is tried again, but not for ever.
runs_json <<<"10 $here 10 in_progress" >"$work/runs"
jobs_json <<<"$running" >"$work/jobs-10"
runs_json <<<"10 $here 20" >"$work/runs-done"
jobs_json 20 <<<"$green" >"$work/jobs-done"
cat >"$work/next" <<'NEXT'
echo x >>"$STUB_DIR/asked"
case $(wc -l <"$STUB_DIR/asked") in
2) rm "$STUB_DIR/jobs-10" ;;
3) cp "$STUB_DIR/runs-done" "$STUB_DIR/runs"; cp "$STUB_DIR/jobs-done" "$STUB_DIR/jobs-10" ;;
esac
NEXT
gate 0
rm "$work/asked"
runs_json <<<"10 $here 10 in_progress" >"$work/runs"
jobs_json <<<"$running" >"$work/jobs-10"
# shellcheck disable=SC2016 # the stub expands them
printf '%s\n' 'echo x >>"$STUB_DIR/asked"' '[ "$(wc -l <"$STUB_DIR/asked")" -lt 2 ] || rm -f "$STUB_DIR/jobs-10"' >"$work/next"
gate 1
[[ $(wc -l <"$work/asked") == 6 ]] || fail "failed lookups were tried $(wc -l <"$work/asked") times"
rm "$work/asked" "$work/next"
# The suite a release ran itself counts, here and for the next release, and is
# never waited for: that release would wait for this one.
own=${green//success /success full-suite / }
runs_json </dev/null >"$work/runs"
runs_json <<<"20 $here 20 in_progress" >"$work/own-runs"
{
	echo "$own"
	printf 'running %s\n' full-suite-passed build-iso
} | jobs_json 20 >"$work/jobs-20"
passed || fail "a release's own suite was refused: $(cat "$work/out")"
jobs_json 20 <<<"${own/%success full-suite \/ clang build/skipped full-suite \/ clang build}" >"$work/jobs-20"
if passed; then fail "a release's own suite without the clang build was accepted"; fi
jobs_json 20 <<<"${own//success /running }" >"$work/jobs-20"
gate 3
rm "$work/own-runs"
# The jobs it wants are the ones full-suite.yml has.
workflow=$repo/.github/workflows/full-suite.yml
while IFS= read -r job; do
	# shellcheck disable=SC2016 # GitHub's expressions, not the shell's
	name=$(sed -E -e 's/make check \(x[a-z]*, part [0-9]\)/make ${{ inputs.target }} (${{ matrix.x_server }}, part ${{ matrix.part }})/' \
		-e 's/make check \(aarch64, part [0-9]\)/make ${{ inputs.target }} (aarch64, part ${{ matrix.part }})/' <<<"$job")
	grep -Fxq "    name: $name" "$workflow" || fail "full-suite.yml has no job named $job"
	grep -Fq "\"$job\"" "$repo/scripts/ci-suite-passed.sh" || fail "a release does not wait for $job"
done <<<"$all"
# A job that is cancelled at its time limit has run for the ten minutes that make
# it a failure.
while read -r limit; do
	((limit > 10)) || fail "full-suite.yml has a time limit of $limit minutes, too short to tell from a cancelled job"
done < <(sed -n 's/^ *timeout-minutes: *//p' "$workflow")

# ── the parts of make check ───────────────────────────────────────────────
# The workflow and the release check have every part, and the parts together have
# every target once, after a build of their own.
parts=$(sed -n 's/^parts=//p' "$repo/scripts/ci-part.sh")
list=$(seq -s ', ' "$parts")
[[ $(grep -Fc "'[$list]'" "$workflow") == 2 ]] || fail "full-suite.yml does not run parts $list in both of its suite jobs"
for server in xorg xlibre aarch64; do
	[[ $(grep -Fc "make check ($server, part " "$repo/scripts/ci-suite-passed.sh") == "$parts" ]] ||
		fail "a release does not wait for $parts parts on $server"
done
for ((part = 1; part <= parts; part++)); do
	"$repo/scripts/ci-part.sh" "$part" >"$work/part"
	[[ $(head -n 2 "$work/part" | tr '\n' ' ') == 'clean all ' ]] || fail "part $part does not start with a clean build"
	tail -n +3 "$work/part"
done >"$work/parts"
# shellcheck disable=SC2016 # make's variable, not the shell's
sed -n '/^check:/,/^$/s/^\t$(MAKE) //p' "$repo/Makefile" | grep -vx -e clean -e all | LC_ALL=C sort >"$work/recipe"
[[ $(wc -l <"$work/recipe") -gt 150 ]] || fail 'the check recipe was not read'
LC_ALL=C sort "$work/parts" | cmp - "$work/recipe" || fail 'the parts are not make check, each target once'
for wrong in '' 0 "$((parts + 1))" x; do
	if "$repo/scripts/ci-part.sh" "$wrong" >/dev/null 2>&1; then fail "part '$wrong' was accepted"; fi
done
# Run, each target is, also after one that failed, which fails the part.
mkdir -p "$work/tree/scripts" "$work/tree/tests"
cp "$repo/scripts/ci-part.sh" "$repo/scripts/ci-schedule.sh" "$work/tree/scripts/"
printf 'check:\n' >"$work/tree/Makefile"
# shellcheck disable=SC2016 # make's variable, not the shell's
printf '\t$(MAKE) %s\n' clean all check-a check-b check-c check-d >>"$work/tree/Makefile"
cat >"$work/tree/scripts/run-tests" <<'STUB'
#!/bin/sh
echo "$2" >>"$STUB_RAN"
[ "$2" != "$STUB_FAILS" ]
STUB
chmod +x "$work/tree/scripts/run-tests"
run_part() { env STUB_RAN="$work/ran" STUB_FAILS="$1" "$work/tree/scripts/ci-part.sh" 1 run >"$work/out" 2>&1; }
run_part none || fail "a part that passed failed: $(cat "$work/out")"
rm "$work/ran"
if run_part all; then fail 'a part with a failed target passed'; fi
[[ $(tr '\n' ' ' <"$work/ran") == 'clean all check-a check-d ' ]] || fail "the part ran: $(cat "$work/ran")"
grep -Fxq '1 of 4 target(s) failed: all' "$work/out" || fail "the failed target is not named: $(cat "$work/out")"

# ── the Arch Linux ARM root filesystem's age ──────────────────────────────
cat >"$work/bin/curl" <<'STUB'
#!/bin/sh
while [ $# -gt 1 ]; do
	[ "$1" != -o ] || out=$2
	shift
done
case $out in
*.md5) printf '%s  %s\n' "$(printf data | md5sum | cut -d' ' -f1)" ArchLinuxARM-aarch64-latest.tar.gz >"$out" ;;
*) printf data >"$out" ;;
esac
STUB
cat >"$work/bin/gpg" <<'STUB'
#!/bin/sh
case "$*" in
*--verify*) printf '[GNUPG:] VALIDSIG X %s 0 0 4 0 1 10 00 68B3537F39A313B3E574D06777193F152BDBE6A6\n' "$STUB_SIGNED" ;;
esac
STUB
printf '#!/bin/sh\nexit 0\n' >"$work/bin/docker"
chmod +x "$work/bin/curl" "$work/bin/gpg" "$work/bin/docker"
image() { # DAYS_AGO [NAME=VALUE]
	env PATH="$work/bin:$PATH" HOSTTYPE=aarch64 RUNNER_TEMP="$work/runner" STUB_SIGNED="$(date -u -d "$1 days ago" +%F)" \
		${2:+"$2"} "$repo/scripts/ci-archlinuxarm-image.sh" >"$work/out" 2>&1
}
image 300 || fail "a root filesystem signed 300 days ago was refused: $(cat "$work/out")"
if image 400; then fail 'a root filesystem signed 400 days ago was accepted'; fi
grep -Fq '400 days ago; the limit is 365' "$work/out" || fail "the refusal says: $(cat "$work/out")"
image 400 ALARM_MAX_AGE_DAYS=500 || fail "ALARM_MAX_AGE_DAYS did not raise the limit: $(cat "$work/out")"
if image 1 ALARM_MAX_AGE_DAYS=never; then fail 'a limit that is no number was accepted'; fi

printf 'CI gates: PASS\n'
