#!/usr/bin/env bash
# Whether the full suite passed for a commit (#631): build-iso.yml runs this
# before it builds a release. Every job below must have succeeded in a run of
# full-suite.yml with target "check", at that commit or at one with the same
# files (a pull request's branch and the squash merge of it have the same tree).
# Several runs count together, so one failed job can be run again by itself; of
# several results for a job, the one that finished last counts. A cancelled job is
# no result, unless it ran for ten minutes or longer: GitHub also cancels a job
# that hangs until its time limit, and every limit in full-suite.yml is longer.
#
# Usage: GH_REPO=OWNER/NAME scripts/ci-suite-passed.sh COMMIT
# Needs gh, with a token that can read the repository's contents and Actions.
set -euo pipefail

commit=${1:-}
[[ $commit =~ ^[0-9a-f]{40}$ && -n ${GH_REPO:-} ]] || {
	printf 'usage: GH_REPO=OWNER/NAME %s COMMIT\n' "${0##*/}" >&2
	exit 2
}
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
runs=$(gh api "repos/$GH_REPO/actions/workflows/full-suite.yml/runs?per_page=100" --paginate \
	--jq '.workflow_runs[] | "\(.updated_at) \(.id) \(.head_sha)"' | LC_ALL=C sort -r) || {
		printf '::error::Could not look up the full suite runs.\n'
		exit 1
	}

# The run changed last comes first: a job run again keeps the run it was in, so
# neither a run's number nor its creation says which result is newer. No job of a
# run finished after the run's last change, so older runs need no look once every
# job has a result that is newer than that.
declare -A result=() finished=() same_tree=(["$commit"]=1)
while read -r updated run head; do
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
	jobs=$(gh api "repos/$GH_REPO/actions/runs/$run/jobs?filter=all&per_page=100" --paginate \
		--jq '.jobs[] | select(.conclusion == ("success", "failure", "timed_out") or
			(.conclusion == "cancelled" and .started_at != null and
				(.completed_at | fromdate) - (.started_at | fromdate) >= 600)) |
			"\(.completed_at) \(.conclusion) \(.name)"') || {
			printf '::error::Could not look up the jobs of full suite run %s.\n' "$run"
			exit 1
		}
	while read -r completed conclusion job; do
		[[ -n $job && $completed > ${finished[$job]:-} ]] || continue
		finished[$job]=$completed
		result[$job]="$conclusion $run"
	done <<<"$jobs"
done <<<"$runs"

missing=0
for job in "${wanted[@]}"; do
	if [[ ${result[$job]:-} == success\ * ]]; then
		printf 'Passed: %s (run %s)\n' "$job" "${result[$job]#* }"
	elif [[ -n ${result[$job]:-} ]]; then
		printf '::error::The newest full suite result for %s is a failure (%s): %s (run %s)\n' "${commit:0:12}" "${result[$job]%% *}" "$job" "${result[$job]#* }"
		missing=1
	else
		printf '::error::The full suite has not passed for %s: %s\n' "${commit:0:12}" "$job"
		missing=1
	fi
done
((missing == 0)) || printf 'Run "Full suite (manual)" on this commit with its default choices, then start the release again.\n'
exit "$missing"
