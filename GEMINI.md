# 🚀 Gemini Emacs Configuration

这是一个高度模块化、极致启动性能的现代 Emacs 配置方案，全面适配 **Linux / macOS / Windows（含 WSL）**，并在 **GUI 图形界面、CLI 终端 (`emacs -nw`) 与 Daemon (`emacsclient`)** 下提供一致的现代 IDE 体验。

## ✨ 核心架构与现代特性

### ⚡ 极致性能架构
- **零 `package.el` 直载启动**: `init-packages.el` 直接加载预编译的 `package-quickstart.elc`，避免冷启动时加载庞大的 `package.el` / `url` / `epg` 或遍历上百个 `elpa/` 子目录；同时将 `lisp/compat` 置于 `load-path` 末尾，优先使用 Emacs 29/30/31 原生编译的内置 `use-package` 与 `which-key`。
- **零 `dlopen` 懒加载语法树**: 启动期不做全量动态库探测，仅对本地 `tree-sitter/` 目录做微秒级文件探测，并在首次打开对应语言文件或空闲时按需验证与缓存语法库。
- **全链路按需唤醒**: `nerd-icons`、`ligature`、`flycheck`、`apheleia`、`diff-hl`、`treesit-fold`、`wgrep`、`dape`、`tramp`、`org`、`markdown` 与各硬件/脚本语言均按需延迟加载，搭配 4MB 子进程管道吞吐与 `gcmh` 空闲 GC。

### 🔍 现代补全堆栈 (Vertico + Consult + Corfu)
- **Vertico + Orderless + Marginalia**: 极简高效的垂直补全、多关键词模糊过滤与实时元数据展示。
- **Consult + Embark**: 高性能全局 Ripgrep 搜索、缓冲区/符号导航与 `C-.` 上下文动作菜单。
- **Corfu + Cape + Eglot 多源智能代码补全 (在线/离线全适配)**:
  - **零联网图标与悬浮文档**: 启用 `corfu-history`（频率/最近排序）、`corfu-popupinfo`（侧边悬浮文档/模板预览）与基于本地内置 `Symbols Nerd Font Mono` 的补全类型图标（终端自动降级 3 字符彩色徽标，绝不联网拉取 SVG）；GUI 与 Emacs 31+ 终端 (`tty-child-frames`) 原生悬浮弹窗，旧版终端优雅回退至 Consult。
  - **纯本地离线多源融合**: 在 `prog-mode` 下自动融合 **Eglot LSP（检测到本地二进制自动启用，Verilog/SV 在存在 `verible.filelist` 时自动启用） + YASnippet 代码模板 + SystemVerilog/UVM/Tcl/SDC 等全语言关键字 + 工程 `TAGS` 符号 + 同模式跨 Buffer `dabbrev` + 文件路径 (`cape-file`)**，即使在无网无 LSP 的离线服务器也能开箱即用。
- **三级级联函数与定义跳转 (在线/离线零配置)**: `M-.` / `M-?` 自动按 **Eglot LSP → 工程 `TAGS` → Dumb-Jump (`ripgrep` / `grep`)** 三级级联查找定义与引用，支持 `.v`/`.vh`/`.sv`/`.svh`、Tcl/QEL/SDC、C/C++/SystemC、Python、Rust、Perl、Bash、Lua、Go 等 60+ 语言；配合 `Consult-Xref` 实时预览、`M-,` / `C-M-,` 历史往返、`M-g i` / `M-g I` / `C-c i` 函数大纲跳转与 `M-g [` / `M-g ]` 函数首尾移动。

