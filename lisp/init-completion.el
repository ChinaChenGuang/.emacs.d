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

;; 5. Corfu: Fast In-Buffer Completion Popup (GUI, Emacs 31+ TTY, Daemon & Offline Safe)
;;    - GUI & Emacs 31+ CLI (`tty-child-frames'): native floating popup + doc preview!
;;    - Older Emacs <31 CLI without `tty-child-frames': clean minibuffer fallback via Consult.
(setq tab-always-indent 'complete)

(use-package corfu
  :ensure nil
  :hook (emacs-startup . my/corfu-startup-setup)
  :init
  (setq corfu-auto t
        corfu-auto-prefix 2
        corfu-auto-delay 0.08
        corfu-cycle t
        corfu-on-exact-match nil
        corfu-scroll-margin 3
        corfu-quit-at-boundary 'separator
        corfu-echo-documentation nil)
  (defun my/corfu-startup-setup ()
    "Enable `global-corfu-mode' with history & popupinfo when supported, else Consult fallback."
    (if (or (my/gui-p) (my/tty-child-frame-p) (daemonp))
        (progn
          (global-corfu-mode 1)
          (when (fboundp 'corfu-history-mode)
            (corfu-history-mode 1)
            (with-eval-after-load 'savehist
              (add-to-list 'savehist-additional-variables 'corfu-history)))
          (when (fboundp 'corfu-popupinfo-mode)
            (setq corfu-popupinfo-delay '(0.35 . 0.15)
                  corfu-popupinfo-max-width 76
                  corfu-popupinfo-max-height 14)
            (corfu-popupinfo-mode 1)))
      (setq completion-in-region-function #'consult-completion-in-region)))
  :bind (:map corfu-map
              ("TAB"       . corfu-next)
              ([tab]       . corfu-next)
              ("S-TAB"     . corfu-previous)
              ([backtab]   . corfu-previous)
              ("M-SPC"     . corfu-insert-separator)
              ("M-d"       . corfu-popupinfo-toggle)
              ("M-n"       . corfu-popupinfo-scroll-up)
              ("M-p"       . corfu-popupinfo-scroll-down)))

;; 5.2 Offline & Daemon-Safe Completion Kind Icons (Zero Network / Zero SVG Downloads)
;;     Uses locally bundled `Symbols Nerd Font Mono' (`fonts/NFM.ttf') in GUI frames
;;     and crisp 3-column colored ASCII badges in CLI (`emacs -nw') frames.
(defconst my/corfu-kind-spec-alist
  '((method         "nf-cod-symbol_method"      " fn" font-lock-function-name-face)
    (function       "nf-cod-symbol_method"      " fn" font-lock-function-name-face)
    (constructor    "nf-cod-symbol_method"      " cn" font-lock-function-name-face)
    (variable       "nf-cod-symbol_variable"    " va" font-lock-variable-name-face)
    (field          "nf-cod-symbol_field"       " fd" font-lock-variable-name-face)
    (property       "nf-cod-symbol_property"    " pr" font-lock-variable-name-face)
    (param          "nf-cod-symbol_parameter"   " pa" font-lock-variable-name-face)
    (keyword        "nf-cod-symbol_keyword"     " kw" font-lock-keyword-face)
    (class          "nf-cod-symbol_class"       " cl" font-lock-type-face)
    (struct         "nf-cod-symbol_structure"   " st" font-lock-type-face)
    (interface      "nf-cod-symbol_interface"   " if" font-lock-type-face)
    (module         "nf-cod-symbol_namespace"   " mo" font-lock-preprocessor-face)
    (enum           "nf-cod-symbol_enum"        " en" font-lock-builtin-face)
    (enum-member    "nf-cod-symbol_enum_member" " em" font-lock-builtin-face)
    (enummember     "nf-cod-symbol_enum_member" " em" font-lock-builtin-face)
    (constant       "nf-cod-symbol_constant"    " co" font-lock-constant-face)
    (snippet        "nf-cod-symbol_snippet"     " sn" font-lock-string-face)
    (file           "nf-cod-symbol_file"        " fi" font-lock-string-face)
    (folder         "nf-cod-folder"             " di" font-lock-doc-face)
    (string         "nf-cod-symbol_string"      " tx" font-lock-string-face)
    (text           "nf-cod-symbol_string"      " tx" font-lock-doc-face)
    (numeric        "nf-cod-symbol_numeric"     " nu" font-lock-builtin-face)
    (unit           "nf-cod-symbol_numeric"     " un" font-lock-constant-face)
    (value          "nf-cod-symbol_numeric"     " vl" font-lock-builtin-face)
    (boolean        "nf-cod-symbol_boolean"     " bo" font-lock-builtin-face)
    (array          "nf-cod-symbol_array"       " ar" font-lock-type-face)
    (operator       "nf-cod-symbol_operator"    " op" font-lock-comment-delimiter-face)
    (color          "nf-cod-symbol_color"       " ##" success)
    (reference      "nf-cod-references"         " rf" font-lock-variable-name-face)
    (type-parameter "nf-cod-symbol_parameter"   " tp" font-lock-type-face)
    (typeparameter  "nf-cod-symbol_parameter"   " tp" font-lock-type-face)
    (event          "nf-cod-symbol_event"       " ev" font-lock-warning-face)
    (t              "nf-cod-symbol_misc"        "  ." shadow))
  "Mapping from `:company-kind' symbol to (CODICON-NAME TTY-BADGE FACE).")

(defvar my/corfu-kind--gui-cache (make-hash-table :test #'eq)
  "Cache of 3-column Nerd Icon margin strings for GUI Corfu popups.")

(defvar my/corfu-kind--tty-cache (make-hash-table :test #'eq)
  "Cache of 3-column ASCII badge margin strings for TTY Corfu popups.")

(defun my/corfu-kind--format (kind gui)
  "Return a cached exact-width-3 margin string for completion KIND."
  (let* ((key (or kind t))
         (cache (if gui my/corfu-kind--gui-cache my/corfu-kind--tty-cache)))
    (or (gethash key cache)
        (let* ((spec (or (assq key my/corfu-kind-spec-alist)
                         (assq t my/corfu-kind-spec-alist)))
               (icon-name (nth 1 spec))
               (tty-badge (nth 2 spec))
               (face (nth 3 spec))
               (formatted
                (or (when (and gui (require 'nerd-icons nil t))
                      (let ((glyph (ignore-errors (nerd-icons-codicon icon-name :face face))))
                        (when (and (stringp glyph) (= (length glyph) 1))
                          (concat " " glyph " "))))
                    (propertize tty-badge 'face face))))
          (puthash key formatted cache)))))

(defun my/corfu-kind-margin-formatter (metadata)
  "Offline & Daemon-safe Corfu margin formatter using local Nerd Icons or TTY badges."
  (when-let* ((kind-fn (completion-metadata-get metadata 'company-kind)))
    (let ((gui (display-graphic-p)))
      (lambda (cand)
        (my/corfu-kind--format (funcall kind-fn cand) gui)))))

(with-eval-after-load 'corfu
  (add-to-list 'corfu-margin-formatters #'my/corfu-kind-margin-formatter))

;; 5.3 Pure-Elisp Zero-Dependency YASnippet & Offline ETAGS Completion Backends
(declare-function yas--get-snippet-tables "yasnippet")
(declare-function yas--table-templates "yasnippet")
(declare-function yas--template-key "yasnippet")
(declare-function yas--template-name "yasnippet")
(declare-function yas--template-content "yasnippet")
(declare-function yas-expand-snippet "yasnippet")
(declare-function tags-lazy-completion-table "etags")

(defvar my/yasnippet-capf--interactive nil
  "Non-nil when `my/yasnippet-capf' is invoked explicitly (allows empty prefix).")

(defun my/yasnippet--collect-alist ()
  "Collect deduplicated (KEY . TEMPLATE) pairs from active YASnippet tables."
  (let ((seen (make-hash-table :test #'equal))
        (alist nil))
    (dolist (table (yas--get-snippet-tables))
      (dolist (entry (yas--table-templates table))
        (let* ((tmpl (cdr entry))
               (key (yas--template-key tmpl)))
          (when (and (stringp key)
                     (not (string-empty-p key))
                     (not (gethash key seen)))
            (puthash key t seen)
            (push (cons key tmpl) alist)))))
    (nreverse alist)))

(defun my/yasnippet-capf (&optional interactive)
  "Capf exposing active YASnippet templates directly inside Corfu (100% offline)."
  (interactive (list t))
  (if interactive
      (let ((my/yasnippet-capf--interactive t))
        (require 'cape)
        (cape-interactive #'my/yasnippet-capf))
    (when (and (bound-and-true-p yas-minor-mode)
               (fboundp 'yas--get-snippet-tables)
               (or my/yasnippet-capf--interactive
                   (not (nth 3 (syntax-ppss)))))
      (let* ((bounds (or (bounds-of-thing-at-point 'symbol)
                         (when my/yasnippet-capf--interactive
                           (cons (point) (point)))))
             (beg (car bounds))
             (end (cdr bounds)))
        (when (and beg end (or my/yasnippet-capf--interactive (< beg end)))
          (when-let* ((alist (my/yasnippet--collect-alist)))
            (list beg end (mapcar #'car alist)
                  :exclusive 'no
                  :category 'yasnippet
                  :company-kind (lambda (_) 'snippet)
                  :annotation-function
                  (lambda (cand)
                    (if-let* ((tmpl (cdr (assoc cand alist))))
                        (format "  %s" (yas--template-name tmpl))
                      "  Snippet"))
                  :company-doc-buffer
                  (lambda (cand)
                    (when-let* ((tmpl (cdr (assoc cand alist)))
                                (content (yas--template-content tmpl)))
                      (let ((buf (get-buffer-create " *my-yas-doc*")))
                        (with-current-buffer buf
                          (erase-buffer)
                          (insert (format "Snippet: %s (%s)\n\n"
                                          (yas--template-name tmpl) cand))
                          (insert (if (stringp content) content (format "%S" content)))
                          (goto-char (point-min)))
                        buf)))
                  :exit-function
                  (lambda (cand status)
                    (when (memq status '(finished exact))
                      (when-let* ((tmpl (cdr (assoc cand alist))))
                        (yas-expand-snippet tmpl (- (point) (length cand)) (point))))))))))))

(defun my/yasnippet-complete ()
  "Explicitly trigger YASnippet template completion at point."
  (interactive)
  (unless (bound-and-true-p yas-minor-mode)
    (when (require 'yasnippet nil t)
      (yas-minor-mode 1)))
  (my/yasnippet-capf t))

(defvar-local my/tags--probed nil
  "Non-nil once the current buffer has silently checked for a project TAGS file.")

(defun my/ensure-project-tags-silent ()
  "Silently attach a dominating local project TAGS file without ever prompting."
  (unless my/tags--probed
    (setq my/tags--probed t)
    (when (and (not (bound-and-true-p tags-file-name))
               (not (bound-and-true-p tags-table-list))
               default-directory
               (not (file-remote-p default-directory)))
      (when-let* ((tags-dir (locate-dominating-file default-directory "TAGS"))
                  (tags-path (expand-file-name "TAGS" tags-dir))
                  ((file-readable-p tags-path)))
        (require 'etags)
        (let ((tags-add-tables nil)
              (tags-revert-without-query t)
              (large-file-warning-threshold nil))
          (ignore-errors (visit-tags-table tags-path t)))))))

(defun my/tags-capf (&optional interactive)
  "Offline project-wide ETAGS Capf (never prompts when no TAGS file exists)."
  (interactive (list t))
  (if interactive
      (progn
        (setq my/tags--probed nil)
        (my/ensure-project-tags-silent)
        (if (or (bound-and-true-p tags-file-name)
                (bound-and-true-p tags-table-list))
            (progn
              (require 'cape)
              (cape-interactive #'my/tags-capf))
          (user-error "当前工程未找到 TAGS 文件（Verilog 可按 C-c v t 生成，其他语言可运行 etags/ctags -e）")))
    (my/ensure-project-tags-silent)
    (when (and (or (bound-and-true-p tags-file-name)
                   (bound-and-true-p tags-table-list))
               (not (nth 3 (syntax-ppss))))
      (when-let* ((bounds (bounds-of-thing-at-point 'symbol))
                  (beg (car bounds))
                  (end (cdr bounds))
                  ((>= (- end beg) 2)))
        (require 'etags)
        (when-let* ((table (ignore-errors (tags-lazy-completion-table))))
          (list beg end table
                :exclusive 'no
                :category 'etags
                :company-kind (lambda (_) 'reference)
                :annotation-function (lambda (_) " [TAGS]")))))))

;; 5.5 Cape: Multi-Source Offline & Online Completion Pipeline
(defvar-local my/prog-native-capfs nil
  "Cached mode-native `completion-at-point-functions' preserved before super-capf wrapping.")

(use-package cape
  :ensure nil
  :defer t
  :init
  ;; Same-mode cross-buffer dabbrev (fast & project-aware without scanning log/special buffers)
  (setq cape-dabbrev-buffer-function #'cape-same-mode-buffers
        dabbrev-case-fold-search t
        dabbrev-upcase-means-case-search t
        dabbrev-ignored-buffer-regexps '("\\`[ *]"))

  ;; Global fallback capfs (file paths + same-mode buffer words)
  (setq-default completion-at-point-functions
                (list #'cape-file #'cape-dabbrev))

  (defun my/setup-prog-capf ()
    "Install offline-ready multi-source super-capf in `prog-mode' buffers."
    (unless (local-variable-p 'my/prog-native-capfs)
      (setq my/prog-native-capfs
            (cl-remove-if
             (lambda (fn)
               (or (eq fn t)
                   (memq fn '(cape-file cape-dabbrev cape-keyword
                              my/yasnippet-capf my/tags-capf
                              tags-completion-at-point-function
                              verilog-completion-at-point
                              eglot-completion-at-point))
                   (and (symbolp fn)
                        (string-prefix-p "cape-" (symbol-name fn)))))
             (if (local-variable-p 'completion-at-point-functions)
                 completion-at-point-functions
               nil))))
    (setq-local completion-at-point-functions
                (list #'cape-file
                      (apply #'cape-capf-super
                             (append my/prog-native-capfs
                                     (list #'my/yasnippet-capf
                                           #'cape-keyword
                                           #'my/tags-capf
                                           #'cape-dabbrev))))))

  (defun my/setup-doc-capf ()
    "Install file path, Elisp code-block, and dabbrev completion in Org/Markdown."
    (setq-local completion-at-point-functions
                (list #'cape-file #'cape-elisp-block #'cape-dabbrev)))

  ;; Depth 90 so major-mode hooks finish registering native capfs (e.g. `elisp-completion-at-point')
  (add-hook 'prog-mode-hook #'my/setup-prog-capf 90)
  (add-hook 'org-mode-hook #'my/setup-doc-capf 90)
  (add-hook 'markdown-mode-hook #'my/setup-doc-capf 90)

  ;; Manual on-demand completion prefix (`C-c p ...')
  (define-prefix-command 'my/cape-prefix-map)
  (global-set-key (kbd "C-c p") 'my/cape-prefix-map)
  (define-key my/cape-prefix-map (kbd "p") #'completion-at-point)
  (define-key my/cape-prefix-map (kbd "f") #'cape-file)
  (define-key my/cape-prefix-map (kbd "d") #'cape-dabbrev)
  (define-key my/cape-prefix-map (kbd "k") #'cape-keyword)
  (define-key my/cape-prefix-map (kbd "s") #'my/yasnippet-complete)
  (define-key my/cape-prefix-map (kbd "t") #'my/tags-capf)
  (define-key my/cape-prefix-map (kbd "l") #'cape-line)
  (define-key my/cape-prefix-map (kbd "e") #'cape-elisp-block)

  ;; Extend `cape-keyword-list' with SystemVerilog/UVM, Tcl/SDC, and TypeScript
  (with-eval-after-load 'cape-keyword
    (dolist (entry
             '((verilog-mode
                ;; IEEE 1800 SystemVerilog / Verilog core keywords
                "always" "always_comb" "always_ff" "always_latch" "and" "assert"
                "assign" "assume" "automatic" "before" "begin" "bind" "bins"
                "binsof" "bit" "break" "buf" "byte" "case" "casex" "casez"
                "chandle" "checker" "class" "clocking" "const" "constraint"
                "context" "continue" "cover" "covergroup" "coverpoint" "cross"
                "default" "defparam" "disable" "dist" "do" "edge" "else"
                "end" "endcase" "endchecker" "endclass" "endclocking"
                "endfunction" "endgenerate" "endgroup" "endinterface"
                "endmodule" "endpackage" "endprimitive" "endprogram"
                "endproperty" "endsequence" "endtask" "enum" "event" "expect"
                "export" "extends" "extern" "final" "first_match" "for" "force"
                "foreach" "forever" "fork" "forkjoin" "function" "generate"
                "genvar" "global" "if" "iff" "ifnone" "ignore_bins"
                "illegal_bins" "implements" "import" "in" "inout" "input"
                "inside" "instance" "int" "integer" "interconnect" "interface"
                "intersect" "join" "join_any" "join_none" "let" "local"
                "localparam" "logic" "longint" "matches" "modport" "module"
                "nand" "negedge" "nettype" "new" "nexttime" "nor" "not" "null"
                "or" "output" "package" "packed" "parameter" "posedge"
                "priority" "program" "property" "protected" "pure" "rand"
                "randc" "randcase" "randomize" "randsequence" "real" "realtime"
                "ref" "reg" "release" "repeat" "restrict" "return" "s_always"
                "s_eventually" "s_nexttime" "s_until" "sequence" "shortint"
                "shortreal" "signed" "soft" "solve" "specify" "specparam"
                "static" "string" "strong" "struct" "super" "supply0" "supply1"
                "tagged" "task" "this" "throughout" "time" "timeprecision"
                "timeunit" "tri" "tri0" "tri1" "triand" "trior" "trireg"
                "type" "typedef" "union" "unique" "unique0" "unsigned" "until"
                "until_with" "untyped" "var" "vectored" "virtual" "void"
                "wait" "wait_order" "weak" "while" "wildcard" "wire" "with"
                "within" "xnor" "xor"
                ;; Preprocessor & compiler directives (after backtick `)
                "define" "undef" "ifdef" "ifndef" "elsif" "endif" "include"
                "timescale" "default_nettype" "resetall" "celldefine"
                ;; Common SystemVerilog system tasks & functions
                "$bits" "$cast" "$clog2" "$countones" "$display" "$dumpfile"
                "$dumpvars" "$error" "$fatal" "$fell" "$finish" "$info"
                "$isunknown" "$onehot" "$onehot0" "$past" "$random" "$readmemb"
                "$readmemh" "$realtime" "$rose" "$sformatf" "$signed" "$size"
                "$stable" "$stop" "$strobe" "$time" "$unsigned" "$urandom"
                "$urandom_range" "$value$plusargs" "$test$plusargs" "$warning"
                "$write"
                ;; Common UVM classes, macros & phases
                "uvm_agent" "uvm_analysis_export" "uvm_analysis_imp"
                "uvm_analysis_port" "uvm_component" "uvm_component_utils"
                "uvm_component_param_utils" "uvm_config_db" "uvm_driver"
                "uvm_env" "uvm_error" "uvm_factory" "uvm_fatal" "uvm_field_int"
                "uvm_field_object" "uvm_field_string" "uvm_info" "uvm_monitor"
                "uvm_object" "uvm_object_utils" "uvm_object_param_utils"
                "uvm_phase" "uvm_pkg" "uvm_reg" "uvm_reg_block" "uvm_scoreboard"
                "uvm_sequence" "uvm_sequence_item" "uvm_sequencer"
                "uvm_subscriber" "uvm_test" "uvm_tlm_analysis_fifo"
                "uvm_warning" "type_id" "build_phase" "connect_phase"
                "end_of_elaboration_phase" "start_of_simulation_phase"
                "run_phase" "main_phase" "check_phase" "report_phase")
               (verilog-ts-mode verilog-mode)
               (tcl-mode
                ;; Core Tcl keywords & builtins
                "after" "append" "apply" "array" "binary" "break" "catch"
                "cd" "chan" "clock" "close" "concat" "continue" "dict" "else"
                "elseif" "encoding" "eof" "error" "eval" "exec" "exit" "expr"
                "fblocked" "fconfigure" "fcopy" "file" "fileevent" "flush"
                "for" "foreach" "format" "gets" "glob" "global" "if" "incr"
                "info" "interp" "join" "lappend" "lassign" "lindex" "linsert"
                "list" "llength" "lmap" "load" "lrange" "lrepeat" "lreplace"
                "lreverse" "lsearch" "lset" "lsort" "namespace" "open"
                "package" "pid" "proc" "puts" "pwd" "read" "regexp" "regsub"
                "rename" "return" "scan" "seek" "set" "socket" "source" "split"
                "string" "subst" "switch" "tell" "then" "throw" "time" "trace"
                "try" "unset" "uplevel" "upvar" "variable" "vwait" "while"
                ;; Common EDA / SDC timing & netlist commands
                "all_clocks" "all_inputs" "all_outputs" "all_registers"
                "create_clock" "create_generated_clock" "current_design"
                "get_cells" "get_clocks" "get_nets" "get_pins" "get_ports"
                "group_path" "remove_clock" "report_timing" "set_case_analysis"
                "set_clock_groups" "set_clock_latency" "set_clock_uncertainty"
                "set_disable_timing" "set_dont_touch" "set_driving_cell"
                "set_false_path" "set_input_delay" "set_load" "set_max_delay"
                "set_max_fanout" "set_max_transition" "set_min_delay"
                "set_multicycle_path" "set_output_delay" "set_propagated_clock")
               (typescript-ts-mode javascript-mode)
               (tsx-ts-mode javascript-mode)))
      (setf (alist-get (car entry) cape-keyword-list) (cdr entry)))))

;; 6. Embark: Contextual actions at point (`C-.', `C-;' / `C-c .'; keep `M-.' for Jump-to-Definition!)
(use-package embark
  :ensure nil
  :bind (("C-."   . embark-act)
         ("C-;"   . embark-dwim)
         ("C-c ." . embark-dwim)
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
