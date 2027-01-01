#!/usr/bin/env bash
# Whether the full suite passed for a commit (#631): build-iso.yml runs this
# before it builds a release. Every job below must have succeeded in a run of
# full-suite.yml with target "check", at that commit or at one with the same
# files (a pull request's branch and the squash merge of it have the same tree).
# Several runs count together, so one failed job can be run again by itself; of
# several results for a job, the one that finished last counts. A cancelled job is
# no result, unless it ran for ten minutes or longer: GitHub also cancels a job
# that hangs until its time limit, and every limit in full-suite.yml is longer.
# The suite build-iso.yml runs itself counts too: its jobs are named
# "full-suite / JOB" there.
#
# Usage: GH_REPO=OWNER/NAME scripts/ci-suite-passed.sh [--wait MINUTES] COMMIT
# Exits 0 when every job passed, 1 when one failed or GitHub could not be asked,
# and 3 when there is no result for one: the suite has to run. With --wait, a
# run of full-suite.yml in progress that can still supply what is missing is
# waited for, for that long; one that is not done by then is exit 1.
# Needs gh, with a token that can read the repository's contents and Actions.
set -euo pipefail

usage() {
	printf 'usage: GH_REPO=OWNER/NAME %s [--wait MINUTES] COMMIT\n' "${0##*/}" >&2
	exit 2
}
wait_minutes=0 level=error
if [[ ${1:-} == --wait ]]; then
	[[ ${2:-} =~ ^[0-9]{1,3}$ ]] || usage
	wait_minutes=$((10#$2)) level=notice
	shift 2
fi
commit=${1:-}
[[ $# == 1 && $commit =~ ^[0-9a-f]{40}$ && -n ${GH_REPO:-} ]] || usage
wanted=(
	"make check (xorg, part 1)"
	"make check (xorg, part 2)"
	"make check (xorg, part 3)"
	"make check (xlibre, part 1)"
	"make check (xlibre, part 2)"
	"make check (xlibre, part 3)"
	"make check (aarch64, part 1)"
	"make check (aarch64, part 2)"
	"make check (aarch64, part 3)"
	"display helper security (root, disposable container)"
	"update helper backups (root, disposable container)"
	"clang build"
)

tree_of() { gh api "repos/$GH_REPO/git/commits/$1" --jq .tree.sha; }

tree=$(tree_of "$commit") || {
	printf '::error::Could not look up commit %s.\n' "$commit"
	exit 1
}

# runs_of WORKFLOW: "CHANGED ID COMMIT STATUS WORKFLOW" for each run.
runs_of() {
	gh api "repos/$GH_REPO/actions/workflows/$1/runs?per_page=100" --paginate \
		--jq ".workflow_runs[] | \"\\(.updated_at) \\(.id) \\(.head_sha) \\(.status) $1\""
}

# read_results: each job's newest result, and the jobs a run in progress has
# still to finish.
# The run changed last comes first: a job run again keeps the run it was in, so
# neither a run's number nor its creation says which result is newer. No job of a
# run finished after the run's last change, so older runs need no look once every
# job has a result that is newer than that.
declare -A result=() finished=() pending=() same_tree=(["$commit"]=1)
read_results() {
	local runs own updated run head state workflow older job jobs completed conclusion listed
	result=() finished=() pending=()
	if ! runs=$(runs_of full-suite.yml) || ! own=$(runs_of build-iso.yml); then
		printf '::error::Could not look up the full suite runs.\n'
		return 1
	fi
	while read -r updated run head state workflow; do
		[[ -n $run ]] || continue
		older=1
		for job in "${wanted[@]}"; do [[ ${finished[$job]:-} > $updated ]] || older=0; done
		((older == 0)) || break
		if [[ -z ${same_tree[$head]:-} ]]; then
			# A commit that is gone cannot be compared, so it does not count.
			if [[ $(tree_of "$head" 2>/dev/null || :) == "$tree" ]]; then
				same_tree[$head]=1
			else
				same_tree[$head]=0
			fi
		fi
		[[ ${same_tree[$head]} == 1 ]] || continue
		# Every attempt, also of a run being run again: the latest alone leaves out
		# that a job failed before its cancelled or unfinished rerun.
		# shellcheck disable=SC2016 # jq's variable, not the shell's
		jobs=$(gh api "repos/$GH_REPO/actions/runs/$run/jobs?filter=all&per_page=100" --paginate \
			--jq '.jobs[] | (.name | ltrimstr("full-suite / ")) as $name |
				if (.conclusion | IN("success", "failure", "timed_out")) or
					(.conclusion == "cancelled" and .started_at != null and
						(.completed_at | fromdate) - (.started_at | fromdate) >= 600)
				then "\(.completed_at) \(.conclusion) \($name)"
				elif .conclusion == null then "- unfinished \($name)"
				else "- other \($name)" end') || {
				printf '::error::Could not look up the jobs of full suite run %s.\n' "$run"
				return 1
			}
		listed=0
		while read -r completed conclusion job; do
			[[ -n $job ]] || continue
			listed=1
			case $conclusion in
			other) ;;
			# Not a release's own suite: that release waits for this one to end.
			unfinished) [[ $workflow != full-suite.yml || $state == completed ]] || pending[$job]=$run ;;
			*)
				[[ $completed > ${finished[$job]:-} ]] || continue
				finished[$job]=$completed
				result[$job]="$conclusion $run"
				;;
			esac
		done <<<"$jobs"
		# One that has only just been started has no jobs yet.
		if ((listed == 0)) && [[ $workflow == full-suite.yml && $state != completed ]]; then
			for job in "${wanted[@]}"; do pending[$job]=$run; done
		fi
	done < <(printf '%s\n%s\n' "$runs" "$own" | LC_ALL=C sort -r)
}

deadline=$((SECONDS + wait_minutes * 60)) errors=0 told=''
# Until the next look, and never past the deadline.
pause() { timeout "$((deadline > SECONDS ? deadline - SECONDS : 1))" sleep "${LYONA_SUITE_POLL:-120}" || :; }
while :; do
	if ! read_results; then
		# While it waits, one failed answer does not end a release.
		if [[ -z $told ]] || ((++errors >= 5 || SECONDS >= deadline)); then exit 1; fi
		pause
		continue
	fi
	errors=0 failed=0 missing=0 open=''
	for job in "${wanted[@]}"; do
		case ${result[$job]:-} in
		success\ *) ;;
		*)
			if [[ -n ${pending[$job]:-} ]]; then
				open=${pending[$job]}
			elif [[ -n ${result[$job]:-} ]]; then
				failed=1
			else
				missing=1
			fi
			;;
		esac
	done
	# A failure that is not being run again is final, whatever else still runs.
	if ((failed != 0 || missing != 0 || SECONDS >= deadline)) || [[ -z $open ]]; then break; fi
	[[ $told == "$open" ]] || printf 'Waiting for full suite run %s: https://github.com/%s/actions/runs/%s\n' "$open" "$GH_REPO" "$open"
	told=$open
	pause
done

for job in "${wanted[@]}"; do
	if [[ ${result[$job]:-} == success\ * ]]; then
		printf 'Passed: %s (run %s)\n' "$job" "${result[$job]#* }"
	elif [[ -n ${pending[$job]:-} ]]; then
		printf '::%s::The full suite is still running for %s: %s (run %s)\n' "$level" "${commit:0:12}" "$job" "${pending[$job]}"
	elif [[ -n ${result[$job]:-} ]]; then
		printf '::error::The newest full suite result for %s is a failure (%s): %s (run %s)\n' "${commit:0:12}" "${result[$job]%% *}" "$job" "${result[$job]#* }"
	else
		printf '::%s::The full suite has not passed for %s: %s\n' "$level" "${commit:0:12}" "$job"
	fi
done
if ((failed != 0)); then
	printf 'Run the failed job again, or "Full suite (manual)" on this commit with its default choices, then start the release again.\n'
	exit 1
elif ((missing != 0)); then
	[[ $level == notice ]] || printf 'Run "Full suite (manual)" on this commit with its default choices, then start the release again.\n'
	exit 3
elif [[ -n $open ]]; then
	printf '::error::Full suite run %s is not done. Start the release again when it is.\n' "$open"
	exit 1
fi
