#!/usr/bin/env bash
set -euo pipefail

if [[ -f /keys/agent_id_ed25519.pub ]]; then
    cp /keys/agent_id_ed25519.pub /home/jenkins/.ssh/authorized_keys
    chown jenkins:jenkins /home/jenkins/.ssh/authorized_keys
    chmod 600 /home/jenkins/.ssh/authorized_keys
fi

exec /usr/sbin/sshd -D

