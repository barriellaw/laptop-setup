# Laptop setup spec: reproduce the `ubuntu-pc` desktop environment

**Audience:** a Claude Code agent running on the owner's Ubuntu laptop, with sudo, that has never seen the desktop.
**Source machine:** `ubuntu-pc` (audited 2026-11-14).
**This folder:** `~/laptop-setup/` containing this spec, `files/` (config to install) and `inventory/` (raw lists from the desktop).

If this folder is not on the laptop yet, the owner copies it over the tailnet from the laptop:

```bash
scp -r barriella@ubuntu-pc:~/laptop-setup ~/
```

(Tailscale must be up on the laptop first. See Phase 6. A USB stick works too.)

## How to work through this

- Go phase by phase, in order. Later phases depend on earlier ones.
- Every phase has a **Check**. Do not move on until it passes, or you have told the owner why it does not.
- Commands are written to be safe to re-run. Before installing anything, check whether it is already there.
- **Never overwrite an existing laptop file without backing it up first** (`cp -a file file.bak-$(date +%F)`).
- Stop and ask the owner at every step marked **ASK**. Collect the **MANUAL** steps and present them as a list; they involve logins or secrets that only the owner can do.
- No secrets are in this bundle. Do not try to fetch any from the desktop.

## 1. Summary of the source machine

- HP ENVY desktop, Intel i7-14700, integrated graphics only (UHD 770), amd64.
- Ubuntu 24.04.5 LTS (noble), HWE kernel, KDE Plasma 5.27 on X11, SDDM login manager, bash.
- Primary use: full-stack Rust development of a private project (Klosetly), using Docker, Node, Python, Terraform, AWS and Android Studio, with Claude Code as the main tool.
- Storage is machine-specific: root on a 267 GB ext4 partition, a 3.1 TB btrfs data volume at `/mnt/data`, a USB backup disk and a NAS. None of this layout applies to the laptop.
- It also hosts always-on Docker services and a self-hosted GitHub Actions runner. The laptop does not get these (see section 5).

## 2. Decisions already made by the owner

| Topic | Decision |
|---|---|
| Dev scope | Full dev toolchain (Rust, Node, Python, Docker, CLIs, editors). **No** GitHub Actions runner. |
| Services | Laptop uses the desktop's services over Tailscale. **No** local copies, **no** backup jobs, **no** nightly push/report jobs. Only the weekly upgrade script and the `update` shell function are carried over. |
| Desktop | Same KDE look as the desktop, adapted to the laptop's screen and touchpad. |

### Phase 0: learn the laptop first (do this before anything else)

```bash
lsb_release -ds; uname -r; dpkg --print-architecture
echo "user=$USER home=$HOME desktop=$XDG_CURRENT_DESKTOP session=$XDG_SESSION_TYPE"
lsblk -o NAME,SIZE,FSTYPE,MOUNTPOINT | grep -v loop; df -h /
lspci | grep -iE 'vga|3d'; free -h | sed -n 2p
hostnamectl | grep -E 'Chassis|Hardware'
plasmashell --version 2>/dev/null; systemctl is-active sddm gdm3 2>/dev/null
ls /sys/class/power_supply/
```

Adapt the rest of this spec to what you find:

- **Architecture is not amd64:** stop and tell the owner. Several vendor packages here are amd64 only.
- **Ubuntu release is not 24.04 (noble):** the bundled apt source files name `noble`. Replace the codename where the vendor publishes one for the laptop's release, and check each vendor still supports it. Package names in `inventory/apt-manual.txt` may differ.
- **Username is not `barriella`:** several files hard-code `/home/barriella`. Find them with `grep -rl /home/barriella ~/laptop-setup/files` and substitute when installing.
- **Free disk under about 80 GB:** **ASK** before installing Android Studio, VirtualBox, Steam and the nightly Rust toolchain. A full Klosetly build tree alone needs tens of GB.
- **Plasma 6 instead of Plasma 5:** see the notes in Phase 13.
- **A discrete GPU (NVIDIA/AMD):** the desktop has none, so there is nothing to copy. **ASK** the owner before installing proprietary drivers.

## 3. Setup phases

### Phase 1: base system

```bash
sudo apt update && sudo apt full-upgrade -y
sudo apt install -y curl wget git ca-certificates gnupg apt-transport-https software-properties-common build-essential
sudo timedatectl set-timezone America/New_York
```

Locale on the desktop is `en_US.UTF-8`. `files/shell/pam_environment` holds the per-category locale overrides; install it as `~/.pam_environment` only if the owner wants the same regional formats.

**Check:** `timedatectl show -p Timezone --value` prints `America/New_York`; `locale | head -1` prints `LANG=en_US.UTF-8`.

### Phase 2: third-party apt sources

The exact source definitions and their public signing keys from the desktop are in `files/apt/`. They are public keys, not secrets.

```bash
cd ~/laptop-setup/files/apt
sudo install -d -m 755 /etc/apt/keyrings
sudo install -m 644 etc-apt-keyrings/*   /etc/apt/keyrings/
sudo install -m 644 usr-share-keyrings/* /usr/share/keyrings/
for f in sources.list.d/*; do
  [ -e "/etc/apt/sources.list.d/$(basename "$f")" ] || sudo install -m 644 "$f" /etc/apt/sources.list.d/
done
sudo apt update
```

