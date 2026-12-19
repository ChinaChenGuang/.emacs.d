;;; -*- lexical-binding: t -*-
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;
;; UI/UX Configuration - Adaptable for Terminal & GUI
;;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; 1. Clean UI
(setq inhibit-startup-message t)
(if (fboundp 'tool-bar-mode) (tool-bar-mode -1))
(if (fboundp 'menu-bar-mode) (menu-bar-mode -1))
(if (fboundp 'scroll-bar-mode) (scroll-bar-mode -1))

;; 平铺窗口管理器下由 WM 托管窗口尺寸，禁止 Emacs 内部自发强制最大化
;; (add-to-list 'default-frame-alist '(fullscreen . maximized))

;; 1.1 背景透明度设置 (默认 100% 完整实心背景，防止下半屏露底；需要时可按 C-c C-t 开启透明)
(defvar my/transparency-value 100
  "Default transparency percentage (0-100, 90 is optimal for wallpaper pass-through).")

(defun my/apply-transparency (&optional frame)
  "Apply background transparency to FRAME or current frame."
  (let ((target-frame (or frame (selected-frame))))
    (if (display-graphic-p target-frame)
        ;; GUI 模式: 同时设置 alpha-background 与 alpha，确保 Emacs 28/29/30 及 Windows/Linux 100% 触发透明
        (progn
          (when (>= emacs-major-version 29)
            (set-frame-parameter target-frame 'alpha-background my/transparency-value)
            (add-to-list 'default-frame-alist `(alpha-background . ,my/transparency-value)))
          (set-frame-parameter target-frame 'alpha my/transparency-value)
          (add-to-list 'default-frame-alist `(alpha . ,my/transparency-value)))
      ;; 终端模式 (emacs -nw): 移除 Emacs 自带底色，彻底透出终端自带的毛玻璃/透明壁纸
      (dolist (face '(default line-number line-number-current-line))
        (set-face-background face "unspecified-bg" target-frame)))))

(defun my/toggle-transparency ()
  "Toggle transparency between 90% and 100%."
  (interactive)
  (setq my/transparency-value (if (= my/transparency-value 100) 90 100))
  (my/apply-transparency)
  (message "透明度已设置为: %d%%" my/transparency-value))

;; 绑定至 C-c C-t (避免与 C-c t / C-c T 的 Eat 终端冲突)
(global-set-key (kbd "C-c C-t") #'my/toggle-transparency)
(add-hook 'after-init-hook #'my/apply-transparency)
(add-hook 'after-make-frame-functions #'my/apply-transparency)

;; 2. Smooth Scrolling
(setq scroll-margin 2
      scroll-conservatively 101
      scroll-preserve-screen-position t)

;; 3. Line Numbers & Highlighting
(global-display-line-numbers-mode t)
(dolist (mode '(org-mode-hook term-mode-hook shell-mode-hook eshell-mode-hook))
  (add-hook mode (lambda () (display-line-numbers-mode 0))))

(global-hl-line-mode 1)
(show-paren-mode 1)

;; 4. Fonts Configuration (English + Chinese Alignment)
(defun my/setup-fonts ()
  "Setup English and Chinese fonts with proper alignment."
  (when (display-graphic-p)
    ;; A. English Font (Default)
    (let ((font-candidates '("Maple Mono NF CN" "JetBrainsMono Nerd Font Mono" "JetBrains Mono" "Cascadia Code" "Consolas" "Monospace"))
          (font-size 16)
          (found-font nil))
      (dolist (font font-candidates)
        (when (and (not found-font) (member font (font-family-list)))
          (setq found-font font)))
      
      (if found-font
          (set-face-attribute 'default nil :font (format "%s-%d" found-font font-size))
        (message "Warning: No preferred English font found.")))

    ;; B. Chinese Font (Alignment Magic)
    (let ((zh-candidates '("Maple Mono NF CN" "Noto Sans CJK SC" "Microsoft YaHei" "SimHei" "PingFang SC"))
          (zh-found nil))
      (dolist (font zh-candidates)
        (when (and (not zh-found) (member font (font-family-list)))
          (setq zh-found font)
          (set-fontset-font t 'han (font-spec :family font))
          (set-fontset-font t 'cjk-misc (font-spec :family font))
          (set-fontset-font t 'bopomofo (font-spec :family font))
          (unless (string= font "Maple Mono NF CN")
            (add-to-list 'face-font-rescale-alist (cons font 1.2))))))))

;; Apply fonts after UI init
(add-hook 'after-init-hook #'my/setup-fonts)
(add-hook 'server-after-make-frame-hook #'my/setup-fonts)

;; 5. Icons Support
(use-package nerd-icons
  :ensure nil
  :config
  ;; Fallback mapping for SystemVerilog
  (add-to-list 'nerd-icons-extension-icon-alist
               '("svh" nerd-icons-faicon "nf-fa-microchip" :face nerd-icons-blue))
  (add-to-list 'nerd-icons-extension-icon-alist
               '("sv"  nerd-icons-faicon "nf-fa-microchip" :face nerd-icons-blue)))

;; 5.5 Ligatures: 编程连字支持
(use-package ligature
  :ensure nil
  :config
  ;; 为所有编程模式启用连字 (适配 JetBrains Mono)
  (ligature-set-ligatures 'prog-mode '("--" "---" "==" "===" "==>" "=>" "=~"
                                       "!=" "!==" "!!" ">=" "<=" ">>" "<<>" ">>>"
                                       "|>" "|->" "-<" "-<<" "<-" "<<" "<-" "<->"
                                       "++" "::" ":::" "==" "&&" "||" "!!" "??"))
  (global-ligature-mode t))

;; 6. Theme (Doom Themes)
(use-package doom-themes
  :ensure nil
  :config
  ;; Global settings (defaults)
  (setq doom-themes-enable-bold t    ; if nil, bold is universally disabled
        doom-themes-enable-italic t) ; if nil, italics is universally disabled
  
  ;; Load the default theme (Gruvbox: classic retro groove warmth)
  ;; (setq doom-gruvbox-brighter-comments t)
  (setq doom-gruvbox-brighter-comments nil)  
  (load-theme 'doom-gruvbox t)
  (my/apply-transparency)

  ;; Enable flashing mode-line on errors
  (doom-themes-visual-bell-config)
  ;; Corrects (and improves) org-mode's native fontification.
  (doom-themes-org-config))

;; 6.1 注释视觉增强: 所有注释统一浅背景色 + 斜体 (适配 GUI 与终端)
(defvar my/comment-bg-dark "#383432"
  "Subtle warm dark background color for comments under dark themes.")

(defvar my/comment-bg-light "#ebdbb2"
  "Subtle warm light background color for comments under light themes.")

(defun my/apply-comment-style (&rest _)
  "Apply subtle background and italic slant to all comment faces.
Also prevents non-comment UI faces from inheriting the comment background."
  (let ((bg (if (eq (frame-parameter nil 'background-mode) 'light)
                my/comment-bg-light
              my/comment-bg-dark)))
    (dolist (face '(font-lock-comment-face
                    font-lock-comment-delimiter-face
                    font-lock-doc-face
                    font-lock-doc-markup-face))
      (when (facep face)
        (set-face-attribute face nil :background bg :slant 'italic)))
    ;; 阻断非注释类 UI face 继承注释背景色
    (when (facep 'marginalia-documentation)
      (let ((doc-fg (and (fboundp 'doom-color) (doom-color 'doc-comments))))
        (if doc-fg
            (set-face-attribute 'marginalia-documentation nil
                                :inherit nil
                                :foreground doc-fg
                                :background 'unspecified
                                :slant 'italic)
          (set-face-attribute 'marginalia-documentation nil
                              :inherit 'shadow
                              :background 'unspecified
                              :slant 'italic))))
    (dolist (face '(marginalia-null
                    which-key-separator-face
                    compilation-column-number))
      (when (facep face)
        (set-face-attribute face nil
                            :inherit 'shadow
                            :background 'unspecified
                            :slant 'normal)))))

(my/apply-comment-style)
(if (boundp 'enable-theme-functions)
    (add-hook 'enable-theme-functions #'my/apply-comment-style)
  (advice-add 'load-theme :after #'my/apply-comment-style))
(dolist (pkg '(marginalia which-key compile))
  (with-eval-after-load pkg
    (my/apply-comment-style)))

;; 7. Modeline (Status Bar)
(use-package doom-modeline
  :ensure nil
  :hook (after-init . doom-modeline-mode)
  :config
  (setq doom-modeline-height 30
        ;; Automatically disable icons in terminal to prevent garbled text
        doom-modeline-icon (display-graphic-p)
        doom-modeline-checker-simple-format t))

;; 7.5 Minions: Hide minor modes for a cleaner look
(use-package minions
  :ensure nil
  :config
  (minions-mode 1))

;; 7.55 Keycast: 在状态栏实时显示当前按键与命令 (适配 doom-modeline)
(use-package keycast
  :ensure nil
  :demand t
  :config
  (setq keycast-mode-line-format "%2s%k%c%r ")

  ;; doom-modeline 替换了默认的 mode-line-format，原生 keycast-mode-line-mode 会因找不到
  ;; mode-line-buffer-identification 而报错。这里基于官方 keycast-invisible-mode
  ;; 追踪按键，并挂载到 doom-modeline 原生渲染的 global-mode-string (misc-info 段) 中。
  (defvar my/keycast-modeline-entry
    '(:eval (and (bound-and-true-p keycast-mode)
                 (or (not (fboundp 'mode-line-window-selected-p))
                     (mode-line-window-selected-p))
                 (keycast-format keycast-mode-line-format)))
    "Mode-line construct for rendering keycast inside `global-mode-string'.")
  (put 'my/keycast-modeline-entry 'risky-local-variable t)

  (define-minor-mode keycast-mode
    "Show current command and its key binding in the mode line (`doom-modeline' compatible)."
    :global t
    :group 'keycast
    (if keycast-mode
        (progn
          (keycast-invisible-mode 1)
          (unless (member my/keycast-modeline-entry global-mode-string)
            (setq global-mode-string (cons my/keycast-modeline-entry global-mode-string))))
      (setq global-mode-string (delete my/keycast-modeline-entry global-mode-string))
      (keycast-invisible-mode -1))
    (force-mode-line-update t))

  ;; 默认开启，随时可通过 M-x keycast-mode 开关
  (keycast-mode 1))

;; 7.6 Tab-bar: 原生工作区/标签栏
(use-package tab-bar
  :ensure nil ; 内置
  :config
  (setq tab-bar-show 1) ; 只有超过1个标签时才显示
  (setq tab-bar-close-button-show nil) ; 隐藏关闭按钮，保持极简
  (setq tab-bar-new-tab-choice "*scratch*") ; 新标签页默认打开面板
  ;; Emacs 30+ 自动根据名称宽度自适应标签栏，排版更加精致
  (when (boundp 'tab-bar-auto-width)
    (setq tab-bar-auto-width t))
  (tab-bar-mode 1)
  :bind (("C-x t t" . tab-bar-switch-to-next-tab)
         ("C-x t n" . tab-new)
         ("C-x t r" . tab-rename)
         ("C-x t x" . tab-close)
         ("M-[" . tab-bar-switch-to-prev-tab)
         ("M-]" . tab-bar-switch-to-next-tab)))

;; 8. Rainbow Colors (Delimiters for code, rainbow-mode on-demand)
(use-package rainbow-delimiters
  :hook (prog-mode . rainbow-delimiters-mode))
(use-package rainbow-mode
  :commands rainbow-mode)

;; 12. Highlight Indent Guides: 结构化缩进线
(use-package highlight-indent-guides
  :ensure nil
  :hook (prog-mode . highlight-indent-guides-mode)
  :config
  (setq highlight-indent-guides-method 'character) ;; 使用字符模式，最轻量
  (setq highlight-indent-guides-responsive 'top) ;; 仅高亮光标所在行（合法值 nil/top/stack）
  (setq highlight-indent-guides-auto-enabled nil) ;; 避免 Daemon 模式报错
  (set-face-foreground 'highlight-indent-guides-character-face "#928374") ;; gruvbox 中灰，低饱和
  (set-face-foreground 'highlight-indent-guides-top-character-face "#928374")) ;; 光标行同名色

;; 13. Breadcrumb: 面包屑导航 (仅在代码缓冲中生效，避免干扰非代码 buffer)
(use-package breadcrumb
  :ensure nil
  :hook (prog-mode . breadcrumb-local-mode))

;; 15. PDF Tools: 专业数据手册阅读器
(use-package pdf-tools
  :ensure nil
  :magic ("%PDF" . pdf-view-mode)
  :config
  (pdf-tools-install :no-query)
  (setq-default pdf-view-display-size 'fit-page)
  (setq pdf-annot-activate-created-annotations t)
  ;; 针对低饱和度主题进行颜色反转 (可选)
  ;; (add-hook 'pdf-view-mode-hook #'pdf-view-midnight-minor-mode)
  :bind (:map pdf-view-mode-map
              ("g" . pdf-view-first-page)
              ("G" . pdf-view-last-page)
              ("j" . pdf-view-next-line-or-next-page)
              ("k" . pdf-view-previous-line-or-previous-page)
              ("M-s r" . pdf-occur) ; 搜索 PDF 内容
              ("C-c C-r" . pdf-view-midnight-minor-mode))) ;; 切换午夜/正常模式

;; 10. Popper: Manage "Popup" windows (Help, Compilation, etc.)
;; 让临时窗口不会打乱您的极简布局
(use-package popper
  :ensure nil
  :bind (("C-`"   . popper-toggle)      ;; 一键开启/隐藏弹出窗口
         ("M-`"   . popper-cycle)       ;; 在多个弹出窗间循环
         ("C-M-`" . popper-toggle-type)) ;; 将普通窗口设为弹出窗
  :init
  (setq popper-reference-buffers
        '("\\*Messages\\*"
          "Output\\*$"
          "\\*Compile-Log\\*"
          "\\*Completions\\*"
          "\\*Warnings\\*"
          "\\*Async Shell Command\\*"
          "\\*Apropos\\*"
          "\\*Backtrace\\*"
          "\\*Eglot events"
          "\\*Flycheck errors\\*"
          help-mode
          compilation-mode))
  (popper-mode 1)
  (popper-echo-mode 1)) ;; 在回显区显示弹出窗列表

;; 11. Pulse: 高亮当前行 (切换窗口时)
(defun my/pulse-momentary-line (&rest _)
  "Pulse the current line momentarily."
  (pulse-momentary-highlight-one-line (point) 'next-error))

(dolist (command '(windmove-do-window-select
                   ace-window other-window
                   my/select-window-by-number
                   avy-goto-char avy-goto-char-timer))
  (advice-add command :after #'my/pulse-momentary-line))



(provide 'init-ui)
;;; init-ui.el ends here
