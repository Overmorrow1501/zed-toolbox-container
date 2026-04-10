#!/usr/bin/env bash
# run-zed-dev.sh — Launch ZED editor in a rootless Podman container
# Supports native Wayland and XWayland rendering modes.
#
# Usage:
#   ./run-zed-dev.sh [--wayland|--xwayland] [--shell] [--help]
#
#   --wayland    Use native Wayland compositor socket (default if $WAYLAND_DISPLAY is set)
#   --xwayland   Use XWayland / X11 socket
#   --shell      Drop into bash instead of launching ZED (useful for debugging)
#   --attach     Runs Zed with --foreground option
#   --help       Show this help message

set -euo pipefail
# ── Requirements ──────────────────────────────────────────────────────────────────

if ! command -v podman >/dev/null 2>&1; then
  echo "podman could not be found"
  exit 1
fi

if ! command -v runc >/dev/null 2>&1; then
  echo "runc could not be found"
  exit 1
fi

# ── Defaults ──────────────────────────────────────────────────────────────────
IMAGE="localhost/zed"
CONTAINER_NAME="zed-dev"
ZED_CMD=(bash -c 'zed --foreground')
ATTACH=false
# so `podman run --rm` waits for the window to close

# Auto-detect display mode: prefer Wayland if the socket exists
if [[ -n "${WAYLAND_DISPLAY:-}" && -S "${XDG_RUNTIME_DIR:-}/${WAYLAND_DISPLAY}" ]]; then
  DISPLAY_MODE="wayland"
else
  DISPLAY_MODE="xwayland"
fi

# ── Argument parsing ──────────────────────────────────────────────────────────
SHELL_MODE=false
while [[ $# -gt 0 ]]; do
  case "$1" in
  --wayland) DISPLAY_MODE="wayland" ;;
  --xwayland) DISPLAY_MODE="xwayland" ;;
  --shell) SHELL_MODE=true ;;
  --attach) ATTACH=true ;;
  --help | -h)
    sed -n '2,12{/^#/s/^# \?//p}' "$0"
    exit 0
    ;;
  *)
    echo "Unknown option: $1  (use --help for usage)"
    exit 1
    ;;
  esac
  shift
done

if $SHELL_MODE; then
  ZED_CMD=(bash)
fi

# ── Common volume mounts ──────────────────────────────────────────────────────
VOLUME_FLAGS=(
  -v "${HOME}/library:/home/podman/library:z"
  -v "${HOME}/.config/zed:/home/podman/.config/zed:z"
  # Persistent inner-container image storage (survives restarts)
  -v "/tmp/zed_podman:/home/podman/.local/share/containers"
)

# ── Common podman flags (shared between both modes) ───────────────────────────
COMMON_FLAGS=(
  --rm
  --interactive
  --tty
  --name "${CONTAINER_NAME}"
  --userns=keep-id
  --user podman
  # Nested rootless Podman requirements
  --device /dev/fuse
  --security-opt label=disable
  #  --security-opt unmask=ALL
  # GPU
  --device /dev/dri
)
if ! $ATTACH; then
  COMMON_FLAGS+=(--detach)
fi

# ── Mode-specific display flags ───────────────────────────────────────────────
DISPLAY_FLAGS=()

case "$DISPLAY_MODE" in

wayland)
  WAYLAND_SOCK="${WAYLAND_DISPLAY:-wayland-0}"
  HOST_SOCKET="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/${WAYLAND_SOCK}"

  if [[ ! -S "${HOST_SOCKET}" ]]; then
    echo "ERROR: Wayland socket not found at ${HOST_SOCKET}"
    echo "       Try --xwayland instead, or check your Wayland session."
    exit 1
  fi

  # Mount socket directly under /tmp — /tmp is always world-writable,
  # so the 'podman' user inside the container can open it.
  # A subdirectory like /tmp/runtime-dir/ fails because Podman creates
  # it as root when setting up the bind mount, blocking the unprivileged user.
  DISPLAY_FLAGS=(
    -v "${HOST_SOCKET}:/tmp/${WAYLAND_SOCK}"
    -e WAYLAND_DISPLAY="${WAYLAND_SOCK}"
    -e XDG_RUNTIME_DIR=/tmp
    # Also expose X11 as fallback
    -v /tmp/.X11-unix:/tmp/.X11-unix:ro
    -e DISPLAY="${DISPLAY:-:0}"
    # Force ZED / winit onto the Wayland backend
    -e WINIT_UNIX_BACKEND=wayland
    -e GDK_BACKEND=wayland
  )
  echo ">>> Display mode : Wayland  (${HOST_SOCKET})"
  ;;

xwayland)
  if [[ -z "${DISPLAY:-}" ]]; then
    echo "ERROR: \$DISPLAY is not set. Is an X11/XWayland server running?"
    exit 1
  fi

  DISPLAY_FLAGS=(
    -v /tmp/.X11-unix:/tmp/.X11-unix:ro
    -e DISPLAY="${DISPLAY}"
    # Explicitly disable Wayland so ZED doesn't try and fail
    -e WAYLAND_DISPLAY=""
  )
  echo ">>> Display mode : XWayland (DISPLAY=${DISPLAY})"
  ;;
esac

# ── Remove stale container if it already exists (e.g. previous crash) ─────────
if podman container exists "${CONTAINER_NAME}" 2>/dev/null; then
  echo ">>> Removing stale container '${CONTAINER_NAME}' ..."
  podman rm -f "${CONTAINER_NAME}" >/dev/null
fi

# ── Launch ────────────────────────────────────────────────────────────────────
echo ">>> Launching ${IMAGE} → ${ZED_CMD[*]}"
echo ""

podman run \
  "${COMMON_FLAGS[@]}" \
  "${DISPLAY_FLAGS[@]}" \
  "${VOLUME_FLAGS[@]}" \
  "${IMAGE}" \
  "${ZED_CMD[@]}"
