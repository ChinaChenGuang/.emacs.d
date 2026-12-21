;;; init-misc.el --- Smart Editing, Cross-OS Dired, Terminal & Navigation -*- lexical-binding: t -*-
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;
;; Miscellaneous Tools & Smart Editing
;;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; 1. Which-key: Keybinding popup hints (Built-in on Emacs 30+)
(use-package which-key
  :ensure nil
  :hook (emacs-startup . which-key-mode)
  :init
  (setq which-key-idle-delay 0.3
        which-key-idle-secondary-delay 0.05
        which-key-add-column-padding 1))

;; 2. Recentf: Track recently visited files
(use-package recentf
  :ensure nil
  :hook (emacs-startup . recentf-mode)
  :init
  (setq recentf-max-menu-items 50
        recentf-max-saved-items 100
        ;; Never stat remote TRAMP/NFS paths during startup
        recentf-auto-cleanup 'never))

;; 3. Smartparens: Structural Auto-Pairing & Wrapping
(use-package smartparens
  :ensure nil
  :hook (prog-mode . smartparens-mode)
  :config
  (require 'smartparens-config)
  (setq sp-autowrap-region t)

  ;; SystemVerilog / Verilog Enhancements
  (let ((sv-modes '(verilog-mode verilog-ts-mode)))
    (sp-local-pair sv-modes "{" "}" :post-handlers '(("| " "SPC") ("|\\n[i]" "RET")))
    (sp-local-pair sv-modes "(" ")" :post-handlers '(("| " "SPC")))
    (sp-local-pair sv-modes "[" "]" :post-handlers '(("| " "SPC")))
    ;; Keyword pairs for wrapping & navigation only (no intrusive auto-insert)
    (dolist (pair '(("begin"      . "end")
                    ("class"      . "endclass")
                    ("module"     . "endmodule")
                    ("task"       . "endtask")
                    ("function"   . "endfunction")
                    ("covergroup" . "endgroup")
                    ("fork"       . "join")
                    ("generate"   . "endgenerate")))
      (sp-local-pair sv-modes (car pair) (cdr pair)
                     :when '(sp-in-code-p)
                     :actions '(navigate wrap))))

  :bind (:map smartparens-mode-map
              ("C-M-f" . sp-forward-sexp)
              ("C-M-b" . sp-backward-sexp)
              ("C-%"   . my/smart-jump-match)
              ("M-("   . sp-wrap-round)
              ("M-["   . nil) ;; Keep M-[ clear in terminal frames
              ("M-{"   . sp-wrap-curly)
              ("C-c b" . my/sp-wrap-with-begin-end)))

(defun my/sp-wrap-with-begin-end ()
  "Wrap active region with SystemVerilog `begin ... end' and re-indent."
  (interactive)
  (if (use-region-p)
      (let* ((beg (region-beginning))
             (end (region-end))
             (end-marker (copy-marker end t)))
        (save-excursion
          (goto-char end-marker)
          (unless (bolp) (insert "\n"))
          (insert "end")
          (let ((final-pos (point)))
            (goto-char beg)
            (insert "begin\n")
            (indent-region beg final-pos))))
    (message "No region selected to wrap.")))

(defun my/smart-jump-match ()
  "Jump between matching delimiters or Verilog block keywords."
  (interactive)
  (cond
   ((looking-at "\\s(") (sp-forward-sexp))
   ((looking-at "\\s)") (sp-backward-sexp))
   ((derived-mode-p 'verilog-mode)
    (let ((pt (point)))
      (verilog-forward-sexp)
      (when (= pt (point))
        (verilog-backward-sexp))))
   (t (sp-backward-up-sexp))))

;; 4. Avy: Instant on-screen jump
(use-package avy
  :ensure nil
  :bind (("M-j"   . avy-goto-char-timer)
         ("M-s j" . avy-goto-char)
         ("M-s w" . avy-goto-word-1)
         ("M-g l" . avy-goto-line))
  :config
  (setq avy-timeout-seconds 0.3
        avy-all-windows t))

;; 5. Native Window Numbering (`M-1' ~ `M-9', `M-0')
(defun my/select-window-by-number (n)
  "Select the N-th window in the current frame (1-indexed)."
  (interactive "nWindow number: ")
  (let* ((windows (window-list nil 'nomini))
         (target (nth (1- n) windows)))
    (if target
        (select-window target)
      (message "窗口 %d 不存在 (当前共 %d 个窗口)" n (length windows)))))

(dotimes (i 9)
  (let ((n (1+ i)))
    (global-set-key (kbd (format "M-%d" n))
                    (lambda ()
                      (interactive)
                      (my/select-window-by-number n)))))

(global-set-key (kbd "M-0")
                (lambda ()
                  (interactive)
                  (let* ((windows (window-list nil 'nomini))
                         (target (or (nth 9 windows) (car (last windows)))))
                    (when target (select-window target)))))

;; 6. Crux: Pragmatic editing helpers (no `C-c t' collision with Eat terminal)
(use-package crux
  :ensure nil
  :bind (("C-a"     . crux-move-beginning-of-line)
         ("C-c d"   . crux-duplicate-current-line-or-region)
         ("C-c M-d" . crux-duplicate-and-comment-current-line-or-region)
         ("C-c k"   . crux-kill-whole-line)
         ("C-c o"   . crux-smart-open-line-above)
         ("C-c O"   . crux-smart-open-line)
         ("C-c r"   . crux-rename-file-and-buffer)
         ("C-c N"   . crux-cleanup-buffer-or-region)
         ("C-c f"   . crux-recentf-find-file)
         ("C-c D"   . crux-delete-file-and-buffer)))

;; 7. Expand Region: Semantic incremental selection
(use-package expand-region
  :ensure nil
  :bind ("C-=" . er/expand-region))

;; 8. Dired: Cross-Platform Native File Manager (Linux / macOS / Windows + NFS Safe)
;;    - Linux: GNU `ls -alh --group-directories-first'
;;    - macOS: Uses Homebrew `gls' if available, else built-in `ls-lisp' (avoids BSD `ls' crash!)
;;    - Windows: Uses built-in `ls-lisp' with directories sorted first (fast NTFS listing)
(use-package dired
  :ensure nil
  :bind (("C-x C-j" . dired-jump)
         ("C-x j"   . dired-jump))
  :config
  (setq dired-dwim-target t
        dired-recursive-copies 'always
        dired-recursive-deletes 'top
        dired-kill-when-opening-new-dired-buffer t)
  (cond
   (my/is-windows
    (require 'ls-lisp)
    (setq ls-lisp-use-insert-directory-program nil
          ls-lisp-dirs-first t
          ls-lisp-ignore-case t
          ls-lisp-verbosity nil
          dired-listing-switches "-alh"))
   (my/is-mac
    (if-let* ((gls (executable-find "gls")))
        (setq insert-directory-program gls
              dired-listing-switches "-alh --group-directories-first")
      (require 'ls-lisp)
      (setq ls-lisp-use-insert-directory-program nil
            ls-lisp-dirs-first t
            dired-listing-switches "-alh")))
   (t
    (setq dired-listing-switches "-alh --group-directories-first")))
  (require 'dired-x))

;; 9. Multiple Cursors
(use-package multiple-cursors
  :ensure nil
  :bind (("C-S-c C-S-c"   . mc/edit-lines)
         ("C-c C-<"       . mc/mark-all-symbols-like-this)
         ("C-M-m"         . mc/mark-all-dwim)
         ("C->"           . mc/mark-next-symbol-like-this)
         ("C-<"           . mc/mark-previous-symbol-like-this)
         ("C-,"           . mc/mark-previous-symbol-like-this)
         ("C-S-<mouse-1>" . mc/add-cursor-on-click)))

;; 10. Symbol Overlay (Manual `M-i' only; zero background auto-yellowing)
(use-package symbol-overlay
  :ensure nil
  :bind (("M-i"   . symbol-overlay-put)
         ("M-n"   . symbol-overlay-jump-next)
         ("M-p"   . symbol-overlay-jump-prev)
         ("M-s n" . symbol-overlay-switch-forward)
         ("M-s p" . symbol-overlay-switch-backward))
  :config
  (setq symbol-overlay-idle-time 0))

;; 11. Vundo: Visual Undo Tree
(use-package vundo
  :ensure nil
  :bind ("C-x u" . vundo)
  :config
  (setq vundo-glyph-alist vundo-unicode-symbols
        vundo-window-side 'bottom))

;; 12. wgrep: Writable Grep Buffers (Deferred until grep/ripgrep export)
(use-package wgrep
  :ensure nil
  :defer t
  :config
  (setq wgrep-auto-save-buffer t
        wgrep-change-readonly-file t))

;; 13. Cross-Platform Integrated Terminal (`C-c t' / `C-c T')
;;     - Linux & macOS: Modern `eat' terminal emulator
;;     - Native Windows (`windows-nt'): Graceful fallback to built-in `eshell'
;;       (since POSIX PTY is unavailable on native Win32)
(defun my/terminal-here (&optional arg)
  "Open or create an integrated terminal in the current window.
Uses `eat' on Linux/macOS and `eshell' on native Windows."
  (interactive "P")
  (if (eq system-type 'windows-nt)
      (eshell (or arg (derived-mode-p 'eshell-mode)))
    (require 'eat)
    (if (or arg (derived-mode-p 'eat-mode))
        (eat nil t)
      (eat))))

(defun my/terminal-other-window (&optional arg)
  "Open or create an integrated terminal in another window."
  (interactive "P")
  (if (eq system-type 'windows-nt)
      (let ((buf (save-window-excursion
                   (eshell (or arg (derived-mode-p 'eshell-mode))))))
        (switch-to-buffer-other-window buf))
    (require 'eat)
    (if (or arg (derived-mode-p 'eat-mode))
        (eat-other-window nil t)
      (eat-other-window))))

(global-set-key (kbd "C-c t") #'my/terminal-here)
(global-set-key (kbd "C-c T") #'my/terminal-other-window)

(use-package eat
  :ensure nil
  :defer t
  :commands (eat eat-other-window)
  :bind (:map eat-semi-char-mode-map
              ("M-j" . avy-goto-char-timer)
              ("M-o" . ace-window))
  :config
  (setq eat-kill-buffer-on-exit t
        eat-term-name "xterm-256color"
        eat-enable-directory-tracking t
        eat-enable-shell-prompt-annotation t)
  (add-hook 'eat-mode-hook #'corfu-mode))

;; 14. diff-hl: Git Gutter Indicators (Deferred to first file/dired visit, Daemon-safe TTY/GUI)
(use-package diff-hl
  :ensure nil
  :defer t
  :init
  (defun my/activate-diff-hl-once ()
    "Lazily enable `global-diff-hl-mode' on first file or dired buffer."
    (remove-hook 'find-file-hook #'my/activate-diff-hl-once)
    (remove-hook 'dired-mode-hook #'my/activate-diff-hl-once)
    (unless (bound-and-true-p global-diff-hl-mode)
      (global-diff-hl-mode 1)))
  (add-hook 'find-file-hook #'my/activate-diff-hl-once)
  (add-hook 'dired-mode-hook #'my/activate-diff-hl-once)
  :hook ((dired-mode . diff-hl-dired-mode)
         (magit-post-refresh . diff-hl-magit-post-refresh))
  :config
  (defun my/sync-diff-hl-display (&optional frame)
    "Use margin indicators in terminal frames and fringe indicators in GUI frames."
    (when (fboundp 'diff-hl-margin-mode)
      (diff-hl-margin-mode (if (display-graphic-p (or frame (selected-frame))) -1 1))))
  (my/sync-diff-hl-display)
  (add-hook 'after-make-frame-functions #'my/sync-diff-hl-display)
  (add-hook 'window-selection-change-functions #'my/sync-diff-hl-display))

;; 15. Ace-window: Fast Window Switching
(use-package ace-window
  :ensure nil
  :bind (("M-o"   . ace-window)
         ("C-x o" . ace-window))
  :config
  (setq aw-keys '(?a ?s ?d ?f ?g ?h ?j ?k ?l)
        aw-scope 'frame))

;; 16. Helpful: Richer Elisp Documentation Buffers
(use-package helpful
  :ensure nil
  :bind (([remap describe-function] . helpful-callable)
         ([remap describe-command]  . helpful-command)
         ([remap describe-variable] . helpful-variable)
         ([remap describe-key]      . helpful-key)
         ([remap describe-symbol]   . helpful-symbol)
         ("C-c C-d" . helpful-at-point)))

;; 17. Dogears: Automatic Cursor Location History (`M-g L' for list, keeping `M-g l' for Avy line)
(use-package dogears
  :ensure nil
  :defer t
  :init
  (unless noninteractive
    (run-with-idle-timer 1.0 nil (lambda () (dogears-mode 1))))
  :bind (("M-g d" . dogears-go)
         ("M-g p" . dogears-prev)
         ("M-g n" . dogears-next)
         ("M-g L" . dogears-list))
  :config
  (setq dogears-limit 200
        dogears-idle 1))

;; 18. Iedit: Simultaneous Multi-Occurrence Refactoring
(use-package iedit
  :ensure nil
  :bind (("C-;"     . iedit-mode)
         ("C-x r ;" . iedit-rectangle-mode)))

;; 19. Line Transpose Utilities (`M-<up>' / `M-<down>')
(defun my/move-line-up ()
  "Move the current line up by one line."
  (interactive)
  (transpose-lines 1)
  (forward-line -2))

(defun my/move-line-down ()
  "Move the current line down by one line."
  (interactive)
  (forward-line 1)
  (transpose-lines 1)
  (forward-line -1))

(global-set-key (kbd "M-<up>")   #'my/move-line-up)
(global-set-key (kbd "M-<down>") #'my/move-line-down)

(setq scroll-step 1)

(provide 'init-misc)
;;; init-misc.el ends here
