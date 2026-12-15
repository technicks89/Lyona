#!/usr/bin/env bash
# shellcheck disable=SC2016 # stub bodies and TOML are written literally
#
# lyona-upgrade-all phase 3a (#564): the language toolchain steps, against
# fake tools on PATH. Each step has the two tests D-37 decision 7 asks for:
# tool missing -> skipped with the reason; tool present -> the expected
# command lines, in order, with the expected sudo use. A tool that updates
# itself is also tried from a folder the user cannot write (as pacman installs
# it), where the step leaves it to the system step.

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

# ── Tool missing: skipped, with the reason ───────────────────────────────

# step|title|reason
while IFS='|' read -r step title reason; do
	[[ -n $step ]] || continue
	reset
	run --only "$step" --show-skipped
	expect_status 0
	assert_contains "$out" "$title: skipped: $reason"
	expect_log
done <<'EOF'
aqua|aqua|aqua is not installed
asdf|asdf|asdf is not installed
bob|bob|bob is not installed
bun|Bun|bun is not installed
bun_packages|Bun packages|bun is not installed
cargo|cargo|cargo is not installed
choosenim|choosenim|choosenim is not installed
composer|Composer|composer is not installed
conda|conda|conda is not installed
deno|Deno|deno is not installed
dotnet|.NET tools|dotnet is not installed
elan|elan|elan is not installed
flutter|Flutter|flutter is not installed
gem|Ruby gems|gem is not installed
ghcup|GHCup|ghcup is not installed
go|Go binaries|go is not installed
haxelib|haxelib|haxelib is not installed
julia|Julia packages|julia is not installed
juliaup|juliaup|juliaup is not installed
mamba|mamba|mamba is not installed
miktex|MiKTeX|miktex is not installed
mise|mise|mise is not installed
node|npm|npm is not installed
opam|opam|opam is not installed
pip3|pip|python3 is not installed
pip_review|pip-review|off unless python.enable_pip_review = true
pip_review_local|pip-review (local)|off unless python.enable_pip_review_local = true
pipupgrade|pipupgrade|off unless python.enable_pipupgrade = true
pipx|pipx|pipx is not installed
pipxu|pipxu|pipxu is not installed
pixi|pixi|pixi is not installed
platformio_core|PlatformIO Core|PlatformIO Core (pio) is not installed
pnpm|pnpm|pnpm is not installed
poetry|Poetry|poetry is not installed
pyenv|pyenv|pyenv is not installed
raco|Racket packages|raco is not installed
ruby_gems|RubyGems|gem is not installed
rustup|rustup|rustup is not installed
rye|Rye|rye is not installed
sdkman|SDKMAN!|SDKMAN! is not installed
stack|Stack|stack is not installed
tlmgr|TeX Live|off unless linux.enable_tlmgr = true
typst|Typst|typst is not installed
uv|uv|uv is not installed
vcpkg|vcpkg|vcpkg is not installed
vite_plus|Vite+|Vite+ (vp) is not installed
volta_packages|Volta packages|volta is not installed
yarn|Yarn|yarn is not installed
zigup|zigup|zigup is not installed
zvm|zvm|zvm is not installed
EOF

# The switched-off steps are skipped for their tool too, once switched on.
for step in pip_review pip_review_local pipupgrade; do
	reset
	key=enable_$step
	[[ $step != pipupgrade ]] || key=enable_pipupgrade
	printf '[python]\n%s = true\n' "$key" | config
	run --only "$step" --show-skipped
	assert_matches "$out" 'skipped: (pip-review|pipupgrade) is not installed'
done
reset
printf '[linux]\nenable_tlmgr = true\n' | config
run --only tlmgr --show-skipped
assert_contains "$out" 'TeX Live: skipped: tlmgr is not installed'

# --list-steps marks all 50 implemented, so a step set back to planned fails.
reset
run --list-steps
expect_status 0
listed=$(listed_available 'phase 3a, #564')
assert_equals 50 "$listed" 'toolchain steps listed as implemented'
for step in aqua asdf bob bun bun_packages cargo choosenim composer conda deno dotnet elan flutter gem ghcup go \
	haxelib julia juliaup mamba miktex mise node opam pip3 pip_review pip_review_local pipupgrade pipx pipxu pixi \
	platformio_core pnpm poetry pyenv raco ruby_gems rustup rye sdkman stack tlmgr typst uv vcpkg vite_plus \
	volta_packages yarn zigup zvm; do
	assert_matches "$out" "^$step"$'\tavailable\t'
