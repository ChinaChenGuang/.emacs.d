;;; init-platform.el --- Multi-OS (Linux/macOS/Windows) & GUI/CLI/Daemon Support -*- lexical-binding: t -*-
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;
;; Cross-Platform & Display Environment Abstraction
;; Supports: Linux / macOS / Windows (Native & WSL) across GUI, CLI (-nw), & Daemon
;;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; 1. Platform & Environment Predicates
(defconst my/is-mac     (eq system-type 'darwin)
  "Non-nil on macOS (Darwin).")

(defconst my/is-linux   (eq system-type 'gnu/linux)
  "Non-nil on GNU/Linux.")

(defconst my/is-windows (memq system-type '(windows-nt ms-dos cygwin))
  "Non-nil on Windows.")

(defconst my/is-wsl
  (and my/is-linux
       (or (getenv "WSL_DISTRO_NAME")
           (getenv "WSL_INTEROP")))
  "Non-nil when running inside Windows Subsystem for Linux (WSL).")

(defconst my/is-ssh
  (not (null (or (getenv "SSH_TTY") (getenv "SSH_CONNECTION") (getenv "SSH_CLIENT"))))
  "Non-nil when running inside a remote SSH session.")

(defun my/gui-p (&optional frame)
  "Return non-nil if FRAME (or selected frame) is a graphical display."
  (display-graphic-p (or frame (selected-frame))))

(defun my/tty-child-frame-p ()
  "Return non-nil if the current Emacs build supports native TTY child frames (Emacs 31+)."
  (featurep 'tty-child-frames))

;; 2. Cross-Platform `PATH' and `exec-path' Synchronization
;;    Uses `path-separator' (`;' on Windows, `:' on Unix) so Windows PATH is
;;    never corrupted, and populates Homebrew / user-local paths on macOS/Linux GUI.
(defun my/add-exec-paths (dirs &optional prepend)
  "Add existing directories in DIRS to `exec-path' and `PATH' safely."
  (let* ((raw-path (or (getenv "PATH") ""))
         (path-parts (split-string raw-path (regexp-quote path-separator) t)))
    (dolist (dir (if prepend (reverse dirs) dirs))
      (when (and dir (file-directory-p dir))
        (let ((clean-dir (directory-file-name (expand-file-name dir))))
          (add-to-list 'exec-path clean-dir (not prepend))
          (unless (member clean-dir path-parts)
            (setq path-parts (if prepend
                                 (cons clean-dir path-parts)
                               (append path-parts (list clean-dir))))))))
    (setenv "PATH" (mapconcat #'identity path-parts path-separator))))

;; Portable `~/.emacs.d/bin' takes highest priority on every OS
(my/add-exec-paths (list (expand-file-name "bin" user-emacs-directory)) t)

;; Common user-local & OS package manager binary directories (zero-subprocess fast sync)
(my/add-exec-paths
 (append
  (list (expand-file-name "~/bin")
        (expand-file-name "~/.local/bin")
        (expand-file-name "~/.cargo/bin")
        (expand-file-name "~/go/bin"))
  (when my/is-mac
    '("/opt/homebrew/bin"
      "/opt/homebrew/sbin"
      "/usr/local/bin"
      "/usr/local/sbin"
      "/Library/Apple/usr/bin"))))

;; On macOS GUI launched from Dock/Spotlight, inherit any extra login-shell PATH
;; entries asynchronously on idle without blocking startup.
(when (and my/is-mac (not noninteractive))
  (run-with-idle-timer
   1.0 nil
   (lambda ()
     (when (and (my/gui-p) (not (getenv "TERM_PROGRAM")))
       (when-let* ((shell (or (getenv "SHELL") "/bin/zsh"))
                   ((file-executable-p shell))
                   (out (ignore-errors
                          (with-temp-buffer
                            (when (eq 0 (call-process shell nil t nil "-l" "-c" "printf '%s' \"$PATH\""))
                              (buffer-string)))))
                   ((not (string-empty-p out))))
         (my/add-exec-paths (split-string out ":" t)))))))

;; User-local `libtree-sitter' runtime path for Linux (`LD_LIBRARY_PATH') & macOS (`DYLD_LIBRARY_PATH')
(let ((local-lib (expand-file-name "lib" user-emacs-directory)))
  (when (and (not my/is-windows) (file-directory-p local-lib))
    (let* ((var (if my/is-mac "DYLD_LIBRARY_PATH" "LD_LIBRARY_PATH"))
           (cur (getenv var))
           (parts (and cur (split-string cur ":" t))))
      (unless (member local-lib parts)
        (setenv var (if cur (concat local-lib ":" cur) local-lib))))))

;; 3. macOS (`darwin') Native Experience
(when my/is-mac
  ;; Command (⌘) -> Meta (`M-'), Option (⌥) -> Super (`s-')
  (setq mac-command-modifier 'meta
        mac-option-modifier 'super
        ns-command-modifier 'meta
        ns-option-modifier 'super
        ns-use-proxy-icon nil
        ns-pop-up-frames nil
        mac-redisplay-dont-reset-vscroll t
        mac-mouse-wheel-smooth-scroll t))

;; 4. Windows (`windows-nt') Native Performance & Compatibility
(when (eq system-type 'windows-nt)
  ;; High-speed subprocess pipe I/O & NTFS stat optimizations
  (setq w32-pipe-read-delay 0
        w32-pipe-buffer-size (* 64 1024)
        w32-get-true-file-attributes nil
        w32-use-full-screen-buffer nil
        ;; Required for Emacs server/client on Windows
        server-use-tcp t)
  ;; Prefer UTF-8 files while avoiding broken CRLF conversions in unix repos
  (prefer-coding-system 'utf-8-unix))

;; 5. Terminal / CLI (`emacs -nw' & `emacsclient -t') First-Class Experience
;;    - Enables mouse clicks, wheel scrolling, and window divider dragging in TTY.
;;    - Bridges kill-ring to system clipboard across SSH (OSC 52), macOS (`pbcopy'),
;;      Wayland (`wl-copy'), X11 (`xclip'/`xsel'), and WSL/Windows (`clip.exe'),
;;      while keeping native GUI clipboard intact in mixed GUI+TTY daemon sessions!

(setq select-enable-clipboard t
      save-interprogram-paste-before-kill t)

(defun my/osc52-copy (text)
  "Send TEXT to the local terminal clipboard over ANSI OSC 52 (works over SSH)."
  (let* ((b64 (base64-encode-string (encode-coding-string text 'utf-8-unix) t))
         (tmux-p (getenv "TMUX"))
         (seq (if tmux-p
                  (format "\ePtmux;\e\e]52;c;%s\a\e\\" b64)
                (format "\e]52;c;%s\a" b64))))
    (when (and (not (my/gui-p))
               (<= (length b64) 100000))
      (send-string-to-terminal seq))))

(defvar my/tty-copy-cmd
  (cond
   ;; Over SSH, OSC 52 reaches the user's local client clipboard directly
   (my/is-ssh nil)
   (my/is-mac
    (when (executable-find "pbcopy") '("pbcopy")))
   (my/is-wsl
    (when (executable-find "clip.exe") '("clip.exe")))
   ((and (getenv "WAYLAND_DISPLAY") (executable-find "wl-copy"))
    '("wl-copy"))
   ((and (getenv "DISPLAY") (executable-find "xclip"))
    '("xclip" "-selection" "clipboard" "-in"))
   ((and (getenv "DISPLAY") (executable-find "xsel"))
    '("xsel" "--clipboard" "--input")))
  "External clipboard copy command for local TTY sessions, or nil to use OSC 52.")

(defvar my/tty-paste-cmd
  (cond
   (my/is-ssh nil)
   (my/is-mac
    (when (executable-find "pbpaste") '("pbpaste")))
   (my/is-wsl
    (when (executable-find "powershell.exe")
      '("powershell.exe" "-NoProfile" "-NonInteractive" "-Command" "Get-Clipboard")))
   ((and (getenv "WAYLAND_DISPLAY") (executable-find "wl-paste"))
    '("wl-paste" "--no-newline"))
   ((and (getenv "DISPLAY") (executable-find "xclip"))
    '("xclip" "-selection" "clipboard" "-out"))
   ((and (getenv "DISPLAY") (executable-find "xsel"))
    '("xsel" "--clipboard" "--output")))
  "External clipboard paste command for local TTY sessions.")

(defvar my/tty-last-copied nil
  "Last string copied in TTY mode to avoid echoing stale clipboard back as new paste.")

(defun my/tty-clipboard-copy (text)
  "Copy TEXT from a TTY frame using local clipboard tool or OSC 52."
  (setq my/tty-last-copied text)
  (if my/tty-copy-cmd
      (ignore-errors
        (let ((proc (make-process
                     :name "my-tty-clipboard-copy"
                     :buffer nil
                     :command my/tty-copy-cmd
                     :connection-type 'pipe
                     :noquery t)))
          (process-send-string proc text)
          (process-send-eof proc)))
    (my/osc52-copy text)))

(defun my/tty-clipboard-paste ()
  "Paste text into a TTY frame from local clipboard tool when available."
  (when my/tty-paste-cmd
    (let ((out (ignore-errors
                 (with-temp-buffer
                   (when (eq 0 (apply #'call-process
                                      (car my/tty-paste-cmd)
                                      nil t nil
                                      (cdr my/tty-paste-cmd)))
                     (let ((s (buffer-string)))
                       (if my/is-wsl
                           (replace-regexp-in-string "\r\n\\'" "" (replace-regexp-in-string "\r" "" s))
                         s)))))))
      (when (and out (not (string-empty-p out)) (not (equal out my/tty-last-copied)))
        out))))

;; Install daemon-safe clipboard dispatchers that preserve GUI behavior in GUI frames
;; and engage TTY/OSC52 clipboard in terminal frames.
(let ((orig-cut interprogram-cut-function)
      (orig-paste interprogram-paste-function))
  (setq interprogram-cut-function
        (lambda (text)
          (if (my/gui-p)
              (when orig-cut (funcall orig-cut text))
            (my/tty-clipboard-copy text))))
  (setq interprogram-paste-function
        (lambda ()
          (if (my/gui-p)
              (when orig-paste (funcall orig-paste))
            (my/tty-clipboard-paste)))))

(defun my/setup-tty-frame (&optional frame)
  "Configure mouse and terminal capabilities when a TTY FRAME is created."
  (let ((target (or frame (selected-frame))))
    (unless (display-graphic-p target)
      (with-selected-frame target
        ;; Enable mouse clicking, wheel scrolling, and window resizing in terminal
        (unless (bound-and-true-p xterm-mouse-mode)
          (xterm-mouse-mode 1))
        ;; Advertise OSC 52 (`setSelection') on modern xterm-compatible terminals
        (when (boundp 'xterm-extra-capabilities)
          (add-to-list 'xterm-extra-capabilities 'setSelection))))))

(add-hook 'tty-setup-hook #'my/setup-tty-frame)
(add-hook 'after-make-frame-functions #'my/setup-tty-frame)
(unless (or noninteractive (my/gui-p))
  (add-hook 'emacs-startup-hook #'my/setup-tty-frame))

(provide 'init-platform)
;;; init-platform.el ends here
