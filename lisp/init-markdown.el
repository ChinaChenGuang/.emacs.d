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

(defvar-local my/markdown-table--last-state nil
  "Last `(WIDTH GUI-P TEXT-SCALE)' state used by `my/markdown-table-render-buffer'.")

(defun my/markdown-table--display-frame ()
  "Return a frame displaying the current buffer, or the selected frame."
  (if-let* ((win (or (get-buffer-window (current-buffer) nil)
                     (get-buffer-window (current-buffer) 'visible))))
      (window-frame win)
    (selected-frame)))

(defun my/markdown-table--unescape-pipes (s)
  "Replace GFM escaped pipes `\\|' in S with literal `|'."
  (replace-regexp-in-string "\\\\|" "|" s t t))

(defun my/markdown-table--target-width ()
  "Return safe target character width for rendered tables in current buffer."
  (let* ((win (or (get-buffer-window (current-buffer) nil)
                  (get-buffer-window (current-buffer) 'visible)))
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

(defun my/markdown-table--pixel-width (str)
  "Return pixel width of STR, respecting buffer face remappings on Emacs 30+."
  (if (>= emacs-major-version 30)
      (string-pixel-width str (current-buffer))
    (string-pixel-width str)))

(defun my/markdown-table--col-pixel-bounds (indent col-widths)
  "Return a list of `(START-PX . BAR-PX)' pixel bounds for COL-WIDTHS.
Must be called with the target GUI frame selected."
  (let ((prefix (propertize (concat indent "┌") 'face 'markdown-markup-face))
        (num-cols (length col-widths))
        (i 0)
        bounds)
    (dolist (w col-widths)
      (let ((start-px (my/markdown-table--pixel-width prefix)))
        (setq prefix (concat prefix
                             (propertize (make-string (+ w 2) ?─)
                                         'face 'markdown-markup-face)))
        (let ((bar-px (my/markdown-table--pixel-width prefix)))
          (setq prefix (concat prefix
                               (propertize (if (= i (1- num-cols)) "┐" "┬")
                                           'face 'markdown-markup-face)))
          (push (cons start-px bar-px) bounds)))
      (setq i (1+ i)))
    (nreverse bounds)))

(defun my/markdown-table--format-row (indent cells col-widths aligns &optional header-p col-px-specs sp-px)
  "Format CELLS with COL-WIDTHS and ALIGNS into box-drawn visual lines.
When COL-PX-SPECS is non-nil (GUI pixel-aligned mode), emit `:align-to'
pixel stretches using each column's `(START-PX . BAR-PX)' bounds and
SP-PX (pixel width of a single space)."
  (let* ((markdown-table-wrap--strip-markup t)
         (num-cols (length col-widths))
         (padded (append cells (make-list (max 0 (- num-cols (length cells))) "")))
         (space-px (if (and sp-px (> sp-px 0)) sp-px 1))
         (px-specs (or col-px-specs (make-list num-cols nil)))
         (styled-cols
          (cl-mapcar
           (lambda (cell w px-spec)
             (let* ((wrap-w w)
                    (lines (mapcar (lambda (l) (my/markdown-table--style-cell-line l header-p))
                                   (markdown-table-wrap-cell (or cell "") wrap-w))))
               ;; Guard against CJK/fallback fonts pushing past column pixel bounds in GUI
               (when (and px-spec (fboundp 'string-pixel-width))
                 (let ((target-px (max space-px (- (- (cdr px-spec) (car px-spec)) (* 2 space-px))))
                       (max-px (apply #'max 0 (mapcar #'my/markdown-table--pixel-width lines)))
                       (iter 0))
                   (while (and (< iter 4) (> wrap-w 2) (> max-px target-px))
                     (let ((excess (max 1 (ceiling (/ (- max-px target-px) (float space-px))))))
                       (setq wrap-w (max 2 (- wrap-w excess))
                             lines (mapcar (lambda (l) (my/markdown-table--style-cell-line l header-p))
                                           (markdown-table-wrap-cell (or cell "") wrap-w))
                             max-px (apply #'max 0 (mapcar #'my/markdown-table--pixel-width lines))
                             iter (1+ iter))))))
               lines))
           padded col-widths px-specs))
         (max-h (apply #'max 1 (mapcar #'length styled-cols)))
         (vbar (propertize "│" 'face 'markdown-markup-face))
         out-lines)
    (dotimes (line-idx max-h)
      (let ((segs (list vbar indent)))
        (dotimes (col-idx num-cols)
          (let* ((w (nth col-idx col-widths))
                 (align (nth col-idx aligns))
                 (s (or (nth line-idx (nth col-idx styled-cols)) ""))
                 (vis-w (if (fboundp 'markdown-table-wrap--display-width)
                            (markdown-table-wrap--display-width s)
                          (string-width s)))
                 (pad (max 0 (- w vis-w))))
            (if col-px-specs
                (let* ((px-spec (nth col-idx col-px-specs))
                       (start-px (car px-spec))
                       (bar-px (cdr px-spec)))
                  (if (string-empty-p s)
                      (push (propertize (make-string (+ w 2) ?\s)
                                        'display (list 'space :align-to (list bar-px)))
                            segs)
                    (let* ((s-px (my/markdown-table--pixel-width s))
                           (target-px (max 0 (- (- bar-px start-px) (* 2 space-px))))
                           (left-sp
                            (pcase align
                              ('right
                               (let ((left-x (max (+ start-px space-px)
                                                  (- bar-px space-px s-px))))
                                 (propertize (make-string (1+ pad) ?\s)
                                             'display (list 'space :align-to (list left-x)))))
                              ('center
                               (let ((left-x (+ start-px space-px
                                                (/ (max 0 (- target-px s-px)) 2))))
                                 (propertize (make-string (1+ (/ pad 2)) ?\s)
                                             'display (list 'space :align-to (list left-x)))))
                              (_ " ")))
                           (right-sp
                            (pcase align
                              ('right
                               (propertize " " 'display (list 'space :align-to (list bar-px))))
                              ('center
                               (propertize (make-string (1+ (- pad (/ pad 2))) ?\s)
                                           'display (list 'space :align-to (list bar-px))))
                              (_
                               (propertize (make-string (1+ pad) ?\s)
                                           'display (list 'space :align-to (list bar-px)))))))
                      (push left-sp segs)
                      (push s segs)
                      (push right-sp segs))))
              (let ((left-sp (pcase align
                               ('right (make-string (1+ pad) ?\s))
                               ('center (make-string (1+ (/ pad 2)) ?\s))
                               (_ " ")))
                    (right-sp (pcase align
                                ('right " ")
                                ('center (make-string (1+ (- pad (/ pad 2))) ?\s))
                                (_ (make-string (1+ pad) ?\s)))))
                (push left-sp segs)
                (push s segs)
                (push right-sp segs)))
            (push vbar segs)))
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

(defun my/markdown-table--on-modify (ov after-p _beg _end &optional _len)
  "Reveal the raw Markdown table when its text is edited."
  (when after-p
    (let ((inhibit-modification-hooks t))
      (when-let* ((bounds (overlay-get ov 'my-md-table-bounds))
                  (mb (car bounds))
                  (me (cdr bounds))
                  (tbeg (and (markerp mb) (marker-buffer mb) (marker-position mb)))
                  (tend (and (markerp me) (marker-buffer me) (marker-position me))))
        (my/markdown-table--detach-bounds my/markdown-table--revealed-bounds)
        (let ((new-bounds (cons (copy-marker tbeg nil) (copy-marker tend t))))
          (my/markdown-table-clear-overlays tbeg tend)
          (setq my/markdown-table--revealed-bounds new-bounds))))))

(defun my/markdown-table--make-overlay (beg end bounds)
  "Create a box-drawing table overlay on BEG..END sharing BOUNDS."
  (let ((ov (make-overlay beg end)))
    (overlay-put ov 'my-md-table t)
    (overlay-put ov 'my-md-table-bounds bounds)
    (overlay-put ov 'evaporate t)
    (overlay-put ov 'modification-hooks (list #'my/markdown-table--on-modify))
    (overlay-put ov 'insert-in-front-hooks (list #'my/markdown-table--on-modify))
    (overlay-put ov 'insert-behind-hooks (list #'my/markdown-table--on-modify))
    ov))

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
        (let* ((frame (my/markdown-table--display-frame))
               (gui-p (display-graphic-p frame))
               (px-p (and gui-p (fboundp 'string-pixel-width)))
               (indent (save-excursion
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
               (rendered-pair
                (if px-p
                    (with-selected-frame frame
                      (let ((col-px-specs (my/markdown-table--col-pixel-bounds indent col-widths))
                            (sp-px (max 1 (my/markdown-table--pixel-width " "))))
                        (cons
                         (my/markdown-table--format-row
                          indent headers col-widths aligns t col-px-specs sp-px)
                         (mapcar (lambda (row)
                                   (my/markdown-table--format-row
                                    indent row col-widths aligns nil col-px-specs sp-px))
                                 rows))))
                  (cons
                   (my/markdown-table--format-row indent headers col-widths aligns t)
                   (mapcar (lambda (row)
                             (my/markdown-table--format-row indent row col-widths aligns nil))
                           rows))))
               (rendered-header (car rendered-pair))
               (rendered-rows (cdr rendered-pair))
               (wrapped-p (cl-some (lambda (s) (string-search "\n" s)) rendered-rows))
               (bounds (cons (copy-marker beg nil) (copy-marker end t)))
               (row-idx 0))
          (my/markdown-table-clear-overlays beg end)
          (save-excursion
            (goto-char beg)
            ;; Line 1: header (use display "" + after-string so nested :align-to works)
            (let ((ov (my/markdown-table--make-overlay
                       (line-beginning-position) (line-end-position) bounds)))
              (overlay-put ov 'before-string (concat top-border "\n"))
              (overlay-put ov 'display "")
              (overlay-put ov 'after-string rendered-header))
            ;; Line 2: separator
            (when (zerop (forward-line 1))
              (let ((ov (my/markdown-table--make-overlay
                         (line-beginning-position) (line-end-position) bounds)))
                (overlay-put ov 'display "")
                (overlay-put ov 'after-string
                             (if (null rendered-rows)
                                 (concat mid-border "\n" bot-border)
                               mid-border))))
            ;; Lines 3..N: data rows
            (let ((total-rows (length rendered-rows)))
              (while (and (< row-idx total-rows)
                          (zerop (forward-line 1))
                          (<= (point) end))
                (let* ((row-str (nth row-idx rendered-rows))
                       (ov (my/markdown-table--make-overlay
                            (line-beginning-position) (line-end-position) bounds)))
                  (when (and wrapped-p (> row-idx 0))
                    (overlay-put ov 'before-string (concat mid-border "\n")))
                  (overlay-put ov 'display "")
                  (overlay-put ov 'after-string
                               (if (= row-idx (1- total-rows))
                                   (concat row-str "\n" bot-border)
                                 row-str)))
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
      (let* ((gui-p (display-graphic-p (my/markdown-table--display-frame)))
             (scale (if (boundp 'text-scale-mode-amount) text-scale-mode-amount 0)))
        (setq my/markdown-table--last-state (list width gui-p scale))))))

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
    (my/markdown-table--detach-bounds my/markdown-table--revealed-bounds)
    (let ((new-bounds (cons (copy-marker tbeg nil) (copy-marker tend t))))
      (my/markdown-table-clear-overlays tbeg tend)
      (setq my/markdown-table--revealed-bounds new-bounds))))

(defun my/markdown-table-toggle ()
  "Toggle rendered box-drawing view for the Markdown table at point."
  (interactive)
  (cond
   ((cl-find-if (lambda (o) (overlay-get o 'my-md-table))
                (overlays-in (line-beginning-position)
                             (min (point-max) (1+ (line-end-position)))))
    (my/markdown-table--reveal-at-point))
   ((save-excursion
      (beginning-of-line)
      (looking-at-p "^[ \t]*|"))
    (when my/markdown-table--revealed-bounds
      (my/markdown-table--detach-bounds my/markdown-table--revealed-bounds)
      (setq my/markdown-table--revealed-bounds nil))
    (let ((bounds (my/markdown-table--expand-table-bounds (point) (point))))
      (my/markdown-table-render-buffer (car bounds) (cdr bounds))))
   (t
    (my/markdown-table-render-buffer))))

(defun my/markdown-table--auto-reveal ()
  "Re-render a revealed table once point leaves it.
Cursor movement alone keeps rendered tables intact; raw source is
revealed when editing inside a table or via `my/markdown-table-toggle'."
  (when (and (not buffer-read-only)
             (bound-and-true-p markdown-hide-markup)
             (consp my/markdown-table--revealed-bounds)
             (marker-buffer (car my/markdown-table--revealed-bounds))
             (marker-buffer (cdr my/markdown-table--revealed-bounds)))
    (let ((pt (point))
          (rbeg (marker-position (car my/markdown-table--revealed-bounds)))
          (rend (marker-position (cdr my/markdown-table--revealed-bounds))))
      (unless (and (<= rbeg pt) (<= pt rend))
        (let ((expanded (my/markdown-table--expand-table-bounds rbeg rend)))
          (my/markdown-table--detach-bounds my/markdown-table--revealed-bounds)
          (setq my/markdown-table--revealed-bounds nil)
          (my/markdown-table-render-buffer (car expanded) (cdr expanded)))))))

(defun my/markdown-table--on-window-change ()
  "Re-render Markdown tables when width, frame type, or text scale changes."
  (when (bound-and-true-p markdown-hide-markup)
    (let ((state (list (my/markdown-table--target-width)
                       (display-graphic-p (my/markdown-table--display-frame))
                       (if (boundp 'text-scale-mode-amount) text-scale-mode-amount 0))))
      (unless (equal state my/markdown-table--last-state)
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
        my/markdown-table--last-state nil)
  (my/markdown-table-clear-overlays))

(defun my/markdown-table--after-toggle-markup (&rest _)
  "Sync box-drawing table overlays after `markdown-toggle-markup-hiding'."
  (when (derived-mode-p 'markdown-mode)
    (if (bound-and-true-p markdown-hide-markup)
        (progn
          (my/markdown-table--detach-bounds my/markdown-table--revealed-bounds)
          (setq my/markdown-table--revealed-bounds nil)
          (my/markdown-table-render-buffer))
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
  (add-hook 'text-scale-mode-hook #'my/markdown-table--on-window-change nil t)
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
        ("C-c C-r" . markdown-toggle-markup-hiding)
        ("C-c C-x C-k" . my/markdown-table-toggle))
  (:map markdown-view-mode-map
        ("e" . my/markdown-toggle-view-mode)
        ("j" . next-line)
        ("k" . previous-line)
        ("t" . markdown-toggle-markup-hiding)
        ("i" . markdown-toggle-inline-images)
        ("o" . imenu-list-smart-toggle)))

(provide 'init-markdown)
;;; init-markdown.el ends here
