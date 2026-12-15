#!/usr/bin/env bash
# shellcheck disable=SC2016 # stub bodies and TOML are written literally
#
# lyona-upgrade-all phase 3c (#566): containers, VMs and other package
# managers, against fake tools on PATH. Each step has the two tests D-37
# decision 7 asks for: tool missing -> skipped with the reason; tool present
# -> the expected command lines, in order, with the expected sudo use. Fixed
# system paths (/run/snapd.socket, /var/lib/waydroid, /nix/...) are made
# under LYONA_UPGRADE_ALL_TEST_ROOT.

# shellcheck source=tests/lib.sh
. "$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/lib.sh"
set -euo pipefail
make_workspace

bin=$repo/lyona-upgrade-all/build/lyona-upgrade-all
[[ -x $bin ]] || {
	printf 'SKIP: lyona-upgrade-all is not built (run make lyona-upgrade-all)\n'
	exit 77
}
if [[ $(id -u) -eq 0 ]]; then
	printf 'SKIP: run this test as an unprivileged user (lyona-upgrade-all refuses root)\n'
	exit 77
fi

# shellcheck source=tests/lib-upgrade-all.sh
. "$tests_dir/lib-upgrade-all.sh"

root=$work/root
# reset, and a fresh test root.
fresh() {
	reset
	rm -rf "${root:?}"
	mkdir -p "$root"
	extra_env=(LYONA_UPGRADE_ALL_TEST_ROOT="$root")
}

# ── Tool missing: skipped, with the reason ───────────────────────────────

# step|title|reason
while IFS='|' read -r step title reason; do
	[[ -n $step ]] || continue
	fresh
	run --only "$step" --show-skipped
	expect_status 0
	assert_contains "$out" "$title: skipped: $reason"
	expect_log
done <<'EOF'
am|AM|neither am nor appman is installed
app_manager|AppManager|app-manager is not installed
bin|bin|bin is not installed
brew_formula|Homebrew formulae|brew is not installed
colima|Colima|colima is not installed
containers|Container images|docker is not installed
cpak|cpak|cpak is not installed
distrobox|distrobox|distrobox is not installed
dkp_pacman|devkitPro pacman|dkp-pacman is not installed
falconf|falconf|falconf is not installed
flatpak|Flatpak|flatpak is not installed
gearlever|Gear Lever|flatpak is not installed
guix|Guix|guix is not installed
home_manager|Home Manager|home-manager is not installed
install_release|Install Release|install-release is not installed
lure|LURE|lure is not installed
nix|Nix|nix is not installed
pacdef|pacdef|pacdef is not installed
pkgfile|pkgfile|off unless pkgfile.enable = true
pkgit|pkgit|pkgit is not installed
snap|Snap|snap is not installed
soar|soar|soar is not installed
stew|stew|stew is not installed
toolbx|Toolbx|toolbox is not installed
vagrant|Vagrant|vagrant is not installed
waydroid|Waydroid|waydroid is not installed
zerobrew|zerobrew|zb is not installed
EOF

# --list-steps: 27 implemented; app_man and nix_helper left out.
fresh
run --list-steps
expect_status 0
listed=$(listed_available 'phase 3c, #566')
assert_equals 27 "$listed" 'phase 3c steps listed as implemented'
assert_contains "$out" $'app_man\tleft-out\tis deprecated in Topgrade 18'
assert_contains "$out" $'nix_helper\tleft-out\tis deprecated in Topgrade 18'

# ── Tool present: fixed commands ─────────────────────────────────────────

# step|tools|args|expected lines (; separated)
while IFS='|' read -r step tools args wanted; do
	[[ -n $step ]] || continue
	fresh
	for name in $tools; do tool "$name"; done
	# shellcheck disable=SC2086 # args are words
	run --only "$step" $args
	expect_status 0
	IFS=';' read -r -a expected <<<"${wanted//FAKE/$fake}"
	expect_log "${expected[@]}"
