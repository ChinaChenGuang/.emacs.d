;;; init-proxy.el --- On-Demand Network Proxy & Diagnostics -*- lexical-binding: t -*-
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;
;; Network Proxy Configuration & Status Monitor
;;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(defgroup my-proxy nil
  "Proxy configuration group."
  :group 'external)

(defcustom my-proxy-host "127.0.0.1"
  "Host address for the proxy server."
  :type 'string
  :group 'my-proxy)

(defcustom my-proxy-port "7897"
  "HTTP/SOCKS5 port for the proxy server."
  :type 'string
  :group 'my-proxy)

;; Modeline indicator: stays empty when OFF to keep narrow terminal modelines clean
(defvar my/proxy-mode-line-string ""
  "String displayed in the mode line when proxy is active.")

(unless (member '(:eval my/proxy-mode-line-string) global-mode-string)
  (add-to-list 'global-mode-string '(:eval my/proxy-mode-line-string) t))

(defun my/update-proxy-modeline (status &optional latency)
  "Update the modeline string based on STATUS and optional LATENCY."
  (setq my/proxy-mode-line-string
        (if (string= status "ON")
            (propertize
             (if latency
                 (format " [Proxy: ON | %dms]" (round (* latency 1000)))
               " [Proxy: ON]")
             'face '(:foreground "#b8bb26" :weight bold))
          "")))

(defun my/proxy-http-url ()
  "Return `HOST:PORT' string for proxy."
  (concat my-proxy-host ":" my-proxy-port))

(defun my/enable-proxy ()
  "Enable HTTP/HTTPS/SOCKS5 proxy for Emacs and subprocesses."
  (interactive)
  (let ((proxy (my/proxy-http-url)))
    (setq url-proxy-services
          `(("http"     . ,proxy)
            ("https"    . ,proxy)
            ("no_proxy" . "localhost,127.0.0.1,.local,::1")))
    (dolist (var '("http_proxy" "HTTP_PROXY" "https_proxy" "HTTPS_PROXY"))
      (setenv var (concat "http://" proxy)))
    (dolist (var '("all_proxy" "ALL_PROXY"))
      (setenv var (concat "socks5://" proxy)))
    (my/update-proxy-modeline "ON")
    (my/proxy-check-latency)
    (message "Network Proxy ENABLED: %s" proxy)))

(defun my/disable-proxy ()
  "Disable network proxy for Emacs and subprocesses."
  (interactive)
  (setq url-proxy-services nil)
  (dolist (var '("http_proxy" "HTTP_PROXY" "https_proxy" "HTTPS_PROXY" "all_proxy" "ALL_PROXY"))
    (setenv var nil))
  (my/update-proxy-modeline "OFF")
  (message "Network Proxy DISABLED."))

(defun my/toggle-proxy ()
  "Toggle network proxy settings."
  (interactive)
  (if url-proxy-services
      (my/disable-proxy)
    (my/enable-proxy)))

(defun my/proxy-check-latency ()
  "Asynchronously check latency to Google when proxy is enabled."
  (interactive)
  (if url-proxy-services
      (let ((url "http://www.google.com/generate_204")
            (start (float-time)))
        (url-retrieve
         url
         (lambda (status start-time)
           (unless (plist-get status :error)
             (my/update-proxy-modeline "ON" (- (float-time) start-time)))
           (when (buffer-live-p (current-buffer))
             (kill-buffer (current-buffer))))
         (list start)
         t))
    (message "Proxy is OFF. Press C-c x to enable proxy first.")))

(defun my/proxy-speed-test ()
  "Test connection speed by downloading a small asset."
  (interactive)
  (let* ((url (if url-proxy-services
                  "https://www.google.com/images/branding/googlelogo/2x/googlelogo_color_92x30dp.png"
                "https://mirrors.tuna.tsinghua.edu.cn/static/img/logo-small.png"))
         (start-time (float-time)))
    (message "Testing speed... Downloading from %s" (if url-proxy-services "Google" "Tsinghua"))
    (url-retrieve
     url
     (lambda (status start)
       (let ((end-time (float-time))
             (size (buffer-size)))
         (when (buffer-live-p (current-buffer))
           (kill-buffer (current-buffer)))
         (if (plist-get status :error)
             (message "Speed Test Failed: %s" (plist-get status :error))
           (let* ((duration (max 0.001 (- end-time start)))
                  (speed-kb (/ (/ size 1024.0) duration)))
             (message "Download Complete: %.2f KB in %.2fs (Speed: %.2f KB/s)"
                      (/ size 1024.0) duration speed-kb)
             (when url-proxy-services
               (my/update-proxy-modeline "ON" duration))))))
     (list start-time)
     t)))

(defun my/test-archives-latency ()
  "Test connection latency to all configured package archives."
  (interactive)
  (require 'package)
  (message "Starting latency test for package archives...")
  (dolist (archive package-archives)
    (let* ((name (car archive))
           (url (cdr archive))
           (start-time (float-time)))
      (url-retrieve
       url
       (lambda (status name url start)
         (let ((latency (- (float-time) start)))
           (when (buffer-live-p (current-buffer))
             (kill-buffer (current-buffer)))
           (if (plist-get status :error)
               (message "[%s] Connection Failed: %s" name (plist-get status :error))
             (message "[%s] Latency: %.3fs (%s)" name latency url))))
       (list name url start-time)
       t))))

(global-set-key (kbd "C-c x") #'my/toggle-proxy)

(provide 'init-proxy)
;;; init-proxy.el ends here
