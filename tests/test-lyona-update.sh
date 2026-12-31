#!/bin/sh
set -eu

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"
helper=$repo/scripts/lyona-update
make_workspace

home=$work/home
config_home=$home/.config
data_home=$home/.local/share
state_home=$home/.local/state
cache_home=$home/.cache
bin_dir=$work/bin
responses_dir=$work/curl-responses
system_record=$work/etc-lyona-release
user_record=$state_home/lyona/install.state

mkdir -p "$home" "$config_home" "$data_home" "$state_home" "$cache_home" \
	"$bin_dir" "$responses_dir"

# A real notify-send would pop up notifications on the machine running the
# tests, so it is always a stub here.
notify_log=$work/notify.log
: >"$notify_log"
stub_command notify-send <<'SH'
#!/bin/sh
printf '%s\n' "$*" >>"${DWM_TEST_NOTIFY_LOG:?}"
SH

github_api=https://stub.invalid
github_repo=test/lyona

run_update() {
	HOME="$home" PATH="$bin_dir:$PATH" \
		XDG_CONFIG_HOME="$config_home" XDG_DATA_HOME="$data_home" \
		XDG_STATE_HOME="$state_home" XDG_CACHE_HOME="$cache_home" \
		DWM_TEST_SYSTEM_RECORD="$system_record" DWM_TEST_SYSTEM_OWNER="$(id -u)" \
		DWM_TEST_USER_RECORD="$user_record" DWM_TEST_NOTIFY_LOG="$notify_log" \
		LYONA_UPDATE_GITHUB_API="$github_api" LYONA_UPDATE_GITHUB_REPO="$github_repo" \
		LYONA_UPDATE_ARCH="${test_arch:-x86_64}" \
		LYONA_UPDATE_CACHE_TTL="${LYONA_UPDATE_CACHE_TTL:-300}" \
		"$helper" "$@"
}

write_user_record() {
	mkdir -p "$(dirname -- "$user_record")"
	cat >"$user_record"
	chmod 600 "$user_record"
}

valid_user_record() {
	version=$1
	source_kind=${2:-tarball}
	cat <<EOF
LYONA_VERSION=$version
LYONA_COMMIT=b85539b
LYONA_SOURCE=$source_kind
LYONA_DATA_DIR=$data_home/lyona
LYONA_CONFIG_DIR=$config_home
LYONA_SOURCE_TREE=$data_home/lyona
LYONA_INSTALL_DATE=2026-08-29T14:03:11Z
EOF
}

reset_curl_responses() {
	rm -rf "$responses_dir"
	mkdir -p "$responses_dir"
	rm -f "$responses_dir/../offline-flag" "$responses_dir/../http-error" 2>/dev/null || :
	# Each scenario seeds its own release fixture; a cache hit -- or a
	# channel left over from the config-seeding scenario -- would otherwise
	# skip the network, or hit an endpoint this scenario never seeded.
	rm -rf "$cache_home/lyona" "$config_home/lyona"
}

# A curl stub good enough for lyona-update's own uses: reads a canned
# response body for the requested URL from $responses_dir, keyed by turning
# the URL into a safe filename. Serves --output requests and plain stdout
# alike, since lyona-update uses both.
stub_curl() {
	stub_command curl <<'SH'
#!/bin/sh
url=
output=
prev=
for a in "$@"; do
	case $prev in --output) output=$a ;; esac
	case $a in http*://*) url=$a ;; esac
	prev=$a
done
[ ! -e "__RESPONSES__/../offline-flag" ] || exit 7
# An HTTP error for every request, as curl --fail reports one.
if [ -f "__RESPONSES__/../http-error" ]; then
	printf 'curl: (22) The requested URL returned error: %s\n' "$(cat "__RESPONSES__/../http-error")" >&2
	exit 22
fi
key=$(printf '%s' "$url" | tr -c 'A-Za-z0-9' '_')
resp="__RESPONSES__/$key"
if [ ! -f "$resp" ]; then
	# What GitHub answers for a release that does not exist.
	printf 'curl: (22) The requested URL returned error: 404\n' >&2
	exit 22
fi
if [ -n "$output" ]; then
	cp "$resp" "$output"
else
	cat "$resp"
fi
SH
	sed -i "s|__RESPONSES__|$responses_dir|g" "$bin_dir/curl"
}

# A cosign stub (decision D-31): a bundle verifies when it reads
# "good-signature", the identity is exactly the release workflow's on main, and
# the file exists. Each call's arguments are logged.
cosign_log=$work/cosign.log
signer=https://github.com/$github_repo/.github/workflows/build-iso.yml@refs/heads/main
stub_command cosign <<'SH'
#!/bin/sh
printf '%s\n' "$*" >>__LOG__
bundle= identity= prev= file=
for a in "$@"; do
	case $prev in
	--bundle) bundle=$a ;;
	--certificate-identity) identity=$a ;;
	esac
	prev=$a
	file=$a
done
if [ "$(cat "$bundle" 2>/dev/null)" = good-signature ] && [ "$identity" = __SIGNER__ ] && [ -f "$file" ]; then
	printf 'Verified OK\n' >&2
	exit 0
fi
printf 'Error: none of the expected identities matched what was in the certificate\n' >&2
exit 1
SH
sed -i -e "s|__LOG__|$cosign_log|" -e "s|__SIGNER__|$signer|" "$bin_dir/cosign"

canned_response() {
	key=$(printf '%s' "$1" | tr -c 'A-Za-z0-9' '_')
	cat >"$responses_dir/$key"
}

go_offline() {
	: >"$responses_dir/../offline-flag"
}

go_online() {
	rm -f "$responses_dir/../offline-flag"
}

# Seeds a stable release (default channel) with the given version, asset
# checksum and tag commit, reachable through the stub curl.
seed_release() {
	version=$1
	checksum=${2:-3f9cabc00000000000000000000000000000000000000000000000000000a1}
	sha=${3:-f4a2c8199999999999999999999999999999999}
	asset_url="$github_api/assets/lyona-$version.tar.gz"
	sums_url="$github_api/assets/lyona-$version-SHA256SUMS"
	bundle_url="$github_api/assets/lyona-$version.sigstore.json"
	canned_response "$github_api/repos/$github_repo/releases/latest" <<EOF
{"tag_name":"v$version","published_at":"2026-09-14T09:22:07Z",
 "assets":[
   {"name":"lyona-$version.tar.gz","browser_download_url":"$asset_url","size":4718592},
   {"name":"lyona-$version-SHA256SUMS","browser_download_url":"$sums_url","size":128},
   {"name":"lyona-$version.sigstore.json","browser_download_url":"$bundle_url","size":9000}
 ]}
EOF
	printf 'good-signature\n' | canned_response "$bundle_url"
	canned_response "$github_api/repos/$github_repo/git/ref/tags/v$version" <<EOF
{"object":{"sha":"$sha"}}
EOF
	canned_response "$sums_url" <<EOF
$checksum  release/lyona-$version.tar.gz
EOF
	canned_response "$asset_url" <<'EOF'
not a real tarball, only used where the checksum itself is under test
EOF
}

# The real release asset, from the release target (Sync Sprint 12 S12-19),
# installed with `apply --file` the way a published release is. Built once;
# apply_source re-seeds the stubbed release with its checksum, since each case
# resets the canned responses. The archive goes to the workspace, not the
# checkout's release/.
# Every apply builds the release; lyona-upgrade-all, which takes the longest, is
# left out (WITH_UPGRADE_ALL, read by the release's make from the environment),
# but for the one case that checks the update leaves it out itself (#627).
export WITH_UPGRADE_ALL=no
make_source_tarball() { # TREE OUT
	make -s -C "$1" release RELEASE_ARCHIVE="$2" >/dev/null
}
source_version=$(awk '$1 == "VERSION" && $2 == "=" { print $3; exit }' "$repo/config.mk")
source_tarball=$work/lyona-source.tar.gz
make_source_tarball "$repo" "$source_tarball"
source_sha=$(sha256sum "$source_tarball" | awk '{ print $1 }')
apply_source() {
	seed_release "$source_version" "$source_sha"
	run_update apply --file "$source_tarball" --version "$source_version" "$@"
}

stub_curl
reset_curl_responses

# pacman -T (deptest) prints the arguments that are not installed. Here "not
# installed" is whatever the test lists in pacman-missing; empty by default.
stub_command pacman <<SH
#!/bin/sh
[ "\$1" = -T ] || exit 1
[ ! -e "$work/pacman-fails" ] || exit 1
shift
status=0
for package in "\$@"; do
	if grep -Fqx -- "\$package" "$work/pacman-missing" 2>/dev/null; then
		printf '%s\n' "\$package"
		status=127
	fi
done
exit \$status
SH
: >"$work/pacman-missing"

# ── check: installed matches the channel ────────────────────────────────
valid_user_record 2026.09.0 | write_user_record
seed_release 2026.09.0
status=$(run_update check)
assert_string_contains "$status" "$(printf 'state\tcurrent')"
# The developer override is reported only while it is set (Sync Sprint 12 S12-13).
case $status in
*override*)
	printf 'check reported an override that is not set:\n%s\n' "$status" >&2
	exit 1
	;;
esac
[ "$(run_update check --json | jq -r .devScripts)" = null ]
status=$(LYONA_DEV_SCRIPTS="$work/checkout/scripts" run_update check)
assert_string_contains "$status" "$(printf 'override\tdev-scripts\t%s' "$work/checkout/scripts")"
assert_equals "$work/checkout/scripts" \
	"$(LYONA_DEV_SCRIPTS="$work/checkout/scripts" run_update check --json | jq -r .devScripts)"

# ── check: installed is older ───────────────────────────────────────────
reset_curl_responses
valid_user_record 2026.08.0 | write_user_record
seed_release 2026.09.0
status=$(run_update check)
assert_string_contains "$status" "$(printf 'state\tbehind')"
assert_string_contains "$status" "$(printf 'available\t2026.09.0')"

# ── check: installed is newer (dev checkout ahead of any release) ──────
reset_curl_responses
valid_user_record 2026.10.0 checkout | write_user_record
seed_release 2026.09.0
status=$(run_update check)
assert_string_contains "$status" "$(printf 'state\tahead')"

# ── check: installed is a real release newer than the channel offers ───
reset_curl_responses
valid_user_record 2026.10.0 tarball | write_user_record
seed_release 2026.09.0
status=$(run_update check)
assert_string_contains "$status" "$(printf 'state\tdowngrade-offered')"

# ── check: no provenance record ─────────────────────────────────────────
reset_curl_responses
rm -f "$user_record"
status=$(run_update check)
assert_string_contains "$status" "$(printf 'state\tunknown')"

# ── check: network unreachable ──────────────────────────────────────────
reset_curl_responses
valid_user_record 2026.08.0 | write_user_record
seed_release 2026.09.0
go_offline
status=$(run_update check)
assert_string_contains "$status" "$(printf 'state\toffline')"
assert_string_contains "$status" "$(printf 'installed\t2026.08.0')"
go_online

# ── check --channel preview: a pre-release the stable channel skipped ──
reset_curl_responses
valid_user_record 2026.09.0 | write_user_record
canned_response "$github_api/repos/$github_repo/releases" <<'EOF'
[{"tag_name":"v2026.10.0-beta.1","published_at":"2026-09-20T00:00:00Z",
  "assets":[{"name":"lyona-2026.10.0-beta.1.tar.gz","browser_download_url":"https://stub.invalid/assets/x.tar.gz","size":1}]}]
EOF
status=$(run_update check --channel preview)
assert_string_contains "$status" "$(printf 'state\tbehind')"
assert_string_contains "$status" "$(printf 'available\t2026.10.0-beta.1')"

