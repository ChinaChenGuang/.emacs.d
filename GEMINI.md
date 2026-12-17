# 🚀 Gemini Emacs Configuration

这是一个高度模块化、性能优化的 Emacs 配置方案，专注于现代开发体验和跨环境（GUI 与终端）的一致性。

## ✨ 现代化编辑器特性

本配置旨在提供媲美现代 IDE 的流畅体验，同时保持 Emacs 的极致灵活性：

### 🔍 现代补全堆栈 (Vertico + Consult)
摒弃了臃肿的传统方案，采用了轻量且强大的现代补全体系：
- **Vertico**: 极简且高效的垂直补全界面。
- **Orderless**: 灵活的模糊匹配算法，支持多模式过滤。
- **Consult**: 提供极其强大的搜索与导航指令（如 `consult-line`, `consult-ripgrep`）。
- **Marginalia**: 在补全列表中实时显示丰富的元数据（如文件大小、函数定义等）。
- **Corfu + Cape**: 极速轻量的现代行内代码补全，告别臃肿的 Company。

### 🎨 深度语法支持 (Tree-sitter)
- **原生 AST 加速**: 借助 Emacs 29/30/31 原生 **Tree-sitter**（Emacs 31 `treesit-enabled-modes` + `treesit-major-mode-remap-alist`），开启 4 级精细语法高亮（`treesit-font-lock-level = 4`），并通过 `treesit-fold` 提供多语言 AST 折叠。
- **在线与离线自适应**: 本地联网环境支持 `treesit-auto-install-grammar` 按需拉取语法库；离线服务器（`~/.emacs.d/offline`）自动禁用联网下载，仅激活已就绪语法库并保留 `hs-minor-mode` 折叠兜底，可执行 `M-x my/treesit-status` 随时体检各语言状态。
- **全栈语言覆盖**: 针对 SystemVerilog, Verilog, C/C++, Rust, YAML, TOML, Python, Bash, Go, JS/TS, Lua, JSON, CSS, HTML, Dockerfile 等深度适配，毫秒级冷启动。

### 🛠 现代 Emacs 30/31 新特性集成
- **Eglot 原生 LSP**: 深度集成 Emacs 原生语言服务器客户端，按需唤醒（`C-c l ...`），零额外包依赖，极速丝滑。
- **EditorConfig 内置支持**: 原生自动识别项目根目录 `.editorconfig` 规范团队缩进与排版。
- **Which-Key 原生内置**: 采用 Emacs 30 官方内置的标准库，无缝呈现快捷键提示面板。
- **自适应折行对齐 (visual-wrap-prefix)**: 消除折行时的缩进断裂，代码与列表自动跟随层级对齐。
- **巨型日志防卡死 (so-long)**: 自动保护超长单行文件与波形仿真 log，结合 bidi 双向文字扫描禁用，彻底消除卡顿。
- **Magit**: 深度集成 Emacs 下最强 Git 客户端，大幅提升 Git 操作效率。
- **Org Mode**: 集成 `org-modern`，提供美观的笔记与项目管理界面。
- **Flycheck**: 实时语法错误检查，确保代码质量。

## 🖥 终端 (-nw) 与 GUI 深度适配

无论是在图形界面还是通过 SSH 连接的终端中，Gemini 都能为您提供一致且舒适的操作体验：

### 🎨 图形化界面 (GUI)
- **精致 UI**: 采用复古温润的 **`doom-gruvbox`** 主题与 `doom-modeline` 状态栏，兼顾高对比美感与护眼舒适度。
- **背景透明度**: 默认开启 **90% 极佳透明度**，透出终端或桌面壁纸；配套提供 `~/.emacs.d/wallpapers/` 精选 Gruvbox 暗色壁纸库。
- **字体优化**: 预设中英文等宽对齐方案（推荐 JetBrains Mono + 微软雅黑），确保代码与表格完美对齐。
- **图标增强**: 全面集成 `nerd-icons`，在文件管理、补全列表和状态栏中展示精美图标。

