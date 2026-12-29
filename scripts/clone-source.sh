#!/usr/bin/env bash
set -e
: "${KERNEL_SRC:=$WORK_DIR/kernel_src}"
mkdir -p "$KERNEL_SRC"
SEIRAN_REPO="${SEIRAN_REPO:-https://github.com/The-Angel-Place-Sapphire/kernel_xiaomi_sapphire}"
SEIRAN_BRANCH="${SEIRAN_BRANCH:-lineage-23.2}"
# Exact commit of the running device kernel (uname -v: 5.15.223-g9860b31beb0b).
# The vendor modules are built against this commit. Use it so module
# vermagic and symbol CRCs match. Leave empty to use the branch tip.
SEIRAN_COMMIT="${SEIRAN_COMMIT:-9860b31beb0b5f4d31f4be0947aba256f3e63946}"
echo "[INFO] Cloning $SEIRAN_REPO@$SEIRAN_BRANCH (commit ${SEIRAN_COMMIT:-tip}) ..."
for attempt in 1 2 3; do
  rm -rf "$KERNEL_SRC" && mkdir -p "$KERNEL_SRC"
  if [ -n "$SEIRAN_COMMIT" ]; then
    git init -q "$KERNEL_SRC"
    git -C "$KERNEL_SRC" remote add origin "$SEIRAN_REPO"
    git -C "$KERNEL_SRC" fetch --depth=1 origin "$SEIRAN_COMMIT" && \
    git -C "$KERNEL_SRC" checkout -q FETCH_HEAD && \
    git -C "$KERNEL_SRC" submodule update --init --recursive --depth=1 && break
  else
    git clone --recursive --branch "$SEIRAN_BRANCH" "$SEIRAN_REPO" "$KERNEL_SRC" --depth=1 && break
  fi
  echo "[WARN] Attempt $attempt failed, retrying in 30s..."
  sleep 30
done
[ -d "$KERNEL_SRC/.git" ] || { echo "[ERROR] clone failed"; exit 1; }
KERNEL_SHA=$(git -C "$KERNEL_SRC" rev-parse --short=7 HEAD 2>/dev/null || echo "unknown")
echo "KERNEL_SHA=$KERNEL_SHA" >> "${GITHUB_ENV:-/dev/null}"
echo "KERNEL_SRC=$KERNEL_SRC" >> "${GITHUB_ENV:-/dev/null}"
echo "[OK] Source cloned at $KERNEL_SHA"