# ── Version ordering: release > patch > base > rc > beta > alpha ───────
reset_curl_responses
for pair in \
	'2026.08.0:2026.09.0:behind' \
	'2026.08.0:2026.08.1:behind' \
	'2026.08.0-rc.1:2026.08.0:behind' \
	'2026.08.0-beta.2:2026.08.0-rc.1:behind' \
	'2026.08.0-beta.1:2026.08.0-beta.2:behind' \
	'2026.08.0-alpha.1:2026.08.0-beta.1:behind'; do
	installed=${pair%%:*}
	rest=${pair#*:}
	available=${rest%%:*}
	expected=${rest#*:}
	reset_curl_responses
	valid_user_record "$installed" | write_user_record
	seed_release "$available"
	# The stable channel's fixture, whatever channel a pre-release install
	# would seed (R16-02): this loop is about version order.
	status=$(run_update check --channel stable)
	assert_string_contains "$status" "$(printf 'state\t%s' "$expected")" \
		"$installed vs $available"
done

# ── check: config seeded on first use, never overwritten ───────────────
reset_curl_responses
valid_user_record 2026.09.0 | write_user_record
seed_release 2026.09.0
rm -f "$config_home/lyona/update.conf"
run_update check >/dev/null
assert_file "$config_home/lyona/update.conf"
assert_contains "$config_home/lyona/update.conf" 'channel=stable'
printf 'channel=preview\ncheck_on_login=true\nauto_apply=false\nkeep_backups=5\n' \
	>"$config_home/lyona/update.conf"
run_update check >/dev/null
assert_contains "$config_home/lyona/update.conf" 'channel=preview'

# #627: keep_backups reaches the root helper as a plain number, and one it would
# refuse is refused here, before anything is built.
for keep in 00005=5 0=0 000=0 08=8 000000000000000000000000012=12 999999999999999999=999999999999999999; do
	got=$(bash -c 'eval "$(sed -n "/^read_config() {/,/^}/p" "$1")"
		seed_config() { :; }; die() { echo refused; exit 1; }
		config_file=$2 auto_apply=false keep_backups=5
		printf "keep_backups=%s\n" "$3" >"$config_file"
		read_config; printf "%s\n" "$keep_backups"' bash "$repo/scripts/lyona-update" "$work/keep.conf" "${keep%=*}")
	assert_equals "${keep#*=}" "$got" "keep_backups=${keep%=*}"
done
for keep in 1000000000000000000 5x -1 ''; do
	printf 'channel=preview\nauto_apply=false\nkeep_backups=%s\n' "$keep" >"$config_home/lyona/update.conf"
	if run_update check >"$work/out" 2>&1; then
		fail "keep_backups=$keep was accepted"
	fi
	assert_contains "$work/out" 'keep_backups must be a non-negative integer'
done

# ── check: a channel with nothing published is not "offline" (R16-02) ──
# The stable channel answers 404 (curl --fail exits 22) while every release is
# a pre-release: unknown, saying how to switch, not a network failure.
reset_curl_responses
valid_user_record 2026.10.0-beta.1 | write_user_record
printf 'channel=stable\ncheck_on_login=true\nauto_apply=false\nkeep_backups=5\n' |
	install -Dm600 /dev/stdin "$config_home/lyona/update.conf"
status=$(run_update check)
assert_string_contains "$status" "$(printf 'state\tunknown')"
assert_string_contains "$status" 'Nothing has been published on the stable channel yet.'
assert_string_contains "$status" 'lyona-update set-channel preview'
# An empty preview channel says so too, without the stable-only hint.
canned_response "$github_api/repos/$github_repo/releases" <<'EOF'
[]
EOF
status=$(run_update check --channel preview)
assert_string_contains "$status" "$(printf 'state\tunknown')"
assert_string_contains "$status" 'Nothing has been published on the preview channel yet.'
case $status in
*set-channel*) fail 'the preview channel suggested switching to preview' ;;
esac
# A real network failure is still offline.
go_offline
status=$(run_update check)
assert_string_contains "$status" "$(printf 'state\toffline')"
go_online
# Only a 404 means nothing is published: a rate limit's 403, or a server
# error, is a failed fetch, never "nothing published".
for http_status in 403 500; do
	printf '%s\n' "$http_status" >"$responses_dir/../http-error"
	status=$(run_update check)
	assert_string_contains "$status" "$(printf 'state\toffline')" "HTTP $http_status"
	case $status in
	*'Nothing has been published'*) fail "HTTP $http_status was read as nothing published" ;;
	esac
done
rm -f "$responses_dir/../http-error"
go_online
# A pre-release install seeds the preview channel on first use.
reset_curl_responses
valid_user_record 2026.10.0-beta.1 | write_user_record
run_update check >/dev/null || :
assert_contains "$config_home/lyona/update.conf" 'channel=preview'

# ── apply: checksum mismatch aborts before unpacking ────────────────────
reset_curl_responses
valid_user_record 2026.08.0 | write_user_record
seed_release 2026.09.0 deadbeef00000000000000000000000000000000000000000000000000dead
if run_update apply --version 2026.09.0 --yes >"$work/out" 2>&1; then
	fail "checksum-mismatched apply unexpectedly succeeded"
fi
assert_contains "$work/out" 'checksum mismatch'
assert_no_file "$state_home/lyona/updates/2026.09.0"

# ── apply: the checksum is the asset's own line, by exact file name ────
# A look-alike name listed first (the "." of the version used to match any
# character, and the match was unanchored) must not be taken for the asset.
reset_curl_responses
valid_user_record 2026.08.0 | write_user_record
seed_release 2026.09.0
asset_sha=$(printf '%s\n' 'not a real tarball, only used where the checksum itself is under test' |
	sha256sum | awk '{ print $1 }')
canned_response "$sums_url" <<EOF
deadbeef00000000000000000000000000000000000000000000000000dead  /build/release/xlyona-2026a09.0.tar.gz
$asset_sha  /build/release/lyona-2026.09.0.tar.gz
EOF
if run_update apply --version 2026.09.0 --yes >"$work/out" 2>&1; then
	fail "apply of a stub tarball unexpectedly succeeded"
fi
if grep -Fq 'checksum mismatch' "$work/out"; then
	lyona_show_file "$work/out"
	fail 'the checksum of a look-alike file name was used'
fi
assert_contains "$work/out" 'failed to unpack'

# ── apply --file: unverifiable tarball is refused outright ─────────────
reset_curl_responses
valid_user_record 2026.08.0 | write_user_record
go_offline
printf 'not a tarball\n' >"$work/local.tar.gz"
if run_update apply --file "$work/local.tar.gz" --version 2026.09.0 --yes \
	>"$work/out" 2>&1; then
	fail "unverified --file apply unexpectedly succeeded"
fi
assert_contains "$work/out" 'refusing to install an unverified tarball'

# ── apply --file --sha256: an install with no network (S12-11) ─────────
# The tarball's checksum given on the command line: nothing is looked up.
reset_curl_responses
valid_user_record 0000.00.0 | write_user_record
status=$(run_update apply --file "$source_tarball" --version "$source_version" \
	--sha256 "$source_sha" --dry-run 2>"$work/err") || {
		lyona_show_file "$work/err"
		fail 'an offline --file apply with --sha256 failed'
	}
assert_string_contains "$status" "$(printf 'complete\tapply-dry-run')"
# The checksum the user gave stands in for the signature, which needs the network.
assert_contains "$work/err" "not checking the signature: --sha256 vouches for $source_tarball"

# #325: the layout comes from /etc/lyona-release, the record install-system
# wrote, as for the root helper; it used to be PREFIX's default, /usr/local.
# shellcheck disable=SC2016 # a line that must be read as text, never run
printf '%s\n' 'LYONA_VERSION=0000.00.0' 'LYONA_PREFIX=/opt/lyona' 'LYONA_MANPREFIX=/opt/lyona/man' \
	'LYONA_DATADIR=/opt/lyona/data' 'LYONA_XSESSIONSDIR=/opt/lyona/xsessions' 'LYONA_EVIL=$(touch x)' \
	>"$system_record"
status=$(run_update apply --file "$source_tarball" --version "$source_version" \
	--sha256 "$source_sha" --dry-run 2>"$work/err") || {
		lyona_show_file "$work/err"
		fail 'a dry run with a recorded layout failed'
	}
for line in '  /opt/lyona/bin (system commands and dwm)' '  /opt/lyona/data (cursor and GTK themes)' \
	'  /opt/lyona/man/man1/dwm.1 and lyona-upgrade-all.1' '  /opt/lyona/xsessions/dwm.desktop'; do
	assert_string_contains "$status" "$line"
done
rm -f "$system_record"
rm -rf "$state_home/lyona/updates/$source_version"
if run_update apply --file "$source_tarball" --version "$source_version" --yes \
	--sha256 "$(printf '%064d' 0)" >"$work/out" 2>&1; then
	fail 'an offline --file apply with the wrong --sha256 succeeded'
fi
assert_contains "$work/out" 'checksum mismatch'
if run_update apply --version "$source_version" --sha256 "$source_sha" --yes >"$work/out" 2>&1; then
	fail '--sha256 without --file was accepted'
fi
assert_contains "$work/out" '--sha256 is for --file'
# The hint for an unreachable server names the option that works offline.
if run_update apply --yes >"$work/out" 2>&1; then
	fail 'an apply with no server and no --file succeeded'
fi
assert_contains "$work/out" '--sha256 HASH'
go_online

# ── apply: the release's signature (decision D-31) ─────────────────────
# A download: the tarball, then its bundle, checked by cosign against the
# release workflow's identity before anything is unpacked.
reset_curl_responses
valid_user_record 0000.00.0 | write_user_record
seed_release "$source_version" "$source_sha"
cp "$source_tarball" "$responses_dir/$(printf '%s' "$asset_url" | tr -c 'A-Za-z0-9' '_')"
: >"$cosign_log"
status=$(run_update apply --version "$source_version" --dry-run 2>"$work/err") || {
	lyona_show_file "$work/err"
	fail 'a signed release did not install'
}
assert_string_contains "$status" "$(printf 'complete\tapply-dry-run')"
assert_contains "$work/err" 'verifying signature'
assert_contains "$cosign_log" "--certificate-identity $signer"
assert_contains "$cosign_log" '--certificate-oidc-issuer https://token.actions.githubusercontent.com'
assert_contains "$cosign_log" "$state_home/lyona/updates/lyona-$source_version.tar.gz"
rm -rf "$state_home/lyona/updates/$source_version"
# A forged bundle: refused before the release is unpacked or built.
printf 'forged\n' | canned_response "$bundle_url"
rm -rf "$cache_home/lyona"
if run_update apply --file "$source_tarball" --version "$source_version" --dry-run >"$work/out" 2>&1; then
	fail 'a release with a forged signature was installed'
fi
assert_contains "$work/out" "the signature of lyona-$source_version does not verify"
assert_contains "$work/out" 'none of the expected identities matched'
assert_no_file "$state_home/lyona/updates/$source_version"
# No bundle published: refused, never installed on its checksum alone.
reset_curl_responses
seed_release "$source_version" "$source_sha"
canned_response "$github_api/repos/$github_repo/releases/latest" <<EOF
{"tag_name":"v$source_version","published_at":"2026-09-14T09:22:07Z",
 "assets":[
   {"name":"lyona-$source_version.tar.gz","browser_download_url":"$asset_url","size":4718592},
   {"name":"lyona-$source_version-SHA256SUMS","browser_download_url":"$sums_url","size":128}
 ]}
EOF
if run_update apply --file "$source_tarball" --version "$source_version" --dry-run >"$work/out" 2>&1; then
	fail 'a release without a signature was installed'
fi
assert_contains "$work/out" "release $source_version has no signature"
# --bundle: the signature given with the tarball, nothing downloaded for it.
reset_curl_responses
seed_release "$source_version" "$source_sha"
rm -f "$responses_dir/$(printf '%s' "$bundle_url" | tr -c 'A-Za-z0-9' '_')"
printf 'good-signature\n' >"$work/given.sigstore.json"
status=$(run_update apply --file "$source_tarball" --version "$source_version" \
	--bundle "$work/given.sigstore.json" --dry-run 2>"$work/err") || {
		lyona_show_file "$work/err"
		fail 'an apply with --bundle failed'
	}
assert_string_contains "$status" "$(printf 'complete\tapply-dry-run')"
assert_contains "$cosign_log" "--bundle $work/given.sigstore.json"
rm -rf "$state_home/lyona/updates/$source_version"
# --bundle with --sha256: both are checked, the signature too.
: >"$cosign_log"
status=$(run_update apply --file "$source_tarball" --version "$source_version" \
	--bundle "$work/given.sigstore.json" --sha256 "$source_sha" --dry-run 2>"$work/err") || {
		lyona_show_file "$work/err"
		fail 'an apply with --bundle and --sha256 failed'
	}
assert_string_contains "$status" "$(printf 'complete\tapply-dry-run')"
assert_contains "$cosign_log" "--bundle $work/given.sigstore.json"
rm -rf "$state_home/lyona/updates/$source_version"
printf 'forged\n' >"$work/forged.sigstore.json"
if run_update apply --file "$source_tarball" --version "$source_version" \
	--bundle "$work/forged.sigstore.json" --sha256 "$source_sha" --dry-run >"$work/out" 2>&1; then
	fail 'a forged --bundle was accepted because --sha256 was given'
fi
assert_contains "$work/out" "the signature of lyona-$source_version does not verify"
for refused in \
	"--bundle $work/given.sigstore.json --version $source_version:--bundle is for --file" \
	"--file $source_tarball --version $source_version --bundle $work/missing.json:signature bundle not found"; do
	# shellcheck disable=SC2086 # the arguments are split on purpose
	if run_update apply ${refused%%:*} --dry-run >"$work/out" 2>&1; then
		fail "apply ${refused%%:*} was accepted"
	fi
	assert_contains "$work/out" "${refused#*:}"
done
# A release from before signing is installed on its checksum, and says so.
reset_curl_responses
valid_user_record 2026.08.0 | write_user_record
seed_release 2026.09.0 "$asset_sha"
: >"$cosign_log"
run_update apply --version 2026.09.0 --yes >"$work/out" 2>&1 || :
assert_contains "$work/out" '2026.09.0 was released before releases were signed'
[ ! -s "$cosign_log" ] || fail 'a release from before signing was checked for a signature'
# Without cosign, a signed release is refused, and the message says how to get
# it. Only where the machine has no cosign of its own.
if ! command -v cosign >/dev/null 2>&1; then
	reset_curl_responses
	valid_user_record 0000.00.0 | write_user_record
	mv "$bin_dir/cosign" "$work/cosign.off"
	if apply_source --dry-run >"$work/out" 2>&1; then
		fail 'a signed release was installed without cosign'
	fi
	mv "$work/cosign.off" "$bin_dir/cosign"
	assert_contains "$work/out" 'sudo pacman -S cosign'
fi

# ── apply --file: builds with the user's own config.h (S12-02, D-18) ───
reset_curl_responses
valid_user_record 0000.00.0 | write_user_record
mkdir -p "$config_home/lyona"
{
	cat "$repo/config.def.h"
	printf '/* lyona-test: the user config.h */\n'
} >"$config_home/lyona/config.h"
status=$(apply_source --dry-run 2>"$work/err")
assert_string_contains "$status" "$(printf 'complete\tapply-dry-run')"
assert_contains "$work/err" "building with compile-time options from $config_home/lyona/config.h"
assert_equals "$(cat "$config_home/lyona/config.h")" \
	"$(cat "$state_home/lyona/updates/$source_version/config.h")" "the staged build uses the user's config.h"
staged_tarball=$state_home/lyona/updates/lyona-$source_version.tar.gz
cmp -s "$source_tarball" "$staged_tarball" || fail '--file did not stage the source archive'
staged_inode=$(stat -c %i "$staged_tarball")
status=$(run_update apply --file "$staged_tarball" --version "$source_version" --dry-run)
assert_string_contains "$status" "$(printf 'complete\tapply-dry-run')"
assert_equals "$staged_inode" "$(stat -c %i "$staged_tarball")" \
	"an already staged --file archive was not copied again"
rm -f "$config_home/lyona/config.h"
rm -rf "$state_home/lyona/updates/$source_version"

# ── apply: makes config.h from the build answers in build.conf (#464) ──
# From the release's own config.def.h, so it never goes stale; a line that is
# not an answer is left out with a warning, never run.
reset_curl_responses
valid_user_record 0000.00.0 | write_user_record
mkdir -p "$config_home/lyona"
printf '# answers\nDWM_FONT_SIZE=15\nDWM_MODKEY=alt\ntouch %s\n' "$work/answers-ran" \
	>"$config_home/lyona/build.conf"
status=$(DWM_NMASTER=3 apply_source --dry-run 2>"$work/err")
assert_string_contains "$status" "$(printf 'complete\tapply-dry-run')"
assert_contains "$work/err" "building with the dwm build answers in $config_home/lyona/build.conf"
assert_contains "$work/err" "ignoring a line of $config_home/lyona/build.conf that is not a build answer"
[ ! -e "$work/answers-ran" ] || fail 'a line of build.conf was run'
staged_config_h=$state_home/lyona/updates/$source_version/config.h
grep -Fq 'MesloLGS Nerd Font Mono:size=15' "$staged_config_h" || fail 'the staged config.h lacks the font size answer'
grep -Fq 'NotoColorEmoji:pixelsize=14' "$staged_config_h" || fail 'the staged config.h changed the emoji pixelsize'
grep -Eq '^#define MODKEY[[:space:]]+Mod1Mask$' "$staged_config_h" || fail 'the staged config.h lacks the modifier answer'
grep -Eq 'nmaster[[:space:]]*=[[:space:]]*1;' "$staged_config_h" || fail 'a DWM_ value of the caller reached the staged config.h'
grep -Eq 'refresh_rate[[:space:]]*=[[:space:]]*60;' "$staged_config_h" ||
	fail "the staged config.h does not have the release's refresh rate"
rm -f "$config_home/lyona/build.conf"
rm -rf "$state_home/lyona/updates/$source_version"

# ── apply: the release's required packages are checked first (S12-11) ─
# From the release's own package map. A missing required package stops the
# update before anything is built or installed, and says how to install it.
reset_curl_responses
valid_user_record 0000.00.0 | write_user_record
printf 'xdotool\n' >"$work/pacman-missing"
if apply_source --dry-run >"$work/out" 2>&1; then
	fail 'an update with a missing required package went ahead'
fi
assert_contains "$work/out" 'needs packages that are not installed: xdotool'
assert_contains "$work/out" 'sudo pacman -S --needed xdotool'
if grep -Fq "building $source_version" "$work/out"; then
	fail 'the release was built despite a missing required package'
fi
# A missing desktop package only warns.
printf 'picom\n' >"$work/pacman-missing"
status=$(apply_source --dry-run 2>"$work/err") || {
	lyona_show_file "$work/err"
	fail 'a missing desktop package blocked the update'
}
assert_string_contains "$status" "$(printf 'complete\tapply-dry-run')"
assert_contains "$work/err" 'desktop packages not installed (features that use them stay unavailable): picom'
# #623: so does a missing system-management package.
printf 'nss-mdns\n' >"$work/pacman-missing"
apply_source --dry-run >/dev/null 2>"$work/err-mgmt" || fail 'a missing nss-mdns blocked the update'
assert_contains "$work/err-mgmt" 'sudo pacman -S --needed nss-mdns'
# #399: and how to install them, as for a required one: nothing installs them later.
assert_contains "$work/err" 'install them with: sudo pacman -S --needed picom'
# #552: so do the terminals dwm-terminal chooses between, which an update does
# not install either.
printf 'ghostty\ntmux\n' >"$work/pacman-missing"
status=$(apply_source --dry-run 2>"$work/err") || {
	lyona_show_file "$work/err"
	fail 'a missing terminal package blocked the update'
}
# Only those this machine's package map lists: Ghostty is not packaged for Arch
# Linux ARM, so on aarch64 only tmux is missing.
# shellcheck disable=SC2016 # expanded by the child bash
missing_terminals=$(bash -c '. "$1" && dwm_packages arch terminal-primary' bash "$repo/scripts/dwm-packages.sh" |
	grep -Fx -e ghostty -e tmux | paste -sd ' ' -)
assert_contains "$work/err" "terminal packages not installed (Super+X opens another terminal): $missing_terminals"
assert_contains "$work/err" "install them with: sudo pacman -S --needed $missing_terminals"
# #569: lyona-upgrade-all's headers never block the update (an install from
# before it has not got them): once the update is confirmed, it installs them
# itself (install_upgrade_all_packages, below), which a dry run only names. The
# staging build leaves it out (#627): the root helper's compiles it.
printf 'cli11\n' >"$work/pacman-missing"
# Compilers exported in the caller's shell stay out of the staging build, which
# is compared with the root helper's, built with the Makefile's own: with these
# leaking in, dwm and lyona-upgrade-all would not build at all.
status=$(CC=false CXX=false CFLAGS=-DLYONA_NOT_THIS WITH_UPGRADE_ALL=auto apply_source --dry-run 2>"$work/err") || {
	lyona_show_file "$work/err"
	fail 'missing lyona-upgrade-all headers blocked the update'
}
assert_string_contains "$status" "$(printf 'complete\tapply-dry-run')"
assert_contains "$work/err" 'build packages not installed: cli11; once you confirm, the update installs them (authentication required) and builds lyona-upgrade-all'
assert_string_contains "$status" "dry run: would install lyona-upgrade-all's build packages (cli11) and build it"
[ -x "$state_home/lyona/updates/$source_version/dwm" ] || fail 'the staged release was not built'
assert_no_file "$state_home/lyona/updates/$source_version/lyona-upgrade-all/build/lyona-upgrade-all"
: >"$work/pacman-missing"
# A failed query is an error, never read as "nothing is missing".
: >"$work/pacman-fails"
if apply_source --dry-run >"$work/out" 2>&1; then
	fail 'an update went ahead although pacman -T failed'
fi
assert_contains "$work/out" 'could not check which packages are installed'
rm -f "$work/pacman-fails"
rm -rf "$state_home/lyona/updates/$source_version"

# ── apply --from-checkout: removed, and says what to use instead ───────
reset_curl_responses
if run_update apply --from-checkout "$repo" --dry-run >"$work/out" 2>&1; then
	fail "apply --from-checkout unexpectedly succeeded"
fi
assert_contains "$work/out" '--from-checkout was removed'
assert_contains "$work/out" 'sudo make install-system'

# ── apply: downgrade refused without --allow-downgrade ─────────────────
# Installed is newer than any config.mk VERSION the source can carry, so this
# stays a downgrade whatever the release being cut.
reset_curl_responses
valid_user_record 2099.01.0 | write_user_record
if apply_source --dry-run >"$work/out" 2>&1; then
	fail "downgrade apply unexpectedly succeeded without --allow-downgrade"
fi
assert_contains "$work/out" 'pass --allow-downgrade to proceed'
# #327: an older release goes through install-downgrade, which verifies its
# signature: one vouched for by --sha256 alone is refused, before any build.
if apply_source --allow-downgrade --sha256 "$source_sha" --dry-run >"$work/out" 2>&1; then
	fail "an unverified downgrade was accepted"
fi
assert_contains "$work/out" 'an older release is installed only with its signature checked'
assert_not_contains "$work/out" "building $source_version"

# ── apply --dry-run: lists privileged paths, installs nothing ──────────
reset_curl_responses
valid_user_record 0000.00.0 | write_user_record
status=$(apply_source --allow-downgrade --dry-run)
assert_string_contains "$status" 'would back up the live install'
assert_string_contains "$status" "$(printf 'complete\tapply-dry-run')"
assert_no_file "$state_home/lyona/live-update-backups"

# ── apply: build failure exits before any privileged call ──────────────
reset_curl_responses
valid_user_record 0000.00.0 | write_user_record
broken_checkout=$work/broken-checkout
rm -rf "$broken_checkout"
cp -a "$repo" "$broken_checkout"
# The release archive takes git's file list and the working tree's contents, so
# the copy keeps .git and the broken dwm.c is what gets archived.
printf 'this is not valid C\n' >"$broken_checkout/dwm.c"
make_source_tarball "$broken_checkout" "$work/broken.tar.gz"
seed_release "$source_version" "$(sha256sum "$work/broken.tar.gz" | awk '{ print $1 }')"
if run_update apply --file "$work/broken.tar.gz" --version "$source_version" --allow-downgrade --yes \
	>"$work/out" 2>&1; then
	fail "apply with a broken build unexpectedly succeeded"
fi
assert_contains "$work/out" 'build failed'
assert_no_file "$state_home/lyona/live-update-backups"

# ── apply: privileged step unavailable leaves the staged update in place,
#    live install untouched, non-zero exit (no root helper exists here) ─
reset_curl_responses
valid_user_record 0000.00.0 | write_user_record
if apply_source --allow-downgrade --yes \
	>"$work/out" 2>&1; then
	fail "apply unexpectedly succeeded with no privileged helper installed"
fi
assert_contains "$work/out" 'privileged'
assert_dir "$state_home/lyona/live-update-backups"

# ── backups: none yet ────────────────────────────────────────────────
reset_curl_responses
rm -rf "$state_home/lyona/live-update-backups"
status=$(run_update backups)
assert_string_contains "$status" "$(printf 'complete\tbackups')"
json=$(run_update backups --json)
assert_equals '[]' "$json" "empty backups --json"

# ── rollback: no backups available ──────────────────────────────────────
if run_update rollback >"$work/out" 2>&1; then
	fail "rollback with no backups unexpectedly succeeded"
fi
assert_contains "$work/out" 'no backups are available'

# ── rollback --list: newest first, with version and date ───────────────
backups_root=$state_home/lyona/live-update-backups
rm -rf "$backups_root"
mkdir -p "$backups_root/20260101T000000Z-1" "$backups_root/20260301T000000Z-2"
printf 'version=2026.01.0\n' >"$backups_root/20260101T000000Z-1/checkout.txt"
printf 'version=2026.03.0\n' >"$backups_root/20260301T000000Z-2/checkout.txt"
status=$(run_update rollback --list)
newest_line=$(printf '%s\n' "$status" | grep '^backup' | head -n1)
assert_string_contains "$newest_line" '20260301T000000Z-2'
assert_string_contains "$newest_line" '2026.03.0'

# ── rollback: checksum mismatch restores nothing ────────────────────────
backup_dir=$backups_root/20260301T000000Z-2
printf 'v1\n' >"$backup_dir/quickshell.tar"
printf 'deadbeef00000000000000000000000000000000000000000000000000dead  %s\n' \
	"$backup_dir/quickshell.tar" >"$backup_dir/SHA256SUMS"
if run_update rollback --backup 20260301T000000Z-2 --yes >"$work/out" 2>&1; then
	fail "rollback with a bad checksum manifest unexpectedly succeeded"
fi
assert_contains "$work/out" 'checksum'

# ── rollback: prefix mismatch refuses rather than restoring blind ──────
backup_dir2=$backups_root/20260101T000000Z-1
printf 'v1\n' >"$backup_dir2/quickshell.tar"
sha256sum "$backup_dir2/quickshell.tar" >"$backup_dir2/SHA256SUMS"
printf 'prefix=/some/other/prefix\nconfig_home=/some/other/config\nxdg_data_home=/some/other/data\n' \
	>"$backup_dir2/checkout.txt"
if PREFIX=/usr/local run_update rollback --backup 20260101T000000Z-1 --yes \
	>"$work/out" 2>&1; then
	fail "rollback into a mismatched environment unexpectedly succeeded"
fi
assert_contains "$work/out" 'different environment'

# ── rollback: a bad user archive stops before anything is restored ────
# The checksums match and the environment does, but quickshell.tar is not an
# archive of quickshell/: refused before the privileged system restore (S12-11).
printf 'version=2026.01.0\n' >"$backup_dir2/checkout.txt"
if run_update rollback --backup 20260101T000000Z-1 --yes >"$work/out" 2>&1; then
	fail 'rollback with an unreadable user archive unexpectedly succeeded'
fi
assert_contains "$work/out" 'quickshell.tar is unreadable or holds more than quickshell/; nothing was restored'
if grep -Fq 'privileged' "$work/out"; then
	lyona_show_file "$work/out"
	fail 'the privileged restore was reached with a bad user archive'
fi
# #627: damage to the copy of the system files that older backups hold here is
# no reason to refuse: root restores its own. The restore goes on, to the
# privileged step (there is no root helper in a test).
mkdir -p "$work/good-tree/quickshell"
printf 'ShellRoot {}\n' >"$work/good-tree/quickshell/shell.qml"
tar -C "$work/good-tree" -cf "$backup_dir2/quickshell.tar" quickshell
printf 'as it was\n' >"$backup_dir2/system-files.tar"
sha256sum "$backup_dir2/quickshell.tar" "$backup_dir2/system-files.tar" >"$backup_dir2/SHA256SUMS"
printf 'damaged\n' >"$backup_dir2/system-files.tar"
if run_update rollback --backup 20260101T000000Z-1 --yes >"$work/out" 2>&1; then
	fail 'rollback succeeded without a root helper'
fi
assert_contains "$work/out" 'restoring system files'
rm -f "$backup_dir2/system-files.tar"

# What a rollback says about the system files, by how the privileged step ended.
status_file="$state_home/lyona/update.status"
mkdir -p "$work/faked"
cp -a "$repo/scripts" "$work/faked/"
# shellcheck disable=SC2016 # expanded by the copy, when it runs
sed -i 's/^run_privileged() {$/&\n\treturn "$FAKED_STATUS"/' "$work/faked/scripts/lyona-update"
# shellcheck disable=SC2016 # as above
grep -Fq 'return "$FAKED_STATUS"' "$work/faked/scripts/lyona-update"
real_helper=$helper
helper=$work/faked/scripts/lyona-update
for faked in '1:the installed release is as it was' \
	'3:run lyona-update rollback again' '137:run lyona-update rollback again'; do
	: >"$notify_log"
	if FAKED_STATUS=${faked%%:*} run_update rollback --backup 20260101T000000Z-1 --yes >"$work/out" 2>&1; then
		fail "a rollback whose privileged step ended with ${faked%%:*} succeeded"
	fi
	assert_contains "$status_file" "${faked#*:}"
	assert_contains "$status_file" "$(printf 'outcome\tfailed')"
	assert_contains "$notify_log" 'Lyona: rollback failed'
	assert_contains "$notify_log" "${faked#*:}"
done
# Stopped at the password: a cancel.
: >"$notify_log"
stop_status=0
FAKED_STATUS=130 run_update rollback --backup 20260101T000000Z-1 --yes >"$work/out" 2>&1 || stop_status=$?
assert_equals 4 "$stop_status" 'status of a rollback stopped at the password'
assert_contains "$status_file" "$(printf 'outcome\tcancelled\tRollback cancelled. Nothing was changed.')"
assert_equals 0 "$(grep -c . "$notify_log")" 'notifications after a rollback stopped at the password'
# The system files are back, and the account's own cannot be: it says both.
# shellcheck disable=SC2016 # expanded by the copy, when it runs
sed -i 's/^restore_user_tree() {$/&\n\t[[ -z ${FAKED_TREE:-} ]] || return 1/' "$work/faked/scripts/lyona-update"
if FAKED_TREE=1 FAKED_STATUS=0 run_update rollback --backup 20260101T000000Z-1 --yes >"$work/out" 2>&1; then
	fail 'a rollback that could not restore the shell succeeded'
fi
assert_contains "$status_file" 'could not restore'
assert_contains "$status_file" 'the system files are already those of the backup, so run lyona-update rollback --backup 20260101T000000Z-1 again'
helper=$real_helper

# Stopped before anything has changed, an update or a rollback is cancelled, not
# failed. stop_when TEXT SIGNAL COMMAND...: sends the signal once the text is
# there. A program started in the background ignores Ctrl-C, but for env.
cat >"$work/stoppable" <<SH
#!/bin/sh
echo \$\$ >"$work/stoppable.pid"
exec env --default-signal=INT,HUP "$real_helper" "\$@"
SH
chmod +x "$work/stoppable"
mkfifo "$work/answer"
stop_when() {
	stop_text=$1
	stop_signal=$2
	shift 2
	: >"$notify_log"
	: >"$work/out"
	helper=$work/stoppable
	# Open, and never answered.
	exec 8<>"$work/answer"
	"$@" <&8 >"$work/out" 2>&1 &
	stopped=$!
	stop_waited=0
	until grep -Fq "$stop_text" "$work/out"; do
		stop_waited=$((stop_waited + 1))
		[ "$stop_waited" -lt 1200 ] || fail "never said: $stop_text"
		sleep 0.05
	done
	kill -"$stop_signal" "$(cat "$work/stoppable.pid")"
	stop_status=0
	wait "$stopped" || stop_status=$?
	exec 8>&-
	helper=$real_helper
	assert_equals 0 "$(grep -c . "$notify_log")" "notifications after a $stop_signal"
}
for stop in INT:130 HUP:129; do
	stop_when 'over the running system?' "${stop%:*}" run_update rollback --backup 20260101T000000Z-1
	assert_equals "${stop#*:}" "$stop_status" "status of a rollback stopped by ${stop%:*}"
	assert_contains "$status_file" "$(printf 'outcome\tcancelled\tRollback cancelled. Nothing was changed.')"
	assert_contains "$work/out" 'Rollback cancelled. Nothing was changed.'
	assert_dir "$backup_dir2"
done

# ── set-channel: seeds, persists, preserves other keys, rejects garbage ──
reset_curl_responses
status=$(run_update set-channel stable)
assert_string_contains "$status" "$(printf 'complete\tset-channel\tstable')"
assert_contains "$config_home/lyona/update.conf" 'channel=stable'
status=$(run_update set-channel preview)
assert_string_contains "$status" "$(printf 'complete\tset-channel\tpreview')"
assert_contains "$config_home/lyona/update.conf" 'channel=preview'
assert_contains "$config_home/lyona/update.conf" 'check_on_login=true'
assert_contains "$config_home/lyona/update.conf" 'keep_backups=5'
if run_update set-channel bogus >"$work/out" 2>&1; then
	fail "set-channel with a bogus value unexpectedly succeeded"
fi
assert_contains "$work/out" 'channel must be stable or preview'
assert_contains "$config_home/lyona/update.conf" 'channel=preview'
run_update set-channel stable >/dev/null

# ── apply: writes update.status at each unprivileged phase, and reports
#    failure (not a stale "pending") once the privileged step is reached ──
reset_curl_responses
valid_user_record 0000.00.0 | write_user_record
status_file="$state_home/lyona/update.status"
rm -f "$status_file"
: >"$notify_log"
if apply_source --allow-downgrade --yes \
	>"$work/out" 2>&1; then
	fail "apply unexpectedly succeeded with no privileged helper installed"
fi
assert_file "$status_file"
assert_contains "$status_file" "$(printf 'outcome\tfailed')"
assert_not_contains "$status_file" "$(printf 'outcome\tpending')"
# #333: the outcome carries die's reason, not the phase it fired in, which read
# "Installing V (authentication required)" for every failure after the prompt.
assert_contains "$status_file" "$(printf 'outcome\tfailed\ttrusted privileged update helper is unavailable (exit 1)')"
assert_not_contains "$status_file" 'authentication required) (exit'
assert_contains "$notify_log" 'trusted privileged update helper is unavailable'

# The failed apply left a log a person can read after Quickshell has restarted,
# readable only by its owner, and told them so.
log_file="$state_home/lyona/update.log"
assert_file "$log_file"
assert_equals 600 "$(stat -c %a "$log_file")" "update.log mode"
assert_contains "$log_file" ' apply started'
assert_contains "$log_file" 'privileged'
assert_equals 1 "$(grep -c . "$notify_log")" "notifications after one failed apply"
assert_contains "$notify_log" '--urgency=critical'
assert_contains "$notify_log" 'Lyona: update failed'
assert_contains "$notify_log" "$log_file"

# A dry run installs nothing: it keeps the last real log and notifies no one.
reset_curl_responses
valid_user_record 0000.00.0 | write_user_record
before=$(cksum <"$log_file")
apply_source --allow-downgrade --dry-run >/dev/null
assert_equals "$before" "$(cksum <"$log_file")" "update.log after a dry run"
assert_equals 1 "$(grep -c . "$notify_log")" "notifications after a dry run"

# check only reads; it never notifies or replaces the log.
run_update check >/dev/null 2>&1 || true
assert_equals "$before" "$(cksum <"$log_file")" "update.log after check"
assert_equals 1 "$(grep -c . "$notify_log")" "notifications after check"

# ── apply --dry-run: leaves no status file (nothing to report) ─────────
reset_curl_responses
valid_user_record 0000.00.0 | write_user_record
rm -f "$status_file"
apply_source --allow-downgrade --dry-run >/dev/null
assert_no_file "$status_file"

# ── apply: deferring leaves the system exactly as it was ────────────────
#
# Issue #311: declining the confirmation must not change anything. The build
# happens before the prompt, so this is the point where a careless "n" could
# still cost something.
reset_curl_responses
valid_user_record 0000.00.0 | write_user_record
rm -rf "$state_home/lyona/live-update-backups"
cp "$user_record" "$work/record.before"
# A real user's update.conf exists by now (the first check seeds it).
run_update check >/dev/null 2>&1 || true
assert_file "$config_home/lyona/update.conf"
conf_before=$(cksum <"$config_home/lyona/update.conf")
: >"$notify_log"
if printf 'n\n' | apply_source --allow-downgrade \
	>"$work/out" 2>&1; then
	fail "declining the confirmation unexpectedly succeeded"
fi
assert_contains "$work/out" 'not confirmed'
assert_no_file "$state_home/lyona/live-update-backups"
cmp "$work/record.before" "$user_record" || fail "declining changed the install record"
assert_equals "$conf_before" "$(cksum <"$config_home/lyona/update.conf")" "update.conf after declining"
# The status ends terminal, so a progress surface does not spin on "pending"...
assert_contains "$state_home/lyona/update.status" "$(printf 'outcome\tfailed')"
# ...but a deliberate "no" is not announced as a failure.
assert_equals 0 "$(grep -c . "$notify_log")" "notifications after declining"

# ── apply: Ctrl-C before the system changes is a cancel ─────────────────
stop_when 'over the running system?' INT apply_source --allow-downgrade
assert_equals 130 "$stop_status" 'status of an update stopped by Ctrl-C'
assert_contains "$work/out" 'Update cancelled. Nothing was changed.'
assert_contains "$status_file" "$(printf 'outcome\tcancelled\tUpdate cancelled. Nothing was changed.')"
assert_no_file "$state_home/lyona/live-update-backups"

# At the password too, and the backup it made goes.
helper=$work/faked/scripts/lyona-update
stop_status=0
FAKED_STATUS=130 apply_source --allow-downgrade --yes >"$work/out" 2>&1 || stop_status=$?
helper=$real_helper
assert_equals 4 "$stop_status" 'status of an update stopped at the password'
assert_contains "$status_file" "$(printf 'outcome\tcancelled\tUpdate cancelled. Nothing was changed.')"
assert_equals 0 "$(grep -c . "$notify_log")" 'notifications after an update stopped at the password'
assert_equals '' "$(find "$state_home/lyona/live-update-backups" -mindepth 1 2>/dev/null)" 'backups after an update stopped at the password'

# ── completion notifications, by outcome ────────────────────────────────
#
# A successful apply needs the root helper, which does not exist here, so the
# success path is exercised through the same functions the script calls.

extract_function() {
	sed -n "/^$1() {\$/,/^}\$/p" "$helper"
}
probe=$work/status-probe.sh
{
	printf 'set -eu\nself=lyona-update\nlog_file=/state/lyona/update.log\nstatus_file=%s\n' "$work/probe.status"
	extract_function write_status_file
	extract_function notify_outcome
	extract_function write_status
} >"$probe"
[ -s "$probe" ] || fail 'could not extract the status functions from lyona-update'
run_status_probe() {
	PATH="$bin_dir:$PATH" DWM_TEST_NOTIFY_LOG="$notify_log" bash -c '. "$1"; shift; write_status "$@"' bash "$probe" "$@"
}

: >"$notify_log"
run_status_probe restarting 'Update complete' 2026.10.0 succeeded ''
assert_equals 1 "$(grep -c . "$notify_log")" "notifications after a successful update"
assert_contains "$notify_log" 'Lyona: Update complete'
assert_contains "$notify_log" 'Version 2026.10.0 is installed.'
assert_contains "$notify_log" '--urgency=normal'

# #399: a success that still needs desktop packages says so, in the status
# Settings reads and in the notification.
: >"$notify_log"
note='Some desktop packages are not installed, so the features that use them stay unavailable: iw. Install them with: sudo pacman -S --needed iw'
run_status_probe restarting 'Update complete' 2026.10.0 succeeded "$note"
assert_contains "$work/probe.status" "$(printf 'outcome\tsucceeded\t%s' "$note")"
assert_contains "$notify_log" 'Version 2026.10.0 is installed. Some desktop packages are not installed'
assert_contains "$notify_log" 'sudo pacman -S --needed iw'

: >"$notify_log"
run_status_probe restarting 'Rollback complete' 20260301T000000Z-2 succeeded ''
assert_contains "$notify_log" 'Lyona: Rollback complete'
assert_contains "$notify_log" 'Restored backup 20260301T000000Z-2.'

: >"$notify_log"
run_status_probe installing 'Installing' 2026.10.0 failed 'the privileged install step failed (exit 3)'
assert_contains "$notify_log" '--urgency=critical'
assert_contains "$notify_log" 'the privileged install step failed (exit 3)'
assert_contains "$notify_log" 'Details: /state/lyona/update.log'

# Progress is never announced, only how it ended.
: >"$notify_log"
run_status_probe downloading 'Downloading' 2026.10.0 pending ''
assert_equals 0 "$(grep -c . "$notify_log")" "notifications for a pending phase"

# No notification daemon or notify-send: the status still writes, nothing fails.
if ! PATH="$work/no-such-bin" /usr/bin/bash -c '. "$1"; write_status restarting "Update complete" 2026.10.0 succeeded ""' bash "$probe" 2>/dev/null; then
	fail 'a missing notify-send made the status write fail'
fi

# ── one authorization per privileged step ───────────────────────────────
#
# apply asks once (its two call sites are release vs. checkout mode, never
# both) and rollback asks once. A step that ran and failed is not retried
# through a second prompt; only a polkit that could not run at all falls back.

body_of() {
	sed -n "/^$1() {\$/,/^}\$/p" "$helper"
}
# Sync Sprint 12 S12-11: rollback swaps a user tree in whole. Run on its own
# (a real rollback needs the privileged helper).
body_of restore_user_tree >"$work/restore.sh"
[ -s "$work/restore.sh" ] || fail 'restore_user_tree not found'
restore() { # ARCHIVE TARGET
	bash -c 'warn() { printf "%s\n" "$*" >&2; }; . "$1"; restore_user_tree "$2" "$3"' \
		sh "$work/restore.sh" "$1" "$2"
}
mkdir -p "$work/restore/saved/quickshell" "$work/restore/live/quickshell"
printf 'old shell\n' >"$work/restore/saved/quickshell/shell.qml"
tar -C "$work/restore/saved" -cpf "$work/restore/quickshell.tar" quickshell
printf 'new shell\n' >"$work/restore/live/quickshell/shell.qml"
printf 'added by the newer version\n' >"$work/restore/live/quickshell/NewerPane.qml"
restore "$work/restore/quickshell.tar" "$work/restore/live/quickshell" ||
	fail 'restore_user_tree failed'
assert_equals 'old shell' "$(cat "$work/restore/live/quickshell/shell.qml")" 'the backup content is restored'
assert_no_file "$work/restore/live/quickshell/NewerPane.qml" 'a file the newer version added is gone'
[ "$(find "$work/restore/live" -mindepth 1 -maxdepth 1 | wc -l)" -eq 1 ] ||
	fail 'restore_user_tree left its staging behind'
restore "$work/restore/quickshell.tar" "$work/restore/fresh/quickshell" ||
	fail 'restore_user_tree into a missing target failed'
assert_file "$work/restore/fresh/quickshell/shell.qml"
# An archive that does not hold exactly the tree is refused, the current tree kept.
mkdir -p "$work/restore/other/stray"
tar -C "$work/restore/saved" -cpf "$work/restore/two.tar" quickshell -C "$work/restore/other" stray
if restore "$work/restore/two.tar" "$work/restore/live/quickshell" 2>/dev/null; then
	fail 'restore_user_tree accepted an archive with more than the tree'
fi
assert_equals 'old shell' "$(cat "$work/restore/live/quickshell/shell.qml")" 'a refused restore keeps the tree'
# The tree is exchanged with the live one in one step (#461), so a running
# shell never sees its config missing.
mkdir -p "$work/restore/swap/quickshell"
printf 'new shell\n' >"$work/restore/swap/quickshell/shell.qml"
cat >"$work/restore-mv-log.sh" <<'EOF'
mv() {
	printf '%s\n' "$*" >>"$MV_LOG"
	command mv "$@"
}
EOF
MV_LOG=$work/restore/mv.log bash -c 'warn() { printf "%s\n" "$*" >&2; }; . "$1"; . "$2"; restore_user_tree "$3" "$4"' \
	sh "$work/restore.sh" "$work/restore-mv-log.sh" "$work/restore/quickshell.tar" "$work/restore/swap/quickshell" ||
	fail 'restore_user_tree failed with an exchange'
assert_equals 'old shell' "$(cat "$work/restore/swap/quickshell/shell.qml")" 'the exchange restores the backup'
# Only where this filesystem and mv can exchange; the two renames below cover
# the rest.
mkdir -p "$work/restore/probe-a" "$work/restore/probe-b"
if mv --exchange -T "$work/restore/probe-a" "$work/restore/probe-b" 2>/dev/null &&
	{ [ "$(wc -l <"$work/restore/mv.log")" -ne 1 ] || ! grep -q -- '--exchange -T' "$work/restore/mv.log"; }; then
	fail "the tree was not swapped in one exchange: $(cat "$work/restore/mv.log")"
fi
[ "$(find "$work/restore/swap" -mindepth 1 -maxdepth 1 | wc -l)" -eq 1 ] ||
	fail 'restore_user_tree left its staging behind after an exchange'
# The swap fails and so does moving the old tree back: the old tree is kept
# (in the staging folder) rather than deleted with it. The filesystem cannot
# exchange here, so the two renames run.
cat >"$work/restore-mv.sh" <<'EOF'
mv() {
	[ "$1" != --exchange ] || return 1
	calls=$(($(cat "$MV_COUNT" 2>/dev/null || printf 0) + 1))
	printf '%s\n' "$calls" >"$MV_COUNT"
	[ "$calls" -eq 1 ] || return 1
	command mv "$@"
}
EOF
rm -f "$work/restore/mv.count"
if MV_COUNT=$work/restore/mv.count bash -c 'warn() { printf "%s\n" "$*" >&2; }; . "$1"; . "$2"; restore_user_tree "$3" "$4"' \
	sh "$work/restore.sh" "$work/restore-mv.sh" "$work/restore/quickshell.tar" "$work/restore/live/quickshell" \
	2>"$work/restore/mv.err"; then
	fail 'restore_user_tree reported success although both moves failed'
fi
kept=$(find "$work/restore/live" -path '*/.previous/shell.qml' | head -n1)
[ -n "$kept" ] || fail 'the old tree was deleted when it could not be put back'
assert_equals 'old shell' "$(cat "$kept")" 'the kept copy is the old tree'
assert_contains "$work/restore/mv.err" 'the previous copy is kept in'
rm -rf "$work/restore/live"

# #461: a rollback stops a shell that still watches its files before restoring
# its tree, and reads the lifecycle library for that before the privileged step
# puts the restored release's own (which may lack the function) in its place.
body_of cmd_rollback >"$work/rollback.sh"
line_of() { grep -nF -- "$1" "$work/rollback.sh" | head -n 1 | cut -d: -f1; }
# shellcheck disable=SC2016 # the helper's own source text
lifecycle_line=$(line_of '. "$lyona_lib/dwm-quickshell-lifecycle.sh"')
privileged_line=$(line_of 'run_privileged restore-system')
# shellcheck disable=SC2016 # the helper's own source text
stop_line=$(line_of 'quickshell_stop_watching "$config_home/quickshell/shell.qml"')
# shellcheck disable=SC2016 # the helper's own source text
restore_line=$(line_of 'restore_user_tree "$backup_dir/quickshell.tar"')
start_line=$(line_of 'action start-quickshell')
[ -n "$lifecycle_line" ] && [ -n "$privileged_line" ] && [ "$lifecycle_line" -lt "$privileged_line" ] ||
	fail 'rollback does not read the lifecycle library before the privileged restore'
[ -n "$stop_line" ] && [ -n "$restore_line" ] && [ -n "$start_line" ] &&
	[ "$stop_line" -lt "$restore_line" ] && [ "$restore_line" -lt "$start_line" ] ||
	fail 'rollback does not stop a watching shell before restoring its tree and start it after'
# shellcheck disable=SC2016 # the helper's own source text
die_line=$(line_of 'die "could not restore $config_home/quickshell')
[ -n "$die_line" ] && [ "$start_line" -lt "$die_line" ] ||
	fail 'a failed Quickshell restore stops the rollback before the shell is started again'
# The Control Center that starts it is the restored release's: one before
# beta.7 has only restart-quickshell, which starts a shell when none runs.
# shellcheck disable=SC2016 # the helper's own source text
sed -n '/if \[\[ -n \$stopped_quickshell \]\]/,/^\t\tfi$/p' "$work/rollback.sh" >"$work/rollback-start.sh"
grep -Fq 'action restart-quickshell' "$work/rollback-start.sh" || fail 'the rollback start block was not found'
mkdir -p "$work/old-cc"
cat >"$work/old-cc/dwm-quickshell-controlcenter" <<'EOF'
#!/bin/sh
printf '%s\n' "$2" >>"$CC_LOG"
# beta.6: no start-quickshell action; CC_ALL_FAIL=1, restart fails too.
[ "$2" = restart-quickshell ] && [ "$CC_ALL_FAIL" = 0 ]
EOF
chmod +x "$work/old-cc/dwm-quickshell-controlcenter"
rollback_start() { # [CC_ALL_FAIL]
	CC_LOG=$work/old-cc/log CC_ALL_FAIL=${1:-0} bash -c '
		warn() { printf "%s\n" "$*" >&2; }
		script_dir=$1 stopped_quickshell=1:2 rollback_note=
		. "$2"
		printf "note=%s\n" "$rollback_note"
	' sh "$work/old-cc" "$work/rollback-start.sh"
}
rm -f "$work/old-cc/log"
[ "$(rollback_start 2>/dev/null)" = note= ] || fail 'a rollback to an older Control Center left a note though restart-quickshell started the shell'
assert_equals "$(printf 'start-quickshell\nrestart-quickshell')" "$(cat "$work/old-cc/log")" 'start-quickshell is tried, then restart-quickshell'
rm -f "$work/old-cc/log"
assert_string_contains "$(rollback_start 1 2>/dev/null)" 'note=Quickshell did not start again' 'a shell that starts neither way is reported'
# shellcheck disable=SC2016 # the helper's own source text
grep -Fq '${rollback_note:+ $rollback_note}"' "$work/rollback.sh" ||
	fail 'the rollback status does not carry the note that Quickshell did not start'

# valid_user_archive: readable, and everything under the one expected folder.
body_of valid_user_archive >"$work/valid-archive.sh"
[ -s "$work/valid-archive.sh" ] || fail 'valid_user_archive not found'
valid_archive() { bash -c '. "$1"; valid_user_archive "$2" "$3"' sh "$work/valid-archive.sh" "$1" "$2"; }
valid_archive "$work/restore/quickshell.tar" quickshell || fail 'a good user archive was refused'
if valid_archive "$work/restore/two.tar" quickshell; then fail 'an archive with a stray top-level entry was accepted'; fi
mkdir -p "$work/restore/dotdot/quickshell"
printf 'x\n' >"$work/restore/dotdot/escape"
tar -C "$work/restore/dotdot" -cpf "$work/restore/dotdot.tar" quickshell/../escape
if valid_archive "$work/restore/dotdot.tar" quickshell; then fail 'an archive with .. entries was accepted'; fi
printf 'not an archive\n' >"$work/restore/bogus.tar"
if valid_archive "$work/restore/bogus.tar" quickshell; then fail 'an unreadable archive was accepted'; fi

# GHSA-x538-46gg-v37h: a release whose signature was verified goes to the root
# helper's install-system, which checks the signature again itself; anything
# else to install-unverified, on its own explicit polkit prompt.
assert_equals 2 "$(body_of cmd_apply | grep -c 'run_privileged ')" "run_privileged sites in cmd_apply"
# shellcheck disable=SC2016 # the literal text of the script
assert_equals 1 "$(body_of cmd_apply | grep -c 'run_privileged "$install_subcommand" release')" "verified release site"
# #327: that subcommand is install-system, or install-downgrade for an older release.
assert_equals 1 "$(body_of cmd_apply | grep -c 'install_subcommand=install-system')" "verified release default"
assert_equals 1 "$(body_of cmd_apply | grep -c 'install_subcommand=install-downgrade')" "verified older release"
assert_equals 1 "$(body_of cmd_apply | grep -c 'run_privileged install-unverified release')" "unverified release site"
# shellcheck disable=SC2016 # the patterns match the literal source text
body_of cmd_apply | grep -A3 'if \[\[ $signature_verified == true \]\]; then' | grep -q 'run_privileged "$install_subcommand" release' ||
	fail 'install-system is not reserved for a verified signature'
# shellcheck disable=SC2016
body_of cmd_apply | grep -A1 'run_privileged "$install_subcommand" release' | grep -q '"$bundle_path"' ||
	fail 'install-system is not given the signature bundle'
# shellcheck disable=SC2016
[ "$(body_of cmd_apply | grep -c 'signature_verified=true')" = 1 ] ||
	fail 'signature_verified is set somewhere other than after verify_signature'
body_of cmd_apply | grep -B1 'signature_verified=true' | grep -q 'verify_signature ' ||
	fail 'signature_verified=true does not follow verify_signature'

# The root helper checks the signature itself, against a fixed identity.
root_helper=$repo/scripts/lyona-update-root
grep -Fxq 'readonly release_signer=https://github.com/technicks89/Lyona/.github/workflows/build-iso.yml@refs/heads/main' "$root_helper" ||
	fail 'the root helper does not fix the release signer identity'
grep -Fxq 'readonly release_issuer=https://token.actions.githubusercontent.com' "$root_helper" ||
	fail 'the root helper does not fix the release signer issuer'
if grep -q 'LYONA_UPDATE_GITHUB\|github_repo' "$root_helper"; then
	fail 'the root helper takes the signer from the environment'
fi
# shellcheck disable=SC2016
grep -q 'install-system release requires .* the release.s signature bundle' "$root_helper" ||
	fail 'install-system does not require the signature bundle'
# shellcheck disable=SC2016
grep -B3 'verify_release_signature "$verified_tarball" "$verified_bundle"' "$root_helper" |
	grep -q 'if \[\[ $install_mode != install-unverified \]\]; then' ||
	fail 'install-system does not verify the signature on root'"'"'s own copy'
# One polkit action per subcommand, none for the bare helper path.
policy=$repo/config/polkit/com.lyona.update.policy
assert_equals 5 "$(grep -c '<action id=' "$policy")" "update polkit actions"
assert_equals 5 "$(grep -c 'policykit.exec.argv1' "$policy")" "update polkit actions tied to a subcommand"
# #334: the downgrade prompt refers to what the user saw, not to a terminal
# warning they did not.
grep -Fq "the update's progress names both versions" "$policy" ||
	fail 'the downgrade action does not say where both versions were named'
assert_not_contains "$policy" 'lyona-update named both'
for sub in install-system restore-system install-unverified install-downgrade install-build-packages; do
	grep -Fq "exec.argv1\">$sub</annotate>" "$policy" || fail "no polkit action for $sub"
done
grep -A2 'com.lyona.update.unverified' "$policy" | grep -q 'NOT verified' ||
	fail 'the unverified action does not say so'
grep -A2 'com.lyona.update.downgrade' "$policy" | grep -q 'OLDER' ||
	fail 'the downgrade action does not say so (#327)'
# #569: install-build-packages installs only lyona-upgrade-all's headers, the
# release's build-upgrade-all group, from a list of its own, with no database
# refresh (a partial upgrade) and through a pacman it checks.
# shellcheck disable=SC2016 # expanded by the child bash
upgrade_all_group=$(bash -c '. "$1" && dwm_packages arch build-upgrade-all' bash "$repo/scripts/dwm-packages.sh" | paste -sd ' ' -)
grep -Fxq "readonly -a upgrade_all_build_packages=($upgrade_all_group)" "$root_helper" ||
	fail "the root helper's package list is not the build-upgrade-all group ($upgrade_all_group)"
# shellcheck disable=SC2016 # the literal text of the helper
grep -Fq '"$pacman_path" -S --needed --noconfirm -- "$@"' "$root_helper" ||
	fail 'install-build-packages does not install with pacman -S --needed'
if grep -Eq 'pacman_path"? -S[a-z]*y' "$root_helper"; then
	fail 'install-build-packages refreshes the package databases (a partial upgrade)'
fi
# shellcheck disable=SC2016 # the literal text of the helper
grep -Fq 'trusted_file "$pacman_path"' "$root_helper" || fail 'the root helper does not check pacman'
grep -Fxq 'readonly pacman_path=/usr/bin/pacman' "$root_helper" || fail 'the root helper takes pacman from PATH'
grep -A2 'com.lyona.update.packages' "$policy" | grep -q 'tomlplusplus and cli11' ||
	fail 'the packages action does not name the packages'
# #280 VM: the privileged helpers carry no install path but @PREFIX@. The update
# check of a release before 2026.10.0-beta.6 fills in only @PREFIX@ in its
# expected copy, so any other placeholder made every update a "MISMATCH";
# lyona-update-root reads the rest of its layout from /etc/lyona-release.
for privileged in lyona-update-root dwm-settings-display-root dwm-system-health-root; do
	placeholders=$(grep -o '@[A-Z_]*@' "$repo/scripts/$privileged" | sort -u | tr '\n' ' ')
	assert_equals '@PREFIX@ ' "$placeholders" "install placeholders in $privileged"
done
grep -Fq 'install_stamp=/etc/lyona-release' "$root_helper" ||
	fail 'the root helper does not read its layout from /etc/lyona-release'
for field in LYONA_MANPREFIX LYONA_DATADIR LYONA_XSESSIONSDIR; do
	grep -Fq "printf '$field=%s" "$repo/Makefile" || fail "stamp-system does not record $field"
done
# Sync Sprint 12 S12-03 (decision D-15): no checkout mode, on either side.
assert_equals 0 "$(body_of cmd_apply | grep -c 'install-system checkout')" "checkout site"
assert_equals 0 "$(grep -c 'checkout)' "$repo/scripts/lyona-update-root")" "root helper checkout mode"
assert_equals 1 "$(body_of cmd_rollback | grep -c 'run_privileged ')" "run_privileged sites in cmd_rollback"
# #324 VM: the account's install record goes back with the rest, or lyona-version
# calls the restored install inconsistent.
# shellcheck disable=SC2016 # the literal source text
assert_equals 1 "$(body_of cmd_rollback | grep -c '"$backup_dir/install.state" "$state_home/lyona/.install.state.restore"')" \
	"install.state restore in cmd_rollback"
# #521: a success that needs a logout says so in the status note, for the pane.
# shellcheck disable=SC2016 # the literal source text
assert_equals 1 "$(body_of cmd_apply | grep -c '"$(session_restart_note)${desktop_packages_note:+ $desktop_packages_note}${upgrade_all_note:+ $upgrade_all_note}"')" \
	"apply passes the session restart note"
# shellcheck disable=SC2016 # the literal source text
assert_equals 1 "$(body_of cmd_rollback | grep -c '"$(session_restart_note)${rollback_note:+ $rollback_note}"')" \
	"rollback passes the session restart note"
[ -z "$(dwm_restart_required=0 bash -c ". <(sed -n '/^session_restart_note()/,/^}/p' \"\$1\"); session_restart_note" bash "$repo/scripts/lyona-update")" ] ||
	fail 'session_restart_note spoke without a dwm restart'
case $(dwm_restart_required=1 bash -c ". <(sed -n '/^session_restart_note()/,/^}/p' \"\$1\"); session_restart_note" bash "$repo/scripts/lyona-update") in
'Log out and back in to finish:'*) ;;
*) fail 'session_restart_note said nothing with a dwm restart required' ;;
esac
# #523: a rollback names the fingerprint uses still on, from their marker lines.
mkdir -p "$work/pam"
printf 'auth include system-auth\n' >"$work/pam/lightdm"
printf '#%%PAM-1.0\n# lyona-fingerprint: added by Lyona Settings > Fingerprint; turn it off there\n-auth sufficient pam_fprintd.so\n' >"$work/pam/sudo"
cp "$work/pam/sudo" "$work/pam/polkit-1"
fp_note=$(LYONA_TEST_PAM_DIR=$work/pam bash -c ". <(sed -n '/^fingerprint_rollback_note()/,/^}/p' \"\$1\"); fingerprint_rollback_note" bash "$repo/scripts/lyona-update")
assert_string_contains "$fp_note" 'Fingerprint is on for: polkit sudo.' 'fingerprint rollback note'
rm "$work/pam/sudo" "$work/pam/polkit-1"
[ -z "$(LYONA_TEST_PAM_DIR=$work/pam bash -c ". <(sed -n '/^fingerprint_rollback_note()/,/^}/p' \"\$1\"); fingerprint_rollback_note" bash "$repo/scripts/lyona-update")" ] ||
	fail 'the fingerprint rollback note spoke with no use on'
# #520: the panel's widget choices go back too, or the older release's first
# panel change replaces a file it cannot read.
# shellcheck disable=SC2016 # the literal source text
assert_equals 1 "$(body_of cmd_rollback | grep -c '"$backup_dir/panel-widgets.conf" "$config_home/lyona/.panel-widgets.conf.restore"')" \
	"panel-widgets.conf restore in cmd_rollback"
# Sync Sprint 12 S12-01: root keeps its own system backups. A rollback names one
# by id and never passes root a path into the user's backup directory, and the
# install passes the id so root backs up the live files before installing.
# shellcheck disable=SC2016 # the patterns match the literal source text
assert_equals 1 "$(body_of cmd_rollback | grep -c 'run_privileged restore-system "$backup_id"')" \
	"rollback passes the privileged helper a backup id"
# shellcheck disable=SC2016
assert_equals 0 "$(body_of cmd_rollback | grep -c 'run_privileged restore-system "$backup_dir"')" \
	"rollback never passes the privileged helper a backup path"
# shellcheck disable=SC2016
assert_equals 1 "$(body_of cmd_apply | grep -A1 'run_privileged "$install_subcommand"' | grep -c '"$backup_id"')" \
	"the install passes the backup id"
outside=$(grep -n 'pkexec "\|sudo "' "$helper" | grep -v '^[0-9]*:[[:space:]]*#' || true)
assert_equals 2 "$(printf '%s\n' "$outside" | grep -c .)" "pkexec/sudo invocations in lyona-update"
first_escalation=$(sed -n "$(printf '%s\n' "$outside" | head -n1 | cut -d: -f1)p" "$helper")
case $first_escalation in
*pkexec*) ;;
*) fail 'the first escalation is not pkexec' ;;
esac

