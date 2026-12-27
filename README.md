# Hyprland Desktop Installer

A fully themed Hyprland desktop setup for Arch Linux — inspired by Omarchy.
One script installs and configures everything from a minimal TTY Arch install.

## What's included

| Component        | App                          |
|-----------------|------------------------------|
| Compositor      | Hyprland 0.55 (Lua config)   |
| Status bar      | Waybar                       |
| Terminal        | Kitty                        |
| Editor          | Neovim + LSP + plugins       |
| App launcher    | Rofi                         |
| File manager    | yazi                         |
| Notifications   | Dunst                        |
| Session manager | wlogout                      |
| Login screen    | SDDM (retro-warm theme)      |
| Boot splash     | Plymouth (retro-warm theme)  |
| Auto-theming    | matugen + awww               |
| Lock screen     | hyprlock                     |

## Installation

**New machine, from the Arch ISO** (erases the disk you choose):

```bash
curl -L -o archpad-install.sh https://raw.githubusercontent.com/abdullahhassanjalil/archpad/master/archpad-install.sh
bash archpad-install.sh
```

**Arch already installed:**

```bash
git clone https://github.com/abdullahhassanjalil/archpad
cd archpad && bash install.sh
```

**Machine already set up, just update the configs:**

```bash
git pull && bash desktop-setup.sh --deploy-only
```

Anything replaced is backed up to `~/.config-backup-<date>` first.

## Several machines

Monitors and bars live in `dotfiles/hosts/<hostname>/` and win over the shared
copy. A hostname with no folder gets one bar on every screen and auto-detected
monitors. `bash setup-dotifles.sh` saves the current machine into its own folder.

## Auto-theming

Change your wallpaper and everything updates automatically:

```bash
# Pick a wallpaper (SUPER+W in the desktop)
~/.config/hypr/wallpaper.sh --pick

# Apply a specific wallpaper
~/.config/hypr/wallpaper.sh ~/Pictures/Wallpapers/photo.png

# Random wallpaper
~/.config/hypr/wallpaper.sh --random
```

When you change wallpaper:
- Waybar colours update
- Kitty terminal colours update
- Neovim colourscheme updates
- Hyprland window borders update
- SDDM login screen updates
- Limine bootloader updates
- Dunst notification colours update
- Rofi launcher colours update
- GTK app colours update

## Key bindings

| Keys                | Action                    |
|--------------------|---------------------------|
| SUPER + Return      | Open terminal (Kitty)     |
| SUPER + Space       | App launcher (Rofi)       |
| SUPER + E           | File manager (yazi)       |
| SUPER + W           | Change wallpaper          |
| SUPER + Q           | Close window              |
| SUPER + F           | Fullscreen                |
| SUPER + V           | Toggle floating           |
| SUPER + /           | Keybind cheatsheet        |
| SUPER + SHIFT+Q     | Session manager (wlogout) |
| SUPER + SHIFT+R     | Reload Hyprland config    |
| SUPER + Escape      | Lock screen               |
| SUPER + H/J/K/L     | Focus window              |
| SUPER + 1-9         | Switch workspace          |
| SUPER + SHIFT+1-9   | Move window to workspace  |
| Print               | Screenshot (full screen)  |
| SUPER + Print       | Screenshot (select area)  |

## Structure

```
dotfiles/
├── hypr/           Hyprland, hyprlock, wallpaper script
├── waybar/         Waybar config and style
├── rofi/           Rofi config and theme
├── kitty/          Kitty terminal config
├── nvim/           Neovim config with plugins
├── dunst/          Dunst notifications
├── wlogout/        Session manager
├── matugen/        Auto-theming templates
├── gtk-3.0/        GTK3 theme
├── gtk-4.0/        GTK4 theme
├── sddm-retro/     SDDM login theme
├── plymouth/       Plymouth boot splash
└── wallpaper/      Default wallpaper
```

## Post-install notes

- Log out and back in after install for group changes to take effect
- Add your wallpapers to `~/Pictures/Wallpapers/`
- For multi-monitor setups, edit `~/.config/hypr/host.lua`
- Full install log at `~/archpad-desktop.log`