Sources included: Docker, Brave, Google Chrome, VS Code, GitHub CLI, HashiCorp, Tailscale, Google Cloud SDK, Microsoft prod (PowerShell), WezTerm, Trivy, gierens (eza), VirtualBox, Teams for Linux, Devolutions Remote Desktop Manager, Claude Desktop, Mozilla, Inkscape PPA.

Pitfalls:
- If `apt update` reports a key error for one source (keys do rotate), remove that one file and re-add the repository using the vendor's current official instructions. Do not disable signature checking.
- If the laptop already has a source for the same repo under a different filename, keep the laptop's and skip the bundled one, or apt will warn about duplicates.

**Check:** `sudo apt update` finishes with no `NO_PUBKEY`, `EXPKEYSIG` or duplicate-source warnings.

### Phase 3: apt packages

`inventory/apt-manual.txt` is every package marked manually installed on the desktop (194 lines). It includes base-system packages that the laptop already has, and packages that belong to later phases. Install the list below now; use the inventory to diff afterwards.

```bash
# CLI and shell tools
sudo apt install -y bat btop eza ripgrep jq just tmux vim zoxide ncdu nnn lf cloc \
  neofetch net-tools nfs-common openssh-server shellcheck secure-delete sl yad xvfb \
  putty-tools rpm looptools googler pipx python3-pip python3-venv python3-dev npm \
  libffi-dev mold postgresql-client pandoc weasyprint ffmpeg btrfs-progs \
  apparmor-utils apparmor-profiles flatpak

# Dev tools from the third-party sources
sudo apt install -y gh terraform trivy google-cloud-cli powershell code wezterm kitty git-cola

# Desktop apps
sudo apt install -y brave-browser google-chrome-stable claude-desktop libreoffice \
  libreoffice-help-en-us inkscape vlc gedit gnome-terminal hardinfo rpi-imager \
  teams-for-linux remotedesktopmanager tailscale

# Fonts and input methods
sudo apt install -y fonts-firacode fonts-noto-color-emoji fonts-liberation fonts-freefont-ttf \
  fonts-ipafont-gothic fonts-wqy-zenhei fonts-tlwg-loma-otf fonts-unifont \
  ibus-table-cangjie3 ibus-table-cangjie5 ibus-table-cangjie-big
```

Notes:
- `sccache` and `rclone` are installed on the desktop as user binaries, not from apt. See Phase 8.
- On Ubuntu, `bat` installs as `batcat`. The desktop has `~/.local/bin/bat -> /usr/bin/batcat`. Recreate it: `mkdir -p ~/.local/bin && ln -sf /usr/bin/batcat ~/.local/bin/bat`. The `cat` alias in `bash_aliases` depends on it.
- **ASK** before installing these heavier or optional items, and install only what the owner confirms: `virtualbox-7.2`, `steam-installer` and `mangohud` (gaming), `docker-desktop` (the desktop has it installed but uses plain Docker Engine; recommended: skip).

**Check:** `for c in bat eza rg jq just tmux zoxide gh terraform trivy gcloud pwsh code wezterm kitty brave-browser; do command -v $c >/dev/null || echo "missing $c"; done` prints nothing.

### Phase 4: apps installed from vendor `.deb` downloads

These are not in any apt repository on the desktop. Download the current amd64 `.deb` from each vendor's official site and install with `sudo apt install ./file.deb`. Desktop versions are in `inventory/apt-local-debs-versions.txt` for reference; newer is fine.

| App | Package name | Where |
|---|---|---|
| Obsidian | `obsidian` | obsidian.md |
| Proton Mail | `proton-mail` | proton.me |
| Proton Pass | `proton-pass` | proton.me |
| Zoom | `zoom` | zoom.us |
| RustDesk client | `rustdesk` | rustdesk.com / its GitHub releases |
| RealVNC Viewer | `realvnc-rvncconnect-viewer` | realvnc.com |
| Stirling-PDF desktop app | `stirling-pdf` | stirlingpdf.com |
| ArtCraft launcher | `artcraft-launcher` | package homepage is `https://github.com/storytold/craft-launcher` |

The ArtCraft launcher is what installs and updates the rest of the "craft" suite on the desktop (`anicraft art-craft cadcraft craft-anything deckcraft designcraft effectcraft figcraft filmcraft gridcraft lightcraft mailcraft materialcraft pdfcraft photocraft solidcraft soundcraft texturecraft vectorcraft wordcraft`). **ASK** the owner which of those they actually want on the laptop, then install them through the launcher.

The Stirling-PDF desktop app on the desktop runs in self-hosted mode against a server at `127.0.0.1:8080` on the desktop. On the laptop, point it at the desktop over the tailnet. That server is bound to localhost on the desktop, so **ASK** the owner whether to expose it to the tailnet (for example with `tailscale serve` on the desktop) or to skip Stirling-PDF on the laptop.

If you cannot confirm an official download URL for an app, do not guess. Put it on the MANUAL list.

**Check:** `dpkg -l obsidian proton-mail proton-pass zoom rustdesk | grep -c '^ii'` matches the number the owner asked for.

### Phase 5: snaps

```bash
sudo snap install bitwarden telegram-desktop ruff tflint
sudo snap install android-studio --classic     # ASK first: large
```