# #326: a successful apply removes its staged tree and tarball, after the
# install is verified, never before (a failed one keeps them).
verified_at=$(body_of cmd_apply | grep -n 'verify_install ||' | head -n1 | cut -d: -f1)
# shellcheck disable=SC2016 # the literal text of the script
cleaned_at=$(body_of cmd_apply | grep -n 'rm -rf -- "${staging_dir:?}" "$tarball"' | head -n1 | cut -d: -f1)
[ -n "$verified_at" ] && [ -n "$cleaned_at" ] && [ "$cleaned_at" -gt "$verified_at" ] ||
	fail "apply does not remove its staged update after verifying the install ($verified_at, $cleaned_at)"

# #333: the helper's exit 3 (install-system stopped part-way) is told apart from
# a refusal, which leaves the live install untouched, and points at the backup
# and rollback. A root-owned helper cannot be installed here, so this pins the
# shape; tests/test-lyona-update-root-backups.sh runs the failure as root.
body_of cmd_apply | grep -Fq 'if ((privileged_status == 3)); then' ||
	fail 'apply does not tell a part-way system install from a refused one'
# shellcheck disable=SC2016 # the literal text of the script
body_of cmd_apply | grep -A1 -F 'if ((privileged_status == 3)); then' |
	grep -Fq 'run lyona-update rollback (backup $backup_id)' ||
	fail 'a part-way system install does not say to roll back to its backup'
