# https://www.redhat.com/en/blog/podman-inside-container
# Containerfile.zed-dev
# Based on the official Podman-in-Podman image (Fedora-based)
# Adds ZED editor + Wayland/GPU dependencies on top
FROM quay.io/podman/stable:latest

USER root

# ── Wayland + GPU + font + ZED runtime dependencies ──────────────────────────
RUN dnf install --skip-unavailable -y \
        # Wayland client libs
        wayland-libs-client \
        glibc-langpack-en \
        xclock \
        libxkbcommon \
        # GPU / Vulkan (Mesa software fallback included)
        mesa-libGL \
        mesa-libEGL \
        mesa-vulkan-drivers \
        vulkan-loader \
        # Fonts & rendering
        fontconfig \
        freetype \
        curl \
        wget \
        bash \
        podman-docker \
        podman-tui \
        which \
        # Useful dev tools inside the container
        git \
        alsa-lib \
        # fuse-overlayfs is already in the base, but make sure
        fuse-overlayfs \
        age \
        less \
        curl \
        git \
        procps \
        sudo \
        fzf \
        zsh \
        man-db \
        unzip \
        gnupg2 \
        gh \
        iptables \
        ipset \
        iproute2 \
        dnsutils \
        aggregate \
        psmisc \
        jq \
        vim \
    && dnf clean all

# ── Install ZED as the 'podman' user (matches the base image's non-root user) ─
USER podman
ENV PATH="/home/podman/.local/bin:${PATH}"
ENV HOME=/home/podman
ENV SHELL=/bin/zsh
ENV EDITOR=vim
ENV VISUAL=vim
WORKDIR /home/podman

# Default powerline10k theme
ARG ZSH_IN_DOCKER_VERSION=1.2.0
RUN sh -c "$(wget -O- https://github.com/deluan/zsh-in-docker/releases/download/v${ZSH_IN_DOCKER_VERSION}/zsh-in-docker.sh)" -- \
  -p git \
  -p fzf \
  -a "source /usr/share/fzf/shell/key-bindings.zsh" \
#  -a "source /usr/share/doc/fzf/examples/completion.zsh" \
  -a "export PROMPT_COMMAND='history -a' && export HISTFILE=/commandhistory/.bash_history" \
  -x


RUN curl -fsSL https://zed.dev/install.sh | ZED_VERSION=0.229.0 bash

ENV PATH="/home/podman/.local/bin:${PATH}"
ENV HOME=/home/podman
# Tell ZED to use Wayland (not XWayland)
#ENV WAYLAND_DISPLAY=wayland-1
#ENV XDG_RUNTIME_DIR=/run/user/1000

# Default command: open ZED (override at runtime if needed)
CMD ["zed" "--foreground"]

## BUILD IT
# podman build -t zed:latest . 

## HOW TO RUN IT
#podman run --rm -it \
#  -e DISPLAY=$DISPLAY \
#  -e WAYLAND_DISPLAY="" \
#  -v /tmp/.X11-unix:/tmp/.X11-unix:ro \
#  -v $XDG_RUNTIME_DIR/$WAYLAND_DISPLAY:/tmp/runtime-dir/$WAYLAND_DISPLAY:ro \
#  -v $HOME/library:/home/podman/library \
#  -v $HOME/.config/zed:/home/podman/.config/zed \
#  -v /tmp/zed_podman:/home/podman/.local/share/containers \
#  --userns=keep-id \
#  --device /dev/dri \
#  --security-opt label=disable \
#  --user podman \
#  --device /dev/fuse \
#  localhost/zed zed --foreground
