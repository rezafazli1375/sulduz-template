#!/usr/bin/env bash
set -Eeuo pipefail

APP="3x-ui-subscription-dashboard"
REPO="${THEME_REPO:-rezafazli1375/sulduz-subscription-template}"
REF="${THEME_REF:-main}"
INSTALL_ROOT="/opt/${APP}"
CONFIG_DIR="/etc/${APP}"
DATA_DIR="/var/lib/${APP}"
BACKUP_DIR="/var/backups/${APP}"
CURRENT_LINK="${INSTALL_ROOT}/current"
MANAGED_THEME_DIR="${CURRENT_LINK}/theme/"
HISTORY_SERVICE="theme-history.service"
SYNC_SERVICE="theme-settings-sync.service"
SYNC_TIMER="theme-settings-sync.timer"
# The systemd unit of the panel this dashboard is attached to. A host can run
# more than one 3X-UI installation -- the Sulduz XUI fork ships
# sulduz_xui.service beside an upstream x-ui.service on the same machine -- and
# this dashboard must only ever restart the panel whose database it writes
# subThemeDir into. THEME_PANEL_SERVICE names that unit; without it the
# upstream default keeps working unchanged.
PANEL_SERVICE="${THEME_PANEL_SERVICE:-x-ui.service}"
SAME_ORIGIN=false
UPDATE=false
NO_PANEL_RESTART=false
WORK_DIR=""
SOURCE_DIR=""
RELEASE_DIR=""
OLD_TARGET=""
OLD_THEME_SETTING=""
PANEL_CHANGED=false
INSTALLED_BEFORE=false
MUTATION_STARTED=false
HAD_INSTALL_ROOT=false
HAD_CONFIG=false
HAD_DATA=false
HAD_BACKUPS=false
DB_BACKUP_PATH=""
SETTING_BACKUP_PATH=""

RESET=""
BOLD=""
RED=""
GREEN=""
YELLOW=""
CYAN=""
if [[ -t 1 && ${TERM:-dumb} != dumb && -z ${NO_COLOR:-} ]]; then
    RESET=$'\033[0m'
    BOLD=$'\033[1m'
    RED=$'\033[31m'
    GREEN=$'\033[32m'
    YELLOW=$'\033[33m'
    CYAN=$'\033[36m'
fi

log() {
    printf '%s%s==>%s %s\n' "$BOLD" "$CYAN" "$RESET" "$*"
}

die() {
    printf '%s%sError:%s %s\n' "$BOLD" "$RED" "$RESET" "$*" >&2
    exit 1
}

result_line() {
    local color="$1" text="$2"
    printf '%s│%s  %s%-68s%s %s│%s\n' \
        "$CYAN" "$RESET" "$color" "$text" "$RESET" "$CYAN" "$RESET"
}

