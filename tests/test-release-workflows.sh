#!/usr/bin/env bash
set -euo pipefail

# The release workflows' own scripts, taken from the YAML and run against stub
# gh and lyona-release: .github/workflows/build-iso.yml checks the channel
# against config.mk VERSION and refuses a tag at another commit, then releases
# through scripts/lyona-release as a pre-release; promote-releases.yml, run by
# hand for a tag, makes a main release a normal one (never a beta), and the
# latest only when nothing newer is.

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"
make_workspace
python3 -c 'import yaml' 2>/dev/null || {
	printf 'SKIP: PyYAML is unavailable\n'
	exit 77
}

build_workflow=$repo/.github/workflows/build-iso.yml
promote_workflow=$repo/.github/workflows/promote-releases.yml

# step WORKFLOW NAME OUT: one step's run script.
step() {
	python3 - "$1" "$2" "$3" <<'PY'
import sys, yaml
workflow, name, out = sys.argv[1:]
doc = yaml.safe_load(open(workflow))
for job in doc["jobs"].values():
    for s in job["steps"]:
        if s.get("name") == name:
            open(out, "w").write(s["run"])
            sys.exit(0)
sys.exit(f"no step named {name!r} in {workflow}")
PY
}

# The shape: a manual run asking beta or main, and a manual promotion of one tag.
python3 - "$build_workflow" "$promote_workflow" <<'PY' || fail 'a workflow does not have the expected triggers'
import sys, yaml
build = yaml.safe_load(open(sys.argv[1]))
promote = yaml.safe_load(open(sys.argv[2]))
# PyYAML reads the bare key "on" as True.
trigger = build[True]["workflow_dispatch"]["inputs"]["channel"]
assert trigger["type"] == "choice" and trigger["options"] == ["beta", "main"], trigger
assert "tag" not in build[True]["workflow_dispatch"]["inputs"], "the tag is still an input"
assert "schedule" not in promote[True], "promotion must not run on a schedule"
assert promote[True]["workflow_dispatch"]["inputs"]["tag"]["required"] is True, promote[True]
# The ISO workflow's own token only reads (the release uses RELEASE_TOKEN);
# promotion edits a release with the workflow's token.
assert build["permissions"]["contents"] == "read", build["permissions"]
assert promote["permissions"]["contents"] == "write"
jobs = build["jobs"]
assert list(jobs) == ["authorize", "full-suite-passed", "build-iso", "build-aarch64-iso", "build-rpi-image", "sign", "release"], list(jobs)
# A green full suite first (#631), with a token that only reads.
fs = jobs["full-suite-passed"]
assert fs["needs"] == "authorize" and fs["permissions"] == {"contents": "read", "actions": "read"}, fs
assert fs["steps"][-1]["run"] == 'scripts/ci-suite-passed.sh "$GITHUB_SHA"', fs["steps"]
bi, sg, rl = jobs["build-iso"], jobs["sign"], jobs["release"]
steps = [s.get("name") for s in bi["steps"]]
# The build runs the repository's code and freshly synced packages: a
# read-only token, and it neither signs nor publishes (GHSA-xfhv-7h9c-m966).
assert bi["permissions"] == {"contents": "read"}, bi["permissions"]
assert "Sign the release files" not in steps and "Create the tag and the release" not in steps, steps
assert steps.index("Check the version and the tag") < steps.index("Check the release archive") < steps.index("Build ISO"), steps
uploads = [s["with"]["name"] for s in bi["steps"] if s.get("uses", "").startswith("actions/upload-artifact@")]
assert uploads == ["lyona-iso-${{ env.TAG }}", "lyona-source-${{ env.TAG }}"], uploads
# One line: a container job maps only a multi-line path's first line from the
# host's runner.temp, so the ISO landed in a subdirectory of the artifact.
iso_up = next(s for s in bi["steps"] if s.get("with", {}).get("name") == "lyona-iso-${{ env.TAG }}")
assert iso_up["with"]["path"] == "${{ runner.temp }}/iso-artifact", iso_up["with"]["path"]
assert iso_up["with"]["if-no-files-found"] == "error", iso_up["with"]
assert bi["outputs"] == {"version": "${{ steps.check.outputs.version }}", "tag": "${{ steps.check.outputs.tag }}"}, bi.get("outputs")
# Signed releases (D-31), in their own job: the only one with the OIDC token,
# running no repository code (no checkout, no run script, only pinned actions),
# on build-iso's files.
for name, job in jobs.items():
    if name != "sign":
        assert "id-token" not in (job.get("permissions") or {}), name
