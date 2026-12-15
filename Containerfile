# syntax=docker/dockerfile:1

ARG NODE_IMAGE=node:26-slim

# -----------------------------------------------------------------------------
# Stage 1: Download & verify standalone CLI binaries + Helm plugins
# -----------------------------------------------------------------------------
FROM ${NODE_IMAGE} AS tools-builder

ARG ASCIINEMA_VER=v3.2.1
ARG ASCIINEMA_HASH="1b405bbda565b33c3c4718de67fedc3535580603c0694b1ff3fb04f363430a20"
ARG YQ_VERSION=v4.53.3
ARG YQ_CHECKSUM="fa52a4e758c63d38299163fbdd1edfb4c4963247918bf9c1c5d31d84789eded4"
ARG JQ_VERSION=1.8.2
ARG JQ_CHECKSUM="b1c22172dd303f3be49e935aa56aa48a8b7a46e0bc838b4997d3bb451495870f"

ENV HELM_DATA_HOME=/opt/helm
ENV PATH=/out/bin:${PATH}

RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        ca-certificates curl git tar gzip && \
    rm -rf /var/lib/apt/lists/*

RUN mkdir -p /out/bin "${HELM_DATA_HOME}" && \
    curl -fsSL "https://github.com/asciinema/asciinema/releases/download/${ASCIINEMA_VER}/asciinema-x86_64-unknown-linux-gnu" -o /out/bin/asciinema && \
    echo "${ASCIINEMA_HASH}  /out/bin/asciinema" | sha256sum -c - && \
    curl -fsSL "https://github.com/mikefarah/yq/releases/download/${YQ_VERSION}/yq_linux_amd64" -o /out/bin/yq && \
    echo "${YQ_CHECKSUM}  /out/bin/yq" | sha256sum -c - && \
    curl -fsSL "https://github.com/jqlang/jq/releases/download/jq-${JQ_VERSION}/jq-linux-amd64" -o /out/bin/jq && \
    echo "${JQ_CHECKSUM}  /out/bin/jq" | sha256sum -c - && \
    chmod +x /out/bin/asciinema /out/bin/yq /out/bin/jq

RUN HELM_INSTALL_DIR=/out/bin USE_SUDO=false \
    bash -c 'curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash' && \
    /out/bin/helm plugin install https://github.com/helm-unittest/helm-unittest

# -----------------------------------------------------------------------------
# Stage 2: Build Python virtual environment (keeps build-essential out of runtime)
# -----------------------------------------------------------------------------
FROM ${NODE_IMAGE} AS python-builder

RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        python3 python3-venv python3-dev build-essential && \
    rm -rf /var/lib/apt/lists/*

RUN python3 -m venv /opt/venv && \
    /opt/venv/bin/pip install --no-cache-dir --upgrade pip && \
    /opt/venv/bin/pip install --no-cache-dir \
        opentimelineio \
        otio-kdenlive-adapter \
        jinja2 \
        lxml \
        pyyaml

# -----------------------------------------------------------------------------
# Stage 3: Final Runtime Sandbox
# -----------------------------------------------------------------------------
FROM ${NODE_IMAGE}

ARG USERNAME=agent
ARG UID=1000
ARG GID=1000
ARG INSTALL_BROWSER=true
ARG INSTALL_MEDIA=true

ENV LANG=C.UTF-8 \
    LC_ALL=C.UTF-8 \
    SHELL=/usr/bin/bash \
    HOME=/home/${USERNAME} \
    HELM_DATA_HOME=/opt/helm \
    COLORTERM=truecolor \
    PATH="/opt/venv/bin:/home/${USERNAME}/.local/bin:/usr/local/bin:${PATH}"

RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        ca-certificates curl gpg git-core gh openssh-client \
        tmux vim-nox python3 ripgrep rsync pv bzip2 && \
    if [ "${INSTALL_BROWSER}" = "true" ]; then \
        apt-get install -y --no-install-recommends \
            chromium fonts-liberation fonts-dejavu-core; \
    fi && \
    if [ "${INSTALL_MEDIA}" = "true" ]; then \
        apt-get install -y --no-install-recommends ffmpeg; \
    fi && \
    rm -rf /var/lib/apt/lists/*

# Copy pre-built tools and Python venv from builder stages
COPY --from=tools-builder /out/bin/ /usr/local/bin/
COPY --from=tools-builder /opt/helm /opt/helm
COPY --from=python-builder /opt/venv /opt/venv

# Remove default 'node' user if UID/GID collides, then create unprivileged agent user
RUN if id -u node >/dev/null 2>&1; then userdel -r node; fi && \
    groupadd --gid "${GID}" "${USERNAME}" && \
    useradd --uid "${UID}" --gid "${GID}" -m -s /bin/bash "${USERNAME}"

USER ${USERNAME}
WORKDIR ${HOME}

# Configure tmux with True Color (RGB) and CSI-u extended key passthrough
RUN printf '%s\n' \
    'set -g default-terminal "tmux-256color"' \
    'set -ga terminal-overrides ",xterm-256color:Tc"' \
    'set -g allow-passthrough on' \
    'set -s extended-keys on' \
    'set -g extended-keys-format csi-u' \
    'set -g set-clipboard on' \
    'set -g mouse off' \
    'set -as terminal-features "xterm*:extkeys"' > "${HOME}/.tmux.conf"

# Install Goose CLI
RUN curl -fsSL https://github.com/aaif-goose/goose/releases/download/stable/download_cli.sh | CONFIGURE=false bash

# Install pi.dev & RTK
RUN curl -fsSL https://pi.dev/install.sh | sh && \
    curl -fsSL https://raw.githubusercontent.com/rtk-ai/rtk/refs/heads/master/install.sh | sh && \
    rtk init -g --auto-patch --agent pi && \
    rtk telemetry disable

# Install agent skills and purge npm cache in the same layer
RUN npx --yes skills add JuliusBrussee/caveman --yes -g && \
    rm -rf "${HOME}/.npm" /tmp/*

# Generic, provider-neutral default configs
RUN mkdir -p "${HOME}/.pi/agent" "${HOME}/.config/goose" "${HOME}/src" && \
    printf '%s\n' \
        'GOOSE_TELEMETRY_ENABLED: false' \
        'GOOSE_THINKING_EFFORT: medium' > "${HOME}/.config/goose/config.yaml" && \
    printf '{\n  "%s/src": true\n}\n' "${HOME}" > "${HOME}/.pi/agent/trust.json" && \
    printf '{\n  "radiusIntroShown": true,\n  "fullscreenCopyOnSelect": false\n}\n' > "${HOME}/.pi/agent/settings.json"

ARG CACHE_BUST=0
RUN echo "${CACHE_BUST}" && pi update

WORKDIR ${HOME}/src
CMD ["tmux", "-u"]