done

# ── Tool present: the commands, in order ─────────────────────────────────

# One command, or a fixed few, with nothing configured.
# step|tools (space separated)|args|expected lines (; separated)
while IFS='|' read -r step tools args wanted; do
	[[ -n $step ]] || continue
	reset
	for name in $tools; do tool "$name"; done
	# shellcheck disable=SC2086 # args are words
	run --only "$step" $args
	expect_status 0
	IFS=';' read -r -a expected <<<"$wanted"
	expect_log "${expected[@]}"
done <<'EOF'
asdf|asdf||asdf plugin update --all
bob|bob||bob update --all
bun|bun||bun upgrade
bun_packages|bun||bun update -g
cargo|cargo cargo-install-update||cargo install-update -a -g
choosenim|choosenim||choosenim update self;choosenim update stable
composer|composer|-y|composer self-update;composer global update --no-interaction
conda|conda|-y|conda update --all -n base -y
deno|deno||deno upgrade
dotnet|dotnet||dotnet tool update --global --all
elan|elan||elan self update
flutter|flutter||flutter upgrade
gem|gem||gem update
ghcup|ghcup||ghcup upgrade
go|go gup||gup update
haxelib|haxelib|-y|haxelib --always update
juliaup|juliaup||juliaup self update;juliaup update
mamba|mamba|-y|mamba update --all -n base -y
miktex|miktex||miktex packages update
opam|opam|-y|opam update;opam upgrade -y
pipx|pipx||pipx upgrade-all
pipxu|pipxu||pipxu upgrade --all
platformio_core|pio||pio upgrade
pnpm|pnpm||pnpm self-update;pnpm update -g
raco|raco||raco pkg update --all
raco|raco|-y|raco pkg update --all --auto
ruby_gems|gem||gem update --system
rustup|rustup||rustup update
rye|rye||rye self update
stack|stack||stack upgrade
typst|typst||typst update
uv|uv||uv self update;uv tool upgrade --all
vcpkg|vcpkg||vcpkg upgrade --no-dry-run
vite_plus|vp||vp upgrade;vp update -g
zigup|zigup||zigup fetch master
zvm|zvm||zvm upgrade
EOF

# aqua: only the version manager (its --help lists update-aqua), not
# JetBrains Aqua's launcher of the same name.
reset
tool aqua 'case $1 in --help) echo "   update-aqua  Update aqua" ;; esac'
run --only aqua
expect_status 0
expect_log "aqua --help" "aqua update-aqua"
reset
system_tool aqua 'case $1 in --help) echo "   update-aqua  Update aqua" ;; esac'
run --only aqua --show-skipped
expect_status 0
assert_contains "$out" "skipped: aqua is installed in a system folder ($sysbin/aqua): the system step updates it"
expect_log "aqua --help"

reset
tool aqua 'exit 126'
run --only aqua
expect_status 1
assert_contains "$out" 'aqua --help could not run (exit 126)'
expect_log "aqua --help"

# julia: the -e program is one argument (it has a ; in it, so it is not in
# the table above).
reset
tool julia 'printf "%s\n" "$2" >"$0.program"'
run --only julia
assert_equals 'using Pkg; Pkg.update()' "$(cat "$fake/julia.program")" 'julia -e gets the program as one argument'
expect_log "julia -e using Pkg; Pkg.update()"

# ── Self-updating tools from a system folder: left to the system step ────

