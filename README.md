# dotfiles

macOS dev environment. Repo **is** `~/.config`.

## Layout

| Path | Purpose |
|---|---|
| `fish/` | Shell — completions, env, theme (Catppuccin Macchiato) |
| `ghostty/` | Terminal — settings, Catppuccin themes |
| `nvim/` | Editor — lazy.nvim, telescope, treesitter |
| `opencode/` | AI assistant — agents, commands, skills |
| `starship.toml` | Prompt — Catppuccin palettes (mocha, macchiato, frappe, latte) |
| `.editorconfig` | Whitespace, charset, line endings |

## Bootstrap

```sh
git clone git@github.com:urban365/dotfiles.git ~/.config
```

No symlinks needed — repo is the config dir.

## Theme

Starship uses `catppuccin_macchiato` by default. Switch palette:

```sh
sed -i '' "s/palette = 'catppuccin_macchiato'/palette = 'catppuccin_latte'/" ~/.config/starship.toml
```