show_install_result() {
    local border
    printf -v border '%*s' 71 ''
    border=${border// /─}
    printf '\n%s╭%s╮%s\n' "$CYAN" "$border" "$RESET"
    result_line "${BOLD}${GREEN}" "SUCCESS: Installation completed successfully"
    printf '%s├%s┤%s\n' "$CYAN" "$border" "$RESET"
    result_line "$BOLD" "Template: $MANAGED_THEME_DIR"
    result_line "$BOLD" "Panel service: $PANEL_SERVICE"
    if [[ "$SAME_ORIGIN" == true ]]; then
        result_line "${BOLD}${GREEN}" "History API: same origin (/v1/history/)"
        result_line "$YELLOW" "Tunnel/firewall: no additional public port is required."
    else
        result_line "${BOLD}${GREEN}" "History API: ${HISTORY_PORT}/tcp"
        result_line "$YELLOW" "Firewall: allow ${HISTORY_PORT}/tcp if your firewall is enabled."
    fi
    result_line "$CYAN" "Manager: run 'theme' to update or uninstall."
    if [[ "$NO_PANEL_RESTART" == true ]]; then
        result_line "${YELLOW}" "Panel restart: skipped (--no-panel-restart)."
    fi
    printf '%s╰%s╯%s\n\n' "$CYAN" "$border" "$RESET"
}

cleanup() {
    [[ -z "$WORK_DIR" ]] || rm -rf -- "$WORK_DIR"
}

finish() {
    local status=$?
    trap - EXIT ERR
    if [[ "$status" -ne 0 && -n "$WORK_DIR" && "$MUTATION_STARTED" == true ]]; then
        rollback "$status"
    fi
    cleanup
    exit "$status"
}

restore_file() {
    local name="$1" destination="$2"
    if [[ -f "$WORK_DIR/backup/$name" ]]; then
        install -m 0644 "$WORK_DIR/backup/$name" "$destination"
    else
        rm -f -- "$destination"
    fi
}

rollback() {
    local status="$1"
    trap - EXIT ERR
    set +e
    printf '\nInstallation failed; rolling back.\n' >&2

    if [[ "$PANEL_CHANGED" == true && -n "$RELEASE_DIR" ]]; then
        python3 "$RELEASE_DIR/tools/panel_settings.py" set subThemeDir "$OLD_THEME_SETTING" >/dev/null 2>&1
    fi

    if [[ -n "$OLD_TARGET" ]]; then
        ln -s "$OLD_TARGET" "$INSTALL_ROOT/.current.rollback"
        mv -Tf "$INSTALL_ROOT/.current.rollback" "$CURRENT_LINK"
    else
        rm -f -- "$CURRENT_LINK"
    fi

    restore_file "$HISTORY_SERVICE" "/etc/systemd/system/$HISTORY_SERVICE"
    restore_file "$SYNC_SERVICE" "/etc/systemd/system/$SYNC_SERVICE"
    restore_file "$SYNC_TIMER" "/etc/systemd/system/$SYNC_TIMER"
    if [[ -f "$WORK_DIR/backup/theme" ]]; then
        install -m 0755 "$WORK_DIR/backup/theme" /usr/local/bin/theme
    elif [[ "$INSTALLED_BEFORE" == false ]]; then
        rm -f -- /usr/local/bin/theme
    fi

    if [[ -d "$WORK_DIR/config-backup" ]]; then
        rm -rf -- "$CONFIG_DIR"
        cp -a "$WORK_DIR/config-backup" "$CONFIG_DIR"
    elif [[ "$INSTALLED_BEFORE" == false ]]; then
        rm -rf -- "$CONFIG_DIR"
    fi

    systemctl daemon-reload >/dev/null 2>&1
    if [[ "$INSTALLED_BEFORE" == true ]]; then
        systemctl restart "$HISTORY_SERVICE" >/dev/null 2>&1
        # Rolling back a failed upgrade replaced the theme files the panel has
        # already read, so a restart is what brings the old page back.  It is
        # still the operator's call: --no-panel-restart means "never drop my
        # tunnels", and a rollback that restarts anyway breaks that promise.
        if [[ "$NO_PANEL_RESTART" != true ]]; then
            systemctl restart "$PANEL_SERVICE" >/dev/null 2>&1
        fi
    else
        systemctl disable --now "$SYNC_TIMER" "$HISTORY_SERVICE" >/dev/null 2>&1
        [[ "$HAD_INSTALL_ROOT" == true ]] || rm -rf -- "$INSTALL_ROOT"
        [[ "$HAD_CONFIG" == true ]] || rm -rf -- "$CONFIG_DIR"
        [[ "$HAD_DATA" == true ]] || rm -rf -- "$DATA_DIR"
        if [[ "$HAD_BACKUPS" == true ]]; then
            [[ -z "$DB_BACKUP_PATH" ]] || rm -f -- "$DB_BACKUP_PATH"
            [[ -z "$SETTING_BACKUP_PATH" ]] || rm -f -- "$SETTING_BACKUP_PATH"
        else
            rm -rf -- "$BACKUP_DIR"
        fi
    fi
    [[ -z "$RELEASE_DIR" ]] || rm -rf -- "$RELEASE_DIR"
    cleanup
    exit "$status"
}

for argument in "$@"; do
    case "$argument" in
        --update) UPDATE=true ;;
        --same-origin) SAME_ORIGIN=true ;;
        --no-panel-restart) NO_PANEL_RESTART=true ;;
        *) die "Unknown option: $argument" ;;
    esac
done

case "${THEME_NO_PANEL_RESTART:-}" in
    1|true|TRUE|yes|YES) NO_PANEL_RESTART=true ;;
esac

case "${THEME_SAME_ORIGIN:-}" in
    1|true|TRUE|yes|YES) SAME_ORIGIN=true ;;
esac
[[ ! -f "$CONFIG_DIR/same_origin_enabled" ]] || SAME_ORIGIN=true

# An upgrade keeps the panel the dashboard is already attached to, unless the
# caller names another one. Without this, re-running install.sh on a host that
# also runs upstream x-ui would move the dashboard -- and its restarts -- to a
# different panel.
if [[ -z "${THEME_PANEL_SERVICE:-}" && -r "$CONFIG_DIR/panel_service" ]]; then
    PANEL_SERVICE=$(<"$CONFIG_DIR/panel_service")
