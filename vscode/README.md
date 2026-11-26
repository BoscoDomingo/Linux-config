# VS Code / Cursor settings

**For VS Code the built-in settings sync should work well enough**.

For Cursor, the settings sync is not available and thus more manual management is needed.

## Automated setup

Probably the best way to go about it is to ensure VS Code is correctly set up and synced in the source machine, install it and download the settings on the target machine, and then import the VS Code setup to Cursor.

## Semi-automated setup

Use the built-in Profile Manager to export files. However, it may not work perfectly (as of 2025-04 the extensions importer is broken).

## Windows

```powershell
# Cursor
$LinuxConfigPath = "\\wsl.localhost\archlinux\home\bosco\dotfiles"
mv "~\AppData\Roaming\Cursor\User\settings.json" "~\AppData\Roaming\Cursor\User\settings.backup.json"
mv "~\AppData\Roaming\Cursor\User\keybindings.json" "~\AppData\Roaming\Cursor\User\keybindings.backup.json"
mv "~\.cursor\extensions\extensions.json" "~\.cursor\extensions\extensions.backup.json"
New-Item -Path "~\AppData\Roaming\Cursor\User\settings.json" -ItemType SymbolicLink -Value "$LinuxConfigPath\vscode\settings.json"
New-Item -Path "~\AppData\Roaming\Cursor\User\keybindings.json" -ItemType SymbolicLink -Value "$LinuxConfigPath\vscode\keybindings.json"
New-Item -Path "~\.cursor\extensions\extensions.json" -ItemType SymbolicLink -Value "$LinuxConfigPath\vscode\extensions-cursor.json"

# VS Code
$LinuxConfigPath = "\\wsl.localhost\archlinux\home\bosco\dotfiles"
mv "~\AppData\Roaming\Code\User\settings.json" "~\AppData\Roaming\Code\User\settings.backup.json"
mv "~\AppData\Roaming\Code\User\keybindings.json" "~\AppData\Roaming\Code\User\keybindings.backup.json"
New-Item -Path "~\AppData\Roaming\Code\User\settings.json" -ItemType SymbolicLink -Value "$LinuxConfigPath\vscode\settings.json"
New-Item -Path "~\AppData\Roaming\Code\User\keybindings.json" -ItemType SymbolicLink -Value "$LinuxConfigPath\vscode\keybindings.json"
```

To let Biome parse these commented `.json` files outside this repo, also set up the global Biome config symlink documented under [Dotfiles in `Windows-config`](https://github.com/BoscoDomingo/Windows-config#dotfiles).

## Linux

```sh
# Cursor
$LinuxConfigPath = "~/dotfiles"
mv ~/.config/Cursor/User/settings.json ~/.config/Cursor/User/settings.backup.json
mv ~/.config/Cursor/User/keybindings.json ~/.config/Cursor/User/keybindings.backup.json
ln -s $LinuxConfigPath/vscode/settings.json ~/.config/Cursor/User/settings.json
ln -s $LinuxConfigPath/vscode/keybindings.json ~/.config/Cursor/User/keybindings.json
ln -s $LinuxConfigPath/vscode/extensions-cursor-wsl.json ~/.cursor-server/extensions/extensions.json

# VS Code
LinuxConfigPath="~/dotfiles"
mv ~/.config/Code/User/settings.json ~/.config/Code/User/settings.backup.json
mv ~/.config/Code/User/keybindings.json ~/.config/Code/User/keybindings.backup.json
ln -s $LinuxConfigPath/vscode/settings.json ~/.config/Code/User/settings.json
ln -s $LinuxConfigPath/vscode/keybindings.json ~/.config/Code/User/keybindings.json
```

## Exporting and importing extensions

This exports the raw list, with no mention of which are enabled. It's a more crude approach than using the files mentioned above.

In source machine:

```sh
cursor --list-extensions > ./vscode/extensions.list
```

In target machine:

```sh
cat ./vscode/extensions.list | xargs -n 1 cursor --install-extension
```

## Using VSIX

If an extension doesn't work but you have access to the VSIX file, simply uninstall the extension and install it from the VSIX file.