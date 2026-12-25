# SSH notes (Jujutsu/Git)

This folder only tracks SSH client config used by this dotfiles repo.

## Why a wrapper is needed

- By default, `jj` does not reliably surface SSH key passphrase prompts the same way Git does.
- For SSH commit signing, `jj` calls the configured signing program directly.
- The `ssh-sign` wrapper ensures the signing key is present in the SSH agent before calling `ssh-keygen`.
- If the key is not loaded, the wrapper runs `ssh-add` and prompts once (then agent cache is reused).

## Wrapper behavior

- Uses `~/.ssh/id_mldsa44_ed25519` when `ssh -Q key` lists `ssh-mldsa44-ed25519`, that private key is readable, and `.ssh/allowed_signers` contains its public key.
- Uses `~/.ssh/id_ed25519` otherwise. Windows OpenSSH 10.4 does not list `ssh-mldsa44-ed25519`, so that case stays on Ed25519. The Ed25519 lines in `allowed_signers` stay.
- Starts an agent if none is reachable.
- Adds the chosen private key only when that public key is missing from the agent.
- Uses `/dev/tty` for interactive passphrase prompts when available.

## Unlock the signing key

Run [`ssh-unlock`](../scripts/ssh-unlock) in a login shell with a running SSH agent. `ssh-sign --print-key-path` shows the selected private key path; the matching `.pub` file is required.

- `ssh-unlock` loads the key with the agent's default lifetime. If already loaded, its expiry stays unchanged.
- `ssh-unlock -t 1h` loads or reloads the key for one hour, resetting any previous expiry.
- `ssh-unlock --lock` removes only the selected key from the agent. Neither removal nor expiry deletes the saved passphrase, so `ssh-unlock` can load the key again.

### Optional keyring setup

Home Manager installs `secret-tool` via `libsecret`. With a Secret Service keyring available, run once per key and enter the passphrase at the prompt:

```sh
key=$(ssh-sign --print-key-path) &&
info=$(ssh-keygen -E sha256 -lf "$key.pub") &&
fingerprint=$(printf '%s\n' "$info" | awk 'NR == 1 { print $2 }') &&
secret-tool store --label="SSH signing key $fingerprint" \
  application ssh-unlock fingerprint "$fingerprint"
```

`ssh-unlock` tries the OS keyring for up to five seconds. If the tools are missing, lookup fails or the passphrase is rejected, it reports the fallback and prompts in the terminal without saving your input. `ssh-sign` itself does not query the keyring.

## GitHub fetches and pushes

Use an HTTPS remote for a public GitHub repo. Git and `jj` can fetch without
an SSH key. The `pushInsteadOf` rule in `.gitconfig` selects SSH for pushes
unless the remote has an explicit push URL. Signing still uses SSH.

To switch an existing public repo, run `jj git remote set-url origin https://github.com/OWNER/REPO.git`.
Check both URLs with `git remote -v`. For private repos, use an SSH remote
such as `git@github.com:OWNER/REPO.git` to keep SSH authentication for reads.

## Related files

- `.ssh/config` -> `AddKeysToAgent yes` only. Ubuntu 24.04 OpenSSH 9.6 reads this file and rejects `mlkem768x25519-sha256` in it.
- `.profile` -> stable `SSH_AUTH_SOCK` (`~/.ssh/agent/agent.sock`) + agent startup logic. When `~/.nix-profile/bin/ssh` exists, `GIT_SSH_COMMAND` uses that client and prepends `mlkem768x25519-sha256` to its default key-exchange list. Otherwise Git uses `ssh` with no key-exchange override.
- `.config/jj/config.toml` -> `signing.key` stays `~/.ssh/id_ed25519`. The Windows scope stays `~/.ssh/id_ed25519.pub`. `signing.backend = "ssh"`, `backends.ssh.program = "ssh-sign"`.
- `.gitconfig` -> `user.signingKey` stays the existing Ed25519 `key::` value. `gpg.ssh.program = ssh-sign`.
- `scripts/ssh-sign` -> wrapper script in this repo. `.profile` puts `$DOTFILES_REPO/scripts` on PATH directly (no symlink, see `nix/home/dotfiles.nix`)

## Non-login shells

Git and jj find `ssh-sign` through PATH, so the shell must load `.profile`.
Tools that run `bash --noprofile` (for example `wsl.exe -d archlinux -- bash --noprofile -lc ...`
from Windows) do not get the wrapper on PATH or `SSH_AUTH_SOCK`. Load `.profile` first:

```sh
. "$HOME/.profile" && git commit ...
```

Do not hard-code the wrapper path in other tools. The old `~/.local/bin/scripts` link was removed.

## Quick checks

```sh
# Confirm jj is configured to use the wrapper
jj config list | rg '^signing\.backends\.ssh\.program'

# Confirm your key/agent state
ssh-add -L
ssh-add -l
echo "$SSH_AUTH_SOCK"

# Smoke-test the wrapper directly
tmp=$(mktemp) && printf test > "$tmp" && ssh-sign -Y sign -f ~/.ssh/id_ed25519.pub -n git "$tmp" && rm -f "$tmp" "$tmp.sig"
```

If prompts return unexpectedly, first confirm the key is listed in `ssh-add -L` and the shell is using the expected `SSH_AUTH_SOCK`.
