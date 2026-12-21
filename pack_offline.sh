#!/bin/bash

# =============================================================================
# Gemini Emacs Offline Packager
# 专注于现代补全堆栈、Tree-sitter 语法支持及终端/GUI 适配的离线部署
# =============================================================================

# Configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DIST_DIR="$SCRIPT_DIR/emacs_dist"
EMACS_D="$SCRIPT_DIR"
BIN_DIR="$EMACS_D/bin"

echo ">>> 🚀 开始构建 Gemini Emacs 离线部署包..."

# 1. 准备工作目录与清理历史包
rm -rf "$DIST_DIR"
rm -f "$SCRIPT_DIR/emacs_config_deploy.tar.gz" "$SCRIPT_DIR/emacs_config_deploy.zip"
mkdir -p "$DIST_DIR"
mkdir -p "$DIST_DIR/bin"
mkdir -p "$DIST_DIR/fonts"

# 2. 同步配置文件 (进行深度清理)
echo ">>> 📂 正在同步配置并清理缓存与隐私数据..."
rsync -av --progress "$EMACS_D/" "$DIST_DIR/.emacs.d/" \
    --exclude '.git' \
    --exclude '.gitignore' \
    --exclude '.gitmodules' \
    --exclude 'tmp' \
    --exclude 'backups' \
    --exclude 'auto-save-list' \
    --exclude 'eln-cache' \
    --exclude 'offline' \
    --exclude 'emacs_dist' \
    --exclude 'emacs_config_deploy.*' \
    --exclude '*.tar.gz' \
    --exclude '*.zip' \
    --exclude 'local.el' \
    --exclude 'undo-fu-session' \
    --exclude 'var' \
    --exclude 'recentf*' \
    --exclude 'history' \
    --exclude 'transient' \
    --exclude 'eshell' \
    --exclude 'org-roam.db' \
    --exclude 'org-persist' \
    --exclude '.mc-lists.el' \
    --exclude '.org-id-locations' \
    --exclude 'elgrep-data.el' \
    --exclude 'ac-comphist.dat' \
    --exclude 'deps' \
    --exclude 'tree-sitter'

# 3. 准备兼容性组件 (针对 Emacs < 31)
echo ">>> 🛠️ 同步兼容性补丁 (use-package, compat 31+)..."
mkdir -p "$DIST_DIR/.emacs.d/lisp/compat"
if [ -d "$EMACS_D/lisp/compat" ]; then
    cp -r "$EMACS_D/lisp/compat/"* "$DIST_DIR/.emacs.d/lisp/compat/"
else
    COMPAT_ELPA=$(find "$EMACS_D/elpa" -maxdepth 1 -type d -name "compat-*" | sort -V | tail -n 1)
    if [ -n "$COMPAT_ELPA" ] && [ -d "$COMPAT_ELPA" ]; then
        cp -r "$COMPAT_ELPA/"*.el "$DIST_DIR/.emacs.d/lisp/compat/"
    fi
fi
# 4. 包含 Tree-sitter 语法解析器 (离线高亮核心)
TS_DIR="$EMACS_D/tree-sitter"
if [ -d "$TS_DIR" ]; then
    echo ">>> 🧠 发现已编译的 Tree-sitter 语法包，正在打包..."
    cp -r "$TS_DIR" "$DIST_DIR/.emacs.d/"
else
    echo ">>> ⚠️ 警告: 未发现 tree-sitter 目录。离线环境下部分语言可能无法启用 -ts-mode。"
fi

# 5. 包含核心辅助工具 (rg, fd)
find_and_copy() {
    CMD=$1
    LOC=$(which "$CMD")
    if [ ! -z "$LOC" ]; then
        echo ">>> 🛠️ 打包工具: $CMD"
        cp "$LOC" "$DIST_DIR/bin/"
    fi
}
find_and_copy "rg"
find_and_copy "fd"
cp -r "$EMACS_D/bin/"* "$DIST_DIR/bin/" 2>/dev/null || true

# 6. 包含终端/GUI 适配字体
echo ">>> 🎨 打包适配字体 (Nerd Fonts)..."
if [ -f "fonts/NFM.ttf" ]; then
    cp "fonts/NFM.ttf" "$DIST_DIR/fonts/"
