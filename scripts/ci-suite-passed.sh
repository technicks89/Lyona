#!/usr/bin/env bash
# Whether the full suite passed for a commit (#631): build-iso.yml runs this
# before it builds a release. Every job below must have succeeded in a run of
# full-suite.yml with target "check", at that commit or at one with the same
# files (a pull request's branch and the squash merge of it have the same tree).
# Several runs count together, so one failed job can be run again by itself.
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
	"make check (xorg)"
	"make check (xlibre)"
	"make check (aarch64)"
	"display helper security (root, disposable container)"
	"update helper backups (root, disposable container)"
	"clang build"
)

tree_of() { gh api "repos/$GH_REPO/git/commits/$1" --jq .tree.sha; }

tree=$(tree_of "$commit") || {
	printf '::error::Could not look up commit %s.\n' "$commit"
	exit 1
}
runs=$(gh api "repos/$GH_REPO/actions/workflows/full-suite.yml/runs?status=completed&per_page=100" --paginate \
	--jq '.workflow_runs[] | "\(.id) \(.head_sha)"') || {
		printf '::error::Could not look up the full suite runs.\n'
		exit 1
	}

declare -A passed=() same_tree=(["$commit"]=1)
while read -r run head; do
	[[ -n $run ]] || continue
	if [[ -z ${same_tree[$head]:-} ]]; then
		# A commit that is gone cannot be compared, so it does not count.
		if [[ $(tree_of "$head" 2>/dev/null || :) == "$tree" ]]; then
			same_tree[$head]=1
		else
			same_tree[$head]=0
		fi
	fi
	[[ ${same_tree[$head]} == 1 ]] || continue
	jobs=$(gh api "repos/$GH_REPO/actions/runs/$run/jobs?per_page=100" \
		--jq '.jobs[] | select(.conclusion == "success") | .name') || {
			printf '::error::Could not look up the jobs of full suite run %s.\n' "$run"
			exit 1
		}
	while IFS= read -r job; do
		[[ -z $job ]] || passed[$job]=$run
	done <<<"$jobs"
done <<<"$runs"

missing=0
for job in "${wanted[@]}"; do
	if [[ -n ${passed[$job]:-} ]]; then
		printf 'Passed: %s (run %s)\n' "$job" "${passed[$job]}"
	else
		printf '::error::The full suite has not passed for %s: %s\n' "${commit:0:12}" "$job"
		missing=1
	fi
done
((missing == 0)) || printf 'Run "Full suite (manual)" on this commit with its default choices, then start the release again.\n'
exit "$missing"
