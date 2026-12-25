;;; init-packages.el --- Fast Package Quickstart & Native use-package -*- lexical-binding: t -*-
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;
;; Package Management Configuration (Zero-Overhead Quickstart + Official Mirrors)
;;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(defconst my/package-user-dir
  (expand-file-name "elpa" user-emacs-directory)
  "Directory containing installed ELPA packages.")

(defconst my/package-quickstart-file
  (expand-file-name "package-quickstart.el" user-emacs-directory)
  "Precomputed autoload and `load-path' cache file.")

(setq package-user-dir my/package-user-dir
      package-quickstart t
      package-quickstart-file my/package-quickstart-file
      package-check-signature nil
      url-queue-timeout 30)

;; 1. Defer heavy `package.el' (`url', `epg', `tabulated-list') configuration
;;    until the user actually invokes `list-packages' or `package-install'.
(with-eval-after-load 'package
  (setq package-user-dir my/package-user-dir
        package-quickstart t
        package-quickstart-file my/package-quickstart-file
        package-check-signature nil)
  (unless (bound-and-true-p my/emacs-offline-p)
    (setq package-archives
          '(("gnu"    . "https://elpa.gnu.org/packages/")
            ("nongnu" . "https://elpa.nongnu.org/nongnu/")
            ("melpa"  . "https://melpa.org/packages/"))))
  ;; Keep git-tracked `custom.el' clean of machine-local `package-selected-packages'
  (advice-add 'package--save-selected-packages :override #'ignore))

