;;; -*- lexical-binding: t -*-
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;
;; Verilog & SystemVerilog Configuration
;;
;; - 优先使用 verilog-ts-mode（Tree-sitter AST：语法高亮 + 结构化缩进）
;; - tree-sitter 语法库不可用时，自动降级到内置经典 verilog-mode
;;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(require 'treesit nil t)

(defvar my/verilog-tree-sitter-p
  (and (fboundp 'treesit-ready-p)
       (treesit-ready-p 'systemverilog t))
  "Non-nil when the systemverilog tree-sitter grammar can be loaded.")

;; ----------------------------------------------------------------------
;; 通用风格设置（两种模式共用）
;; ----------------------------------------------------------------------
(defun my/verilog-style-setup ()
  "Custom style for Verilog and SystemVerilog."
  (setq-local indent-tabs-mode nil)
  (setq-local tab-width 2)
  (setq-local backward-delete-char-untabify-method 'hungry)
  (setq-local verilog-auto-newline nil)
  (setq-local verilog-auto-lineup nil)
  (my/verilog-sync-tags-table))

(defun my/verilog-classic-setup ()
  "Hook for classic built-in `verilog-mode'."
  (my/verilog-style-setup)
  ;; 缩进 2 空格，宏指令跟随代码块
  (setq-local verilog-indent-level 2)
  (setq-local verilog-indent-level-module 2)
  (setq-local verilog-indent-level-declaration 2)
  (setq-local verilog-indent-level-behavioral 2)
  (setq-local verilog-indent-level-directive 1)
  (setq-local verilog-case-indent 2)
  (setq-local verilog-cexp-indent 2)
  (setq-local verilog-indent-lists 2)
  ;; 经典模式下 electric-indent 表现糟糕，保持关闭
  (electric-indent-local-mode -1))

(defvar my/verilog-ts-indent-ifdef t
  "Non-nil to indent blocks inside `ifdef/`ifndef/`elsif/`else/`endif.")

(defconst my/verilog-ts--ifdef-regexp
  "`\\(ifdef\\|ifndef\\|elsif\\|else\\|endif\\)\\_>"
  "Regexp matching SystemVerilog conditional compilation directives.")

(defconst my/verilog-ts--non-code-node-types
  '("one_line_comment" "block_comment" "quoted_string" "quoted_string_item" "string_literal")
  "Tree-sitter node types where conditional directives should be ignored.")

(defvar-local my/verilog-ts--ifdef-cache-tick nil
  "Buffer modification tick for `my/verilog-ts--ifdef-cache'.")

(defvar-local my/verilog-ts--ifdef-cache nil
  "Cached vector of [POS KIND DEPTH-BEFORE DEPTH-AFTER] for `ifdef directives.")

(defun my/verilog-ts--ifdef-directive-table ()
  "Return sorted vector of conditional compilation directives in current buffer.
Each element is `[POS KIND DEPTH-BEFORE DEPTH-AFTER]'."
  (let ((tick (buffer-chars-modified-tick)))
    (if (and my/verilog-ts--ifdef-cache
             (eql tick my/verilog-ts--ifdef-cache-tick))
        my/verilog-ts--ifdef-cache
      (let ((has-parser (and (fboundp 'treesit-parser-list)
                             (treesit-parser-list)))
            (case-fold-search nil)
            (depth 0)
            entries)
        (save-excursion
          (save-restriction
            (widen)
            (goto-char (point-min))
            (while (re-search-forward my/verilog-ts--ifdef-regexp nil t)
              (let* ((pos (match-beginning 0))
                     (node-type (when has-parser
                                  (treesit-node-type (treesit-node-at pos)))))
                (unless (member node-type my/verilog-ts--non-code-node-types)
                  (pcase (match-string-no-properties 1)
                    ((or "ifdef" "ifndef")
                     (let ((before depth)
                           (after (1+ depth)))
                       (setq depth after)
                       (push (vector pos 'open before after) entries)))
                    ((or "elsif" "else")
                     (push (vector pos 'mid depth depth) entries))
                    ("endif"
                     (let ((before depth)
                           (after (max 0 (1- depth))))
                       (setq depth after)
                       (push (vector pos 'close before after) entries)))))))))
        (setq my/verilog-ts--ifdef-cache-tick tick
              my/verilog-ts--ifdef-cache (vconcat (nreverse entries)))))))

(defun my/verilog-ts--ifdef-depth-at (pos table)
  "Return effective `ifdef nesting depth at POS's line using TABLE."
  (if (zerop (length table))
      0
    (let ((line-bol (save-excursion
                      (save-restriction
                        (widen)
                        (goto-char pos)
                        (back-to-indentation)
                        (point))))
          (lo 0)
          (hi (1- (length table)))
          (idx -1))
      (while (<= lo hi)
        (let* ((mid (/ (+ lo hi) 2))
               (epos (aref (aref table mid) 0)))
          (if (<= epos line-bol)
              (setq idx mid
                    lo (1+ mid))
            (setq hi (1- mid)))))
      (if (< idx 0)
          0
        (let* ((entry (aref table idx))
               (epos (aref entry 0))
               (kind (aref entry 1))
               (before (aref entry 2))
               (after (aref entry 3)))
          (if (= epos line-bol)
              (pcase kind
                ('open before)
                ('mid (max 0 (1- before)))
                ('close after))
            after))))))

(defun my/verilog-ts--ifdef-entry-index-at (bol table)
  "Return index of directive entry starting at BOL in TABLE, or nil."
  (let ((lo 0)
        (hi (1- (length table)))
        (found nil))
    (while (and (<= lo hi) (not found))
      (let* ((mid (/ (+ lo hi) 2))
             (epos (aref (aref table mid) 0)))
        (cond
         ((= epos bol) (setq found mid))
         ((< epos bol) (setq lo (1+ mid)))
         (t (setq hi (1- mid))))))
    found))

(defun my/verilog-ts--ifdef-matching-open-pos (idx table)
  "Return position of opening `ifdef/`ifndef matching entry IDX in TABLE."
  (let* ((entry (aref table idx))
         (kind (aref entry 1))
         (before (aref entry 2))
         (after (aref entry 3))
         (target-depth (if (eq kind 'mid) (max 0 (1- before)) after))
         (k (1- idx))
         (found nil))
    (while (and (>= k 0) (not found))
      (let ((e (aref table k)))
        (when (and (eq (aref e 1) 'open)
                   (= (aref e 2) target-depth))
          (setq found (aref e 0))))
      (setq k (1- k)))
    found))

(defun my/verilog-ts--ifdef-matching-close-pos (idx table)
  "Return position of closing `endif matching opening entry IDX in TABLE."
  (let* ((len (length table))
         (target-depth (aref (aref table idx) 2))
         (k (1+ idx))
         (found nil))
    (while (and (< k len) (not found))
      (let ((e (aref table k)))
        (when (and (eq (aref e 1) 'close)
                   (= (aref e 3) target-depth))
          (setq found (aref e 0))))
      (setq k (1+ k)))
    found))

(defun my/verilog-ts--ifdef-closed-ancestor-bol (open-pos close-pos)
  "Return anchor BOL for outermost AST ancestor closed within [OPEN-POS, CLOSE-POS]."
  (when (and close-pos
             (fboundp 'treesit-parser-list)
             (treesit-parser-list))
    (let ((anc (treesit-node-parent (treesit-node-at open-pos)))
          (closed-anc nil))
      (while anc
        (when (and (not (equal (treesit-node-type anc) "ERROR"))
                   (< (treesit-node-start anc) open-pos)
                   (<= (treesit-node-end anc) close-pos))
          (setq closed-anc anc))
        (setq anc (treesit-node-parent anc)))
      (when closed-anc
        (save-excursion
          (save-restriction
            (widen)
            (goto-char (treesit-node-start closed-anc))
            (back-to-indentation)
            (point)))))))

(defun my/verilog-ts-indent-function (node parent bol)
  "Compute indentation for `verilog-ts-mode' with `ifdef block nesting."
  (let* ((table (my/verilog-ts--ifdef-directive-table))
         (dir-idx (and (> (length table) 0)
                       (my/verilog-ts--ifdef-entry-index-at bol table)))
         (dir-kind (when dir-idx (aref (aref table dir-idx) 1)))
         (indent-step (or (bound-and-true-p verilog-ts-indent-level) 2)))
    (cond
     ((memq dir-kind '(mid close))
      (if-let* ((open-pos (my/verilog-ts--ifdef-matching-open-pos dir-idx table)))
          (cons open-pos 0)
        (treesit-simple-indent node parent bol)))
     ((eq dir-kind 'open)
      (let* ((close-pos (my/verilog-ts--ifdef-matching-close-pos dir-idx table))
             (anc-bol (when close-pos
                        (my/verilog-ts--ifdef-closed-ancestor-bol bol close-pos))))
        (if anc-bol
            (let ((delta (if my/verilog-ts-indent-ifdef
                             (- (my/verilog-ts--ifdef-depth-at bol table)
                                (my/verilog-ts--ifdef-depth-at anc-bol table))
                           0)))
              (cons anc-bol (* delta indent-step)))
          (let ((res (treesit-simple-indent node parent bol)))
            (if (and my/verilog-ts-indent-ifdef
                     (consp res)
                     (car res)
                     (cdr res))
                (let ((delta (- (my/verilog-ts--ifdef-depth-at bol table)
                                (my/verilog-ts--ifdef-depth-at (car res) table))))
                  (if (zerop delta)
                      res
                    (cons (car res) (+ (cdr res) (* delta indent-step)))))
              res)))))
     (t
      (let ((res (treesit-simple-indent node parent bol)))
        (if (and my/verilog-ts-indent-ifdef
                 (> (length table) 0)
                 (consp res)
                 (car res)
                 (cdr res))
            (let ((delta (- (my/verilog-ts--ifdef-depth-at bol table)
                            (my/verilog-ts--ifdef-depth-at (car res) table))))
              (if (zerop delta)
                  res
                (cons (car res) (+ (cdr res) (* delta indent-step)))))
          res))))))

(defun my/verilog-ts--patch-indent-rules ()
  "Patch `treesit-simple-indent-rules' locally for `checker_instantiation' ports."
  (when-let* ((entry (assq 'systemverilog treesit-simple-indent-rules))
              (rules (cdr entry)))
    (let* ((extra-rules
            '(((node-is "\\(named\\|ordered\\)_checker_port_connection")
               parent-bol 0)
              ((and (node-is ".")
                    (parent-is "named_checker_port_connection"))
               verilog-ts--anchor-grandparent-bol 0)
              ((and (node-is "\\_<\\(block\\|one_line\\)_comment\\_>")
                    (parent-is "\\_<list_of_checker_port_connections\\_>"))
               parent-bol 0)
              ((and (parent-is "list_of_checker_port_connections")
                    verilog-ts--matcher-blank-line)
               parent-bol 0)))
           (new-rules (if rules
                          (cons (car rules)
                                (append extra-rules (cdr rules)))
                        extra-rules)))
      (setq-local treesit-simple-indent-rules
                  (cons (cons 'systemverilog new-rules)
                        (assq-delete-all 'systemverilog
                                         (copy-alist treesit-simple-indent-rules)))))))

(defun my/verilog-ts--ifdef-branch-range-at-index (table idx)
  "Return fold range `(BEG . END)' for directive branch at IDX in TABLE."
  (let* ((len (length table))
         (entry (aref table idx))
         (start-pos (aref entry 0))
         (kind (aref entry 1))
         (before (aref entry 2))
         (target-depth (if (eq kind 'open) before (max 0 (1- before))))
         (j (1+ idx))
         (end-dir-pos nil))
    (when (memq kind '(open mid))
      (while (and (< j len) (not end-dir-pos))
        (let* ((e (aref table j))
               (ekind (aref e 1))
               (ebefore (aref e 2))
               (eafter (aref e 3)))
          (when (or (and (eq ekind 'mid)
                         (= (max 0 (1- ebefore)) target-depth))
                    (and (eq ekind 'close)
                         (= eafter target-depth)))
            (setq end-dir-pos (aref e 0))))
        (setq j (1+ j)))
      (when end-dir-pos
        (save-excursion
          (save-restriction
            (widen)
            (let ((beg (progn (goto-char start-pos) (line-end-position)))
                  (end (progn (goto-char end-dir-pos) (1- (line-beginning-position)))))
              (when (< beg end)
                (cons beg end)))))))))

(defun my/verilog-ts--ifdef-fold-range-at (&optional pos)
  "Return innermost `ifdef/`ifndef/`elsif/`else fold range around POS."
  (let ((table (my/verilog-ts--ifdef-directive-table))
        (pt (or pos (point))))
    (when (> (length table) 0)
      (let ((line-bol (save-excursion
                        (save-restriction
                          (widen)
                          (goto-char pt)
                          (back-to-indentation)
                          (point))))
            (lo 0)
            (hi (1- (length table)))
            (idx -1))
        (while (<= lo hi)
          (let* ((mid (/ (+ lo hi) 2))
                 (epos (aref (aref table mid) 0)))
            (if (<= epos line-bol)
                (setq idx mid
                      lo (1+ mid))
              (setq hi (1- mid)))))
        (if (and (>= idx 0)
                 (= (aref (aref table idx) 0) line-bol)
                 (memq (aref (aref table idx) 1) '(open mid)))
            (my/verilog-ts--ifdef-branch-range-at-index table idx)
          (let ((k idx)
                (depth 0)
                (found nil))
            (while (and (>= k 0) (not found))
              (let* ((e (aref table k))
                     (ekind (aref e 1)))
                (cond
                 ((eq ekind 'close)
                  (setq depth (1+ depth)))
                 ((eq ekind 'open)
                  (if (> depth 0)
                      (setq depth (1- depth))
                    (when-let* ((r (my/verilog-ts--ifdef-branch-range-at-index table k))
                                (hbol (save-excursion
                                        (save-restriction
                                          (widen)
                                          (goto-char (car r))
                                          (line-beginning-position)))))
                      (when (and (<= hbol pt) (<= pt (1+ (cdr r))))
                        (setq found r)))))
                 ((eq ekind 'mid)
                  (when (= depth 0)
                    (when-let* ((r (my/verilog-ts--ifdef-branch-range-at-index table k))
                                (hbol (save-excursion
                                        (save-restriction
                                          (widen)
                                          (goto-char (car r))
                                          (line-beginning-position)))))
                      (when (and (<= hbol pt) (<= pt (1+ (cdr r))))
                        (setq found r)))))))
              (setq k (1- k)))
            found))))))

(defun my/verilog-ts--ifdef-all-fold-ranges ()
  "Return list of all `ifdef/`ifndef/`elsif/`else branch fold ranges in buffer."
  (let ((table (my/verilog-ts--ifdef-directive-table))
        ranges)
    (dotimes (i (length table))
      (when (memq (aref (aref table i) 1) '(open mid))
        (when-let* ((r (my/verilog-ts--ifdef-branch-range-at-index table i)))
          (push r ranges))))
    (nreverse ranges)))

(defun my/verilog-ts-setup ()
  "Hook for `verilog-ts-mode'."
  (my/verilog-style-setup)
  (setq-local verilog-ts-indent-level 2)
  (setq-local treesit-indent-function #'my/verilog-ts-indent-function)
  (my/verilog-ts--patch-indent-rules)
  (electric-indent-local-mode 1))

;; ----------------------------------------------------------------------
;; 模式关联：优先 verilog-ts-mode，降级 verilog-mode
;; ----------------------------------------------------------------------
;; 保证透明度切换快捷键 C-c C-t 不被 verilog 模板前缀劫持
(with-eval-after-load 'verilog-mode
  (define-key verilog-mode-map (kbd "C-c C-t") #'my/toggle-transparency))

(if my/verilog-tree-sitter-p
    (progn
      (use-package verilog-ts-mode
        :ensure nil
        :mode ("\\.v\\'" "\\.sv\\'" "\\.svh\\'")
        :hook (verilog-ts-mode . my/verilog-ts-setup))
      ;; 兜底：经典 verilog-mode 也配置好，防止个别文件被手工切回
      (add-hook 'verilog-mode-hook #'my/verilog-classic-setup))
  (progn
    (use-package verilog-mode
      :ensure nil
      :mode ("\\.v\\'" "\\.sv\\'" "\\.svh\\'")
      :hook (verilog-mode . my/verilog-classic-setup)
      :config
      (setq verilog-indent-level 2)
      (setq verilog-indent-level-module 2)
      (setq verilog-indent-level-declaration 2)
      (setq verilog-indent-level-behavioral 2)
      (setq verilog-indent-level-directive 1)
      (setq verilog-case-indent 2)
      (setq verilog-auto-newline nil)
      (setq verilog-auto-lineup nil))))

;; ----------------------------------------------------------------------
;; Robust Verible Formatting & Project Indexing
;; ----------------------------------------------------------------------
(defun my/verilog-format ()
  "Format current buffer or region using Verible.
Provides transparent error reporting if syntax errors prevent formatting."
  (interactive)
  (if (use-region-p)
      (let ((start (region-beginning))
            (end (region-end)))
        (if (executable-find "verible-verilog-format")
            (let ((err-buf "*verible-error*"))
              (with-current-buffer (get-buffer-create err-buf) (erase-buffer))
              (if (eq 0 (call-process-region start end "verible-verilog-format" t t nil "-" "--column_limit=100" "--indentation_spaces=2"))
                  (progn
                    (when (get-buffer err-buf) (kill-buffer err-buf))
                    (message "✅ 选区格式化成功 (Verible)!"))
                (display-buffer err-buf)
                (message "❌ 格式化终止：选区内存在语法错误，请查看 %s" err-buf)))
          (indent-region start end)
          (message "✅ 选区已缩进 (传统模式)")))
    ;; 全文件格式化
    (if (executable-find "verible-verilog-format")
        (let ((err-buf "*verible-error*")
              (line (line-number-at-pos))
              (col (current-column)))
          (with-current-buffer (get-buffer-create err-buf) (erase-buffer))
          (if (eq 0 (call-process-region (point-min) (point-max) "verible-verilog-format" nil (list t err-buf) nil "-" "--column_limit=100" "--indentation_spaces=2"))
              (progn
                (erase-buffer)
                (insert-buffer-substring err-buf)
                (when (get-buffer err-buf) (kill-buffer err-buf))
                (goto-char (point-min))
                (forward-line (1- line))
                (move-to-column col)
                (message "✅ 代码格式化成功 (Verible)!"))
            (display-buffer err-buf)
            (message "❌ 格式化拒绝：代码中存在语法错误或找不到宏定义，请见 %s" err-buf)))
      (indent-region (point-min) (point-max))
      (message "✅ 文件已缩进 (传统模式)"))))

(defun my/verilog-generate-filelist ()
  "Generate `verible.filelist' natively in Elisp (works on Linux, macOS, and Windows)."
  (interactive)
  (let* ((root (expand-file-name
                (or (locate-dominating-file default-directory ".git")
                    default-directory)))
         (output-file (expand-file-name "verible.filelist" root))
         (skip-dir-re "\\`\\(\\.\\|\\.git\\|csrc\\|simv\\.daidir\\|obj_dir\\|xcelium\\.d\\|INCA_libs\\|work\\)\\'")
         (incdirs '("."))
         (sources nil))
    (message "🔍 正在扫描工程并生成 verible.filelist (%s)..." root)
    (cl-labels
        ((walk (dir)
           (dolist (entry (directory-files dir t "\\`[^.]"))
             (let ((name (file-name-nondirectory entry)))
               (cond
                ((file-symlink-p entry) nil)
                ((file-directory-p entry)
                 (unless (string-match-p skip-dir-re name)
                   (let ((rel (file-relative-name entry root)))
                     (push (concat "./" (replace-regexp-in-string "\\\\" "/" rel)) incdirs))
                   (walk entry)))
                ((string-match-p "\\.\\(sv\\|svh\\|v\\|vh\\)\\'" name)
                 (let ((rel (file-relative-name entry root)))
                   (push (concat "./" (replace-regexp-in-string "\\\\" "/" rel)) sources))))))))
      (walk root))
    (setq incdirs (nreverse incdirs)
          sources (sort (nreverse sources) #'string<))
    (with-temp-file output-file
      (dolist (d incdirs)
        (insert "+incdir+" d "\n"))
      (when-let* ((uvm-home (getenv "UVM_HOME"))
                  ((not (string-empty-p uvm-home)))
                  (uvm-src (replace-regexp-in-string "\\\\" "/" (expand-file-name "src" uvm-home)))
                  ((file-directory-p uvm-src)))
        (insert "+incdir+" uvm-src "\n"))
      (dolist (src sources)
        (insert src "\n")))
    (when (and (fboundp 'eglot-current-server) (eglot-current-server))
      (ignore-errors (eglot-reconnect (eglot-current-server))))
    (message "✅ 已生成 verible.filelist (%d 个目录, %d 个源文件)！"
             (length incdirs) (length sources))))

;; ----------------------------------------------------------------------
;; SystemVerilog / Verilog ETAGS Navigation
;; ----------------------------------------------------------------------
(require 'etags)
(setq tags-revert-without-query t
      tags-add-tables nil)

(defun my/verilog--project-root ()
  "Determine project root directory for TAGS discovery/generation."
  (expand-file-name
   (or (locate-dominating-file default-directory "TAGS")
       (locate-dominating-file default-directory ".git")
       (locate-dominating-file default-directory "verible.filelist")
       default-directory)))

(defun my/verilog-sync-tags-table ()
  "Attach nearest project TAGS file and register `etags--xref-backend' locally."
  (when-let* ((tags-dir (locate-dominating-file default-directory "TAGS"))
              (tags-path (expand-file-name "TAGS" tags-dir)))
    (visit-tags-table tags-path t))
  ;; 深度 90：若用户主动开启 Eglot，仍以 Eglot 为优先；默认和兜底均走 etags
  (add-hook 'xref-backend-functions #'etags--xref-backend 90 t))

(defun my/verilog--refresh-tags-buffers (root)
  "Reload TAGS tables and sync live Verilog buffers under ROOT."
  (let* ((root-dir (file-name-as-directory (expand-file-name root)))
         (tags-path (expand-file-name "TAGS" root-dir)))
    (ignore-errors (tags-reset-tags-tables))
    (when-let* ((tbuf (find-buffer-visiting tags-path)))
      (with-current-buffer tbuf
        (when (file-exists-p tags-path)
          (revert-buffer t t t))))
    (dolist (buf (buffer-list))
      (with-current-buffer buf
        (when (and (derived-mode-p 'verilog-mode 'verilog-ts-mode)
                   default-directory
                   (string-prefix-p root-dir (expand-file-name default-directory)))
          (my/verilog-sync-tags-table))))))

(defun my/verilog--run-gen-tags (root &optional filelist)
  "Run gen-sv-tags.sh asynchronously for ROOT and optional FILELIST."
  (let* ((script (executable-find "gen-sv-tags.sh"))
         (root-dir (expand-file-name root))
         (tags-path (expand-file-name "TAGS" root-dir))
         (cmd (if filelist
                  (list script "-f" (expand-file-name filelist) root-dir)
                (list script root-dir))))
    (if (not script)
        (user-error "❌ 未找到 gen-sv-tags.sh 脚本（请确认 ~/.emacs.d/bin 在 PATH 中）")
      (message "🔍 正在用 etags 扫描 SystemVerilog 工程: %s ..." root-dir)
      (make-process
       :name "sv-etags"
       :buffer "*sv-etags*"
       :command cmd
       :sentinel
       (lambda (proc _event)
         (when (eq (process-status proc) 'exit)
           (if (= (process-exit-status proc) 0)
               (progn
                 (my/verilog--refresh-tags-buffers root-dir)
                 (message "✅ SystemVerilog TAGS 生成完成: %s" tags-path))
             (display-buffer "*sv-etags*")
             (message "❌ TAGS 生成失败 (退出码 %d)，请查看 *sv-etags*"
                      (process-exit-status proc)))))))))

(defun my/verilog-generate-tags (&optional root)
  "Generate TAGS file for the current SystemVerilog/Verilog project.
With prefix argument (C-u), prompt for the project directory."
  (interactive
   (list (when current-prefix-arg
           (read-directory-name "生成 TAGS 的工程目录: " (my/verilog--project-root) nil t))))
  (my/verilog--run-gen-tags (or root (my/verilog--project-root))))

(defun my/verilog-generate-tags-from-filelist (filelist)
  "Generate TAGS file from a VCS/Verible FILELIST."
  (interactive
   (list (read-file-name "选择 Filelist (.f / .filelist): " (my/verilog--project-root) nil t)))
  (my/verilog--run-gen-tags (my/verilog--project-root) filelist))

(defun my/verilog-xref-find-definitions ()
  "Jump to SystemVerilog/Verilog definition via 3-tier cascade: Eglot -> ETAGS -> Dumb-Jump."
  (interactive)
  (my/verilog-sync-tags-table)
  (if (fboundp 'my/xref-find-definitions)
      (call-interactively #'my/xref-find-definitions)
    (call-interactively #'xref-find-definitions)))

(dolist (feat '(verilog-mode verilog-ts-mode))
  (with-eval-after-load feat
    (let ((map (symbol-value (if (eq feat 'verilog-ts-mode)
                                 'verilog-ts-mode-map
                               'verilog-mode-map))))
      (define-key map (kbd "C-c C-t") #'my/toggle-transparency)
      (define-key map (kbd "M-.") #'my/verilog-xref-find-definitions)
      (define-key map (kbd "M-,") #'xref-go-back)
      (define-key map (kbd "M-?") #'my/xref-find-references))))

(defun my/verilog-toggle-eglot ()
  "Toggle Eglot LSP (Verible / svlangserver) for the current Verilog/SV buffer."
  (interactive)
  (if (and (fboundp 'eglot-managed-p) (eglot-managed-p))
      (call-interactively #'eglot-shutdown)
    (call-interactively #'eglot)))

;; ----------------------------------------------------------------------
;; Verilog Control Center (Transient)
;; ----------------------------------------------------------------------
(use-package transient
  :ensure nil
  :config
  (transient-define-prefix my/verilog-menu ()
    "Main Menu for Verilog Development."
    ["--- ETAGS Navigation ---"
     ("t" "Gen ETAGS (SV/Verilog)" my/verilog-generate-tags)
     ("T" "Gen ETAGS from Filelist" my/verilog-generate-tags-from-filelist)
     ("g" "Jump to Definition (M-.)" my/verilog-xref-find-definitions)]
    ["--- AUTO Expansion ---"
     ("a" "Expand AUTOs" verilog-auto)
     ("d" "Delete AUTOs" verilog-delete-auto)
     ("i" "Inject AUTOs" verilog-inject-auto)]
    ["--- Code Quality & LSP ---"
     ("e" "Toggle Eglot LSP" my/verilog-toggle-eglot)
     ("l" "Flycheck List" flycheck-list-errors)
     ("v" "Verilator Lint" (lambda () (interactive) (compile "verilator --lint-only -Wall %f")))
     ("f" "Format Code (Verible)" my/verilog-format)
     ("p" "Gen Project Filelist (+incdir)" my/verilog-generate-filelist)
     ("r" "LSP Rename" eglot-rename)]
    ["--- Documentation ---"
     ("h" "Header Template" verilog-header)]
    ["--- Build & Sim ---"
     ("c" "Compile / Lint" compile)
     ("w" "GTKWave" (lambda () (interactive) (start-process "gtkwave" nil "gtkwave")))
     ("s" "Shell" eat)]))

(provide 'init-verilog)
;;; init-verilog.el ends here
