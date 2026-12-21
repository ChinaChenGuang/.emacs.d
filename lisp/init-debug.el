;;; init-debug.el --- Cross-Platform Debug Adapter Protocol (Dape) -*- lexical-binding: t -*-

;; 1. Dape (Debug Adapter Protocol for Emacs — lightweight Eglot-style debugger)
(use-package dape
  :ensure nil
  :defer t
  :bind (("<f5>"    . dape-continue)
         ("<f9>"    . dape-breakpoint-toggle)
         ("<f10>"   . dape-next)
         ("<f11>"   . dape-step-in)
         ("<S-f11>" . dape-step-out)
         ("C-x t d" . dape)
         ("C-x t q" . dape-kill))
  :config
  (add-hook 'dape-on-start-functions #'dape-info-widgets-setup)

  (with-eval-after-load 'popper
    (add-to-list 'popper-reference-buffers "\\*dape-.*\\*"))

  ;; Cross-platform C / C++ / Rust native debug profile (GDB on Linux/Windows, LLDB fallback on macOS)
  (let ((use-lldb (and my/is-mac
                       (not (executable-find "gdb"))
                       (or (executable-find "lldb-dap")
                           (executable-find "lldb-vscode")))))
    (add-to-list 'dape-configs
                 `(native-debug
                   modes (c-mode c-ts-mode c++-mode c++-ts-mode rust-mode rust-ts-mode)
                   command ,(or use-lldb "gdb")
                   command-args ,(if use-lldb '() '("--interpreter=dap"))
                   :request "launch"
                   :program ,(if my/is-windows "a.exe" "a.out")))))

(provide 'init-debug)
;;; init-debug.el ends here
