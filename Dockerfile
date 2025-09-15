# syntax=docker/dockerfile:1
FROM ubuntu:24.04

ARG USERNAME=dev
ARG UID=1000
ARG GID=1000
ARG DEBIAN_FRONTEND=noninteractive

# Base tools (plus tzdata for timezone, tar/curl for installing Neovim)
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      bash-completion ca-certificates curl git tmux less sudo \
      build-essential pkg-config openssh-client locales tzdata tar \
 && rm -rf /var/lib/apt/lists/*

# Locale
RUN locale-gen en_US.UTF-8 && update-locale LANG=en_US.UTF-8

# ---- Timezone: Asia/Tokyo ----
ENV TZ=Asia/Tokyo
RUN ln -snf /usr/share/zoneinfo/$TZ /etc/localtime \
 && echo $TZ > /etc/timezone \
 && dpkg-reconfigure -f noninteractive tzdata

# ---- Neovim (official GitHub "stable" tarball) ----
# Detect arch (arm64 vs x86_64), download, unpack to /opt, and symlink onto PATH.
RUN set -eux; \
  arch="$(uname -m)"; \
  case "$arch" in \
    aarch64|arm64)  file1="nvim-linux-arm64.tar.gz"; file2="";; \
    x86_64|amd64)   file1="nvim-linux-x86_64.tar.gz"; file2="nvim-linux64.tar.gz";; \
    *) echo "Unsupported arch: $arch" >&2; exit 1;; \
  esac; \
  cd /tmp; \
  curl -fSLO "https://github.com/neovim/neovim/releases/download/stable/${file1}" \
    || { [ -n "$file2" ] && curl -fSLO "https://github.com/neovim/neovim/releases/download/stable/${file2}"; }; \
  tarball="$(ls /tmp/nvim-linux*.tar.gz)"; \
  rm -rf /opt/nvim; \
  tar -C /opt -xzf "$tarball"; \
  ln -sf /opt/nvim-linux*/bin/nvim /usr/local/bin/nvim; \
  rm "$tarball"

# ---- Non-root user setup (IDEMPOTENT) ----
# Create a user and group with specified UID/GID.
# This is idempotent: it works even if the GID or UID already exists.
RUN set -eux; \
    # Check if a group with the target GID exists.
    if getent group "${GID}" > /dev/null 2>&1; then \
        # If the GID exists, find its name.
        EXISTING_GROUP_NAME=$(getent group "${GID}" | cut -d: -f1); \
        # If the existing group's name is NOT our target username, rename it.
        if [ "${EXISTING_GROUP_NAME}" != "${USERNAME}" ]; then \
            groupmod -n "${USERNAME}" "${EXISTING_GROUP_NAME}"; \
        fi; \
    else \
        # If the GID does not exist, create the group.
        groupadd -g "${GID}" "${USERNAME}"; \
    fi; \
    # Check if a user with the target UID exists.
    if getent passwd "${UID}" > /dev/null 2>&1; then \
        # If the UID exists, modify the user to have the correct name, group, and home directory.
        EXISTING_USER_NAME=$(getent passwd "${UID}" | cut -d: -f1); \
        usermod -l "${USERNAME}" -u "${UID}" -g "${GID}" -d "/home/${USERNAME}" -m "${EXISTING_USER_NAME}"; \
    else \
        # If the UID does not exist, create the user with a home directory.
        useradd -m -u "${UID}" -g "${GID}" -s /bin/bash "${USERNAME}"; \
    fi; \
    # Grant sudo privileges without a password.
    echo "${USERNAME} ALL=(ALL) NOPASSWD:ALL" > "/etc/sudoers.d/90-${USERNAME}"; \
    # Ensure the new user owns their home directory.
    chown -R "${USERNAME}:${USERNAME}" "/home/${USERNAME}" ; \
    
    # For ownership problem of cache directory
    mkdir -p /home/${USERNAME}/.cache /home/${USERNAME}/.npm; \
    chown -R ${USERNAME}:${USERNAME} /home/${USERNAME}/.cache /home/${USERNAME}/.npm
# Make nvim the default editor by pointing to the correct path
RUN update-alternatives --install /usr/bin/vi vi /usr/local/bin/nvim 60 \
 && update-alternatives --install /usr/bin/vim vim /usr/local/bin/nvim 60 \
 && update-alternatives --install /usr/bin/editor editor /usr/local/bin/nvim 60

USER ${USERNAME}
WORKDIR /workspace

# Nice shell defaults
RUN echo 'set -o vi' >> ~/.bashrc && echo 'alias ll="ls -alF"' >> ~/.bashrc


