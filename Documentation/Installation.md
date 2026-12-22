# Installation

Use the standard setup on all devices. On a work device, also complete the
[work device checklist](Work_Devices.md) after installation.

## Prerequisites

- Use an account with `sudo` access on Ubuntu. On Arch, start as root.
- The [Nix configuration](../nix/flake.nix) assumes the username `bosco` and
  the checkout path `~/dotfiles`. If either differs, see the [Nix setup notes](../nix/README.md#try-it)
  before you run the installer.
- Install VS Code or Grok Build (Cursor) if you use the editor settings. You only need a
  private GPG key in `.asc` format for the [legacy GPG setup](../README.md#gpg-commit-signing-and-authentication-deprecated).

## New device

Choose one procedure below. The same commands apply to WSL. Each script
installs the system prerequisites and runs [the Nix bootstrap](../nix/bootstrap.sh),
which installs Nix and activates the pinned Home Manager configuration.

### Arch

Run the [Arch installer](../Arch/run_arch.sh) as root. Enter the target username
when prompted. The script runs the Nix bootstrap as that user.

```sh
pacman -Syu --needed git &&
  git clone https://github.com/BoscoDomingo/Linux-config.git &&
  bash Linux-config/Arch/run_arch.sh
```

### Ubuntu

Run the [Ubuntu installer](../Ubuntu/run_ubuntu.sh) as your normal user.

```sh
sudo apt-get update && sudo apt-get install -y git &&
  git clone https://github.com/BoscoDomingo/Linux-config.git ~/dotfiles &&
  bash ~/dotfiles/Ubuntu/run_ubuntu.sh
```

## Existing installation

To apply changes from your checkout, run this command as your normal user:

```sh
bash ~/dotfiles/nix/bootstrap.sh
```

The script detects the host. To override it, set `HOST` to `arch`, `arch-wsl`,
`cachyos`, `ubuntu` or `macbook`. For example:

```sh
HOST=ubuntu bash ~/dotfiles/nix/bootstrap.sh
```

## Verify the installation

```sh
bash ~/dotfiles/nix/test/verify.sh
```

See the [Nix cheatsheet](./Nix_cheatsheet.md) for updates and
rollback, or the [tool ownership guide](./archive/Nix_exploration.md)
to check which package manager installs a tool.
