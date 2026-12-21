#!/usr/bin/env bash
set -euo pipefail

# Lightweight systemctl shim for Docker container (replaces systemd unit lifedays.service)
ACTION="${1:-}"
SERVICE="${2:-}"

if [[ "$SERVICE" != "lifedays.service" ]]; then
    echo "Unsupported service: $SERVICE" >&2
    exit 1
fi

PID_FILE="/var/log/lifedays/gunicorn.pid"
LOG_FILE="/var/log/lifedays/gunicorn.log"

stop_service() {
    if [[ -f "$PID_FILE" ]]; then
        OLD_PID=$(cat "$PID_FILE" || true)
        if [[ -n "$OLD_PID" ]] && kill -0 "$OLD_PID" 2>/dev/null; then
            kill "$OLD_PID" || true
            for _ in $(seq 1 10); do
                kill -0 "$OLD_PID" 2>/dev/null || break
                sleep 0.3
            done
            kill -9 "$OLD_PID" 2>/dev/null || true
        fi
        rm -f "$PID_FILE"
    fi
}

start_service() {
    if [[ ! -d /opt/lifedays/current ]]; then
        echo "/opt/lifedays/current does not exist" >&2
        exit 1
    fi
    su -s /bin/bash deploy -c "cd /opt/lifedays/current && /opt/lifedays/current/.venv/bin/gunicorn --daemon --workers 2 --bind 127.0.0.1:8000 --pid $PID_FILE --error-logfile $LOG_FILE --access-logfile - app:app"
    for _ in $(seq 1 20); do
        if [[ -f "$PID_FILE" ]] && kill -0 "$(cat "$PID_FILE")" 2>/dev/null; then
            exit 0
        fi
        sleep 0.25
    done
    echo "Gunicorn failed to start" >&2
    exit 1
}

case "$ACTION" in
    restart)
        stop_service
        start_service
        ;;
    start)
        start_service
        ;;
    stop)
        stop_service
        ;;
    *)
        echo "Unsupported action: $ACTION" >&2
        exit 1
        ;;
esac

