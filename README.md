# dotfiles

CachyOS + [Niri](https://github.com/YaLTeR/niri) or [Umbriel](https://github.com/noctalia-dev/umbriel) + [Noctalia](https://docs.noctalia.dev), managed with [chezmoi](https://www.chezmoi.io).

![desktop](https://raw.githubusercontent.com/robinsmith-source/dotfiles/screenshots/screenshot.png)

## What's inside

| Config | Notes |
| --- | --- |
| [niri](home/dot_config/niri) | Split into `cfg/*.kdl`; outputs and input are templated per machine |
| [umbriel](home/dot_config/umbriel) | Alternative compositor, installed alongside niri. Split into `cfg/*.toml`; outputs and input are templated per machine. Pick it from the login screen; `umbriel config validate` checks it |
| [noctalia](home/dot_config/noctalia) | Bar, widgets, wallpaper; generates the Neovim colorscheme via matugen |
| [nvim](home/dot_config/nvim) | LazyVim + base16, themed from the current wallpaper |
| [fish](home/dot_config/fish) | On top of the CachyOS fish config |
| [alacritty](home/dot_config/alacritty), [zed](home/dot_config/zed), [btop](home/dot_config/btop), [fastfetch](home/dot_config/fastfetch) | |
| [git](home/dot_gitconfig.tmpl) | SSH-signed commits via the Bitwarden SSH agent |

Press `Mod+Shift+Esc` in niri or umbriel for the full keybind overlay.

## Install

```bash
sh -c "$(curl -fsLS https://get.chezmoi.io)" -- init --apply git@github.com:robinsmith-source/dotfiles.git
```

chezmoi prompts for your git name/email once. Then it:

1. installs the Bitwarden CLI (`bw`) if missing, so templates can read secrets
2. offers to install missing packages from [`packages.yaml`](home/.chezmoidata/packages.yaml)
   (first run, and again whenever that file changes), and to uninstall packages that were
   removed from it since the last run (remembered in `~/.local/state/chezmoi/packages.txt`)
3. installs the pre-commit hooks for this repo
4. validates the niri, noctalia and umbriel configs after every apply

## Machines

Differences are handled in `.tmpl` files via chezmoi data:

- **`.laptop`**: true when the hostname is `goblin`. Switches monitor layout, keyboard layout
  (`de,us`), focus behaviour and installs the `laptop` packages instead of the `desktop` ones.

## Daily use

```bash
chezmoi edit ~/.config/niri/cfg/keybinds.kdl   # edit the source, not the target
chezmoi diff                                   # preview
chezmoi apply                                  # deploy
chezmoi add ~/.config/foo/bar.conf             # start tracking a file
chezmoi update                                 # pull + apply + install new packages
sudo pacman -Syu                               # upgrade installed packages
```

To add a package, put it in a group in `packages.yaml`: under `all` for every machine, or under
`desktop` / `laptop` for one. Group names are only labels. The install script takes each
package from the repos (Arch or CachyOS) if it is there, and from the AUR otherwise.

## Screenshot

The image above lives on the `screenshots` branch. Run `scripts/screenshot.sh` to open a demo
workspace (nvim, fastfetch, btop, luciole) on `DP-1`, capture it and print the file path. Once you are happy
with it, `scripts/screenshot.sh --publish` force-pushes that image to the branch.

## Secrets

This repo is public, so no secrets are stored in it. They live in Bitwarden and are filled in
when chezmoi applies:

- **Tokens and passwords**: reference the Bitwarden item from a `.tmpl` file. chezmoi unlocks
  `bw` automatically when a template needs it.

  ```toml
  # home/dot_config/example/config.toml.tmpl
  api_token = {{ (bitwarden "item" "Example API").login.password | quote }}
  ```

- **SSH keys**: never touch disk. The Bitwarden SSH agent serves them for SSH and commit signing.

gitleaks blocks commits that look like they contain a secret, just in case.

## Checks

- **pre-commit** (local + CI): gitleaks, shellcheck, shfmt, stylua, YAML/TOML/JSON sanity
- **CI** also runs gitleaks + trufflehog over the full history, luacheck, and a clean
  `chezmoi apply` in an Arch container that validates niri, noctalia, fish, the rendered
  install script and all package names; a second job validates the umbriel config in a
  CachyOS container
- **Renovate** bumps pre-commit hooks and GitHub Actions weekly