The desktop also has a second `tflint` binary in `~/.local/bin`; the snap is enough.

**Check:** `snap list | grep -E 'bitwarden|telegram-desktop|ruff|tflint'` shows all four.

### Phase 6: Tailscale

```bash
sudo systemctl enable --now tailscaled
sudo tailscale up        # MANUAL: owner completes the browser login
```

The tailnet already contains `ubuntu-pc` (the desktop), `dell-ubuntu01`, `convertx`, an iPhone and others. The laptop may already be registered; check `tailscale status` before running `up`.

The desktop has `/etc/sudoers.d/tailscale` (not readable during the audit; most likely a NOPASSWD rule for the `tailscale` command, which the `tsvpn` shell function uses). **ASK** before creating an equivalent. Without it `tsvpn` still works and simply prompts for the password.

`tsvpn` toggles an exit node named `tailscale` (a host on the tailnet). It is defined in `files/shell/bashrc-custom-block.sh`.

**Check:** `tailscale status` lists `ubuntu-pc`; `tailscale ping ubuntu-pc` gets a reply while the desktop is on.

### Phase 7: Docker Engine

```bash
sudo apt install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
sudo usermod -aG docker "$USER"      # takes effect at next login
sudo systemctl enable --now docker
```

Do **not** copy the desktop's `/etc/docker/daemon.json` (`data-root: /mnt/data/docker`) or its `wait-for-data-mount.conf` drop-ins. Those exist only because the desktop's root partition was too small. Use Docker's default data root on the laptop.

Also add the user to `kvm` if the laptop will run Android emulators or VirtualBox: `sudo usermod -aG kvm "$USER"`.

**Check:** after re-login, `docker run --rm hello-world` works without sudo and `docker compose version` prints a version.

### Phase 8: language toolchains and user-level tools

Install each with its official installer. Versions on the desktop are in `inventory/tool-versions.txt`.

**Node (nvm).** Install nvm from its official repo, then:

```bash
nvm install 22 && nvm alias default 22        # desktop: v22.23.0
npm install -g @openai/codex @shopify/cli ccusage pnpm
corepack enable
```

**Bun.** Official installer. Desktop: 1.4.2. `~/.local/bin/bun` is a symlink to `~/.bun/bin/bun`.

**Python (uv + pipx).**

```bash
# install uv with its official installer, then:
uv python install 3.11
uv tool install headroom-ai          # provides `headroom`; see Phase 11 for rtk
pipx install agentsgen
```

`python3` on the desktop PATH is Homebrew's Python, which is externally managed. Do not `pip install` globally; use `uv` or `pipx`.

**Homebrew (Linuxbrew).** Official installer, default prefix `/home/linuxbrew/.linuxbrew`. Then:

```bash
brew install act btop dive gitleaks lychee pre-commit typos-cli
brew install --cask font-fira-code-nerd-font
```

If the font cask fails on Linux, install Fira Code Nerd Font by downloading the release zip from the Nerd Fonts project into `~/.local/share/fonts/` and running `fc-cache -f`. The desktop has the `FiraCodeNerdFont`, `FiraCodeNerdFontMono` and `FiraCodeNerdFontPropo` families there.

The desktop links `/usr/local/bin/act -> /home/linuxbrew/.linuxbrew/bin/act`.

**Rust.** Install rustup with the official installer, then match the desktop exactly. Klosetly is built with a pinned compiler.

```bash
rustup toolchain install 1.98.1 stable nightly
rustup default 1.98.1
rustup target add wasm32-unknown-unknown
rustup component add clippy rust-analyzer rust-src llvm-tools
```

The desktop also has toolchains `1.91.1`, `1.65` and `1.56.0` (used for MSRV checks). Install them only if a project asks.

Cargo tools. **Versions matter**: `wasm-bindgen-cli` must equal the `wasm-bindgen` version in Klosetly's `Cargo.lock`, and `cargo-leptos` and `sqlx-cli` are coupled to the project the same way. Install these versions unless the project's lock file says otherwise:

```bash
cargo install cargo-binstall --version 1.23.0 --locked
cargo install wasm-bindgen-cli --version 0.2.127 --locked
cargo install cargo-leptos     --version 0.3.7   --locked
cargo install sqlx-cli         --version 0.9.0   --locked
cargo install cargo-nextest    --version 0.9.144 --locked
cargo install cargo-deny       --version 0.20.2  --locked
cargo install cargo-llvm-cov   --version 0.9.1   --locked
cargo install cargo-mutants    --version 27.1.0  --locked
cargo install tokei            --version 15.0.0  --locked
```

Optional, also on the desktop: `bacon 3.25.0`, `cargo-machete 0.9.2`, `cargo-sweep 0.8.0`, `dioxus-cli 0.7.9`. These builds take a long time; `cargo binstall <crate>@<version>` is faster where prebuilt binaries exist.

**sccache + cargo config.** The desktop uses `sccache 0.17.0` as a user binary at `~/.local/bin/sccache`, wrapped so the cache is shared across build directories.

