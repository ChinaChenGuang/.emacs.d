;;; init-dev.el --- Basic Development Tools -*- lexical-binding: t -*-

;; 1. Magit: 基础 Git 客户端
(use-package magit
  :bind ("C-x g" . magit-status)
  :config
  ;; 集成 Magit-todos: 在 Git 状态界面直接显示代码里的 TODO
  (use-package magit-todos
    :ensure nil
    :init
    (magit-todos-mode 1)))

;; 2. Yasnippet: 代码模板 (编程模式按需加载)
(use-package yasnippet
  :ensure nil
  :hook (prog-mode . yas-minor-mode)
  :config
  (use-package yasnippet-snippets :ensure nil)
  (setq yas-wrap-around-region t))

;; 3. 基础语法检查 (默认按需局部启用 `M-x flycheck-mode'，不在启动时抢跑加载)
(use-package flycheck
  :ensure nil
  :defer t
  :commands (flycheck-mode global-flycheck-mode flycheck-list-errors)
  :config
  ;; 禁用 flycheck 中的 org-lint 检查器，避免报错和兼容性问题
  (setq-default flycheck-disabled-checkers
                (append flycheck-disabled-checkers '(org-lint))))

;; 4. Apheleia: 异步自动格式化 (延迟至启动完成后挂载，消除冷启动阻塞)
(use-package apheleia
  :ensure nil
  :hook (emacs-startup . apheleia-global-mode))

;; 5. Sidebar & Code Map: 全局函数/标题侧边栏
(use-package imenu-list
  :ensure nil
  :bind (("C-c i" . imenu-list-smart-toggle)
         :map imenu-list-major-mode-map
         ("f" . imenu-list-goto-entry)) ; 'f' 键跳转并自动收起侧边栏
  :config
  (setq imenu-list-size 30
        imenu-list-position 'left
        imenu-list-auto-resize t       ; 自动根据内容微调宽度
        imenu-list-focus-after-activation t))

;; 6. Eglot: 原生现代化语言服务器客户端 (Emacs 29+ 官方标配)
;; 极简高效、零外部侵入，与 Corfu 补全、Consult 导航和 Xref 完美融合
(use-package eglot
  :ensure nil
  :defer t
  :bind (:map eglot-mode-map
              ("C-c l r" . eglot-rename)
              ("C-c l a" . eglot-code-actions)
              ("C-c l f" . eglot-format))
  :config
  ;; 关闭庞大的事件历史日志，换取超大工程下的极致性能
  (setq eglot-events-buffer-size 0)
  ;; 非阻塞异步连接，避免后台卡死输入
  (setq eglot-sync-connect nil)
  ;; 配合 Eldoc 单行或紧凑展示悬停文档
  (setq eldoc-echo-area-use-multiline-p 3))

;; 7. Treesit-fold: 基于 Tree-sitter AST 的现代代码折叠（含 HideShow 离线兜底）
(defun my/treesit-fold-gui-indicators ()
  "仅在图形界面 (GUI) 中启用侧边栏折叠指示器，保持终端模式轻量稳定。"
  (when (and (bound-and-true-p treesit-fold-mode)
             (display-graphic-p)
             (fboundp 'treesit-fold-indicators-mode))
    (treesit-fold-indicators-mode 1)))

(defun my/treesit-fold-range-eol-to-end (node offset)
  "从 NODE 首行行尾折叠到 NODE 末尾。"
  (when-let* ((beg (treesit-fold--eol (treesit-node-start node)))
              (end (treesit-node-end node)))
    (when (< beg end)
      (treesit-fold--cons-add (cons beg end) offset))))

(defun my/treesit-fold-range-eol-to-bol (node offset)
  "从 NODE 首行行尾折叠到 NODE 末行行首（保留闭合关键字可见）。"
  (when-let* ((beg (treesit-fold--eol (treesit-node-start node)))
              (end (treesit-fold--bol (treesit-node-end node))))
    (when treesit-fold-on-next-line
      (setq end (treesit-fold--last-eol end)))
    (when (< beg end)
      (treesit-fold--cons-add (cons beg end) offset))))

(defun my/treesit-fold-range-after-colon (node offset)
  "从 NODE 头部冒号后折叠到 NODE 末尾。"
  (when-let* ((beg (or (when-let* ((colon (car (treesit-fold-find-children node ":"))))
                         (treesit-node-end colon))
                       (treesit-fold--eol (treesit-node-start node))))
              (end (treesit-node-end node)))
    (when (< beg end)
      (treesit-fold--cons-add (cons beg end) offset))))

(defun my/treesit-fold-range-sv-decl (node offset)
  "计算 SystemVerilog 声明块 (module/class/function/task/package 等) 的折叠范围。"
  (when-let* ((first-child (treesit-node-child node 0))
              (beg (cond
                    ((string-match-p
                      "\\`\\(module\\|interface\\|program\\)_\\(non\\)?ansi_header\\'"
                      (or (treesit-node-type first-child) ""))
                     (treesit-node-end first-child))
                    ((when-let* ((body (or (car (treesit-fold-find-children node "function_body_declaration"))
                                           (car (treesit-fold-find-children node "task_body_declaration"))))
                                 (semi (car (treesit-fold-find-children body ";"))))
                       (treesit-node-end semi)))
                    ((when-let* ((semi (car (treesit-fold-find-children node ";"))))
                       (treesit-node-end semi)))
                    (t (treesit-fold--eol (treesit-node-start node)))))
              (end (treesit-fold--bol (treesit-node-end node))))
    (when treesit-fold-on-next-line
      (setq end (treesit-fold--last-eol end)))
    (when (< beg end)
      (treesit-fold--cons-add (cons beg end) offset))))

