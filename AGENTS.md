# Linux dotfiles

## Before editing

- **Investigation:** Report the root cause and fix options. Wait for approval before editing unless the user explicitly requested a fix.
- **Unclear scope:** Ask whether the fix belongs on this device only or in the shared dotfiles.

## Nix Home Manager

For setup or updates, read the [README](README.md) and [installation guide](Documentation/Installation.md).
For work devices, read the [work setup guide](Documentation/WorkSetup.md).

Before adding a tool, check [tool ownership](Documentation/archive/Nix_exploration.md#51-tool-ownership) to choose between Nix, mise and Homebrew.
For mise, prefer `latest`.
If a tool requires a pinned version, use the commit SHA if possible, or full version path (e.g. `/1.0.1/`).

Keep each affected Home Manager module in sync with the change:

- Dotfile symlinks: [dotfiles.nix](nix/home/dotfiles.nix)
- Nix packages: [packages.nix](nix/home/packages.nix)
- Frameworks fetched with Git or curl: [tools.nix](nix/home/tools.nix)
- Documentation: [Documentation](Documentation), [README](README.md)

Verify that each affected symlink resolves to the intended file in this checkout.
For Windows apps that use WSL, including VS Code and Grok Build (Cursor), check both sides.

## Shell startup

Before editing `.profile`, `.shellrc`, `.zshrc` or `.bashrc`, use the [shell startup diagram](README.md#shell-configuration) to choose the right layer.

Keep agent detection in `.shellrc`. Add a short comment explaining why each change is needed.

AI Agent sessions must load only `.profile` and activate direnv and mise.

## Agent configuration

Agents can automatically load skills, rules and settings from root-level directories like `.agents/`, `.claude/` and `.cursor/`.
Keep their contents local to this repository.

Keep user-wide settings in `AI/` or the application's `.config/` directory. Develop tools in their source repositories, including `BoscoDomingo/utils`. This repo selects, installs and updates them. See the [ownership decision](Documentation/decisions/2026-12-22_consume-ai-tools.md).

## Commits

Before committing with Git or jj, verify the repository-local identity.
It should never be a work-associated account.