```bash
# get sccache 0.17.x into ~/.local/bin (cargo binstall sccache@0.17.0, or the upstream release binary)
install -m 755 ~/laptop-setup/files/cargo/sccache-wrap ~/laptop-setup/files/cargo/cc-mold ~/.local/bin/
mkdir -p ~/.cargo ~/.config/sccache ~/.cache/sccache
[ -e ~/.cargo/config.toml ] || cp ~/laptop-setup/files/cargo/config.toml ~/.cargo/config.toml
[ -e ~/.config/sccache/config ] || cp ~/laptop-setup/files/cargo/sccache-config ~/.config/sccache/config
```

`sccache-config` is already rewritten for the laptop: cache in `~/.cache/sccache`, 20 GB (the desktop uses 200 GB on `/mnt/data`). Lower it further on a small disk. `sccache-wrap` and `config.toml` hard-code `/home/barriella`.

**Other CLIs.**
- AWS CLI v2: official AWS installer (desktop: 2.35.11, at `/usr/local/aws-cli`, linked into `/usr/local/bin`).
- `hcloud` (Hetzner Cloud CLI): release binary into `/usr/local/bin`.
- `rclone`: on the desktop it is both a `.deb` and a newer binary in `~/.local/bin`. The official install script or `.deb` is enough.
- GitHub Copilot CLI (`~/.local/bin/copilot`, 1.0.109): **ASK**; install per GitHub's instructions if wanted.
- `gh extension install dlvhdr/gh-dash` (after `gh auth login`).
- Java: `sudo apt install -y openjdk-21-jre`.

**Check:**

```bash
for c in node npm pnpm bun uv pipx brew rustc cargo sccache aws hcloud act; do command -v $c >/dev/null || echo "missing $c"; done
rustc --version            # 1.98.1
rustup target list --installed | grep wasm32-unknown-unknown
wasm-bindgen --version     # 0.2.127
```

### Phase 9: shell

```bash
cd ~/laptop-setup/files/shell
[ -e ~/.bash_aliases ] && cp -a ~/.bash_aliases ~/.bash_aliases.bak-$(date +%F)
cp bash_aliases ~/.bash_aliases
grep -q '_tsvpn_active' ~/.bashrc || { cp -a ~/.bashrc ~/.bashrc.bak-$(date +%F); cat bashrc-custom-block.sh >> ~/.bashrc; }
install -m 750 system-upgrade.sh ~/system-upgrade.sh
bash -n ~/.bashrc && bash -n ~/.bash_aliases
```

What these contain:
- `bash_aliases`: the `update` function (updates apt, snap, firmware report, Homebrew, pipx, uv, npm, gh extensions, VS Code extensions, Claude Code and rustup, then prints a summary), plus aliases for git, docker, systemd, navigation, and `cat`→`bat`, `top`→`btop`.
- `bashrc-custom-block.sh`: PATH setup for `~/.local/bin`, cargo, nvm, Homebrew, bun and pnpm; a short prompt; `tsvpn` and `myip`; `mkcd`, `deploy`, `logs`; and a `sudo` wrapper that asks for the password in a KDE dialog (`kdialog`) when no sudo ticket is active.

Adjust before relying on them:
- The block sources `~/.cargo/env` and Homebrew's `shellenv` unconditionally. Phase 8 must be done first, or guard those lines.
- The `sudo` wrapper needs `kdialog` and a graphical session. Over SSH or on a TTY it will fail to open a dialog. **ASK** the owner whether to keep it on the laptop; if kept, consider guarding it with `[ -n "$DISPLAY" ]`.
- `klosetly` and `runclaude` were changed from `/mnt/data/Documents/Klosetly` to `$HOME/projects/Klosetly`. Set them to wherever the repo is actually cloned. `runclaude` starts Claude Code with remote control and the Telegram channel plugin.
- `sshtailscale`, `sshmynas` (port 42222) and `sshvaultwarden` are hosts on the owner's network or tailnet. Keep them.
- `exp` runs `nautilus`, which may not be installed under KDE. Offer to change it to `dolphin`.
- Text inside the `update` function mentions `klosetly-orch-pg` and `~/.runner-cargo`. Those exist only on the desktop; the logic still works unchanged.

**Weekly upgrade job.** The desktop has this line in the *user's* crontab:

```
17 3 * * 0 /bin/bash /home/barriella/system-upgrade.sh -y >> /var/log/system-upgrade/cron.log 2>&1
```

It does not work there: the script exits unless run as root, and `/var/log/system-upgrade/cron.log` does not exist. On the laptop, install it in **root's** crontab so it actually runs:

```bash
sudo mkdir -p /var/log/system-upgrade
( sudo crontab -l 2>/dev/null | grep -v system-upgrade.sh; \
  echo "17 3 * * 0 /bin/bash $HOME/system-upgrade.sh -y >> /var/log/system-upgrade/cron.log 2>&1" ) | sudo crontab -
```

A laptop is often asleep at 03:17 on Sunday and cron does not catch up. **ASK** whether the owner prefers a systemd timer with `Persistent=true`, or just running `update` by hand.

`full_system_updater.desktop` is a launcher for the script. Install it to `~/.local/share/applications/` if wanted; its icon path (`~/Pictures/updater.png`) will not exist.

**Check:** open a new terminal. `type update tsvpn myip mkcd` all resolve; `alias gs` prints `git status`; no errors are printed at shell start.

### Phase 10: git and SSH

```bash
[ -e ~/.gitconfig ] && cp -a ~/.gitconfig ~/.gitconfig.bak-$(date +%F)
cp ~/laptop-setup/files/shell/gitconfig ~/.gitconfig
```