(defun my/treesit-fold-range-sv-block (node offset)
  "计算 SystemVerilog 语句块 (always/initial/begin..end/fork..join/case/generate) 的折叠范围。"
  (when-let* ((beg (or (when (string= (treesit-node-type node) "case_statement")
                         (when-let* ((rparen (car (treesit-fold-find-children node ")"))))
                           (treesit-node-end rparen)))
                       (treesit-fold--eol (treesit-node-start node))))
              (end (treesit-fold--bol (treesit-node-end node))))
    (when treesit-fold-on-next-line
      (setq end (treesit-fold--last-eol end)))
    (when (< beg end)
      (treesit-fold--cons-add (cons beg end) offset))))

(defun my/treesit-fold-sv-setup ()
  "为 `verilog-ts-mode' 配置匹配 `tree-sitter-systemverilog' 语法树的折叠规则。"
  (let ((sv-rules
         `((module_declaration                . my/treesit-fold-range-sv-decl)
           (interface_declaration             . my/treesit-fold-range-sv-decl)
           (program_declaration               . my/treesit-fold-range-sv-decl)
           (package_declaration               . my/treesit-fold-range-sv-decl)
           (class_declaration                 . my/treesit-fold-range-sv-decl)
           (function_declaration              . my/treesit-fold-range-sv-decl)
           (task_declaration                  . my/treesit-fold-range-sv-decl)
           (class_constructor_declaration     . my/treesit-fold-range-sv-decl)
           (covergroup_declaration            . my/treesit-fold-range-sv-decl)
           (property_declaration              . my/treesit-fold-range-sv-decl)
           (sequence_declaration              . my/treesit-fold-range-sv-decl)
           (always_construct                  . my/treesit-fold-range-sv-block)
           (initial_construct                 . my/treesit-fold-range-sv-block)
           (final_construct                   . my/treesit-fold-range-sv-block)
           (generate_region                   . my/treesit-fold-range-sv-block)
           (generate_block                    . my/treesit-fold-range-sv-block)
           (seq_block                         . my/treesit-fold-range-sv-block)
           (par_block                         . my/treesit-fold-range-sv-block)
           (case_statement                    . my/treesit-fold-range-sv-block)
           (constraint_block                  . ,(lambda (node offset)
                                                   (treesit-fold-range-markers node offset "{" "}")))
           (parameter_port_list               . ,(lambda (node offset)
                                                   (treesit-fold-range-markers node offset "(" ")")))
           (list_of_port_declarations         . ,(lambda (node offset)
                                                   (treesit-fold-range-markers node offset "(" ")")))
           (list_of_ports                     . ,(lambda (node offset)
                                                   (treesit-fold-range-markers node offset "(" ")")))
           (list_of_parameter_value_assignments . ,(lambda (node offset)
                                                     (treesit-fold-range-markers node offset "(" ")")))
           (tf_port_list                      . treesit-fold-range-verilog-list)
           (list_of_port_connections          . treesit-fold-range-verilog-list)
           (list_of_checker_port_connections  . treesit-fold-range-verilog-list)
           (data_type                         . ,(lambda (node offset)
                                                   (treesit-fold-range-markers node offset "{" "}")))
           (block_comment                     . treesit-fold-range-block-comment)
           (one_line_comment                  . ,(lambda (node offset)
                                                   (treesit-fold-range-line-comment node offset "//"))))))
    (setf (alist-get 'verilog-ts-mode treesit-fold-range-alist) sv-rules)))

(defun my/treesit-fold-merge-rules (mode new-rules)
  "向 MODE 的 `treesit-fold-range-alist' 增量补充 NEW-RULES（不覆盖已有规则）。"
  (let ((existing (alist-get mode treesit-fold-range-alist)))
    (dolist (rule new-rules)
      (unless (assq (car rule) existing)
        (push rule existing)))
    (setf (alist-get mode treesit-fold-range-alist) existing)))

(defun my/treesit-fold-extra-setup ()
  "补充 TOML / Bash / YAML / Python 等现代 ts-mode 缺失的常用 AST 折叠节点。"
  (my/treesit-fold-merge-rules
   'toml-ts-mode
   '((table_array_element . my/treesit-fold-range-eol-to-end)))
  (my/treesit-fold-merge-rules
   'bash-ts-mode
   '((if_statement     . my/treesit-fold-range-eol-to-bol)
     (case_statement   . my/treesit-fold-range-eol-to-bol)
     (heredoc_redirect . my/treesit-fold-range-eol-to-bol)))
  (my/treesit-fold-merge-rules
   'yaml-ts-mode
   '((block_sequence_item . my/treesit-fold-range-eol-to-end)
     (flow_mapping        . treesit-fold-range-seq)
     (flow_sequence       . treesit-fold-range-seq)))
  (my/treesit-fold-merge-rules
   'python-ts-mode
   '((if_statement    . my/treesit-fold-range-after-colon)
     (for_statement   . my/treesit-fold-range-after-colon)
     (while_statement . my/treesit-fold-range-after-colon)
     (try_statement   . my/treesit-fold-range-after-colon)
     (with_statement  . my/treesit-fold-range-after-colon)
     (match_statement . my/treesit-fold-range-after-colon))))

(use-package treesit-fold
  :ensure nil
  :if (and (fboundp 'treesit-available-p)
           (treesit-available-p)
           (locate-library "treesit-fold"))
  :defer t
  :init
  ;; 首次打开文件或空闲 1 秒后再激活全局 AST 折叠，零冷启动开销
  (defun my/activate-treesit-fold-once ()
    "Lazily enable `global-treesit-fold-mode' on first file buffer or idle."
    (remove-hook 'find-file-hook #'my/activate-treesit-fold-once)
    (unless (bound-and-true-p global-treesit-fold-mode)
      (global-treesit-fold-mode 1)))
  (add-hook 'find-file-hook #'my/activate-treesit-fold-once)
  (unless noninteractive
    (run-with-idle-timer 1.0 nil #'my/activate-treesit-fold-once))
  :hook (treesit-fold-mode . my/treesit-fold-gui-indicators)
  :config
  (setq treesit-fold-summary-show t
        treesit-fold-line-count-show t
        treesit-fold-line-count-format " ... %d lines ... ")
  (my/treesit-fold-sv-setup)
  (my/treesit-fold-extra-setup))

;; 统一折叠入口 (C-c z ...)：优先 Tree-sitter AST 折叠，非 TS/无库环境自动回退内置 HideShow
(defun my/fold--ensure-hs ()
  "在非 Tree-sitter 缓冲区按需启用内置 `hs-minor-mode' 作为折叠兜底。"
  (require 'hideshow)
  (unless (bound-and-true-p hs-minor-mode)
    (hs-minor-mode 1)))

(defun my/fold--dispatch (ts-fn hs-fn)
  "优先调用 Tree-sitter 折叠命令 TS-FN，否则回退内置 HideShow 命令 HS-FN。"
  (if (and (bound-and-true-p treesit-fold-mode)
           (fboundp ts-fn))
      (call-interactively ts-fn)
    (my/fold--ensure-hs)
    (call-interactively hs-fn)))

(defun my/fold--treesit-overlay-for-range (range)
  "查找与 RANGE 完全匹配的 `treesit-fold' 折叠 overlay。"
  (when range
    (cl-find-if
     (lambda (ov)
       (and (eq (overlay-get ov 'invisible) 'treesit-fold)
            (= (overlay-start ov) (car range))
            (= (overlay-end ov) (cdr range))))
     (overlays-in (car range) (cdr range)))))

(defun my/fold--sv-ifdef-target-range (&optional pos)
  "在 `verilog-ts-mode' 中返回应优先折叠的 `ifdef 分支范围，否则返回 nil。"
  (when (and (derived-mode-p 'verilog-ts-mode)
             (bound-and-true-p treesit-fold-mode)
             (fboundp 'my/verilog-ts--ifdef-fold-range-at))
    (let ((pt (or pos (point))))
      (when-let* ((range (my/verilog-ts--ifdef-fold-range-at pt)))
        (let ((header-bol (save-excursion
                            (goto-char (car range))
                            (line-beginning-position)))
              (pt-bol (save-excursion
                        (goto-char pt)
                        (line-beginning-position))))
          (if (= pt-bol header-bol)
              range
            (let ((node (and (fboundp 'treesit-fold--foldable-node-at-pos)
                             (treesit-fold--foldable-node-at-pos pt))))
              (unless (and node
                           (>= (treesit-node-start node) header-bol)
                           (<= (treesit-node-end node) (1+ (cdr range))))
                range))))))))

(defun my/fold-toggle ()
  "切换当前代码块的折叠状态。"
  (interactive)
  (if-let* ((range (my/fold--sv-ifdef-target-range)))
      (progn
        (if-let* ((ov (my/fold--treesit-overlay-for-range range)))
            (delete-overlay ov)
          (treesit-fold--create-overlay range))
        (run-hooks 'treesit-fold-on-fold-hook))
    (my/fold--dispatch #'treesit-fold-toggle #'hs-toggle-hiding)))

(defun my/fold-close ()
  "折叠当前代码块。"
  (interactive)
  (if-let* ((range (my/fold--sv-ifdef-target-range)))
      (progn
        (when-let* ((ov (my/fold--treesit-overlay-for-range range)))
          (delete-overlay ov))
        (treesit-fold--create-overlay range)
        (run-hooks 'treesit-fold-on-fold-hook))
    (my/fold--dispatch #'treesit-fold-close #'hs-hide-block)))

(defun my/fold-open ()
  "展开当前代码块。"
  (interactive)
  (if-let* ((range (my/fold--sv-ifdef-target-range))
            (ov (my/fold--treesit-overlay-for-range range)))
      (progn
        (delete-overlay ov)
        (run-hooks 'treesit-fold-on-fold-hook))
    (my/fold--dispatch #'treesit-fold-open #'hs-show-block)))

(defun my/fold-open-recursively ()
  "递归展开当前代码块。"
  (interactive)
  (if-let* ((range (my/fold--sv-ifdef-target-range)))
      (let ((ovs (cl-remove-if-not
                  (lambda (ov) (eq (overlay-get ov 'invisible) 'treesit-fold))
                  (overlays-in (car range) (1+ (cdr range))))))
        (when ovs
          (mapc #'delete-overlay ovs)
          (run-hooks 'treesit-fold-on-fold-hook)))
    (my/fold--dispatch #'treesit-fold-open-recursively #'hs-show-block)))

(defun my/fold-close-all ()
  "折叠当前缓冲区全部代码块。"
  (interactive)
  (my/fold--dispatch #'treesit-fold-close-all #'hs-hide-all)
  (when (and (derived-mode-p 'verilog-ts-mode)
             (bound-and-true-p treesit-fold-mode)
             (fboundp 'my/verilog-ts--ifdef-all-fold-ranges))
    (let ((ranges (my/verilog-ts--ifdef-all-fold-ranges)))
      (dolist (range ranges)
        (unless (my/fold--treesit-overlay-for-range range)
          (treesit-fold--create-overlay range)))
      (when ranges
        (run-hooks 'treesit-fold-on-fold-hook)))))

(defun my/fold-open-all ()
  "展开当前缓冲区全部代码块。"
  (interactive)
  (my/fold--dispatch #'treesit-fold-open-all #'hs-show-all))

(global-set-key (kbd "C-c z z")   #'my/fold-toggle)
(global-set-key (kbd "C-c z TAB") #'my/fold-toggle)
(global-set-key (kbd "C-c z c")   #'my/fold-close)
(global-set-key (kbd "C-c z o")   #'my/fold-open)
(global-set-key (kbd "C-c z O")   #'my/fold-open-recursively)
(global-set-key (kbd "C-c z a")   #'my/fold-close-all)
(global-set-key (kbd "C-c z A")   #'my/fold-open-all)

(with-eval-after-load 'which-key
  (which-key-add-key-based-replacements "C-c z" "Code Fold"))

(provide 'init-dev)
;;; init-dev.el ends here
