# Use a more recent and stable base image
FROM mcr.microsoft.com/vscode/devcontainers/base:debian

# Enable new "BUILDKIT" mode for Docker CLI
ENV DOCKER_BUILDKIT=1

# Ensure proper ownership and permissions for vscode user
# RUN chown -R vscode:vscode /home/vscode

USER root

# No passwordless sudo: with systempaths=unconfined, root in the container can write
# /proc/sys/kernel/core_pattern and become root on the host (see README.md).
# The common-utils feature runs with "sudoers": false, so it does not add the entry back.
RUN rm -f /etc/sudoers.d/vscode

# Docker Engine from Docker's apt repository, with the rootless extras. The rootful daemon is
# never started. docker-ce-rootless-extras installs rootlesskit as /usr/bin/rootlesskit; never
# copy or move it (on Ubuntu 24.04+ hosts, Ubuntu's AppArmor profile for that path is what lets
# it create user namespaces). The build fails unless the key file that download.docker.com serves
# holds exactly one key, Docker's apt signing key ("Docker Release (CE deb)", fingerprint
# 9DC8 5822 9FC7 DD38 854A E2D8 8D81 803C 0EBF CD88); apt trusts every key in a Signed-By file.
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl gnupg uidmap libcap2-bin iptables slirp4netns \
 && install -m 0755 -d /etc/apt/keyrings \
 && curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc \
 && gnupg_home="$(mktemp -d)" \
 && [ "$(gpg --homedir "${gnupg_home}" --show-keys --with-colons /etc/apt/keyrings/docker.asc \
      | awk -F: '$1 == "pub" { getline; print $10 }')" = 9DC858229FC7DD38854AE2D88D81803C0EBFCD88 ] \
 && rm -rf "${gnupg_home}" \
 && chmod a+r /etc/apt/keyrings/docker.asc \
 && . /etc/os-release \
 && printf 'Types: deb\nURIs: https://download.docker.com/linux/debian\nSuites: %s\nComponents: stable\nSigned-By: /etc/apt/keyrings/docker.asc\n' \
      "${VERSION_CODENAME}" > /etc/apt/sources.list.d/docker.sources \
 && apt-get update \
 && apt-get install -y --no-install-recommends docker-ce docker-ce-cli docker-ce-rootless-extras \
      docker-buildx-plugin docker-compose-plugin \
 && rm -rf /var/lib/apt/lists/*

# Subordinate IDs for the rootless daemon: exactly this range, replacing any line the base image has.
# newuidmap/newgidmap get file capabilities in the strip-setuid feature, after every package install.
RUN sed -i '/^vscode:/d' /etc/subuid /etc/subgid \
 && echo 'vscode:100000:65536' | tee -a /etc/subuid >> /etc/subgid

# Docker's runtime directory (socket, pid file) and data root. Nothing can create them at runtime
# without root, and both sit under the home folder so the Dev Containers CLI's chown -R follows
# a UID change. The data root's owner carries over into the named volume mounted on it.
RUN install -d -m 0755 -o vscode -g vscode /home/vscode/.local /home/vscode/.local/share \
 && install -d -m 0700 -o vscode -g vscode /home/vscode/.docker-run \
 && install -d -m 0710 -o vscode -g vscode /home/vscode/.local/share/docker

COPY --chmod=0755 start-docker.sh /usr/local/bin/start-docker.sh

ARG OPENCODE_VERSION=latest

# Vendored copy of dev-container-features src/opencode/install.sh (feature v1.0.0)
COPY install-opencode.sh /tmp/install-opencode.sh
RUN VERSION="${OPENCODE_VERSION}" \
    _REMOTE_USER=vscode \
    _REMOTE_USER_HOME=/home/vscode \
    bash /tmp/install-opencode.sh \
    && rm /tmp/install-opencode.sh

# Switch back to vscode user
USER vscode
WORKDIR /workspace

# Set proper shell and add a proper command to keep container running
SHELL ["/bin/bash", "-c"]

# Start the rootless Docker daemon with the container; "overrideCommand": false keeps this
# ENTRYPOINT and the CMD below.
ENTRYPOINT ["/usr/local/bin/start-docker.sh"]

# Keep container running (this is crucial for dev containers)
CMD ["sleep", "infinity"]