fi

# 7. 清理编译残留，确保跨版本兼容性
echo ">>> 🧹 清理 .elc 和 .eln 字节码..."
find "$DIST_DIR/.emacs.d/" -name "*.elc" -delete
find "$DIST_DIR/.emacs.d/" -name "*.eln" -delete
rm -rf "$DIST_DIR/.emacs.d/eln-cache" 2>/dev/null || true

# 7.5 预构建 package-quickstart.el 极速索引 (纯 .el 格式，保证跨机器跨版本兼容)
EMACS_BIN=""
for cand in "/snap/emacs/current/usr/bin/emacs" "emacs" "emacs-31.1" "emacs-30" "emacs-29"; do
    if command -v "$cand" &> /dev/null; then
        EMACS_BIN="$cand"
        break
    fi
done

if [ -n "$EMACS_BIN" ]; then
    echo ">>> ⚡ 使用 $EMACS_BIN 预生成 package-quickstart 索引以极致压缩离线启动耗时..."
    "$EMACS_BIN" -Q --batch --eval '
      (setq user-emacs-directory "'"$DIST_DIR/.emacs.d/"'")
      (setq package-user-dir (expand-file-name "elpa" user-emacs-directory))
      (setq package-quickstart-file (expand-file-name "package-quickstart.el" user-emacs-directory))
      (require (quote package))
      (package-initialize)
      (package-quickstart-refresh)' 2>/dev/null || true
    rm -f "$DIST_DIR/.emacs.d/package-quickstart.elc"
else
    echo ">>> ℹ️ 未发现可用的 Emacs 命令，跳过本地 package-quickstart 预构建。"
fi

# 8. 生成自动安装脚本 (install.sh)
cat > "$DIST_DIR/install.sh" << 'EOF'
#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INSTALL_DIR="$HOME/.emacs.d"
BACKUP_DIR="$HOME/.emacs.d.bak.$(date +%s)"
BIN_DIR="$HOME/bin"
if [[ "$(uname -s)" == "Darwin" ]]; then
    FONT_DIR="$HOME/Library/Fonts"
else
    FONT_DIR="$HOME/.local/share/fonts"
fi

echo ">>> 🚀 开始部署 Gemini Emacs 配置..."

# 1. 部署新配置 (智能识别：防止在 $HOME 解压时误备份自己)
if [ -d "$SCRIPT_DIR/.emacs.d" ] && [ "$SCRIPT_DIR/.emacs.d" -ef "$INSTALL_DIR" ]; then
    echo ">>> 📂 已经在目标主目录解压 ($INSTALL_DIR)，保持就地生效。"
else
    if [ -d "$INSTALL_DIR" ]; then
        echo ">>> 📦 备份现有旧配置至 $BACKUP_DIR"
        mv "$INSTALL_DIR" "$BACKUP_DIR"
    fi
    echo ">>> 📂 部署配置文件至 $INSTALL_DIR..."
    cp -r "$SCRIPT_DIR/.emacs.d" "$HOME/"
fi

# 2. 激活离线模式标记 (静态加载 elpa & tree-sitter，阻止一切连网请求)
touch "$INSTALL_DIR/offline"
echo ">>> 🌙 已启用离线模式 (静态加载 elpa & tree-sitter)"

# 2.5 让 Emacs 优先加载用户目录下的新版 libtree-sitter 运行时 (ABI 15)
#     解决系统自带旧运行时 (仅支持 ABI 13-14) 无法加载新版语法库的问题，无需 root。
if [ -d "$INSTALL_DIR/lib" ]; then
    echo ">>> 🧠 配置用户态 Tree-sitter 运行时 (libtree-sitter 0.25, ABI 15)..."
    (cd "$INSTALL_DIR/lib" && [ -f libtree-sitter.so.0 ] && {
        ln -sf libtree-sitter.so.0 libtree-sitter.so
        ln -sf libtree-sitter.so.0 libtree-sitter.so.0.25
    })
    for RC in "$HOME/.bashrc" "$HOME/.zshrc"; do
        [ -f "$RC" ] || continue
        grep -q "\.emacs\.d/lib" "$RC" || cat >> "$RC" <<'RC_EOF'

