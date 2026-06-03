#!/usr/bin/env bash
set -euo pipefail

SCRIPT_PATH="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
REPO_DIR="$(cd "$(dirname "$0")" && pwd)"
ENV_FILE="$REPO_DIR/.env"
NGINX_RTMP_CONF="/etc/nginx/rtmp.conf"
NGINX_DEFAULT_SITE="/etc/nginx/sites-enabled/default"
CHARM_KEYRING="/etc/apt/keyrings/charm.gpg"
CHARM_SOURCE="/etc/apt/sources.list.d/charm.list"

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
    exec sudo -E "$SCRIPT_PATH" "$@"
fi

LOGS=()

cleanup() {
    local log
    for log in "${LOGS[@]:-}"; do
        [[ -f "$log" ]] && rm -f "$log"
    done
}
trap cleanup EXIT

has_gum() {
    command -v gum >/dev/null 2>&1
}

is_tty() {
    [[ -t 1 ]]
}

color() {
    local code="$1"
    shift

    if is_tty; then
        printf '\033[%sm%s\033[0m\n' "$code" "$*"
    else
        printf '%s\n' "$*"
    fi
}

plain_info() {
    color "36" "• $*"
}

warn() {
    if has_gum; then
        gum style --foreground 214 "! $*"
    else
        color "33" "! $*"
    fi
}

success() {
    if has_gum; then
        gum style --foreground 46 "✓ $*"
    else
        color "32" "✓ $*"
    fi
}

die() {
    warn "$*"
    exit 1
}

show_title() {
    if has_gum; then
        gum style \
            --border rounded \
            --padding "0 2" \
            --margin "1 0" \
            --foreground 39 \
            "Restream Installer"
    else
        color "1;36" "Restream Installer"
    fi
}

print_log_on_failure() {
    local label="$1"
    local log="$2"

    warn "$label failed"
    if [[ -s "$log" ]]; then
        echo
        color "2" "---- command output ----"
        sed -n '1,160p' "$log"
        color "2" "------------------------"
        echo
    fi
}

run_plain_spinner() {
    local label="$1"
    local log="$2"
    shift 2

    if ! is_tty; then
        plain_info "$label"
        "$@" >"$log" 2>&1
        return
    fi

    local frames=('⠋' '⠙' '⠹' '⠸' '⠼' '⠴' '⠦' '⠧' '⠇' '⠏')
    local i=0
    "$@" >"$log" 2>&1 &
    local pid=$!

    while kill -0 "$pid" 2>/dev/null; do
        printf '\r\033[36m%s\033[0m %s' "${frames[i++ % ${#frames[@]}]}" "$label"
        sleep 0.08
    done

    local status=0
    wait "$pid" || status=$?
    printf '\r'

    if [[ "$status" -eq 0 ]]; then
        printf '\033[32m✓\033[0m %s\n' "$label"
    else
        printf '\033[31m✗\033[0m %s\n' "$label"
    fi

    return "$status"
}

run_step() {
    local label="$1"
    shift

    local log
    log="$(mktemp)"
    LOGS+=("$log")

    if has_gum; then
        # shellcheck disable=SC2016
        if gum spin --spinner dot --title "$label" -- bash -c 'log=$1; shift; "$@" >"$log" 2>&1' _ "$log" "$@"; then
            success "$label"
        else
            print_log_on_failure "$label" "$log"
            return 1
        fi
    else
        if run_plain_spinner "$label" "$log" "$@"; then
            :
        else
            print_log_on_failure "$label" "$log"
            return 1
        fi
    fi
}

confirm() {
    local prompt="$1"

    if has_gum; then
        gum confirm "$prompt"
        return
    fi

    if [[ ! -t 0 ]]; then
        return 1
    fi

    local reply
    read -r -p "$prompt [y/N] " reply
    [[ "$reply" =~ ^[Yy]$|^[Yy][Ee][Ss]$ ]]
}

