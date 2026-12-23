# dotfiles

GNU Stow packages:

| Package | What |
|---------|------|
| `common` | shell, editors, eww, veila, wallpapers, terminals, shared `.config` |
| `niri` | niri compositor config |
| `hypr` | hyprland config |
| `ly` | `/etc/ly` (stow with `sudo`, target `/`) |

```bash
./install.sh niri          # common + niri → ~
./install.sh hypr -R       # restow common + hypr
./install.sh niri --ly     # also install ly into /
```

Or manually:

```bash
stow -t ~ common niri
sudo stow -t / ly
```
