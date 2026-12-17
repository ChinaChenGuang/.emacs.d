;;; init-shell.el --- Shell scripting (Bash & CSH/TCSH) -*- lexical-binding: t -*-

;; ----------------------------------------------------------------------
;; Shell Script Mode (sh-mode / bash-ts-mode)
;; ----------------------------------------------------------------------
;; Emacs 原生 sh-mode 虽能识别 .csh / .tcsh 或 #!/bin/tcsh，但对 CSH/TCSH
;; 仅提供简陋的 `sh-basic-indent-line'（会退化成 TAB 累加空格、换行往行中
;; 插入缩进、不支持反斜杠续行与 switch/else 分支）。本模块为 CSH/TCSH 提供
;; 完整的纯 Elisp 缩进引擎，同时统一 Bash/SH 的缩进宽度与空格风格。

(require 'cl-lib)
(require 'subr-x)

(use-package sh-script
  :ensure nil
  :defer t
  :config
  (setq sh-basic-offset 2))

(defconst my/csh--open-re
  "\\`\\(?:if\\b.*\\bthen\\b[ \t]*\\'\\|foreach\\b\\|while\\b\\|switch\\b\\)"
  "Regexp matching a trimmed, comment-free CSH/TCSH block-opening statement.")

(defconst my/csh--else-re
  "\\`else\\b"
  "Regexp matching a trimmed, comment-free CSH/TCSH `else' or `else if' line.")

(defconst my/csh--case-re
  "\\`\\(?:case\\b.*:\\|default[ \t]*:\\)"
  "Regexp matching a trimmed, comment-free CSH/TCSH `case' or `default' label.")

(defconst my/csh--close-re
  "\\`\\(?:endif\\|endsw\\|endforeach\\|endwhile\\|end\\)\\b"
  "Regexp matching a trimmed, comment-free CSH/TCSH block-closing statement.")