assert sg["permissions"] == {"contents": "read", "id-token": "write", "attestations": "write"}, sg["permissions"]
builds = ["build-iso", "build-aarch64-iso", "build-rpi-image"]
assert sg["needs"] == builds and "container" not in sg and "environment" not in sg, sg
# ARM5-01: the aarch64 images build natively on the arm64 runner, after the
# version and tag check, with a read-only token, no environment and no secret:
# they can neither sign nor publish. A release needs every build, and no build
# may be skipped or allowed to fail: one release carries both architectures or
# none (#53).
for name in ("build-aarch64-iso", "build-rpi-image"):
    job = jobs[name]
    assert job["runs-on"] == "ubuntu-24.04-arm", (name, job["runs-on"])
    assert job["needs"] == "build-iso", (name, job["needs"])
    assert job["permissions"] == {"contents": "read"} and "environment" not in job and "container" not in job, job
    assert "secrets." not in str(job), name
    assert "scripts/ci-release-aarch64.sh" in str(job["steps"]), name
    assert "--privileged" in str(job["steps"]), name
for name, job in jobs.items():
    assert "if" not in job and not job.get("continue-on-error"), f"{name} may be skipped or fail silently"
    for st in job["steps"]:
        assert "if" not in st and not st.get("continue-on-error"), f"{name}: {st.get('name')} may be skipped or fail silently"
aarch64_uploads = [s["with"]["name"] for n in ("build-aarch64-iso", "build-rpi-image") for s in jobs[n]["steps"] if s.get("uses", "").startswith("actions/upload-artifact@")]
assert aarch64_uploads == ["lyona-iso-aarch64-${{ needs.build-iso.outputs.tag }}", "lyona-rpi-${{ needs.build-iso.outputs.tag }}"], aarch64_uploads
for n, art in (("build-aarch64-iso", "aarch64-iso"), ("build-rpi-image", "rpi-image")):
    up = next(s for s in jobs[n]["steps"] if s.get("uses", "").startswith("actions/upload-artifact@"))
    assert up["with"]["path"] == "${{ runner.temp }}/" + art and up["with"]["if-no-files-found"] == "error", up["with"]
for st in sg["steps"]:
    assert "run" not in st and "uses" in st, st
    assert not st["uses"].startswith("actions/checkout@"), st
    assert len(st["uses"].split("@")[1]) == 40, f"not pinned to a commit: {st['uses']}"
sign = next(st for st in sg["steps"] if st.get("name") == "Sign the release files")
assert sign["uses"].startswith("actions/attest-build-provenance@") and sign.get("id") == "sign", sign
for subject in ("iso/*.iso", "iso-aarch64/*.iso", "rpi/*.img.xz", "source/lyona-*.tar.gz"):
    assert subject in sign["with"]["subject-path"], subject
bundle_up = [st for st in sg["steps"] if st["uses"].startswith("actions/upload-artifact@")]
assert bundle_up and bundle_up[0]["with"]["path"] == "${{ steps.sign.outputs.bundle-path }}", bundle_up
# The release publishes the signed files: after the signing, with the bundle.
assert rl["needs"] == builds + ["sign"], rl["needs"]
assert rl["permissions"] == {"contents": "read"}, rl["permissions"]
publish = next(st for st in rl["steps"] if st.get("name") == "Create the tag and the release")
assert '--bundle "${bundle[0]}"' in publish["run"], publish["run"]
assert "--architecture x86_64 --architecture aarch64" in publish["run"], publish["run"]
# Both container images pinned by digest.
import re
for name in ("build-iso", "release"):
    image = jobs[name]["container"]["image"]
    assert re.fullmatch(r"archlinux:base-devel@sha256:[0-9a-f]{64}", image), (name, image)
assert bi["container"]["image"] == rl["container"]["image"], "the two jobs use different images"
# Only admins and maintainers: both workflows start with the authorize job, and
# their work waits for it.
for wf in (build, promote):
    assert "authorize" in wf["jobs"], wf["jobs"].keys()
