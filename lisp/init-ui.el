;;; init-ui.el --- Cross-Platform UI, Fonts, Theme & Window UX -*- lexical-binding: t -*-
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;
;; UI/UX Configuration - Adaptable for Linux / macOS / Windows (GUI, CLI & Daemon)
;;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; 1. Background Transparency (100% solid by default; `C-c C-t' toggles 90% ⇄ 100%)
(defvar my/transparency-value 100
  "Default frame opacity percentage (0-100; 90 lets desktop/terminal wallpaper shine through).")

(defun my/apply-transparency (&optional frame)
  "Apply background transparency to FRAME (or selected frame) across GUI & CLI."
  (let ((target-frame (or frame (selected-frame))))
    (if (display-graphic-p target-frame)
        (progn
          (when (>= emacs-major-version 29)
            (set-frame-parameter target-frame 'alpha-background my/transparency-value)
            (setf (alist-get 'alpha-background default-frame-alist) my/transparency-value))
          (set-frame-parameter target-frame 'alpha my/transparency-value)
          (setf (alist-get 'alpha default-frame-alist) my/transparency-value))
      ;; Terminal (-nw): clear solid background so terminal emulator transparency shows through
      (dolist (face '(default line-number line-number-current-line))
        (when (facep face)
          (set-face-background face "unspecified-bg" target-frame))))))

(defun my/toggle-transparency ()
  "Toggle background opacity between 90% and 100%."
  (interactive)
  (setq my/transparency-value (if (= my/transparency-value 100) 90 100))
  (my/apply-transparency)
  (message "透明度已设置为: %d%%" my/transparency-value))

(global-set-key (kbd "C-c C-t") #'my/toggle-transparency)
(add-hook 'after-init-hook #'my/apply-transparency)
(add-hook 'after-make-frame-functions #'my/apply-transparency)

;; 2. Smooth Keyboard Scrolling
(setq scroll-margin 2
      scroll-conservatively 101
      scroll-preserve-screen-position t
      auto-window-vscroll nil)

;; 3. Line Numbers, Current Line & Matching Delimiters
(global-display-line-numbers-mode 1)
(dolist (hook '(org-mode-hook
                term-mode-hook
                shell-mode-hook
                eshell-mode-hook
                eat-mode-hook
                vundo-mode-hook
                pdf-view-mode-hook
                imenu-list-major-mode-hook))
  (add-hook hook (lambda () (display-line-numbers-mode -1))))

(global-hl-line-mode 1)
(show-paren-mode 1)

;; 4. Cross-Platform Font Engine (Linux / macOS / Windows + Daemon Safe)
(defcustom my/font-size
  (cond (my/is-mac     15)
        (my/is-windows 14)
        (t             16))
  "Default monospace font size in pt (adapted per-OS DPI conventions)."
  :type 'integer
  :group 'faces)

(defun my/first-installed-font (candidates)
  "Return the first font family in CANDIDATES available on the current display."
  (let ((installed (font-family-list)))
    (cl-find-if (lambda (f) (member f installed)) candidates)))

(defun my/setup-fonts (&optional frame)
  "Configure English, CJK, Emoji, and Nerd Icon fallback fonts for GUI FRAME."
  (let ((target (or frame (selected-frame))))
    (when (display-graphic-p target)
      (with-selected-frame target
        ;; A. Primary Monospace Font (per-OS priority chain; Maple Mono NF CN preferred)
        (let* ((en-candidates
                (cond
                 (my/is-mac
                  '("Maple Mono NF CN" "JetBrainsMono Nerd Font Mono" "JetBrains Mono" "SF Mono" "Menlo" "Monaco"))
                 (my/is-windows
                  '("Maple Mono NF CN" "JetBrainsMono Nerd Font Mono" "JetBrains Mono" "Cascadia Mono" "Cascadia Code" "Consolas"))
                 (t
                  '("Maple Mono NF CN" "JetBrainsMono Nerd Font Mono" "JetBrains Mono" "Cascadia Code" "DejaVu Sans Mono" "Monospace"))))
               (en-font (my/first-installed-font en-candidates)))
          (when en-font
            (set-face-attribute 'default target :family en-font :height (* my/font-size 10))))

        ;; B. CJK Font with Rescale Alignment (Maple Mono NF CN has native 2:1 alignment)
        (let* ((zh-candidates
                (cond
                 (my/is-mac
                  '("Maple Mono NF CN" "PingFang SC" "Hiragino Sans GB" "Noto Sans CJK SC" "Heiti SC"))
                 (my/is-windows
                  '("Maple Mono NF CN" "Microsoft YaHei UI" "Microsoft YaHei" "Noto Sans CJK SC" "SimHei"))
                 (t
                  '("Maple Mono NF CN" "Noto Sans CJK SC" "Source Han Sans SC" "Microsoft YaHei" "WenQuanYi Micro Hei"))))
               (zh-font (my/first-installed-font zh-candidates)))
          (when zh-font
            (dolist (charset '(han cjk-misc bopomofo))
              (set-fontset-font t charset (font-spec :family zh-font) target))
            (unless (string= zh-font "Maple Mono NF CN")
              (setf (alist-get zh-font face-font-rescale-alist nil nil #'equal) 1.2))))

        ;; C. Emoji Font
        (when-let* ((emoji-font
                     (my/first-installed-font
                      (cond (my/is-mac     '("Apple Color Emoji"))
                            (my/is-windows '("Segoe UI Emoji"))
                            (t             '("Noto Color Emoji"))))))
          (set-fontset-font t 'emoji (font-spec :family emoji-font) target 'prepend))

        ;; D. Bundled Nerd Icons Font (`fonts/NFM.ttf' -> "Symbols Nerd Font Mono")
        ;;    Ensures Nerd Icons render cleanly even when primary font is non-Nerd (SF Mono/Consolas).
        (when-let* ((icon-font
                     (my/first-installed-font
                      '("Symbols Nerd Font Mono" "JetBrainsMono Nerd Font Mono"))))
          (set-fontset-font t 'symbol (font-spec :family icon-font) target 'append)
          (set-fontset-font t '(#xe000 . #xf8ff) (font-spec :family icon-font) target))))))

(add-hook 'after-init-hook #'my/setup-fonts)
(add-hook 'after-make-frame-functions #'my/setup-fonts)

;; 5. Nerd Icons (Deferred: zero startup cost in CLI `-nw')
(use-package nerd-icons
  :ensure nil
  :defer t
  :config
  (add-to-list 'nerd-icons-extension-icon-alist
               '("svh" nerd-icons-faicon "nf-fa-microchip" :face nerd-icons-blue))
  (add-to-list 'nerd-icons-extension-icon-alist
               '("sv"  nerd-icons-faicon "nf-fa-microchip" :face nerd-icons-blue)))

;; 5.5 Programming Ligatures (GUI code buffers only; terminals shape their own ligatures)
(use-package ligature
  :ensure nil
  :defer t
  :init
  (add-hook 'prog-mode-hook
            (lambda ()
              (when (my/gui-p)
                (ligature-mode 1))))
  :config
  (ligature-set-ligatures 'prog-mode '("--" "---" "==" "===" "==>" "=>" "=~"
                                       "!=" "!==" "!!" ">=" "<=" ">>" "<<>" ">>>"
                                       "|>" "|->" "-<" "-<<" "<-" "<<" "<-" "<->"
                                       "++" "::" ":::" "==" "&&" "||" "!!" "??")))

;; 6. Theme (`doom-gruvbox')
(use-package doom-themes
  :ensure nil
  :config
  (setq doom-themes-enable-bold t
        doom-themes-enable-italic t
        ;; doom-gruvbox-brighter-comments t
        doom-gruvbox-brighter-comments nil)
  (load-theme 'doom-gruvbox t)
  (my/apply-transparency)
  (doom-themes-visual-bell-config)
  (with-eval-after-load 'org
    (doom-themes-org-config)))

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

;; 7. Modeline (Daemon-Safe GUI Icons + Clean ASCII/Unicode Fallback in CLI `-nw')
(defcustom my/tty-enable-icons nil
  "When non-nil, render Nerd Font icons in terminal (`-nw') modeline too."
  :type 'boolean
  :group 'convenience)

(defun my/sync-modeline-icons (&optional frame)
  "Enable modeline icons on GUI frames and disable in TTY unless `my/tty-enable-icons' is set."
  (when (boundp 'doom-modeline-icon)
    (setq doom-modeline-icon
          (or (display-graphic-p (or frame (selected-frame)))
              my/tty-enable-icons))))

(use-package doom-modeline
  :ensure nil
  :hook (emacs-startup . doom-modeline-mode)
  :init
  (setq doom-modeline-height 30
        doom-modeline-icon (or (my/gui-p) my/tty-enable-icons)
        doom-modeline-checker-simple-format t)
  :config
  (my/sync-modeline-icons)
  (add-hook 'after-make-frame-functions #'my/sync-modeline-icons)
  (add-hook 'window-selection-change-functions #'my/sync-modeline-icons))

;; 7.5 Minions: Collapse minor-mode lighter clutter
(use-package minions
  :ensure nil
  :hook (emacs-startup . minions-mode))

;; 7.55 Keycast: 在状态栏实时显示当前按键与命令 (适配 doom-modeline)
(use-package keycast
  :ensure nil
  :if (locate-library "keycast")
  :defer t
  :init
  (add-hook 'emacs-startup-hook
            (lambda ()
              (when (require 'keycast nil t)
                (keycast-mode 1))))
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
    (force-mode-line-update t)))

;; 7.6 Tab-bar: Native Workspaces
;;     NOTE: Bind GUI-only `<M-bracketleft>' / `<M-bracketright>' instead of `M-['
;;     because `M-[' is `ESC [' (ANSI CSI prefix) in terminals and hijacks arrow/mouse/paste sequences!
(use-package tab-bar
  :ensure nil
  :init
  (setq tab-bar-show 1
        tab-bar-close-button-show nil
        tab-bar-new-tab-choice "*scratch*")
  (when (boundp 'tab-bar-auto-width)
    (setq tab-bar-auto-width t))
  :hook (emacs-startup . tab-bar-mode)
  :bind (("C-x t t"          . tab-bar-switch-to-next-tab)
         ("C-x t p"          . tab-bar-switch-to-prev-tab)
         ("C-x t n"          . tab-new)
         ("C-x t r"          . tab-rename)
         ("C-x t x"          . tab-close)
         ("<M-bracketleft>"  . tab-bar-switch-to-prev-tab)
         ("<M-bracketright>" . tab-bar-switch-to-next-tab)))

;; 8. Rainbow Delimiters & On-Demand Color Preview
(use-package rainbow-delimiters
  :ensure nil
  :hook (prog-mode . rainbow-delimiters-mode))

(use-package rainbow-mode
  :ensure nil
  :commands rainbow-mode)

;; 9. Highlight Indent Guides (Lightweight character mode, Gruvbox muted gray)
(use-package highlight-indent-guides
  :ensure nil
  :hook (prog-mode . highlight-indent-guides-mode)
  :config
  (setq highlight-indent-guides-method 'character
        highlight-indent-guides-responsive 'top
        highlight-indent-guides-auto-enabled nil)
  (set-face-foreground 'highlight-indent-guides-character-face "#928374")
  (set-face-foreground 'highlight-indent-guides-top-character-face "#928374"))

;; 10. Breadcrumb Navigation (Code buffers only)
(use-package breadcrumb
  :ensure nil
  :hook (prog-mode . breadcrumb-local-mode))

;; 11. PDF Tools (GUI only & non-blocking when `epdfinfo' is available)
(use-package pdf-tools
  :ensure nil
  :if (not noninteractive)
  :defer t
  :mode ("\\.[pP][dD][fF]\\'" . my/pdf-view-maybe)
  :init
  (defun my/pdf-view-maybe ()
    "Open PDF with `pdf-view-mode' in GUI when epdfinfo is available, else `doc-view-mode'."
    (if (and (my/gui-p)
             (require 'pdf-tools nil t)
             (or (and (boundp 'pdf-info-epdfinfo-program)
                      pdf-info-epdfinfo-program
                      (file-executable-p pdf-info-epdfinfo-program))
                 (executable-find "epdfinfo")))
        (progn
          (pdf-tools-install :no-query :skip-dependencies)
          (pdf-view-mode))
      (doc-view-mode-maybe)))
  :config
  (setq-default pdf-view-display-size 'fit-page)
  (setq pdf-annot-activate-created-annotations t)
  :bind (:map pdf-view-mode-map
              ("g"     . pdf-view-first-page)
              ("G"     . pdf-view-last-page)
              ("j"     . pdf-view-next-line-or-next-page)
              ("k"     . pdf-view-previous-line-or-previous-page)
              ("M-s r" . pdf-occur)
              ("C-c C-r" . pdf-view-midnight-minor-mode)))

;; 12. Popper: Tame Ephemeral Popup Windows
(use-package popper
  :ensure nil
  :hook (emacs-startup . popper-mode)
  :bind (("C-`"   . popper-toggle)
         ("M-`"   . popper-cycle)
         ("C-M-`" . popper-toggle-type))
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
  :config
  (popper-echo-mode 1))

;; 13. Pulse Current Line on Window / Jump Switch
(defun my/pulse-momentary-line (&rest _)
  "Pulse the current line momentarily after window or jump navigation."
  (when (and (not noninteractive) (window-live-p (selected-window)))
    (pulse-momentary-highlight-one-line (point) 'next-error)))

(dolist (command '(windmove-do-window-select
                   ace-window other-window
                   my/select-window-by-number
                   avy-goto-char avy-goto-char-timer))
  (advice-add command :after #'my/pulse-momentary-line))

(provide 'init-ui)
;;; init-ui.el ends here
