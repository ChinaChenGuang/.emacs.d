;;; early-init.el --- Early Initialization & Performance Tuning -*- lexical-binding: t -*-
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;
;; Early Initialization - Performance, Cross-Platform & UI Flicker Prevention
;;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; 1. Garbage Collection & Loader Optimization during Startup
;; Maximize GC threshold during boot; restored to runtime defaults on startup.
(setq gc-cons-threshold most-positive-fixnum
      gc-cons-percentage 0.6)

;; Save and temporarily clear `file-name-handler-alist' to bypass expensive
;; TRAMP / jka-compr regex matching on every loaded Lisp file (huge win on
;; Windows NTFS and enterprise NFS mounts).
(defvar my/saved-file-name-handler-alist file-name-handler-alist)
(setq file-name-handler-alist nil)

;; Avoid double `stat' syscalls (.el vs .elc) during interactive startup.
(setq load-prefer-newer noninteractive)

;; Prevent font cache compaction pauses (critical on Windows & CJK fonts).
(setq inhibit-compacting-font-caches t)

;; High-throughput subprocess I/O (4 MB chunks for Eglot LSP, Ripgrep, Magit).
(setq read-process-output-max (* 4 1024 1024)
      process-adaptive-read-buffering nil)

;; Quiet async native-compilation & byte-compilation noise early.
(setq native-comp-async-report-warnings-errors 'silent
      byte-compile-warnings nil)

;; 2. UI Pre-loading & Zero-Flash Frame Initialization
(setq frame-inhibit-implied-resize t
      frame-resize-pixelwise t
      window-resize-pixelwise t
      inhibit-startup-screen t
      inhibit-startup-message t
      inhibit-startup-echo-area-message user-login-name
      initial-scratch-message nil
      initial-major-mode 'fundamental-mode)

;; Pre-paint Gruvbox dark background before the first frame maps so GUI startup
;; on Linux / macOS / Windows never flashes white.
(setq default-frame-alist
      (append '((tool-bar-lines . 0)
                (vertical-scroll-bars . nil)
                (horizontal-scroll-bars . nil)
                (background-color . "#282828")
                (foreground-color . "#ebdbb2"))
              ;; Keep native top menu bar only on macOS GUI (0 vertical pixels);
              ;; hide menu bar everywhere else (Linux/Windows/CLI).
              (unless (eq system-type 'darwin)
                '((menu-bar-lines . 0)))
              ;; Seamless dark titlebar on macOS GUI.
              (when (eq system-type 'darwin)
                '((ns-transparent-titlebar . t)
                  (ns-appearance . dark)))
              default-frame-alist))

(unless (eq system-type 'darwin)
  (setq menu-bar-mode nil))
(setq tool-bar-mode nil
      scroll-bar-mode nil)

;; 3. Package Management Hand-off
;; Disable automatic `package-initialize' before `init.el'; `init-packages.el'
;; loads `package-quickstart' directly without pulling in `package.el'.
(setq package-enable-at-startup nil
      package-quickstart t)

;;; early-init.el ends here