This sets `user.name=barriellaw`, the GitHub no-reply style email, `core.autocrlf=input`, **SSH commit and tag signing** with `~/.ssh/id_ed25519.pub`, an allowed-signers file at `~/.ssh/allowed_signers`, and `gh` as the HTTPS credential helper.

Commits will fail to sign until a key exists. **MANUAL**, owner's choice:

- Recommended: generate a new key on the laptop (`ssh-keygen -t ed25519`), add the public key to GitHub twice (as an authentication key and as a signing key) and to GitLab, then create `~/.ssh/allowed_signers` in the same format as `files/shell/allowed_signers.example` but with the new public key.
- Or copy `~/.ssh/id_ed25519` from the desktop by a secure route chosen by the owner.

The desktop's `~/.ssh/config` has one entry: `Host gitlab.com`, `User git`, `IdentityFile ~/gitlab` (a separate GitLab key kept in the home directory). It also holds keys for a Hetzner server. Those are the owner's to move.

Then `gh auth login` (**MANUAL**).

**Check:** `ssh -T git@github.com` greets the owner; in a scratch repo `git commit --allow-empty -m test && git log --show-signature -1` shows a good signature.

### Phase 11: Claude Code

1. Install Claude Code with the official native installer. Desktop: 2.1.325 at `~/.local/bin/claude`. **MANUAL:** owner logs in.
2. Global instructions and settings:

```bash
C=~/laptop-setup/files/claude
mkdir -p ~/.claude/rules ~/.claude/skills ~/.claude/hooks
for f in CLAUDE.md RTK.md keybindings.json settings.local.json; do [ -e ~/.claude/$f ] || cp $C/$f ~/.claude/; done
cp -n $C/rules/tokensave.md ~/.claude/rules/
cp -rn $C/skills/* ~/.claude/skills/
```

`CLAUDE.md` imports `@RTK.md` and holds the owner's AWS guidance and secret-safety rules. The skills are `prompt-master` plus a set of AWS skills.

3. `settings.json` needs care. **Do not copy it over a working settings file blindly.** Merge it. It contains:
   - `permissions.allow` for every `mcp__tokensave__*` tool, `defaultMode: auto`
   - `model: fable`, `effortLevel: xhigh`, `advisorModel: opus`, `tui: fullscreen`, `theme: dark-ansi`
   - hooks: `rtk hook claude` (PreToolUse on Bash), `tokensave` hooks (PreToolUse, UserPromptSubmit, Stop), and the prompt-optimizer hook (UserPromptSubmit)
   - `enabledPlugins` and `extraKnownMarketplaces`
   - `autoMode.environment`, which describes the Klosetly project and names `/mnt/data/Documents/Klosetly` as the trusted repo. Replace that path with the laptop's clone path.

   **Install order matters:** a hook whose command is missing breaks every prompt. Install tokensave, rtk and the optimizer (steps 4 to 6) *before* putting the `hooks` block in place, or add the hooks last.

4. **tokensave** (code-graph MCP server and hooks). Desktop: 7.11.1, a single binary at `~/.local/bin/tokensave`. Upstream: `https://github.com/aovestdipaperino/tokensave`. Install from upstream's instructions. If that is unclear, the owner can copy the binary from the desktop (`scp barriella@ubuntu-pc:~/.local/bin/tokensave ~/.local/bin/`; same architecture required). Then register the MCP servers listed in `files/claude/mcp-servers.json`:

```bash
claude mcp add --scope user tokensave -- "$HOME/.local/bin/tokensave" serve
claude mcp add --scope user --transport http context7 https://mcp.context7.com/mcp
```

5. **rtk** (token-saving command proxy). Desktop: 0.42.4 at `~/.headroom/bin/rtk`, linked from `~/.local/bin/rtk`; it arrived with `headroom-ai` (Phase 8). After installing headroom, check whether `~/.headroom/bin/rtk` exists; if not, follow headroom's or rtk's own setup. Verify with `rtk --version` and `rtk gain`. If `rtk gain` fails, the wrong `rtk` (a different project with the same name) is installed.

6. **Prompt-optimizer hook.** On the desktop `~/.claude/hooks/claude-code-prompt-optimizer` is a symlink to a clone of `https://github.com/johnpsasser/claude-code-prompt-optimizer` with small local edits.

```bash
mkdir -p ~/projects && cd ~/projects
git clone https://github.com/johnpsasser/claude-code-prompt-optimizer.git
cd claude-code-prompt-optimizer
git checkout "$(cat ~/laptop-setup/files/claude/prompt-optimizer-commit.txt)" 2>/dev/null || true
git apply --exclude='examples/*' ~/laptop-setup/files/claude/prompt-optimizer-local.patch
# install its dependencies as its README says
ln -sfn ~/projects/claude-code-prompt-optimizer ~/.claude/hooks/claude-code-prompt-optimizer
```

The patch only raises timeouts in `hooks/hooks.json`, `scripts/install.js` and `src/hooks/optimizer.config.json`. The hook path in `settings.json` goes through the symlink, so it needs no edit.