fi
case "$PANEL_SERVICE" in
    *.service) ;;
    *) die "THEME_PANEL_SERVICE must be a systemd unit name ending in .service." ;;
esac
case "$PANEL_SERVICE" in
    */* | *[!A-Za-z0-9._@-]*) die "THEME_PANEL_SERVICE must be a systemd unit name ending in .service." ;;
esac

[[ ${EUID:-$(id -u)} -eq 0 ]] || die "Run this installer as root."
[[ $(uname -s) == Linux ]] || die "This installer supports Linux only."
for command in python3 systemctl curl tar; do
    command -v "$command" >/dev/null 2>&1 || die "$command is required."
done
systemctl cat "$PANEL_SERVICE" >/dev/null 2>&1 || die "The $PANEL_SERVICE systemd service was not found."

WORK_DIR=$(mktemp -d)
trap finish EXIT
mkdir -p "$WORK_DIR/backup"

if [[ -n ${THEME_SOURCE_DIR:-} ]]; then
    SOURCE_DIR=$(cd "$THEME_SOURCE_DIR" && pwd)
else
    log "Downloading ${REPO}@${REF}"
    mkdir -p "$WORK_DIR/source"
    curl -fsSL --retry 3 "https://github.com/${REPO}/archive/${REF}.tar.gz" -o "$WORK_DIR/source.tar.gz"
    tar -xzf "$WORK_DIR/source.tar.gz" --strip-components=1 -C "$WORK_DIR/source"
    SOURCE_DIR="$WORK_DIR/source"
fi

for required in \
    VERSION \
    src/theme/index.html \
    src/service/history_service.py \
    src/tools/panel_settings.py \
    src/bin/theme \
    src/bin/same-origin \
    src/nginx/subscription-dashboard.conf.template \
    src/systemd/theme-history.service \
    src/systemd/theme-settings-sync.service \
    src/systemd/theme-settings-sync.timer; do
    [[ -f "$SOURCE_DIR/$required" ]] || die "Package file is missing: $required"
done

load_panel_environment() {
    local file
    # Precedence: an explicit value from the caller, then the record this
    # dashboard wrote when it was installed ($CONFIG_DIR/history.env, which the
    # services get through EnvironmentFile=), then the panel's own environment
    # file, then the upstream default.  A host can run more than one 3X-UI
    # installation -- the Sulduz XUI fork keeps sulduz_xui.service and
    # /etc/sulduz_xui/sulduz_xui.db beside an upstream x-ui.service -- and
    # re-deriving the path here could quietly point this command at the other
    # panel.  Linking or copying a database to <folder>/x-ui.db is no alternative
    # either: SQLite builds the -wal and -shm names from the path string it was
    # handed, so two names for one file give each writer its own write-ahead log
    # and both end up reading a stale database.
    local wanted_source_db="${XUI_SOURCE_DB:-}"
    local wanted_db_type="${XUI_DB_TYPE:-}"
    local wanted_dsn="${XUI_DB_DSN:-${PGDATABASE:-}}"
    if [[ -r "$CONFIG_DIR/history.env" ]]; then
        # shellcheck disable=SC1091
        . "$CONFIG_DIR/history.env"
    fi
    local stored_source_db="${wanted_source_db:-${XUI_SOURCE_DB:-}}"
    local stored_db_type="${wanted_db_type:-${XUI_SOURCE_DB_TYPE:-${XUI_DB_TYPE:-}}}"
    local stored_dsn="${wanted_dsn:-${PGDATABASE:-}}"
    set -a
    for file in /etc/default/x-ui /etc/conf.d/x-ui /etc/sysconfig/x-ui; do
        if [[ -r "$file" ]]; then
            # These files are installed and owned by the 3X-UI system service.
            # shellcheck disable=SC1090
            . "$file"
        fi
    done
    set +a
    [[ -z "$stored_source_db" ]] || export XUI_SOURCE_DB="$stored_source_db"
    case "${stored_db_type:-${XUI_DB_TYPE:-sqlite}}" in
        postgres|postgresql|pg)
            export XUI_DB_TYPE="postgres"
            export XUI_DB_DSN="${stored_dsn:-${XUI_DB_DSN:-}}"
            [[ -n ${XUI_DB_DSN:-} ]] || die "XUI_DB_DSN is missing."
            export PGDATABASE="$XUI_DB_DSN"
            command -v psql >/dev/null 2>&1 || die "psql is required for PostgreSQL."
            command -v pg_dump >/dev/null 2>&1 || die "pg_dump is required for PostgreSQL."
            ;;
        *)
            export XUI_DB_TYPE="sqlite"
            export XUI_SOURCE_DB="${XUI_SOURCE_DB:-${XUI_DB_FOLDER:-/etc/x-ui}/x-ui.db}"
            ;;
    esac
}

load_panel_environment
PANEL_HELPER="$SOURCE_DIR/src/tools/panel_settings.py"
OLD_THEME_SETTING=$(python3 "$PANEL_HELPER" get subThemeDir)

if [[ -L "$CURRENT_LINK" ]]; then
    INSTALLED_BEFORE=true
    OLD_TARGET=$(readlink -f "$CURRENT_LINK")
elif [[ -e "$CURRENT_LINK" ]]; then
    die "$CURRENT_LINK exists but is not a symbolic link."
fi
if [[ "$UPDATE" == true && "$INSTALLED_BEFORE" == false ]]; then
    die "The dashboard is not installed yet. Run the normal install command first."
fi

for unit in "$HISTORY_SERVICE" "$SYNC_SERVICE" "$SYNC_TIMER"; do
    [[ ! -f "/etc/systemd/system/$unit" ]] || cp -a "/etc/systemd/system/$unit" "$WORK_DIR/backup/$unit"
done
[[ ! -f /usr/local/bin/theme ]] || cp -a /usr/local/bin/theme "$WORK_DIR/backup/theme"
[[ ! -d "$CONFIG_DIR" ]] || cp -a "$CONFIG_DIR" "$WORK_DIR/config-backup"

[[ ! -e "$INSTALL_ROOT" ]] || HAD_INSTALL_ROOT=true
[[ ! -e "$CONFIG_DIR" ]] || HAD_CONFIG=true
[[ ! -e "$DATA_DIR" ]] || HAD_DATA=true
[[ ! -e "$BACKUP_DIR" ]] || HAD_BACKUPS=true
MUTATION_STARTED=true
install -d -m 0755 "$INSTALL_ROOT/releases" "$CONFIG_DIR" "$DATA_DIR" "$BACKUP_DIR"
chmod 0700 "$CONFIG_DIR" "$DATA_DIR" "$BACKUP_DIR"

timestamp=$(date -u +%Y%m%dT%H%M%SZ)
backup_extension="sqlite3"
[[ "$XUI_DB_TYPE" != postgres ]] || backup_extension="dump"
log "Backing up the 3X-UI database"
DB_BACKUP_PATH="$BACKUP_DIR/x-ui-${timestamp}.${backup_extension}"
SETTING_BACKUP_PATH="$BACKUP_DIR/subThemeDir-${timestamp}.txt"
python3 "$PANEL_HELPER" backup "$DB_BACKUP_PATH"
printf '%s\n' "$OLD_THEME_SETTING" >"$SETTING_BACKUP_PATH"
chmod 0600 "$SETTING_BACKUP_PATH"

if [[ ! -f "$CONFIG_DIR/previous_theme_dir" ]]; then
    printf '%s' "$OLD_THEME_SETTING" >"$CONFIG_DIR/previous_theme_dir"
fi
printf '%s\n' "$REPO" >"$CONFIG_DIR/repo"
printf '%s\n' "$REF" >"$CONFIG_DIR/ref"
printf '%s\n' "$PANEL_SERVICE" >"$CONFIG_DIR/panel_service"

if [[ -r "$CONFIG_DIR/history_port" ]]; then
    HISTORY_PORT=$(<"$CONFIG_DIR/history_port")
    [[ "$HISTORY_PORT" =~ ^[0-9]+$ ]] || die "Stored history port is invalid."
else
    HISTORY_PORT=$(python3 - <<'PY'
import socket
for port in range(2097, 2198):
    try:
        with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as sock:
            sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
            sock.bind(("0.0.0.0", port))
        print(port)
        break
    except OSError:
        continue
else:
    raise SystemExit("No free TCP port was found between 2097 and 2197")
PY
    )
    printf '%s\n' "$HISTORY_PORT" >"$CONFIG_DIR/history_port"
fi
chmod 0600 "$CONFIG_DIR"/*

version=$(tr -d '[:space:]' <"$SOURCE_DIR/VERSION")
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+([.-][A-Za-z0-9.-]+)?$ ]] || die "VERSION is invalid."
RELEASE_DIR="$INSTALL_ROOT/releases/${version}-${timestamp}-$$"
install -d -m 0755 "$RELEASE_DIR/theme" "$RELEASE_DIR/service" "$RELEASE_DIR/tools" "$RELEASE_DIR/bin" "$RELEASE_DIR/nginx"
install -m 0644 "$SOURCE_DIR/src/theme/index.html" "$RELEASE_DIR/theme/index.html"
install -m 0755 "$SOURCE_DIR/src/service/history_service.py" "$RELEASE_DIR/service/history_service.py"
install -m 0755 "$SOURCE_DIR/src/tools/panel_settings.py" "$RELEASE_DIR/tools/panel_settings.py"
install -m 0755 "$SOURCE_DIR/src/bin/theme" "$RELEASE_DIR/bin/theme"
install -m 0755 "$SOURCE_DIR/src/bin/same-origin" "$RELEASE_DIR/bin/same-origin"
install -m 0644 "$SOURCE_DIR/src/nginx/subscription-dashboard.conf.template" "$RELEASE_DIR/nginx/subscription-dashboard.conf.template"

python3 - "$RELEASE_DIR/theme/index.html" "$HISTORY_PORT" "$SAME_ORIGIN" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
content = path.read_text(encoding="utf-8")
placeholder = "__HISTORY_API_PORT__"
if content.count(placeholder) != 1:
    raise SystemExit(f"expected one {placeholder} placeholder")
content = content.replace(placeholder, sys.argv[2])
same_origin_placeholder = "__HISTORY_API_SAME_ORIGIN__"
if content.count(same_origin_placeholder) != 1:
    raise SystemExit(f"expected one {same_origin_placeholder} placeholder")
content = content.replace(same_origin_placeholder, "1" if sys.argv[3] == "true" else "0")
path.write_text(content, encoding="utf-8")
PY

ln -s "$RELEASE_DIR" "$INSTALL_ROOT/.current.new"
mv -Tf "$INSTALL_ROOT/.current.new" "$CURRENT_LINK"
install -m 0755 "$RELEASE_DIR/bin/theme" /usr/local/bin/theme
install -m 0644 "$SOURCE_DIR/src/systemd/$HISTORY_SERVICE" "/etc/systemd/system/$HISTORY_SERVICE"
install -m 0644 "$SOURCE_DIR/src/systemd/$SYNC_SERVICE" "/etc/systemd/system/$SYNC_SERVICE"
install -m 0644 "$SOURCE_DIR/src/systemd/$SYNC_TIMER" "/etc/systemd/system/$SYNC_TIMER"
systemctl daemon-reload

log "Activating the subscription template"
PANEL_CHANGED=true
python3 "$RELEASE_DIR/tools/panel_settings.py" set subThemeDir "$MANAGED_THEME_DIR"
/usr/local/bin/theme sync --quiet
systemctl enable --now "$HISTORY_SERVICE" "$SYNC_TIMER" >/dev/null
systemctl restart "$HISTORY_SERVICE"
if [[ "$NO_PANEL_RESTART" == true ]]; then
    # Some panels carry live tunnels; restarting the panel also restarts Xray
    # and drops every connected client for a few seconds.  The template files
    # are replaced atomically, so an operator who cannot afford that blip can
    # restart the panel later by hand.
    log "$PANEL_SERVICE was NOT restarted (--no-panel-restart). Run 'systemctl restart $PANEL_SERVICE' in a quiet moment if the page keeps the old template."
else
    systemctl restart "$PANEL_SERVICE"
fi

cert=$(python3 "$RELEASE_DIR/tools/panel_settings.py" get subCertFile)
key=$(python3 "$RELEASE_DIR/tools/panel_settings.py" get subKeyFile)
scheme="http"
curl_options=(-fsS)
if [[ -n "$cert" && -n "$key" && -r "$cert" && -r "$key" ]]; then
    scheme="https"
    curl_options=(-kfsS)
fi
healthy=false
for _ in {1..20}; do
    if curl "${curl_options[@]}" --max-time 3 "${scheme}://127.0.0.1:${HISTORY_PORT}/healthz" >/dev/null 2>&1; then
        healthy=true
        break
    fi
    sleep 1
done
[[ "$healthy" == true ]] || {
    journalctl -u "$HISTORY_SERVICE" -n 20 --no-pager >&2 || true
    die "The history API did not pass its health check."
}

if [[ "$SAME_ORIGIN" == true ]]; then
    "$RELEASE_DIR/bin/same-origin" enable
    /usr/local/bin/theme sync --quiet
fi

PANEL_CHANGED=false
show_install_result
