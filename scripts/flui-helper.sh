#!/usr/bin/env bash
# Single resilient launcher for flui-helper across Nix and local Cargo builds.
# Tries candidates in order and automatically falls through if a binary is
# missing, a broken symlink, or fails to exec (e.g., stale Nix glibc linker).

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SHELL_DIR="$(dirname -- "$SCRIPT_DIR")"

candidates=()
if [ -n "${FLUI_HELPER:-}" ]; then
    candidates+=("$FLUI_HELPER")
fi
candidates+=(
    "$SHELL_DIR/result/bin/flui-helper"
    "$SHELL_DIR/helpers/target/release/flui-helper"
)
if command -v flui-helper >/dev/null 2>&1; then
    candidates+=("$(command -v flui-helper)")
fi

last_status=127
for bin in "${candidates[@]}"; do
    [ -e "$bin" ] && [ -x "$bin" ] || continue
    "$bin" "$@"
    status=$?
    # 126 = cannot execute, 127 = missing file / missing dynamic linker
    if [ "$status" -ne 126 ] && [ "$status" -ne 127 ]; then
        exit "$status"
    fi
    last_status=$status
done

echo "flui-helper: no working binary found (run 'nix build' in $SHELL_DIR)" >&2
exit "$last_status"