for case in bun:bun deno:deno elan:elan flutter:flutter ghcup:ghcup stack:stack typst:typst zvm:zvm \
	rye:rye platformio_core:pio; do
	step=${case%%:*}
	program=${case#*:}
	reset
	system_tool "$program"
	run --only "$step" --show-skipped
	expect_status 0
	assert_contains "$out" "skipped: $program is installed in a system folder ($sysbin/$program): the system step updates it"
	expect_log
done
reset
system_tool gem
run --only ruby_gems --show-skipped
assert_contains "$out" "RubyGems: skipped: RubyGems comes with the system's Ruby ($sysbin/gem)"
expect_log

# A file a package owns is the system step's even in a folder the user can
# write (as root, or an AUR package's group-writable /opt folder): pacman
# -Qqo says so. One no package owns updates itself.
reset
tool deno
tool pacman "case \$1 in -Qqo) echo deno ;; esac"
run --only deno --show-skipped
expect_status 0
assert_contains "$out" "Deno: skipped: deno is installed in a system folder ($fake/deno)"
expect_log "pacman -Qqo $fake/deno"
reset
tool deno
tool pacman 'case $1 in -Qqo) echo "error: No package owns $2" >&2; exit 1 ;; esac'
run --only deno
expect_status 0
expect_log "pacman -Qqo $fake/deno" "deno upgrade"
reset
tool uv
tool pacman "case \$1 in -Qqo) echo uv ;; esac"
run --only uv
expect_status 0
expect_log "pacman -Qqo $fake/uv" "uv tool upgrade --all"
# Only pacman's "no owner" (exit 1) makes it the user's: a pacman that
# fails another way leaves it to the system step.
reset
tool deno
tool pacman 'case $1 in -Qqo) exit 2 ;; esac'
run --only deno --show-skipped
expect_status 0
assert_contains "$out" 'Deno: skipped: deno is installed in a system folder'
expect_log "pacman -Qqo $fake/deno"
# Exit 1 for another reason (a config pacman cannot read) is not "no owner".
reset
tool deno
tool pacman 'case $1 in -Qqo) echo "error: config file /etc/pacman.conf could not be read" >&2; exit 1 ;; esac'
run --only deno --show-skipped
expect_status 0
assert_contains "$out" 'Deno: skipped: deno is installed in a system folder'
expect_log "pacman -Qqo $fake/deno"
# The query runs in the C locale, so the message it looks for is English.
reset
tool deno
tool pacman 'case $1 in -Qqo) [ "$LC_ALL" = C ] && echo "error: No package owns $2" >&2; exit 1 ;; esac'
extra_env=(LC_ALL=de_DE.UTF-8)
run --only deno
expect_status 0
expect_log "pacman -Qqo $fake/deno" "deno upgrade"

# Ctrl-C during the query stops the step before its next command, and the
# run (nobody to ask) stops with 130.
reset
tool uv
tool pacman 'case $1 in -Qqo) kill -INT $PPID 2>/dev/null; exit 1 ;; esac'
run --only uv
expect_status 130
expect_log "pacman -Qqo $fake/uv"
assert_contains "$out" 'pacman -Qqo was stopped by Ctrl-C'

# Tools that also manage packages keep that part, without the self-update.
while IFS='|' read -r step program wanted; do
	[[ -n $step ]] || continue
	reset
	system_tool "$program"
	run --only "$step"
	expect_status 0
	IFS=';' read -r -a expected <<<"$wanted"
	expect_log "${expected[@]}"
done <<'EOF'
pnpm|pnpm|pnpm update -g
uv|uv|uv tool upgrade --all
choosenim|choosenim|choosenim update stable
composer|composer|composer global update
juliaup|juliaup|juliaup update
vite_plus|vp|vp update -g
EOF

# ── Config keys ──────────────────────────────────────────────────────────

# cargo: git off, quiet, locked; and cargo-update found in ~/.cargo/bin.
reset
tool cargo
mkdir -p "$work/home/.cargo/bin"
tool_in "$work/home/.cargo/bin" cargo-install-update
printf '[cargo]\ngit = false\nquiet = true\nlocked = true\n' | config
run --only cargo
expect_log "cargo install-update -a -q --locked"
reset
tool cargo
run --only cargo --show-skipped
assert_contains "$out" 'cargo: skipped: cargo-update is not installed (cargo install cargo-update)'

# composer: self_update = false.
reset
tool composer
printf '[composer]\nself_update = false\n' | config
run --only composer
expect_log "composer global update"

# conda: the named and path environments, ~ expanded.
reset
tool conda
printf '[conda]\nenv_names = ["tools"]\nenv_paths = ["~/envs/web"]\n' | config
run --only conda
expect_log "conda update --all -n base" "conda update --all -n tools" "conda update --all -p $work/home/envs/web"

# conda: a relative path is the folder the run started in, not the home
# folder the step runs in.
reset
tool conda
mkdir -p "$work/project"
printf '[conda]\nenv_paths = ["./env"]\n' | config
(
	cd "$work/project"
	run --only conda
	expect_status 0
)
expect_log "conda update --all -n base" "conda update --all -p $work/project/env"
reset
tool conda
printf '[conda]\nenv_paths = ["$HOME/envs/web"]\n' | config
(
	cd "$work/project"
	run --only conda
	expect_status 0
)
expect_log "conda update --all -n base" 'conda update --all -p $HOME/envs/web'
reset
tool conda
printf '[conda]\nenv_paths = ["$HOME/envs/../web"]\n' | config
run --only conda
expect_log "conda update --all -n base" 'conda update --all -p $HOME/envs/../web'

# deno: a channel, a version, no_delta.
reset
tool deno
printf '[deno]\nversion = "canary"\nno_delta = true\n' | config
run --only deno
expect_log "deno upgrade canary --no-delta"
reset
tool deno
printf '[deno]\nversion = "2.1.4"\n' | config
run --only deno
expect_log "deno upgrade --version 2.1.4"

# go: gup's exclude list; go-global-update without gup; go alone.
reset
tool go
tool gup
printf '[go]\ngup_exclude = ["kind", "pkgsite"]\n' | config
run --only go
expect_log "gup update --exclude=kind,pkgsite"
reset
tool go
tool go-global-update
run --only go
expect_log "go-global-update"
reset
tool go
run --only go --show-skipped
assert_contains "$out" 'Go binaries: skipped: neither gup nor go-global-update is installed'

# julia: startup_file = false.
reset
tool julia
printf '[julia]\nstartup_file = false\n' | config
run --only julia
expect_log "julia --startup-file=no -e using Pkg; Pkg.update()"

# mise: it says itself whether it can self-update (doctor's JSON, read even
# when doctor exits 1 for another problem); plugins, then tools.
mise_stub() {
	tool mise "case \"\$*\" in 'doctor --json') printf '{\n  \"self_update_available\": %s\n}\n' $1; exit 1 ;; esac"
}
reset
mise_stub true
run --only mise -y
expect_status 0
expect_log "mise doctor --json" "mise self-update -y" "mise plugins update" "mise upgrade"
reset
mise_stub false
run --only mise -y
expect_log "mise doctor --json" "mise plugins update" "mise upgrade"
reset
chmod 700 "$sysbin"
tool_in "$sysbin" mise "case \"\$*\" in 'doctor --json') echo '{\"self_update_available\":true}' ;; esac"
chmod 555 "$sysbin"
run --only mise
expect_log "mise doctor --json" "mise plugins update" "mise upgrade"

# mise: every option.
reset
mise_stub true
printf '[mise]\nbump = true\njobs = 4\ninteractive = true\nquiet = true\nsilent = true\nverbose = true\n' | config
run --only mise
expect_log "mise doctor --json" "mise self-update" "mise plugins update" \
	"mise upgrade --bump --jobs 4 --interactive --quiet --silent --verbose"

# mise: jobs = 0 is mise's own default (no --jobs); below 0 is refused.
reset
mise_stub false
printf '[mise]\njobs = 0\n' | config
run --only mise
expect_status 0
expect_log "mise doctor --json" "mise plugins update" "mise upgrade"
reset
printf '[mise]\njobs = -1\n' | config
run --only mise
expect_status 2
assert_contains "$out" 'mise.jobs must be a whole number from 0'

# pixi: self-update only when this build has it (pixi --help lists it);
# release notes on request.
pixi_stub() {
	tool pixi "case \$1 in --help) printf 'Commands:\n  global       Global tools\n%s' '$1' ;; esac"
}
reset
pixi_stub '  self-update  Update pixi\n'
run --only pixi
expect_log "pixi --help" "pixi self-update --no-release-note" "pixi global update"
reset
pixi_stub ''
run --only pixi
expect_log "pixi --help" "pixi global update"
reset
pixi_stub '  self-update  Update pixi\n'
printf '[pixi]\ninclude_release_notes = true\n' | config
run --only pixi
expect_log "pixi --help" "pixi self-update" "pixi global update"
reset
chmod 700 "$sysbin"
tool_in "$sysbin" pixi "case \$1 in --help) echo '  self-update  Update pixi' ;; esac"
chmod 555 "$sysbin"
run --only pixi
expect_log "pixi --help" "pixi global update"

# pnpm: under Corepack its self-update refusal is a note; pnpm update -g runs.
reset
tool pnpm 'case $1 in self-update)
	echo "ERR_PNPM_CANT_SELF_UPDATE_IN_COREPACK  pnpm cannot update itself when it is executed by Corepack" >&2
	exit 1 ;; esac'
run --only pnpm
expect_status 0
expect_log "pnpm self-update" "pnpm update -g"
assert_contains "$out" 'pnpm: OK (pnpm runs through Corepack, so it was not updated here)'
reset
tool pnpm 'case $1 in self-update) echo "ERR_PNPM_FETCH_404" >&2; exit 1 ;; esac'
run --only pnpm
expect_status 1
expect_log "pnpm self-update"

# uv: its refusal to self-update (not from its own installer) is a note, and
# the tools still update; any other failure fails the step.
reset
tool uv 'case "$*" in "self update")
	echo "error: Self-update is only available for uv binaries installed via the standalone installation scripts." >&2
	exit 2 ;; esac'
run --only uv
expect_status 0
expect_log "uv self update" "uv tool upgrade --all"
assert_contains "$out" 'Self-update is only available for uv binaries'
assert_contains "$out" 'uv: OK (uv was not installed by its own installer, so it was not updated here)'
# A damp run prints it as it runs it, as every other command.
reset
tool uv
run --only uv -r damp
expect_log "uv self update" "uv tool upgrade --all"
assert_contains "$out" "running: $fake/uv self update"
assert_contains "$out" "running: $fake/uv tool upgrade --all"
reset
tool uv 'case "$*" in "self update") echo "error: network unreachable" >&2; exit 2 ;; esac'
run --only uv
expect_status 1
expect_log "uv self update"
assert_contains "$out" 'network unreachable'

# rustup: channels.
reset
tool rustup
printf '[rustup]\nchannels = ["stable", "nightly"]\n' | config
run --only rustup
expect_log "rustup update stable nightly"

# uv: -c prunes the cache, with cache_force.
reset
tool uv
printf '[uv]\ncache_force = true\n' | config
run --only uv -c
expect_log "uv self update" "uv tool upgrade --all" "uv cache prune --force"

# vite_plus: use_sudo for the global update.
reset
tool vp
printf '[viteplus]\nuse_sudo = true\n' | config
run --only vite_plus
expect_log "vp upgrade" "sudo $fake/vp update -g" "vp update -g"

# zigup: versions and cleanup.
reset
tool zigup
printf '[zigup]\ntarget_versions = ["master", "0.13.0"]\ncleanup = true\n' | config
run --only zigup
expect_log "zigup fetch master" "zigup keep master" "zigup fetch 0.13.0" "zigup keep 0.13.0" "zigup clean"
# install_dir and path_link (#594): zigup's options, before each command, ~
# expanded.
reset
tool zigup
printf '[zigup]\ninstall_dir = "~/zig"\npath_link = "~/bin/zig"\n' | config
run --only zigup
expect_status 0
expect_log "zigup --install-dir $work/home/zig --path-link $work/home/bin/zig fetch master"

# Flutter: flutter.force (#594) adds --force.
reset
tool flutter
printf '[flutter]\nforce = true\n' | config
run --only flutter
expect_status 0
expect_log "flutter upgrade --force"

# tlmgr: as the user when it can write its folder, else with sudo.
reset
tool tlmgr
printf '[linux]\nenable_tlmgr = true\n' | config
run --only tlmgr
expect_log "tlmgr update --self --all"
reset
system_tool tlmgr
printf '[linux]\nenable_tlmgr = true\n' | config
run --only tlmgr
expect_log "sudo $sysbin/tlmgr update --self --all" "tlmgr update --self --all"
# A package's tlmgr in a folder the user can write: no sudo (only the
# folder decides).
reset
tool tlmgr
tool pacman "case \$1 in -Qqo) echo texlive-basic ;; esac"
printf '[linux]\nenable_tlmgr = true\n' | config
run --only tlmgr
expect_log "tlmgr update --self --all"

# The switched-on Python helpers.
reset
tool pip-review
printf '[python]\nenable_pip_review = true\nenable_pip_review_local = true\n' | config
run --only pip_review,pip_review_local
expect_log "pip-review --auto" "pip-review --local --auto"
reset
tool pipupgrade
printf '[python]\nenable_pipupgrade = true\n' | config
run --only pipupgrade
expect_log "pipupgrade -y -u --pip-path pip"
reset
tool pipupgrade
printf '[python]\nenable_pipupgrade = true\npipupgrade_arguments = "--yes --upgrade-type minor"\n' | config
run --only pipupgrade
expect_log "pipupgrade --yes --upgrade-type minor"

# A wrong type in a step's key stops the run (exit 2), naming the key.
reset
printf '[npm]\nuse_sudo = "yes"\n' | config
run --only node
expect_status 2
assert_contains "$out" 'npm.use_sudo must be true or false'
reset
printf '[zigup]\ntarget_versions = "master"\n' | config
run --only zigup
expect_status 2
assert_contains "$out" 'zigup.target_versions must be an array of strings'

# ── Steps with their own checks ──────────────────────────────────────────

# npm: the global folder decides. The user's own: npm update -g. Another
# user's (root's /): skipped, unless npm.use_sudo. Missing: nothing to do.
reset
mkdir -p "$work/npm-root"
tool npm "case \$1 in root) printf '%s\n' '$work/npm-root' ;; esac"
run --only node
expect_log "npm root -g" "npm update -g"
reset
tool npm "case \$1 in root) printf '%s\n' / ;; esac"
run --only node --show-skipped
assert_contains "$out" "npm: skipped: npm's global folder (/) belongs to another user; set npm.use_sudo = true"
expect_log "npm root -g"
reset
tool npm "case \$1 in root) printf '%s\n' / ;; prefix) printf '%s\n' /usr ;; esac"
printf '[npm]\nuse_sudo = true\n' | config
run --only node
expect_log "npm root -g" "npm prefix -g" "sudo $fake/npm update -g --prefix /usr" "npm update -g --prefix /usr"
reset
tool npm "case \$1 in root) printf '%s\n' '$work/nowhere' ;; esac"
run --only node --show-skipped
assert_contains "$out" 'does not exist: no global packages'

# Yarn: only Yarn 1 has global packages; use_sudo.
reset
tool yarn 'case $1 in --version) echo 1.22.22 ;; esac'
run --only yarn
expect_log "yarn --version" "yarn global upgrade"
reset
tool yarn 'case $1 in --version) echo 1.22.22 ;; esac'
printf '[yarn]\nuse_sudo = true\n' | config
run --only yarn
expect_log "yarn --version" "sudo $fake/yarn global upgrade" "yarn global upgrade"
reset
tool yarn 'case $1 in --version) echo 4.5.0 ;; esac'
run --only yarn --show-skipped
assert_contains "$out" 'Yarn: skipped: Yarn 4.5.0 has no global packages (only Yarn 1 does)'

# Volta: each of the user's own packages to its latest, scoped names
# included; a project's and fetched packages are left alone.
reset
tool volta "printf '%s\n' 'runtime node@20.11.0 (default)' \
	'package typescript@5.4.5 / tsc, tsserver / node@20.11.0 npm@built-in (default)' \
	'package @vue/cli@5.0.8 / vue / node@20.11.0 npm@built-in (default)' \
	'package eslint@project / eslint / node@project npm@project (current @ /src/app)' \
	'package create-react-app@1.0.0 (fetched)'"
run --only volta_packages
expect_log "volta list --format plain" "volta install typescript@latest" "volta install @vue/cli@latest"
reset
tool volta "printf '%s\n' 'runtime node@20.11.0 (default)'"
run --only volta_packages
assert_contains "$out" 'Volta packages: OK (no global packages)'

# pip: missing pip; Arch's managed Python; a virtual environment; a Python
# of the user's own.
# python_stub PIP_STATUS IN_VENV MANAGED
python_stub() {
	tool python3 "case \$1 in
-m) if [ \"\$3\" = --version ]; then exit $1; fi ;;
-c) printf '%s\n' $2 $3 /prefix ;;
esac"
}
reset
python_stub 1 False False
run --only pip3 --show-skipped
assert_contains "$out" "pip: skipped: pip is not installed for $fake/python3"
reset
python_stub 0 False True
run --only pip3 --show-skipped
assert_contains "$out" 'pip: skipped: this Python is managed by the system (PEP 668)'
assert_not_contains "$log" 'install'
# A virtual environment, activated or not (Python itself says so), even
# over a managed base Python.
reset
python_stub 0 True True
run --only pip3
expect_status 0
assert_line "$log" "python3 -m pip install --upgrade pip"
assert_contains "$out" 'pip (virtual environment /prefix)'
reset
python_stub 0 False False
run --only pip3
expect_status 0
assert_line "$log" "python3 -m pip install --upgrade --user pip"

