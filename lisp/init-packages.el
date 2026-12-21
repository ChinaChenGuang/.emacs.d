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
            ("melpa"  . "https://melpa.org/packages/")))))

;; 2. Compatibility Layer (`lisp/compat' appended at END of `load-path'!)
;;    IMPORTANT: Appending (`t') ensures Emacs 29/30/31 uses its fast built-in
;;    native-compiled `use-package', `bind-key', and `which-key', while older
;;    Emacs 28 environments seamlessly fall back to bundled polyfills.
(let ((compat-bundled (expand-file-name "lisp/compat" user-emacs-directory)))
  (when (file-directory-p compat-bundled)
    (add-to-list 'load-path compat-bundled t)))

;; 3. Fast-Path Package Activation
;;    If `package-quickstart.elc' (or `.el') exists, load it directly in ~5ms
;;    without loading `package.el' or scanning 100+ `elpa/' subdirectories!
(let ((qs-elc (concat my/package-quickstart-file "c")))
  (cond
   ((file-readable-p qs-elc)
    (load qs-elc nil t t))
   ((file-readable-p my/package-quickstart-file)
    (load my/package-quickstart-file nil t t))
   (t
    ;; Fallback for fresh deployments without a prebuilt quickstart index
    (require 'package)
    (package-initialize)
    (when (and (bound-and-true-p my/emacs-offline-p)
               (not package-activated-list)
               (file-directory-p my/package-user-dir))
      (let ((default-directory my/package-user-dir))
        (normal-top-level-add-subdirs-to-load-path))
      (package-activate-all)))))

;; Load `compat' only after `load-path' is populated by quickstart
(when (< emacs-major-version 31)
  (require 'compat nil t)
  (require 'compat-31 nil t))

(defun my/package-quickstart-rebuild ()
  "Rebuild and byte-compile `package-quickstart.el' for instant startup."
  (interactive)
  (require 'package)
  (unless package--initialized
    (package-initialize))
  (package-quickstart-refresh)
  (when (file-readable-p my/package-quickstart-file)
    (byte-compile-file my/package-quickstart-file))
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

(provide 'init-packages)
;;; init-packages.el ends here
