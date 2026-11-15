# Custom block from the desktop ~/.bashrc. Append to the laptop ~/.bashrc (after the stock Ubuntu content).
# Removed on purpose: ~/.runner-cargo/env (CI runner only) and the /mnt/data git-filter-repo PATH entry.

mkcd() {
    mkdir -p "$1"
    cd "$1"
}

deploy() {
    cargo build --release &&
    docker compose up -d
}

logs() {
    docker compose logs -f "$1"
}

export PATH="$HOME/.local/bin:$PATH"
. "$HOME/.cargo/env"

export NVM_DIR="$HOME/.nvm"
[ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"  # This loads nvm
[ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"  # This loads nvm bash_completion
export PS1='\[\033[01;32m\]\u@\h\[\033[00m\]:\$ '

# True when an exit node is currently in use (the key is omitted when it isn't).
_tsvpn_active() {
    tailscale status --json 2>/dev/null | grep -q '"ExitNodeStatus"'
}

# Toggle the Tailscale exit node and report the resulting state + public IP.
tsvpn() {
    local exitnode="tailscale" rc ip want
    local head='── Tailscale VPN ─────────────────────────'
    local foot='──────────────────────────────────────────'
    local dim='' bold='' grn='' ylw='' red='' rst=''
    if [ -t 1 ]; then
        dim=$'\e[2m'; bold=$'\e[1m'; grn=$'\e[1;32m'
        ylw=$'\e[1;33m'; red=$'\e[1;31m'; rst=$'\e[0m'
    fi

    # Take the sudo ticket up front so the password prompt stays out of the report.
    # Skipped when sudo needs no password (valid ticket or a NOPASSWD sudoers rule).
    sudo -n tailscale --version >/dev/null 2>&1 || sudo -v || return 1

    want='on'
    _tsvpn_active && want='off'

    printf '\n%s%s%s\n' "$dim" "$head" "$rst"

    if [ "$want" = 'on' ]; then
        sudo tailscale set --exit-node="$exitnode"
    else
        sudo tailscale set --exit-node=
    fi
    rc=$?

    if [ "$rc" -ne 0 ]; then
        printf '  %-10s %scould not switch %s%s\n' 'status' "$red" "$want" "$rst"
        printf '%s%s%s\n\n' "$dim" "$foot" "$rst"
        return "$rc"
    fi

    sleep 1

    if _tsvpn_active; then
        printf '  %-10s %s● ON%s  via %s\n' 'status' "$grn" "$rst" "$exitnode"
    else
        printf '  %-10s %s○ OFF%s  direct\n' 'status' "$ylw" "$rst"
    fi

    ip=$(myip)
    printf '  %-10s %s%s%s\n' 'public IP' "$bold" "${ip:-unavailable}" "$rst"
    printf '%s%s%s\n\n' "$dim" "$foot" "$rst"
}

myip() {
    curl -s https://ipinfo.io/ip --max-time 5
    echo
}


eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv bash)"

# bun
export BUN_INSTALL="$HOME/.bun"
export PATH="$BUN_INSTALL/bin:$PATH"

sudo() {
    if ! /usr/bin/sudo -n true 2>/dev/null; then
        local password attempt
        for attempt in 1 2 3; do
            password=$(kdialog \
                --title "Authentication Required" \
                --password "Please enter your password to perform this administrative action:" \
            ) || return 1

            if [[ -z "$password" ]]; then
                return 1
            fi

            if printf '%s\n' "$password" | /usr/bin/sudo -S -v 2>/dev/null; then
                unset password
                break
            fi

            unset password
            if (( attempt < 3 )); then
                kdialog \
                    --title "Authentication Failed" \
                    --error "The password you entered was incorrect. Please try again."
            else
                kdialog \
                    --title "Authentication Failed" \
                    --error "Three incorrect password attempts."
                return 1
            fi
        done
    fi

    /usr/bin/sudo "$@"
}


# pnpm
export PNPM_HOME='/home/barriella/.local/share/pnpm'
case ":$PATH:" in
  *":$PNPM_HOME/bin:"*) ;;
  *) export PATH="$PNPM_HOME/bin:$PATH" ;;
esac
# pnpm end
