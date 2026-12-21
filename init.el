;;; init.el --- Emacs Configuration Entry Point -*- lexical-binding: t -*-
;;; Commentary:
;; Modular, cross-platform (Linux / macOS / Windows, GUI & CLI), lazy-loaded Emacs setup.
;;; Code:

;; 0. Warning Suppression
(setq native-comp-async-report-warnings-errors 'silent
      byte-compile-warnings nil
      warning-suppress-types '((bytecomp) (native-compiler) (treesit) (files)))

;; 1. Load Path & Offline Flag
(add-to-list 'load-path (expand-file-name "lisp" user-emacs-directory))

(defvar my/emacs-offline-p
  (file-exists-p (expand-file-name "offline" user-emacs-directory))
  "Non-nil when running in offline server mode (marked by ~/.emacs.d/offline).")

(when my/emacs-offline-p
  (require 'init-offline))

;; 2. Core Modules (Fast Startup Pipeline)
(require 'init-platform)    ; OS (Linux/macOS/Windows), PATH, GUI/CLI & Clipboard
(require 'init-packages)    ; Zero-overhead package-quickstart & native use-package
(require 'init-proxy)       ; On-demand network proxy (C-c x)
(require 'init-core)        ; Core editing, backups, lazy Tree-sitter, performance
(require 'init-stats)       ; Lightweight command usage telemetry
(require 'init-ui)          ; Theme, cross-OS fonts, modeline, comments & popper
(require 'init-completion)  ; Vertico + Orderless + Marginalia + Consult + Corfu
(require 'init-dev)         ; Magit, Eglot, Apheleia, Flycheck, Treesit-fold
(require 'init-misc)        ; Smartparens, Avy, Crux, Dired, Eat/Eshell, Diff-hl

;; 3. On-Demand Language & Tool Routers (Zero Startup `dlopen' Cost)
(defun my/register-lazy-mode (patterns module mode-fn &optional ts-mode ts-lang)
  "Associate file PATTERNS so opening a matching file lazily loads MODULE
and activates TS-MODE (when TS-LANG grammar is ready) or MODE-FN."
  (dolist (pattern patterns)
    (add-to-list 'auto-mode-alist
                 (cons pattern
                       (lambda ()
                         (when module (require module nil t))
                         (let ((real-mode
                                (cond
                                 ((and ts-mode ts-lang
                                       (fboundp ts-mode)
                                       (my/treesit-lang-ready-p ts-lang))
                                  ts-mode)
                                 ((alist-get mode-fn major-mode-remap-alist))
                                 (t mode-fn))))
                           (when (fboundp real-mode)
                             (funcall real-mode))))))))

(defun my/register-lazy-keys (key-bindings module)
  "Bind KEY-BINDINGS to load MODULE on first keypress and invoke target command."
  (dolist (pair key-bindings)
    (let ((key (car pair))
          (cmd (cdr pair)))
      (global-set-key (kbd key)
                      (lambda ()
                        (interactive)
                        (require module)
                        (call-interactively cmd))))))

;; A. Verilog & SystemVerilog (EDA Hardware Design)
(my/register-lazy-mode '("\\.v\\'" "\\.vh\\'" "\\.sv\\'" "\\.svh\\'")
                       'init-verilog 'verilog-mode 'verilog-ts-mode 'systemverilog)
(my/register-lazy-keys '(("C-c v" . my/verilog-menu)) 'init-verilog)

;; B. Org Mode, Org-Roam & Denote
(my/register-lazy-mode '("\\.org\\'" "\\.org_archive\\'") 'init-org 'org-mode)
(my/register-lazy-keys '(("C-c a"   . org-agenda)
                         ("C-c c"   . org-capture)
                         ("C-c n f" . org-roam-node-find)
                         ("C-c n i" . org-roam-node-insert)
                         ("C-c n l" . org-roam-buffer-toggle)
                         ("C-c n s" . consult-org-roam-search)
                         ("C-c n b" . consult-org-roam-backlinks)
                         ("C-c n L" . org-store-link)
                         ("C-c n S" . my/org-sync-gdrive)
                         ("C-c n d" . denote)
                         ("C-c n D" . consult-denote-find))
                       'init-org)

;; C. Markdown
(my/register-lazy-mode '("\\.md\\'" "\\.markdown\\'") 'init-markdown 'gfm-mode)

;; D. C / C++ & SystemC
(my/register-lazy-mode '("\\.c\\'")
                       'init-cpp 'c-mode 'c-ts-mode 'c)
(my/register-lazy-mode '("\\.cpp\\'" "\\.cxx\\'" "\\.cc\\'" "\\.h\\'" "\\.hpp\\'")
                       'init-cpp 'c++-mode 'c++-ts-mode 'cpp)
(my/register-lazy-mode '("\\.sc\\'" "\\.systemc\\'")
                       'init-systemc 'c++-mode 'c++-ts-mode 'cpp)

;; E. Scripting, Systems & Configuration Languages
(my/register-lazy-mode '("\\.py\\'")
                       nil 'python-mode 'python-ts-mode 'python)
(my/register-lazy-mode '("\\.json\\'")
                       nil 'js-json-mode 'json-ts-mode 'json)
(my/register-lazy-mode '("\\.sh\\'" "\\.bash\\'" "\\.csh\\'" "\\.tcsh\\'" "\\.[tc]*csh\\(rc\\)?\\'")
                       'init-shell 'sh-mode 'bash-ts-mode 'bash)
;; Ensure scripts opened via shebang (`interpreter-mode-alist') also load `init-shell'
(with-eval-after-load 'sh-script
  (require 'init-shell))

(my/register-lazy-mode '("\\.rs\\'")
                       'init-rust 'rust-mode 'rust-ts-mode 'rust)
(my/register-lazy-mode '("\\.ya?ml\\'")
                       'init-yaml 'yaml-mode 'yaml-ts-mode 'yaml)
(my/register-lazy-mode '("\\.toml\\'" "\\.kemurc\\'")
                       'init-toml 'conf-toml-mode 'toml-ts-mode 'toml)
(my/register-lazy-mode '("\\.tcl\\'" "\\.exp\\'" "\\.itcl\\'" "\\.qel\\'" "\\.sdc\\'" "\\.xdc\\'")
                       'init-tcl 'tcl-mode)
(my/register-lazy-mode '("\\.p[lm]\\'" "\\.t\\'" "\\.perl\\'")
                       'init-perl 'cperl-mode)
(my/register-lazy-mode '("\\.lua\\'")
                       nil 'lua-mode 'lua-ts-mode 'lua)
(my/register-lazy-mode '("\\.go\\'")
                       nil 'prog-mode 'go-ts-mode 'go)
(my/register-lazy-mode '("/go\\.mod\\'")
                       nil 'conf-mode 'go-mod-ts-mode 'gomod)
(my/register-lazy-mode '("\\.ts\\'")
                       nil 'js-mode 'typescript-ts-mode 'typescript)
(my/register-lazy-mode '("\\.tsx\\'")
                       nil 'js-mode 'tsx-ts-mode 'tsx)
(my/register-lazy-mode '("/Dockerfile\\(?:\\.[^/]+\\)?\\'")
                       nil 'conf-mode 'dockerfile-ts-mode 'dockerfile)
(my/register-lazy-mode '("\\.css\\'")
                       nil 'css-mode 'css-ts-mode 'css)
(my/register-lazy-mode '("\\.jinja2?\\'" "\\.j2\\'")
                       'init-jinja2 'jinja2-mode)

;; Force `jinja2-mode' on `.j2' / `.jinja2' templates even when line 1 has a shebang
(defun my/jinja2-enforce-template-mode ()
  "Force `jinja2-mode' for .j2 and .jinja2 files even if they contain a shebang."
  (when (and buffer-file-name
             (string-match-p "\\.\\(jinja2?\\|j2\\)\\'" buffer-file-name)
             (not (derived-mode-p 'jinja2-mode)))
    (require 'init-jinja2)
    (jinja2-mode)))
(add-hook 'find-file-hook #'my/jinja2-enforce-template-mode)

;; F. Debugging & Remote Editing (Dape / TRAMP)
(my/register-lazy-keys '(("<f5>"    . dape-continue)
                         ("<f9>"    . dape-breakpoint-toggle)
                         ("C-x t d" . dape))
                       'init-debug)
(my/register-lazy-keys '(("C-c R"   . my/find-remote-file)) 'init-tramp)

;; 4. Startup Restoration & Telemetry
(add-hook 'emacs-startup-hook
          (lambda ()
            (when (boundp 'my/saved-file-name-handler-alist)
              (setq file-name-handler-alist
                    (delete-dups (append file-name-handler-alist
                                         my/saved-file-name-handler-alist))))
            (setq gc-cons-threshold (* 32 1024 1024)
                  gc-cons-percentage 0.1)
            (message "Emacs ready in %s (%d features, %d GCs)."
                     (emacs-init-time "%.2fs")
                     (length features)
                     gcs-done))
          -90)

;; 5. Custom & Machine-Local Files
(setq custom-file (expand-file-name "custom.el" user-emacs-directory))
(when (file-exists-p custom-file)
  (load custom-file nil t))

(let ((local-config (expand-file-name "local.el" user-emacs-directory)))
  (when (file-exists-p local-config)
    (load local-config nil t)))

;;; init.el ends here
