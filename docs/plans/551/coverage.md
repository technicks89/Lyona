# lyona-upgrade-all coverage (#551, D-37 decision 8.2)

Which steps are written, from which sources (the clean-room rule in
`CONTRIBUTING.md`), where, and what tests them. A step is added here in the
same change that writes it, and its row in
`lyona-upgrade-all/src/catalog.cpp` becomes `Implemented`.
`lyona-upgrade-all --list-steps` prints every step's state, including the
ones not written yet and the issue each is planned in.

Steps: 189 in all, Topgrade 18.0.0's 188 plus `lyona`.

| Phase | Issue | Steps | Done |
| --- | --- | --- | --- |
| 2: core, config, `lyona`, `system` | #563 | 4 | 4 |
| 3a: language toolchains | #564 | 50 | 50 |
| 3b: editors and IDEs (and `config_update`, which needs Vim) | #565 | 31 | 31 |
| 3c: containers, VMs, other package managers | #566 | 27 | 27 |
| 3d: shells, plugins, dotfiles, CLI extensions | #567 | 27 | 27 |
| 3e: the rest | #568 | 27 | 27 |
| Left out: runs only on Windows, macOS, BSD or Debian; or updates itself with no command line (`jetbrains_toolbox`, `zed`, from 3b); or deprecated in Topgrade 18 (`app_man`, `nix_helper`, from 3c); or not run by Topgrade on Linux (`audit`, `tailscale`, from 3e); or not identified (`sera`, from 3e) | - | 23 | - |

