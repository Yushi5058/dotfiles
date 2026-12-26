# 01-aliases.zsh — Aliases

alias ls="eza -A --icons=auto"
alias ll="eza -A --icons -l"
alias lt="eza --tree --icons -A"
alias cat="bat"
alias dots="chezmoi update"
alias home="cd ~"
alias c="clear"

# --- Podman containers (rootless) ---
# Containers live in ~/.local/share/containers/storage; `podman ps` shows only
# running containers — use `podman ps -a` to see exited ones after a reboot.

# --- Oracle 21c Podman Config ---
# Image: localhost/oracle/database:21.3.0-ee (Oracle Database 21.3.0 Enterprise Edition)
# Data volume: oracle21c_data. ORACLE_SID is required for local SYSDBA/bequeath connections.
ORACLE_IMAGE=localhost/oracle/database:21.3.0-ee
ORACLE_CONTAINER=oracle21c
oracle-init() {
    if podman container exists "$ORACLE_CONTAINER"; then
        echo "$ORACLE_CONTAINER container already exists; use oracle-start" >&2
        return 0
    fi
    local ora_pass
    if [[ -r ~/.config/oracle/oracle_pwd ]]; then
        ora_pass="$(cat ~/.config/oracle/oracle_pwd)"
    else
        read -s "?Enter Oracle SYS password: " ora_pass || return 1
    fi
    [[ -n "$ora_pass" ]] || return 1
    podman run -d --name "$ORACLE_CONTAINER" --hostname "$ORACLE_CONTAINER" \
        -p 1521:1521 -p 5500:5500 \
        -e ORACLE_PWD="$ora_pass" \
        --shm-size=2g \
        -v oracle21c_data:/opt/oracle/oradata \
        --restart unless-stopped \
        "$ORACLE_IMAGE"
}
oracle-start() {
    if podman container exists "$ORACLE_CONTAINER"; then
        podman start "$ORACLE_CONTAINER"
    else
        echo "$ORACLE_CONTAINER container absent — creating from the existing image + volume (first start initializes the DB)" >&2
        oracle-init
    fi
}
alias oracle-sql='podman exec -i -e TERM=xterm "$ORACLE_CONTAINER" env ORACLE_SID=ORCLCDB sqlplus "$@"'
alias oracle-rman='podman exec -i -e TERM=xterm "$ORACLE_CONTAINER" env ORACLE_SID=ORCLCDB rman "$@"'
alias oracle-sys='rlwrap podman exec -i -e TERM=xterm "$ORACLE_CONTAINER" env ORACLE_SID=ORCLCDB sqlplus / as sysdba'
alias oracle-stop='podman stop "$ORACLE_CONTAINER"'
alias oracle-logs='podman logs -f "$ORACLE_CONTAINER"'
alias oracle-alert='podman exec "$ORACLE_CONTAINER" tail -f /opt/oracle/diag/rdbms/orclcdb/ORCLCDB/trace/alert_ORCLCDB.log'
oracle-status() {
    podman ps --filter "name=$ORACLE_CONTAINER" --format 'table {{.Names}}\t{{.Status}}\t{{.Ports}}'
    podman exec "$ORACLE_CONTAINER" lsnrctl status 2>/dev/null || true
}

# Discord (XWayland: avoids Wayland renderer reloads)
alias discord='command discord --ozone-platform=x11'

# MSSQL (project: asclepius). Container/volume names match docs/DATABASE.md
# (asclepius-mssql-2025-express, host port 14334).
MSSQL_CONTAINER=asclepius-mssql-2025-express
MSSQL_VOLUME=asclepius-mssql-2025-express-data
MSSQL_IMAGE=mcr.microsoft.com/mssql/server:2025-latest
mssql-start() {
    if podman container exists "$MSSQL_CONTAINER"; then
        podman start "$MSSQL_CONTAINER"
        return
    fi
    local sa_pass
    read -s "?Enter SA password: " sa_pass || return 1
    [[ -n "$sa_pass" ]] || return 1
    podman run -d \
        -e "ACCEPT_EULA=Y" -e "MSSQL_SA_PASSWORD=$sa_pass" -e "MSSQL_PID=Express" \
        -p 14334:1433 --name "$MSSQL_CONTAINER" --hostname "$MSSQL_CONTAINER" \
        -v "$MSSQL_VOLUME:/var/opt/mssql" \
        --restart unless-stopped "$MSSQL_IMAGE"
}
alias mssql-stop='podman stop "$MSSQL_CONTAINER"'
mssql-sql() {
    mssql-start
}

# Ollama (native systemd service, CPU-only host). Models sized for 16 GB RAM.
alias ollama-status='systemctl status ollama --no-pager && ollama list'
alias deepseek='ollama run deepseek-r1:8b'

# Android/Waydroid
alias android-on="sudo systemctl start waydroid-container && waydroid show-full-ui"
alias android-off="waydroid session stop && sudo waydroid container stop && sudo systemctl stop waydroid-container"

# Suffix aliases
alias -s md="bat"
alias -s py="$EDITOR"
alias -s json="jless"
alias -s html="xdg-open"

# zmv helpers
alias zcp='zmv -C'
alias zln='zmv -L'