7. **Plugins.** Marketplaces: `anthropics/claude-plugins-official` (default), `thedotmack/claude-mem`, `severity1/severity1-marketplace`, `Sakaax/ux-pilot`. Add the three extra ones with `claude plugin marketplace add <owner/repo>`, then install what is enabled on the desktop (`inventory/claude-plugins-enabled.json`; `true` means enabled):

   `rust-analyzer-lsp frontend-design superpowers code-review skill-creator claude-md-management security-guidance claude-code-setup commit-commands pr-review-toolkit remember sentry cloudflare terraform aws-serverless shopify-ai-toolkit aws-core aws-agents base44 legalzoom telegram` (all `@claude-plugins-official`) and `prompt-improver@severity1-marketplace`.

   Installed but disabled on the desktop: `claude-mem@thedotmack`, `github@claude-plugins-official`. Installed, not in the enabled list: `stripe@claude-plugins-official`, `ux-pilot@ux-pilot`. The current session on the desktop also showed plugins not in these files (for example `small-business`, `brand-voice`, `desktop-commander`, `brightdata-plugin`), which come from the owner's claude.ai account and sync on login.

   The `telegram` plugin needs a bot token and pairing. **MANUAL:** the owner runs `/telegram:configure`. Two machines polling the same bot token will conflict; **ASK** whether the laptop should use it at all.

8. Not copied, by design: `~/.claude/.credentials.json`, `~/.claude.json`, session history, `projects/` memory, plugin caches. The owner's memory notes on the desktop describe the desktop's disks and backups and do not apply to the laptop.

**Check:** `claude --version`; `claude mcp list` shows `tokensave` and `context7` connected; start a session and confirm no hook errors appear on the first prompt.

### Phase 12: VS Code extensions

```bash
xargs -n1 code --install-extension < ~/laptop-setup/inventory/vscode-extensions.txt
```

44 extensions. Some will fail harmlessly if deprecated. VS Code user settings were not exported; **MANUAL:** the owner can turn on Settings Sync.

Autostart on the desktop (`~/.config/autostart`): Brave, VS Code and the ArtCraft launcher. **ASK** before copying this behaviour; on a laptop it slows login and costs battery.

**Check:** `code --list-extensions | wc -l` is close to 44.

### Phase 13: KDE Plasma look

Install if missing (**ASK** first if the laptop currently runs GNOME; this adds a second desktop and switches the login manager):

```bash
sudo apt install -y kde-standard sddm xcursor-themes kitty
# choose sddm when prompted, or: sudo dpkg-reconfigure sddm
```

Desktop state to reproduce:

| Setting | Value |
|---|---|
| Plasma | 5.27.12, X11 session |
| Global theme | `org.kde.breezedark.desktop` |
| Colour scheme | `Firehawk` (custom, `files/kde/Firehawk.colors`) |
| Icons | `breeze-dark` |
| Cursor | `redglass` (package `xcursor-themes`) |
| Window decoration | Aurorae, `kwin4_decoration_qml_plastik` |
| UI font | Noto Sans 12 |
| Mouse | flat acceleration profile |
| Default browser | Brave |
| SDDM theme | `federation` (patched copy in `files/kde/sddm/federation`) |
| SDDM on-screen keyboard | disabled |
| Terminal | kitty with the theme in `files/kde/kitty/`; WezTerm also installed |

Apply with the Plasma tools rather than by overwriting config files:

```bash
K=~/laptop-setup/files/kde
mkdir -p ~/.local/share/color-schemes && cp $K/Firehawk.colors ~/.local/share/color-schemes/
plasma-apply-lookandfeel -a org.kde.breezedark.desktop
plasma-apply-colorscheme Firehawk
plasma-apply-cursortheme redglass
mkdir -p ~/.config/kitty && cp -n $K/kitty/* ~/.config/kitty/
[ -e ~/.fonts.conf ] || cp $K/fonts.conf ~/.fonts.conf
xdg-settings set default-web-browser brave-browser.desktop
```

Run `plasma-apply-lookandfeel` first, because it resets colours and cursor.

Reference copies (in `files/kde/`), to read and merge selectively, **not** to copy wholesale: `kdeglobals`, `kwinrc`, `kcminputrc`, `kglobalshortcutsrc`, `khotkeysrc`, `kwinrulesrc`, `kxkbrc`, `plasmarc`, `konsolerc`, `dolphinrc`, `mimeapps.list`, `plasma-org.kde.plasma.desktop-appletsrc`, `gtkrc-2.0`. They contain desktop-specific screen IDs, activity IDs and panel layout for a 4K monitor. Safe things to take from them: the font lines in `kdeglobals`, the decoration group in `kwinrc`, the three-column tiling layout in `kwinrc`, and custom shortcuts in `kglobalshortcutsrc` (**ASK** the owner which shortcuts they rely on). Back up the laptop's file before any merge, and log out and in afterwards.

**SDDM theme.** The `federation` theme is a third-party theme whose original used Qt6-style imports and broke under Ubuntu 24.04's Qt5 SDDM. The bundled copy is the patched, working version for **SDDM 0.20 / Qt5**.

```bash
sudo cp -r $K/sddm/federation /usr/share/sddm/themes/federation
sudo install -d /etc/sddm.conf.d
sudo install -m 644 $K/sddm/zz-virtualkeyboard.conf /etc/sddm.conf.d/
printf '[Theme]\nCurrent=federation\n' | sudo tee /etc/sddm.conf.d/theme.conf
sddm-greeter --test-mode --theme /usr/share/sddm/themes/federation    # preview; close the window
```

