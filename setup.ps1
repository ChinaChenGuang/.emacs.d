<#
.SYNOPSIS
    setup.ps1 - Initialize Gemini Emacs Environment for Windows (No Admin Required)
.DESCRIPTION
    Checks tools (git, ripgrep, fd), installs Symbols Nerd Font Mono at user scope,
    downloads Verible (SystemVerilog LSP), and precompiles package-quickstart.
#>

$ErrorActionPreference = 'Stop'
$EmacsDir = $PSScriptRoot
$BinDir = Join-Path $EmacsDir "bin"

if (-not (Test-Path $BinDir)) {
    New-Item -ItemType Directory -Path $BinDir | Out-Null
}

Write-Host "🚀 Initializing Gemini Emacs Environment for Windows..." -ForegroundColor Cyan

# 1. Check System Dependencies
Write-Host "📦 Checking system dependencies..." -ForegroundColor Yellow
$MissingDeps = @()
if (-not (Get-Command "git" -ErrorAction SilentlyContinue)) { $MissingDeps += "Git.Git" }
if (-not (Get-Command "rg"  -ErrorAction SilentlyContinue)) { $MissingDeps += "BurntSushi.ripgrep.MSVC" }
if (-not (Get-Command "fd"  -ErrorAction SilentlyContinue)) { $MissingDeps += "sharkdp.fd" }

if ($MissingDeps.Count -gt 0) {
    Write-Host "⚠️  Recommended CLI tools missing: $($MissingDeps -join ', ')" -ForegroundColor Yellow
    Write-Host "   Install via Winget:"
    Write-Host "   winget install $($MissingDeps -join ' ')"
} else {
    Write-Host "✅ git, ripgrep, and fd are installed." -ForegroundColor Green
}

# 2. User-Scope Font Setup (No Administrator Elevation Needed!)
Write-Host "🅰️  Installing Symbols Nerd Font Mono (NFM.ttf)..." -ForegroundColor Yellow
$FontPath = Join-Path $EmacsDir "fonts\NFM.ttf"
if (Test-Path $FontPath) {
    $FontDisplayName = "Symbols Nerd Font Mono (TrueType)"
    $UserFontsDir = Join-Path $env:LOCALAPPDATA "Microsoft\Windows\Fonts"
    if (-not (Test-Path $UserFontsDir)) {
        New-Item -ItemType Directory -Path $UserFontsDir -Force | Out-Null
    }
    $TargetFontPath = Join-Path $UserFontsDir "NFM.ttf"
    try {
        if (-not (Test-Path $TargetFontPath)) {
            Copy-Item -Path $FontPath -Destination $TargetFontPath -Force
        }
        $RegPath = "HKCU:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts"
        if (-not (Test-Path $RegPath)) {
            New-Item -Path $RegPath -Force | Out-Null
        }
        New-ItemProperty -Path $RegPath -Name $FontDisplayName -Value $TargetFontPath -PropertyType String -Force | Out-Null
        Write-Host "✅ Symbols Nerd Font Mono installed for current user." -ForegroundColor Green
    } catch {
        Write-Host "⚠️  Automatic font install failed. Right-click $FontPath and select 'Install'." -ForegroundColor Red
    }
} else {
    Write-Host "⚠️  fonts\NFM.ttf not found." -ForegroundColor Yellow
}

# 3. Install Verible (SystemVerilog LSP & Formatter)
Write-Host "🛠  Setting up Verible (SystemVerilog LSP) for Windows..." -ForegroundColor Yellow
$VeribleExe = Join-Path $BinDir "verible-verilog-ls.exe"

if (-not (Test-Path $VeribleExe)) {
    $VeribleUrl = "https://github.com/chipsalliance/verible/releases/download/v0.0-4051-g9fdb4057/verible-v0.0-4051-g9fdb4057-win64.zip"
    $ZipPath = Join-Path $env:TEMP "verible.zip"
    $ExtractPath = Join-Path $env:TEMP "verible_extracted"

    Write-Host "   Downloading Verible..."
    Invoke-WebRequest -Uri $VeribleUrl -OutFile $ZipPath

    if (Test-Path $ExtractPath) { Remove-Item -Recurse -Force $ExtractPath }
    Expand-Archive -Path $ZipPath -DestinationPath $ExtractPath -Force

    $ExtractedBin = Get-ChildItem -Path $ExtractPath -Directory -Recurse | Where-Object { $_.Name -eq 'bin' } | Select-Object -First 1
    if ($ExtractedBin) {
        Copy-Item -Path "$($ExtractedBin.FullName)\*.exe" -Destination $BinDir -Force
        Write-Host "✅ Verible installed to $BinDir" -ForegroundColor Green
    } else {
        Write-Host "❌ Failed to extract Verible executables." -ForegroundColor Red
    }

    Remove-Item $ZipPath -Force -ErrorAction SilentlyContinue
    Remove-Item -Recurse -Force $ExtractPath -ErrorAction SilentlyContinue
} else {
    Write-Host "✅ Verible already installed." -ForegroundColor Green
}

# 4. Precompile package-quickstart index if Emacs is on PATH
$EmacsCmd = Get-Command "emacs" -ErrorAction SilentlyContinue
if ($EmacsCmd) {
    Write-Host "⚡ Prebuilding package-quickstart index..." -ForegroundColor Yellow
    $EscDir = ($EmacsDir -replace '\\', '/') + "/"
    & $EmacsCmd.Source -Q --batch --eval "(progn (setq user-emacs-directory `"$EscDir`" package-user-dir (expand-file-name `"elpa`" user-emacs-directory) package-quickstart-file (expand-file-name `"package-quickstart.el`" user-emacs-directory)) (require 'package) (package-initialize) (package-quickstart-refresh) (byte-compile-file package-quickstart-file))" 2>$null
}

# 5. Create local.el Placeholder
$LocalEl = Join-Path $EmacsDir "local.el"
if (-not (Test-Path $LocalEl)) {
    ";;; -*- lexical-binding: t -*-`n;; Local configuration for this machine" | Out-File -FilePath $LocalEl -Encoding UTF8
    Write-Host "✅ Created local.el (ignored by git)" -ForegroundColor Green
}

Write-Host "🎉 Setup Complete!" -ForegroundColor Cyan
Write-Host "   - Place this directory at %APPDATA%\.emacs.d (or %HOME%\.emacs.d)."
Write-Host "   - Toggle network proxy anytime with: C-c x"
