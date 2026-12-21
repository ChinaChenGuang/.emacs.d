;;; init-core.el --- Core System, Persistence, Lazy Tree-sitter & Performance -*- lexical-binding: t -*-
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;
;; Core System Configuration
;;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; 0. Warning Suppression
(add-to-list 'warning-suppress-types '(treesit))
(add-to-list 'warning-suppress-types '(files))

;; 1. Encoding (Consistent UTF-8 across Linux / macOS / Windows)
(set-language-environment "UTF-8")
(set-default-coding-systems 'utf-8)
(prefer-coding-system 'utf-8-unix)

;; 2. Clean Directory Layout (`var/' & `etc/')
;;    Pre-assign persistence paths BEFORE minor modes activate so `~/.emacs.d/'
;;    stays clean without paying synchronous `no-littering' load cost pre-frame.
(defconst my/var-dir (expand-file-name "var/" user-emacs-directory)
  "Directory for persistent state, history, and caches.")
(defconst my/etc-dir (expand-file-name "etc/" user-emacs-directory)
  "Directory for static configuration assets.")

(unless (file-directory-p my/var-dir) (make-directory my/var-dir t))

(setq no-littering-var-directory my/var-dir
      no-littering-etc-directory my/etc-dir
      save-place-file            (expand-file-name "save-place.el" my/var-dir)
      savehist-file              (expand-file-name "savehist.el" my/var-dir)
      recentf-save-file          (expand-file-name "recentf-save.el" my/var-dir)
      bookmark-default-file      (expand-file-name "bookmarks.el" my/var-dir)
      project-list-file          (expand-file-name "projects.el" my/var-dir)
      eshell-directory-name      (expand-file-name "eshell/" my/var-dir)
      transient-history-file     (expand-file-name "transient/history.el" my/var-dir)
      transient-levels-file      (expand-file-name "transient/levels.el" my/var-dir)
      transient-values-file      (expand-file-name "transient/values.el" my/var-dir)
      tramp-persistency-file-name (expand-file-name "tramp.el" my/var-dir)
      undo-fu-session-directory  (expand-file-name "undo-fu-session/" my/var-dir)
      auto-save-list-file-prefix (expand-file-name "auto-save-list/.saves-" my/var-dir))

(use-package no-littering
  :ensure nil
  :defer t)

;; 3. File Management, Auto-Save & Crash Recovery
(setq create-lockfiles nil)

(let ((backup-dir   (expand-file-name "tmp/backups/" user-emacs-directory))
      (autosave-dir (expand-file-name "tmp/auto-saves/" user-emacs-directory)))
  (unless (file-directory-p backup-dir)   (make-directory backup-dir t))
  (unless (file-directory-p autosave-dir) (make-directory autosave-dir t))
  (setq backup-directory-alist         `(("." . ,backup-dir))
        auto-save-file-name-transforms `((".*" ,autosave-dir t))))

(setq auto-save-default  t
      auto-save-timeout  10
      auto-save-interval 100
      make-backup-files  t
      version-control    t
      ;; Atomic rename backup prevents in-place truncation if I/O is interrupted
      backup-by-copying  nil
      delete-old-versions t
      kept-old-versions  6
      kept-new-versions  9)

;; Silent local-only visited-file auto-save (never touches remote TRAMP buffers)
(defun my/local-file-buffer-p (&optional buffer)
  "Return non-nil if BUFFER visits a local (non-remote) file."
  (let ((file (buffer-file-name (or buffer (current-buffer)))))
    (and file (not (file-remote-p file)))))

(setq auto-save-visited-interval 5)
(when (boundp 'auto-save-visited-predicate)
  (setq auto-save-visited-predicate #'my/local-file-buffer-p))

;; 4. Modern Editing Ergonomics & Rendering Responsiveness
(setq use-short-answers t)
(fset 'yes-or-no-p 'y-or-n-p)

;; High-speed scrolling & large-file rendering optimizations
(setq fast-but-imprecise-scrolling t
      redisplay-skip-fontification-on-input t
      jit-lock-defer-time 0
      kill-do-not-save-duplicates t
      set-mark-command-repeat-pop t
      window-combination-resize t
      help-window-select t
      find-file-suppress-same-file-warnings t
      ;; Context-aware M-x filtering (Emacs 28+)
      read-extended-command-predicate #'command-completion-default-include-p)

;; Disable unneeded bidirectional text scanning for massive RTL/log scrolling speedup
(setq-default bidi-paragraph-direction 'left-to-right
              bidi-inhibit-bpa t)

(when (executable-find "rg")
  (setq xref-search-program 'ripgrep))

;; Disable Emacs 31 `delete-selection-replacement' yellow highlight overlay & CUA register ?0 hook
(setq delete-selection-save-to-register nil
      cua-delete-copy-to-register-0 nil)
(with-eval-after-load 'delsel
  (put 'kill-word 'delete-selection 'supersede)
  (put 'backward-kill-word 'delete-selection 'supersede)
  (when (facep 'delete-selection-replacement)
    (set-face-attribute 'delete-selection-replacement nil
                        :inherit nil
                        :background 'unspecified
                        :foreground 'unspecified))
  (when (and (boundp 'delete-selection--replacement-text)
             (overlayp delete-selection--replacement-text))
    (delete-overlay delete-selection--replacement-text)
    (setq delete-selection--replacement-text nil)))

;; Strip external background/face properties on yank to avoid colored paste residue
(add-to-list 'yank-excluded-properties 'face)
(add-to-list 'yank-excluded-properties 'background)

;; Activate immediate interactive modes on `emacs-startup-hook', and defer
;; file-only background watchers (`editorconfig', `so-long', `auto-revert', `no-littering')
;; to first file open or 0.5s idle so initial frame interaction is instantaneous.
(defvar my/core--deferred-file-modes-loaded nil)
(defun my/core-activate-file-modes-once ()
  "Enable file-oriented global modes once on first file visit or short idle."
  (unless my/core--deferred-file-modes-loaded
    (setq my/core--deferred-file-modes-loaded t)
    (remove-hook 'find-file-hook #'my/core-activate-file-modes-once)
    (require 'no-littering nil t)
    (global-auto-revert-mode 1)
    (when (fboundp 'auto-save-visited-mode)
      (auto-save-visited-mode 1))
    (when (fboundp 'global-so-long-mode)
      (global-so-long-mode 1))
    (when (fboundp 'editorconfig-mode)
      (editorconfig-mode 1))))

(defun my/core-post-startup-setup ()
  "Enable lightweight interactive global minor modes right after startup."
  (save-place-mode 1)
  (savehist-mode 1)
  (delete-selection-mode 1)
  (when (fboundp 'global-visual-wrap-prefix-mode)
    (global-visual-wrap-prefix-mode 1))
  ;; Pixel-precise smooth scroll is only meaningful on GUI frames
  (when (and (my/gui-p) (fboundp 'pixel-scroll-precision-mode))
    (pixel-scroll-precision-mode 1))
  (let ((inhibit-message t))
    (repeat-mode 1))
  (add-hook 'find-file-hook #'my/core-activate-file-modes-once)
  (unless noninteractive
    (run-with-idle-timer 0.5 nil #'my/core-activate-file-modes-once)))

(add-hook 'emacs-startup-hook #'my/core-post-startup-setup)

;; Enable pixel-scroll-precision dynamically if a GUI client connects to a daemon
(add-hook 'after-make-frame-functions
          (lambda (frame)
            (when (and (display-graphic-p frame)
                       (fboundp 'pixel-scroll-precision-mode)
                       (not (bound-and-true-p pixel-scroll-precision-mode)))
              (pixel-scroll-precision-mode 1))))

;; 5. Lazy & Adaptive Tree-sitter Engine (Emacs 29 / 30 / 31)
;;    - Zero `dlopen' probes during startup: grammars are verified lazily and cached.
;;    - Cross-platform shared-library detection (.so on Linux, .dylib on macOS, .dll on Windows).
(defconst my/treesit-local-dir
  (expand-file-name "tree-sitter" user-emacs-directory)
  "User-bundled Tree-sitter grammar directory.")

(when (and (boundp 'treesit-extra-load-path)
           (file-directory-p my/treesit-local-dir))
  (add-to-list 'treesit-extra-load-path my/treesit-local-dir))

(with-eval-after-load 'treesit
  (when (file-directory-p my/treesit-local-dir)
    (add-to-list 'treesit-extra-load-path my/treesit-local-dir))
  (setq treesit-font-lock-level 4)
  (if (bound-and-true-p my/emacs-offline-p)
      (progn
        (when (boundp 'treesit-auto-install-grammar)
          (setq treesit-auto-install-grammar 'never))
        (setq treesit-language-source-alist nil))
    (when (boundp 'treesit-auto-install-grammar)
      (setq treesit-auto-install-grammar 'ask))
    (add-to-list 'treesit-language-source-alist
                 '(systemverilog "https://github.com/gmlarumbe/tree-sitter-systemverilog"))))

(defconst my/treesit-mode-specs
  '((c-mode          c-ts-mode          c)
    (c++-mode        c++-ts-mode        cpp)
    (rust-mode       rust-ts-mode       rust)
    (yaml-mode       yaml-ts-mode       yaml)
    (conf-toml-mode  toml-ts-mode       toml)
    (sh-mode         bash-ts-mode       bash)
    (python-mode     python-ts-mode     python)
    (json-mode       json-ts-mode       json)
    (js-json-mode    json-ts-mode       json)
    (javascript-mode js-ts-mode         javascript)
    (js-mode         js-ts-mode         javascript)
    (typescript-mode typescript-ts-mode typescript)
    (nil             tsx-ts-mode        tsx)
    (lua-mode        lua-ts-mode        lua)
    (go-mode         go-ts-mode         go)
    (nil             go-mod-ts-mode     gomod)
    (css-mode        css-ts-mode        css)
    (html-mode       html-ts-mode       html)
    (mhtml-mode      html-ts-mode       html)
    (dockerfile-mode dockerfile-ts-mode dockerfile)
    (cmake-mode      cmake-ts-mode      cmake))
  "List of (ORIG-MODE TS-MODE LANG) specs for Tree-sitter mode mapping.")

(defvar my/treesit--ready-cache (make-hash-table :test 'eq)
  "Memoized readiness table mapping Tree-sitter LANG symbols to booleans.")

(defun my/treesit-lang-ready-p (lang)
  "Return non-nil if Tree-sitter grammar LANG is loadable (cached per session)."
  (when (and (fboundp 'treesit-available-p) (treesit-available-p))
    (let ((cached (gethash lang my/treesit--ready-cache 'miss)))
      (if (not (eq cached 'miss))
          cached
        (require 'treesit)
        (let ((ok (not (null (treesit-ready-p lang t)))))
          (puthash lang ok my/treesit--ready-cache)
          ok)))))

(defun my/treesit--local-grammar-exists-p (lang)
  "Fast `stat'-only check for bundled `libtree-sitter-LANG.{so,dylib,dll}'."
  (when (file-directory-p my/treesit-local-dir)
    (let ((base (expand-file-name (format "libtree-sitter-%s" lang) my/treesit-local-dir)))
      (or (file-exists-p (concat base ".so"))
          (file-exists-p (concat base ".dylib"))
          (file-exists-p (concat base ".dll"))))))

;; Fast zero-`dlopen' remap pre-registration for locally bundled grammars (~0.3ms);
;; full verification for system-wide grammars runs lazily on idle.
(when (and (fboundp 'treesit-available-p) (treesit-available-p))
  (setq treesit-font-lock-level 4)
  (let (ready-ts-modes)
    (dolist (item my/treesit-mode-specs)
      (let ((orig-mode (nth 0 item))
            (ts-mode   (nth 1 item))
            (lang      (nth 2 item)))
        (when (and (fboundp ts-mode)
                   (my/treesit--local-grammar-exists-p lang))
          (push ts-mode ready-ts-modes)
          (when orig-mode
            (when (boundp 'treesit-major-mode-remap-alist)
              (add-to-list 'treesit-major-mode-remap-alist (cons orig-mode ts-mode)))
            (add-to-list 'major-mode-remap-alist (cons orig-mode ts-mode))))))
    (when (boundp 'treesit-enabled-modes)
      (setq treesit-enabled-modes (delete-dups ready-ts-modes))))
  ;; On idle, also discover any OS-installed grammars outside `~/.emacs.d/tree-sitter/'
  (unless noninteractive
    (run-with-idle-timer
     1.5 nil
     (lambda ()
       (let ((ready-ts-modes (and (boundp 'treesit-enabled-modes)
                                  (listp treesit-enabled-modes)
                                  treesit-enabled-modes)))
         (dolist (item my/treesit-mode-specs)
           (let ((orig-mode (nth 0 item))
                 (ts-mode   (nth 1 item))
                 (lang      (nth 2 item)))
             (when (and (fboundp ts-mode)
                        (my/treesit-lang-ready-p lang))
               (push ts-mode ready-ts-modes)
               (when orig-mode
                 (when (boundp 'treesit-major-mode-remap-alist)
                   (add-to-list 'treesit-major-mode-remap-alist (cons orig-mode ts-mode)))
                 (add-to-list 'major-mode-remap-alist (cons orig-mode ts-mode))))))
         (when (boundp 'treesit-enabled-modes)
           (setq treesit-enabled-modes (delete-dups ready-ts-modes))))))))

(defun my/treesit-status ()
  "Display a diagnostic report of Tree-sitter support, grammars, and folding."
  (interactive)
  (let ((buf (get-buffer-create "*Tree-sitter Status*"))
        (avail (and (fboundp 'treesit-available-p) (treesit-available-p)))
        (fold-alist (and (boundp 'treesit-fold-range-alist) treesit-fold-range-alist))
        (rows '((systemverilog verilog-ts-mode))))
    (dolist (spec my/treesit-mode-specs)
      (let ((ts-mode (nth 1 spec))
            (lang    (nth 2 spec)))
        (unless (assq lang rows)
          (push (list lang ts-mode) rows))))
    (setq rows (nreverse rows))
    (with-current-buffer buf
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert "=== Emacs Tree-sitter Status ===\n")
        (insert (format "Emacs Version       : %s\n" emacs-version))
        (insert (format "Platform            : %s (%s)\n"
                        system-type (if (my/gui-p) "GUI" "Terminal/CLI")))
        (insert (format "Environment         : %s\n"
                        (if (bound-and-true-p my/emacs-offline-p)
                            "Offline Server (~/.emacs.d/offline)"
                          "Local Online")))
        (insert (format "TREE_SITTER Feature : %s\n"
                        (if (string-match-p "TREE_SITTER" system-configuration-features)
                            "YES" "NO")))
        (insert (format "treesit-available-p : %S\n" avail))
        (insert (format "ABI Version         : %S\n"
                        (when (and avail (fboundp 'treesit-library-abi-version))
                          (require 'treesit)
                          (treesit-library-abi-version))))
        (insert (format "Font-lock Level     : %S\n"
                        (bound-and-true-p treesit-font-lock-level)))
        (insert (format "Auto-install Grammar: %S\n"
                        (bound-and-true-p treesit-auto-install-grammar)))
        (insert (format "Extra Load Path     : %S\n\n"
                        (bound-and-true-p treesit-extra-load-path)))
        (insert (format "%-16s %-10s %-22s %s\n"
                        "Language" "Status" "Target Mode" "Fold Rules"))
        (insert (make-string 64 ?-) "\n")
        (dolist (row rows)
          (let* ((lang (nth 0 row))
                 (ts-mode (nth 1 row))
                 (ready (and avail (my/treesit-lang-ready-p lang)))
                 (rules (length (alist-get ts-mode fold-alist))))
            (insert (format "%-16s %-10s %-22s %d\n"
                            lang
                            (if ready "READY" "FALLBACK")
                            ts-mode
                            rules))))
        (goto-char (point-min)))
      (special-mode))
    (pop-to-buffer buf)))

;; 6. EDA Filelist Mode (.f / .flist / .vc / .args / .vf)
(defvar eda-filelist-font-lock-keywords
  '(("\\$[{(][^}) \t\n]+[})]\\|\\$[A-Za-z0-9_]+"
     0 font-lock-variable-name-face)
    ("\\+[A-Za-z0-9_]+\\(?:\\+[A-Za-z0-9_+=,.:/-]*\\)?"
     0 font-lock-builtin-face)
    ("\\(?:^\\|[ \t]\\)\\(-[a-zA-Z0-9_+-]+\\)"
     1 font-lock-keyword-face))
  "Font-lock keywords for EDA filelist buffers.")

(define-derived-mode eda-filelist-mode text-mode "EDA-Filelist"
  "Lightweight mode for EDA simulation/synthesis filelists (.f, .flist, .vc, .args, .vf)."
  (modify-syntax-entry ?/ ". 124b" eda-filelist-mode-syntax-table)
  (modify-syntax-entry ?* ". 23" eda-filelist-mode-syntax-table)
  (modify-syntax-entry ?\n "> b" eda-filelist-mode-syntax-table)
  (modify-syntax-entry ?# "< b" eda-filelist-mode-syntax-table)
  (modify-syntax-entry ?\" "\"" eda-filelist-mode-syntax-table)
  (setq-local comment-start "// ")
  (setq-local comment-end "")
  (setq-local comment-start-skip "\\(?://+\\|#+\\)[ \t]*")
  (setq-local font-lock-defaults '(eda-filelist-font-lock-keywords nil nil nil nil))
  (setq-local indent-tabs-mode nil))

(dolist (ext '("\\.[fF]\\'" "\\.flist\\'" "\\.vc\\'" "\\.args\\'" "\\.vf\\'"))
  (add-to-list 'auto-mode-alist (cons ext #'eda-filelist-mode)))

;; 7. Default Indentation Standards (2 spaces globally, 4 spaces for Python)
(setq-default indent-tabs-mode nil
              tab-width 2
              standard-indent 2
              c-basic-offset 2
              js-indent-level 2
              css-indent-offset 2
              verilog-indent-level 2
              verilog-indent-level-module 2
              verilog-indent-level-declaration 2
              verilog-indent-level-behavioral 2
              verilog-ts-indent-level 2
              rust-indent-offset 2
              typescript-ts-mode-indent-offset 2
              json-ts-mode-indent-offset 2
              lua-ts-indent-offset 2
              go-ts-mode-indent-offset 2
              python-indent-offset 4)

;; 8. Compilation ANSI Colors (EDA Simulation Logs)
(use-package ansi-color
  :ensure nil
  :hook (compilation-filter . ansi-color-compilation-filter))

;; 9. Persistent Undo & Idle GC (GCMH)
(use-package undo-fu-session
  :ensure nil
  :hook (emacs-startup . undo-fu-session-global-mode))

(use-package gcmh
  :ensure nil
  :hook (emacs-startup . gcmh-mode)
  :init
  (setq gcmh-idle-delay 'auto
        gcmh-auto-idle-delay-factor 10
        gcmh-high-threshold (* 64 1024 1024)))

;; 10. On-Demand Environment & Workspace Tools
(use-package envrc
  :ensure nil
  :commands (envrc-mode envrc-global-mode))

(use-package activities
  :ensure nil
  :defer t
  :bind (("C-x C-a C-a" . activities-resume)
         ("C-x C-a C-q" . activities-suspend)
         ("C-x C-a C-s" . activities-save)
         ("C-x C-a C-l" . activities-list)
         ("C-x C-a n"   . activities-new)
         ("C-x C-a g"   . activities-revert))
  :config
  (activities-mode 1)
  (activities-tabs-mode 1))

(provide 'init-core)
;;; init-core.el ends here