root_helper_src=$repo/scripts/lyona-update-root
grep -A2 '^die_part_way()' "$root_helper_src" | grep -q 'exit 3' ||
	fail 'lyona-update-root has no exit 3 for a part-way install-system'
grep -Fq 'die_part_way "install-system stopped part-way' "$root_helper_src" ||
	fail 'a failed install-system does not exit 3'
# #334: the progress names both versions before the downgrade prompt, which
# cannot name them itself.
# shellcheck disable=SC2016 # the literal text of the script
body_of cmd_apply | grep -Fq 'status_detail="Installing $requested_version, OLDER than the installed $installed_version (authentication required)"' ||
	fail 'the status before a downgrade prompt does not name both versions'
# shellcheck disable=SC2016
body_of cmd_apply | grep -Fq 'status_detail="Installing $requested_version (authentication required)"' ||
	fail 'the status before a routine prompt changed'

# #336: the root helper builds dwm as lyona's own lyona-build user, never the
# shared nobody, and not while anything runs as it; make is a fixed, checked
# path; the backup's file list cannot be read as tar options; and the downgrade
# guard fails closed on a version it cannot rank. The root test runs these;
# this pins their shape.
grep -Fq 'readonly build_user=lyona-build' "$root_helper_src" || fail 'the root helper does not build as lyona-build'
if grep -Eq 'reuid=nobody|chown -R nobody|runuser -u nobody|passwd nobody' "$root_helper_src"; then
	fail 'the root helper still builds as, or reads back as, nobody'
