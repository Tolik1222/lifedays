FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
    openssh-server \
    sudo \
    nginx \
    curl \
    python3 \
    python3-pip \
    python3-venv \
    ca-certificates \
    && rm -rf /var/lib/apt/lists/*

RUN useradd -m -s /bin/bash deploy \
    && mkdir -p /home/deploy/.ssh /opt/lifedays/incoming /opt/lifedays/releases /var/run/sshd /var/log/lifedays \
    && chmod 700 /home/deploy/.ssh \
    && chown -R deploy:deploy /home/deploy /opt/lifedays /var/log/lifedays \
    && echo "deploy ALL=(ALL) NOPASSWD: /usr/bin/systemctl" > /etc/sudoers.d/deploy-systemctl \
    && chmod 440 /etc/sudoers.d/deploy-systemctl

COPY config/nginx.conf /etc/nginx/sites-available/lifedays
RUN rm -f /etc/nginx/sites-enabled/default \
    && ln -sf /etc/nginx/sites-available/lifedays /etc/nginx/sites-enabled/lifedays

COPY docker/deploy-server/systemctl-shim.sh /usr/bin/systemctl
COPY docker/deploy-server/entrypoint.sh /entrypoint.sh
RUN sed -i 's/\r$//' /usr/bin/systemctl /entrypoint.sh && chmod +x /usr/bin/systemctl /entrypoint.sh

EXPOSE 22 80
ENTRYPOINT ["/entrypoint.sh"]