(defun my/csh--strip-comment (str)
  "Return STR without trailing unquoted `#...' comment."
  (let ((len (length str))
        (i 0)
        (quote-char nil)
        (escaped nil)
        (comment-pos nil))
    (while (and (< i len) (not comment-pos))
      (let ((ch (aref str i)))
        (cond
         (escaped
          (setq escaped nil))
         ((eq ch ?\\)
          (unless (eq quote-char ?\')
            (setq escaped t)))
         (quote-char
          (when (eq ch quote-char)
            (setq quote-char nil)))
         ((or (eq ch ?\") (eq ch ?\'))
          (setq quote-char ch))
         ((eq ch ?#)
          (setq comment-pos i))))
      (setq i (1+ i)))
    (if comment-pos
        (substring str 0 comment-pos)
      str)))

(defun my/csh--line-continues-p (pos)
  "Return non-nil if the line at POS continues onto the next line with `\\'."
  (save-excursion
    (goto-char pos)
    (let ((line (buffer-substring-no-properties
                 (line-beginning-position) (line-end-position))))
      (unless (string-match-p "\\`[ \t]*#" line)
        (let ((trimmed (replace-regexp-in-string "[ \t]+\\'" "" line)))
          (when (string-match "\\(\\\\+\\)\\'" trimmed)
            (cl-oddp (- (match-end 1) (match-beginning 1)))))))))

(defun my/csh--statement-start-bol (pos)
  "Return the beginning-of-line position of the logical statement containing POS."
  (save-excursion
    (goto-char pos)
    (beginning-of-line)
    (while (and (not (bobp))
                (save-excursion
                  (forward-line -1)
                  (my/csh--line-continues-p (point))))
      (forward-line -1))
    (point)))

(defun my/csh--logical-statement-text (start-bol end-eol)
  "Return trimmed comment-free logical statement text from START-BOL to END-EOL."
  (save-excursion
    (goto-char start-bol)
    (let (parts)
      (while (<= (point) end-eol)
        (let* ((l-beg (line-beginning-position))
               (l-end (min end-eol (line-end-position)))
               (raw (buffer-substring-no-properties l-beg l-end))
               (no-comment (my/csh--strip-comment raw))
               (no-cont (if (< l-end end-eol)
                            (replace-regexp-in-string "[ \t]*\\\\[ \t]*\\'" "" no-comment)
                          no-comment))
               (trimmed (string-trim no-cont)))
          (unless (string-empty-p trimmed)
            (push trimmed parts)))
        (when (not (zerop (forward-line 1)))
          (goto-char (1+ end-eol))))
      (mapconcat #'identity (nreverse parts) " "))))

(defun my/csh-indent-line ()
  "Indent the current CSH/TCSH line."
  (interactive)
  (let* ((bol (line-beginning-position))
         (raw (buffer-substring-no-properties bol (line-end-position)))
         (code (string-trim (my/csh--strip-comment raw)))
         (ppss (syntax-ppss bol))
         (paren (car ppss))
         (open-paren-pos (nth 1 ppss))
         (stmt-start (my/csh--statement-start-bol bol))
         (offset-step (or (bound-and-true-p sh-basic-offset) 2))
         (indent 0))
    (cond
     ;; 1. Closing parenthesis aligns with the line that opened it.
     ((and (> paren 0) open-paren-pos (string-prefix-p ")" code))
      (setq indent (save-excursion
                     (goto-char open-paren-pos)
                     (current-indentation))))
     ;; 2. Backslash continuation line indents one level from its statement start.
     ((< stmt-start bol)
      (setq indent (+ (save-excursion
                        (goto-char stmt-start)
                        (current-indentation))
                      offset-step)))
     ;; 3. Non-closing line inside parentheses indents one level from opener line.
     ((> paren 0)
      (setq indent (+ (if open-paren-pos
                          (save-excursion
                            (goto-char open-paren-pos)
                            (current-indentation))
                        0)
                      offset-step)))
     ;; 4. Block-level statement indentation via backward logical-statement scan.
     (t
      (let ((cur-kind (cond
                       ((string-match-p "\\`endsw\\b" code) 'close-switch)
                       ((string-match-p my/csh--close-re code) 'close)
                       ((string-match-p my/csh--else-re code) 'else)
                       ((string-match-p my/csh--case-re code) 'case)
                       (t 'normal)))
            (depth 0)
            (found nil))
        (save-excursion
          (goto-char bol)
          (while (and (not found) (zerop (forward-line -1)))
            (let* ((p-raw (buffer-substring-no-properties
                           (line-beginning-position) (line-end-position)))
                   (p-code (string-trim (my/csh--strip-comment p-raw))))
              (unless (string-empty-p p-code)
                (let* ((prev-start (my/csh--statement-start-bol (point)))
                       (prev-text (my/csh--logical-statement-text
                                   prev-start (line-end-position)))
                       (prev-indent (save-excursion
                                      (goto-char prev-start)
                                      (current-indentation))))
                  (goto-char prev-start)
                  (cond
                   ((string-match-p my/csh--close-re prev-text)
                    (setq depth (1+ depth)))
                   ((string-match-p my/csh--open-re prev-text)
                    (if (> depth 0)
                        (setq depth (1- depth))
                      (setq indent (if (memq cur-kind '(close close-switch else))
                                       prev-indent
                                     (+ prev-indent offset-step))
                            found t)))
                   ((string-match-p my/csh--else-re prev-text)
                    (when (= depth 0)
                      (cond
                       ((eq cur-kind 'normal)
                        (setq indent (+ prev-indent offset-step)
                              found t))
                       ((memq cur-kind '(else close))
                        (setq indent prev-indent
                              found t)))))
                   ((string-match-p my/csh--case-re prev-text)
                    (when (and (= depth 0) (eq cur-kind 'normal))
                      (setq indent (+ prev-indent offset-step)
                            found t))))))))))))
    ;; Apply indentation cleanly without ever inserting spaces mid-line.
    (let ((offset (- (point-max) (point))))
      (indent-line-to indent)
      (when (> (- (point-max) offset) (point))
        (goto-char (- (point-max) offset))))))

(defun my/sh-mode-setup ()
  "Hook for shell scripts: configure CSH/TCSH custom indentation and spaces."
  (setq-local indent-tabs-mode nil)
  (setq-local tab-width 2)
  (setq-local sh-basic-offset 2)
  (when (or (memq (bound-and-true-p sh-shell) '(csh tcsh))
            (and buffer-file-name
                 (string-match-p "\\.[tc]*csh\\(rc\\)?\\'" buffer-file-name))
            (save-excursion
              (goto-char (point-min))
              (looking-at-p "#![ \t]*/.*\\b[tc]?csh\\b")))
    ;; NO-QUERY=t, INSERT-FLAG=nil：仅在尚未识别为 csh/tcsh 时设置语法类型，不改写 shebang
    (unless (memq (bound-and-true-p sh-shell) '(csh tcsh))
      (sh-set-shell "tcsh" t nil))
    (setq-local indent-line-function #'my/csh-indent-line)
    (electric-indent-local-mode 1)))

(add-hook 'sh-mode-hook #'my/sh-mode-setup)
(add-hook 'bash-ts-mode-hook #'my/sh-mode-setup)
(add-hook 'sh-set-shell-hook #'my/sh-mode-setup)

(provide 'init-shell)
;;; init-shell.el ends here
