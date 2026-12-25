;;; -*- lexical-binding: t -*-
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;
;; Org Mode Configuration - 2026 Advanced Professional Setup
;;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(use-package org
  :ensure nil
  :hook ((org-mode . org-indent-mode)
         (org-mode . visual-line-mode))
  :bind (("C-c a"   . org-agenda)
         ("C-c c"   . org-capture)
         ("C-c n L" . org-store-link)
         ("C-c n S" . my/org-sync-gdrive)
         ("C-c n f" . org-roam-node-find)
         ("C-c n i" . org-roam-node-insert)
         ("C-c n l" . org-roam-buffer-toggle))
  :config
  ;; 让跳转更顺滑：如果是链接则跳转，如果是目录则折叠
  (setq org-return-follows-link t)
  ;; --- 1. Core Directory ---
  (setq org-directory "~/org"
        org-roam-directory (expand-file-name "roam" org-directory)
        org-default-notes-file (expand-file-name "inbox.org" org-directory))
  
  ;; Ensure directories exist
  (make-directory org-directory t)
  (make-directory org-roam-directory t)

  ;; --- 2. Advanced Task Workflow ---
  (setq org-todo-keywords
        '((sequence "TODO(t)" "PROG(p!)" "WAIT(w@/!)" "|" "DONE(d!)" "CANC(c@)")))

  (setq org-todo-keyword-faces
        '(("TODO" . (:foreground "#5E81AC" :weight bold))
          ("PROG" . (:foreground "#81A1C1" :weight bold))
          ("WAIT" . (:foreground "#EBCB8B" :weight bold))
          ("DONE" . (:foreground "#A3BE8C" :weight bold))
          ("CANC" . (:foreground "#4C566A" :weight bold))))

  ;; Logbook settings
  (setq org-log-done 'time
        org-log-into-drawer t
        org-log-redeadline 'note
        org-log-reschedule 'note)

  ;; --- 3. UI & Aesthetics (Modernized) ---
  (setq org-ellipsis " ▾"
        org-hide-emphasis-markers t
        org-pretty-entities t
        org-hide-leading-stars t
        org-image-actual-width nil
        org-startup-indented t
        org-adapt-indentation t
        org-use-sub-superscripts '{})

  ;; --- 3.2 Code Blocks & Org Babel (技术文档核心) ---
  (setq org-src-fontify-natively t
        org-src-tab-acts-natively t
        org-src-preserve-indentation nil
        org-edit-src-content-indentation 0
        org-confirm-babel-evaluate
        (lambda (lang _body)
          (not (member lang '("mermaid" "dot")))))

  (require 'org-tempo)
  (dolist (tpl '(("sh" . "src shell")
                 ("py" . "src python")
                 ("el" . "src emacs-lisp")
                 ("cc" . "src C++")
                 ("sv" . "src systemverilog")
                 ("mm" . "src mermaid :file images/diagram.svg")))
    (add-to-list 'org-structure-template-alist tpl))

  (org-babel-do-load-languages
   'org-babel-load-languages
   '((emacs-lisp . t)
     (shell . t)
     (python . t)
     (C . t)
     (dot . t)))
  (add-hook 'org-babel-after-execute-hook #'org-redisplay-inline-images)

  ;; LaTeX 公式预览清晰度缩放
  (plist-put org-format-latex-options :scale 1.5)

;; --- 3.5 Org-Appear: 智能显示/隐藏标记 ---
(use-package org-appear
  :ensure nil
  :hook (org-mode . org-appear-mode)
  :config
  (setq org-appear-autoemphasis t   ;; 自动显示加粗/斜体标记
        org-appear-autolinks t     ;; 自动显示链接源码
        org-appear-autosubmarkers t)) ;; 自动显示下标标记

;; --- 4. Capture Templates (Workflow Oriented) ---
  (setq org-capture-templates
        `(("t" "Todo [待办]" entry (file+headline "inbox.org" "Tasks")
           "* TODO %?\n  SCHEDULED: %t\n  :PROPERTIES:\n  :CREATED: %U\n  :END:\n  %a" :empty-lines 1)
          ("n" "Note [随手记]" entry (file+headline "inbox.org" "Notes")
           "* %?\n  :PROPERTIES:\n  :CREATED: %U\n  :END:\n  %i%a" :empty-lines 1)
          ("j" "Journal [日志]" entry (file+olp+datetree "journal.org")
           "* %U %?\n%i" :empty-lines 1))))

;; --- 4.5 SystemVerilog / Verilog / C / C++ 代码块高亮映射 ---
(with-eval-after-load 'org-src
  (let ((sv-mode (if (and (fboundp 'treesit-ready-p)
                          (fboundp 'verilog-ts-mode)
                          (treesit-ready-p 'systemverilog t))
                     'verilog-ts
                   'verilog)))
    (dolist (lang '("systemverilog" "SystemVerilog" "sv" "SV" "svh" "verilog" "Verilog"))
      (setf (alist-get lang org-src-lang-modes nil nil #'equal) sv-mode)))
  (dolist (pair '(("c" . c)
                  ("C" . c)
                  ("cpp" . c++)
                  ("CPP" . c++)
                  ("c++" . c++)
                  ("C++" . c++)))
    (setf (alist-get (car pair) org-src-lang-modes nil nil #'equal) (cdr pair))))

;; --- 5. Org-Modern (Refined UI) ---
(use-package org-modern
  :ensure nil
  :hook ((org-mode . org-modern-mode)
         (org-agenda-finalize . org-modern-agenda))
  :config
  (setq org-modern-star '("◉" "○" "◈" "◇" "✳" "◆")
        org-modern-list '((43 . "➤") (45 . "–") (42 . "•"))
        org-modern-checkbox '((?X . "☑") (?  . "☐") (?- . "❍"))
        org-modern-table nil))

;; --- 5.5 Org-Modern-Indent (修复 org-indent-mode 下代码块缩进引导线) ---
(use-package org-modern-indent
  :ensure nil
  :if (locate-library "org-modern-indent")
  :commands org-modern-indent-mode
  :init
  (add-hook 'org-mode-hook #'org-modern-indent-mode 90))

;; --- 6. Org-Roam (The Second Brain) ---
(use-package org-roam
  :ensure nil
  :defer t
  :commands (org-roam-node-find org-roam-node-insert org-roam-buffer-toggle org-roam-db-autosync-mode)
  :init
  ;; 延迟在 Emacs 空闲 3 秒后，或者在用户调用命令时，再启动后台数据库同步，彻底消除启动卡顿
  (setq org-roam-completion-everywhere t)
  (run-with-idle-timer 3 nil
    (lambda ()
      (let ((roam-dir (expand-file-name "roam" (or (bound-and-true-p org-directory) "~/org"))))
        (when (file-directory-p roam-dir)
          (require 'org-roam)
          (unless (bound-and-true-p org-roam-db-autosync-mode)
            (org-roam-db-autosync-mode 1))))))
  :config
  (let ((roam-dir (expand-file-name "roam" (or (bound-and-true-p org-directory) "~/org"))))
    (make-directory roam-dir t)
    (setq org-roam-directory (file-truename roam-dir)))
  (unless (bound-and-true-p org-roam-db-autosync-mode)
    (org-roam-db-autosync-mode 1))
  
  ;; 让搜索界面显示标签 (Tags)
  (setq org-roam-node-display-template
        (concat "${title:*} " (propertize "${tags:30}" 'face 'org-tag)))

  ;; Templates for different types of notes
  (setq org-roam-capture-templates
        '(("d" "default" plain "%?"
           :target (file+head "%<%Y%m%d>-${slug}.org" "#+title: ${title}\n#+filetags: \n\n")
           :unnarrowed t)
          ("p" "project" plain "* Goals\n\n%?\n\n* Tasks\n\n"
           :target (file+head "projects/%<%Y%m%d>-${slug}.org" "#+title: ${title}\n#+filetags: :Project:\n\n")
           :unnarrowed t))))

;; --- 7. Super Agenda (Task Management Master) ---
(use-package org-super-agenda
  :ensure nil
  :hook (org-agenda-mode . org-super-agenda-mode)
  :config
  (setq org-super-agenda-groups
        '((:name "🔥 High Priority" :priority "A")
          (:name "📅 Due Today" :deadline today)
          (:name "⏰ Overdue" :deadline past)
          (:name "🏗 In Progress" :todo "PROG")
          (:name "⏳ Waiting" :todo "WAIT")
          (:name "📌 Projects" :tag "Project")
          (:name "📂 Work" :category "Work")
          (:name "🏠 Personal" :category "Personal")
          (:discard (:everything t)))))

;; --- 8. Consult & QL Integration ---
(use-package consult-org-roam
  :ensure nil
  :after org-roam
  :commands (consult-org-roam-search consult-org-roam-backlinks)
  :init
  (with-eval-after-load 'org-roam
    (consult-org-roam-mode 1))
  :bind (("C-c n s" . consult-org-roam-search)
         ("C-c n b" . consult-org-roam-backlinks)))

(use-package org-ql
  :ensure nil
  :defer t)

;; --- 9. Extra UI Helpers ---
(use-package visual-fill-column
  :ensure nil
  :hook (org-mode . visual-fill-column-mode)
  :config
  (setq visual-fill-column-center-text t
        visual-fill-column-width 110))

(use-package valign
  :ensure nil
  :defer t
  :init
  ;; Pixel-aligned Org tables require graphical font metrics; skip in CLI (`-nw')
  (add-hook 'org-mode-hook
            (lambda ()
              (when (display-graphic-p)
                (valign-mode 1)))))

;; --- 10. Org-Download: 截图与剪贴板贴图 (相对路径 ./images/) ---
(use-package org-download
  :ensure nil
  :if (locate-library "org-download")
  :after org
  :hook (dired-mode . org-download-enable)
  :bind (:map org-mode-map
              ("C-c n y" . org-download-clipboard)
              ("C-c n p" . org-download-screenshot))
  :config
  (setq-default org-download-method 'directory
                org-download-image-dir "images"
                org-download-heading-lvl nil
                org-download-timestamp "%Y%m%d-%H%M%S_"
                org-download-image-org-width 700)
  (cond
   ((and (bound-and-true-p my/is-mac) (executable-find "screencapture"))
    (setq org-download-screenshot-method "screencapture -i %s"))
   ((executable-find "maim")
    (setq org-download-screenshot-method "maim -s %s"))))

;; --- 11. Ob-Mermaid: 文档内绘制 Mermaid 架构图/时序图 ---
(use-package ob-mermaid
  :ensure nil
  :if (locate-library "ob-mermaid")
  :after org
  :config
  (when-let* ((mmdc (executable-find "mmdc")))
    (setq ob-mermaid-cli-path mmdc))
  (add-to-list 'org-babel-load-languages '(mermaid . t))
  (org-babel-do-load-languages 'org-babel-load-languages org-babel-load-languages))

;; --- 12. TOC-Org: 保存时自动维护带 :TOC: 标签的目录 ---
(use-package toc-org
  :ensure nil
  :if (locate-library "toc-org")
  :hook (org-mode . toc-org-mode))

;; --- 13. LaTeX 公式增强: Org-Fragtog 自动预览 + CDLaTeX 快速输入 ---
(use-package org-fragtog
  :ensure nil
  :if (locate-library "org-fragtog")
  :hook (org-mode . org-fragtog-mode))

(use-package cdlatex
  :ensure nil
  :if (locate-library "cdlatex")
  :hook (org-mode . turn-on-org-cdlatex))

;; --- 14. 文档导出增强 (代码高亮 HTML / GitHub Markdown / Pandoc) ---
(use-package htmlize
  :ensure nil
  :if (locate-library "htmlize")
  :defer t)

(use-package ox-gfm
  :ensure nil
  :if (locate-library "ox-gfm")
  :after ox)

(use-package ox-pandoc
  :ensure nil
  :if (locate-library "ox-pandoc")
  :after ox
  :init
  (setq org-pandoc-check-version nil))

;; --- 15. Denote: 轻量纯文件命名式技术笔记 (无数据库，极适合网盘同步) ---
(use-package denote
  :ensure nil
  :if (locate-library "denote")
  :commands (denote denote-template denote-open-or-create denote-link denote-rename-file)
  :bind (("C-c n d" . denote))
  :config
  (setq denote-directory (expand-file-name "denote" (or (bound-and-true-p org-directory) "~/org"))
        denote-known-keywords '("tech" "emacs" "rtl" "uvm" "linux" "note")
        denote-infer-keywords t
        denote-sort-keywords t
        denote-file-type 'org
        denote-prompts '(title keywords template)
        denote-templates
        `((concept . ,(concat "* 一句话结论\n\n\n"
                              "* 为什么需要它（背景与痛点）\n\n\n"
                              "* 核心对比 / 关键参数\n"
                              "| 维度 | 方案 A | 方案 B |\n"
                              "|------+--------+--------|\n"
                              "|      |        |        |\n\n"
                              "* 权衡与取舍（适用边界）\n"
                              "- 收益：\n"
                              "- 代价：\n\n"
                              "* 待确认问题\n"
                              "- [ ] \n"))
          (source  . ,(concat "* 一句话结论\n\n\n"
                              "* 触发路径 / 调用链\n"
                              "#+begin_src mermaid :file images/flow.svg\n"
                              "flowchart LR\n"
                              "  A[入口] --> B[核心处理] --> C[结果]\n"
                              "#+end_src\n\n"
                              "* 关键源码与设计意图\n"
                              "#+begin_src systemverilog\n\n"
                              "#+end_src\n"
                              "- 为什么这样设计：\n\n"
                              "* 验证 / 使用注意点\n"
                              "- \n\n"
                              "* 待确认问题\n"
                              "- [ ] \n"))
          (debug   . ,(concat "* 现象与报错\n\n\n"
                              "* 根因定位\n"
                              "- 排查过程：\n"
                              "- 根本原因：\n\n"
                              "* 解决方案\n\n\n"
                              "* 复盘与防再犯\n"
                              "- 下次先查什么：\n"))
          (plain   . "")))
  (make-directory denote-directory t)
  (denote-rename-buffer-mode 1))

(use-package consult-denote
  :ensure nil
  :if (locate-library "consult-denote")
  :commands (consult-denote-find consult-denote-grep)
  :bind (("C-c n D" . consult-denote-find))
  :config
  (consult-denote-mode 1))

;; --- 16. Rclone Google Drive 单向备份触发器 (C-c n S) ---
(defun my/org-sync-gdrive ()
  "Asynchronously run one-way backup of ~/org to gdrive:org via rclone."
  (interactive)
  (let ((script (expand-file-name "~/.local/bin/org-sync-gdrive.sh")))
    (if (not (file-executable-p script))
        (user-error "同步脚本不存在或不可执行: %s" script)
      (message "☁️ 正在后台备份 ~/org → gdrive:org ...")
      (make-process
       :name "org-sync-gdrive"
       :buffer "*org-sync-gdrive*"
       :command (list script)
       :sentinel
       (lambda (proc _event)
         (when (eq (process-status proc) 'exit)
           (if (= (process-exit-status proc) 0)
               (message "✅ ~/org 已单向备份到 gdrive:org")
             (message "❌ ~/org 备份失败 (退出码 %d)，请查看 *org-sync-gdrive* buffer"
                      (process-exit-status proc)))))))))

(provide 'init-org)

;;; init-org.el ends here