assert build["jobs"]["build-iso"]["needs"] == ["authorize", "full-suite-passed"]
assert build["jobs"]["release"]["needs"] == builds + ["sign"]
assert promote["jobs"]["promote"]["needs"] == "authorize"
# The tag is created with the release environment's admin token, and only in
# the release step; the build checks early that the token exists.
job = build["jobs"]["release"]
assert job["environment"] == "release", job.get("environment")
assert build["jobs"]["build-iso"]["environment"] == "release"
release_step = [s for s in job["steps"] if s.get("name") == "Create the tag and the release"][0]
assert release_step["env"]["GH_TOKEN"] == "${{ secrets.RELEASE_TOKEN }}", release_step.get("env")
assert job["env"]["GH_TOKEN"] == "${{ github.token }}", "the other steps must keep the workflow's own token"
bi = build["jobs"]["build-iso"]
assert bi["env"]["GH_TOKEN"] == "${{ github.token }}", "the build keeps the workflow's own token"
assert bi["env"]["RELEASE_TOKEN_SET"] == "${{ secrets.RELEASE_TOKEN != '' }}", bi["env"]
assert "secrets.RELEASE_TOKEN }}" not in str(bi["steps"]), "the build must not hold the admin token"
# The container jobs' steps are bash scripts; a container defaults to sh.
for name in ("build-iso", "release"):
    assert build["jobs"][name]["defaults"]["run"]["shell"] == "bash", name
PY
step "$build_workflow" 'Check the version and the tag' "$work/check.sh"
step "$build_workflow" 'Create the tag and the release' "$work/release.sh"
step "$build_workflow" 'Checksum ISO' "$work/checksum.sh"
step "$build_workflow" 'Build the aarch64 ISO' "$work/build-aarch64.sh"
step "$build_workflow" 'Checksum the aarch64 ISO' "$work/checksum-aarch64.sh"
step "$build_workflow" 'Build the Raspberry Pi image' "$work/build-rpi.sh"
step "$build_workflow" 'Checksum the Raspberry Pi image' "$work/checksum-rpi.sh"
step "$promote_workflow" 'Promote the release' "$work/promote.sh"
step "$build_workflow" 'Allow only admins and maintainers' "$work/authorize.sh"
step "$promote_workflow" 'Allow only admins and maintainers' "$work/authorize-promote.sh"
cmp -s "$work/authorize.sh" "$work/authorize-promote.sh" || fail 'the two workflows check who may run them differently'
if command -v shellcheck >/dev/null 2>&1; then
	for script in check release checksum promote authorize build-aarch64 checksum-aarch64 build-rpi checksum-rpi; do
		shellcheck -s bash "$work/$script.sh" || fail "the $script step does not pass shellcheck"
	done
fi
# The ISO is built outside the checkout, before the tag exists.
# shellcheck disable=SC2016 # the literal text in the workflow
grep -Fq 'scripts/build-lyona-arch-iso.sh --output "$RUNNER_TEMP/iso"' "$build_workflow" ||
	fail 'the ISO is not built outside the checkout'
python3 - "$build_workflow" <<'PY' || fail 'the version check does not come before the build dependencies'
import sys, yaml
steps = [s.get("name") for s in yaml.safe_load(open(sys.argv[1]))["jobs"]["build-iso"]["steps"]]
assert steps.index("Check the version and the tag") < steps.index("Install build dependencies"), steps
PY

# ---- who may run them -------------------------------------------------------
# gh api repos/R/collaborators/ACTOR/permission --jq .role_name: STUB_ROLE, or a
# failure when it is "error".
cat >"$work/bin/gh" <<'EOF'
#!/bin/sh
[ "$STUB_ROLE" != error ] || exit 1
printf '%s\n' "$STUB_ROLE"
EOF
chmod +x "$work/bin/gh"
authorize() { env PATH="$work/bin:$PATH" STUB_ROLE="$1" GH_REPO=owner/lyona ACTOR=someone bash "$work/authorize.sh" >"$work/authorize.out" 2>&1; }
for role in admin maintain; do
	authorize "$role" || fail "a repository $role was refused: $(cat "$work/authorize.out")"
done
for role in write triage read none error ''; do
	if authorize "$role"; then fail "a repository '$role' was allowed to release"; fi
done
grep -Fq "Only the repository's admins and maintainers" "$work/authorize.out" ||
	fail "a refusal does not say who may release: $(cat "$work/authorize.out")"

