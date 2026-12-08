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
| 3a: language toolchains | #564 | 50 | 0 |
| 3b: editors and IDEs (and `config_update`, which needs Vim) | #565 | 33 | 0 |
| 3c: containers, VMs, other package managers | #566 | 29 | 0 |
| 3d: shells, plugins, dotfiles, CLI extensions | #567 | 27 | 0 |
| 3e: the rest | #568 | 30 | 0 |
| Left out: runs only on Windows, macOS, BSD or Debian | - | 16 | - |

## Written

| Step | Sources | File | Test |
| --- | --- | --- | --- |
| `lyona` | Lyona's `scripts/lyona-update` (`check --json` states; `apply --yes`) | `src/steps/lyona.cpp` | `tests/test-lyona-upgrade-all.sh`, "lyona" |
| `system` | `topgrade --config-reference` ([linux] key names); pacman(8); paru(8); yay(8); pikaur(1); trizen(1); aura(8); pamac(8); garuda-update; pacdiff(8); Pi-hole's docs (`pihole -up`) | `src/steps/system.cpp` | `tests/test-lyona-upgrade-all.sh`, "system" |
| `custom_commands` | `topgrade --config-reference` ([commands], [pre_commands], [post_commands], `-i`) | `src/steps/custom.cpp`, `src/main.cpp` | `tests/test-lyona-upgrade-all.sh`, "custom commands" |
| `self_update` | none needed: skipped until #569, since Lyona does not install this tool yet (it is rebuilt by hand after a Lyona update); after #569 the `lyona` step updates it with Lyona | `src/steps/lyona.cpp` | `tests/test-lyona-upgrade-all.sh`, "lyona" |

The core (flags, configuration, retry, Ctrl-C, summary) was written from
`topgrade --help` and `topgrade --config-reference` (18.0.0) only.
