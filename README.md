# NixOS setup

This repository manages NixOS hosts with flakes and Home Manager.

## Structure

- `flake.nix`
  - host registry and shared user defaults
- `modules/nixos/`
  - reusable NixOS modules
- `hosts/<hostname>/`
  - machine-specific NixOS config
- `home/default.nix`
  - reusable Home Manager config
- `home/fumi.nix`
  - compatibility wrapper for the current user
- `dotfiles/`
  - application config files
- `assets/`
  - static assets such as wallpapers

## Rebuild on current machine

```bash
cd ~/nix-config
sudo nixos-rebuild switch --flake .#$(hostname)
```

Or explicitly:

```bash
sudo nixos-rebuild switch --flake .#fumi-main
```

## Hyprland monitor shortcuts

| Input | Action |
| --- | --- |
| Super + Left / Right | Focus the monitor to the left / right |
| Super + Shift + Left / Right | Move the active window to the monitor to the left / right |
| Super + Ctrl + Left / Right | Focus the window to the left / right |
| Super + Shift + wheel up / down | Focus the monitor to the left / right |
| Super + left-button drag | Move a window, including across monitors |
| Super + wheel up / down | Switch to the previous / next workspace |

Moving the pointer over a window also focuses it (`follow_mouse = 1`).
Monitor directions follow the configured display positions (`monitor=,preferred,auto,1`).
These bindings use Hyprland's [dispatchers](https://wiki.hypr.land/0.52.0/Configuring/Dispatchers/)
and [mouse bindings](https://wiki.hypr.land/0.52.0/Configuring/Binds/#mouse-binds).

Each monitor's Waybar lists only the workspaces assigned to that monitor
(`all-outputs = false`). The workspace currently visible on each monitor has a
green underline; the workspace receiving keyboard input has a brighter glow.
Workspace buttons follow their monitor assignment when workspaces move between
monitors. See Waybar's [Hyprland workspaces documentation](https://github.com/Alexays/Waybar/wiki/Module:-Hyprland#workspaces).

After editing these repository files, apply them with the rebuild command above.
If the running session has not picked up the new configuration, run `hyprctl reload`.
For Waybar changes, restart Waybar after rebuilding (or log out and back in).

## Bluetooth menu

Click the Bluetooth icon in Waybar to open a compact menu below the icon.
The popup shows connected devices first, followed by disconnected paired devices.
It only displays status. Click the icon again, click outside the popup on any
monitor, or press Escape to close it. Clicking a status row keeps it open.
Device lists are
queried once each, without waiting for a separate query for every device.
Right-click the icon to open Blueman settings for pairing and connection changes.

After rebuilding, restart Waybar (or log out and back in) to apply the changes.
The Bluetooth service is enabled on hosts that include
`modules/nixos/bluetooth-audio.nix`.

## Add a new machine

Replace `<new-host>` with the new machine name.

```bash
git clone <repo-url> ~/nix-config
cd ~/nix-config
mkdir -p hosts/<new-host>
sudo nixos-generate-config --dir ./hosts/<new-host>
```

Replace the generated `hosts/<new-host>/default.nix` with a small host file:

```nix
{ hostName, ... }:

{
  networking.hostName = hostName;
}
```

Register the host in `flake.nix`:

```nix
hosts = {
  fumi-main = {
    modules = [
      ./modules/nixos/bluetooth-audio.nix
    ];
  };

  fumi-no-nixos = { };

  <new-host> = { };
};
```

If the new machine needs host-specific modules, add them under `modules`:

```nix
<new-host> = {
  modules = [
    ./modules/nixos/bluetooth-audio.nix
  ];
};
```

If the new machine should use another Linux architecture or user:

```nix
<new-host> = {
  system = "aarch64-linux";
  user = {
    username = "alice";
    fullName = "Alice";
    gitName = "Alice";
    gitEmail = "alice@example.com";
  };
};
```

Commit the new files. Flakes only see tracked files.

```bash
git add flake.nix hosts/<new-host>
git commit -m "Add host <new-host>"
```

Apply the configuration:

```bash
sudo nixos-rebuild switch --flake .#<new-host>
```

## Notes

`hardware-configuration.nix` is machine-specific. Generate it on each PC and do not copy it from another machine.

Shared NixOS settings live in `modules/nixos/common.nix`. Optional shared features, such as Bluetooth audio, live in separate modules so each host can opt in.

Home Manager receives `username`, `homeDirectory`, `gitName`, and `gitEmail` from `flake.nix`. Dotfiles should avoid hard-coded `/home/<user>` paths; generate those files from Home Manager when a path depends on the user.

If Home Manager reports that a file would be clobbered, this repo uses:

```nix
home-manager.backupFileExtension = "bak";
```
