<!-- markdownlint-disable MD010 -->
<!-- markdownlint-disable MD033 -->
# Linux Setup <!-- omit from toc -->

1. [Installation](#installation)
2. [Shell configuration](#shell-configuration)
3. [Tool managers](#tool-managers)
   1. [mise](#mise)
   2. [Installing directly from repos](#installing-directly-from-repos)
   3. [Homebrew](#homebrew)
   4. [Built-in package managers](#built-in-package-managers)
4. [AI tools](#ai-tools)
5. [SSH signing and authentication](#ssh-signing-and-authentication)
6. [WSL](#wsl)
   1. [Detecting WSL inside shell scripts](#detecting-wsl-inside-shell-scripts)

## Installation

Follow the [installation guide](Documentation/Installation.md) to set up a new device or update an existing installation.

---

## Shell configuration

Shell config is layered so that non-interactive env setup is separated from interactive config, and agent sessions in Grok Build (Cursor), Claude Code and OpenCode stay barebones.

```mermaid
flowchart TD
    subgraph login ["Login Shell Init"]
        zprofile[".zprofile"]
        profile[".profile"]
    end

    subgraph interactive ["Interactive Shell Init"]
        zshrc[".zshrc"]
        bashrc[".bashrc"]
        shellrc[".shellrc"]
    end

    zprofile -->|"emulate sh source"| profile
    zshrc -->|"emulate sh source"| profile
    zshrc -->|source| shellrc
    bashrc -->|"source (VS Code)"| profile
    profile -->|"source (bash login)"| bashrc
    bashrc -->|source| shellrc
    shellrc -->|source| aliases[".aliases"]
```

| File       | Purpose                                                          |
| ---------- | ---------------------------------------------------------------- |
| `.profile` | Non-interactive env: XDG dirs, PATH, SSH, WSL, secrets           |
| `.shellrc` | Common interactive config: aliases, fastfetch, utility functions |
| `.zshrc`   | Zsh-specific: oh-my-zsh, completions, prompt...                  |
| `.bashrc`  | Bash-specific: bash-completion, prompt                           |
| `.aliases` | Shell-agnostic aliases (sourced by `.shellrc`)                   |

Agent sessions get only `.profile` + tool activation (direnv, mise) -- no aliases, completions, prompt, or tmux. Windows Terminal sessions use native tab restoration; tmux is opt-in via `DOTFILES_AUTO_TMUX=1`.

---

## Tool managers

### [mise](https://mise.jdx.dev/)

Recommended since you can manage multiple language SDKs + tools at once, not needing a version manager for each.

mise manages itself here: [`nix/bootstrap.sh`](nix/bootstrap.sh) installs it from `https://mise.run`,
then runs `mise install`. See
[`Documentation/Nix_exploration.md`](Documentation/archive/Nix_exploration.md#513-mise).

It also works directly with GitHub repos, [asdf plugins](https://github.com/asdf-vm/asdf-plugins),
and a bunch of [other backends (aqua, vfox, etc)](https://mise.jdx.dev/dev-tools/backends/),
so you can manage pretty much anything with it. Pretty neat!

The biggest drawback is that they won't be available until you activate mise for the given shell during initialisation,
unless you reference them manually. Generally speaking, some tools will require using the built-in package manager or
Homebrew. All that don't, however, probably wise to install with mise.

<details>
 <summary>
  <h3>Node + pnpm</h3>
 </summary>

Use `npm` to install `pnpm` because otherwise the cache and installed modules are lost every time `pnpm` is updated.

```sh
npx pnpm i -g pnpm # To save pnpm to $PNPM_HOME so cache won't be lost on updates
```

Optional extras:

- [ni](https://github.com/antfu/ni)
  `pnpm i -g @antfu/ni`
- [taze](https://github.com/antfu-collective/taze)
  `npm i -g taze` - pnpm doesn't _need_ it but it's still useful
- [ncu](https://www.npmjs.com/package/npm-check-updates)
  `npm i -g npm-check-updates` - pnpm doesn't need it. Taze is better, but always nice to have an alternative.

</details>

<details>
 <summary>
  <h3>Go</h3>
 </summary>

```sh
mise install go gopls delve golangci-lint
```

The Go extension uses the binaries installed by mise. If you installed
`golangci-lint` before `symlink_bins` was enabled, run `mise install --force golangci-lint`
once to create the stable `.mise-bins` path.

</details>

<details>
 <summary>
  <h3>Python</h3>
 </summary>

```sh
# Only use this if `mise use -g python@latest` fails to install due to pkg-config issues
brew unlink pkg-config && \
CFLAGS="-I$(brew --prefix openssl)/include" \
LDFLAGS="-L$(brew --prefix openssl)/lib" \
mise use -g python@latest; \
brew link pkg-config
```

</details>

### Installing directly from repos

If a tool is not directly available in mise, you can install it from its GitHub repo.

The easiest way is to add the `org_or_user/repo` slug to the `~/.config/mise/config.toml` file in the `[alias]` section.

```toml
[alias]
"tldr++" = "ubi:isacikgoz/tldr"
```

and then run `mise use <alias>` to install it.

This is better than using `mise use -g ubi:<org_or_user>/<repo>` because the name won't be polluted with the `ubi:` prefix.

### Homebrew

The CLI toolbox is primarily managed by Nix ([`nix/home/packages.nix`](nix/home/packages.nix)); Homebrew manages exceptions from the repository [`Brewfile`](Brewfile).
Opt in to installing Homebrew via `INSTALL_BREW=1` when running `nix/bootstrap.sh`.
See [`Documentation/Nix_exploration.md`](Documentation/archive/Nix_exploration.md#51-tool-ownership).

### Built-in package managers

When the tools must be available at all points during the startup process (even if something fails) and we don't care much about pinning a version.

---

## AI tools

Home Manager links skills and the OpenCode `collaborative` agent from [utils](https://github.com/BoscoDomingo/utils/tree/main/ai_llm). See [machine overrides](Documentation/Machine_overrides.md) for checkout paths and exclusions.

The Jujutsu approval guard is no longer installed. On machines that used it, run `python3 ~/dotfiles/scripts/remove-jj-agent-guard.py` once to remove the old Linux hooks, policy blocks and links. Separately configured Windows clients need separate cleanup.

### T3 Code

Home Manager links [keybindings](AI/t3/keybindings.json) directly, seeds missing settings in `~/.t3/userdata` and enables [t3-dotfiles](AI/t3/t3-dotfiles.service) on Linux. Native Linux gets desktop preferences; WSL watches the Windows desktop instead (`/mnt/c/Users/$USER/Windows-config`).

UI edits to tracked preferences appear in Git automatically. The service checks once a second, comparing each backend with its own last snapshot in `~/.local/state/t3-dotfiles`. Both write model edits to [models.json](AI/t3/models.json). Review diffs before committing; new provider fields and local state aren't imported automatically.

Check `systemctl --user status t3-dotfiles`. The watcher never writes into a running backend. To restore preferences from Git or pick up another backend's model changes, quit T3 and run `python3 ~/dotfiles/AI/t3/sync.py apply` (add `--windows-home /mnt/c/Users/bosco` for Windows).

---

## SSH signing and authentication

Git and Jujutsu use [SSH signing](.ssh/README.md). Generate keys on each device and add the public keys to GitHub.

```sh
ssh-keygen -t mldsa44-ed25519 -C "boscodomingob@gmail.com"
ssh-keygen -t ed25519 -C "boscodomingob@gmail.com"
```

The first command writes `~/.ssh/id_mldsa44_ed25519`. Its public key type is `ssh-mldsa44-ed25519`. Append that `.pub` line to `.ssh/allowed_signers` if it is not already there. Keep the Ed25519 lines. Git `signingKey` and jj `signing.key` stay the existing Ed25519 key, so they do not name a missing file. `ssh-sign` uses the composite key when that private key is readable and `ssh -Q key` lists `ssh-mldsa44-ed25519`. Windows OpenSSH 10.4 cannot verify that type.

```sh
cat ~/.ssh/id_mldsa44_ed25519.pub
cat ~/.ssh/id_ed25519.pub
```

Before signing from a tool that can't prompt for a passphrase, run `ssh-unlock -t 1h` in a login shell. See [SSH agent and optional keyring setup](.ssh/README.md#unlock-the-signing-key).

---

## WSL

### Detecting WSL inside shell scripts

```sh
if [ -f "/etc/wsl.conf" ] || [ -n "$WSL_DISTRO_NAME" ]; then
 echo "WSL detected"
else
 echo "Not WSL"
fi
```