# Poetry: only its own installer's copy, unless forced.
reset
mkdir -p "$work/home/.local/share/pypoetry/venv/bin"
tool_in "$work/home/.local/share/pypoetry/venv/bin" poetry
ln -s "$work/home/.local/share/pypoetry/venv/bin/poetry" "$fake/poetry"
run --only poetry
expect_log "poetry self update"
# The same through a symlinked folder (stow), and with POETRY_HOME/.
reset
mkdir -p "$work/stow/pypoetry/venv/bin" "$work/home/.local/share"
tool_in "$work/stow/pypoetry/venv/bin" poetry
ln -s "$work/stow/pypoetry" "$work/home/.local/share/pypoetry"
ln -s "$work/home/.local/share/pypoetry/venv/bin/poetry" "$fake/poetry"
run --only poetry
expect_log "poetry self update"
reset
mkdir -p "$work/poetry-home/venv/bin"
tool_in "$work/poetry-home/venv/bin" poetry
ln -s "$work/poetry-home/venv/bin/poetry" "$fake/poetry"
extra_env=(POETRY_HOME="$work/poetry-home/")
run --only poetry
expect_log "poetry self update"
reset
mkdir -p "$work/data/pypoetry/venv/bin"
tool_in "$work/data/pypoetry/venv/bin" poetry
ln -s "$work/data/pypoetry/venv/bin/poetry" "$fake/poetry"
extra_env=(XDG_DATA_HOME="$work/data")
run --only poetry
expect_log "poetry self update"
reset
tool poetry
run --only poetry --show-skipped
assert_contains "$out" "Poetry: skipped: poetry was not installed with Poetry's own installer"
expect_log
reset
tool poetry
printf '[python]\npoetry_force_self_update = true\n' | config
run --only poetry
expect_log "poetry self update"

