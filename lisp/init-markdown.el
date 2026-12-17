;;; -*- lexical-binding: t -*-
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;
;; Markdown Support & Immersive In-Emacs Reading
;;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Reading layout & table wrapping helpers (declared here for lazy-load safety)
(use-package visual-fill-column
  :ensure nil
  :commands visual-fill-column-mode)

(use-package markdown-table-wrap
  :ensure nil
  :defer t)

(defun my/markdown-checkbox-prettify-p (start _end _match)
  "Return non-nil if checkbox at START is a list item outside code blocks."
  (save-excursion
    (goto-char start)
    (and (looking-back "^[ \t]*\\(?:[-*+]\\|[0-9]+[.)]\\)[ \t]+"
                       (line-beginning-position))
         (not (and (fboundp 'markdown-code-block-at-point-p)
                   (markdown-code-block-at-point-p))))))

;; ---------------------------------------------------------------------------
;; Non-destructive Box-Drawing Table Renderer (powered by markdown-table-wrap)
;; ---------------------------------------------------------------------------

(defconst my/markdown-table--sep-line-regexp
  "^[ \t]*|[ \t]*:?-+[:]?[ \t]*\\(|[ \t]*:?-+[:]?[ \t]*\\)*|[ \t]*$"
  "Regexp matching a GFM pipe-table separator row.")

(defconst my/markdown-table--inline-regexp
  (concat
   "\\(``\\(?:[^`]\\|`[^`]\\)+``\\)"          ; 1: double-backtick code
   "\\|\\(`[^`]+`\\)"                          ; 2: single-backtick code
   "\\|\\(!\\[\\([^]]*\\)\\](\\([^)]*\\))\\)"  ; 3,4,5: image
   "\\|\\(\\[\\([^]]*\\)\\](\\([^)]*\\))\\)"   ; 6,7,8: link
   "\\|\\(\\*\\*\\*\\([^*]+\\)\\*\\*\\*\\)"    ; 9,10: bold-italic
   "\\|\\(\\*\\*\\([^*]+\\)\\*\\*\\)"          ; 11,12: bold
   "\\|\\(~~\\([^~]+\\)~~\\)"                  ; 13,14: strikethrough
   "\\|\\(\\*\\([^*]+\\)\\*\\)")               ; 15,16: italic
  "Regexp matching inline Markdown spans inside table cells.")

(defvar-local my/markdown-table--revealed-bounds nil
  "Cons `(BEG-MARKER . END-MARKER)' of the table currently revealed for editing.")

(defvar-local my/markdown-table--last-width nil
  "Last width used by `my/markdown-table-render-buffer'.")

(defun my/markdown-table--unescape-pipes (s)
  "Replace GFM escaped pipes `\\|' in S with literal `|'."
  (replace-regexp-in-string "\\\\|" "|" s t t))

(defun my/markdown-table--target-width ()
  "Return safe target character width for rendered tables in current buffer."
  (let* ((win (get-buffer-window (current-buffer)))
         (win-w (if win (window-body-width win) 120))
         (fill-w (if (and (bound-and-true-p visual-fill-column-mode)
                          (numberp visual-fill-column-width))
                     visual-fill-column-width
                   win-w)))
    (max 40 (- (min win-w fill-w) 2))))

(defun my/markdown-table--style-cell-line (line &optional header-p)
  "Render inline Markdown markup in cell LINE and return propertized string.
When HEADER-P is non-nil, emphasize plain text and code spans as header text."
  (let ((len (length line))
        (pos 0)
        (plain-face (if header-p 'bold 'default))
        (code-face (if header-p
                       '(:inherit markdown-inline-code-face :weight bold)
                     'markdown-inline-code-face))
        (link-face (if header-p
                       '(:inherit markdown-link-face :weight bold)
                     'markdown-link-face))
        (italic-face (if header-p
                         '(:inherit markdown-italic-face :weight bold)
                       'markdown-italic-face))
        (strike-face (if (facep 'markdown-strike-through-face)
                         'markdown-strike-through-face
                       '(:strike-through t)))
        parts)
    (while (< pos len)
      (if (not (string-match my/markdown-table--inline-regexp line pos))
          (progn
            (push (propertize (my/markdown-table--unescape-pipes (substring line pos))
                              'face plain-face)
                  parts)
            (setq pos len))
        (let ((mbeg (match-beginning 0))
              (mend (match-end 0)))
          (when (> mbeg pos)
            (push (propertize (my/markdown-table--unescape-pipes (substring line pos mbeg))
                              'face plain-face)
                  parts))
          (cond
           ((match-beginning 1)
            (let* ((raw (match-string 1 line))
                   (inner (substring raw 2 -2))
                   (trimmed (if (and (> (length inner) 1)
                                     (string-prefix-p " " inner)
                                     (string-suffix-p " " inner))
                                (substring inner 1 -1)
                              inner)))
              (push (propertize (my/markdown-table--unescape-pipes trimmed)
                                'face code-face)
                    parts)))
           ((match-beginning 2)
            (let ((inner (substring (match-string 2 line) 1 -1)))
              (push (propertize (my/markdown-table--unescape-pipes inner)
                                'face code-face)
                    parts)))
           ((match-beginning 3)
            (let ((alt (my/markdown-table--unescape-pipes (match-string 4 line)))
                  (url (match-string 5 line)))
              (push (propertize alt 'face link-face 'help-echo url) parts)))
           ((match-beginning 6)
            (let ((text (my/markdown-table--unescape-pipes (match-string 7 line)))
                  (url (match-string 8 line)))
              (push (propertize text 'face link-face 'help-echo url) parts)))
           ((match-beginning 9)
            (push (propertize (my/markdown-table--unescape-pipes (match-string 10 line))
                              'face '(:inherit (markdown-bold-face markdown-italic-face)))
                  parts))
           ((match-beginning 11)
            (push (propertize (my/markdown-table--unescape-pipes (match-string 12 line))
                              'face 'markdown-bold-face)
                  parts))
           ((match-beginning 13)
            (push (propertize (my/markdown-table--unescape-pipes (match-string 14 line))
                              'face strike-face)
                  parts))
           ((match-beginning 15)
            (push (propertize (my/markdown-table--unescape-pipes (match-string 16 line))
                              'face italic-face)
                  parts)))
          (setq pos mend))))
    (apply #'concat (nreverse parts))))

(defun my/markdown-table--border-line (indent col-widths left mid right)
  "Build a box-drawing border line with INDENT and COL-WIDTHS."
  (let ((bar (concat indent
                     left
                     (mapconcat (lambda (w) (make-string (+ w 2) ?─))
                                col-widths mid)
                     right)))
    (propertize bar 'face 'markdown-markup-face)))

(defun my/markdown-table--format-row (indent cells col-widths aligns &optional header-p)
  "Format CELLS with COL-WIDTHS and ALIGNS into box-drawn visual lines."
  (let* ((markdown-table-wrap--strip-markup t)
         (num-cols (length col-widths))
         (padded (append cells (make-list (max 0 (- num-cols (length cells))) "")))
         (gui-p (display-graphic-p))
         (px-check-p (and gui-p (fboundp 'string-pixel-width)))
         (cw (when px-check-p (frame-char-width)))
         (styled-cols
          (cl-mapcar
           (lambda (cell w)
             (let* ((wrap-w w)
                    (lines (mapcar (lambda (l) (my/markdown-table--style-cell-line l header-p))
                                   (markdown-table-wrap-cell (or cell "") wrap-w))))
               ;; Guard against CJK font rescaling (>2x ASCII width) pushing borders in GUI
               (when (and px-check-p cw (> cw 0))
                 (let ((target-px (* w cw))
                       (iter 0))
                   (while (and (< iter 4) (> wrap-w 4)
                               (> (apply #'max 0 (mapcar #'string-pixel-width lines))
                                  target-px))
                     (let* ((max-px (apply #'max 0 (mapcar #'string-pixel-width lines)))
                            (excess (max 1 (ceiling (/ (- max-px target-px) (float cw))))))
                       (setq wrap-w (max 4 (- wrap-w excess))
                             lines (mapcar (lambda (l) (my/markdown-table--style-cell-line l header-p))
                                           (markdown-table-wrap-cell (or cell "") wrap-w))
                             iter (1+ iter))))))
               lines))
           padded col-widths))
         (max-h (apply #'max 1 (mapcar #'length styled-cols)))
         (indent-w (string-width indent))
         (vbar (propertize "│" 'face 'markdown-markup-face))
         out-lines)
    (dotimes (line-idx max-h)
      (let ((col-pos (+ indent-w 1))
            (segs (list vbar indent)))
        (dotimes (col-idx num-cols)
          (let* ((w (nth col-idx col-widths))
                 (align (nth col-idx aligns))
                 (s (or (nth line-idx (nth col-idx styled-cols)) ""))
                 (vis-w (string-width s))
                 (pad (max 0 (- w vis-w)))
                 (bar-col (+ col-pos w 2))
                 (left-sp (pcase align
                            ('right (make-string (1+ pad) ?\s))
                            ('center (make-string (1+ (/ pad 2)) ?\s))
                            (_ " ")))
                 (right-sp (if gui-p
                               (propertize " " 'display (list 'space :align-to bar-col))
                             (pcase align
                               ('right " ")
                               ('center (make-string (1+ (- pad (/ pad 2))) ?\s))
                               (_ (make-string (1+ pad) ?\s))))))
            (push left-sp segs)
            (push s segs)
            (push right-sp segs)
            (push vbar segs)
            (setq col-pos (1+ bar-col))))
        (push (apply #'concat (nreverse segs)) out-lines)))
    (mapconcat #'identity (nreverse out-lines) "\n")))

(defun my/markdown-table--detach-bounds (bounds)
  "Detach markers stored in BOUNDS cons if present."
  (when (consp bounds)
    (when (markerp (car bounds)) (set-marker (car bounds) nil))
    (when (markerp (cdr bounds)) (set-marker (cdr bounds) nil))))

(defun my/markdown-table-clear-overlays (&optional beg end)
  "Remove box-drawing table overlays in region BEG..END (default whole buffer)."
  (let ((b (or beg (point-min)))
        (e (or end (point-max)))
        (seen-bounds nil))
    (dolist (ov (overlays-in b e))
      (when (overlay-get ov 'my-md-table)
        (let ((bounds (overlay-get ov 'my-md-table-bounds)))
          (when (and bounds (not (memq bounds seen-bounds)))
            (push bounds seen-bounds)))
        (delete-overlay ov)))
    (dolist (bounds seen-bounds)
      (my/markdown-table--detach-bounds bounds))))

(defun my/markdown-table--render-region (beg end width)
  "Render a single GFM pipe table in BEG..END at target WIDTH using overlays."
  (when (and (< beg end)
             (<= (count-lines beg end) 200)
             (not (markdown-table-wrap-inside-code-fence-p beg)))
    (let* ((raw (buffer-substring-no-properties beg end))
           (markdown-table-wrap--strip-markup t)
           (parsed (markdown-table-wrap-parse raw))
           (headers (nth 0 parsed))
           (aligns (nth 1 parsed))
           (rows (nth 2 parsed))
           (num-cols (length headers)))
      (when (> num-cols 0)
        (let* ((indent (save-excursion
                         (goto-char beg)
                         (if (looking-at "^[ \t]*")
                             (match-string-no-properties 0)
                           "")))
               (effective-w (max 20 (- width (string-width indent))))
               (metrics (markdown-table-wrap-compute-table-metrics headers rows num-cols))
               (col-widths (markdown-table-wrap-distribute-widths metrics effective-w num-cols))
               (top-border (my/markdown-table--border-line indent col-widths "┌" "┬" "┐"))
               (mid-border (my/markdown-table--border-line indent col-widths "├" "┼" "┤"))
               (bot-border (my/markdown-table--border-line indent col-widths "└" "┴" "┘"))
               (rendered-header (my/markdown-table--format-row
                                 indent headers col-widths aligns t))
               (rendered-rows (mapcar (lambda (row)
                                        (my/markdown-table--format-row
                                         indent row col-widths aligns nil))
                                      rows))
               (wrapped-p (cl-some (lambda (s) (string-search "\n" s)) rendered-rows))
               (bounds (cons (copy-marker beg nil) (copy-marker end t)))
               (row-idx 0))
          (my/markdown-table-clear-overlays beg end)
          (save-excursion
            (goto-char beg)
            ;; Line 1: header
            (let ((ov (make-overlay (line-beginning-position) (line-end-position))))
              (overlay-put ov 'my-md-table t)
              (overlay-put ov 'my-md-table-bounds bounds)
              (overlay-put ov 'evaporate t)
              (overlay-put ov 'before-string (concat top-border "\n"))
              (overlay-put ov 'display rendered-header))
            ;; Line 2: separator
            (when (zerop (forward-line 1))
              (let ((ov (make-overlay (line-beginning-position) (line-end-position))))
                (overlay-put ov 'my-md-table t)
                (overlay-put ov 'my-md-table-bounds bounds)
                (overlay-put ov 'evaporate t)
                (overlay-put ov 'display mid-border)
                (when (null rendered-rows)
                  (overlay-put ov 'after-string (concat "\n" bot-border)))))
            ;; Lines 3..N: data rows
            (let ((total-rows (length rendered-rows)))
              (while (and (< row-idx total-rows)
                          (zerop (forward-line 1))
                          (<= (point) end))
                (let* ((row-str (nth row-idx rendered-rows))
                       (disp (if (and wrapped-p (> row-idx 0))
                                 (concat mid-border "\n" row-str)
                               row-str))
                       (ov (make-overlay (line-beginning-position) (line-end-position))))
                  (overlay-put ov 'my-md-table t)
                  (overlay-put ov 'my-md-table-bounds bounds)
                  (overlay-put ov 'evaporate t)
                  (overlay-put ov 'display disp)
                  (when (= row-idx (1- total-rows))
                    (overlay-put ov 'after-string (concat "\n" bot-border))))
                (setq row-idx (1+ row-idx))))))))))

(defun my/markdown-table-render-buffer (&optional beg end)
  "Render GFM pipe tables in current buffer (or BEG..END) as box-drawn overlays."
  (when (and (require 'markdown-table-wrap nil t)
             (bound-and-true-p markdown-hide-markup)
             (<= (buffer-size) 500000))
    (let ((scan-beg (or beg (point-min)))
          (scan-end (or end (point-max)))
          (width (my/markdown-table--target-width)))
      (my/markdown-table-clear-overlays scan-beg scan-end)
      (save-excursion
        (save-restriction
          (widen)
          (goto-char scan-beg)
          (beginning-of-line)
          (while (< (point) scan-end)
            (if (and (looking-at-p "^[ \t]*|.*|[ \t]*$")
                     (save-excursion
                       (and (zerop (forward-line 1))
                            (looking-at-p my/markdown-table--sep-line-regexp))))
                (let ((tbeg (line-beginning-position)))
                  (forward-line 2)
                  (while (and (< (point) scan-end)
                              (looking-at-p "^[ \t]*|.*|[ \t]*$"))
                    (forward-line 1))
                  (let ((tend (save-excursion
                                (forward-line -1)
                                (line-end-position))))
                    (unless (markdown-table-wrap-inside-code-fence-p tbeg)
                      (my/markdown-table--render-region tbeg tend width))))
              (forward-line 1)))))
      (setq my/markdown-table--last-width width))))

(defun my/markdown-table--expand-table-bounds (beg end)
  "Return expanded `(BEG . END)' covering contiguous pipe-table lines around BEG..END."
  (save-excursion
    (save-restriction
      (widen)
      (let ((sbeg (progn
                    (goto-char (max (point-min) (min beg (point-max))))
                    (beginning-of-line)
                    (while (and (not (bobp))
                                (save-excursion
                                  (forward-line -1)
                                  (looking-at-p "^[ \t]*|")))
                      (forward-line -1))
                    (point)))
            (send (progn
                    (goto-char (max (point-min) (min end (point-max))))
                    (end-of-line)
                    (while (and (not (eobp))
                                (save-excursion
                                  (forward-line 1)
                                  (beginning-of-line)
                                  (looking-at-p "^[ \t]*|")))
                      (forward-line 1)
                      (end-of-line))
                    (point))))
        (cons sbeg send)))))

(defun my/markdown-table--reveal-at-point ()
  "If point is inside a rendered table, reveal its raw source for editing."
  (when-let* ((ov (cl-find-if (lambda (o) (overlay-get o 'my-md-table))
                              (overlays-in (line-beginning-position)
                                           (min (point-max) (1+ (line-end-position))))))
              (bounds (overlay-get ov 'my-md-table-bounds))
              (tbeg (marker-position (car bounds)))
              (tend (marker-position (cdr bounds))))
    (let ((new-bounds (cons (copy-marker tbeg nil) (copy-marker tend t))))
      (my/markdown-table-clear-overlays tbeg tend)
      (setq my/markdown-table--revealed-bounds new-bounds))))

(defun my/markdown-table--auto-reveal ()
  "Auto-reveal raw table syntax while editing a table; re-render on exit."
  (when (and (not buffer-read-only)
             (bound-and-true-p markdown-hide-markup))
    (let ((pt (point)))
      (if (and (consp my/markdown-table--revealed-bounds)
               (marker-buffer (car my/markdown-table--revealed-bounds))
               (marker-buffer (cdr my/markdown-table--revealed-bounds)))
          (let ((rbeg (marker-position (car my/markdown-table--revealed-bounds)))
                (rend (marker-position (cdr my/markdown-table--revealed-bounds))))
            (unless (and (<= rbeg pt) (<= pt rend))
              (let ((expanded (my/markdown-table--expand-table-bounds rbeg rend)))
                (my/markdown-table--detach-bounds my/markdown-table--revealed-bounds)
                (setq my/markdown-table--revealed-bounds nil)
                (my/markdown-table-render-buffer (car expanded) (cdr expanded)))
              (my/markdown-table--reveal-at-point)))
        (my/markdown-table--reveal-at-point)))))

(defun my/markdown-table--on-window-change ()
  "Re-render Markdown tables when target column width changes."
  (when (bound-and-true-p markdown-hide-markup)
    (let ((w (my/markdown-table--target-width)))
      (unless (eql w my/markdown-table--last-width)
        (let ((had-reveal (and (consp my/markdown-table--revealed-bounds)
                               (marker-buffer (car my/markdown-table--revealed-bounds)))))
          (when had-reveal
            (my/markdown-table--detach-bounds my/markdown-table--revealed-bounds)
            (setq my/markdown-table--revealed-bounds nil))
          (my/markdown-table-render-buffer)
          (when (and had-reveal (not buffer-read-only))
            (my/markdown-table--reveal-at-point)))))))

(defun my/markdown-table--cleanup ()
  "Clear table overlays and revealed markers when leaving Markdown mode."
  (my/markdown-table--detach-bounds my/markdown-table--revealed-bounds)
  (setq my/markdown-table--revealed-bounds nil
        my/markdown-table--last-width nil)
  (my/markdown-table-clear-overlays))

(defun my/markdown-table--after-toggle-markup (&rest _)
  "Sync box-drawing table overlays after `markdown-toggle-markup-hiding'."
  (when (derived-mode-p 'markdown-mode)
    (if (bound-and-true-p markdown-hide-markup)
        (progn
          (my/markdown-table-render-buffer)
          (when (not buffer-read-only)
            (my/markdown-table--reveal-at-point)))
      (my/markdown-table--cleanup))))

(defun my/markdown-toggle-view-mode ()
  "Toggle between editable Markdown mode and read-only view mode."
  (interactive)
  (let* ((pos (point))
         (win (get-buffer-window (current-buffer)))
         (win-start (when win (window-start win))))
    (cond
     ((derived-mode-p 'gfm-view-mode)
      (gfm-mode)
      (message "✏️ Markdown 编辑模式 (按 C-c C-v 进入只读阅读)"))
     ((derived-mode-p 'markdown-view-mode)
      (markdown-mode)
      (message "✏️ Markdown 编辑模式 (按 C-c C-v 进入只读阅读)"))
     ((derived-mode-p 'gfm-mode)
      (gfm-view-mode)
      (message "📖 Markdown 只读阅读模式 (按 e 返回编辑)"))
     ((derived-mode-p 'markdown-mode)
      (markdown-view-mode)
      (message "📖 Markdown 只读阅读模式 (按 e 返回编辑)"))
     (t
      (user-error "Not in a Markdown buffer")))
    (goto-char (min pos (point-max)))
    (when (and win (window-live-p win) (eq (window-buffer win) (current-buffer)))
      (set-window-start win (min win-start (point-max)) t))))

(defun my/markdown-reading-setup ()
  "Configure clean, centered in-Emacs reading layout for Markdown buffers."
  (visual-line-mode 1)
  (display-line-numbers-mode 0)
  (when (fboundp 'visual-fill-column-mode)
    (setq-local visual-fill-column-center-text t
                visual-fill-column-width 120)
    (visual-fill-column-mode 1))
  ;; Prettify task list checkboxes safely without affecting code blocks
  (setq-local prettify-symbols-alist
              '(("[ ]" . ?☐)
                ("[x]" . ?☑)
                ("[X]" . ?☑))
              prettify-symbols-unprettify-at-point 'right-edge
              prettify-symbols-compose-predicate #'my/markdown-checkbox-prettify-p)
  (prettify-symbols-mode 1)
  ;; Non-destructive box-drawing table overlays + auto-reveal while editing
  (add-hook 'post-command-hook #'my/markdown-table--auto-reveal nil t)
  (add-hook 'window-configuration-change-hook #'my/markdown-table--on-window-change nil t)
  (add-hook 'change-major-mode-hook #'my/markdown-table--cleanup nil t)
  (add-hook 'after-revert-hook #'my/markdown-table-render-buffer nil t)
  (when (bound-and-true-p markdown-hide-markup)
    (my/markdown-table-render-buffer)))

(use-package markdown-mode
  :ensure nil
  :mode (("\\.md\\'" . gfm-mode)
         ("\\.markdown\\'" . gfm-mode))
  :init
  ;; Default to reading-first mode with hidden markup (`markdown-hide-markup' is buffer-local)
  (setq-default markdown-hide-markup t)
  (setq markdown-hide-markup-in-view-modes t
        markdown-header-scaling t
        markdown-header-scaling-values '(1.6 1.4 1.2 1.1 1.0 1.0)
        markdown-fontify-code-blocks-natively t
        markdown-fontify-whole-heading-line t
        markdown-enable-math t
        markdown-nested-imenu-heading-index t
        markdown-list-item-bullets '("•" "◦" "▪" "▸")
        markdown-max-image-size '(800 . 600)
        markdown-special-ctrl-a/e t
        markdown-command (or (executable-find "pandoc")
                             (executable-find "cmark-gfm")
                             (executable-find "markdown")
                             "markdown"))
  :hook
  (markdown-mode . my/markdown-reading-setup)
  :config
  ;; Ensure header face heights reflect scaling values explicitly
  (markdown-update-header-faces markdown-header-scaling markdown-header-scaling-values)
  ;; Remove dark block background from table rows so box-drawing borders stay clean
  (set-face-attribute 'markdown-table-face nil
                      :inherit 'default
                      :background 'unspecified
                      :extend nil)
  ;; Sync table overlays whenever `markdown-toggle-markup-hiding' is toggled
  (advice-add 'markdown-toggle-markup-hiding :after #'my/markdown-table--after-toggle-markup)
  ;; Extra fenced code block language mappings
  (let ((sv-mode (if (and (fboundp 'treesit-ready-p)
                          (treesit-ready-p 'systemverilog t)
                          (fboundp 'verilog-ts-mode))
                     'verilog-ts-mode
                   'verilog-mode)))
    (dolist (pair `(("sv" . ,sv-mode)
                    ("systemverilog" . ,sv-mode)
                    ("zsh" . sh-mode)))
      (add-to-list 'markdown-code-lang-modes pair)))
  :bind
  (:map markdown-mode-map
        ("C-c C-v" . my/markdown-toggle-view-mode)
        ("C-c C-r" . markdown-toggle-markup-hiding))
  (:map markdown-view-mode-map
        ("e" . my/markdown-toggle-view-mode)
        ("j" . next-line)
        ("k" . previous-line)
        ("t" . markdown-toggle-markup-hiding)
        ("i" . markdown-toggle-inline-images)
        ("o" . imenu-list-smart-toggle)))

(provide 'init-markdown)
;;; init-markdown.el ends here