done <<'EOF'
am|am||am -u;am reinstall
am|appman||appman -u;appman reinstall
app_manager|app-manager||app-manager --update-all
bin|bin||bin update
brew_formula|brew||brew update;brew upgrade --formula
distrobox|distrobox||distrobox upgrade --all
dkp_pacman|dkp-pacman||sudo FAKE/dkp-pacman -Syu;dkp-pacman -Syu
dkp_pacman|dkp-pacman|-y|sudo FAKE/dkp-pacman -Syu --noconfirm;dkp-pacman -Syu --noconfirm
falconf|falconf||falconf sync
flatpak|flatpak||flatpak update --user;flatpak update --system
flatpak|flatpak|-y|flatpak update --user -y;flatpak update --system -y
guix|guix||guix pull;guix package --upgrade
install_release|install-release||install-release upgrade
lure|lure||lure upgrade
pkgit|pkgit||pkgit -u
stew|stew||stew upgrade --all
zerobrew|zb||zb update;zb upgrade
EOF
# (FAKE stands for the fake folder in the table above.)

# Guix: the upgrade uses the guix the pull installed, once it is there.
fresh
tool guix
mkdir -p "$work/xdg/guix/current/bin"
tool_in "$work/xdg/guix/current/bin" guix 'echo "(the pulled guix)" >>"$0.ran"'
run --only guix
expect_status 0
expect_log "guix pull" "guix package --upgrade"
assert_file "$work/xdg/guix/current/bin/guix.ran"

# Config keys.
fresh
tool brew
printf '[brew]\nautoremove = true\nfetch_head = true\n' | config
run --only brew_formula
expect_status 0
expect_log "brew update" "brew upgrade --formula --fetch-HEAD" "brew autoremove"
fresh
tool flatpak
printf '[flatpak]\nuse_sudo = true\n' | config
run --only flatpak
expect_status 0
expect_log "flatpak update --user" "sudo $fake/flatpak update --system" "flatpak update --system"
fresh
tool distrobox
printf '[distrobox]\ncontainers = ["arch", "deb"]\nuse_root = true\n' | config
run --only distrobox
expect_status 0
expect_log "distrobox upgrade arch deb --root"
fresh
tool pkgfile
printf '[pkgfile]\nenable = true\n' | config
run --only pkgfile
expect_status 0
expect_log "sudo $fake/pkgfile --update" "pkgfile --update"

# ── Self-updating tools: only their own install updates itself ───────────

fresh
tool cpak
run --only cpak
expect_status 0
expect_log "cpak self-update" "cpak update"
fresh
system_tool cpak
run --only cpak
expect_status 0
expect_log "cpak update"
fresh
tool soar
run --only soar -y
expect_status 0
expect_log "soar sync" "soar update" "soar self update -y"
fresh
system_tool soar
run --only soar
expect_status 0
expect_log "soar sync" "soar update"

# ── Gear Lever: only when its Flatpak is installed ───────────────────────

fresh
tool flatpak 'case $1 in info) exit 0 ;; esac'
run --only gearlever
expect_status 0
expect_log "flatpak info it.mijorus.gearlever" "flatpak run it.mijorus.gearlever --update --all"
fresh
# A read only checks: what it says on standard error stays off the terminal
# (seen on the XPS: "error: it.mijorus.gearlever ... not installed"); -vv
# shows it.
tool flatpak 'case $1 in info) echo "error: it.mijorus.gearlever not installed" >&2; exit 1 ;; esac'
run --only gearlever --show-skipped
expect_status 0
assert_contains "$out" 'Gear Lever: skipped: Gear Lever (Flatpak it.mijorus.gearlever) is not installed'
assert_not_contains "$out" 'error: it.mijorus.gearlever not installed'
expect_log "flatpak info it.mijorus.gearlever"
run --only gearlever -vv
assert_contains "$out" 'error: it.mijorus.gearlever not installed'

# ── Home Manager and nh (misc.nix_handler) ───────────────────────────────

fresh
tool home-manager
run --only home_manager
expect_status 0
expect_log "home-manager switch"
fresh
tool home-manager
printf '[linux]\nhome_manager_arguments = ["--flake", "file"]\n' | config
run --only home_manager
expect_status 0
expect_log "home-manager switch --flake file"
fresh
tool home-manager
tool nh
run --only home_manager
expect_status 0
expect_log "nh home switch"
# Arguments are home-manager's: with autodetect they pick it over nh, and
# nh (nix_handler = "nh") never gets them.
fresh
tool home-manager
tool nh
printf '[linux]\nhome_manager_arguments = ["--flake", "file"]\n' | config
run --only home_manager
expect_status 0
expect_log "home-manager switch --flake file"
fresh
tool home-manager
tool nh
printf '[misc]\nnix_handler = "nh"\n[linux]\nhome_manager_arguments = ["--flake", "file"]\n' | config
run --only home_manager
expect_status 0
expect_log "nh home switch"
fresh
tool nh
printf '[linux]\nhome_manager_arguments = ["--flake", "file"]\n' | config
run --only home_manager
expect_status 0
expect_log "nh home switch"
fresh
tool home-manager
tool nh
printf '[misc]\nnix_handler = "vanilla"\n' | config
run --only home_manager
expect_status 0
expect_log "home-manager switch"
fresh
tool home-manager
printf '[misc]\nnix_handler = "nh"\n' | config
run --only home_manager --show-skipped
expect_status 0
assert_contains "$out" 'Home Manager: skipped: nh is not installed'
expect_log

