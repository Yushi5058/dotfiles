# Dotfiles

Personal dotfiles managed with **[chezmoi](https://www.chezmoi.io/)**.

- **OS**: Arch Linux (CachyOS)
- **WM**: Sway · **DM**: ly · **Editor**: Neovim · **Terminal**: Ghostty
- **Bar**: eww (Nord palette, seconds in clock)
- **Launcher**: fuzzel (`$mod+d`, fzf matching) · wofi fallback (`$mod+Shift+d`)
- **Font**: Ubuntu (UI) / Maple Mono (terminal) · **Cursor**: Nordzy · **Theme**: Nord
- **Browser**: Floorp · **DNS**: NextDNS (systemd-resolved DoT)

## Quick Start

```bash
# New machine — installs chezmoi, clones, prompts template vars, applies, installs packages
sh -c "$(curl -fsLS get.chezmoi.io)" -- init --apply \
    https://codeberg.org/yushi_61/dotfiles.git

# Existing machine, dotfiles only
git clone https://codeberg.org/yushi_61/dotfiles.git
cd dotfiles && ./scripts/install.sh
```

## Repos

`origin` is **Codeberg**; GitHub is a push mirror. Both URLs are registered in
`origin.pushurl`, so a normal `git push` lands on both hosts.

| Remote | URL |
|--------|-----|
| `origin` | `git@codeberg.org:yushi_61/dotfiles.git` |
| `github` (mirror) | `git@github.com:Yushi5058/dotfiles.git` |

Changes ship as PRs on both hosts: branch → `git push` (the pushurl covers
Codeberg + GitHub) → PRs opened with `tea` (Codeberg) and `gh` (GitHub) →
squash-merged **on Codeberg only** → `git-mirror-sync` replays the merge to
GitHub, where the PR is then closed with `gh pr close`. Merging on GitHub as
well would fork the two histories and break the non-force mirror. Changes
made in the Codeberg web UI reach GitHub the same way, via the daily
`git-mirror-sync` user timer.

Other repos use the same layout: `git mirror-setup` wires `origin` + the
GitHub push URL (idempotent, also called by the clone hook), and
`git-mirror-sync --dry-run` shows what would be mirrored.

Shorthands (global gitconfig): `cb:repo` → codeberg, `gh:repo` → github.

## Package Overview

| Category | Packages |
|----------|----------|
| WM | sway, eww, mako, swaylock, fuzzel (launcher) + wofi (fallback) |
| System | ly, earlyoom, zram-generator, pipewire, tlp, ufw, bluez/blueman |
| Dev | git, go, rust, zig, python, nodejs, lazygit, neovim (Antigravity IDE fallback), dbeaver |
| Shell | zsh + starship + zinit |
| Terminal | ghostty, bat, btop, ripgrep, yazi, zathura |
| Browser | floorp-bin |
| Virt | qemu-full + virt-manager + libvirt + swtpm (KVM) — `kali-vbox` (DFIR) + `win11` (malware lab); VMware Workstation (coursework) |
| Other AUR | rustdesk, gearlever |

Full lists: `dot_config/packages/base.txt` (pacman) and `aur.txt` (AUR). DNS = NextDNS via systemd-resolved DoT (no extra package, see [Network docs](docs/network.md)).

## Chezmoi

```bash
chezmoi add ~/.config/some/file   # manage a file
chezmoi diff / edit / apply       # review / edit / apply changes
chezmoi update                    # pull & apply from remote
chezmoi cd                        # enter source dir (commit/push from here)
```

Templated files (`machine data: email, gpg key, displays`): `dot_gitconfig.tmpl`,
`dot_config/sway/config.tmpl`, `.chezmoi.toml.tmpl`.

## Documentation

- [Fresh install](docs/fresh-install.md) — partitions, migration, bootstrap, checklist
- [Floorp](docs/floorp.md) — prefs (profile `user.js`), extensions
- [Network](docs/network.md) — NextDNS DoT + NetworkManager/iwd backend for impala
- [CodeCompanion](docs/codecompanion.md) — Gemini web proxy adapter, models, keymaps
- [Gemini proxy](docs/gemini-proxy.md) — auto-auth from Floorp, systemd service, models
- [Maintenance](docs/maintenance.md) — weekly upgrade + missed-run reminder, pacman cache cleanup, bluetooth/wifi policy
- [Tests and CI](docs/testing.md) — `./tests/run.sh`, what each check proves, self-hosted Forgejo runner + GitHub mirror workflows