# User-local tree-sitter runtime (ABI 15) for Emacs tree-sitter grammars
export LD_LIBRARY_PATH="$HOME/.emacs.d/lib:${LD_LIBRARY_PATH}"
RC_EOF
    done
    FISH_CFG="$HOME/.config/fish/config.fish"
    if [ -d "$(dirname "$FISH_CFG")" ] && [ -f "$FISH_CFG" ] && ! grep -q "\.emacs\.d/lib" "$FISH_CFG"; then
        echo 'set -gx LD_LIBRARY_PATH "$HOME/.emacs.d/lib" $LD_LIBRARY_PATH' >> "$FISH_CFG"
    fi
    for CSHRC in "$HOME/.cshrc" "$HOME/.tcshrc"; do
        [ -f "$CSHRC" ] || continue
        grep -q "\.emacs\.d/lib" "$CSHRC" || cat >> "$CSHRC" <<'CSHRC_EOF'

# User-local tree-sitter runtime (ABI 15) for Emacs tree-sitter grammars
if ($?LD_LIBRARY_PATH) then
    setenv LD_LIBRARY_PATH "$HOME/.emacs.d/lib:$LD_LIBRARY_PATH"
else
    setenv LD_LIBRARY_PATH "$HOME/.emacs.d/lib"
endif
CSHRC_EOF
    done
fi

# 3. 安装辅助工具 (rg / fd)
mkdir -p "$BIN_DIR"
mkdir -p "$INSTALL_DIR/bin"
if [ -d "$SCRIPT_DIR/bin" ] && [ "$(ls -A "$SCRIPT_DIR/bin" 2>/dev/null)" ]; then
    echo ">>> 🛠️ 安装辅助工具 (rg/fd) 至 $INSTALL_DIR/bin 与 $BIN_DIR..."
    cp "$SCRIPT_DIR/bin/"* "$INSTALL_DIR/bin/"
    cp "$SCRIPT_DIR/bin/"* "$BIN_DIR/"
    chmod +x "$INSTALL_DIR/bin/"* "$BIN_DIR/"*
fi

# 4. 安装适配字体 (解决终端/GUI 图标乱码)
mkdir -p "$FONT_DIR"
if [ -d "$SCRIPT_DIR/fonts" ] && [ "$(ls -A "$SCRIPT_DIR/fonts" 2>/dev/null)" ]; then
    echo ">>> 🎨 安装字体..."
    cp "$SCRIPT_DIR/fonts/"* "$FONT_DIR/"
    if command -v fc-cache &> /dev/null; then
        fc-cache -f "$FONT_DIR" > /dev/null 2>&1 || true
    fi
fi

echo ""
echo "============================================================"
echo " ✅ 部署成功！"
echo "============================================================"
echo "1. 请确保 $BIN_DIR 已加入您的 PATH 环境变量。"
echo "2. 离线壁纸集已就绪：~/.emacs.d/wallpapers/"
echo "3. 重新启动 Emacs (emacs 或 emacs -nw) 即可享受极速离线体验。"
EOF

chmod +x "$DIST_DIR/install.sh"

# 8.5 生成 Windows 版自动安装脚本 (install.ps1)
printf "\xef\xbb\xbf" > "$DIST_DIR/install.ps1"
cat >> "$DIST_DIR/install.ps1" << 'EOF'
<#
.SYNOPSIS
    Gemini Emacs Offline Installer for Windows
#>
$ErrorActionPreference = 'Stop'
$InstallDir = Join-Path $env:APPDATA ".emacs.d"
$BackupDir = Join-Path $env:APPDATA ".emacs.d.bak.$(Get-Date -UFormat %s)"
$DistDir = $PSScriptRoot
$SourceEmacsD = Join-Path $DistDir ".emacs.d"

Write-Host ">>> 🚀 开始离线部署 Gemini Emacs 配置 (Windows)..." -ForegroundColor Cyan