;; 2. Compatibility Layer (`lisp/compat' appended at END of `load-path'!)
;;    IMPORTANT: Appending (`t') ensures Emacs 29/30/31 uses its fast built-in
;;    native-compiled `use-package', `bind-key', and `which-key', while older
;;    Emacs 28 environments seamlessly fall back to bundled polyfills.
(let ((compat-bundled (expand-file-name "lisp/compat" user-emacs-directory)))
  (when (file-directory-p compat-bundled)
    (add-to-list 'load-path compat-bundled t)))

;; 3. Fast-Path Package Activation (Freshness & Cross-Version Validated)
;;    Loads `package-quickstart.elc' (or `.el') in ~5ms ONLY when it is not
;;    older than `elpa/' (or `.el'); automatically falls back to `package-initialize'
;;    and rebuilds the cache on idle whenever new packages were added to `elpa/'.
(let* ((qs-el my/package-quickstart-file)
       (qs-elc (concat qs-el "c"))
       (elpa-exists (file-directory-p my/package-user-dir))
       (elc-fresh (and (file-readable-p qs-elc)
                       (or (not (file-readable-p qs-el))
                           (not (file-newer-than-file-p qs-el qs-elc)))
                       (or (not elpa-exists)
                           (not (file-newer-than-file-p my/package-user-dir qs-elc)))))
       (el-fresh  (and (file-readable-p qs-el)
                       (or (not elpa-exists)
                           (not (file-newer-than-file-p my/package-user-dir qs-el)))))
       (loaded nil))
  (when elc-fresh
    (setq loaded (condition-case nil
                     (progn (load qs-elc nil t t) t)
                   (error nil))))
  (when (and (not loaded) el-fresh)
    (setq loaded (condition-case nil
                     (progn
                       (load qs-el nil t t)
                       (unless noninteractive
                         (run-with-idle-timer
                          2.0 nil
                          (lambda ()
                            (when (file-readable-p qs-el)
                              (ignore-errors (byte-compile-file qs-el))))))
                       t)
                   (error nil))))
  (unless loaded
    ;; Fallback when quickstart index is missing, incompatible, or older than `elpa/'
    ;; Temporarily shadow `package-quickstart-file' so Emacs's `package-activate-all'
    ;; does not re-load the very stale quickstart file we just rejected!
    (require 'package)
    (let ((package-quickstart nil)
          (package-quickstart-file
           (expand-file-name ".bypass-stale-quickstart" user-emacs-directory)))
      (package-initialize))
    (when (and (bound-and-true-p my/emacs-offline-p)
               (not package-activated-list)
               elpa-exists)
      (let ((default-directory my/package-user-dir))
        (normal-top-level-add-subdirs-to-load-path))
      (package-activate-all))
    (unless noninteractive
      (run-with-idle-timer 2.0 nil #'my/package-quickstart-rebuild))))

;; Load `compat' only after `load-path' is populated by quickstart
(when (< emacs-major-version 31)
  (require 'compat nil t)
  (require 'compat-31 nil t))

(defun my/package-quickstart-rebuild ()
  "Rebuild and byte-compile `package-quickstart.el' for instant startup."
  (interactive)
  (require 'package)
  (unless package--initialized
    (let ((package-quickstart nil)
          (package-quickstart-file
           (expand-file-name ".bypass-stale-quickstart" user-emacs-directory)))
      (package-initialize)))
  (package-quickstart-refresh)
  (let ((qs-elc (concat my/package-quickstart-file "c")))
    (when (and (file-readable-p my/package-quickstart-file)
               (or (not (file-readable-p qs-elc))
                   (file-newer-than-file-p my/package-quickstart-file qs-elc)))
      (byte-compile-file my/package-quickstart-file)))
  (message "package-quickstart.el(.elc) index rebuilt."))

;; 4. Bootstrap `use-package' (built-in on Emacs 29+, fallback for older Emacs)
(unless (require 'use-package nil t)
  (if (bound-and-true-p my/emacs-offline-p)
      (warn "Critical: `use-package' is missing in offline mode.")
    (require 'package)
    (unless package--initialized (package-initialize))
    (package-install 'use-package)
    (require 'use-package)))

;; Never block startup with network package checks; expand macros minimally.
(setq use-package-always-ensure nil
      use-package-expand-minimally (not init-file-debug)
      use-package-compute-statistics init-file-debug)

;; 5. Self-Healing Lazy Command Dispatch & Missing-Package Installer
(defvar my/command-package-alist
  '((denote                     . denote)
    (consult-denote-find        . consult-denote)
    (consult-denote-grep        . consult-denote)
    (org-roam-node-find         . org-roam)
    (org-roam-node-insert       . org-roam)
    (org-roam-buffer-toggle     . org-roam)
    (consult-org-roam-search    . consult-org-roam)
    (consult-org-roam-backlinks . consult-org-roam)
    (dape                       . dape)
    (dape-continue              . dape)
    (dape-breakpoint-toggle     . dape))
  "Mapping from lazily bound commands to their ELPA package symbols.")

(defvar my/configured-packages
  '(vertico vertico-posframe orderless marginalia consult corfu cape
    embark embark-consult no-littering undo-fu-session gcmh envrc activities
    doom-themes doom-modeline nerd-icons ligature minions keycast
    rainbow-delimiters rainbow-mode highlight-indent-guides breadcrumb
    pdf-tools popper magit yasnippet yasnippet-snippets flycheck apheleia
    imenu-list dumb-jump treesit-fold dape smartparens avy crux expand-region
    multiple-cursors symbol-overlay vundo wgrep eat diff-hl ace-window
    helpful dogears iedit verilog-ts-mode rust-mode yaml-mode jinja2-mode
    markdown-mode markdown-table-wrap visual-fill-column org-appear
    org-modern org-roam org-super-agenda consult-org-roam org-ql valign
    org-download ob-mermaid toc-org org-fragtog cdlatex htmlize ox-gfm
    ox-pandoc denote consult-denote)
  "External ELPA packages referenced by this Emacs configuration.")

(defun my/rescan-elpa-packages ()
  "Activate any packages present in `my/package-user-dir' missing from `load-path'."
  (when (file-directory-p my/package-user-dir)
    (require 'package)
    (let ((package-quickstart nil)
          (package-quickstart-file
           (expand-file-name ".bypass-stale-quickstart" user-emacs-directory)))
      (package-initialize))
    (unless package-activated-list
      (let ((default-directory my/package-user-dir))
        (normal-top-level-add-subdirs-to-load-path))
      (package-activate-all))))

(defun my/package-archives-stale-p (&optional max-age-seconds)
  "Return non-nil if any ELPA `archive-contents' cache is missing or older than MAX-AGE-SECONDS."
  (require 'cl-lib)
  (let ((max-age (or max-age-seconds (* 12 3600))))
    (or (null package-archive-contents)
        (cl-some
         (lambda (archive)
           (let* ((ac-file (expand-file-name
                            (format "archives/%s/archive-contents" (car archive))
                            my/package-user-dir))
                  (attrs (file-attributes ac-file)))
             (or (null attrs)
                 (> (float-time (time-subtract (current-time)
                                               (file-attribute-modification-time attrs)))
                    max-age))))
         package-archives))))

(defun my/package-install-resilient (pkg)
  "Install PKG from ELPA without touching `custom.el', auto-refreshing stale archive indexes."
  (require 'package)
  (unless package--initialized
    (package-initialize))
  (when (my/package-archives-stale-p)
    (message "🔄 ELPA 软件源缓存已过期，正在刷新索引...")
    (package-refresh-contents))
  (condition-case nil
      (package-install pkg 'dont-select)
    (error
     (message "🔄 正在强制刷新 ELPA 软件源并重试安装 `%s'..." pkg)
     (package-refresh-contents)
     (package-install pkg 'dont-select))))

(defun my/invoke-lazy-command (cmd module)
  "Load MODULE and interactively invoke CMD, self-healing stale cache or missing ELPA packages."
  (require module)
  (cond
   ((commandp cmd)
    (call-interactively cmd))
   ((and (file-directory-p my/package-user-dir)
         (progn
           (my/rescan-elpa-packages)
           (load (symbol-name module) nil t)
           (commandp cmd)))
    (unless noninteractive
      (run-with-idle-timer 1.0 nil #'my/package-quickstart-rebuild))
    (call-interactively cmd))
   (t
    (let ((pkg (or (alist-get cmd my/command-package-alist) cmd)))
      (cond
       ((or noninteractive (bound-and-true-p my/emacs-offline-p))
        (user-error "未找到命令 `%s'（插件 `%s' 尚未安装；离线环境请从联网机器同步 elpa/）"
                    cmd pkg))
       ((y-or-n-p (format "插件 `%s' 尚未安装，是否立即从 ELPA 在线安装并启用？" pkg))
        (my/package-install-resilient pkg)
        (unless noninteractive
          (run-with-idle-timer 2.0 nil #'my/package-quickstart-rebuild))
        (load (symbol-name module) nil t)
        (if (commandp cmd)
            (call-interactively cmd)
          (user-error "已安装 `%s'，但仍未找到命令 `%s'，请检查配置" pkg cmd)))
       (t
        (user-error "插件 `%s' 未安装（可执行 M-x package-install RET %s 或 M-x my/packages-install-missing）"
                    pkg pkg)))))))

(defun my/packages-install-missing ()
  "Install any packages from `my/configured-packages' not yet present locally."
  (interactive)
  (when (bound-and-true-p my/emacs-offline-p)
    (user-error "当前处于离线模式 (~/.emacs.d/offline)，无法在线安装缺失插件"))
  (require 'cl-lib)
  (require 'package)
  (unless package--initialized
    (package-initialize))
  (let ((missing (cl-remove-if
                  (lambda (pkg)
                    (or (package-installed-p pkg)
                        (locate-library (symbol-name pkg))))
                  my/configured-packages)))
    (if (null missing)
        (message "✅ 所有配置插件均已安装。")
      (message "📦 检测到 %d 个缺失插件，正在刷新软件源..." (length missing))
      (package-refresh-contents)
      (let ((installed 0)
            (skipped nil))
        (dolist (pkg missing)
          (if (assq pkg package-archive-contents)
              (condition-case err
                  (progn
                    (package-install pkg 'dont-select)
                    (setq installed (1+ installed)))
                (error
                 (push (cons pkg (error-message-string err)) skipped)))
            (push (cons pkg "not found in configured ELPA archives") skipped)))
        (my/package-quickstart-rebuild)
        (if skipped
            (message "✅ 已安装 %d 个插件；跳过 %d 个：%s"
                     installed (length skipped)
                     (mapconcat (lambda (x) (format "%s (%s)" (car x) (cdr x)))
                                (nreverse skipped) ", "))
          (message "✅ 已成功安装全部 %d 个缺失插件并重建 quickstart 索引！" installed))))))

(provide 'init-packages)
;;; init-packages.el ends here