Every step is written or left out (166 written, 23 left out). Phase 4 (#569)
put `lyona-upgrade-all` in the default install in place of Topgrade. The
fake-tool tests of every step pass on x86_64; the aarch64 checks (SPEC
section 4's machines) are done on that hardware before the release, and
recorded here.

| Check | x86_64 | aarch64 |
| --- | --- | --- |
| Every step's fake-tool tests (`make check-lyona-upgrade-all`) | passed (2026-12-09) | to do |
| A real run on an installed system (`lyona-upgrade-all -n`, then a real run) | to do | to do |

## Written

| Step | Sources | File | Test |
| --- | --- | --- | --- |
| `lyona` | Lyona's `scripts/lyona-update` (`check --json` states; `apply --yes`) | `src/steps/lyona.cpp` | `tests/test-lyona-upgrade-all.sh`, "lyona" |
| `system` | `topgrade --config-reference` ([linux] key names); pacman(8); paru(8); yay(8); pikaur(1); trizen(1); aura(8); pamac(8); garuda-update; pacdiff(8); Pi-hole's docs (`pihole -up`) | `src/steps/system.cpp` | `tests/test-lyona-upgrade-all.sh`, "system" |
| `custom_commands` | `topgrade --config-reference` ([commands], [pre_commands], [post_commands], `-i`) | `src/steps/custom.cpp`, `src/main.cpp` | `tests/test-lyona-upgrade-all.sh`, "custom commands" |
| `self_update` | none needed: skipped until #569, since Lyona does not install this tool yet (it is rebuilt by hand after a Lyona update); after #569 the `lyona` step updates it with Lyona | `src/steps/lyona.cpp` | `tests/test-lyona-upgrade-all.sh`, "lyona" |
| `aqua` | aquaproj.github.io (its `--help` lists `update-aqua`, which tells it from JetBrains Aqua); `topgrade --config-reference` key names where it has them | `src/steps/toolchains.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `asdf` | asdf-vm.com; `topgrade --config-reference` key names where it has them | `src/steps/toolchains.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `bob` | github.com/MordechaiHadad/bob; `topgrade --config-reference` key names where it has them | `src/steps/toolchains.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `bun` | bun.sh/docs/installation (`bun upgrade`); `topgrade --config-reference` key names where it has them | `src/steps/javascript.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `bun_packages` | bun.sh/docs/cli/update (`bun update -g`); `topgrade --config-reference` key names where it has them | `src/steps/javascript.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `cargo` | github.com/nabijaczleweli/cargo-update; `topgrade --config-reference` key names where it has them | `src/steps/toolchains.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `choosenim` | github.com/nim-lang/choosenim; `topgrade --config-reference` key names where it has them | `src/steps/toolchains.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `composer` | getcomposer.org/doc/03-cli.md; `topgrade --config-reference` key names where it has them | `src/steps/toolchains.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `conda` | docs.conda.io (conda update); `topgrade --config-reference` key names where it has them | `src/steps/python.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `deno` | docs.deno.com/runtime/reference/cli/upgrade; `topgrade --config-reference` key names where it has them | `src/steps/javascript.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `dotnet` | learn.microsoft.com (dotnet tool update); `topgrade --config-reference` key names where it has them | `src/steps/toolchains.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `elan` | elan's CLI definition (src/elan-cli/elan_mode.rs): `self update` only; `topgrade --config-reference` key names where it has them | `src/steps/toolchains.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `flutter` | docs.flutter.dev/release/upgrade (no `--force`, so `[flutter] force` is not read); `topgrade --config-reference` key names where it has them | `src/steps/toolchains.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `gem` | guides.rubygems.org command reference; RubyGems update_command.rb; `topgrade --config-reference` key names where it has them | `src/steps/toolchains.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `ghcup` | haskell.org/ghcup/guide; `topgrade --config-reference` key names where it has them | `src/steps/toolchains.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `go` | github.com/nao1215/gup; go-global-update; `topgrade --config-reference` key names where it has them | `src/steps/toolchains.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `haxelib` | lib.haxe.org/documentation/using-haxelib; `topgrade --config-reference` key names where it has them | `src/steps/toolchains.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `julia` | docs.julialang.org (Pkg); `topgrade --config-reference` key names where it has them | `src/steps/toolchains.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `juliaup` | github.com/JuliaLang/juliaup; `topgrade --config-reference` key names where it has them | `src/steps/toolchains.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `mamba` | conda update's options, which mamba takes; `topgrade --config-reference` key names where it has them | `src/steps/python.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `miktex` | docs.miktex.org/manual/miktex-packages; `topgrade --config-reference` key names where it has them | `src/steps/toolchains.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `mise` | mise.jdx.dev/cli/upgrade, /cli/self-update, /cli/plugins/update, /cli/doctor; mise's doctor/mod.rs and self_update.rs (`self_update_available`); `topgrade --config-reference` key names where it has them | `src/steps/toolchains.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `node` | npm-update(1), npm-root(1), npm-prefix(1), config(7) `prefix`; `topgrade -n --only node` (skips a global folder of another user); `topgrade --config-reference` key names where it has them | `src/steps/javascript.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `opam` | opam.ocaml.org/doc/Usage; `topgrade --config-reference` key names where it has them | `src/steps/toolchains.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `pip3` | pip.pypa.io; PEP 668; `topgrade --config-reference` key names where it has them | `src/steps/python.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `pip_review` | github.com/jgonggrijp/pip-review; `topgrade --config-reference` key names where it has them | `src/steps/python.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `pip_review_local` | github.com/jgonggrijp/pip-review; `topgrade --config-reference` key names where it has them | `src/steps/python.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `pipupgrade` | github.com/achillesrasquinha/pipupgrade; `topgrade --config-reference` key names where it has them | `src/steps/python.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `pipx` | pipx.pypa.io; `topgrade --config-reference` key names where it has them | `src/steps/python.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `pipxu` | github.com/bulletmark/pipxu; `topgrade --config-reference` key names where it has them | `src/steps/python.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `pixi` | pixi.sh reference/cli (self-update, global update), misc/packaging (self-update is a build feature); `topgrade --config-reference` key names where it has them | `src/steps/python.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `platformio_core` | docs.platformio.org (cmd_upgrade); `topgrade --config-reference` key names where it has them | `src/steps/toolchains.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `pnpm` | pnpm.io/cli/update, /cli/self-update; pnpm's self_update.rs (Corepack refusal); `topgrade --config-reference` key names where it has them | `src/steps/javascript.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `poetry` | python-poetry.org/docs/cli; install-poetry.py `data_dir()`; `topgrade --config-reference` key names where it has them | `src/steps/python.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `pyenv` | github.com/pyenv/pyenv, pyenv-update; `topgrade --config-reference` key names where it has them | `src/steps/python.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `raco` | docs.racket-lang.org/pkg/cmdline (`--auto`); `topgrade --config-reference` key names where it has them | `src/steps/toolchains.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `ruby_gems` | guides.rubygems.org command reference (`--system`); `topgrade --config-reference` key names where it has them | `src/steps/toolchains.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `rustup` | rust-lang.github.io/rustup; `topgrade --config-reference` key names where it has them | `src/steps/toolchains.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `rye` | rye.astral.sh/guide/installation; `topgrade --config-reference` key names where it has them | `src/steps/python.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `sdkman` | sdkman.io/usage; SDKMAN's sdkman-upgrade.sh (its question); `topgrade --config-reference` key names where it has them | `src/steps/toolchains.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `stack` | docs.haskellstack.org; `topgrade --config-reference` key names where it has them | `src/steps/toolchains.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `tlmgr` | tlmgr(1), TeX Live's POD (manpages.debian.org); `topgrade --config-reference` key names where it has them | `src/steps/toolchains.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `typst` | github.com/typst/typst; `topgrade --config-reference` key names where it has them | `src/steps/toolchains.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `uv` | docs.astral.sh/uv (installation, tools, cache); uv's self_update.rs (the refusal message); `topgrade --config-reference` key names where it has them | `src/steps/python.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `vcpkg` | learn.microsoft.com (vcpkg upgrade); `topgrade --config-reference` key names where it has them | `src/steps/toolchains.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `vite_plus` | viteplus.dev/guide/upgrade, /guide/package-management/global-packages; `topgrade --config-reference` key names where it has them | `src/steps/javascript.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `volta_packages` | docs.volta.sh/reference/list, /reference/install; Volta's src/command/list/plain.rs (line format); `topgrade --config-reference` key names where it has them | `src/steps/javascript.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `yarn` | classic.yarnpkg.com/en/docs/cli/global; `topgrade --config-reference` key names where it has them | `src/steps/javascript.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `zigup` | github.com/marler8997/zigup (no `--install-dir`/`--path-link`, so those keys are not read); `topgrade --config-reference` key names where it has them | `src/steps/toolchains.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |
| `zvm` | github.com/tristanisham/zvm; `topgrade --config-reference` key names where it has them | `src/steps/toolchains.cpp` | `tests/test-lyona-upgrade-all-toolchains.sh` |


Phase 3b (#565). Program names each step looks for, and that `config_update`
is pacdiff, came from black-box `topgrade -n` runs with fake tools; the
commands from each tool's own docs or source.

| Step | Sources | File | Test |
| --- | --- | --- | --- |
| `android_studio` | IntelliJ Platform source (appStarter `update`, UpdatePluginsApp: updates plugins); developer.android.com/studio/intro/update | `src/steps/editors.cpp` | `tests/test-lyona-upgrade-all-editors.sh` |
| `antigravity` | code.visualstudio.com/docs/configure/command-line (`--update-extensions`, `--profile`); [vscode] `profile` from `topgrade --config-reference` key names | `src/steps/editors.cpp` | `tests/test-lyona-upgrade-all-editors.sh` |
| `antigravity_ide` | code.visualstudio.com/docs/configure/command-line (`--update-extensions`, `--profile`); [vscode] `profile` from `topgrade --config-reference` key names | `src/steps/editors.cpp` | `tests/test-lyona-upgrade-all-editors.sh` |
| `atom` | github.com/atom/apm (src/upgrade.coffee: `upgrade`, `--confirm`) | `src/steps/editors.cpp` | `tests/test-lyona-upgrade-all-editors.sh` |
| `config_update` | pacdiff(8) (`-o`, `--sudo`, DIFFPROG and its default) | `src/steps/editors.cpp` | `tests/test-lyona-upgrade-all-editors.sh` |
| `cursor` | code.visualstudio.com/docs/configure/command-line (`--update-extensions`, `--profile`); [vscode] `profile` from `topgrade --config-reference` key names | `src/steps/editors.cpp` | `tests/test-lyona-upgrade-all-editors.sh` |
| `emacs` | Emacs manual (custom.texi "Find Init", package.texi), package.el (`package-upgrade-all` QUERY); Doom Emacs docs/getting_started.org (`doom upgrade`) | `src/steps/editors.cpp` | `tests/test-lyona-upgrade-all-editors.sh` |
| `helix` | docs.helix-editor.com (`--grammar fetch`, `--grammar build`); helix-term/src/main.rs (`helix VERSION`) | `src/steps/editors.cpp` | `tests/test-lyona-upgrade-all-editors.sh` |
| `helix_db` | github.com/HelixDB/helix-db (`helix update`; crates/cli/src/main.rs: "Helix CLI") | `src/steps/editors.cpp` | `tests/test-lyona-upgrade-all-editors.sh` |
| `jetbrains_aqua` | IntelliJ Platform source (appStarter `update`, UpdatePluginsApp: updates plugins); `topgrade -n` (black-box: `aqua` is also the version manager) | `src/steps/editors.cpp` | `tests/test-lyona-upgrade-all-editors.sh` |
| `jetbrains_clion` | IntelliJ Platform source (appStarter `update`, UpdatePluginsApp: updates plugins) | `src/steps/editors.cpp` | `tests/test-lyona-upgrade-all-editors.sh` |
| `jetbrains_datagrip` | IntelliJ Platform source (appStarter `update`, UpdatePluginsApp: updates plugins) | `src/steps/editors.cpp` | `tests/test-lyona-upgrade-all-editors.sh` |
| `jetbrains_dataspell` | IntelliJ Platform source (appStarter `update`, UpdatePluginsApp: updates plugins) | `src/steps/editors.cpp` | `tests/test-lyona-upgrade-all-editors.sh` |
| `jetbrains_gateway` | IntelliJ Platform source (appStarter `update`, UpdatePluginsApp: updates plugins) | `src/steps/editors.cpp` | `tests/test-lyona-upgrade-all-editors.sh` |
| `jetbrains_goland` | IntelliJ Platform source (appStarter `update`, UpdatePluginsApp: updates plugins) | `src/steps/editors.cpp` | `tests/test-lyona-upgrade-all-editors.sh` |
| `jetbrains_idea` | IntelliJ Platform source (appStarter `update`, UpdatePluginsApp: updates plugins) | `src/steps/editors.cpp` | `tests/test-lyona-upgrade-all-editors.sh` |
| `jetbrains_mps` | IntelliJ Platform source (appStarter `update`, UpdatePluginsApp: updates plugins) | `src/steps/editors.cpp` | `tests/test-lyona-upgrade-all-editors.sh` |
| `jetbrains_phpstorm` | IntelliJ Platform source (appStarter `update`, UpdatePluginsApp: updates plugins) | `src/steps/editors.cpp` | `tests/test-lyona-upgrade-all-editors.sh` |
| `jetbrains_pycharm` | IntelliJ Platform source (appStarter `update`, UpdatePluginsApp: updates plugins) | `src/steps/editors.cpp` | `tests/test-lyona-upgrade-all-editors.sh` |
| `jetbrains_rider` | IntelliJ Platform source (appStarter `update`, UpdatePluginsApp: updates plugins) | `src/steps/editors.cpp` | `tests/test-lyona-upgrade-all-editors.sh` |
| `jetbrains_rubymine` | IntelliJ Platform source (appStarter `update`, UpdatePluginsApp: updates plugins) | `src/steps/editors.cpp` | `tests/test-lyona-upgrade-all-editors.sh` |
| `jetbrains_rustrover` | IntelliJ Platform source (appStarter `update`, UpdatePluginsApp: updates plugins) | `src/steps/editors.cpp` | `tests/test-lyona-upgrade-all-editors.sh` |
| `jetbrains_webstorm` | IntelliJ Platform source (appStarter `update`, UpdatePluginsApp: updates plugins) | `src/steps/editors.cpp` | `tests/test-lyona-upgrade-all-editors.sh` |
| `kakoune` | kak(1) (`-ui dummy`, `-e`, `-p`); Kakoune doc/pages/commands.asciidoc (`kill [<exit status>]`, `echo -to-file`); plug.kak README (`plug-update`) and rc/plug.sh (`plug_list`, `plug_fifo_update`); tested with Kakoune 2026.05.21 and plug.kak aa31e3b (#573) | `src/steps/editors.cpp` | `tests/test-lyona-upgrade-all-editors.sh` |
| `micro` | micro runtime/help/commands.md, plugins.md (`micro -plugin update`) | `src/steps/editors.cpp` | `tests/test-lyona-upgrade-all-editors.sh` |
| `vim` | Vim `:help -s-ex`, `:help vimrc`; READMEs of vim-plug, Vundle, NeoBundle, dein.vim, minpac, packer.nvim, The Ultimate vimrc, voom; lazy.folke.io/usage; neovim.io/doc/user/pack; [vim] key names from `topgrade --config-reference` key names | `src/steps/editors.cpp` | `tests/test-lyona-upgrade-all-editors.sh` |
| `vscode` | code.visualstudio.com/docs/configure/command-line (`--update-extensions`, `--profile`); [vscode] `profile` from `topgrade --config-reference` key names | `src/steps/editors.cpp` | `tests/test-lyona-upgrade-all-editors.sh` |
| `vscode_insiders` | code.visualstudio.com/docs/configure/command-line (`--update-extensions`, `--profile`); [vscode] `profile` from `topgrade --config-reference` key names | `src/steps/editors.cpp` | `tests/test-lyona-upgrade-all-editors.sh` |
| `vscodium` | code.visualstudio.com/docs/configure/command-line (`--update-extensions`, `--profile`); [vscode] `profile` from `topgrade --config-reference` key names | `src/steps/editors.cpp` | `tests/test-lyona-upgrade-all-editors.sh` |
| `vscodium_insiders` | code.visualstudio.com/docs/configure/command-line (`--update-extensions`, `--profile`); [vscode] `profile` from `topgrade --config-reference` key names | `src/steps/editors.cpp` | `tests/test-lyona-upgrade-all-editors.sh` |
| `windsurf` | code.visualstudio.com/docs/configure/command-line (`--update-extensions`, `--profile`); [vscode] `profile` from `topgrade --config-reference` key names; docs.devin.ai/desktop/getting-started (`devin-desktop`) | `src/steps/editors.cpp` | `tests/test-lyona-upgrade-all-editors.sh` |


Phase 3c (#566). Program names, and what Topgrade's containers, toolbx and
vagrant steps do, came from black-box `topgrade -n` runs with fake tools;
the commands from each tool's own docs or source.

| Step | Sources | File | Test |
| --- | --- | --- | --- |
| `am` | github.com/ivan-hc/AM (APP-MANAGER: `-u`, `reinstall`) | `src/steps/packages.cpp` | `tests/test-lyona-upgrade-all-packages.sh` |
| `app_manager` | github.com/kem-a/AppManager (`--update-all`) | `src/steps/packages.cpp` | `tests/test-lyona-upgrade-all-packages.sh` |
| `bin` | github.com/marcosnils/bin (`bin update`) | `src/steps/packages.cpp` | `tests/test-lyona-upgrade-all-packages.sh` |
| `brew_formula` | docs.brew.sh/Manpage (`update`, `upgrade --formula`, `--fetch-HEAD`, `autoremove`); [brew] `topgrade --config-reference` key names | `src/steps/packages.cpp` | `tests/test-lyona-upgrade-all-packages.sh` |
| `colima` | github.com/abiosoft/colima (cmd/update.go, app/app.go: "is not running") | `src/steps/containers.cpp` | `tests/test-lyona-upgrade-all-packages.sh` |
| `containers` | Docker CLI reference (`image ls`/`inspect --format` with Variant and RepoDigests, `pull --platform`, `system prune --force`); podman-pull(1), podman-system-prune(1); [containers] `topgrade --config-reference` key names; `topgrade -n` (black-box: pulls each tagged image for its platform) | `src/steps/containers.cpp` | `tests/test-lyona-upgrade-all-packages.sh` |
| `cpak` | github.com/Containerpak/cpak (`update`, `self-update`) | `src/steps/packages.cpp` | `tests/test-lyona-upgrade-all-packages.sh` |
| `distrobox` | distrobox docs/usage/distrobox-upgrade.md (`--all`, `--root`); [distrobox] `topgrade --config-reference` key names | `src/steps/containers.cpp` | `tests/test-lyona-upgrade-all-packages.sh` |
| `dkp_pacman` | pacman(8) (`-Syu`, `--noconfirm`); `topgrade -n` (black-box: the `dkp-pacman` name) | `src/steps/packages.cpp` | `tests/test-lyona-upgrade-all-packages.sh` |
| `falconf` | github.com/GideonBear/falconf (`falconf sync`) | `src/steps/packages.cpp` | `tests/test-lyona-upgrade-all-packages.sh` |
| `flatpak` | flatpak-update(1) (flatpak/flatpak doc/flatpak-update.xml: `--user`, `--system`, `-y`); [flatpak] `topgrade --config-reference` key names | `src/steps/packages.cpp` | `tests/test-lyona-upgrade-all-packages.sh` |
| `gearlever` | github.com/mijorus/gearlever (src/Cli.py: `--update --all`) | `src/steps/packages.cpp` | `tests/test-lyona-upgrade-all-packages.sh` |
| `guix` | GNU Guix manual (doc/guix.texi on codeberg.org/guix/guix: `guix pull`, `guix package --upgrade`, `hash guix`); guix/utils.scm (`config-directory`) | `src/steps/packages.cpp` | `tests/test-lyona-upgrade-all-packages.sh` |
| `home_manager` | Home Manager manual (`home-manager switch`); github.com/nix-community/nh (`nh home switch`); `home_manager_arguments`, `nix_handler` `topgrade --config-reference` key names | `src/steps/packages.cpp` | `tests/test-lyona-upgrade-all-packages.sh` |
| `install_release` | github.com/Rishang/install-release (`upgrade`) | `src/steps/packages.cpp` | `tests/test-lyona-upgrade-all-packages.sh` |
| `lure` | github.com/Arsen6331/lure (upgrade.go: `upgrade`, alias `up`) | `src/steps/packages.cpp` | `tests/test-lyona-upgrade-all-packages.sh` |
| `nix` | Nix manual (nix-env, nix3-profile-upgrade, src/nix/upgrade-nix.md); `nix_env_arguments` `topgrade --config-reference` key names (`nix_arguments` is NixOS's, not read) | `src/steps/packages.cpp` | `tests/test-lyona-upgrade-all-packages.sh` |
| `pacdef` | github.com/steven-omaha/pacdef (archived; `version`, `package sync [--noconfirm]`) | `src/steps/packages.cpp` | `tests/test-lyona-upgrade-all-packages.sh` |
| `pkgfile` | pkgfile(1) (`--update`); [pkgfile] `topgrade --config-reference` key names | `src/steps/packages.cpp` | `tests/test-lyona-upgrade-all-packages.sh` |
| `pkgit` | codeberg.org/RealFCC/pkgit (`-u`, `--update`) | `src/steps/packages.cpp` | `tests/test-lyona-upgrade-all-packages.sh` |
| `snap` | snapd source (dirs/dirs.go: /run/snapd.socket); `snap refresh` | `src/steps/packages.cpp` | `tests/test-lyona-upgrade-all-packages.sh` |
| `soar` | github.com/pkgforge/soar (README; crates/soar-cli/src/cli.rs: `self update -y`) | `src/steps/packages.cpp` | `tests/test-lyona-upgrade-all-packages.sh` |
| `stew` | github.com/marwanhawari/stew (`upgrade --all`) | `src/steps/packages.cpp` | `tests/test-lyona-upgrade-all-packages.sh` |
| `toolbx` | containers/toolbox doc/toolbox-list.1.md, toolbox-run.1.md; `topgrade -n` (black-box: the updater with `--only system` inside each container) | `src/steps/containers.cpp` | `tests/test-lyona-upgrade-all-packages.sh` |
| `vagrant` | Vagrant docs (cli/box.mdx, machine-readable.mdx; templates/locales/en.yml); [vagrant] `topgrade --config-reference` key names; `topgrade -n` (black-box: boxes, prune, the updater inside each project's machines) | `src/steps/containers.cpp` | `tests/test-lyona-upgrade-all-packages.sh` |
| `waydroid` | github.com/waydroid/waydroid (tools/__init__.py: upgrade needs root; tools/actions/upgrader.py) | `src/steps/containers.cpp` | `tests/test-lyona-upgrade-all-packages.sh` |
| `zerobrew` | github.com/zerobrewhq/zerobrew (`zb update`, `zb upgrade`) | `src/steps/packages.cpp` | `tests/test-lyona-upgrade-all-packages.sh` |

Phase 3d (#567). Program names, and the files that mark each shell plugin
manager, came from black-box `topgrade -n` runs with fake tools; the
commands from each tool's own docs or source.

| Step | Sources | File | Test |
| --- | --- | --- | --- |
| `atuin` | Atuin source (crates/atuin/src/command/client/update.rs: `atuin update` and its refusal; dist-workspace.toml: atuin-update no longer shipped); `topgrade -n` (black-box: the `atuin-update` name) | `src/steps/shells.cpp` | `tests/test-lyona-upgrade-all-shells.sh` |
| `chezmoi` | chezmoi docs (reference/commands/update.md, source-path.md; snippets/common-flags/exclude.md: `--exclude=encrypted`); [chezmoi] `topgrade --config-reference` key names | `src/steps/shells.cpp` | `tests/test-lyona-upgrade-all-shells.sh` |
| `cinnamon_spices` | linuxmint/cinnamon (files/usr/bin/cinnamon-spice-updater: `--update-all`) | `src/steps/shells.cpp` | `tests/test-lyona-upgrade-all-shells.sh` |
| `dms_plugins` | DankMaterialShell, now duxlabs-dev/dux-shell (core/cmd/dms/commands_common.go: `plugins update --all`) | `src/steps/shells.cpp` | `tests/test-lyona-upgrade-all-shells.sh` |
| `fossil` | fossil-scm.org/home/help/all (`fossil all sync`) | `src/steps/shells.cpp` | `tests/test-lyona-upgrade-all-shells.sh` |
| `gcloud` | `gcloud components update` (`--quiet`); `topgrade -n` (black-box: the command) | `src/steps/shells.cpp` | `tests/test-lyona-upgrade-all-shells.sh` |
| `getnf` | github.com/getnf/getnf (README: `-U`) | `src/steps/shells.cpp` | `tests/test-lyona-upgrade-all-shells.sh` |
| `git_repos` | git-pull(1), git-fetch(1), git-symbolic-ref(1), git-rev-parse(1), gitcli(7) (abbreviated long options); [git] `topgrade --config-reference` key names and meanings; `topgrade -n` (black-box: the predefined folders, repositories with no remote passed by) | `src/steps/shells.cpp` | `tests/test-lyona-upgrade-all-shells.sh` |
| `github_cli_extensions` | `gh extension upgrade --help` (`--all`) | `src/steps/shells.cpp` | `tests/test-lyona-upgrade-all-shells.sh` |
| `github_cli_skills` | `gh skill update --help` (`--all`, a preview command) | `src/steps/shells.cpp` | `tests/test-lyona-upgrade-all-shells.sh` |
| `gnome_shell_extensions` | gnome-shell data/dbus-interfaces/org.gnome.Shell.Extensions.xml (CheckForUpdates); `topgrade -n` (black-box: the activatable-name check and the call) | `src/steps/shells.cpp` | `tests/test-lyona-upgrade-all-shells.sh` |
| `helm` | helm/helm (pkg/cmd/repo_update.go: `repo update`, "no repositories found") | `src/steps/shells.cpp` | `tests/test-lyona-upgrade-all-shells.sh` |
| `hyprpm` | Hyprland wiki (hyprland-plugins/using-plugins.md: `hyprpm update`) | `src/steps/shells.cpp` | `tests/test-lyona-upgrade-all-shells.sh` |
| `krew` | kubernetes-sigs/krew (cmd/krew/cmd/upgrade.go: `upgrade` renews the index first); `topgrade -n` (black-box: the `kubectl-krew` name) | `src/steps/shells.cpp` | `tests/test-lyona-upgrade-all-shells.sh` |
| `maza` | github.com/tanrax/maza-ad-blocking (README: `sudo maza update`) | `src/steps/shells.cpp` | `tests/test-lyona-upgrade-all-shells.sh` |
| `myrepos` | mr's manual (`--directory`, `update` checks out missing repositories) | `src/steps/shells.cpp` | `tests/test-lyona-upgrade-all-shells.sh` |
| `pearl` | github.com/pearl-core/pearl (src/pearllib/parser.py, pearl.py, system.py: `update` with no names, `--no-confirm`) | `src/steps/shells.cpp` | `tests/test-lyona-upgrade-all-shells.sh` |
| `powershell` | PowerShellGet Update-Module.md (MicrosoftDocs/PowerShell-Docs-PSGet: no names updates all, `-Confirm`, `-AcceptLicense`, `-Force` reinstalls) | `src/steps/shells.cpp` | `tests/test-lyona-upgrade-all-shells.sh` |
| `rcm` | rcup(1) (thoughtbot/rcm man/rcup.1: `-v`) | `src/steps/shells.cpp` | `tests/test-lyona-upgrade-all-shells.sh` |
| `sheldon` | sheldon README (`lock --update`, config file and folder) and src/cli/raw.rs (`--quiet`, `--verbose`); [sheldon] `topgrade --config-reference` key names | `src/steps/shells.cpp` | `tests/test-lyona-upgrade-all-shells.sh` |
| `shell` | packer.nu install.nu; zr; antidote-update(1); Antigen wiki; zgenom, zplug, zinit, zi (lib/_zi), zimfw README; Oh My Zsh README (tools/upgrade.sh); antibody; Oh My Bash tools/upgrade.sh; Bash-it docs/commands/update.rst; fisher, Oh My Fish, plug.fish (v2, v3 README), fundle; `topgrade -n` (black-box: the marker files and fish_update_completions) | `src/steps/shells.cpp` | `tests/test-lyona-upgrade-all-shells.sh` |
| `spicetify` | spicetify/cli (spicetify.go: `upgrade` replaces it and reapplies) | `src/steps/shells.cpp` | `tests/test-lyona-upgrade-all-shells.sh` |
| `tldr` | tealdeer src/cli.rs and tlrc src/args.rs (`--update`) | `src/steps/shells.cpp` | `tests/test-lyona-upgrade-all-shells.sh` |
| `tmux` | tpm docs (managing_plugins_via_cmd_line.md: `bin/update_plugins all`; changing_plugins_install_dir.md: the XDG folder and `TMUX_PLUGIN_MANAGER_PATH`) and scripts/helpers/plugin_functions.sh (read from `tmux start-server; show-environment -g`) | `src/steps/shells.cpp` | `tests/test-lyona-upgrade-all-shells.sh` |
| `tpack` | github.com/tmuxpack/tpack (cmd/tpack/update.go: `update all`) | `src/steps/shells.cpp` | `tests/test-lyona-upgrade-all-shells.sh` |
| `yadm` | yadm(1) (`pull`, $YADM_DATA/repo.git) | `src/steps/shells.cpp` | `tests/test-lyona-upgrade-all-shells.sh` |
| `yazi` | yazi-rs.github.io docs/cli.md (`ya pkg upgrade`) | `src/steps/shells.cpp` | `tests/test-lyona-upgrade-all-shells.sh` |

Phase 3e (#568). Program names, and which steps Topgrade runs on Linux,
came from black-box `topgrade -n` runs with fake tools; the commands from
each tool's own docs or source, except `cursor_agent` and `lucid_link`,
whose update commands no vendor page documents (kept as Topgrade runs them,
by decision). Left out: `audit` and `tailscale` (Topgrade 18 does not run
them on Linux) and `sera` (the tool could not be identified).

| Step | Sources | File | Test |
| --- | --- | --- | --- |
| `adless` | github.com/WIttyJudge/adless (README: `update`, the configuration's places, `--config-file`; internal/hostsfile: it rewrites /etc/hosts) | `src/steps/rest.cpp` | `tests/test-lyona-upgrade-all-rest.sh` |
| `antigravity_cli` | Antigravity CLI docs (`agy update`) | `src/steps/rest.cpp` | `tests/test-lyona-upgrade-all-rest.sh` |
| `auto_cpufreq` | github.com/AdnanHodzic/auto-cpufreq (README: the installer's copy in /opt/auto-cpufreq, `sudo auto-cpufreq --update`); `topgrade -n` (black-box: a package's copy is passed by) | `src/steps/rest.cpp` | `tests/test-lyona-upgrade-all-rest.sh` |
| `certbot` | Certbot docs (`certbot renew`) | `src/steps/rest.cpp` | `tests/test-lyona-upgrade-all-rest.sh` |
| `clam_av_db` | freshclam(1) (Cisco-Talos/clamav docs/man/freshclam.1.in: started by root it drops to the clamav user) | `src/steps/rest.cpp` | `tests/test-lyona-upgrade-all-rest.sh` |
| `claude_code` | `claude update --help` | `src/steps/rest.cpp` | `tests/test-lyona-upgrade-all-rest.sh` |
| `claude_code_plugins` | `claude plugin --help`, `plugin marketplace --help`, `plugin list --help` (`--json`; IDs are plugin@marketplace), `plugin marketplace list --json`, `plugin update --help` (`--scope`; `-y` accepts a changed install command, so it is not passed) | `src/steps/rest.cpp` | `tests/test-lyona-upgrade-all-rest.sh` |
| `codex` | github.com/openai/codex (codex-rs/cli/src/main.rs: `update`) | `src/steps/rest.cpp` | `tests/test-lyona-upgrade-all-rest.sh` |
| `crowdsec_hub` | github.com/crowdsecurity/crowdsec (cmd/crowdsec-cli/clihub/hub.go: `hub update`, `hub upgrade`) | `src/steps/rest.cpp` | `tests/test-lyona-upgrade-all-rest.sh` |
| `cursor_agent` | Cursor's install script (cursor.com/install: links ~/.local/bin/cursor-agent); `topgrade -n` (black-box: `cursor-agent update`; no Cursor page documents it) | `src/steps/rest.cpp` | `tests/test-lyona-upgrade-all-rest.sh` |
| `firmware` | fwupdmgr(1) (`refresh`, `get-updates`, `update`; exit status 2: nothing to do); [firmware] `topgrade --config-reference` key names | `src/steps/rest.cpp` | `tests/test-lyona-upgrade-all-rest.sh` |
| `hermes_agent` | github.com/NousResearch/hermes-agent (README: `hermes update`) | `src/steps/rest.cpp` | `tests/test-lyona-upgrade-all-rest.sh` |
| `jetpack` | github.com/ankane/jetpack (README: `jetpack global update`) | `src/steps/rest.cpp` | `tests/test-lyona-upgrade-all-rest.sh` |
| `lensfun` | lensfun-update-data (its docstring and exit codes: as root the system's database; exit 1 with "No newer database was found" when nothing is newer, but also on an uncaught error); [lensfun] `topgrade --config-reference` key names | `src/steps/rest.cpp` | `tests/test-lyona-upgrade-all-rest.sh` |
| `lerd` | github.com/lerd-env/lerd (docs/reference/commands.md, getting-started/installation.md: `lerd update`; internal/cli/update.go: it asks, no flag to skip that) | `src/steps/rest.cpp` | `tests/test-lyona-upgrade-all-rest.sh` |
| `lucid_link` | LucidLink CLI reference (developer.lucidlink.com: `lucid update` documents only `--check`, `--download`); `topgrade -n` (black-box: `sudo lucid update`) | `src/steps/rest.cpp` | `tests/test-lyona-upgrade-all-rest.sh` |
| `mandb` | mandb(8) (`--user-db`); [mandb] `topgrade --config-reference` key names | `src/steps/rest.cpp` | `tests/test-lyona-upgrade-all-rest.sh` |
| `ollama` | Ollama docs (`ollama list`, `ollama pull`) | `src/steps/rest.cpp` | `tests/test-lyona-upgrade-all-rest.sh` |
| `opencode` | github.com/anomalyco/opencode (packages/cli/src/commands/handlers/upgrade.ts, services/updater.ts: `upgrade` detects the install method) | `src/steps/rest.cpp` | `tests/test-lyona-upgrade-all-rest.sh` |
| `pi` | github.com/earendil-works/pi (packages/coding-agent/docs/cli.md: `pi update --all`, `--extensions`, a package manager's Pi); `topgrade -n` (black-box: `pi update --help` tells it apart) | `src/steps/rest.cpp` | `tests/test-lyona-upgrade-all-rest.sh` |
| `pre_commit_gc` | pre-commit docs (`pre-commit gc`); `topgrade -n` (black-box: only with cleanup) | `src/steps/rest.cpp` | `tests/test-lyona-upgrade-all-rest.sh` |
| `protonplus` | github.com/Vysp3r/ProtonPlus (docs/usage.md: `update all`, `flatpak run com.vysp3r.ProtonPlus`); `topgrade -n` (black-box: a check before it) | `src/steps/rest.cpp` | `tests/test-lyona-upgrade-all-rest.sh` |
| `protonup` | github.com/AUNaseef/protonup (protonup/cli.py: no arguments updates, `--yes`) | `src/steps/rest.cpp` | `tests/test-lyona-upgrade-all-rest.sh` |
| `remotes` | ssh(1); [misc] `topgrade --config-reference` key names (remote_topgrades, remote_topgrade_path, ssh_arguments); `topgrade --help` (`--remote-host-limit`); `topgrade -n` (black-box: the program runs in `$SHELL -lc`) | `src/steps/rest.cpp` | `tests/test-lyona-upgrade-all-rest.sh` |
| `restarts` | github.com/liske/needrestart (its usage text: `-r l` lists only) | `src/steps/rest.cpp` | `tests/test-lyona-upgrade-all-rest.sh` |
| `rtcl` | github.com/rdatsci/rtcl (README: `rupdate`) | `src/steps/rest.cpp` | `tests/test-lyona-upgrade-all-rest.sh` |
| `skills` | github.com/vercel-labs/skills (docs/commands.md: `update -g`; src/lock/global.ts: the global lock's place); [skills] `topgrade --config-reference` key names | `src/steps/rest.cpp` | `tests/test-lyona-upgrade-all-rest.sh` |

The core (flags, configuration, retry, Ctrl-C, summary) was written from
`topgrade --help` and `topgrade --config-reference` (18.0.0) only.