### ⌨️ 终端模式 (Terminal)
- **轻量稳定**: 针对终端模式（`emacs -nw`）自动禁用重量级视觉特效，确保即使在低带宽或高延迟的 SSH 环境下也能丝滑操作。
- **智能降级**: 自动检测环境并切换图标与字体显示方案，防止在不支持 Nerd Fonts 的终端中出现乱码。
- **透明底色自适应**: 自动透出 Linux 终端自带的毛玻璃/背景图片。
- **快捷交互**: 所有现代化补全与搜索功能在终端中保持完全一致。

## 📦 离线移植与安装

本配置专为离线 EDA/服务器环境和多机协作设计：

### 1. 联网安装 (Arch Linux/Ubuntu)
```bash
cd ~/.emacs.d && ./setup.sh
```

### 2. 离线环境移植
- **第一步 (联网机器)**: 运行打包脚本生成部署包：
  ```bash
  ./pack_offline.sh
  ```
  该脚本会自动清理二进制缓存与敏感隐私、预编译 `package-quickstart.el` 加速索引，生成轻量化的 `emacs_config_deploy.tar.gz` (Linux) 与 `emacs_config_deploy.zip` (Windows)。
- **第二步 (离线机器)**: 将压缩包拷贝到目标机器并解压运行：
  ```bash
  tar -xzvf emacs_config_deploy.tar.gz
  ./install.sh
  ```
  *(注：脚本具有智能路径识别，无论解压在 `~` 还是临时目录均能稳妥部署)*
- **特性**: 
  - 自动创建 `~/.emacs.d/offline` 标记文件，使 Emacs 进入**静默离线模式**（禁用联网更新）。
  - 打包已包含所有 `elpa` 插件、Tree-sitter 语法包、兼容性补丁、`NFM.ttf` 图标字体及 Gruvbox 精选壁纸库。

## ⌨️ 常用快捷键

| 快捷键 | 功能 |
| :--- | :--- |
| `M-1` ~ `M-9`, `M-0` | 原生窗口直达 (1~9号窗口直切，0切末尾) |
| `M-o` / `C-x o` | 智能窗口跳转 (Ace-window) |
| `C-c C-t` | 切换背景透明度 (90% ⇄ 100%) |
| `C-c t` / `C-c T` | Eat 现代终端 (当前窗口 / 另辟窗口新建) |
| `C-c v` | Verilog 控制中心 (AUTO展开/Verible格式化/工程索引) |
| `C-c l` | 原生 LSP 操作前缀 (r 重命名 / a 代码操作 / f 格式化) |
| `C-c z` | 代码折叠（优先 Tree-sitter AST，非 TS 自动回退 HideShow：`z`/`TAB` 切换 / `c` 折叠 / `o` 展开 / `O` 递归展开 / `a` 全折 / `A` 全展） |
| `M-s r` | 全局搜索 (Ripgrep) |
| `M-s l` | 当前 Buffer 搜索 (Consult line) |
| `M-i`   | 符号高亮 (Symbol Overlay: 开启/关闭当前词高亮) |
| `M-n` / `M-p` | 在高亮的符号间跳转 (后一个/前一个) |
| `M-j`   | 快速跳转 (Avy Timer) |
| `M-s j` | 字符跳转 (Avy Char: 输入1个字符后跳转) |
| `M-g i` | 跳转到符号 (Imenu) |
| `C-x b` | 切换缓冲区 (Consult buffer) |
| `C-x g` | 打开 Magit (Git Status) |
| `C-c a` | 打开 Org-mode 议程与待办看板 |
| `C-c n f` | Org-Roam 笔记查找与新建 (第二大脑) |
| `C-c x` | 快速切换网络代理 |
| `C-.`   | Embark 上下文智能操作 (右键菜单) |
| `C->`   | 多光标：选中下个相同单词 (自动选中当前词) |
| `C-<` / `C-,` | 多光标：选中上个相同单词 (自动选中当前词) |
| `C-c C-<` | 多光标：选中所有相同单词 |

---
*Created by Gemini for your ultimate Emacs experience.*