Pitfalls:
- **Always preview with `sddm-greeter --test-mode` before logging out.** A broken theme falls back to SDDM's built-in greeter; it does not lock you out, but confirm it.
- If the laptop's SDDM is Qt6 (Plasma 6, newer Ubuntu), this Qt5 patch is the wrong one. Use the theme's upstream Qt6 version instead, or leave the default theme.
- The login box is small at 4K on the desktop. On a HiDPI laptop it may need scaling. Leave it unless the owner minds.
- `kde_settings.conf` in `files/kde/sddm/` is the desktop's full SDDM settings file, for reference only.

**Plasma 6 laptops:** tool names change (`kreadconfig6`, `kwriteconfig6`), `khotkeysrc` is no longer used, and Wayland is the default session. The colour scheme file, cursor theme and kitty config still apply. The desktop runs X11; **ASK** before forcing X11 on the laptop, since Wayland usually handles laptop touchpads and fractional scaling better.

**Check:** `kreadconfig5 --group General --key ColorScheme` prints `Firehawk`; cursor is red glass; the SDDM preview renders with no QML errors on the terminal.

### Phase 14: laptop-only settings (nothing to copy; the desktop has none of this)

Inspect first, then **ASK** before changing each one.

- **Power:** check for `power-profiles-daemon` (works with Plasma's battery widget) before considering TLP. Never run both.
- **Battery charge limit:** `ls /sys/class/power_supply/BAT*/charge_control_end_threshold`. If present, offer an 80% limit. Plasma 5.27 exposes this in System Settings on supported hardware.
- **Lid and suspend:** confirm suspend and resume work (`systemctl suspend`), then set lid-close and idle behaviour in Plasma's Energy Saving settings. Offer hibernate only if swap is at least RAM-sized.
- **Touchpad:** tap-to-click, natural scrolling, disable-while-typing, in System Settings → Input Devices → Touchpad. Multi-finger gestures are much better on Wayland.
- **Display scaling:** set per the panel's DPI. On X11 only whole-desktop scaling is available.
- **Wi-Fi and Bluetooth:** confirm both work. The desktop has an Intel `iwlwifi` modprobe file from stock Ubuntu; nothing custom to carry.
- **Docker on battery:** the owner chose no always-on containers. Offer `sudo systemctl disable docker.service` while keeping `docker.socket` enabled, so Docker starts on first use.
- **Firmware:** `fwupdmgr get-updates` (the `update` function reports this too).

**Check:** suspend and resume works; battery widget shows a sensible estimate; touchpad behaves as the owner wants.

### Phase 15: system tuning and firewall

```bash
sudo install -m 644 ~/laptop-setup/files/sysctl/99-inotify.conf /etc/sysctl.d/     # fs.inotify.max_user_instances = 1024
sudo sysctl --system >/dev/null
sudo systemctl enable --now ssh
```

Firewall: `ufw` is active on the desktop, but its rules could not be read without root during the audit. **ASK**, then apply a safe default instead of guessing:

```bash
sudo ufw default deny incoming && sudo ufw default allow outgoing
sudo ufw allow in on tailscale0        # SSH and everything else over the tailnet only
sudo ufw enable
```

A laptop joins untrusted Wi-Fi networks, so do not open port 22 on all interfaces unless the owner asks for it.

`vm.max_map_count=1048576` on the desktop comes from a stock Ubuntu file (`10-map-count.conf`), not a customisation.

**Check:** `sysctl fs.inotify.max_user_instances` prints 1024; `sudo ufw status` is active; `ssh <laptop-tailscale-name>` works from another tailnet device.

## 4. Manual steps for the owner

Collected here so they can be done in one sitting.

1. **Tailscale login** (`sudo tailscale up`).
2. **SSH keys:** generate new or move existing; register with GitHub (auth **and** signing) and GitLab; create `~/.ssh/allowed_signers`. Move the Hetzner and GitLab keys if needed on the laptop.
3. **GitHub CLI:** `gh auth login`.
4. **Claude Code:** log in; decide on the Telegram plugin; `/telegram:configure` if yes.
5. **Cloud CLIs:** AWS (`aws login` or `aws configure sso`; the owner's `CLAUDE.md` says secrets go through the `aws-secrets-manager` skill, never fetched into context), Google Cloud (`gcloud auth login`), Cloudflare Wrangler, Hetzner (`hcloud context create`), Terraform Cloud if used, Shopify CLI, Kaggle (`~/.kaggle/kaggle.json`), rclone remotes (`rclone config`).
6. **Apps:** Bitwarden, Proton Mail, Proton Pass, Brave Sync, Chrome, Telegram, Zoom, Teams, Obsidian vault location, RustDesk (point the client at the owner's self-hosted server: ID/relay host and key from the desktop's `~/rustdesk-server`), Remote Desktop Manager, Steam.
7. **Android:** Android Studio SDK setup; signing keystores live in `~/.keystores` on the desktop and are the owner's to move.
8. **Projects:** clone Klosetly and others from GitHub to the chosen path (this spec assumes `~/projects/`). Project `.env` files are secrets and stay off this bundle.
9. **Personal files:** the desktop's `Documents`, `Downloads`, `Pictures`, `Music`, `Videos` are symlinks into the big data drive. They are not part of this setup. The owner decides what, if anything, to sync (Proton Drive and rclone are available).

## 5. Deliberate exclusions

Do not recreate these on the laptop.

| Item on the desktop | Why it is excluded |
|---|---|
| GitHub Actions self-hosted runner (`~/actions-runner`, unit `actions.runner.barriellaw-Klosetly.klosetly-box.service` + `restart.conf`, `~/.runner-cargo`, `~/.runner-rustup`, `/mnt/data/gha-work`, `act-*` dirs) | Owner's decision. A second runner on a sleeping laptop would strand CI jobs. |
| `nas-backup.service` / `.timer`, `/usr/local/bin/nas-backup.sh` | Backs up `/mnt/data` and `/home` to a NAS at a LAN address. Desktop storage only. |
| `backup-staging.service` / `.timer` (user), `~/drive-migration/` | Mirrors `/mnt/data` to a USB disk attached to the desktop. |
| Cron: `nightly-push` (02:00) and `nightly-report` (06:00) in `/mnt/data/Documents/scripts/` | Pushes committed work and sends a Telegram report. Running it from two machines would double-push and double-report. |
| `/etc/docker/daemon.json` data-root and the `wait-for-data-mount.conf` drop-ins for docker and containerd | Workaround for the desktop's small root partition. |
| `/etc/fstab`, partition layout, btrfs volume, `/mnt/data`, `/mnt/staging`, `/mnt/shared` symlinks | Hardware-specific. Copying any of it can make the laptop unbootable. |
| All Docker containers, images and volumes (Klosetly `deploy-*` stack, `klosetly-*` DBs, `alias-mon-*`, `tasktrove`, `stirling-pdf`, `hbbs`/`hbbr` RustDesk server, MinIO, Mailpit) | Owner's decision: use them over Tailscale. Project stacks can be started from each repo's compose files when needed. `inventory/docker-containers-reference.txt` lists them for reference. |
| 200 GB sccache at `/mnt/data/sccache`, per-lane build dirs (`klosetly-target`, `klosetly-wt*`, `klosetly-mutants`, `mutants-tmp`, `bench`) | Build caches. Replaced by a 20 GB local sccache. |
| `~/monitor_disk.sh`, `btrdf` alias | Watch the desktop's specific disks. |
| Old Rust toolchains 1.56.0, 1.65, 1.91.1 | Only needed for specific checks; install on demand. |
| `docker-desktop` | Installed on the desktop but not the active Docker context. |
| Browser profiles, `~/.mozilla`, `~/.config/BraveSoftware`, app caches | Use each browser's own sync. |
| `~/.claude.json`, `~/.claude/.credentials.json`, `~/.aws`, `~/.config/gh`, `~/.config/rclone`, `~/.ssh/*` private keys, `~/.kaggle`, `~/.keystores`, `~/.docker/config.json`, any `.env` | Secrets. Regenerated by logging in, or moved by the owner. |
| Gaming freeze diagnostics, MangoHud config, Steam library | Tied to the desktop's hardware and its ongoing troubleshooting. |
| `/etc/modprobe.d`, most of `/etc/sysctl.d`, udev rules | All stock Ubuntu or generated by snap/VirtualBox. Nothing custom except `99-inotify.conf`. |

## 6. Inventory appendix

Files in `inventory/`, generated on the desktop on 2026-11-14. Use them to diff against the laptop when you finish.

| File | Contents |
|---|---|
| `apt-manual.txt` | All manually-installed apt packages (includes base-system ones) |
| `apt-local-debs.txt`, `apt-local-debs-versions.txt` | Packages installed from downloaded `.deb` files, with versions |
| `apt-sources.txt` | Contents of every file in `/etc/apt/sources.list.d` |
| `snaps.txt` | `snap list` |
| `brew-leaves.txt`, `brew-casks.txt` | Homebrew formulae and casks |
| `npm-global.txt`, `pipx.txt`, `uv-tools.txt` | Global Node and Python tools |
| `rustup-toolchains.txt`, `rustup-targets-components.txt` | Rust toolchains, targets, components |
| `cargo-tools.txt`, `cargo-crates-toml.txt` | Installed cargo binaries and exact crate versions |
| `tool-versions.txt` | Path and version of each main CLI |
| `vscode-extensions.txt` | VS Code extension IDs |
| `claude-plugins-installed.txt`, `claude-plugins-enabled.json`, `claude-marketplaces.json` | Claude Code plugins and marketplaces |
| `systemd-system-enabled.txt`, `systemd-user-enabled.txt`, `systemd-timers.txt` | Enabled units and timers (reference; most are stock) |
| `docker-containers-reference.txt` | Containers on the desktop (reference only; not to be recreated) |

Quick diff when done:

```bash
comm -23 <(sort ~/laptop-setup/inventory/apt-manual.txt) <(apt-mark showmanual | sort)   # on desktop, not on laptop
```

Expect the leftovers to be the items in section 5, items the owner declined, and base packages.

## 7. Final report to the owner

When finished, tell the owner: which phases passed their checks, what was skipped and why, every **ASK** answer you acted on, the remaining **MANUAL** list, and anything on the laptop that you backed up before changing (with the backup paths).
