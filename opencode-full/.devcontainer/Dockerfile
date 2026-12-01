# Use a more recent and stable base image
FROM mcr.microsoft.com/vscode/devcontainers/base:debian

# Enable new "BUILDKIT" mode for Docker CLI
ENV DOCKER_BUILDKIT=1

# Ensure proper ownership and permissions for vscode user
# RUN chown -R vscode:vscode /home/vscode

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

# Keep container running (this is crucial for dev containers)
CMD ["sleep", "infinity"]