### 🎨 深度语法支持 (Tree-sitter)
- **原生 AST 加速**: 借助 Emacs 29/30/31 原生 **Tree-sitter**（`treesit-enabled-modes` + `treesit-major-mode-remap-alist`），开启 4 级精细语法高亮（`treesit-font-lock-level = 4`），并通过 `treesit-fold` 提供多语言 AST 折叠（非 TS 自动回退 `hs-minor-mode`）。
- **在线与离线自适应**: 本地联网环境支持 `treesit-auto-install-grammar` 按需拉取语法库；离线服务器（`~/.emacs.d/offline`）自动禁用联网请求，可执行 `M-x my/treesit-status` 随时体检各语言状态。
- **全栈语言覆盖**: 深度适配 SystemVerilog, Verilog (含纯 Elisp 跨平台 `verible.filelist` 生成器与 `` `ifdef `` 分支折叠), C/C++, SystemC, Rust, Python, Bash/CSH/TCSH, Tcl/SDC, Perl, YAML, TOML, JSON, Lua, Go, TS/TSX, CSS, HTML, Dockerfile, Jinja2, Markdown (GFM 框线表格渲染) 及 EDA Filelist (`.f`/`.flist`/`.vc`)。

## 🌍 多平台与 GUI / CLI / Daemon 全场景适配

由 `lisp/init-platform.el` 与 `lisp/init-ui.el` 统一驱动：

### 🖥 操作系统深度适配 (Linux / macOS / Windows)
- **Linux (X11 / Wayland / PGTK)**: 原生支持 `wl-copy` / `xclip` / `xsel`、Noto CJK 等宽对齐与 GNU `ls` 目录优先排序。
- **macOS (Apple Silicon & Intel)**:
  - `Command (⌘)` 映射为 `Meta (M-)`，`Option (⌥)` 映射为 `Super`，拇指键位与 Linux/Windows 完全一致。
  - 原生暗色沉浸式标题栏、Homebrew (`/opt/homebrew/bin`) 及登录 Shell `PATH` 自动同步。
  - `Dired` 自动检测 `gls` 或回退内置 `ls-lisp`，彻底避免 BSD `ls` 报错；`Dape` 调试自动兼容 `lldb-dap`。
- **Windows (Native Win32 & WSL)**:
  - 使用 `path-separator` 安全拼接 `PATH`，开启 64KB 零延迟子进程管道 (`w32-pipe-read-delay = 0`) 与 NTFS 属性读取加速。
  - `Dired` 自动启用内置 `ls-lisp` 目录置顶；`C-c t` 终端在原生 Windows 下自动无感切换至 `Eshell`；`setup.ps1` 支持用户态免管理员权限安装字体。

### 🎨 GUI 与 ⌨️ CLI (`emacs -nw`) / Daemon 协同
- **精致主题与注释视觉**: 搭载 `doom-gruvbox` 主题，所有注释统一采用**暖浅灰底色 (`#383432`) + 斜体**（并自动隔离补全与快捷键提示等 UI 面板背景），默认无白屏闪烁。
- **字体与图标自愈**: 按操作系统自动优选英文等宽字体、中文字体与 Emoji 字体，并将内置 `fonts/NFM.ttf`（`Symbols Nerd Font Mono`）注册为符号/PUA 回退字体，确保任何平台图标不乱码。
- **终端一等公民 (`emacs -nw` & SSH)**:
  - 默认开启终端鼠标支持（`xterm-mouse-mode`：支持点击切窗、滚轮滚动、拖拽分隔线）与透明背景透传。
  - **跨端剪贴板桥接**: 远程 SSH 自动通过 **ANSI OSC 52**（含 `tmux` 穿透）直写本地电脑剪贴板；本地终端自动调用 `pbcopy` / `wl-copy` / `xclip` / `clip.exe`；在 `emacs --daemon` 混合会话中 GUI 与 CLI 剪贴板互不干扰。
  - 使用 `<M-bracketleft>` / `<M-bracketright>` 仅在 GUI 绑定标签切换，彻底消除终端 `ESC [` (CSI) 转义序列冲突。

## 📦 安装与离线移植

### 1. 联网安装
- **Linux / macOS**:
  ```bash
  cd ~/.emacs.d && ./setup.sh
  ```
- **Windows (PowerShell，无需管理员权限)**:
  ```powershell
  cd $env:APPDATA\.emacs.d
  .\setup.ps1
  ```

### 2. 离线环境移植 (EDA / 内网服务器)
1. **联网机器打包**:
   ```bash
   ./pack_offline.sh
   ```
   自动清理缓存与隐私记录、预构建跨版本 `package-quickstart.el`，生成 `emacs_config_deploy.tar.gz` (Linux/macOS) 与 `emacs_config_deploy.zip` (Windows)。
2. **离线机器部署**:
   ```bash
   tar -xzvf emacs_config_deploy.tar.gz
   ./install.sh          # Windows 下运行 .\install.ps1
   ```
   自动写入 `~/.emacs.d/offline` 静默离线标记、配置 `libtree-sitter` 运行时并安装 `Symbols Nerd Font Mono` 字体。

## ⌨️ 常用快捷键

| 快捷键 | 功能 |
| :--- | :--- |
| `M-1` ~ `M-9`, `M-0` | 原生窗口直达 (1~9号窗口直切，0切末尾) |
| `M-o` / `C-x o` | 智能窗口跳转 (Ace-window) |
| `C-x t t` / `C-x t p` | 切换下个 / 上个工作区标签 (GUI 亦可用 `M-[` / `M-]`) |
| `C-c C-t` | 切换背景透明度 (90% ⇄ 100%) |
| `C-c t` / `C-c T` | 集成终端：Linux/macOS 为 Eat，Windows 原生回退 Eshell (当前 / 另开窗口) |
| `C-c v` | Verilog 控制中心 (AUTO展开 / ETAGS 索引 / Verible格式化 / `e` 开关 LSP) |
| `C-c l` | 原生 LSP 操作前缀 (`e` 启动 / `q` 关闭 / `r` 重命名 / `a` 代码操作 / `f` 格式化 / `d` 文档) |
| `C-c p` | 手动代码补全菜单 (`p` 补全 / `f` 文件路径 / `s` 代码片段 / `k` 关键字 / `t` TAGS / `d` 跨文件词 / `l` 整行) |
| `C-c z` | 代码折叠（优先 Tree-sitter AST，自动回退 HideShow：`z`/`TAB` 切换 / `c` 折 / `o` 展 / `O` 递归展 / `a` 全折 / `A` 全展） |
| `M-s r` / `M-s l` | 全局 Ripgrep 搜索 / 当前 Buffer 搜索 (Consult line) |
| `M-i` / `M-n` / `M-p` | 符号手动高亮 (Symbol Overlay) 及前后跳转 |
| `M-j` / `M-s j` / `M-g l` | Avy 快速跳转 (计时跳转 / 单字符跳转 / 行跳转) |
| `M-.` / `C-x 4 .` | 跳转到函数/模块/符号定义：当前窗口 / 另开分屏（LSP → TAGS → Dumb-Jump 自动级联） |
| `M-,` / `C-M-,` / `M-?` | 跳回上一位置 / 向前恢复跳转 / 查找所有调用与引用 (Consult-Xref 预览) |
| `M-g i` / `M-g I` / `C-c i` | 文件内函数大纲直跳 / 跨 Buffer 函数搜索 / 左侧函数大纲树侧边栏 |
| `M-g [` / `M-g ]` | 跳至上一个 / 下一个函数定义首尾 (`C-M-a` / `C-M-e`) |
| `M-g d` / `M-g L` | 光标历史回溯与列表 (Dogears) |
| `C-x b` / `C-x j` | 切换缓冲区 (Consult buffer) / 跳转当前文件所在目录 (Dired) |
| `C-x g` / `C-x u` | 打开 Magit (Git Status) / 可视化撤销树 (Vundo) |
| `C-c a` / `C-c n f` | Org-mode 议程看板 / Org-Roam 笔记查找与新建 |
| `C-c x` | 快速切换网络代理 (开启时在状态栏显示延迟) |
| `C-.` / `C-;` (`C-c .`) | Embark 上下文智能操作 / 默认智能动作 (右键菜单) |
| `C->` / `C-<` / `C-c C-<` | 多光标：选中下个 / 上个 / 全部相同符号 |

---
*Created by Gemini for your ultimate cross-platform Emacs experience.*