fi
# shellcheck disable=SC2016
grep -Fq 'pgrep -u "$build_user"' "$root_helper_src" || fail 'the root helper does not refuse a build while a process runs as the build user'
grep -Fq 'readonly make_path=/usr/bin/make' "$root_helper_src" || fail 'the root helper takes make from PATH'
# shellcheck disable=SC2016
grep -Fq 'trusted_file "$make_path"' "$root_helper_src" || fail 'the root helper does not check make'
grep -Fq -- '--verbatim-files-from -cpf' "$root_helper_src" || fail 'the backup tar reads its file list as options'
grep -Fq 'cannot compare' "$root_helper_src" || fail 'the downgrade guard does not fail closed'
grep -Fq 'u lyona-build - ' "$repo/config/systemd/lyona-update.conf" || fail 'no sysusers entry for lyona-build'
# shellcheck disable=SC2016 # the literal text in the Makefile
grep -Fq 'systemd-sysusers ${SYSUSERS_DIR}/lyona-update.conf' "$repo/Makefile" || fail 'install-system does not create the build user'

# #337: the Makefile owns what the helper reads from a release tree. all-root
# names what root builds; GTK_THEME_IDS is the one palette list; only dwm.c
# includes config.h.
grep -q '^all-root:' "$repo/Makefile" || fail 'the Makefile has no all-root target'
grep -Fq 'root_targets=(all-root)' "$root_helper_src" || fail 'the root helper does not build all-root'
# shellcheck disable=SC2016
grep -Fq "tree_make_values \"\$tree\" '\$(GTK_THEME_IDS)'" "$root_helper_src" || fail 'the root helper does not read GTK_THEME_IDS'
[ "$(grep -cF '/^\[theme\./' "$repo/Makefile")" = 1 ] || fail 'the Makefile reads the palettes in more than one place'
[ "$(grep -cF '/^\[theme\./' "$root_helper_src")" = 1 ] || fail 'the root helper reads the palettes in more than its fallback'
[ "$(grep -l '#include "config.h"' "$repo"/*.c)" = "$repo/dwm.c" ] ||
	fail "a source other than dwm.c includes config.h: $(grep -l '#include "config.h"' "$repo"/*.c | tr '\n' ' ')"

