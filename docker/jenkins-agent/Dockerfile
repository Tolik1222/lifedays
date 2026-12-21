FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
    openjdk-17-jre-headless \
    openssh-server \
    openssh-client \
    git \
    curl \
    python3 \
    python3-pip \
    python3-venv \
    ca-certificates \
    && rm -rf /var/lib/apt/lists/*

RUN useradd -m -s /bin/bash jenkins \
    && mkdir -p /home/jenkins/.ssh /var/run/sshd \
    && chmod 700 /home/jenkins/.ssh \
    && chown -R jenkins:jenkins /home/jenkins

# Allow StrictHostKeyChecking=accept-new so BatchMode scp/ssh works cleanly on first deploy
RUN printf "Host 192.168.56.*\n    StrictHostKeyChecking accept-new\n    UserKnownHostsFile /home/jenkins/.ssh/known_hosts\n" >> /etc/ssh/ssh_config

COPY entrypoint.sh /entrypoint.sh
RUN sed -i 's/\r$//' /entrypoint.sh && chmod +x /entrypoint.sh \
    && git config --system --add safe.directory '*'

EXPOSE 22
ENTRYPOINT ["/entrypoint.sh"]