# 1. 部署配置 (检查源路径与目标路径)
$IsSameDir = $false
if (Test-Path $SourceEmacsD) {
    try {
        $SourceFull = (Resolve-Path $SourceEmacsD).Path
        $TargetFull = (Resolve-Path $InstallDir -ErrorAction SilentlyContinue).Path
        if ($SourceFull -and $TargetFull -and ($SourceFull -eq $TargetFull)) {
            $IsSameDir = $true
        }
    } catch {}
}

if ($IsSameDir) {
    Write-Host ">>> 📂 已经在目标路径部署 ($InstallDir)，保持就地生效。" -ForegroundColor Green
} else {
    if (Test-Path $InstallDir) {
        Write-Host ">>> 📦 备份现有配置至 $BackupDir" -ForegroundColor Yellow
        Rename-Item -Path $InstallDir -NewName $BackupDir
    }
    Write-Host ">>> 📂 复制配置文件至 $InstallDir..." -ForegroundColor Yellow
    Copy-Item -Path $SourceEmacsD -Destination $env:APPDATA -Recurse -Force
}

# 2. 激活离线模式标记
$OfflineFlag = Join-Path $InstallDir "offline"
New-Item -Path $OfflineFlag -ItemType File -Force | Out-Null
Write-Host ">>> 🌙 已启用离线模式 (阻止连网更新)" -ForegroundColor Green

# 3. 辅助工具 (可选)
$BinDir = Join-Path $InstallDir "bin"
if (-not (Test-Path $BinDir)) { New-Item -ItemType Directory -Path $BinDir | Out-Null }
$SourceBin = Join-Path $DistDir "bin"
if ((Test-Path $SourceBin) -and (Get-ChildItem $SourceBin)) {
    Write-Host ">>> 🛠️ 复制辅助工具至 $BinDir..." -ForegroundColor Yellow
    Copy-Item -Path (Join-Path $SourceBin "*") -Destination $BinDir -Recurse -Force
}

# 4. 安装字体 (用户态免管理员权限安装)
$FontDir = Join-Path $DistDir "fonts"
$SourceFont = Join-Path $FontDir "NFM.ttf"
if (Test-Path $SourceFont) {
    Write-Host ">>> 🎨 正在安装适配字体 (Symbols Nerd Font Mono)..." -ForegroundColor Yellow
    $UserFontsDir = Join-Path $env:LOCALAPPDATA "Microsoft\Windows\Fonts"
    if (-not (Test-Path $UserFontsDir)) {
        New-Item -ItemType Directory -Path $UserFontsDir -Force | Out-Null
    }
    $TargetFontPath = Join-Path $UserFontsDir "NFM.ttf"
    try {
        if (-not (Test-Path $TargetFontPath)) {
            Copy-Item -Path $SourceFont -Destination $TargetFontPath -Force
        }
        $RegPath = "HKCU:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts"
        if (-not (Test-Path $RegPath)) { New-Item -Path $RegPath -Force | Out-Null }
        New-ItemProperty -Path $RegPath -Name "Symbols Nerd Font Mono (TrueType)" -Value $TargetFontPath -PropertyType String -Force | Out-Null
        Write-Host "✅ 字体安装成功。" -ForegroundColor Green
    } catch {
        Write-Host "⚠️  字体自动安装失败，请手动右键安装 $SourceFont。" -ForegroundColor Red
    }
}

Write-Host ""
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host " ✅ Windows 离线部署成功！" -ForegroundColor Green
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host "离线壁纸集已就绪：$InstallDir\wallpapers\"
Write-Host "直接打开您的 Emacs 即可享受完整极速离线体验。"
EOF
# 9. 压缩打包
echo ">>> 📦 正在生成最终压缩包..."
rm -f emacs_config_deploy.tar.gz emacs_config_deploy.zip
tar -czf emacs_config_deploy.tar.gz -C "$DIST_DIR" .
if command -v zip &> /dev/null; then
    cd "$DIST_DIR" && zip -r ../emacs_config_deploy.zip . > /dev/null && cd ..
    echo ">>> ✨ 构建完成: emacs_config_deploy.tar.gz (Linux) & emacs_config_deploy.zip (Windows)"
else
    echo ">>> ✨ 构建完成: emacs_config_deploy.tar.gz (建议使用 Windows 10/11 的 tar 命令解压)"
fi
rm -rf "$DIST_DIR"