# ---- the version and tag check ----------------------------------------------
cat >"$work/bin/gh" <<'EOF'
#!/bin/sh
# gh api repos/:owner/:repo/commits/TAG --jq .sha: STUB_TAG_SHA, or "head" for
# the checkout's own HEAD; GitHub's 422 for a missing tag when it is unset, and
# a server error when it is "error".
if [ -z "${STUB_TAG_SHA:-}" ]; then
	printf 'gh: No commit found for SHA: v0 (HTTP 422)\n' >&2
	exit 1
elif [ "$STUB_TAG_SHA" = error ]; then
	printf 'gh: Bad Gateway (HTTP 502)\n' >&2
	exit 1
fi
if [ "$STUB_TAG_SHA" = head ]; then git rev-parse HEAD; else printf '%s\n' "$STUB_TAG_SHA"; fi
EOF
chmod +x "$work/bin/gh"
checkout=$work/checkout
mkdir -p "$checkout/notes"
git -C "$checkout" init -q
: >"$checkout/notes/release.md"
check() { # CHANNEL VERSION [NOTES]
	printf 'VERSION = %s\n' "$2" >"$checkout/config.mk"
	git -C "$checkout" add -A
	git -C "$checkout" -c user.name=t -c user.email=t@example.invalid commit -q -m "v$2" --allow-empty
	: >"$work/github-env"
	: >"$work/github-output"
	mkdir -p "$work/runner-temp"
	(cd "$checkout" && env PATH="$work/bin:$PATH" CHANNEL="$1" NOTES="${3:-}" GITHUB_ENV="$work/github-env" \
		GITHUB_OUTPUT="$work/github-output" \
		RUNNER_TEMP="$work/runner-temp" \
		RELEASE_TOKEN_SET="${RELEASE_TOKEN_SET:-true}" \
		bash "$work/check.sh") >"$work/check.out" 2>&1
}
check beta 2026.10.0-beta.1 || fail "a beta VERSION was refused: $(cat "$work/check.out")"
grep -Fqx 'TAG=v2026.10.0-beta.1' "$work/github-env" || fail 'the beta tag was not passed on'
check main 2026.10.0 notes/release.md || fail "a main VERSION was refused: $(cat "$work/check.out")"
grep -Fqx 'TAG=v2026.10.0' "$work/github-env" || fail 'the main tag was not passed on'
grep -Fqx 'VERSION=2026.10.0' "$work/github-env" || fail 'the version was not passed on'
# And to the sign and release jobs, as build-iso's outputs.
grep -Fqx 'version=2026.10.0' "$work/github-output" || fail 'the version is not a job output'
grep -Fqx 'tag=v2026.10.0' "$work/github-output" || fail 'the tag is not a job output'
for refused in 'beta 2026.10.0' 'main 2026.10.0-rc.2' 'stable 2026.10.0' 'main 2026.10'; do
	# shellcheck disable=SC2086 # two words: the channel and the version
	if check $refused; then fail "check accepted '$refused'"; fi
done
if check main 2026.10.0 notes/absent.md; then fail 'check accepted a missing notes file'; fi
# No release token in the release environment: refused before anything is built.
if RELEASE_TOKEN_SET=false check main 2026.10.0; then fail 'check accepted a missing RELEASE_TOKEN'; fi
grep -Fq 'no RELEASE_TOKEN secret' "$work/check.out" || fail "a missing token: $(cat "$work/check.out")"
# A tag at another commit is refused; at this one, it is a rerun.
if STUB_TAG_SHA=0123456789abcdef0123456789abcdef01234567 check main 2026.10.1; then
	fail 'check accepted a tag at another commit'
fi
grep -Fq 'Bump VERSION in config.mk' "$work/check.out" || fail "a tag at another commit: $(cat "$work/check.out")"
# A tag lookup that fails for any other reason stops the release.
if STUB_TAG_SHA=error check main 2026.10.3; then fail 'check passed although the tag could not be looked up'; fi
grep -Fq 'Could not look up v2026.10.3' "$work/check.out" || fail "a failed tag lookup: $(cat "$work/check.out")"
# Nothing the check writes lands in the checkout, which lyona-release needs clean.
[[ -z $(git -C "$checkout" status --porcelain --untracked-files=normal) ]] ||
	fail "the check left files in the checkout: $(git -C "$checkout" status --porcelain)"
