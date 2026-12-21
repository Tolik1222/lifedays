#!/usr/bin/env bash
set -euo pipefail

if [[ -f /keys/deploy_id_ed25519.pub ]]; then
    cp /keys/deploy_id_ed25519.pub /home/deploy/.ssh/authorized_keys
    chown deploy:deploy /home/deploy/.ssh/authorized_keys
    chmod 600 /home/deploy/.ssh/authorized_keys
fi

nginx
exec /usr/sbin/sshd -D

