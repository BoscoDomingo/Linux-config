# Machine-local overrides

Synced baselines stay committed (personal git/jj identity, shared Brewfile,
shared mise tools). Per-machine extras live in one gitignored tree at the
repo root so you can edit them next to the rest of the dotfiles:

```text
overrides/
  git/
    local.gitconfig      # machine default identity
    *.gitconfig          # path rules in .gitconfig
  jj/
    local.toml           # machine default (no --when)
    *.toml               # path rules with --when.repositories
  mise/
    config.toml          # device-only tools (merged by mise)
  brew/
    Brewfile.local       # device-only formulae/casks
  patches/
    enabled              # selected bare-metal Arch system patches
  activation/
    disabled             # Home Manager activation steps to skip
    disabled-utils-skills # skill directory names to exclude
  vars.env               # KEY=value settings read by activation steps
```

`/overrides/` is gitignored. Home Manager / bootstrap create the directories and
the small symlinks tools expect outside the checkout. Missing files are fine:
the default setup needs none of them. For work devices, use the
[work device checklist](./Work_Devices.md).

## Secrets vs overrides

| Tier                               | Example                      | Where                            | Committed?        |
| ---------------------------------- | ---------------------------- | -------------------------------- | ----------------- |
| 1. True secret                     | SSH **private** key          | `~/.ssh/`                        | **Never**         |
| 2. Per-machine identity / packages | email, extra brew/mise tools | `overrides/`                     | No                |
| 3. Encrypted-at-rest               | API tokens                   | `~/.profile_secret`, or sops/age | Only if encrypted |

`.ssh/allowed_signers` holds public keys only and stays committed.
`scripts/ssh-sign` reads `SSH_SIGN_KEY_PATH` for the private key path.

## How each tool loads `overrides/`

| Tool                 | Synced baseline            | Override path                   | Mechanism                                                     |
| -------------------- | -------------------------- | ------------------------------- | ------------------------------------------------------------- |
| **git**              | `.gitconfig`               | `overrides/git/*.gitconfig`     | `[include]` / `[includeIf]` with `~/dotfiles/overrides/git/…` |
| **jj**               | `.config/jj/config.toml`   | `overrides/jj/*.toml`           | `~/.config/jj/conf.d` → symlink to `overrides/jj`             |
| **mise**             | `.config/mise/config.toml` | `overrides/mise/config.toml`    | `~/.mise/config.toml` → symlink to that file                  |
| **Homebrew**         | `Brewfile`                 | `overrides/brew/Brewfile.local` | `scripts/brew-bundle` concatenates both                       |
| **Arch patches**     | `Arch/patches/`            | `overrides/patches/enabled`     | Bootstrap installs selected patches and pacman hooks          |
| **Activation steps** | `nix/home/tools.nix`       | `overrides/activation/disabled` | Each step skips itself when its key is listed                 |
| **Activation vars**  | `nix/home/tools.nix`       | `overrides/vars.env`            | Steps read their keys with `override_var KEY DEFAULT`         |

Git reads includes in file order. jj reads `conf.d` files in name order
after the synced `config.toml`. The last matching value wins.

## Examples

The baseline `signingKey` is the existing Ed25519 key. `ssh-sign` uses `~/.ssh/id_mldsa44_ed25519` when that private key is readable and `ssh -Q key` lists `ssh-mldsa44-ed25519`. Windows OpenSSH 10.4 cannot verify that type.

mise device-only tools — `overrides/mise/config.toml`:

```toml
[tools]
# just = "latest"
# kubectl = "latest"
```

Homebrew device-only — `overrides/brew/Brewfile.local`:

```ruby
# cask "copilot-cli"
```

Arch system patches are reusable files committed under `Arch/patches/`. Enable
one patch per line in `overrides/patches/enabled`:

```text
plasma-lockscreen-fast-retry
```

`nix/bootstrap.sh` installs each selected patch and its pacman hook. The hook
reapplies the patch after the owning package is updated. If upstream code no
longer matches, the helper leaves it unchanged and prints a warning. To disable
a patch, remove its line and run bootstrap again. The helper removes only the
expected patched code and then removes its hook.

## Skip activation steps on one machine