# ── Nix ──────────────────────────────────────────────────────────────────

# pacman's (or another non-installer) nix: the user's packages only.
fresh
tool nix
tool nix-channel
tool nix-env
printf '[linux]\nnix_env_arguments = "--prebuilt-only"\n' | config
run --only nix
expect_status 0
expect_log "nix --extra-experimental-features nix-command config show use-xdg-base-directories" \
	"nix-channel --update" "nix-env --upgrade --prebuilt-only"
# A `nix profile` profile.
fresh
tool nix
mkdir -p "$work/home/.nix-profile"
printf '{}\n' >"$work/home/.nix-profile/manifest.json"
run --only nix
expect_status 0
expect_log "nix --extra-experimental-features nix-command config show use-xdg-base-directories" \
	"nix --extra-experimental-features nix-command flakes profile upgrade --all"
# With use-xdg-base-directories, the XDG profile is the active one: a
# manifest.json left in ~/.nix-profile does not count.
fresh
tool nix 'case $3 in config) echo true ;; esac'
tool nix-env
mkdir -p "$work/home/.nix-profile"
printf '{}\n' >"$work/home/.nix-profile/manifest.json"
run --only nix
expect_status 0
expect_log "nix --extra-experimental-features nix-command config show use-xdg-base-directories" "nix-env --upgrade"
fresh
tool nix 'case $3 in config) echo true ;; esac'
mkdir -p "$work/home/.local/state/nix/profile"
printf '{}\n' >"$work/home/.local/state/nix/profile/manifest.json"
run --only nix
expect_status 0
expect_log "nix --extra-experimental-features nix-command config show use-xdg-base-directories" \
	"nix --extra-experimental-features nix-command flakes profile upgrade --all"
# The installer's single-user Nix: a nix-env profile (manifest.nix) whose
# bin/nix is found first upgrades Nix as the user.
fresh
mkdir -p "$work/home/.nix-profile/bin"
: >"$work/home/.nix-profile/manifest.nix"
tool_in "$work/home/.nix-profile/bin" nix
tool_in "$work/home/.nix-profile/bin" nix-env
extra_env+=(PATH="$work/home/.nix-profile/bin:$fake:$sysbin")
run --only nix
expect_status 0
expect_log "nix --extra-experimental-features nix-command config show use-xdg-base-directories" \
	"nix upgrade-nix" "nix-env --upgrade"
# The profile comes from where nix-env is, as upgrade-nix finds it: a nix
# found elsewhere first (a link in ~/.local/bin) still upgrades it.
fresh
mkdir -p "$work/home/.nix-profile/bin"
: >"$work/home/.nix-profile/manifest.nix"
tool nix
tool_in "$work/home/.nix-profile/bin" nix-env
extra_env+=(PATH="$fake:$work/home/.nix-profile/bin:$sysbin")
run --only nix
expect_status 0
expect_log "nix --extra-experimental-features nix-command config show use-xdg-base-directories" \
	"nix upgrade-nix" "nix-env --upgrade"
# A `nix profile` profile (manifest.json) cannot use upgrade-nix: only its
# packages are upgraded.
fresh
mkdir -p "$work/home/.nix-profile/bin"
printf '{}\n' >"$work/home/.nix-profile/manifest.json"
tool_in "$work/home/.nix-profile/bin" nix
extra_env+=(PATH="$work/home/.nix-profile/bin:$fake:$sysbin")
run --only nix
expect_status 0
expect_log "nix --extra-experimental-features nix-command config show use-xdg-base-directories" \
	"nix --extra-experimental-features nix-command flakes profile upgrade --all"