STUB_TAG_SHA="head" check main 2026.10.2 ||
	fail "a rerun at the tagged commit was refused: $(cat "$work/check.out")"

# ---- the release step -------------------------------------------------------
mkdir -p "$work/release/scripts" "$work/runner/iso" "$work/runner/iso-aarch64" "$work/runner/rpi" "$work/runner/bundle"
cat >"$work/release/scripts/lyona-release" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >"$STUB_DIR/release.args"
EOF
chmod +x "$work/release/scripts/lyona-release"
: >"$work/runner/iso/lyona-2026.10.0-x86_64.iso"
: >"$work/runner/iso-aarch64/lyona-2026.10.0-aarch64.iso"
: >"$work/runner/rpi/lyona-2026.10.0-rpi-aarch64.img.xz"
# The sign job's bundle, as download-artifact leaves it.
: >"$work/runner/bundle/attestation.jsonl"
release() { (cd "$work/release" && env STUB_DIR="$work" RUNNER_TEMP="$work/runner" VERSION=2026.10.0 NOTES="${1:-}" bash "$work/release.sh"); }
release || fail 'the release step failed'
[[ $(cat "$work/release.args") == "--version 2026.10.0 --iso $work/runner/iso/lyona-2026.10.0-x86_64.iso --asset $work/runner/iso-aarch64/lyona-2026.10.0-aarch64.iso --asset $work/runner/rpi/lyona-2026.10.0-rpi-aarch64.img.xz --architecture x86_64 --architecture aarch64 --bundle $work/runner/bundle/attestation.jsonl --prerelease --skip-checks" ]] ||
	fail "lyona-release was run as: $(cat "$work/release.args")"
release notes/release.md || fail 'the release step with notes failed'
[[ $(cat "$work/release.args") == *' --prerelease --skip-checks --notes notes/release.md' ]] || fail "with notes: $(cat "$work/release.args")"
: >"$work/runner/iso/second.iso"
if release >/dev/null 2>&1; then fail 'the release step accepted two ISOs'; fi
rm "$work/runner/iso/second.iso"
mv "$work/runner/iso/lyona-2026.10.0-x86_64.iso" "$work/runner/held.iso"
if release >"$work/release.out" 2>&1; then fail 'the release step ran without an ISO'; fi
grep -Fq 'Expected one ISO, found 0' "$work/release.out" || fail "without an ISO: $(cat "$work/release.out")"
mv "$work/runner/held.iso" "$work/runner/iso/lyona-2026.10.0-x86_64.iso"
# One architecture's image missing: no release (the marker is never made for
# half a release).
for held in iso-aarch64/lyona-2026.10.0-aarch64.iso rpi/lyona-2026.10.0-rpi-aarch64.img.xz; do
	mv "$work/runner/$held" "$work/runner/held"
	if release >"$work/release.out" 2>&1; then fail "the release step ran without $held"; fi
	grep -Fq 'Expected one' "$work/release.out" || fail "without $held: $(cat "$work/release.out")"
	mv "$work/runner/held" "$work/runner/$held"
done
rm "$work/runner/bundle/attestation.jsonl"
if release >/dev/null 2>&1; then fail 'the release step ran without a signature bundle'; fi

# ---- the ISO artifact -------------------------------------------------------
# The ISO and SHA256SUMS alone in iso-artifact; the build's profile stays out.
checksum() { env RUNNER_TEMP="$work/build-temp" bash "$work/checksum.sh"; }
mkdir -p "$work/build-temp/iso/profile"
printf 'iso\n' >"$work/build-temp/iso/lyona-2026.10.0-x86_64.iso"
checksum >"$work/checksum.out" 2>&1 || fail "the checksum step failed: $(cat "$work/checksum.out")"
[[ $(find "$work/build-temp/iso-artifact" -mindepth 1 -printf '%f\n' | LC_ALL=C sort | tr '\n' ' ') == 'SHA256SUMS lyona-2026.10.0-x86_64.iso ' ]] ||
	fail "the ISO artifact holds: $(find "$work/build-temp/iso-artifact" -mindepth 1)"