Each step in `nix/home/tools.nix` (except `machineOverrides`) has an opt-out
key. The step runs only when its key is not listed in
`overrides/activation/disabled`. Write one key per line. Other lines, such as
comments, are ignored:

```text
# Skip skill links but keep the checkout and OpenCode agent.
utils_skills
```

| Key                     | Step                                           |
| ----------------------- | ---------------------------------------------- |
| `oh_my_zsh`             | Clone oh-my-zsh                                |
| `tpm`                   | Clone the tmux plugin manager                  |
| `cheat_sheets`          | Clone the community cheatsheets                |
| `micro_themes`          | Download the micro colour schemes              |
| `opencode`              | Install OpenCode                               |
| `copilot_sandbox_herdr` | Merge the herdr paths into the Copilot sandbox |
| `utils_checkout`        | Clone or update the `utils` checkout           |
| `utils_agents`          | Link the OpenCode `collaborative` agent        |
| `utils_skills`          | Discover and link skills from `utils`          |

The check runs during activation, so the next `home-manager switch` uses the
change. To enable a step again, remove its line and switch again. Skipping a
step does not undo what it installed earlier. To skip the entire toolkit,
list all three `utils_` keys. To use a manually maintained checkout, skip
only `utils_checkout`. If you skip `utils_agents` on a fresh machine,
select an available agent instead of the configured `collaborative` default.

When you add a step to `tools.nix`, wrap its body with
`optional "<snake_case_key>"`, then add the key to this table.

## Per-machine variables

`overrides/vars.env` holds settings for activation steps, one `KEY=value` per
line (copy `overrides/vars.env.example`). Lines that start with `#` are
comments. If a key occurs more than once, the last line wins. Double quotes
around a value are optional, and a leading `~` means `$HOME`. Home Manager
parses the file; it does not source it as shell.

| Key         | Default         | Used by        | Meaning                           |
| ----------- | --------------- | -------------- | --------------------------------- |
| `UTILS_DIR` | `~/repos/utils` | All three `utils_` steps | Clone path for BoscoDomingo/utils |

To read a new key in a step, add `${overrideVarFn}` to the step body, then
use `"$(override_var KEY DEFAULT)"`. Add the key to this table.

## Personal AI tools from `utils`

`utils_checkout` acquires [BoscoDomingo/utils](https://github.com/BoscoDomingo/utils).
`utils_agents` links `ai_llm/agents/collaborative.md` into `~/.config/opencode/agents/`
through a managed link in `~/.local/state/dotfiles/`. It leaves unrelated agents alone.
`utils_skills` links
every `ai_llm/skills/<name>/SKILL.md` directory into `~/.agents/skills/` and
`~/.claude/skills/`. New skills need no change to the dotfiles.

To exclude skills on this machine, add their directory names to
`overrides/activation/disabled-utils-skills`, one per line.

The clone goes to `~/repos/utils` unless you set `UTILS_DIR` in `overrides/vars.env`.

Each switch fetches the clone and moves it to `main@origin`. It moves the clone
only when the working-copy change is empty and has no description, and all other
changes are already on `main@origin`. If you have local work there, the step
prints a note and does not change the clone.

A new clone uses HTTPS and ignores the global Git config for the clone only.
Later fetches still use HTTPS. The `url.pushInsteadOf` rule in `.gitconfig`
uses SSH for GitHub pushes. Existing SSH remotes still use SSH for both
operations. If a fetch fails, the step prints a note and keeps the checkout.

The step also writes the baseline identity from `.gitconfig` (`user.name`,
`user.email`) into the new clone's jj repo config and `.git/config`. These
settings take priority over path rules. Existing clones keep their identity.

If you change the path, the next switch clones to the new path and points the
links there. It does not delete the old clone.

Tests: [the activation tests](../nix/test/README.md) cover all three steps.
`nix/test/verify.sh` checks the live checkout, agent and skill links.

## Nix note

`nix/home/git.nix` is an opt-in alternative that owns git config in Home
Manager instead of the symlinked `.gitconfig`. If you enable it, drop the
`.gitconfig` symlink from `dotfiles.nix` and keep the same `overrides/git/`
paths in `programs.git.includes`.