# The multi-user install, in the default profile: with sudo.
fresh
mkdir -p "$root/nix/var/nix/profiles/default/bin"
: >"$root/nix/var/nix/profiles/default/manifest.nix"
tool_in "$root/nix/var/nix/profiles/default/bin" nix
tool_in "$root/nix/var/nix/profiles/default/bin" nix-env
extra_env+=(PATH="$root/nix/var/nix/profiles/default/bin:$fake:$sysbin")
run --only nix
expect_status 0
expect_log "nix --extra-experimental-features nix-command config show use-xdg-base-directories" \
	"sudo $root/nix/var/nix/profiles/default/bin/nix upgrade-nix --profile $root/nix/var/nix/profiles/default" \
	"nix upgrade-nix --profile $root/nix/var/nix/profiles/default" "nix-env --upgrade"

# ── pacdef: 1.0 and later ────────────────────────────────────────────────

fresh
tool pacdef 'case $1 in version) echo "pacdef 1.6.0" ;; esac'
run --only pacdef -y
expect_status 0
expect_log "pacdef version" "pacdef package sync --noconfirm"
fresh
tool pacdef 'case $1 in version) echo "pacdef 0.8.2" ;; esac'
run --only pacdef --show-skipped
expect_status 0
assert_contains "$out" 'pacdef: skipped: pacdef before 1.0 is not supported'
expect_log "pacdef version"

# ── snap and Waydroid: only when their service is set up ─────────────────

fresh
tool snap
run --only snap --show-skipped
expect_status 0
assert_contains "$out" 'Snap: skipped: snapd is not running (no /run/snapd.socket)'
expect_log
fresh
tool snap
mkdir -p "$root/run"
: >"$root/run/snapd.socket"
run --only snap
expect_status 0
expect_log "sudo $fake/snap refresh" "snap refresh"

fresh
tool waydroid
run --only waydroid --show-skipped
expect_status 0
assert_contains "$out" 'Waydroid: skipped: Waydroid is not set up'
expect_log
fresh
tool waydroid
mkdir -p "$root/var/lib/waydroid"
run --only waydroid
expect_status 0
expect_log "sudo $fake/waydroid upgrade" "waydroid upgrade"

# ── Colima: a stopped VM is a note, not a failure ────────────────────────

fresh
tool colima
run --only colima
expect_status 0
expect_log "colima update"
fresh
tool colima 'echo "runtime cannot be updated, colima is not running" >&2; exit 1'
run --only colima
expect_status 0
assert_contains "$out" 'Colima is not running, so its runtime was not updated'
expect_log "colima update"

# ── Container images ─────────────────────────────────────────────────────

images='case $1 in
image) case $2 in
	ls) printf "%s\n" "archlinux:latest a1" "<none>:<none> b2" "ghcr.io/x/y:1 c3" "docker.io/skip/me:2 d4" "myapp:dev e5" ;;
	inspect) case $3 in e5) echo "0 linux/amd64" ;; *) echo "1 linux/amd64" ;; esac ;;
	esac ;;
esac'
fresh
tool docker "$images"
printf '[containers]\nignored_containers = ["docker.io*"]\nsystem_prune = true\n' | config
run --only containers
expect_status 0
expect_log "docker --version" "docker image ls --format {{.Repository}}:{{.Tag}} {{.ID}}" \
	"docker image inspect a1 --format {{len .RepoDigests}} {{.Os}}/{{.Architecture}}{{if .Variant}}/{{.Variant}}{{end}}" \
	"docker image inspect c3 --format {{len .RepoDigests}} {{.Os}}/{{.Architecture}}{{if .Variant}}/{{.Variant}}{{end}}" \
	"docker image inspect e5 --format {{len .RepoDigests}} {{.Os}}/{{.Architecture}}{{if .Variant}}/{{.Variant}}{{end}}" \
	"docker pull archlinux:latest --platform linux/amd64" \
	"docker pull ghcr.io/x/y:1 --platform linux/amd64" \
	"docker system prune --force"
# (myapp:dev has no registry digest: built here, so not pulled.)
# An image no registry has, though it carries a digest (built or loaded with
# the containerd image store, #596): passed over with a note, and every other
# image still pulled; a name listed twice is pulled once. Prune still runs.
pulls='case $1 in
--version) echo "Docker version 29.0.0" ;;
image) case $2 in
	ls) printf "%s\n" "local/armtix:1 a1" "archlinux:base f2" "ghcr.io/x/y:1 c3" "archlinux:base f9" ;;
	inspect) echo "1 linux/arm64" ;;
	esac ;;