# #337: version_rank (lyona-update) and release_rank (lyona-update-root) are two
# copies by design, since the helper sources nothing; the same pairs must order
# the same way through both, and both must refuse the same malformed versions.
rank_probe=$work/rank-probe.sh
{
	extract_function valid_version
	extract_function version_rank
	sed -n '/^release_rank() {$/,/^}$/p' "$root_helper_src"
} >"$rank_probe"
grep -q '^release_rank() {$' "$rank_probe" || fail 'release_rank was not extracted from the root helper'
rank_lt() { # FUNCTION OLDER NEWER: "lt" when FUNCTION ranks OLDER before NEWER
	bash -c '. "$1"; a=$("$2" "$3") && b=$("$2" "$4") && [[ $a < $b ]] && echo lt || echo ge' \
		bash "$rank_probe" "$@"
}
while read -r older newer; do
	[ -n "$older" ] || continue
	[ "$(rank_lt version_rank "$older" "$newer")" = lt ] || fail "version_rank: $older is not older than $newer"
	[ "$(rank_lt release_rank "$older" "$newer")" = lt ] || fail "release_rank: $older is not older than $newer"
	[ "$(rank_lt version_rank "$newer" "$older")" = ge ] || fail "version_rank: $newer ranks below $older"
	[ "$(rank_lt release_rank "$newer" "$older")" = ge ] || fail "release_rank: $newer ranks below $older"
done <<'PAIRS'
2026.08.0 2026.09.0
2026.09.0 2026.10.0
2026.10.0-alpha.1 2026.10.0-beta.1
2026.10.0-beta.1 2026.10.0-beta.2
2026.10.0-beta.9 2026.10.0-beta.10
2026.10.0-beta.6 2026.10.0-rc.1
2026.10.0-rc.1 2026.10.0
2026.10.0 2026.10.1
2026.10.1 2026.11.0
2026.12.0 2027.01.0
PAIRS
for bad in 2026.10.0+hotfix v2026.10.0 2026.10.0-beta 2026.10.0-gamma.1 2026; do
	if bash -c '. "$1"; version_rank "$2"' bash "$rank_probe" "$bad" >/dev/null 2>&1; then
		fail "version_rank accepted $bad"
	fi
	if bash -c '. "$1"; release_rank "$2"' bash "$rank_probe" "$bad" >/dev/null 2>&1; then
		fail "release_rank accepted $bad"
	fi
done

priv_probe=$work/priv-probe.sh
priv_log=$work/priv.log
{
	printf "warn() { printf '%%s\\n' \"\$*\" >&2; }\ndie() { warn \"\$*\"; exit 1; }\n"
	printf "trusted_root_helper() { printf '%%s\\n' /bin/true; }\n"
	printf "write_status_file() { printf 'status %%s %%s\\n' \"\$4\" \"\$5\" >>\"\$DWM_TEST_PRIV_LOG\"; }\n"
	extract_function run_privileged
	extract_function optional_privileged_unavailable
	extract_function cancel_privileged
	extract_function record_cancel
} >"$priv_probe"
for tool in pkexec sudo; do
	stub_command "$tool" <<'SH'
#!/bin/sh
name=$(basename "$0")
if [ "$name" = sudo ] && [ "$1" = -n ]; then
	printf 'sudo -n\n' >>"${DWM_TEST_PRIV_LOG:?}"
	exit "${DWM_TEST_SUDO_N_STATUS:-1}"
fi
printf '%s\n' "$name" >>"${DWM_TEST_PRIV_LOG:?}"
if [ "$name" = pkexec ]; then exit "${DWM_TEST_PKEXEC_STATUS:-0}"; fi
exit 0
SH
done
# run_priv STATUS DISPLAY [tty]: run_privileged with pkexec exiting STATUS, on a
# terminal when the third argument is "tty", else with none (as from Settings).
run_priv() {
	: >"$priv_log"
	if [ "${3:-}" = tty ]; then
		# shellcheck disable=SC2016 # expanded by the inner bash
		PATH="$bin_dir:$PATH" DWM_TEST_PRIV_LOG="$priv_log" DWM_TEST_PKEXEC_STATUS="$1" DISPLAY="$2" \
			SHELL=/bin/sh script -qec "bash -c '. \"\$1\"; run_privileged install-system release' bash $priv_probe" /dev/null \
			>/dev/null 2>&1
	else
		PATH="$bin_dir:$PATH" DWM_TEST_PRIV_LOG="$priv_log" DWM_TEST_PKEXEC_STATUS="$1" DISPLAY="$2" \
			bash -c '. "$1"; run_privileged install-system release' bash "$priv_probe" </dev/null >/dev/null 2>&1
	fi
}
run_priv 0 ':0'
assert_equals pkexec "$(cat "$priv_log")" "escalation when polkit authorizes"
if run_priv 1 ':0'; then fail 'a failed privileged step was reported as success'; fi
assert_equals pkexec "$(cat "$priv_log")" "a failed step must not prompt a second time"
run_priv 127 ':0' tty
assert_equals "$(printf 'pkexec\nsudo')" "$(cat "$priv_log")" "fallback to sudo on a terminal when polkit cannot run"
# #333: a dismissed dialog (126) is a cancel on a terminal too, not a second,
# sudo prompt.
status=0
run_priv 126 ':0' tty || status=$?
assert_equals 4 "$status" "the exit status of a dismissed dialog on a terminal"
assert_equals "$(printf 'pkexec\nstatus cancelled Update cancelled: authorization was not given. Nothing was changed.')" \
	"$(cat "$priv_log")" "a dismissed dialog on a terminal"
# #326: no terminal (started from Settings): a dismissed or refused prompt is a
# cancel, recorded as such, with nothing tried after it and exit status 4.
for pkexec_status in 126 127; do
	status=0
	run_priv "$pkexec_status" ':0' || status=$?
	assert_equals 4 "$status" "the exit status of a cancel (pkexec $pkexec_status)"
	assert_equals "$(printf 'pkexec\nstatus cancelled Update cancelled: authorization was not given. Nothing was changed.')" \
		"$(cat "$priv_log")" "a cancel with no terminal (pkexec $pkexec_status)"
done
run_priv 0 '' tty
assert_equals sudo "$(cat "$priv_log")" "escalation with no graphical session"
# #609: over SSH, pkexec is not tried even with a DISPLAY (forwarded, or the
# desktop's set by hand): polkit could only refuse. sudo asks on the terminal,
# and why is said once, not at every step.
: >"$priv_log"
# shellcheck disable=SC2016 # expanded by the inner bash
PATH="$bin_dir:$PATH" DWM_TEST_PRIV_LOG="$priv_log" DWM_TEST_PKEXEC_STATUS=127 DISPLAY=:0 \
	SSH_CONNECTION='192.0.2.2 50000 192.0.2.1 22' SHELL=/bin/sh \
	script -qec "bash -c '. \"\$1\"; run_privileged install-build-packages cli11 && run_privileged install-system release' bash $priv_probe" /dev/null \
	>"$work/out" 2>&1 || fail "an escalation over SSH failed: $(cat "$work/out")"
assert_equals "$(printf 'sudo\nsudo')" "$(cat "$priv_log")" "escalation over SSH"
assert_equals 1 "$(grep -c 'run over SSH, where polkit cannot authorize; asking with sudo instead' "$work/out")" \
	"the SSH note, once per run"
