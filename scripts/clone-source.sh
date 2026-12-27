#!/usr/bin/env bash
set -e
: "${KERNEL_SRC:=$WORK_DIR/kernel_src}"
mkdir -p "$KERNEL_SRC"
SEIRAN_REPO="${SEIRAN_REPO:-https://github.com/The-Angel-Place-Sapphire/kernel_xiaomi_sapphire}"
SEIRAN_BRANCH="${SEIRAN_BRANCH:-lineage-23.2-7.3}"
echo "[INFO] Cloning $SEIRAN_REPO@$SEIRAN_BRANCH ..."
for attempt in 1 2 3; do
  git clone --recursive --branch "$SEIRAN_BRANCH" "$SEIRAN_REPO" "$KERNEL_SRC" --depth=1 && break
  echo "[WARN] Attempt $attempt failed, retrying in 30s..."
  rm -rf "$KERNEL_SRC" && mkdir -p "$KERNEL_SRC"
  sleep 30
done
[ -d "$KERNEL_SRC/.git" ] || { echo "[ERROR] clone failed"; exit 1; }
KERNEL_SHA=$(git -C "$KERNEL_SRC" rev-parse --short=7 HEAD 2>/dev/null || echo "unknown")
echo "KERNEL_SHA=$KERNEL_SHA" >> "${GITHUB_ENV:-/dev/null}"
echo "KERNEL_SRC=$KERNEL_SRC" >> "${GITHUB_ENV:-/dev/null}"
echo "[OK] Source cloned"