;;; init-completion.el --- Modern Completion Stack (GUI & CLI Adapted) -*- lexical-binding: t -*-
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;
;; Completion System (Vertico + Orderless + Marginalia + Consult + Corfu/Cape)
;;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; 1. Vertico: Vertical interactive minibuffer completion
(use-package vertico
  :ensure nil
  :hook (emacs-startup . vertico-mode)
  :bind (:map vertico-map
              ("DEL"   . vertico-directory-delete-char)
              ("M-DEL" . vertico-directory-delete-word)
              ("M-q"   . vertico-quick-insert)
              ("C-q"   . vertico-quick-exit)))

;; 1.5 Vertico-Multiform: Context-adaptive completion layouts
(use-package vertico-multiform
  :ensure nil
  :after vertico
  :init
  (with-eval-after-load 'vertico
    (vertico-multiform-mode 1))
  :config
  (setq vertico-multiform-commands
        `((consult-line buffer)           ;; 搜索行时使用列表模式
          (consult-ripgrep buffer)        ;; 全局搜索时使用列表模式
          (consult-find grid)             ;; 找文件时使用网格模式
          ,@(when (locate-library "vertico-posframe")
              '((t posframe))))))         ;; 默认居中浮动窗口 (GUI 居中，终端 -nw 自动回退底部)

;; 1.6 Vertico-Posframe: 居中浮动命令面板 (GUI 居中弹窗，终端 -nw 自动回退到底部)
;; 注意：由 vertico-multiform 动态管理，不要全局调用 (vertico-posframe-mode 1)
(use-package vertico-posframe
  :ensure nil
  :if (locate-library "vertico-posframe")
  :after vertico-multiform
  :demand t
  :config
  (setq vertico-posframe-poshandler #'posframe-poshandler-frame-center
        vertico-posframe-border-width 2
        vertico-posframe-parameters
        '((left-fringe . 8)
          (right-fringe . 8))))

;; 2. Orderless: Space-separated multi-pattern fuzzy matching
(use-package orderless
  :ensure nil
  :init
  (setq completion-styles '(orderless basic)
        completion-category-defaults nil
        completion-category-overrides '((file (styles basic partial-completion)))))

;; 3. Marginalia: Rich minibuffer annotations
(use-package marginalia
  :ensure nil
  :hook (emacs-startup . marginalia-mode))

;; 4. Consult: Enhanced search, buffer switching, and navigation
(use-package consult
  :ensure nil
  :bind (("C-c h"   . consult-history)
         ("C-c m"   . consult-mode-command)
         ("C-c K"   . consult-kmacro)
         ;; C-x bindings
         ("C-x M-:" . consult-complex-command)
         ("C-x b"   . consult-buffer)
         ("C-x 4 b" . consult-buffer-other-window)
         ("C-x 5 b" . consult-buffer-other-frame)
         ("C-x p b" . consult-project-buffer)
         ;; Fast register access
         ("M-#"     . consult-register-load)
         ("M-'"     . consult-register-store)
         ("C-M-#"   . consult-register)
         ;; Yank-ring & help
         ("M-y"     . consult-yank-pop)
         ("<help> a" . consult-apropos)
         ;; M-g goto bindings
         ("M-g e"   . consult-compile-error)
         ("M-g g"   . consult-goto-line)
         ("M-g M-g" . consult-goto-line)
         ("M-g o"   . consult-outline)
         ("M-g m"   . consult-mark)
         ("M-g k"   . consult-global-mark)
         ("M-g i"   . consult-imenu)
         ("M-g I"   . consult-imenu-multi)
         ("M-g f"   . consult-flycheck)
         ;; M-s search bindings
         ("M-s d"   . consult-find)
         ("M-s D"   . consult-locate)
         ("M-s g"   . consult-grep)
         ("M-s G"   . consult-git-grep)
         ("M-s r"   . consult-ripgrep)
         ("M-s l"   . consult-line)
         ("M-s L"   . consult-line-multi)
         ("M-s m"   . consult-multi-occur)
         ("M-s k"   . consult-keep-lines)
         ("M-s u"   . consult-focus-lines)
         ("M-s e"   . consult-isearch-history))
  :init
  (setq xref-show-xrefs-function #'consult-xref
        xref-show-definitions-function #'consult-xref))

;; 5. Corfu: Fast In-Buffer Completion Popup
;;    - GUI & Emacs 31+ CLI (`tty-child-frames'): native floating popup in both GUI and `-nw'!
;;    - Older Emacs <31 CLI without `tty-child-frames': clean minibuffer fallback via Consult.
(use-package corfu
  :ensure nil
  :hook (emacs-startup . my/corfu-startup-setup)
  :init
  (setq corfu-auto t
        corfu-auto-prefix 2
        corfu-auto-delay 0.1
        corfu-quit-at-boundary 'separator
        corfu-echo-documentation t)
  (defun my/corfu-startup-setup ()
    "Enable `global-corfu-mode' when child frames are supported, else Consult fallback."
    (if (or (my/gui-p) (my/tty-child-frame-p) (daemonp))
        (global-corfu-mode 1)
      (setq completion-in-region-function #'consult-completion-in-region)))
  :bind (:map corfu-map
              ("TAB"       . corfu-next)
              ([tab]       . corfu-next)
              ("S-TAB"     . corfu-previous)
              ([backtab]   . corfu-previous)))

;; 5.5 Cape: Lightweight current-buffer dabbrev completion backend
(use-package cape
  :ensure nil
  :defer t
  :init
  (setq-default completion-at-point-functions (list #'cape-dabbrev))
  (setq dabbrev-check-all-buffers nil
        dabbrev-check-other-buffers nil))

;; 6. Embark: Contextual actions at point (`C-.')
(use-package embark
  :ensure nil
  :bind (("C-."   . embark-act)
         ("M-."   . embark-dwim)
         ("C-h B" . embark-bindings))
  :init
  (setq prefix-help-command #'embark-prefix-help-command)
  :config
  (add-to-list 'display-buffer-alist
               '("\\`\\*Embark Collect \\(Live\\|Completions\\)\\*"
                 nil
                 (window-parameters (mode-line-format . none)))))

(use-package embark-consult
  :ensure nil
  :after (embark consult)
  :hook (embark-collect-mode . consult-preview-at-point-mode))

(provide 'init-completion)
;;; init-completion.el ends here