# No graphical session and no terminal: sudo cannot ask, so it is not tried,
# unless it needs no password.
if run_priv 0 ''; then fail 'an escalation with no agent and no terminal succeeded'; fi
assert_equals 'sudo -n' "$(cat "$priv_log")" "no sudo prompt without a terminal"
# #569: an optional step (lyona-upgrade-all's headers) refused or impossible to
# authorize returns 4 to its caller: nothing recorded as cancelled, the update
# not ended.
run_optional_priv() { # PKEXEC_STATUS DISPLAY
	: >"$priv_log"
	# shellcheck disable=SC2016 # expanded by the inner bash
	PATH="$bin_dir:$PATH" DWM_TEST_PRIV_LOG="$priv_log" DWM_TEST_PKEXEC_STATUS="$1" DISPLAY="$2" \
		bash -c '. "$1"; privileged_optional=true; status=0; run_privileged install-build-packages cli11 || status=$?; printf "returned %s\n" "$status" >>"$DWM_TEST_PRIV_LOG"' \
		bash "$priv_probe" </dev/null >/dev/null 2>&1
}
for pkexec_status in 126 127; do
	run_optional_priv "$pkexec_status" ':0'
	assert_equals "$(printf 'pkexec\nreturned 4')" "$(cat "$priv_log")" "an optional step refused (pkexec $pkexec_status)"
done
run_optional_priv 0 ''
assert_equals "$(printf 'sudo -n\nreturned 4')" "$(cat "$priv_log")" "an optional step with no agent and no terminal"
run_optional_priv 0 ':0'
assert_equals "$(printf 'pkexec\nreturned 0')" "$(cat "$priv_log")" "an optional step authorized"
# #569: the headers installed, a cancelled install says so instead of nothing
# was changed.
: >"$priv_log"
status=0
# shellcheck disable=SC2016 # expanded by the inner bash
PATH="$bin_dir:$PATH" DWM_TEST_PRIV_LOG="$priv_log" DWM_TEST_PKEXEC_STATUS=126 DISPLAY=:0 \
	bash -c '. "$1"; upgrade_all_installed="tomlplusplus cli11"; run_privileged install-system release' \
	bash "$priv_probe" </dev/null >/dev/null 2>&1 || status=$?
assert_equals 4 "$status" "the exit status of a cancel after the headers were installed"
assert_equals "$(printf "pkexec\nstatus cancelled Update cancelled: authorization was not given. Only lyona-upgrade-all's build packages were installed (tomlplusplus cli11); nothing else was changed.")" \
	"$(cat "$priv_log")" "a cancel after the headers were installed"

# #569: install_upgrade_all_packages, run once the update is confirmed: through
# the root helper, whose build then has lyona-upgrade-all; refused, or the
# packages still missing, the update goes on without it and keeps the note.
pkg_probe=$work/pkg-probe.sh
pkg_log=$work/pkg.log
{
	printf "warn() { printf '%%s\\n' \"\$*\" >&2; }\ndie() { warn \"\$*\"; exit 1; }\n"
	printf "write_status() { :; }\n"
	printf "run_privileged() { printf 'priv %%s optional=%%s\\n' \"\$*\" \"\$privileged_optional\" >>\"\$DWM_TEST_PKG_LOG\"; return \"\$DWM_TEST_PRIV_STATUS\"; }\n"
	printf "missing_packages() { printf '%%s' \"\${DWM_TEST_STILL_MISSING:-}\"; }\n"
	printf "staging_make() { printf 'make %%s\\n' \"\$*\" >>\"\$DWM_TEST_PKG_LOG\"; }\n"
	extract_function install_upgrade_all_packages
} >"$pkg_probe"
run_pkg() { # MISSING PRIV_STATUS STILL_MISSING
	: >"$pkg_log"
	# shellcheck disable=SC2016 # expanded by the inner bash
	DWM_TEST_PKG_LOG="$pkg_log" DWM_TEST_PRIV_STATUS="$2" DWM_TEST_STILL_MISSING="$3" \
		bash -c '. "$1"; upgrade_all_missing=$2 upgrade_all_note=note upgrade_all_installed= privileged_optional=false status_target=v
			install_upgrade_all_packages /staging
			printf "after optional=%s missing=%s note=%s installed=%s\n" "$privileged_optional" "$upgrade_all_missing" "$upgrade_all_note" "$upgrade_all_installed" >>"$DWM_TEST_PKG_LOG"' \
		bash "$pkg_probe" "$1" 2>/dev/null
}
run_pkg '' 0 '' || fail 'install_upgrade_all_packages failed with nothing to install'
assert_equals 'after optional=false missing= note=note installed=' "$(cat "$pkg_log")" 'nothing missing: nothing installed or built'
run_pkg 'tomlplusplus cli11' 0 '' || fail 'install_upgrade_all_packages failed'
assert_equals "$(printf 'priv install-build-packages tomlplusplus cli11 optional=true\nafter optional=false missing= note= installed=tomlplusplus cli11')" \
	"$(cat "$pkg_log")" 'installed: the note dropped, nothing built twice'
run_pkg 'cli11' 4 '' || fail 'a refused package install ended the update'
assert_equals "$(printf 'priv install-build-packages cli11 optional=true\nafter optional=false missing=cli11 note=note installed=')" \
	"$(cat "$pkg_log")" 'refused: nothing built, the note kept'
run_pkg 'cli11' 0 'cli11' || fail 'packages still missing ended the update'
assert_equals "$(printf 'priv install-build-packages cli11 optional=true\nafter optional=false missing=cli11 note=note installed=')" \
	"$(cat "$pkg_log")" 'still missing: nothing built, the note kept'
# Installed after the confirmation, before anything is backed up or installed.
confirmed_at=$(body_of cmd_apply | grep -n 'Install %s over the running system' | head -n1 | cut -d: -f1)
# shellcheck disable=SC2016 # the literal text of the script
packages_at=$(body_of cmd_apply | grep -n 'install_upgrade_all_packages "$staging_dir"' | head -n1 | cut -d: -f1)
backup_at=$(body_of cmd_apply | grep -n '^[[:space:]]*backup_live_install$' | head -n1 | cut -d: -f1)
[ -n "$confirmed_at" ] && [ -n "$packages_at" ] && [ -n "$backup_at" ] &&
	[ "$packages_at" -gt "$confirmed_at" ] && [ "$backup_at" -gt "$packages_at" ] ||
	fail "the headers are not installed between the confirmation and the backup ($confirmed_at, $packages_at, $backup_at)"

# ── #627: one update at a time ──────────────────────────────────────────
# A second one is refused, and leaves the first one's status and log alone.
printf 'the running update\n' >"$state_home/lyona/update.log"
printf 'the running status\n' >"$state_home/lyona/update.status"
(
	flock -n 9 || exit 1
	for refused in "apply --file $source_tarball --version $source_version --yes" rollback; do
		# shellcheck disable=SC2086 # words of a command
		if run_update $refused >"$work/out" 2>&1 9>&-; then exit 2; fi
		grep -Fq 'another update or rollback is running' "$work/out" || exit 3
	done
) 9>>"$state_home/lyona/update.lock" || {
	lyona_show_file "$work/out"
	fail 'a second update was not refused while one runs'
}
assert_equals 'the running update' "$(cat "$state_home/lyona/update.log")" 'the log of the running update'
assert_equals 'the running status' "$(cat "$state_home/lyona/update.status")" 'the status of the running update'
rm -f "$state_home/lyona/update.status"
# What outlives the run, a restarted Quickshell or the log's tee, does not hold
# the lock on: that would refuse every later update.
lock_probe=$work/lock-probe.sh
{
	printf "warn() { printf '%%s\\n' \"\$*\" >&2; }\ndie() { warn \"\$*\"; exit 1; }\n"
	extract_function take_update_lock
	extract_function start_operation_log
} >"$lock_probe"
# shellcheck disable=SC2016 # expanded by the inner bash
state_home="$state_home" log_file="$work/lock-probe.log" bash -c '. "$1"
	take_update_lock
	start_operation_log apply
	sleep 20 9>&- &
	echo $! >"$2"' bash "$lock_probe" "$work/lock-sleeper" >/dev/null 2>&1
flock -n "$state_home/lyona/update.lock" true || fail 'the lock is still held after the update ended'
kill "$(cat "$work/lock-sleeper")" 2>/dev/null || :
# shellcheck disable=SC1003,SC2016 # the literal text of the script
assert_equals 0 "$(grep -E '^[^#]*(runtime_verify 1|quickshell" action|controlcenter" action|install-user \\|XDG_STATE_HOME="\$state_home"; then)' "$helper" |
	grep -vc -e '9>&-' -e 'install-user \\')" 'a step that may start a program that stays holds the lock'

# The root helper never sees this shell's WITH_UPGRADE_ALL, so what the check
# expects of its build must not depend on it.
# shellcheck disable=SC2016 # the literal text of the script
if body_of cmd_apply | grep -Fq '${WITH_UPGRADE_ALL'; then
	fail 'the check after an update follows a setting the root helper does not get'
fi

# ── #627: leftovers of earlier updates ──────────────────────────────────
updates=$state_home/lyona/updates
mkdir -p "$updates/2025.01.0/scripts" "$updates/notes" "$updates/$source_version"
touch "$updates/lyona-2025.01.0.tar.gz" "$updates/.lyona-2025.01.0.tar.gz.AbCdEf" "$updates/mine.txt"
ln -s "$work" "$updates/2025.02.0"
cp "$source_tarball" "$updates/lyona-2025.03.0.tar.gz"
seed_release "$source_version" "$source_sha"
run_update apply --file "$updates/lyona-2025.03.0.tar.gz" --version "$source_version" --dry-run >/dev/null 2>"$work/err" || {
	lyona_show_file "$work/err"
	fail 'a dry run beside leftovers failed'
}
for gone in 2025.01.0 lyona-2025.01.0.tar.gz .lyona-2025.01.0.tar.gz.AbCdEf; do
	[ ! -e "$updates/$gone" ] || fail "an earlier update's $gone was left behind"
done
for kept in notes mine.txt 2025.02.0 lyona-2025.03.0.tar.gz; do
	[ -e "$updates/$kept" ] || fail "$kept was removed with the leftovers"
done
rm -rf "$updates"

# ── #627: a cancelled or refused update leaves no backup behind ─────────
# With the real trap, by how the privileged step ended: 1 refused, 4 cancelled;
# a part-way install (3) and a signal keep it, the way back.
exit_probe=$work/exit-probe.sh
{
	printf 'unused_backup_dir=\nwrite_status_file() { :; }\nnotify_outcome() { :; }\nwarn() { :; }\n'
	extract_function report_status_failure
} >"$exit_probe"
for case in 1:gone 4:gone 3:kept 130:kept 143:kept 0:kept; do
	mkdir -p "$work/a-backup"
	# shellcheck disable=SC2016 # expanded by the inner bash
	bash -c '. "$1"; unused_backup_dir=$2; status_written=true; trap report_status_failure EXIT; exit "$3"' \
		bash "$exit_probe" "$work/a-backup" "${case%%:*}" >/dev/null 2>&1 || :
	if [ -d "$work/a-backup" ]; then found=kept; else found=gone; fi
	assert_equals "${case#*:}" "$found" "the backup after exit ${case%%:*}"
	rm -rf "$work/a-backup"
done

# ── a signal between the two halves of an install ───────────────────────
# Once the root helper installs it goes on to the end, so the user's half must
# follow, whatever happens to the terminal. The real lines of cmd_apply, in a
# process group of their own that gets the signal as a terminal's would. env: a
# test run in the background starts with SIGINT ignored, which bash cannot undo.
{
	printf 'warn() { printf "%%s\\n" "$*" >&2; }\ndie() { warn "$*"; exit 1; }\n'
	extract_function defer_signals
	extract_function record_cancel
	cat <<'EOF'
write_status_file() { :; }
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'printf "%s\n" "${unused_backup_dir:-used}" >"$PROBE/backup"' EXIT
interrupted=
status_phase= status_detail= status_target= install_subcommand= tarball= checksum= requested_version=2 config_h_arg=
backup_id=1 bundle_path= keep_backups=5 staging_dir=/staged config_home= data_home= state_home=
unused_backup_dir=unused signature_verified=true
# The root helper: it ignores the signals from when it writes, or was still
# building when one ended it.
run_privileged() {
	case $PROBE_WHEN in
	install) bash -c 'trap "" HUP INT TERM; kill -s "$1" 0; sleep 0.2; echo system >>"$PROBE/log"' bash "$PROBE_SIGNAL" ;;
	build) bash -c 'kill -s "$1" 0; sleep 5' bash "$PROBE_SIGNAL" ;;
	*) echo system >>"$PROBE/log" ;;
	esac
}
EOF
	body_of cmd_apply | sed -n "/^\tdefer_signals\$/,/^\ttrap 'exit 143' TERM\$/p"
	# shellcheck disable=SC2016 # expanded by the probe
	printf 'echo finished >>"$PROBE/log"\n'
} >"$work/signal-probe.sh"
mkdir -p "$work/signal-bin"
cat >"$work/signal-bin/make" <<'EOF'
#!/bin/sh
[ "$PROBE_WHEN" != user ] || { kill -s "$PROBE_SIGNAL" -- "-$PROBE_GROUP"; sleep 0.2; }
echo user >>"$PROBE/log"
EOF
chmod +x "$work/signal-bin/make"
for when in install user; do
	for signal in HUP INT TERM; do
		rm -f "$work/log"
		status=0
		# shellcheck disable=SC2016 # expanded by the inner bash
		PATH="$work/signal-bin:$PATH" PROBE="$work" PROBE_WHEN=$when PROBE_SIGNAL=$signal \
			env --default-signal=HUP,INT,TERM setsid -w bash -c 'export PROBE_GROUP=$$; . "$1"' bash "$work/signal-probe.sh" 2>"$work/err" || status=$?
		assert_equals 0 "$status" "an update that got SIG$signal during the $when half"
		assert_equals 'system user finished' "$(tr '\n' ' ' <"$work/log" | sed 's/ $//')" "what ran after SIG$signal during the $when half"
		assert_equals used "$(cat "$work/backup")" 'the backup of an install that was made'
	done
done
rm -f "$work/log"
status=0
# shellcheck disable=SC2016 # expanded by the inner bash
PATH="$work/signal-bin:$PATH" PROBE="$work" PROBE_WHEN=build PROBE_SIGNAL=INT \
	env --default-signal=HUP,INT,TERM setsid -w bash -c 'export PROBE_GROUP=$$; . "$1"' bash "$work/signal-probe.sh" 2>"$work/err" || status=$?