(cd "$work/build-temp/iso-artifact" && sha256sum -c --quiet SHA256SUMS) || fail 'SHA256SUMS does not match the ISO'
rm -r "$work/build-temp/iso-artifact"
if checksum >"$work/checksum.out" 2>&1; then fail 'the checksum step ran without an ISO'; fi
grep -Fq 'Expected one ISO, found 0' "$work/checksum.out" || fail "without an ISO: $(cat "$work/checksum.out")"

# ---- promotion --------------------------------------------------------------
# gh: the named release (STUB_RELEASE: prerelease, draft, published; none when
# unset), the latest release's publish time (STUB_LATEST; GitHub's 404 when
# unset, a server error when "error"), and edits.
cat >"$work/bin/gh" <<'EOF'
#!/bin/bash
case "$1 $2" in
'release view')
	[[ -n ${STUB_RELEASE:-} ]] || exit 1
	printf '%s\n' "$STUB_RELEASE"
	;;
api\ *)
	if [[ -z ${STUB_LATEST:-} ]]; then
		printf 'gh: Not Found (HTTP 404)\n' >&2
		exit 1
	elif [[ $STUB_LATEST == error ]]; then
		printf 'gh: Bad Gateway (HTTP 502)\n' >&2
		exit 1
	fi
	printf '%s\n' "$STUB_LATEST"
	;;
'release edit') printf '%s\n' "$*" >>"$STUB_DIR/edits" ;;
*) exit 9 ;;
esac
EOF
chmod +x "$work/bin/gh"
ago() { date -u -d "$1 days ago" +%Y-%m-%dT%H:%M:%SZ; }
tab=$'\t'
promote() { # TAG
	rm -f "$work/edits"
	(cd "$work" && env PATH="$work/bin:$PATH" STUB_DIR="$work" GH_REPO=owner/lyona TAG="$1" bash "$work/promote.sh") \
		>"$work/promote.out" 2>&1
}
# A main pre-release with no stable release yet: promoted and made the latest.
STUB_RELEASE="true${tab}false${tab}$(ago 2)" promote v2026.10.0 || fail "the promotion failed: $(cat "$work/promote.out")"
[[ $(cat "$work/edits") == 'release edit v2026.10.0 --prerelease=false --latest=true' ]] ||
	fail "the promotion was: $(cat "$work/edits" 2>/dev/null)"
# Newer than the latest stable release: made the latest.
STUB_LATEST=$(ago 30) STUB_RELEASE="true${tab}false${tab}$(ago 2)" promote v2026.10.0 || fail 'the promotion failed'
[[ $(cat "$work/edits") == *'--latest=true' ]] || fail "beside an older latest: $(cat "$work/edits")"
# Older than the latest stable release: promoted, but not made the latest.
STUB_LATEST=$(ago 1) STUB_RELEASE="true${tab}false${tab}$(ago 10)" promote v2026.09.0 || fail 'the promotion failed'
[[ $(cat "$work/edits") == 'release edit v2026.09.0 --prerelease=false --latest=false' ]] ||
	fail "beside a newer latest: $(cat "$work/edits")"
# The latest release cannot be looked up (anything but a 404): nothing is edited.
if STUB_LATEST=error STUB_RELEASE="true${tab}false${tab}$(ago 2)" promote v2026.10.0; then
	fail 'promoted although the latest release could not be looked up'
fi
[[ ! -e $work/edits ]] || fail "a failed lookup still edited: $(cat "$work/edits")"
grep -Fq 'Could not look up the latest release' "$work/promote.out" || fail "a failed lookup: $(cat "$work/promote.out")"
# Already a normal release: nothing to do.
STUB_RELEASE="false${tab}false${tab}$(ago 10)" promote v2026.09.0 || fail 'promoting a normal release failed'
[[ ! -e $work/edits ]] || fail "a normal release was edited: $(cat "$work/edits")"
# Refused: a beta, a malformed tag, no release, and a draft.
for refused in v2026.10.0-beta.1 2026.10.0 v2026.10; do
	if STUB_RELEASE="true${tab}false${tab}$(ago 2)" promote "$refused"; then fail "promoted '$refused'"; fi
	[[ ! -e $work/edits ]] || fail "'$refused' was edited"
done
if promote v2026.10.0; then fail 'promoted a tag with no release'; fi
if STUB_RELEASE="true${tab}true${tab}" promote v2026.10.0; then fail 'promoted a draft'; fi
[[ ! -e $work/edits ]] || fail 'a draft was edited'

printf 'Release workflows: PASS\n'
