# Fresh-machine test — verified run

This directory documents an end-to-end test of the `nix/` Home Manager config
on a **clean machine** (a fresh Linux user with no prior Nix, dotfiles, or
packages), including **per-machine local overrides**. It passed.

- [`verify.sh`](verify.sh) — reusable post-activation checks (packages, out-of-store
  symlinks, git identity overrides, rollback targets). Run it after any switch:
  `bash ~/dotfiles/nix/test/verify.sh`.
- [`container-test.sh`](container-test.sh) — one command to prove the whole
  thing in a throwaway Docker container (host untouched). Ubuntu by default;
  `DISTRO=arch bash nix/test/container-test.sh` for Arch. It installs Nix,
  clones the selected branch, seeds a work identity, runs `bootstrap.sh`, then
  `verify.sh`. The container sets `SKIP_MISE=1`: it checks mise and OpenCode
  but allows `diffnav` to be absent because it skips `mise install`.
- [`upgrade-test.sh`](upgrade-test.sh) — black-box test for
  `scripts/dotfiles-upgrade`: `bash ~/dotfiles/nix/test/upgrade-test.sh`.
- [`utils-skills-test.sh`](utils-skills-test.sh) — run
  `bash ~/dotfiles/nix/test/utils-skills-test.sh` to test three activation steps
  in a throwaway `$HOME` with local fixtures:
  - `utils_checkout`: clone and update, `UTILS_DIR`, local work protection and fetch failures.
  - `utils_agents`: link the OpenCode `collaborative` agent and follow checkout moves.
  - `utils_skills`: discover skills, apply exclusions and remove stale links.

  Use `LINKS_ONLY=1 bash ~/dotfiles/nix/test/utils-skills-test.sh` to run only
  the agent and skill link checks, including opt-outs and preservation of unrelated links.
  Both modes build the activation package unless you set `ACTIVATE=<path>/activate`.
  `verify.sh` also checks the live clone, agent and skill links after a switch.
- [`identity-test.sh`](identity-test.sh) — black-box test for the path-based
  git/jj identity rules: `bash ~/dotfiles/nix/test/identity-test.sh`. It uses
  the committed `.gitconfig`, jj config and `overrides/jj/*.example` in a
  throwaway `$HOME`, and checks `~/repos` → work, and `~/repos/personal`,
  `~/personal`, `~/dotfiles` → personal, for both git and jj.

## What was verified (and the result)

| # | Property                                                                                                     | Result                                                                                                                                         |
|---|--------------------------------------------------------------------------------------------------------------|------------------------------------------------------------------------------------------------------------------------------------------------|
| 1 | `nix build` of `homeConfigurations.<host>.activationPackage` **evaluates and builds** from the pinned inputs | ✅ built the generation (packages fetched from `cache.nixos.org`)                                                                               |
| 2 | `home-manager` activation creates the profile + symlinks on a clean `$HOME`                                  | ✅ `Creating home file links` / `installPackages` succeeded                                                                                     |
| 3 | Nix-installed CLIs are on `PATH` and runnable                                                                | ✅ verification enforces Nix provenance for the declared global toolbox                                                                         |
| 4 | Dotfiles are **out-of-store symlinks to the live repo** (still editable in place)                            | ✅ `~/.zshrc → ~/dotfiles/.zshrc`; editing the repo file is visible immediately through the link                                                |
| 5 | Pre-existing files are backed up, not clobbered                                                              | ✅ `.profile`/`.bashrc` → `*.hm-bak` (equivalent to `home-manager -b`)                                                                          |
| 6 | **Per-machine git/jj identity** via gitignored `overrides/git` + `overrides/jj`                              | ✅ work override wins; baseline stays `boscodomingob@gmail.com`                                                                                 |
| 7 | **Per-directory git/jj identity** via `includeIf` / `--when.repositories`                                    | ✅ `~/repos` → work; `~/dotfiles` / `~/personal` / `~/repos/personal` → personal (`identity-test.sh`)                                          |
| 8 | **Atomic rollback** between generations                                                                      | ✅ gen2 added `tree` (on `PATH`); rollback to gen1 removed it while dotfiles stayed linked; generations recorded as `home-manager-{1,2,3}-link` |

The number of live-host checks varies with the enabled skills.

## How the test machine was set up

A brand-new unprivileged user with an empty home, then:

1. **Single-user Nix** installed from the official binary tarball
   (`releases.nixos.org`), flakes enabled.
2. The dotfiles checked out to `~/dotfiles`.
3. `nix build .#homeConfigurations.ubuntu.activationPackage` → `./result/activate`.
4. Created parallel git/jj work overrides under `overrides/` plus `~/repos`
   and `~/personal` repos to exercise the path-scoped overrides.
5. Ran `verify.sh`; built a 2nd generation and rolled back.

## Running it where GitHub tarball fetch is blocked (CI / locked-down networks)

Normal machines fetch flake inputs from GitHub. Some sandboxes block
`codeload.github.com`/`api.github.com` tarball endpoints while still allowing
`cache.nixos.org`. In that case, pre-fetch the inputs and point the flake at
local copies with `--override-input` (this is exactly how the test above ran):

```sh
# nixpkgs from the channel tarball (allowed even when codeload is blocked)
curl -fsSL https://channels.nixos.org/nixpkgs-unstable/nixexprs.tar.xz | tar -xJ -C /opt/nixsrc
# home-manager / nix-darwin via git (git-over-https to github still works)
git clone --depth 1 https://github.com/nix-community/home-manager /opt/nixsrc/home-manager
git clone --depth 1 https://github.com/LnL7/nix-darwin        /opt/nixsrc/nix-darwin

nix build .#homeConfigurations.ubuntu.activationPackage \
  --override-input nixpkgs      "path:/opt/nixsrc/nixpkgs-<version>" \
  --override-input home-manager path:/opt/nixsrc/home-manager \
  --override-input nix-darwin   path:/opt/nixsrc/nix-darwin
./result/activate
```

Otherwise you skip all of that — see [`../bootstrap.sh`](../bootstrap.sh).
