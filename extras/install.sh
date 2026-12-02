#!/usr/bin/env bash
# Link the config files this Neovim setup relies on (but that live outside
# ~/.config/nvim) into place. Safe to re-run; existing files are backed up
# to <file>.bak before being replaced by a link.
#
#   ~/.config/clangd/config.yaml  warnings, clang-tidy checks, inlay hints for clangd
#
# extras/clang-format is passed to clang-format by Neovim (plugins/format.lua),
# so nothing is placed in ~ for it.
#   ~/.local/bin/rust-analyzer    rustup proxy (toolchain-matched rust-analyzer)
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

link() {
    local src="$1" dst="$2"
    mkdir -p "$(dirname "$dst")"
    if [ -L "$dst" ] && [ "$(readlink "$dst")" = "$src" ]; then
        echo "ok      $dst"
        return
    fi
    if [ -e "$dst" ] || [ -L "$dst" ]; then
        mv "$dst" "$dst.bak"
        echo "backup  $dst -> $dst.bak"
    fi
    ln -s "$src" "$dst"
    echo "linked  $dst -> $src"
}

# Older versions linked these into ~; they're no longer needed there.
for old in "$HOME/.clang-format" "$HOME/.clang-tidy"; do
    if [ -L "$old" ] && [[ "$(readlink "$old")" == "$here/"* ]]; then
        rm "$old" && echo "removed $old (no longer needed)"
    fi
done

link "$here/clangd/config.yaml" "$HOME/.config/clangd/config.yaml"

if command -v rustup >/dev/null; then
    link "$(command -v rustup)" "$HOME/.local/bin/rust-analyzer"
else
    echo "skip    rust-analyzer (rustup not installed: pacman -S rustup)"
fi
