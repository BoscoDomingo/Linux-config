# Work device setup

Start with the [standard installation](README.md#installation). Before you make
your first work commit, complete the steps below. Run commands from `~/dotfiles`.
Keep all device settings in the Git-ignored `overrides/` directory.

## 1. Set the commit identity by repository

Keep the personal default. Use `~/repos/` for work and `~/repos/personal/`
for personal projects. Replace the example email with your work address in
both files.

`overrides/git/work.gitconfig`:

```gitconfig
[user]
    email = you@work.example
```

`overrides/jj/work.toml`:

```toml
--when.repositories = ["~/repos"]

[user]
email = "you@work.example"
```

If you need a separate signing key, set `user.signingKey` in the work Git
file. Keep the private key in `~/.ssh/`.

Both rules also match `~/repos/personal/`. Restore the personal identity there:

```sh
git config --file overrides/git/personal.gitconfig user.email "$(git config --file .gitconfig user.email)"
cp -n overrides/jj/zz-repos-personal.toml.example overrides/jj/zz-repos-personal.toml
```

Git reads `personal.gitconfig` after `work.gitconfig`. jj reads files in name
order, so keep the `zz-` prefix. If you set a work signing key, also set the
personal key in `personal.gitconfig`.

If the device requires a work default outside `~/repos/`, use
`overrides/git/local.gitconfig` and `overrides/jj/local.toml` without a path
condition. In that case, also set the personal email in `overrides/jj/personal.toml`
with `--when.repositories = ["~/dotfiles", "~/personal"]` above `[user]`.

## 2. Keep personal tools separate

Set the following line in `overrides/vars.env` so `utils` uses the personal path:

```sh
UTILS_DIR=~/repos/personal/utils
```

The next bootstrap updates the skill links but keeps the old clone. Check
`~/repos/utils` for local changes before you remove it.

If a work plugin supplies any of the same skills, add those skill directory
names to `overrides/activation/disabled-utils-skills`, one per line. Leave
the `utils_skills` step enabled so it can remove the duplicate links.

## 3. Add required tools and apply the settings

- Put extra mise tools in `overrides/mise/config.toml`.
- Put extra Homebrew packages in `overrides/brew/Brewfile.local`.
- If the device already manages a setup step, add its [activation key](Documentation/machine-overrides.md#skip-activation-steps-on-one-machine)
  to `overrides/activation/disabled`.

```sh
bash nix/bootstrap.sh
bash nix/test/verify.sh
```

## 4. Check the email before you commit

Run these commands inside each repository that uses both Git and jj:

```sh
git config user.email
jj config get user.email
```

Both must show your work email in a work project and `boscodomingob@gmail.com`
in `~/dotfiles` and `~/repos/personal/utils`. Check another personal project
under `~/repos/personal/` if available. A new `utils` clone sets its own
personal email, so it cannot confirm that the directory rules work.