# pyenv: the pyenv-update plugin; a git checkout; the system's.
reset
tool pyenv
mkdir -p "$work/home/.pyenv/plugins/pyenv-update"
run --only pyenv
expect_log "pyenv update"
reset
tool pyenv
tool git
mkdir -p "$work/home/.pyenv/.git"
run --only pyenv
expect_log "git -C $work/home/.pyenv pull --ff-only"
reset
tool pyenv
run --only pyenv --show-skipped
assert_contains "$out" "pyenv: skipped: pyenv is not a git checkout in $work/home/.pyenv"

# SDKMAN!: sdk is a function from its init script, run through bash.
reset
ln -s "$(command -v bash)" "$fake/bash"
mkdir -p "$work/home/.sdkman/bin"
printf 'sdk() { printf "sdk %%s\\n" "$*" >>"%s"; }\n' "$log" >"$work/home/.sdkman/bin/sdkman-init.sh"
run --only sdkman
expect_status 0
expect_log "sdk selfupdate" "sdk update" "sdk upgrade"
# With -y the upgrade question is answered on stdin.
printf 'sdk() { read -r answer; printf "sdk %%s %%s\\n" "$*" "$answer" >>"%s"; }\n' "$log" \
	>"$work/home/.sdkman/bin/sdkman-init.sh"
