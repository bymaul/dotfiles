# dotfiles

Minimal Hyprland desktop.

![screenshot](screenshot.png)

## Setup

```sh
git clone https://github.com/bymaul/dotfiles ~/dotfiles
cd ~/dotfiles
sudo pacman -S --needed - < pkglist.txt
curl -fsSL https://herdr.dev/install.sh | sh  # multiplexer, not in Arch repos
./install.sh
```

## Install

`./install.sh` symlinks into `$HOME`; safe to re-run.

- Categories: `core` (hypr, quickshell, zsh, starship, herdr, git, foot, bin), `extras` (bat, btop, fastfetch, lazygit, nvim, yazi).
- Flags: `--dry-run`, `--verify`, `--backup`, `--no-plugins`, `--no-hooks`, `-y/--yes`, `--remove`, `--category core|extras`; narrow with `--category core` or `./install.sh nvim`.
- Another checkout: run `./install.sh` to switch links, then restart Quickshell.

## Local extensions

- `~/.config/zsh.d/*.zshenv`: env fragments sourced by `.zshenv`.
- `~/.config/zsh.d/*.zsh`: fragments sourced at end of `.zshrc`.
- `~/.config/dotfiles/hooks/install.d/*`: executable hooks run sorted after install/theming (failures warn); `--no-hooks` skips.

## Theming

```sh
theme list                  # presets + active
theme set ember             # apply preset
theme set wallpaper         # from wallpaper (matugen)
theme set wallpaper --image ~/Pictures/wall.jpg
theme apply                 # re-render saved
```

Presets: Vague, Ember (dark/soft/light), Kanso (Ink/Pearl); `colorscheme` in `~/.local/share/quickshell/settings.json` renders to `~/.local/state/quickshell/palette.json` for Quickshell; add presets as JSON in `theme/palettes/`. GTK/Qt/xsettingsd follow; foot/herdr/Hyprland reload now; btop/yazi/lazygit/nvim next launch.

## Notes

- Nerd Font needed; `starship` installs on first `zsh` run.
- herdr: `herdr` attaches, `h` jumps to workspace.
- Settings popup: power, display scale, theming; lid-close via `quickshell/scripts/power-logind --apply` or Settings (reloads logind, no reboot).
- Screenshots: `Print` area, `Ctrl + Print` full, `Shift + Print` window to `~/Pictures/Screenshots`.
- Recording: `Alt + Print` audio menu for focused monitor; press again or click bar indicator to stop. Saves to `~/Videos/Recordings`; prompts to open/delete.
- Hyprland config: `hypr/hyprland.lua`.
- ASUS: `sudo pacman -S asusctl` for Quiet/Balanced/Performance + charge limit.
