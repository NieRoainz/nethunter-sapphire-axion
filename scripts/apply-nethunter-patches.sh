#!/usr/bin/env bash
set -e
: "${KERNEL_SRC:?}"
: "${WORK_DIR:?}"
PATCHES_DIR="${WORK_DIR}/nethunter-patches"
PATCHES_REPO="${NETHUNTER_PATCHES_REPO:-https://github.com/NieRoainz/kali-nethunter-kernel-patches}"
if [ ! -d "$PATCHES_DIR/.git" ]; then
  echo "[INFO] Cloning NetHunter patches from $PATCHES_REPO"
  git clone --depth=1 "$PATCHES_REPO" "$PATCHES_DIR"
fi
PATCH_FILE="$PATCHES_DIR/adapted/5.15/add-wifi-injection-5.15.patch"
[ -f "$PATCH_FILE" ] || { echo "[ERROR] patch file not found: $PATCH_FILE"; exit 1; }
cd "$KERNEL_SRC"
if git apply --reverse --check --whitespace=nowarn "$PATCH_FILE" >/dev/null 2>&1; then
  echo "[INFO] NetHunter wifi injection patch already applied"
else
  git apply --whitespace=nowarn "$PATCH_FILE"
  echo "[OK] NetHunter wifi injection patch applied"
fi
# Keep vermagic matching the device (no -dirty suffix) even though the tree is patched.
printf -- '-g9860b31beb0b\n' > .scmversion
echo "[INFO] Wrote .scmversion (-g9860b31beb0b)"