pull) case $2 in
	local/unauthorized:*) echo "Error response from daemon: pull access denied for local/unauthorized, repository does not exist or may require '"'"'docker login'"'"'" >&2; exit 1 ;;
	local/*) echo "Error response from daemon: pull access denied for local/armtix, repository does not exist or may require '"'"'docker login'"'"'" >&2; exit 1 ;;
	ghcr.io/*) [ ! -e "$HOME/net-down" ] || { echo "Error response from daemon: Get \"https://ghcr.io/v2/\": dial tcp: lookup ghcr.io: no such host" >&2; exit 1; }
		[ ! -e "$HOME/logged-out" ] || { echo "Error response from daemon: pull access denied for ghcr.io/x/y, repository does not exist or may require '"'"'docker login'"'"': denied" >&2; exit 1; }
		[ ! -e "$HOME/tag-gone" ] || { echo "Error response from daemon: manifest unknown" >&2; exit 1; } ;;
	archlinux:*) [ ! -e "$HOME/hub-login" ] || { echo "Error response from daemon: pull access denied for archlinux, repository does not exist or may require '"'"'docker login'"'"': unauthorized: authentication required" >&2; exit 1; } ;;
	localhost:5000/*) echo "Error response from daemon: pull access denied for localhost:5000/tool, repository does not exist or may require '"'"'docker login'"'"'" >&2; exit 1 ;;
	esac ;;
esac'
fresh
tool docker "$pulls"
printf '[containers]\nsystem_prune = true\n' | config
run --only containers
expect_status 0
assert_contains "$out" 'No registry has local/armtix:1 (built or loaded here?); left as it is.'
assert_contains "$out" 'Container images: OK (left alone, no registry has them: local/armtix:1)'
assert_contains "$out" 'pull access denied for local/armtix'
[[ $(grep -c '^docker pull' "$log") == 3 ]] || fail "expected 3 pulls, got: $(grep '^docker pull' "$log")"
assert_contains "$log" 'docker pull archlinux:base --platform linux/arm64'
assert_contains "$log" 'docker pull ghcr.io/x/y:1 --platform linux/arm64'
assert_contains "$log" 'docker system prune --force'
# Any other failure fails the step, after the rest are tried, and no prune.
fresh
tool docker "$pulls"
printf '[containers]\nsystem_prune = true\n' | config
touch "$work/home/net-down"
run --only containers
expect_status 1
assert_contains "$out" "Container images: FAILED ($fake/docker pull ghcr.io/x/y:1 --platform linux/arm64 exited with 1)"
assert_contains "$log" 'docker pull archlinux:base --platform linux/arm64'
assert_not_contains "$log" 'docker system prune'
# A denial from a named registry is more likely a lapsed login than an image
# made here (the message is the same): it fails the step, saying how to log
# in, while the Docker Hub name is still a note.
fresh
tool docker "$pulls"
touch "$work/home/logged-out"
run --only containers
expect_status 1
assert_contains "$out" 'Container images: FAILED (ghcr.io refused ghcr.io/x/y:1 (log in again with: docker login ghcr.io, or list it in containers.ignored_containers))'
assert_contains "$out" 'No registry has local/armtix:1 (built or loaded here?); left as it is.'
# An outright login error on a Docker Hub name is no missing image: the step
# fails, after the rest, and nothing is pruned.
fresh
tool docker "$pulls"
printf '[containers]\nsystem_prune = true\n' | config
touch "$work/home/hub-login"
run --only containers
expect_status 1
assert_contains "$out" "Container images: FAILED ($fake/docker pull archlinux:base --platform linux/arm64 exited with 1)"
assert_contains "$log" 'docker pull ghcr.io/x/y:1 --platform linux/arm64'
assert_not_contains "$log" 'docker system prune'
# A word in the image's own name is not the daemon's diagnosis: a missing
# local/unauthorized is a note like any other image no registry has.
fresh
tool docker "${pulls/'"local/armtix:1 a1"'/'"local/unauthorized:1 a1"'}"
run --only containers
expect_status 0
assert_contains "$out" 'Container images: OK (left alone, no registry has them: local/unauthorized:1)'
# A tag the named registry no longer has is a note, as on Docker Hub.
fresh
tool docker "$pulls"
touch "$work/home/tag-gone"
run --only containers
expect_status 0
assert_contains "$out" 'Container images: OK (left alone, no registry has them: local/armtix:1, ghcr.io/x/y:1)'
# localhost:5000 names a host, so a denial there fails too.
fresh
tool docker "${pulls/'"ghcr.io/x/y:1 c3"'/'"localhost:5000/tool:1 c3"'}"
run --only containers
expect_status 1
assert_contains "$out" 'localhost:5000 refused localhost:5000/tool:1'
# Podman standing in as `docker` (podman-docker): no variant.
fresh
tool docker 'case $1 in --version) echo "podman version 5.3.0" ;; image) case $2 in ls) echo "archlinux:latest a1" ;; inspect) echo "1 linux/amd64" ;; esac ;; esac'
run --only containers
expect_status 0
expect_log "docker --version" "docker image ls --format {{.Repository}}:{{.Tag}} {{.ID}}" \
	"docker image inspect a1 --format {{len .RepoDigests}} {{.Os}}/{{.Architecture}}" "docker pull archlinux:latest --platform linux/amd64"
fresh
tool podman "$images"
printf '[containers]\nruntime = "podman"\nuse_sudo = true\nignored_containers = ["*"]\n' | config
run --only containers --show-skipped
expect_status 0
assert_contains "$out" 'Container images: skipped: no tagged podman images to update'
expect_log "sudo $fake/podman image ls --format {{.Repository}}:{{.Tag}} {{.ID}}" \
	"podman image ls --format {{.Repository}}:{{.Tag}} {{.ID}}"
# With use_sudo, every command uses the root path's runtime, the version
# check too, never the one first on PATH (#580).
fresh
mkdir -p "$work/userbin"
tool_in "$work/userbin" docker ": >\"$work/user-docker-ran\""
tool docker 'case $1 in --version) echo "Docker version 27.0.0" ;; esac'
printf '[containers]\nuse_sudo = true\n' | config
extra_env=(PATH="$work/userbin:$fake:$sysbin")
run --only containers --show-skipped
expect_status 0
[[ ! -e $work/user-docker-ran ]] || fail 'use_sudo ran the docker first on PATH'
expect_log "docker --version" "sudo $fake/docker image ls --format {{.Repository}}:{{.Tag}} {{.ID}}" \
	"docker image ls --format {{.Repository}}:{{.Tag}} {{.ID}}"
extra_env=()
rm -rf "$work/userbin"

# ── Toolbx: the system step inside each container ────────────────────────

toolbox='case $1 in
--version) echo "toolbox version 0.1.2" ;;
list) printf "%s\n" "IMAGE ID      IMAGE NAME    CREATED" "" \
	"CONTAINER ID  CONTAINER NAME     CREATED     STATUS   IMAGE NAME" \
	"abc123        fedora-toolbox-41  2 days ago  exited   registry.fedoraproject.org/fedora-toolbox:41" \
	"def456        arch               1 day ago   running  quay.io/toolbx/arch-toolbox:latest" ;;
esac'
self=$(realpath "$bin")
fresh
tool toolbox "$toolbox"
run --only toolbx -y
expect_status 0
expect_log "toolbox --version" "toolbox list --containers" \
	"toolbox run --container fedora-toolbox-41 /run/host$self --only system --no-ask-retry --notify-end never --yes" \
	"toolbox run --container arch /run/host$self --only system --no-ask-retry --notify-end never --yes"
fresh
tool toolbox 'case $1 in --version) echo "toolbox 2.4 (openSUSE)" ;; esac'
run --only toolbx --show-skipped
expect_status 0
assert_contains "$out" 'Toolbx: skipped: toolbox is not Toolbx'
expect_log "toolbox --version"

# ── Vagrant: machines in configured projects, then outdated boxes ────────

vagrant='printf "%s\n" "VAGRANT_CWD=${VAGRANT_CWD:-}" >>"$0.cwd"
case "$*" in
"status --machine-readable") printf "%s\n" "1700000000,default,provider-name,virtualbox" "1700000000,default,state,poweroff" "1700000000,web,state,running" "1700000000,db,state,not_created" ;;
"box outdated --global") printf "%s\n" "* '"'"'generic/arch'"'"' for '"'"'virtualbox'"'"' is outdated! Current: 4.0.0. Latest: 4.3.0" "* '"'"'other'"'"' for '"'"'libvirt'"'"' (v1.0) is up to date" ;;
"ssh default -c command -v lyona-upgrade-all") echo /usr/local/bin/lyona-upgrade-all ;;
"ssh web -c command -v lyona-upgrade-all") exit 1 ;;
esac'
fresh
tool vagrant "$vagrant"
mkdir -p "$work/project"
printf '[vagrant]\ndirectories = ["%s"]\n' "$work/project" | config
run --only vagrant
expect_status 0
expect_log "vagrant status --machine-readable" \
	"vagrant up default" \
	"vagrant ssh default -c command -v lyona-upgrade-all" \
	"vagrant ssh default -c lyona-upgrade-all" \
	"vagrant halt default" \
	"vagrant ssh web -c command -v lyona-upgrade-all" \
	"vagrant box outdated --global" \
	"vagrant box update --box generic/arch --provider virtualbox" \
	"vagrant box prune"
assert_contains "$out" "web in $work/project has no lyona-upgrade-all"
# A machine never created is not built.
assert_contains "$out" "db in $work/project is not created"
# The project's commands run in its folder (VAGRANT_CWD); the boxes do not.
assert_equals "VAGRANT_CWD=$work/project" "$(sed -n 1p "$fake/vagrant.cwd")" 'vagrant status runs in the project'
assert_equals 'VAGRANT_CWD=' "$(tail -n 1 "$fake/vagrant.cwd")" 'vagrant box prune runs outside it'
# always_suspend; and power_on = false leaves a stopped machine alone.
fresh
tool vagrant "$vagrant"
printf '[vagrant]\ndirectories = ["%s"]\nalways_suspend = true\n' "$work/project" | config
run --only vagrant -y
expect_status 0
assert_contains "$log" "vagrant ssh default -c lyona-upgrade-all --yes"
assert_contains "$log" "vagrant suspend default"
fresh
tool vagrant "$vagrant"
printf '[vagrant]\ndirectories = ["%s"]\npower_on = false\n' "$work/project" | config
run --only vagrant
expect_status 0
assert_contains "$out" "default in $work/project is poweroff (vagrant.power_on is off)"
assert_not_contains "$log" 'vagrant up'
# A failed `vagrant up` still puts the machine back, and fails the step.
fresh
tool vagrant "${vagrant/'case "$*" in'/'case "$*" in
"up default") exit 1 ;;'}"
printf '[vagrant]\ndirectories = ["%s"]\n' "$work/project" | config
run --only vagrant
expect_status 1
expect_log "vagrant status --machine-readable" "vagrant up default" "vagrant halt default"
# A saved (suspended) machine is suspended again, not halted.
fresh
tool vagrant "${vagrant/'1700000000,default,state,poweroff'/'1700000000,default,state,saved'}"
printf '[vagrant]\ndirectories = ["%s"]\n' "$work/project" | config
run --only vagrant
expect_status 0
assert_contains "$log" "vagrant suspend default"
assert_not_contains "$log" "vagrant halt"
# A dry run does not probe a machine it only pretended to start; it shows
# what would run inside.
fresh
tool vagrant "$vagrant"
printf '[vagrant]\ndirectories = ["%s"]\n' "$work/project" | config
run --only vagrant -n
expect_status 0
expect_log "vagrant status --machine-readable" "vagrant ssh web -c command -v lyona-upgrade-all" "vagrant box outdated --global"
assert_contains "$out" "vagrant ssh default -c lyona-upgrade-all"
# ssh that cannot connect (255) fails the step, after the machine is stopped.
fresh
tool vagrant "${vagrant/'"ssh default -c command -v lyona-upgrade-all") echo /usr/local/bin/lyona-upgrade-all ;;'/'"ssh default -c command -v lyona-upgrade-all") exit 255 ;;'}"
printf '[vagrant]\ndirectories = ["%s"]\n' "$work/project" | config
run --only vagrant
expect_status 1
assert_contains "$out" "vagrant ssh default in $work/project exited with 255"
expect_log "vagrant status --machine-readable" "vagrant up default" \
	"vagrant ssh default -c command -v lyona-upgrade-all" "vagrant halt default"
# Without projects: only the boxes.
fresh
tool vagrant "$vagrant"
run --only vagrant
expect_status 0
expect_log "vagrant box outdated --global" "vagrant box update --box generic/arch --provider virtualbox" "vagrant box prune"

printf 'PASS: lyona-upgrade-all packages\n'
