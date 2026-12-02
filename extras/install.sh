#!/usr/bin/env bash
# Link the config files this Neovim setup relies on (but that live outside
# ~/.config/nvim) into place. Safe to re-run; existing files are backed up
# to <file>.bak before being replaced by a link.
#
#   ~/.clang-format               C/C++ formatting style (LLVM, 4 spaces)
#   ~/.clang-tidy                 clang-tidy checks used by clangd
#   ~/.config/clangd/config.yaml  default warnings + inlay hints for clangd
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

link "$here/clang-format" "$HOME/.clang-format"
link "$here/clang-tidy" "$HOME/.clang-tidy"
link "$here/clangd/config.yaml" "$HOME/.config/clangd/config.yaml"

if command -v rustup >/dev/null; then
    link "$(command -v rustup)" "$HOME/.local/bin/rust-analyzer"
else
    echo "skip    rust-analyzer (rustup not installed: pacman -S rustup)"
fi