: >"$log"
run --only sdkman -y
expect_status 0
assert_line "$log" "sdk upgrade y"

# A dry run prints and runs nothing (npm's read of its folder still runs).
reset
mkdir -p "$work/npm-root"
tool npm "case \$1 in root) printf '%s\n' '$work/npm-root' ;; esac"
tool uv
run --only node,uv -n
expect_status 0
expect_log "npm root -g"
assert_contains "$out" "would run: $fake/npm update -g"
assert_contains "$out" "would run: $fake/uv tool upgrade --all"

# Toolchain steps run in the home folder, whatever folder the run started in
# (a project's mise.toml or packageManager pin must not steer them); the
# earlier folder is back for the steps after.
reset
mkdir -p "$work/project"
tool mise "case \"\$*\" in 'doctor --json') echo '{}' ;; upgrade) pwd >\"$work/mise.pwd\" ;; esac"
tool volta "pwd >\"$work/volta.pwd\""
(
	cd "$work/project"
	run --only mise,volta_packages
	expect_status 0
)
assert_equals "$work/home" "$(cat "$work/mise.pwd")" 'mise runs in the home folder'
assert_equals "$work/home" "$(cat "$work/volta.pwd")" 'volta runs in the home folder'
# Relative and empty PATH entries would mean the starting folder (#580):
# nothing is looked up there, and no step or custom command gets them.
reset
mkdir -p "$work/project/relbin"
tool_in "$work/project/relbin" asdf
tool_in "$work/project" asdf
printf '[commands]\npath = "printf %%s \\"$PATH\\" >%s"\n' "$work/custom.path" | config
for path in "$fake:relbin" "$fake::" ":$fake" "$fake:"; do
	rm -f "$work/custom.path"
	: >"$log"
	extra_env=(PATH="$path")
	(
		cd "$work/project"
		run --only asdf,custom_commands --show-skipped
		expect_status 0
	)
	assert_contains "$out" 'asdf: skipped: asdf is not installed'
	expect_log
	assert_equals "$fake" "$(cat "$work/custom.path")" "PATH=$path: the custom command gets only the absolute entries"
