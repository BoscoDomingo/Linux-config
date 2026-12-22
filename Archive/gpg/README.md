# Archived GPG signing and SSH authentication

The [current setup](../../.ssh/README.md) uses OpenSSH. Bootstrap does not
install these files. The script is outside `PATH` and runs only on request.

## Restore the old setup

Review [gpg-setup](gpg-setup) and [gpg-agent.conf](gpg-agent.conf) first.
The script can replace your agent config, import a private `.asc` key, set
owner trust and restart the agent. Only grant ultimate trust to your own
verified key. Keep private keys outside the repository.

```sh
bash ~/dotfiles/Archive/gpg/gpg-setup
```

The script does not change Git or Jujutsu signing settings. If you linked
the old `~/dotfiles/gpg-agent.conf`, update that link to the archived file.

## Manual setup

Import the key and check its fingerprint before using `trust` in the key editor:

```sh
gpg --import /path/to/secret_key.asc
gpg -K --keyid-format=long
gpg --edit-key YOUR_FINGERPRINT
```

For SSH authentication, find the keygrip of the authentication subkey (`[A]`)
and add it to `~/.gnupg/sshcontrol` on its own line. The archived config enables
SSH support. Restart the agent, then select its socket in the current shell:

```sh
gpg --list-keys --with-keygrip YOUR_FINGERPRINT
gpgconf --kill gpg-agent
gpgconf --launch gpg-agent
export GPG_TTY="$(tty)"
export SSH_AUTH_SOCK="$(gpgconf --list-dirs agent-ssh-socket)"
ssh-add -L
```

The normal login profile selects OpenSSH. The exports above last only for
this shell. Restarting the agent clears cached passphrases.

## Terminal prompts and WSL

Use `pinentry` for a terminal UI or install `pinentry-tty` with `sudo apt install
pinentry-tty` or `brew install pinentry-tty`. Set one `pinentry-program` path
in `~/.gnupg/gpg-agent.conf`. See the [config](gpg-agent.conf) for examples.

WSL can run GPG entirely in Linux. Gpg4win is optional for native Windows use.

- [Signing in WSL with VS Code](https://www.39digits.com/signed-git-commits-on-wsl2-using-visual-studio-code)
- [Signed Git commits on Windows and WSL 2](https://blog.codeminer42.com/securing-git-commits-on-windows-10-and-wsl2/)
- [GPG on Windows](https://blog.nathanv.me/posts/gpg-windows/)
- [Importing Linux keys into Windows](https://emerle.dev/2020/08/21/git-signed-commits-in-windows-and-wsl/)
- [Unsafe permissions on the GPG home directory](https://gist.github.com/oseme-techguy/bae2e309c084d93b75a9b25f49718f85)
- [Inappropriate ioctl for device](https://github.com/keybase/keybase-issues/issues/2798)