install_gum() {
    has_gum && return 0

    run_step "Installing installer UI" apt-get update -qq || return 1
    run_step "Installing gum prerequisites" env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq ca-certificates curl gnupg || return 1
    run_step "Adding Charm apt key" bash -c "mkdir -p /etc/apt/keyrings && curl -fsSL https://repo.charm.sh/apt/gpg.key | gpg --dearmor --yes -o '$CHARM_KEYRING'" || return 1
    run_step "Adding Charm apt source" bash -c "printf '%s\n' 'deb [signed-by=$CHARM_KEYRING] https://repo.charm.sh/apt/ * *' > '$CHARM_SOURCE'" || return 1
    run_step "Installing gum" bash -c "apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq gum" || return 1
}

check_hostname() {
    local host
    host="$(hostname)"

    if ! grep -qsE "(^|[[:space:]])${host}([[:space:]]|$)" /etc/hosts; then
        warn "Hostname '$host' is missing from /etc/hosts."
        echo "  Add this later to remove sudo's host warning:"
        echo "  127.0.1.1 $host"
        echo
    fi
}

validate_env() {
    [[ -f "$ENV_FILE" ]] || die "Missing $ENV_FILE"

    set -a
    # shellcheck disable=SC1090
    . "$ENV_FILE"
    set +a

    : "${NAME:=obs}"
}

write_rtmp_config() {
    cat >"$NGINX_RTMP_CONF" <<EOF
error_log /var/log/nginx/rtmp-error.log notice;

rtmp {
    server {
        listen 1935;
        chunk_size 4096;

        application live {
            live on;
            record off;

            push rtmp://127.0.0.1:1936/twitch;
            push rtmp://127.0.0.1:1937/youtube;
            push rtmp://127.0.0.1:1938/kick;

            push_reconnect 1s;
        }
    }
}
EOF

    chmod 644 "$NGINX_RTMP_CONF"
}

ensure_nginx_include() {
    if ! grep -q "rtmp.conf" /etc/nginx/nginx.conf; then
        sed -i '/^http {/i include /etc/nginx/rtmp.conf;' /etc/nginx/nginx.conf
    fi
}

handle_nginx_http_sites() {
    if ! grep -RqsE "listen[[:space:]]+(\\[::\\]:)?(80|443)\\b" /etc/nginx/sites-enabled /etc/nginx/conf.d; then
        return 0
    fi

    warn "Nginx has HTTP/HTTPS sites enabled."
    echo "  This installer only needs Nginx RTMP on port 1935."
    echo "  If Caddy owns ports 80/443, disable or edit those Nginx sites manually."
    echo

    if [[ -L "$NGINX_DEFAULT_SITE" ]] && confirm "Disable the default Nginx HTTP site symlink?"; then
        rm -f "$NGINX_DEFAULT_SITE"
        success "Disabled $NGINX_DEFAULT_SITE"
    fi
}

print_summary() {
    local server="rtmp://<server_ip>:1935/live"
    local key="${NAME:-obs}"

    echo
    if has_gum; then
        gum style --foreground 39 --bold "Ready"
        printf 'Item,Value\nOBS server,%s\nStream key,%s\nNginx RTMP config,%s\n' "$server" "$key" "$NGINX_RTMP_CONF" | gum table
    else
        success "Ready"
        printf '  OBS server:        %s\n' "$server"
        printf '  Stream key:        %s\n' "$key"
        printf '  Nginx RTMP config: %s\n' "$NGINX_RTMP_CONF"
    fi
}

export NGINX_RTMP_CONF
export -f write_rtmp_config ensure_nginx_include

check_hostname
install_gum || warn "Could not install gum; continuing with plain installer output."
show_title

run_step "Installing streaming dependencies" bash -c "apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq nginx libnginx-mod-rtmp ffmpeg"
validate_env
run_step "Writing Nginx RTMP config" write_rtmp_config
run_step "Ensuring Nginx loads RTMP config" ensure_nginx_include
handle_nginx_http_sites
run_step "Testing Nginx config" nginx -t
run_step "Restarting Nginx" systemctl restart nginx

print_summary
