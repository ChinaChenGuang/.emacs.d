#!/usr/bin/env bash
# setup.sh - Initialize Gemini Emacs Environment on Linux & macOS

set -euo pipefail

EMACS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN_DIR="$EMACS_DIR/bin"
OS_NAME="$(uname -s)"
ARCH_NAME="$(uname -m)"
mkdir -p "$BIN_DIR"

echo "🚀 Initializing Gemini Emacs Environment ($OS_NAME / $ARCH_NAME)..."

# 1. Install System Dependencies
echo "📦 Checking system dependencies..."
if [[ "$OS_NAME" == "Darwin" ]]; then
    if command -v brew &> /dev/null; then
        brew install git cmake ripgrep fd coreutils
    else
        echo "⚠️  Homebrew not found. Please install Homebrew (https://brew.sh) and run: brew install git cmake ripgrep fd coreutils"
    fi
elif command -v apt-get &> /dev/null; then
    sudo apt-get update
    sudo apt-get install -y git cmake g++ ripgrep fd-find curl unzip tar fonts-noto-cjk
elif command -v pacman &> /dev/null; then
    sudo pacman -S --needed --noconfirm git cmake gcc ripgrep fd curl unzip tar adobe-source-han-sans-cn-fonts
elif command -v dnf &> /dev/null; then
    sudo dnf install -y git cmake gcc-c++ ripgrep fd-find curl unzip tar google-noto-sans-cjk-ttc-fonts
else
    echo "⚠️  Unsupported package manager. Please manually install: git, cmake, C++ compiler, ripgrep, fd"
fi

# 2. Font Setup (`Symbols Nerd Font Mono` -> NFM.ttf)
if [[ -f "$EMACS_DIR/fonts/NFM.ttf" ]]; then
    if [[ "$OS_NAME" == "Darwin" ]]; then
        FONT_DIR="$HOME/Library/Fonts"
    else
        FONT_DIR="$HOME/.local/share/fonts"
    fi
    echo "🅰️  Installing Symbols Nerd Font Mono (NFM.ttf) to $FONT_DIR..."
    mkdir -p "$FONT_DIR"
    cp "$EMACS_DIR/fonts/NFM.ttf" "$FONT_DIR/"
    if command -v fc-cache &> /dev/null; then
        fc-cache -f "$FONT_DIR"
    fi
    echo "✅ Font installed."
else
    echo "⚠️  fonts/NFM.ttf not found, skipping Nerd Font installation."
fi

# 3. Install Verible (SystemVerilog LSP & Formatter)
echo "🛠  Setting up Verible (SystemVerilog LSP)..."
if [[ -x "$BIN_DIR/verible-verilog-ls" ]] || command -v verible-verilog-ls &> /dev/null; then
    echo "✅ Verible already installed."
elif [[ "$OS_NAME" == "Darwin" ]]; then
    if command -v brew &> /dev/null; then
        echo "   Installing Verible via Homebrew tap..."
        brew tap chipsalliance/verible || true
        brew install chipsalliance/verible/verible || echo "⚠️  Optional: install Verible manually from https://github.com/chipsalliance/verible/releases"
    fi
elif [[ "$OS_NAME" == "Linux" ]]; then
    case "$ARCH_NAME" in
        x86_64)  VERIBLE_ARCH="linux-static-x86_64" ;;
        aarch64|arm64) VERIBLE_ARCH="linux-static-arm64" ;;
        *)       VERIBLE_ARCH="" ;;
    esac
    if [[ -n "$VERIBLE_ARCH" ]]; then
        VERIBLE_TAG="v0.0-4051-g9fdb4057"
        VERIBLE_URL="https://github.com/chipsalliance/verible/releases/download/${VERIBLE_TAG}/verible-${VERIBLE_TAG}-${VERIBLE_ARCH}.tar.gz"
        TMP_TGZ="$(mktemp /tmp/verible.XXXXXX.tar.gz)"
        TMP_DIR="$(mktemp -d /tmp/verible.XXXXXX)"
        echo "   Downloading Verible ($VERIBLE_ARCH)..."
        curl -fL "$VERIBLE_URL" -o "$TMP_TGZ"
        tar -xzf "$TMP_TGZ" -C "$TMP_DIR"
        cp "$TMP_DIR"/verible-*/bin/* "$BIN_DIR/"
        chmod +x "$BIN_DIR/"*
        rm -rf "$TMP_TGZ" "$TMP_DIR"
        echo "✅ Verible installed to $BIN_DIR"
    else
        echo "⚠️  No prebuilt static Verible archive for $ARCH_NAME; skipping."
    fi
fi

# 4. Precompile package-quickstart index if Emacs is available
if command -v emacs &> /dev/null; then
    echo "⚡ Building package-quickstart index..."
    emacs -Q --batch --eval "
      (setq user-emacs-directory \"$EMACS_DIR/\")
      (setq package-user-dir (expand-file-name \"elpa\" user-emacs-directory))
      (setq package-quickstart-file (expand-file-name \"package-quickstart.el\" user-emacs-directory))
      (require 'package)
      (package-initialize)
      (package-quickstart-refresh)
      (byte-compile-file package-quickstart-file)" 2>/dev/null || true
fi

# 5. Create local.el Placeholder
if [[ ! -f "$EMACS_DIR/local.el" ]]; then
    printf ";;; -*- lexical-binding: t -*-\n;; Machine-specific local settings (untracked by git)\n" > "$EMACS_DIR/local.el"
    echo "✅ Created local.el"
fi

echo "🎉 Setup Complete!"
echo "   - Toggle network proxy anytime with: C-c x"
echo "   - Put machine-local overrides in:    $EMACS_DIR/local.el"