assert_equals 4 "$status" 'an update interrupted before it installed'
assert_contains "$work/err" 'Update cancelled. Nothing was changed.'
assert_equals unused "$(cat "$work/backup")" 'the backup of an install that was never made'
[ ! -e "$work/log" ] || fail 'an update interrupted before it installed went on'

# The log outlives the terminal: with tee gone, the next line would end the run.
{
	extract_function start_operation_log
	cat <<'EOF'
self=lyona-update
log_file=$PROBE/logged/update.log
trap : HUP INT TERM
start_operation_log apply
printf 'before\n'
sleep 0.2
kill -s "$PROBE_SIGNAL" 0
sleep 0.2
printf 'after\n'
printf 'after on stderr\n' >&2
echo survived >"$PROBE/survived"
EOF
} >"$work/log-probe.sh"
for signal in HUP INT TERM; do
	rm -rf "$work/logged" "$work/survived"
	PROBE="$work" PROBE_SIGNAL=$signal env --default-signal=HUP,INT,TERM setsid -w bash "$work/log-probe.sh" 2>&1 | true
	tries=0
	until [ -e "$work/survived" ] && grep -Fxq 'after on stderr' "$work/logged/update.log" 2>/dev/null; do
		tries=$((tries + 1))
		[ "$tries" -lt 100 ] || fail "the run ended with its log after SIG$signal and a reader that was gone"
		sleep 0.05
	done
	assert_line "$work/logged/update.log" after
done

# ── rollback: key bindings an update had moved ──────────────────────────
{
	printf 'warn() { printf "%%s\\n" "$*" >&2; }\n'
	extract_function revert_hotkeys
} >"$work/revert.sh"
revert() { # FILE RESTORED NEWER
	# shellcheck disable=SC2016 # expanded by the inner bash
	bash -c '. "$1"; revert_hotkeys "$2" "$3" <"$4"' bash "$work/revert.sh" "$1" "$2" "$3" 2>"$work/err"
}
mkdir -p "$work/keys"
newer_keys=$repo/config/hotkeys.toml
migration=$(sed -n '/^# After 2026.12.0:/,$p' "$repo/scripts/hotkeys-migrations")
old_suspend=$(printf '%s\n' "$migration" | sed -n 's/^- //p' | head -n1)
new_suspend=$(printf '%s\n' "$migration" | sed -n 's/^+ //p' | head -n1)
lock_key=$(printf '%s\n' "$migration" | sed -n 's/^+? //p' | head -n1)
[ -n "$old_suspend" ] && [ -n "$new_suspend" ] && [ -n "$lock_key" ] || fail 'the Suspend migration was not found'
for line in "$new_suspend" "$lock_key"; do
	grep -Fxq -- "$line" "$newer_keys" || fail 'the shipped hotkeys.toml does not have the migrated lines'
done
# The release before: the old Suspend line, no lock key.
awk -v old="$old_suspend" -v new="$new_suspend" -v lock="$lock_key" '$0 == lock { next } $0 == new { print old; next } { print }' \
	"$newer_keys" >"$work/keys/restored.toml"
own_line='    { mod="SUPER",            key="z",       desc="Mine",                    func="spawn",       exec=["mine"] },'
awk -v own="$own_line" '/key="F1"/ && !done { print own; done = 1 } { print }' "$work/keys/restored.toml" >"$work/keys/before.toml"
awk -v own="$own_line" '/key="F1"/ && !done { print own; done = 1 } { print }' "$newer_keys" >"$work/keys/user.toml"
chmod 600 "$work/keys/user.toml"
revert "$work/keys/user.toml" "$work/keys/restored.toml" "$newer_keys" || fail 'the key bindings were not put back'
cmp "$work/keys/before.toml" "$work/keys/user.toml" || fail 'the key bindings after a rollback are not the ones before the update'
assert_equals 600 "$(stat -c %a "$work/keys/user.toml")" 'the mode of hotkeys.toml after a rollback'
set -- "$work"/keys/user.toml.bak.*
[ -f "$1" ] || fail 'the rollback kept no copy of hotkeys.toml'
rm -f "$@"
# Changed by the user, or already the restored release's: left alone.
printf '%s\n' "$lock_key" | sed 's/Lock the screen/Lock it/' >>"$work/keys/user.toml"
cp "$work/keys/user.toml" "$work/keys/expected.toml"
revert "$work/keys/user.toml" "$work/keys/restored.toml" "$newer_keys" || fail 'a hotkeys.toml with nothing to put back failed'
cmp "$work/keys/expected.toml" "$work/keys/user.toml" || fail 'a line the user changed was put back'
set -- "$work"/keys/user.toml.bak.*
[ ! -e "$1" ] || fail 'a hotkeys.toml with nothing to put back was backed up'
revert "$work/keys/user.toml" "$work/keys/missing.toml" "$newer_keys" || fail 'a restored release without its defaults failed the rollback'
# The rollback reads the newer defaults before the restore replaces them.
# shellcheck disable=SC2016 # the helper's own source text
keys_line=$(line_of 'newer_hotkeys=$(cat')
[ -n "$keys_line" ] && [ "$keys_line" -lt "$privileged_line" ] || fail 'rollback reads the newer key bindings after they are replaced'
# shellcheck disable=SC2016 # the helper's own source text
revert_line=$(line_of 'revert_hotkeys "$config_home')
[ -n "$revert_line" ] && [ "$revert_line" -gt "$privileged_line" ] || fail 'rollback does not put the key bindings back'
# shellcheck disable=SC2016
body_of cmd_apply | grep -Fq '((privileged_status < 128)) || privileged_status=3' ||
	fail 'an install ended by a signal is reported as untouched'

# ── #627: a checksum that could not be read is not remembered ───────────
reset_curl_responses
valid_user_record 2026.08.0 | write_user_record
seed_release 2026.09.0
sums_key=$(printf '%s' "$github_api/assets/lyona-2026.09.0-SHA256SUMS" | tr -c 'A-Za-z0-9' '_')
mv "$responses_dir/$sums_key" "$work/sums"
run_update check >/dev/null 2>&1 || :
[ -z "$(find "$cache_home/lyona" -type f 2>/dev/null)" ] || fail 'a release without its checksum was cached'
mv "$work/sums" "$responses_dir/$sums_key"
run_update check >/dev/null
[ -n "$(find "$cache_home/lyona" -type f)" ] || fail 'a complete release was not cached'
reset_curl_responses

# ── #627: the sudo prompt names what it approves ────────────────────────
stub_command sudo <<'SH'
#!/bin/sh
printf '%s\n' "$@" >>"${DWM_TEST_PRIV_LOG:?}"
SH
sudo_says() { # AGAIN
	: >"$priv_log"
	# shellcheck disable=SC2016 # expanded by the inner bash
	PATH="$bin_dir:$PATH" DWM_TEST_PRIV_LOG="$priv_log" DISPLAY='' SHELL=/bin/sh script -qec "bash -c '. \"\$1\"
		privileged_what=\"Install lyona 1, which is NOT VERIFIED\" privileged_ask_again=$1
		run_privileged install-unverified release' bash $priv_probe" /dev/null >/dev/null 2>&1
}
sudo_says true
assert_contains "$priv_log" 'Install lyona 1, which is NOT VERIFIED'
grep -Fxq -- '-k' "$priv_log" || fail 'an unverified install is approved by a remembered password'
sudo_says false
if grep -Fxq -- '-k' "$priv_log"; then fail 'a routine install ignores the remembered password'; fi

# ── --help / usage ───────────────────────────────────────────────────────
status=$(run_update --help)
assert_string_contains "$status" 'Usage: lyona-update'
# #334: the flag is described, not only listed.
assert_string_contains "$status" '--allow-downgrade installs a release older than the installed'
assert_string_contains "$status" 'use rollback instead'

if run_update bogus-command >"$work/out" 2>&1; then
	fail "unknown subcommand unexpectedly succeeded"
fi
assert_contains "$work/out" 'Usage: lyona-update'

# #325: lyona_install_layout's defaults follow the Makefile (DATADIR is
# /usr/share for PREFIX /usr and /usr/local, else PREFIX/share), an explicit
# PREFIX is used when no record names one, and a record value with ".." is not.
layout_of() { # RECORD [VAR=VALUE...]
	layout_record=$1
	shift
	# shellcheck disable=SC2016 # expanded by the inner bash
	env -u PREFIX -u MANPREFIX -u DATADIR -u XSESSIONSDIR "$@" DWM_TEST_SYSTEM_RECORD="$layout_record" bash -c \
		'. "$1/scripts/dwm-paths.sh"; lyona_install_layout; printf "%s %s %s %s" "$PREFIX" "$MANPREFIX" "$DATADIR" "$XSESSIONSDIR"' \
		bash "$repo"
}
[ "$(layout_of /nonexistent)" = '/usr/local /usr/local/share/man /usr/share /usr/share/xsessions' ] ||
	fail "default layout: $(layout_of /nonexistent)"
[ "$(layout_of /nonexistent PREFIX=/opt/x)" = '/opt/x /opt/x/share/man /opt/x/share /usr/share/xsessions' ] ||
	fail "PREFIX-only layout: $(layout_of /nonexistent PREFIX=/opt/x)"
printf 'LYONA_PREFIX=/usr\nLYONA_DATADIR=/srv/../etc\n' >"$work/layout-record"
[ "$(layout_of "$work/layout-record")" = '/usr /usr/share/man /usr/share /usr/share/xsessions' ] ||
	fail "a record value with .. was used: $(layout_of "$work/layout-record")"

# ── architectures (#53): a release serves the architectures it marks ──
# One release lists the architectures it serves as empty lyona-VERSION-architecture-ARCH
# assets. No marker at all means x86_64 only (every release before ARM).
arch_release() { # VERSION [ARCH...]: a release object with those markers
	version=$1
	shift
	printf '{"tag_name":"v%s","published_at":"2026-11-01T00:00:00Z","assets":[' "$version"
	printf '{"name":"lyona-%s.tar.gz","browser_download_url":"%s/a/%s.tar.gz","size":1}' "$version" "$github_api" "$version"
	for a in "$@"; do
		printf ',{"name":"lyona-%s-architecture-%s","browser_download_url":"%s/a/m","size":0}' "$version" "$a" "$github_api"
	done
	printf ']}'
}
latest_url=$github_api/repos/$github_repo/releases/latest
list_url=$github_api/repos/$github_repo/releases
arch_check() { # ARCH CHANNEL
	test_arch=$1 run_update check --channel "$2"
}

# aarch64 never takes an unmarked (pre-ARM) release, even at the same version.
reset_curl_responses
valid_user_record 2026.10.0-beta.7 | write_user_record
arch_release 2026.10.0-beta.7 | canned_response "$latest_url"
{
	printf '['
	arch_release 2026.10.0-beta.7
	printf ']'
} | canned_response "$list_url"
status=$(arch_check aarch64 stable)
assert_string_contains "$status" "$(printf 'state\tunknown')"
assert_string_contains "$status" 'No aarch64 release has been published on the stable channel yet.'
# x86_64 is unchanged by it.
status=$(arch_check x86_64 stable)
assert_string_contains "$status" "$(printf 'state\tcurrent')"

# A release marked for both is offered to both.
reset_curl_responses
valid_user_record 2026.10.0-beta.7 | write_user_record
arch_release 2026.11.0 x86_64 aarch64 | canned_response "$latest_url"
for a in x86_64 aarch64; do
	status=$(arch_check "$a" stable)
	assert_string_contains "$status" "$(printf 'state\tbehind')"
	assert_string_contains "$status" "$(printf 'available\t2026.11.0')"
done

# A release marked for aarch64 only is not offered to x86_64, which is left
# with nothing; aarch64 gets it.
reset_curl_responses
valid_user_record 2026.10.0-beta.7 | write_user_record
arch_release 2026.11.0 aarch64 | canned_response "$latest_url"
{
	printf '['
	arch_release 2026.11.0 aarch64
	printf ']'
} | canned_response "$list_url"
status=$(arch_check x86_64 stable)
assert_string_contains "$status" "$(printf 'state\tunknown')"
status=$(arch_check aarch64 stable)
assert_string_contains "$status" "$(printf 'available\t2026.11.0')"

# The latest stable release is not for this machine, an older one is: it
# is the one offered.
reset_curl_responses
valid_user_record 2026.10.0-beta.7 | write_user_record
arch_release 2026.12.0 x86_64 | canned_response "$latest_url"
{
	printf '['
	arch_release 2026.12.0 x86_64
	printf ','
	arch_release 2026.11.0 x86_64 aarch64
	printf ']'
} | canned_response "$list_url"
status=$(arch_check aarch64 stable)
assert_string_contains "$status" "$(printf 'available\t2026.11.0')"
status=$(arch_check x86_64 stable)
assert_string_contains "$status" "$(printf 'available\t2026.12.0')"

# The preview channel takes the newest release that serves the machine.
reset_curl_responses
valid_user_record 2026.10.0-beta.7 | write_user_record
{
	printf '['
	arch_release 2026.12.0-beta.1 x86_64
	printf ','
	arch_release 2026.11.0-beta.1 x86_64 aarch64
	printf ']'
} | canned_response "$list_url"
status=$(arch_check aarch64 preview)
assert_string_contains "$status" "$(printf 'available\t2026.11.0-beta.1')"
status=$(arch_check x86_64 preview)
assert_string_contains "$status" "$(printf 'available\t2026.12.0-beta.1')"

# apply refuses, on aarch64, a tree that has no Arch Linux ARM support, whatever
# the release listing said or --file was given (checked after the signature).
reset_curl_responses
valid_user_record 2026.10.0-beta.7 | write_user_record
mkdir -p "$work/noarm"
tar -xzf "$source_tarball" -C "$work/noarm"
noarm_tree=$(find "$work/noarm" -mindepth 1 -maxdepth 1 -type d | head -1)
sed -i 's/archarm/nonarm/g' "$noarm_tree/scripts/dwm-utils.sh"
tar -czf "$work/noarm.tar.gz" -C "$work/noarm" "$(basename "$noarm_tree")"
noarm_sha=$(sha256sum "$work/noarm.tar.gz" | cut -d' ' -f1)
if test_arch=aarch64 run_update apply --file "$work/noarm.tar.gz" --version 2026.11.0 \
	--sha256 "$noarm_sha" --yes >"$work/out" 2>&1; then
	fail 'a tree without Arch Linux ARM support was installed on aarch64'
fi
assert_contains "$work/out" 'has no Arch Linux ARM support; refusing to install it on this aarch64 machine'
assert_no_file "$state_home/lyona/updates/2026.11.0/scripts/dwm-utils.sh"
rm -rf "$work/noarm" "$work/noarm.tar.gz"
reset_curl_responses

printf 'lyona-update contract: PASS\n'