done
# A starting folder with a colon in its name, or one that was removed,
# cannot go into PATH: the relative entry is left out for the step, which
# still runs in the home folder.
reset
mkdir -p "$work/build:2026" "$work/gone"
tool asdf "pwd >\"$work/asdf.pwd\"; printf '%s\\n' \"\$PATH\" >\"$work/asdf.path\""
extra_env=(PATH="$fake:relbin")
(
	cd "$work/build:2026"
	run --only asdf
	expect_status 0
)
assert_equals "$work/home" "$(cat "$work/asdf.pwd")" 'a folder with a colon: the step runs in the home folder'
assert_equals "$fake" "$(cat "$work/asdf.path")" 'a folder with a colon: the relative entry is left out'
rm -f "$work/asdf.pwd" "$work/asdf.path"
(
	cd "$work/gone"
	rmdir "$work/gone"
	run --only asdf
	expect_status 0
)
assert_equals "$work/home" "$(cat "$work/asdf.pwd")" 'a removed folder: the step runs in the home folder'
assert_equals "$fake" "$(cat "$work/asdf.path")" 'a removed folder: the relative entry is left out'
# With no entry left, nothing is looked up in the home folder either.
reset
mkdir -p "$work/only:rel"
tool_in "$work/home" asdf
extra_env=(PATH="relbin")
(
	cd "$work/only:rel"
	run --only asdf --show-skipped
	expect_status 0
)
assert_contains "$out" 'asdf: skipped: asdf is not installed'
expect_log

# Custom commands after them are back in the starting folder, also when
# that folder can be entered but not read (it is kept with O_PATH).
reset
mkdir -p "$work/locked"
tool asdf "pwd >\"$work/asdf.pwd\""
printf '[commands]\nwhere = "pwd >%s"\n' "$work/custom.pwd" | config
chmod 311 "$work/locked"
status=0
(
	cd "$work/locked"
	run --only asdf,custom_commands
	exit "$status"
) || status=$?
chmod 755 "$work/locked"
expect_status 0
assert_equals "$work/locked" "$(cat "$work/custom.pwd")" 'custom commands run in the starting folder'
assert_equals "$work/home" "$(cat "$work/asdf.pwd")" 'asdf runs in the home folder from an unreadable folder'

# Every toolchain step runs by default, after system, in name order.
reset
tool asdf
tool zvm
tool pacman 'case $1 in -Qqo) echo "error: No package owns $2" >&2; exit 1 ;; esac'
run
expect_log "sudo $fake/pacman -Syu" "pacman -Syu" "asdf plugin update --all" "pacman -Qqo $fake/zvm" "zvm upgrade"

printf 'PASS: lyona-upgrade-all toolchains\n'
