# 01-aliases.zsh — Aliases

alias ls="eza -A --icons=auto"
alias ll="eza -A --icons -l"
alias lt="eza --tree --icons -A"
alias cat="bat"
alias dots="chezmoi update"
alias home="cd ~"
alias c="clear"

# --- Oracle 21c Podman Config ---
# Image: localhost/oracle/database:21.3.0-ee (Oracle Database 21.3.0 Enterprise Edition)
# Data volume: oracle21c_data. ORACLE_SID is required for local SYSDBA/bequeath connections.
ORACLE_IMAGE=localhost/oracle/database:21.3.0-ee
# Container is not defined yet (only image + volume exist): create it once here.
oracle-init() {
    read -s "?Enter Oracle SYS password: " ora_pass || return 1
    podman run -d --name oracle21c --hostname oracle21c \
        -p 1521:1521 -p 5500:5500 \
        -e ORACLE_PWD="$ora_pass" \
        --shm-size=2g \
        -v oracle21c_data:/opt/oracle/oradata \
        --restart unless-stopped \
        "$ORACLE_IMAGE"
}
alias oracle-sql='podman exec -i -e TERM=xterm oracle21c env ORACLE_SID=ORCLCDB sqlplus "$@"'
alias oracle-rman='podman exec -i -e TERM=xterm oracle21c env ORACLE_SID=ORCLCDB rman "$@"'
alias oracle-sys='rlwrap podman exec -i -e TERM=xterm oracle21c env ORACLE_SID=ORCLCDB sqlplus / as sysdba'
alias oracle-start='podman start oracle21c'
alias oracle-stop='podman stop oracle21c'
alias oracle-logs='podman logs -f oracle21c'
alias oracle-alert='podman exec oracle21c tail -f /opt/oracle/diag/rdbms/orclcdb/ORCLCDB/trace/alert_ORCLCDB.log'
oracle-status() {
    podman ps --filter name=oracle21c --format 'table {{.Names}}\t{{.Status}}\t{{.Ports}}'
    podman exec oracle21c lsnrctl status 2>/dev/null || true
}

# Discord (XWayland: avoids Wayland renderer reloads)
alias discord='command discord --ozone-platform=x11'

# MSSQL (project: asclepius). Local image is 2025-latest, data volume asclepius-mssql-data.
MSSQL_CONTAINER=mssql-asclepius
MSSQL_IMAGE=mcr.microsoft.com/mssql/server:2025-latest
alias mssql-start='podman start mssql-asclepius'
alias mssql-stop='podman stop mssql-asclepius'
mssql-sql() {
    if ! podman ps -a --format '{{.Names}}' | grep -qx "$MSSQL_CONTAINER"; then
        read -s "?Enter SA password: " sa_pass || return 1
        podman run -e "ACCEPT_EULA=Y" -e "MSSQL_SA_PASSWORD=$sa_pass" \
           -e "MSSQL_PID=Developer" \
           -p 1433:1433 --name "$MSSQL_CONTAINER" --hostname "$MSSQL_CONTAINER" \
           -v asclepius-mssql-data:/var/opt/mssql \
           --restart unless-stopped \
           -d "$MSSQL_IMAGE"
    fi
    podman start "$MSSQL_CONTAINER"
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
