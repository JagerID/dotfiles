;;; init.el --- Personal configuration -*- lexical-binding: t; -*-

(defvar my/state-directory
  (expand-file-name "emacs-new/" (xdg-state-home))
  "Directory for persistent Emacs state.")

(let ((backups (expand-file-name "backups/" my/state-directory))
      (autosaves (expand-file-name "auto-save/" my/state-directory)))
  (with-file-modes #o700
    (make-directory backups t)
    (make-directory autosaves t))
  (setq backup-directory-alist `(("." . ,backups))
        auto-save-file-name-transforms `((".*" ,autosaves t))
        auto-save-list-file-prefix (expand-file-name ".saves-" autosaves)))

(setq custom-file (expand-file-name "custom.el" my/state-directory)
      savehist-file (expand-file-name "history" my/state-directory))
(load custom-file 'noerror 'nomessage)
(require 'savehist)
(add-to-list 'savehist-additional-variables 'search-ring)
(add-to-list 'savehist-additional-variables 'regexp-search-ring)
(savehist-mode 1)

(setq recentf-save-file (expand-file-name "recentf" my/state-directory)
      recentf-max-saved-items 100
      save-place-file (expand-file-name "places" my/state-directory))
(recentf-mode 1)
(save-place-mode 1)

(global-auto-revert-mode 1)

(defun my/clean-code-on-save ()
  "Remove trailing whitespace when saving this code buffer."
  (setq-local delete-trailing-lines nil)
  (add-hook 'before-save-hook #'delete-trailing-whitespace nil t))

(add-hook 'prog-mode-hook #'my/clean-code-on-save)

(setq inhibit-startup-screen t
      initial-scratch-message nil
      initial-major-mode 'org-mode)

(require 'package)
(add-to-list 'package-archives '("melpa" . "https://melpa.org/packages/") t)

(use-package vertico
  :ensure t
  :custom
  (vertico-count 10)
  (vertico-cycle t)
  :config
  (vertico-mode 1))

(use-package orderless
  :ensure t
  :custom
  (completion-styles '(orderless basic))
  (completion-category-defaults nil)
  (completion-category-overrides '((file (styles basic partial-completion)))))

(use-package marginalia
  :ensure t
  :config
  (marginalia-mode 1))

(defun my/git-root (&optional _may-prompt)
  "Return the workspace root or the nearest Git root."
  (or (my/workspace-root)
      (locate-dominating-file (file-truename default-directory) ".git")))

(use-package consult
  :ensure t
  :bind (("C-f" . consult-line)
         ("C-S-f" . consult-ripgrep)
         ("C-p" . consult-fd)
         ("M-y" . consult-yank-pop)
         ("C-c i" . consult-imenu)
         ("C-S-o" . consult-outline))
  :config
  (setq consult-project-function #'my/git-root
        consult-fd-args "fd --full-path --color=never --type f --hidden --exclude .git")
  (unless (string-match-p "--hidden" consult-ripgrep-args)
    (setq consult-ripgrep-args
          (concat consult-ripgrep-args " --hidden --glob !.git"))))

(use-package nerd-icons
  :ensure t
  :custom (nerd-icons-font-family "Iosevka Nerd Font Mono"))

(use-package dirvish
  :ensure t
  :custom (dirvish-attributes '(nerd-icons file-size))
  :bind ("C-c f" . dirvish)
  :init
  (dirvish-override-dired-mode 1))

(require 'tab-bar)
(setq tab-bar-show 1
      tab-bar-close-button-show nil
      tab-bar-new-button-show nil
      tab-bar-new-tab-choice "*scratch*")
(setopt tab-bar-select-tab-modifiers '(meta))
(tab-bar-mode 1)

(defun my/workspace-root ()
  "Return the current tab's project directory, if any."
  (alist-get 'my/root (assq 'current-tab (tab-bar-tabs))))

(defun my/open-workspace (directory)
  "Select the tab for DIRECTORY or create one with Dirvish."
  (let* ((root (file-name-as-directory (file-truename directory)))
         (index (seq-position (tab-bar-tabs) root
                              (lambda (tab path)
                                (equal (alist-get 'my/root tab) path)))))
    (if index
        (tab-bar-select-tab (1+ index))
      (tab-bar-new-tab)
      (let ((tab (assq 'current-tab (tab-bar-tabs)))
            (name (file-name-nondirectory (directory-file-name root))))
        (setf (alist-get 'my/root (cdr tab)) root)
        (tab-bar-rename-tab
         (if (seq-some (lambda (other) (equal (alist-get 'name other) name))
                       (tab-bar-tabs))
             (abbreviate-file-name (directory-file-name root))
           name)))
      (let ((dirvish-reuse-session nil))
        (dirvish root)))))

(defun my/workspace-buffer ()
  "Switch to a file buffer belonging to the current workspace."
  (interactive)
  (let ((root (my/git-root)))
    (unless root (user-error "No project in this tab"))
    (let ((names (cl-loop for buffer in (buffer-list)
                          for file = (buffer-file-name buffer)
                          when (and file (not (file-remote-p file))
                                    (file-in-directory-p file root))
                          collect (buffer-name buffer))))
      (unless names (user-error "No open files in this project"))
      (switch-to-buffer (completing-read "Project buffer: " names nil t)))))

(keymap-global-set "C-c b" #'my/workspace-buffer)
(keymap-global-set "C-<tab>" #'tab-bar-switch-to-next-tab)
(keymap-global-set "C-S-<tab>" #'tab-bar-switch-to-prev-tab)
(keymap-global-set "C-<backtab>" #'tab-bar-switch-to-prev-tab)
(keymap-global-set "C-<iso-lefttab>" #'tab-bar-switch-to-prev-tab)
(keymap-global-set "C-S-w" #'tab-bar-close-tab)

(require 'desktop)
(setq desktop-path (list my/state-directory)
      desktop-save t
      desktop-load-locked-desktop 'check-pid
      desktop-restore-frames t
      desktop-restore-reuses-frames t
      desktop-restore-in-current-display t
      desktop-auto-save-timeout 60)
(add-hook 'desktop-not-loaded-hook #'desktop-save-mode-off)

(defun my/restore-client-workspaces ()
  "Read the desktop when the first client frame becomes available."
  (unless (or desktop-save-mode (eq (selected-frame) terminal-frame))
    (desktop-save-mode 1)
    (desktop-read my/state-directory)))

(defun my/workspace-frame-p (frame)
  "Return non-nil for a top-level user frame of the daemon."
  (and (not (eq frame terminal-frame))
       (not (frame-parent frame))
       (not (frame-parameter frame 'tooltip))
       (not (frame-parameter frame 'desktop-dont-save))))

(defun my/save-client-workspaces (frame)
  "Save the desktop before deleting the last client FRAME."
  (when (and desktop-save-mode desktop-dirname
             (my/workspace-frame-p frame)
             (not (seq-some #'my/workspace-frame-p (remq frame (frame-list)))))
    (with-selected-frame frame
      (desktop-save desktop-dirname t)
      (desktop-save-mode -1))))

(if (daemonp)
    (progn
      (add-hook 'server-after-make-frame-hook #'my/restore-client-workspaces)
      (add-hook 'delete-frame-functions #'my/save-client-workspaces))
  (desktop-save-mode 1))

(defvar my/project-directories '("~/dev/" "~/dotfiles/")
  "Local directories to search for Git repositories.")

(defun my/switch-project ()
  "Select a Git repository and switch to its workspace."
  (interactive)
  (let* ((default-directory (expand-file-name "~/"))
         (dirs (seq-filter #'file-directory-p
                           (mapcar #'expand-file-name my/project-directories)))
         (markers (and dirs
                       (apply #'process-lines "fd" "--hidden" "--no-ignore"
                              "--prune" "--exclude" "node_modules"
                              "^\\.git$" dirs)))
         (roots (mapcar (lambda (path)
                          (abbreviate-file-name
                           (file-name-directory (directory-file-name path))))
                        markers)))
    (unless roots (user-error "No Git repositories found"))
    (my/open-workspace (completing-read "Project: " roots nil t))))

(keymap-global-set "C-S-p" #'my/switch-project)

(use-package embark
  :ensure t
  :bind ("C-." . embark-act))

(use-package embark-consult
  :ensure t
  :after (embark consult)
  :hook (embark-collect-mode . consult-preview-at-point-mode))

(which-key-mode 1)

(use-package breadcrumb
  :ensure t
  :hook (prog-mode . breadcrumb-local-mode))

(winner-mode 1)
(repeat-mode 1)

(use-package doom-themes
  :ensure t
  :demand t
  :config
  (setq doom-themes-enable-bold t
        doom-themes-enable-italic t))

(setq modus-operandi-palette-overrides
      '((bg-main "#eff1f5")
        (bg-dim "#e6e9ef")
        (fg-main "#303446")
        (fg-dim "#626880")
        (fg-link "#1e66f5")
        (fg-link-visited "#8839ef")
        (underline-link fg-link)
        (bg-region "#ccd0da")
        (bg-hl-line "#e6e9ef")
        (bg-completion "#ccd0da")
        (bg-mode-line-active "#ccd0da")
        (fg-mode-line-active "#4c4f69")
        (bg-mode-line-inactive "#e6e9ef")
        (fg-mode-line-inactive "#626880")
        (fg-heading-0 "#8839ef")
        (fg-heading-1 "#1e66f5")
        (fg-heading-2 "#40a02b")
        (fg-heading-3 "#df8e1d")
        (fg-heading-4 "#ea76cb")
        (fg-heading-5 "#179299")
        (fg-heading-6 "#fe640b")
        (fg-heading-7 "#209fb5")
        (fg-heading-8 "#e64553")
        (bg-prose-block-contents "#e6e9ef")
        (bg-prose-block-delimiter bg-prose-block-contents)))

(defun my/toggle-theme ()
  "Switch between Tokyo Night and Modus Operandi."
  (interactive)
  (let ((next (if (custom-theme-enabled-p 'doom-tokyo-night)
                  'modus-operandi
                'doom-tokyo-night)))
    (mapc #'disable-theme custom-enabled-themes)
    (load-theme next t)))

(load-theme 'doom-tokyo-night t)
(keymap-global-set "C-c t" #'my/toggle-theme)

(defface my/org-src-title
  '((((background dark)) (:foreground "#7dcfff" :weight semibold))
    (t (:foreground "#126e82" :weight semibold)))
  "Title of a compact Org source block.")

(custom-set-faces
 '(fringe ((t (:inherit default :background unspecified))))
 '(internal-border ((t (:inherit default :background unspecified))))
 '(line-number ((t (:background unspecified))))
 '(line-number-current-line ((t (:background unspecified))))
 '(vertico-current ((((background dark)) (:background "#33467c" :foreground "#eef2ff" :extend t))
                    (t (:background "#dce5ff" :foreground "#25345b" :extend t))))
 '(corfu-default ((((background dark)) (:background "#24283b" :foreground "#c0caf5" :inherit fixed-pitch))
                  (t (:background "#f5f6fa" :foreground "#303446" :inherit fixed-pitch))))
 '(corfu-current ((((background dark)) (:background "#33467c" :foreground "#eef2ff" :weight semibold))
                  (t (:background "#dce5ff" :foreground "#25345b" :weight semibold))))
 '(corfu-border ((((background dark)) (:background "#414868"))
                 (t (:background "#b6c2df"))))
 '(corfu-bar ((((background dark)) (:background "#7aa2f7"))
              (t (:background "#1e66f5"))))
 '(corfu-annotations ((((background dark)) (:foreground "#a9b5da"))
                      (t (:foreground "#586485"))))
 '(corfu-popupinfo ((t (:inherit corfu-default)))))

(setq window-divider-default-places t
      window-divider-default-right-width 2
      window-divider-default-bottom-width 2)
(window-divider-mode 1)

(defun my/window-divider-colors (&rest _)
  "Blend window dividers into the page background."
  (let ((color (face-background 'default nil t)))
    (dolist (face '(window-divider window-divider-first-pixel
                    window-divider-last-pixel))
      (set-face-foreground face color))))

(add-hook 'enable-theme-functions #'my/window-divider-colors)
(my/window-divider-colors)

(set-face-attribute 'variable-pitch nil :family "Iosevka Nerd Font Mono" :height 1.0)
(set-face-attribute 'fixed-pitch nil :family "Iosevka Nerd Font Mono")

(setq-default mode-line-format
              '("  %* " mode-line-buffer-identification
                (vc-mode "  " vc-mode)
                mode-line-format-right-align
                mode-name "  %l:%c  "))

(defun my/mode-line-faces (&rest _)
  "Give the active mode line a clear theme-matched background."
  (set-face-attribute 'mode-line nil :weight 'semibold :box nil)
  (set-face-attribute 'mode-line-inactive nil :box nil))

(add-hook 'enable-theme-functions #'my/mode-line-faces)
(my/mode-line-faces)

(setq display-line-numbers-type 'relative
      display-line-numbers-current-absolute t)
(dolist (face '(line-number line-number-current-line))
  (set-face-attribute face nil :height 0.9))
(add-hook 'prog-mode-hook #'display-line-numbers-mode)
(defun my/text-line-numbers ()
  "Enable line numbers in text buffers except Org."
  (unless (derived-mode-p 'org-mode)
    (display-line-numbers-mode 1)))

(add-hook 'text-mode-hook #'my/text-line-numbers)

(pixel-scroll-precision-mode 1)

(defvar-local my/focus-state nil
  "Display settings saved before entering focus mode.")

(defvar my/focused-buffer nil
  "Buffer currently using the distraction-free layout.")

(defun my/check-focus ()
  "Restore the layout when switching away from the focused buffer."
  (when (and (buffer-live-p my/focused-buffer)
             (not (minibufferp))
             (not (eq (current-buffer) my/focused-buffer)))
    (with-current-buffer my/focused-buffer (my/focus-mode -1))))

(defun my/leave-focus ()
  "Restore the layout before killing the buffer or changing mode."
  (my/focus-mode -1))

(define-minor-mode my/focus-mode
  "Center the current buffer and hide its navigation UI."
  :lighter nil
  (cond
   ((and my/focus-mode (not my/focus-state))
    (my/check-focus)
    (setq my/focused-buffer (current-buffer))
    (add-hook 'post-command-hook #'my/check-focus)
    (setq my/focus-state
          (list mode-line-format header-line-format
                (bound-and-true-p display-line-numbers-mode)
                (bound-and-true-p olivetti-mode)
                (selected-frame) (frame-parameter nil 'tab-bar-lines)))
    (olivetti-mode 1)
    (display-line-numbers-mode -1)
    (setq-local mode-line-format nil header-line-format nil)
    (set-frame-parameter nil 'tab-bar-lines 0)
    (add-hook 'kill-buffer-hook #'my/leave-focus nil t)
    (add-hook 'change-major-mode-hook #'my/leave-focus nil t))
   ((and (not my/focus-mode) my/focus-state)
    (pcase-let ((`(,line ,header ,numbers ,centered ,frame ,tabs) my/focus-state))
      (setq my/focus-state nil my/focused-buffer nil)
      (remove-hook 'post-command-hook #'my/check-focus)
      (remove-hook 'kill-buffer-hook #'my/leave-focus t)
      (remove-hook 'change-major-mode-hook #'my/leave-focus t)
      (unless centered (olivetti-mode -1))
      (when numbers (display-line-numbers-mode 1))
      (setq-local mode-line-format line header-line-format header)
      (when (frame-live-p frame)
        (set-frame-parameter frame 'tab-bar-lines tabs)))))
  (force-mode-line-update))

(keymap-global-set "C-c z" #'my/focus-mode)

(require 'editorconfig)
(setq-default tab-width 8
              indent-tabs-mode t
              standard-indent 8)
(setq python-indent-guess-indent-offset nil
      org-src-tab-acts-natively t
      org-src-content-indentation 0)

(dolist (entry '((c++-ts-mode c-ts-indent-offset)
                 (d2-mode d2-indent)
                 (mermaid-mode mermaid-indentation-level)
                 (rust-mode rust-indent-offset)
                 (sql-mode sqlind-basic-offset)
                 (yaml-mode yaml-indent-offset)))
  (add-to-list 'editorconfig-indentation-alist entry))

(defun my/indent-code-to-stop ()
  "Use tab stops for manual indentation in modes without syntax rules."
  (if (memq this-command '(indent-for-tab-command org-cycle org-indent-line))
      (indent-line-to (* tab-width (1+ (/ (current-indentation) tab-width))))
    (indent-relative)))

(defun my/org-indent-sql ()
  "Keep earlier tabs when Org reindents a SQL line."
  (when-let* ((element (org-element-at-point))
              ((org-in-src-block-p t element))
              ((equal (org-element-property :language element) "sql")))
    (let ((org-src-preserve-indentation t))
      (org-indent-line))
    t))

(add-hook 'org-cycle-tab-first-hook #'my/org-indent-sql)

(defun my/code-indentation ()
  "Set the native indentation step for files and Babel edit buffers."
  (setq-local tab-width 8
              tab-stop-list nil
              indent-tabs-mode (not (derived-mode-p 'yaml-mode 'yaml-ts-mode)))
  (when (eq indent-line-function #'indent-relative)
    (setq-local indent-line-function #'my/indent-code-to-stop))
  (let ((rule editorconfig-indent-size-vars))
    (if (functionp rule)
        (pcase-dolist (`(,var . ,value) (funcall rule tab-width))
          (when (and (symbolp var) (boundp var) (numberp value))
            (set (make-local-variable var) value)))
      (dolist (var rule)
        (set (make-local-variable var) tab-width)))))

(dolist (hook '(prog-mode-hook css-mode-hook sgml-mode-hook nxml-mode-hook
                yaml-mode-hook yaml-ts-mode-hook org-src-mode-hook))
  (add-hook hook #'my/code-indentation 90))

(keymap-global-set "<escape>" #'keyboard-quit)
(define-key key-translation-map [escape] (kbd "C-g"))

(delete-selection-mode 1)

(use-package multiple-cursors
  :ensure t
  :demand t
  :init
  (setq mc/list-file (expand-file-name "mc-lists.el" my/state-directory))
  :bind (("C-d" . mc/mark-next-like-this-symbol)
         ("C-S-d" . mc/mark-all-like-this)))

(use-package undo-fu
  :ensure t
  :bind (("C-z" . undo-fu-only-undo)
         ("C-S-z" . undo-fu-only-redo)))

(keymap-global-set "C-/" #'comment-line)

(defun my/move-lines (direction)
  "Move the selected lines one line in DIRECTION, preserving the selection."
  (let* ((active (use-region-p))
         (beg (if active (region-beginning) (point)))
         (end (if active (region-end) (point)))
         (first (save-excursion (goto-char beg) (line-beginning-position)))
         (last (save-excursion
                 (goto-char end)
                 (when (and active (bolp)) (backward-char))
                 (line-end-position)))
         (up (< direction 0))
         (pos (point))
         (anchor (when active (mark))))
    (when (if up (= first (point-min)) (= last (point-max)))
      (user-error "No adjacent line"))
    (let* ((from (if up (save-excursion (goto-char first)
                                        (line-beginning-position 0))
                   (1+ last)))
           (to (if up (1- first)
                 (save-excursion (goto-char from) (line-end-position))))
           (offset (* direction (1+ (- to from)))))
      (transpose-regions first last from to)
      (goto-char (min (point-max) (+ pos offset)))
      (when active
        (set-mark (min (point-max) (+ anchor offset)))
        (setq deactivate-mark nil)))))

(defun my/move-up ()
  "Move the current line or selected lines up."
  (interactive)
  (my/move-lines -1))

(defun my/move-down ()
  "Move the current line or selected lines down."
  (interactive)
  (my/move-lines 1))

(require 'misc)

(defun my/duplicate-up ()
  "Duplicate above, keeping point in the upper copy."
  (interactive)
  (let ((duplicate-line-final-position 0)
        (duplicate-region-final-position 0))
    (duplicate-dwim 1)))

(defun my/duplicate-down ()
  "Duplicate below, moving point into the lower copy."
  (interactive)
  (let ((duplicate-line-final-position 1)
        (duplicate-region-final-position 1))
    (duplicate-dwim 1)))

(keymap-global-set "M-<up>" #'my/move-up)
(keymap-global-set "M-<down>" #'my/move-down)
(keymap-global-set "M-S-<up>" #'my/duplicate-up)
(keymap-global-set "M-S-<down>" #'my/duplicate-down)
(with-eval-after-load 'org
  (keymap-set org-mode-map "C-c m <up>" #'my/move-up)
  (keymap-set org-mode-map "C-c m <down>" #'my/move-down)
  (keymap-set org-mode-map "C-c m S-<up>" #'my/duplicate-up)
  (keymap-set org-mode-map "C-c m S-<down>" #'my/duplicate-down))

(defvar my/closed-files nil
  "Recently closed local file names, newest first.")

(defun my/remember-closed-file ()
  "Remember the file of a closed base buffer."
  (when (and buffer-file-name (not (buffer-base-buffer))
             (not (file-remote-p buffer-file-name)))
    (add-to-history 'my/closed-files buffer-file-name 30)))

(defun my/reopen-file ()
  "Visit the last closed file that still exists and is not open."
  (interactive)
  (while (and my/closed-files
              (or (get-file-buffer (car my/closed-files))
                  (not (file-regular-p (car my/closed-files)))))
    (pop my/closed-files))
  (unless my/closed-files (user-error "No closed files"))
  (find-file (pop my/closed-files)))

(add-hook 'kill-buffer-hook #'my/remember-closed-file)
(keymap-global-set "C-w" #'kill-current-buffer)
(keymap-global-set "C-c x" #'kill-region)
(keymap-global-set "C-S-t" #'my/reopen-file)

(setq electric-pair-skip-self t)
(electric-pair-mode 1)

(defun my/org-disable-pairs ()
  "Leave delimiters literal in Org buffers."
  (electric-pair-local-mode -1))

(add-hook 'org-mode-hook #'my/org-disable-pairs)
(setq show-paren-delay 0.1)
(show-paren-mode 1)

(use-package rainbow-delimiters
  :ensure t
  :hook (prog-mode . rainbow-delimiters-mode))

(use-package symbol-overlay
  :ensure t
  :hook (prog-mode . symbol-overlay-mode))

(defun my/text-cursor ()
  "Use a thin cursor for prose."
  (setq-local cursor-type '(bar . 2)))

(setq-default cursor-type 'box)
(add-hook 'text-mode-hook #'my/text-cursor)
(add-hook 'text-mode-hook #'hl-line-mode)
(add-hook 'prog-mode-hook #'hl-line-mode)

(defun my/completion-menu ()
  "Show completion candidates without expanding the common prefix."
  (interactive)
  (let ((this-command 'completion-at-point)
        (completion-in-region-function
         (if (and (bound-and-true-p corfu-mode) (corfu--popup-support-p))
             (lambda (beg end table pred)
               (corfu--setup beg end table pred)
               t)
           #'consult-completion-in-region)))
    (completion-at-point)))

(keymap-global-set "C-SPC" #'my/completion-menu)
(keymap-global-set "C-@" #'my/completion-menu)
(keymap-global-set "C-c SPC" #'set-mark-command)

(use-package corfu
  :ensure t
  :custom
  (corfu-preselect 'first)
  (corfu-preview-current nil)
  (corfu-on-exact-match 'show)
  (corfu-auto t)
  (corfu-auto-prefix 2)
  (corfu-auto-delay 0.2)
  (corfu-cycle t)
  (corfu-min-width 28)
  (corfu-left-margin-width 1.0)
  (corfu-right-margin-width 1.0)
  (corfu-popupinfo-delay 0.5)
  :config
  (add-to-list 'corfu-continue-commands 'my/completion-menu)
  (keymap-set corfu-map "C-SPC" #'ignore)
  (keymap-set corfu-map "C-@" #'ignore)
  (keymap-set corfu-map "RET" #'corfu-insert)
  (keymap-set corfu-map "TAB" #'corfu-next)
  (keymap-set corfu-map "<tab>" #'corfu-next)
  (keymap-set corfu-map "<backtab>" #'corfu-previous)
  (keymap-set corfu-map "S-<iso-lefttab>" #'corfu-previous)
  (global-corfu-mode 1)
  (corfu-popupinfo-mode 1)
  (corfu-history-mode 1))

(use-package nerd-icons-corfu
  :ensure t
  :after corfu
  :config
  (defun my/corfu-icon-formatter (metadata)
    "Separate the candidate from its icon by an extra space."
    (when-let* ((formatter (nerd-icons-corfu-formatter metadata)))
      (lambda (candidate)
        (when-let* ((icon (funcall formatter candidate)))
          (concat icon " ")))))
  (add-to-list 'corfu-margin-formatters #'my/corfu-icon-formatter))

(use-package nerd-icons-completion
  :ensure t
  :after (vertico marginalia)
  :config
  (nerd-icons-completion-mode 1))

(use-package cape
  :ensure t
  :init
  (add-hook 'completion-at-point-functions #'cape-file 90)
  (add-hook 'completion-at-point-functions #'cape-dabbrev 95))

(defvar my/templates
  '((date (format-time-string "%Y-%m-%d"))
    (todo "TODO: " p))
  "Templates available in all buffers.")

(defun my/org-templates ()
  "Offer source and diagram templates in Org buffers."
  (when (derived-mode-p 'org-mode)
    '((<src "#+begin_src " p n p n "#+end_src")
      (<d2 "#+begin_src d2 :file " (p (format-time-string "d2-%Y%m%d-%H%M%S"))
           ".svg :flags \"--pad 20\"" n "direction: right" n
           (p "Client -> API -> PostgreSQL") n "#+end_src")
      (<mm "#+begin_src mermaid :file " (p (format-time-string "mermaid-%Y%m%d-%H%M%S"))
           ".png :theme neutral :scale 2" n "flowchart LR" n
           "\t" (p "Client --> API --> PostgreSQL") n "#+end_src")
      (<dot "#+begin_src dot :file " (p (format-time-string "dot-%Y%m%d-%H%M%S"))
            ".svg" n "digraph {" n "\trankdir=LR;" n
            "\t" (p "Client -> API -> PostgreSQL;") n "}" n "#+end_src")
      (<pu "#+begin_src plantuml :file " (p (format-time-string "uml-%Y%m%d-%H%M%S"))
           ".svg" n "@startuml" n (p "Client -> API: Request") n
           "API --> Client: Response" n "@enduml" n "#+end_src"))))

(defun my/org-expand-src ()
  "Expand a source template on TAB at the start of an Org line."
  (when (and (looking-back "^[ \t]*<\\(?:src\\|d2\\|mm\\|dot\\|pu\\)" (line-beginning-position))
             (not (org-in-src-block-p)))
    (tempel-expand t)
    t))

(add-hook 'org-cycle-tab-first-hook #'my/org-expand-src)

(use-package tempel
  :ensure t
  :bind (("M-+" . tempel-complete)
         ("M-*" . tempel-insert)
         :map tempel-map
         ("TAB" . tempel-next)
         ("<backtab>" . tempel-previous))
  :config
  (face-spec-set 'tempel-field '((t)) 'face-defface-spec)
  (face-spec-set 'tempel-form '((t)) 'face-defface-spec)
  (face-spec-set 'tempel-default '((t :slant italic)) 'face-defface-spec)
  (add-hook 'tempel-template-sources 'my/templates)
  (add-hook 'tempel-template-sources #'my/org-templates))

(defun my/enable-jinx ()
  "Keep both dictionaries active in Org regardless of the export language."
  (when (derived-mode-p 'org-mode)
    (setq-local jinx-languages (default-value 'jinx-languages)))
  (jinx-mode 1))

(use-package jinx
  :ensure t
  :init (setq jinx-languages "ru_RU en_US")
  :commands jinx-mode
  :hook ((text-mode prog-mode) . my/enable-jinx)
  :bind ("M-$" . jinx-correct))

(use-package magit
  :ensure t
  :bind ("C-x g" . magit-status))

(use-package diff-hl
  :ensure t
  :demand t
  :hook (magit-post-refresh . diff-hl-magit-post-refresh)
  :config
  (global-diff-hl-mode 1))

(when (treesit-available-p)
  (require 'treesit)
  (setopt treesit-enabled-modes
          (cl-loop for (language mode) in
                   '((c c-ts-mode) (cpp c++-ts-mode) (python python-ts-mode)
                     (rust rust-ts-mode) (go go-ts-mode) (bash bash-ts-mode)
                     (javascript js-ts-mode) (typescript typescript-ts-mode)
                     (tsx tsx-ts-mode) (json json-ts-mode) (lua lua-ts-mode))
                   when (and (fboundp mode) (treesit-language-available-p language))
                   collect mode)))

(when (executable-find "clangd")
  (dolist (hook '(c-mode-hook c++-mode-hook c-ts-mode-hook c++-ts-mode-hook))
    (add-hook hook #'eglot-ensure)))

(defconst my/pg-keywords
  '(("select" . "выбрать столбцы") ("distinct" . "без дубликатов") ("from" . "откуда")
    ("where" . "фильтр строк") ("group by" . "группировка") ("having" . "фильтр групп")
    ("order by" . "сортировка") ("limit" . "сколько строк") ("offset" . "пропустить N строк")
    ("fetch first" . "FETCH FIRST n ROWS ONLY") ("join" . "соединение") ("left join" . "все слева")
    ("right join" . "все справа") ("inner join" . "только совпавшие") ("full join" . "все с обеих")
    ("cross join" . "декартово") ("lateral" . "подзапрос видит левые таблицы")
    ("on" . "условие join") ("using" . "join по одноимённым") ("union" . "объединить, без дублей")
    ("union all" . "объединить как есть") ("intersect" . "пересечение") ("except" . "разность")
    ("with" . "CTE: именованный подзапрос") ("recursive" . "рекурсивный CTE")
    ("insert into" . "вставка") ("values" . "список значений") ("returning" . "вернуть изменённые строки")
    ("on conflict" . "upsert") ("do nothing" . "при конфликте ничего") ("do update set" . "при конфликте обновить")
    ("update" . "изменить") ("set" . "новые значения") ("delete from" . "удалить")
    ("for update" . "заблокировать строки") ("skip locked" . "пропустить занятые строки (после FOR UPDATE)")
    ("nowait" . "ошибка, если строка занята") ("case when" . "условное выражение")
    ("coalesce" . "первое не NULL") ("nullif" . "NULL, если равны") ("cast" . "привести тип")
    ("exists" . "есть ли строки") ("in" . "в списке") ("between" . "в диапазоне") ("like" . "шаблон")
    ("ilike" . "шаблон без регистра") ("is null" . "пусто") ("is not null" . "не пусто")
    ("count" . "агрегат: число") ("sum" . "агрегат: сумма") ("avg" . "агрегат: среднее")
    ("min" . "агрегат: минимум") ("max" . "агрегат: максимум") ("string_agg" . "склеить строки")
    ("array_agg" . "собрать в массив") ("over" . "оконная функция") ("partition by" . "окно: группы")
    ("row_number" . "номер строки в окне") ("explain analyze" . "план и реальное время")
    ("explain" . "план запроса") ("create index" . "индекс") ("create table" . "таблица")
    ("alter table" . "изменить таблицу") ("drop table" . "удалить таблицу") ("truncate" . "очистить таблицу")
    ("begin" . "начать транзакцию") ("commit" . "зафиксировать") ("rollback" . "откатить")))

(defconst my/pg-meta-commands
  '(("\\d" . "описание таблицы/объекта") ("\\d+" . "описание подробно") ("\\dt" . "список таблиц")
    ("\\dt+" . "таблицы с размером") ("\\dv" . "вью") ("\\dm" . "matview") ("\\di" . "индексы")
    ("\\ds" . "последовательности") ("\\df" . "функции") ("\\dn" . "схемы") ("\\du" . "роли")
    ("\\dx" . "расширения") ("\\dT" . "типы") ("\\dp" . "права доступа") ("\\l" . "базы данных")
    ("\\c" . "подключиться к базе") ("\\conninfo" . "параметры подключения")
    ("\\x" . "вертикальный вывод") ("\\timing" . "время запросов") ("\\pset" . "параметры вывода")
    ("\\a" . "выравнивание вкл/выкл") ("\\t" . "только строки, без шапки") ("\\o" . "вывод в файл")
    ("\\i" . "выполнить файл") ("\\copy" . "COPY через клиент") ("\\set" . "переменная psql")
    ("\\echo" . "вывести текст") ("\\sf" . "исходник функции") ("\\sv" . "исходник вью")
    ("\\gset" . "результат в переменные") ("\\watch" . "повторять запрос") ("\\?" . "справка")))

(with-eval-after-load 'sql
  (unless (assq 'postgresql sql-product-alist)
    (add-to-list 'sql-product-alist
                 (cons 'postgresql (cdr (assq 'postgres sql-product-alist))) t)))

(defvar-local my/pg-block-cache nil
  "Last SQL block parameters shared by completion and Eldoc.")

(defun my/pg-block-params (start)
  "Read SQL block parameters at START once per buffer revision."
  (let ((key (list start (buffer-chars-modified-tick)
                   (bound-and-true-p org-babel-default-header-args:sql))))
    (unless (equal key (car my/pg-block-cache))
      (let* ((block (org-element-at-point-no-context start))
             (params (when (org-element-type-p block 'src-block)
                       (or (nth 2 (org-babel-get-src-block-info 'light block))
                           '((:engine . "ansi"))))))
        (setq my/pg-block-cache (cons key params))))
    (cdr my/pg-block-cache)))

(defun my/pg-context ()
  "Return SQL parameters at point or nil outside SQL."
  (cond
   ((derived-mode-p 'org-mode)
    (when-let* ((case-fold-search t)
                (start (my/org-src-start (point)))
                ((< start (line-beginning-position)))
                ((not (save-excursion (beginning-of-line)
                                      (looking-at-p "[ \t]*#\\+end_src\\b")))))
      (save-excursion
        (goto-char start)
        (when (looking-at-p "[ \t]*#\\+begin_src[ \t]+sql\\(?:[ \t]\\|$\\)")
          (my/pg-block-params start)))))
   ((derived-mode-p 'sql-mode)
    (cond
     ((bound-and-true-p org-src--babel-info) (nth 2 org-src--babel-info))
     ((or (memq sql-product '(postgres postgresql))
          (local-variable-p 'org-babel-default-header-args:sql))
      (append (bound-and-true-p org-babel-default-header-args:sql)
              (list (cons :engine "postgres")
                    (cons :dbhost sql-server)
                    (cons :dbport (and (numberp sql-port) (> sql-port 0) sql-port))
                    (cons :dbuser sql-user)
                    (cons :database sql-database))))
     (t '((:engine . "ansi")))))))

(defun my/pg-connection (params &optional strict)
  "Build psql arguments from PARAMS.  Reject connection strings when STRICT."
  (when (member (downcase (format "%s" (alist-get :engine params)))
                '("postgres" "postgresql"))
    (let ((args '("-X" "-w" "-qAt" "-v" "ON_ERROR_STOP=1")))
      (dolist (entry '((:dbhost . "-h") (:dbport . "-p")
                       (:dbuser . "-U") (:database . "-d")))
        (when-let* ((value (alist-get (car entry) params))
                    (text (format "%s" value))
                    ((not (string-empty-p text))))
          (when (and (eq (car entry) :database)
                     (string-match-p "=\\|://" text))
            (if strict
                (user-error "Use a database name instead of a connection string")
              (setq text "")))
          (setq args (append args (list (cdr entry) text)))))
      args)))

(defconst my/pg-catalog-sql
  "SELECT pg_catalog.json_build_array('schema', pg_catalog.quote_ident(n.nspname), '')
   FROM pg_catalog.pg_namespace n
   WHERE n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
     AND pg_catalog.has_schema_privilege(n.oid, 'USAGE')
   UNION ALL
   SELECT pg_catalog.json_build_array(
     'table', pg_catalog.quote_ident(n.nspname), pg_catalog.quote_ident(c.relname),
     c.relkind, pg_catalog.pg_table_is_visible(c.oid),
     (SELECT pg_catalog.json_agg(pg_catalog.json_build_array(
               pg_catalog.quote_ident(a.attname),
               pg_catalog.format_type(a.atttypid, a.atttypmod),
               a.attnotnull, pg_catalog.col_description(c.oid, a.attnum))
               ORDER BY a.attnum)
        FROM pg_catalog.pg_attribute a
       WHERE a.attrelid = c.oid AND a.attnum > 0 AND NOT a.attisdropped))
   FROM pg_catalog.pg_class c
   JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
   WHERE c.relkind IN ('r','p','v','m','f')
     AND n.nspname !~ '^pg_' AND n.nspname <> 'information_schema'
     AND pg_catalog.has_schema_privilege(n.oid, 'USAGE')
     AND pg_catalog.has_any_column_privilege(c.oid, 'SELECT,INSERT,UPDATE,REFERENCES')
   UNION ALL
   SELECT pg_catalog.json_build_array(
     'fn', pg_catalog.quote_ident(n.nspname), pg_catalog.quote_ident(p.proname),
     pg_catalog.pg_function_is_visible(p.oid),
     pg_catalog.pg_get_function_arguments(p.oid),
     pg_catalog.pg_get_function_result(p.oid),
     ARRAY(SELECT pg_catalog.quote_ident(p.proargnames[i])
             FROM pg_catalog.generate_subscripts(p.proargnames, 1) i
            WHERE p.proargnames[i] <> ''
              AND (p.proargmodes IS NULL OR p.proargmodes[i] IN ('i','b','v'))))
   FROM pg_catalog.pg_proc p JOIN pg_catalog.pg_namespace n ON n.oid=p.pronamespace
   WHERE p.prokind IN ('f','a','w') AND n.nspname !~ '^pg_(toast|temp)'
     AND pg_catalog.has_schema_privilege(n.oid, 'USAGE')
     AND pg_catalog.has_function_privilege(p.oid, 'EXECUTE')
   UNION ALL
   SELECT pg_catalog.json_build_array(
     'type', pg_catalog.quote_ident(n.nspname), pg_catalog.quote_ident(t.typname),
     pg_catalog.pg_type_is_visible(t.oid), t.typtype,
     ARRAY(SELECT e.enumlabel FROM pg_catalog.pg_enum e
            WHERE e.enumtypid=t.oid ORDER BY e.enumsortorder))
   FROM pg_catalog.pg_type t JOIN pg_catalog.pg_namespace n ON n.oid=t.typnamespace
   WHERE t.typisdefined AND t.typelem=0 AND n.nspname !~ '^pg_'
     AND n.nspname <> 'information_schema'
     AND pg_catalog.has_schema_privilege(n.oid, 'USAGE')
     AND pg_catalog.has_type_privilege(t.oid, 'USAGE')
     AND (t.typtype <> 'c' OR EXISTS
         (SELECT 1 FROM pg_catalog.pg_class r WHERE r.oid=t.typrelid AND r.relkind='c'))
   UNION ALL
   SELECT pg_catalog.json_build_array(
     'fk', pg_catalog.format('%I.%I', ns.nspname, src.relname),
     pg_catalog.format('%I.%I', nt.nspname, dst.relname),
     (SELECT pg_catalog.json_agg(pg_catalog.json_build_array(
               pg_catalog.quote_ident(a.attname), pg_catalog.quote_ident(b.attname))
               ORDER BY i)
        FROM pg_catalog.generate_subscripts(k.conkey, 1) i
        JOIN pg_catalog.pg_attribute a ON a.attrelid=k.conrelid AND a.attnum=k.conkey[i]
        JOIN pg_catalog.pg_attribute b ON b.attrelid=k.confrelid AND b.attnum=k.confkey[i]))
   FROM pg_catalog.pg_constraint k
   JOIN pg_catalog.pg_class src ON src.oid=k.conrelid
   JOIN pg_catalog.pg_namespace ns ON ns.oid=src.relnamespace
   JOIN pg_catalog.pg_class dst ON dst.oid=k.confrelid
   JOIN pg_catalog.pg_namespace nt ON nt.oid=dst.relnamespace
   WHERE k.contype='f'")

(defvar my/pg-catalogs (make-hash-table :test #'equal)
  "Completion indexes keyed by psql arguments.")
(defvar my/pg-pending (make-hash-table :test #'equal)
  "Connections with an active catalog request.")

(defun my/pg-item (name annotation kind)
  "Attach ANNOTATION and completion KIND to NAME."
  (propertize name 'my/pg-note (concat "  " annotation) 'my/pg-kind kind))

(defun my/pg-index (output)
  "Index psql JSON lines in OUTPUT by object kind and qualified name."
  (let ((db (make-hash-table :test #'equal)))
    (dolist (line (split-string output "\n" t))
      (pcase-let* ((`(,tag ,schema ,name . ,data)
                    (json-parse-string line :array-type 'list :false-object nil :null-object nil))
                   (full (concat schema "." name)))
        (unless (or (equal tag "fk") (gethash (cons :schema schema) db))
          (puthash (cons :schema schema) t db)
          (push (my/pg-item schema "схема" 'module) (gethash :schemas db)))
        (pcase tag
          ("table"
           (pcase-let* ((`(,kind ,visible ,cols) data)
                        (label (pcase kind ("v" "представление") ("m" "мат. представление")
                                      ("f" "внешняя таблица") (_ "таблица")))
                        (table (my/pg-item name label 'struct)))
             (push table (gethash schema db))
             (puthash full
                      (cl-loop for (column type required comment) in cols
                               collect (propertize
                                        (my/pg-item column type 'field)
                                        'my/pg-type type 'my/pg-doc
                                        (concat full "." column " · " type
                                                (when required " NOT NULL")
                                                (when comment (concat " — " comment)))))
                      db)
             (when visible
               (push table (gethash :tables db))
               (puthash (cons :relation name) full db))))
          ("fn"
           (pcase-let ((`(,visible ,args ,result ,names) data))
             (dolist (key (if visible (list full name) (list full)))
               (let ((id (cons :fn key)))
                 (unless (gethash id db)
                   (push (my/pg-item name (concat "(" args ") → " result) 'function)
                         (gethash (if (equal key name) :functions (cons :functions schema)) db)))
                 (push (cons (concat key "(" args ") → " result) names)
                       (gethash id db))))))
          ("type"
           (pcase-let* ((`(,visible ,kind ,labels) data)
                        (item (my/pg-item name
                                (if labels (concat "enum: " (string-join labels ", "))
                                  (if (equal kind "d") "domain" "type")) 'type)))
             (push item (gethash (cons :types schema) db))
             (puthash (cons :enum full) labels db)
             (when visible
               (push item (gethash :types db))
               (puthash (cons :enum name) labels db))))
          ("fk"
           (push (cons name (car data)) (gethash (cons :fk schema) db))
           (push (cons schema (mapcar #'reverse (car data)))
                 (gethash (cons :fk name) db))))))
    db))

(defun my/pg-refresh (&optional on-ready)
  "Refresh the current PostgreSQL catalog and call ON-READY on success."
  (interactive)
  (let* ((args (my/pg-connection (my/pg-context) t))
         (default-directory (expand-file-name "~/"))
         (process-environment (cons "PGCONNECT_TIMEOUT=5" process-environment)))
    (unless args (user-error "Select PostgreSQL or use :engine postgresql"))
    (unless (executable-find "psql") (user-error "psql not found"))
    (when (gethash args my/pg-pending) (user-error "Refresh already running"))
    (let ((out (generate-new-buffer " *pg-catalog*" t))
          (err (generate-new-buffer " *pg-errors*" t)))
      (condition-case failure
          (puthash
           args
           (make-process
            :name "pg-catalog" :connection-type 'pipe :noquery t
            :buffer out :stderr err :coding 'utf-8-unix
            :command (append (list "psql") args (list "-c" my/pg-catalog-sql))
            :sentinel
            (lambda (proc _event)
              (when (memq (process-status proc) '(exit signal))
                (unwind-protect
                    (if (and (eq (process-status proc) 'exit)
                             (zerop (process-exit-status proc)))
                        (let ((index (my/pg-index (with-current-buffer out (buffer-string)))))
                          (puthash args index my/pg-catalogs)
                          (message "PostgreSQL: каталог обновлён")
                          (when on-ready (funcall on-ready)))
                      (message "PostgreSQL: %s"
                               (with-current-buffer err (string-trim (buffer-string)))))
                  (remhash args my/pg-pending)
                  (kill-buffer out)
                  (kill-buffer err)))))
           my/pg-pending)
        (error (kill-buffer out) (kill-buffer err)
               (signal (car failure) (cdr failure)))))))

(defun my/pg-bounds ()
  "Return the current SQL body bounds, excluding Org block delimiters."
  (if (derived-mode-p 'org-mode)
      (save-excursion
        (goto-char (or (my/org-src-start (point)) (user-error "Outside SQL block")))
        (forward-line)
        (let ((beg (point)) (case-fold-search t))
          (unless (re-search-forward "^[ \t]*#\\+end_src\\b" nil t)
            (user-error "Unclosed SQL block"))
          (cons beg (line-beginning-position))))
    (cons (point-min) (point-max))))

(defconst my/pg-token-regexp
  (rx (or "--" "/*" "*/" "=>" "::" ":=" "<>" "!="
          (seq "$" (* (any alnum "_")) "$")
          (seq ":" (any alpha "_") (* (any alnum "_")))
          (seq "$" (+ digit))
          (+ (any alnum "_$")) (not (any space)))))

(defun my/pg-tokens (beg end)
  "Tokenize one statement, replacing BEG through END with a cursor marker."
  (pcase-let* ((`(,start . ,stop) (my/pg-bounds))
               (text (concat (buffer-substring-no-properties start beg)
                             "\x1f" (buffer-substring-no-properties end stop)))
               (cursor (- beg start))
               (i 0) (tokens nil) (stack nil))
    (catch 'finished
      (while (string-match my/pg-token-regexp text i)
        (let ((word (match-string 0 text)))
          (setq i (match-end 0))
          (cond
           ((equal word "\x1f") (push :cursor tokens))
           ((equal word "--") (setq i (or (string-search "\n" text i) (length text))))
           ((equal word "/*")
            (let ((depth 1))
              (while (and (> depth 0) (string-match "/\\*\\|\\*/" text i))
                (cl-incf depth (if (equal (match-string 0 text) "/*") 1 -1))
                (setq i (match-end 0)))
              (unless (zerop depth) (setq i (length text)))))
           ((member word '("'" "\""))
            (let ((from (1- i)) (quoted (equal word "\"")))
              (while (and (setq i (string-search word text i))
                          (progn (cl-incf i)
                                 (and (< i (length text)) (= (aref text i) (aref word 0)))))
                (cl-incf i))
              (setq i (or i (length text)))
              (push (if quoted (substring text from i) :literal) tokens)))
           ((and (string-prefix-p "$" word) (string-suffix-p "$" word) (> (length word) 1))
            (setq i (if-let* ((close (string-search word text i)))
                        (+ close (length word)) (length text))))
           ((equal word ";")
            (if (> i cursor) (throw 'finished nil) (setq tokens nil stack nil)))
           ((equal word "(") (push tokens stack) (setq tokens nil))
           ((equal word ")")
            (when stack (setq tokens (cons (nreverse tokens) (pop stack)))))
           (t (push (downcase word) tokens)))))
      nil)
    (while stack (setq tokens (cons (nreverse tokens) (pop stack))))
    (nreverse tokens)))

(defun my/pg-identifier-p (value)
  "Return non-nil if VALUE can name a SQL object."
  (and (stringp value) (string-match-p "\\`[[:alpha:]_\"]" value)))

(defun my/pg-ref (tokens)
  "Read a possibly qualified name from TOKENS and return it with the tail."
  (let ((name (pop tokens)))
    (while (and (equal (car tokens) ".") (my/pg-identifier-p (cadr tokens)))
      (pop tokens)
      (setq name (concat name "." (pop tokens))))
    (cons name tokens)))

(defun my/pg-field (name)
  "Make a projected field without a known type."
  (my/pg-item name "результат запроса" 'field))

(defun my/pg-projection (tokens sources)
  "Infer output columns of SELECT TOKENS given SOURCES."
  (let ((tail (cdr (member "select" tokens))) groups part)
    (while (and tail (not (member (car tail) '("from" "union" "except" "intersect"))))
      (let ((token (pop tail)))
        (if (equal token ",")
            (progn (push (nreverse part) groups) (setq part nil))
          (push token part))))
    (push (nreverse part) groups)
    (cl-loop for group in (nreverse groups)
             for last = (car (last group))
             for alias = (cadr (member "as" group))
             for source = (assoc (car group) sources)
             append
             (cond
              ((my/pg-identifier-p alias) (list (my/pg-field alias)))
              ((equal last "*")
               (if source (copy-sequence (nth 2 source))
                 (cl-loop for src in sources append (copy-sequence (nth 2 src)))))
              ((my/pg-identifier-p last)
               (list (or (car (member last (nth 2 source))) (my/pg-field last))))
              ((and (listp last) (my/pg-identifier-p (car group)))
               (list (my/pg-field (car group))))))))

(defconst my/pg-clauses
  '("where" "group" "order" "join" "left" "right" "cross" "inner" "full"
    "outer" "natural" "on" "using" "having" "limit" "offset" "union" "except"
    "intersect" "returning" "set" "values" "for" "window" "fetch"))

(defun my/pg-sources (tokens db ctes)
  "Collect (alias qualified-name fields) from TOKENS, DB and CTES."
  (let (sources in-from)
    (while tokens
      (let ((token (pop tokens)))
        (when (member token '("where" "group" "order" "having" "returning" "set"))
          (setq in-from nil))
        (when (or (member token '("from" "join" "update" "into"))
                  (and in-from (equal token ",")))
          (setq in-from t)
          (when (member (car tokens) '("only" "lateral")) (pop tokens))
          (when (or (consp (car tokens)) (my/pg-identifier-p (car tokens)))
            (pcase-let* ((`(,ref . ,rest) (my/pg-ref tokens))
                         (cte (assoc ref ctes))
                         (full (and (stringp ref) (not cte)
                                    (or (gethash (cons :relation ref) db) ref)))
                         (fields (cond ((and (consp ref) (memq :cursor (flatten-tree ref))) nil)
                                       ((consp ref) (plist-get (my/pg-query ref db ctes) :fields))
                                       (cte (cdr cte)) (t (gethash full db)))))
              (setq tokens rest)
              (when (equal (car tokens) "as") (pop tokens))
              (let ((alias (cond ((and (my/pg-identifier-p (car tokens))
                                       (not (member (car tokens) my/pg-clauses)))
                                  (pop tokens))
                                 ((stringp ref) (car (last (split-string ref "\\.")))))))
                (when alias (push (list alias full fields) sources))))))))
    (nreverse sources)))

(defun my/pg-query (tokens db &optional ctes outer)
  "Analyze TOKENS at the cursor with DB, lexical CTES and OUTER sources."
  (catch 'inner
    (when (equal (car tokens) "with")
      (pop tokens)
      (when (equal (car tokens) "recursive") (pop tokens))
      (let ((more t))
        (while (and more (my/pg-identifier-p (car tokens)))
          (let* ((name (pop tokens))
                 (columns (when (consp (car tokens)) (pop tokens))))
            (while (member (car tokens) '("as" "not" "materialized")) (pop tokens))
            (when (consp (car tokens))
              (let ((body (pop tokens)))
                (when (memq :cursor (flatten-tree body))
                  (throw 'inner (my/pg-query body db ctes outer)))
                (push (cons name
                            (if columns
                                (mapcar #'my/pg-field (remove "," columns))
                              (plist-get (my/pg-query body db ctes) :fields)))
                      ctes)))
            (setq more (equal (car tokens) ","))
            (when more (pop tokens))))))
    (let* ((local (my/pg-sources tokens db ctes))
           (sources (append local (cl-remove-if (lambda (s) (assoc (car s) local)) outer)))
           (path tokens) before function arguments)
      (while path
        (let ((token (pop path)))
          (cond
           ((eq token :cursor) (setq path nil))
           ((and (consp token) (memq :cursor (flatten-tree token)))
            (when (member (car token) '("select" "with"))
              (throw 'inner (my/pg-query token db ctes sources)))
            (when (my/pg-identifier-p (car before))
              (setq function (if (equal (cadr before) ".")
                                 (concat (nth 2 before) "." (car before)) (car before))
                    arguments token))
            (setq path token))
           (t (push token before)))))
      (list :before before :sources sources :ctes ctes :function function
            :arguments arguments :fields (my/pg-projection tokens local)))))

(defvar-local my/pg-parameters nil
  "Names of SQL placeholders for this project.")

(defun my/pg-column (sources alias name)
  "Find NAME in SOURCES, optionally restricted to ALIAS."
  (cl-loop for (key _ fields) in sources
           thereis (and (or (null alias) (equal alias key))
                        (car (member name fields)))))

(defun my/pg-join-items (db sources on)
  "Suggest joins or ON conditions for SOURCES using foreign keys in DB."
  (let ((target (when on (car (last sources)))) items)
    (dolist (src (if on (butlast sources) sources))
      (pcase-dolist (`(,other . ,pairs) (gethash (cons :fk (cadr src)) db))
        (when (and (gethash other db) (or (not on) (equal other (cadr target))))
          (let* ((name (if on (car target) (car (last (split-string other "\\.")))))
                 (condition
                  (mapconcat (lambda (pair)
                               (format "%s.%s = %s.%s" (car src) (car pair) name (cadr pair)))
                             pairs " AND ")))
            (unless (and (not on) (assoc name sources))
              (push (my/pg-item (if on condition (concat other " ON " condition))
                                "внешний ключ" 'reference) items))))))
    items))

(defun my/pg-param-items (params tokens)
  "Return named placeholders from PARAMS, TOKENS and directory settings."
  (let ((names (copy-sequence
                (or my/pg-parameters
                    (and (bound-and-true-p org-src--babel-info)
                         (buffer-local-value 'my/pg-parameters (org-src-source-buffer)))))))
    (pcase-dolist (`(,key . ,value) params)
      (when (eq key :var)
        (push (if (consp value) (format "%s" (car value))
                (car (split-string (format "%s" value) "="))) names)))
    (dolist (token (flatten-tree tokens))
      (when (and (stringp token) (string-match "\\`:\\([[:alpha:]_].*\\)" token))
        (push (match-string 1 token) names)))
    (mapcar (lambda (name) (my/pg-item name "параметр" 'variable))
            (delete-dups names))))

(defun my/pg-ddl-items (words upper)
  "Format DDL WORDS using the case indicated by UPPER."
  (mapcar (lambda (word)
            (my/pg-item (if upper (upcase word) word) "DDL" 'keyword))
          words))

(defun my/pg-create-table-items (db query upper)
  "Suggest schemas, types and constraints for a CREATE TABLE QUERY."
  (let* ((schemas (gethash :schemas db))
         (before (plist-get query :before))
         (prev (car before))
         (table (plist-get query :function)))
    (cond
     ((equal prev "table")
      (append (my/pg-ddl-items '("if not exists") upper) schemas))
     ((equal prev "if") (my/pg-ddl-items '("not exists") upper))
     ((equal prev "not") (my/pg-ddl-items '("null") upper))
     ((member prev '("like" "references" "inherits"))
      (append schemas (gethash :tables db)))
     ((equal prev ".")
      (cond
       ((member (nth 2 before) '("table" "exists")) nil)
       ((member (nth 2 before) '("references" "like")) (gethash (cadr before) db))
       (t (gethash (cons :types (cadr before)) db))))
     ((not (plist-get query :arguments))
      (if (equal prev "exists") schemas
        (my/pg-ddl-items '("as select" "partition of" "inherits") upper)))
     ((or (equal prev ",") (equal prev table))
      (my/pg-ddl-items '("constraint" "primary key" "unique" "foreign key" "check" "like") upper))
     ((equal prev "primary") (my/pg-ddl-items '("key") upper))
     ((or (equal (cadr before) ",") (equal (cadr before) table))
      (append (my/pg-ddl-items
               '("bigint" "integer" "smallint" "boolean" "text" "varchar" "numeric"
                 "real" "double precision" "date" "time" "timestamp" "timestamptz"
                 "interval" "uuid" "json" "jsonb" "bytea" "bigserial" "serial") upper)
              (gethash :types db) schemas))
     (t (my/pg-ddl-items
         '("not null" "default" "primary key" "unique" "references" "check"
           "constraint" "generated always as identity") upper)))))

(defun my/pg-choices (db query tokens params upper)
  "Build completion candidates for QUERY and TOKENS from DB and PARAMS."
  (let* ((before (plist-get query :before))
         (prev (car before))
         (sources (plist-get query :sources))
         (ctes (plist-get query :ctes))
         (functions (gethash (cons :fn (plist-get query :function)) db))
         (types (gethash :types db))
         (schemas (gethash :schemas db))
         (tables (append (mapcar (lambda (c) (my/pg-item (car c) "CTE" 'struct)) ctes)
                         (gethash :tables db)))
         (field (when (member prev '("=" "<>" "!="))
                  (my/pg-column sources (when (equal (nth 2 before) ".") (nth 3 before))
                                (cadr before))))
         (labels (and field (gethash (cons :enum (get-text-property 0 'my/pg-type field)) db))))
    (cond
     ((equal prev ":") (my/pg-param-items params tokens))
     ((equal prev "::") (append types schemas))
     ((and (equal (car tokens) "create")
           (member (cadr tokens) '("table" "temp" "temporary" "unlogged"))
           (member "table" before) (not (member "as" before)))
      (my/pg-create-table-items db query upper))
     ((and (equal prev "create") (equal (car tokens) "create"))
      (my/pg-ddl-items '("table" "temporary table" "unlogged table" "index"
                         "unique index" "view" "schema" "type" "function") upper))
     ((equal prev ".")
      (let* ((name (cadr before))
             (full (if (equal (nth 2 before) ".") (concat (nth 3 before) "." name) name))
             (source (or (assoc name sources) (assoc name ctes))))
        (cond
         ((member (nth 2 before) '("from" "join" "into" "update" "references"))
          (gethash name db))
         ((equal (nth 2 before) "::") (gethash (cons :types name) db))
         ((and source (equal name full))
          (if (assoc name sources) (nth 2 source) (cdr source)))
         (t (append (gethash full db)
                    (gethash (gethash (cons :relation full) db) db)
                    (gethash (cons :functions full) db)
                    (gethash (cons :types full) db))))))
     ((member prev '("from" "into" "update" "join" "references"))
      (append (when (equal prev "join") (my/pg-join-items db sources nil))
              schemas tables))
     (t
      (append
       (when (equal prev "on") (my/pg-join-items db sources t))
       (mapcar (lambda (label)
                 (my/pg-item (concat "'" (replace-regexp-in-string "'" "''" label) "'")
                             "ENUM" 'enum-member)) labels)
       (when functions
         (cl-loop for arg in (delete-dups (cl-loop for fn in functions append (copy-sequence (cdr fn))))
                  unless (member arg (plist-get query :arguments))
                  collect (my/pg-item (concat arg " => ") "аргумент" 'variable)))
       (cl-loop for (alias _ columns) in sources
                append (cons (my/pg-item alias "источник" 'struct)
                             (mapcar (lambda (col)
                                       (my/pg-item (concat alias "." col)
                                                   (or (get-text-property 0 'my/pg-type col)
                                                       "поле") 'field)) columns)))
       (when (= (length sources) 1) (nth 2 (car sources)))
       (mapcar (lambda (e)
                 (my/pg-item (if upper (upcase (car e)) (car e)) (cdr e) 'keyword))
               my/pg-keywords)
       schemas tables types (gethash :functions db))))))

(defun my/pg-doc-buffer (db query candidate)
  "Show overloads or a column description for CANDIDATE in QUERY."
  (let* ((before (plist-get query :before))
         (name (if (equal (car before) ".")
                   (concat (cadr before) "." candidate) candidate))
         (functions (gethash (cons :fn name) db))
         (doc (or (get-text-property 0 'my/pg-doc candidate)
                  (when functions (mapconcat #'car functions "\n")))))
    (when doc
      (with-current-buffer (get-buffer-create " *PostgreSQL help*")
        (erase-buffer)
        (insert doc)
        (goto-char (point-min))
        (current-buffer)))))

(defun my/pg-request-catalog (key)
  "Load KEY once and reopen the menu if the user is still waiting."
  (let ((origin (current-buffer))
        (pos (point))
        (tick (buffer-chars-modified-tick)))
    (message "PostgreSQL: читаю список схем и таблиц…")
    (my/pg-refresh
     (lambda ()
       (when (and (eq origin (window-buffer (selected-window)))
                  (not (active-minibuffer-window)))
         (with-current-buffer origin
           (when (and (= pos (point)) (= tick (buffer-chars-modified-tick))
                      (equal key (my/pg-connection (my/pg-context))))
             (when (bound-and-true-p completion-in-region-mode)
               (completion-in-region-mode -1))
             (my/completion-menu)
             (when (and (bound-and-true-p corfu-mode) completion-in-region-mode)
               (corfu--exhibit)))))))))

(defun my/pg-capf ()
  "Complete SQL, requesting missing metadata only on manual completion."
  (let* ((end (point))
         (manual (memq this-command '(my/completion-menu completion-at-point)))
         (needs-space
          (and manual
               (let ((case-fold-search t))
                 (looking-back "\\_<\\(?:from\\|join\\|references\\|create[ \t]+table\\)\\_>"
                               (line-beginning-position)))))
         (beg (save-excursion
                (unless needs-space (skip-chars-backward "[:alnum:]_$+"))
                (when (memq (char-before) '(?\\ ?')) (backward-char))
                (point)))
         (meta (eq (char-after beg) ?\\))
         (quoted (eq (char-after beg) ?'))
         (stop (if (and quoted (eq (char-after end) ?')) (1+ end) end))
         (quick (memq (char-before beg) '(?. ?: ?=))))
    (when-let* (((or meta quick (> end beg) manual))
                (ctx (my/pg-context)))
      (let* ((key (my/pg-connection ctx))
             (index (gethash key my/pg-catalogs))
             (db (or index (make-hash-table :test #'equal)))
             (tokens (unless meta (my/pg-tokens beg stop)))
             (query (when tokens (my/pg-query tokens db)))
             (case-fold-search nil)
             (upper (string-match-p "\\`[A-Z]" (buffer-substring-no-properties beg end)))
             (items (cond
                     (meta (mapcar (lambda (e) (my/pg-item (car e) (cdr e) 'command))
                                   my/pg-meta-commands))
                     ((memq :cursor (flatten-tree tokens))
                      (my/pg-choices db query tokens ctx upper)))))
        (when (and manual key (not index) (not (gethash key my/pg-pending))
                   (not (string-empty-p (or (alist-get :database ctx) "")))
                   (memq :cursor (flatten-tree tokens)))
          (my/pg-request-catalog key))
        (when quoted
          (setq items (seq-filter (lambda (item)
                                    (eq (get-text-property 0 'my/pg-kind item) 'enum-member))
                                  items)))
        (when (or items (and manual (memq :cursor (flatten-tree tokens))))
          (list beg stop items :exclusive (if manual t 'no)
                :exit-function
                (when needs-space
                  (lambda (_candidate status)
                    (when (eq status 'finished)
                      (save-excursion (goto-char beg) (insert " ")))))
                :company-prefix-length (when (or quick meta) t)
                :company-doc-buffer (apply-partially #'my/pg-doc-buffer db query)
                :annotation-function (lambda (s) (get-text-property 0 'my/pg-note s))
                :company-kind (lambda (s) (get-text-property 0 'my/pg-kind s))))))))

(defun my/pg-eldoc (callback &rest _)
  "Show SQL column or function documentation through CALLBACK."
  (when-let* (((> (hash-table-count my/pg-catalogs) 0))
              (params (my/pg-context))
              (db (gethash (my/pg-connection params) my/pg-catalogs)))
    (let* ((beg (save-excursion (skip-chars-backward "[:alnum:]_.$\"") (point)))
           (end (save-excursion (skip-chars-forward "[:alnum:]_.$\"") (point)))
           (name (buffer-substring-no-properties beg end))
           (key (if (string-search "\"" name) name (downcase name)))
           (parts (reverse (split-string key "\\.")))
           (query (my/pg-query (my/pg-tokens beg end) db))
           (col (my/pg-column (plist-get query :sources) (cadr parts) (car parts)))
           (fn (or (gethash (cons :fn key) db)
                   (gethash (cons :fn (plist-get query :function)) db)))
           (doc (cond (col (or (get-text-property 0 'my/pg-doc col)
                               (get-text-property 0 'my/pg-note col)))
                      (fn (mapconcat #'car fn "\n")))))
      (when doc (funcall callback doc) t))))

(define-minor-mode my/pg-completion-mode
  "Complete SQL keywords, psql commands and cached database objects."
  :lighter nil
  :keymap (let ((map (make-sparse-keymap)))
            (keymap-set map "C-c n R" #'my/pg-refresh)
            map)
  (if my/pg-completion-mode
      (progn
        (add-hook 'completion-at-point-functions #'my/pg-capf -50 t)
        (add-hook 'eldoc-documentation-functions #'my/pg-eldoc -50 t)
        (eldoc-mode 1))
    (remove-hook 'completion-at-point-functions #'my/pg-capf t)
    (remove-hook 'eldoc-documentation-functions #'my/pg-eldoc t)))

(add-hook 'sql-mode-hook #'my/pg-completion-mode)
(add-hook 'org-mode-hook #'my/pg-completion-mode)

(use-package apheleia
  :ensure t
  :bind ("C-c =" . apheleia-format-buffer)
  :hook ((c-mode c++-mode c-ts-mode c++-ts-mode rust-mode rust-ts-mode
                 sh-mode bash-ts-mode) . apheleia-mode)
  :config
  (setf (alist-get 'sh-mode apheleia-mode-alist) 'shfmt
        (alist-get 'clang-format apheleia-formatters)
        '("clang-format"
          "-style={BasedOnStyle: InheritParentConfig, IndentWidth: 8, TabWidth: 8, UseTab: ForIndentation, ContinuationIndentWidth: 8}"
          "-assume-filename" (or (apheleia-formatters-local-buffer-file-name)
                                 (apheleia-formatters-mode-extension) ".c"))
        (alist-get 'rustfmt apheleia-formatters)
        '("rustfmt" "--quiet" "--emit" "stdout" "--config" "tab_spaces=8,hard_tabs=true")
        (alist-get 'shfmt apheleia-formatters)
        '("shfmt" "-i" "0" "-filename" filepath "-")))

(use-package eldoc-box
  :ensure t
  :bind ("C-c d" . eldoc-box-help-at-point))

(use-package consult-eglot
  :ensure t
  :bind ("C-c s" . consult-eglot-symbols))

(use-package vterm
  :ensure t
  :commands vterm)

(defun my/toggle-terminal ()
  "Toggle the current project's terminal without stopping its shell."
  (interactive)
  (let* ((default-directory (or (my/git-root) default-directory))
         (name (format "*vterm: %s*" (abbreviate-file-name default-directory)))
         (window (get-buffer-window name)))
    (if window
        (quit-window nil window)
      (unless (get-buffer name)
        (save-window-excursion (vterm name)))
      (select-window
       (display-buffer-in-side-window
        (get-buffer name) '((side . bottom) (window-height . 0.3)))))))

(keymap-global-set "C-`" #'my/toggle-terminal)
(with-eval-after-load 'vterm
  (keymap-set vterm-mode-map "C-`" #'my/toggle-terminal))

(defun my/org-line-spacing ()
  "Set line spacing and heading sizes in Org buffers."
  (cl-loop for level from 1 to 3
           for scale in '(1.5 1.3 1.15)
           do (face-remap-add-relative (intern (format "org-level-%d" level))
                                       :height scale))
  (setq-local line-spacing 0.05))

(add-hook 'org-mode-hook #'my/org-line-spacing)
(add-hook 'org-mode-hook #'visual-line-mode)

(defun my/org-quit-on-parser-cancel (parse &rest args)
  "Propagate a user cancellation after Org has reset its parser cache."
  (condition-case err
      (apply parse args)
    (error
     (if (and quit-flag
              (eq (car err) 'error)
              (string-prefix-p "org-element: Parsing aborted by user."
                               (error-message-string err)))
         (progn
           (setq quit-flag nil)
           (signal 'quit nil))
       (signal (car err) (cdr err))))))

(with-eval-after-load 'org-element
  (when (fboundp 'org-element--parse-to)
    (advice-add 'org-element--parse-to :around #'my/org-quit-on-parser-cancel)))

(setq org-startup-indented t
      org-indent-indentation-per-level 1
      org-cycle-include-plain-lists t
      org-ellipsis " ▷"
      org-hide-emphasis-markers t)

(with-eval-after-load 'org
  (set-face-attribute 'org-ellipsis nil
                      :family "Iosevka Nerd Font Mono" :height 0.75
                      :inherit 'link :foreground 'unspecified :underline nil))

(setq shift-select-mode t
      org-support-shift-select 'always)

(defun my/org-appear-outside-code (current-element)
  "Skip inline markup detection in source code."
  (unless (or (get-text-property (point) 'src-block)
              (my/org-src-start (point)))
    (funcall current-element)))

(use-package org-appear
  :ensure t
  :hook (org-mode . org-appear-mode)
  :init
  (setq org-hidden-keywords '(title)
        org-appear-autolinks t
        org-appear-autoentities t
        org-appear-autosubmarkers t
        org-appear-autokeywords t)
  :config
  (advice-add 'org-appear--current-elem :around #'my/org-appear-outside-code))

(defun my/org-toggle-emphasis (marker)
  "Toggle MARKER around the region or word, or insert an empty pair."
  (let* ((region (use-region-p))
         (bounds
          (cond
           (region (cons (region-beginning) (region-end)))
           ((and (eq (char-before) marker) (eq (char-after) marker))
            (cons (point) (point)))
           ((bounds-of-thing-at-point 'word))
           (t
            (save-excursion
              (cond ((eq (char-after) marker) (forward-char))
                    ((eq (char-before) marker) (backward-char)))
              (when-let* ((word (bounds-of-thing-at-point 'word))
                          ((eq (char-before (car word)) marker))
                          ((eq (char-after (cdr word)) marker)))
                word)))))
         (beg (car bounds))
         (end (cdr bounds)))
    (cond
     ((null bounds)
      (insert marker marker)
      (backward-char))
     ((and (eq (char-before beg) marker) (eq (char-after end) marker))
      (save-excursion
        (goto-char end)
        (delete-char 1)
        (goto-char beg)
        (delete-char -1)))
     ((and region (> (- end beg) 1)
           (eq (char-after beg) marker) (eq (char-before end) marker))
      (save-excursion
        (goto-char end)
        (delete-char -1)
        (goto-char beg)
        (delete-char 1)))
     (t
      (save-excursion
        (goto-char end)
        (insert marker)
        (goto-char beg)
        (insert marker))
      (when region
        (if (= (point) beg) (forward-char) (set-marker (mark-marker) (1+ beg))))))
    (when region (setq deactivate-mark nil))))

(defun my/org-decode-ctrl-i (&optional _prompt)
  "Distinguish graphical Ctrl-I from the physical Tab key in Org."
  (if (and (display-graphic-p) (derived-mode-p 'org-mode)) [C-i] "\t"))

(defun my/org-setup-ctrl-i (frame)
  "Set up Ctrl-I on the graphical terminal of FRAME."
  (when (display-graphic-p frame)
    (with-selected-frame frame
      (define-key input-decode-map [?\C-i] #'my/org-decode-ctrl-i))))

(with-eval-after-load 'org
  (mapc #'my/org-setup-ctrl-i (frame-list))
  (add-hook 'after-make-frame-functions #'my/org-setup-ctrl-i)
  (dolist (binding '(("C-b" . ?*) ("<C-i>" . ?/) ("C-c I" . ?/)
                     ("C-c u" . ?_) ("C-c r" . ?+)
                     ("C-c k" . ?~) ("C-c e" . ?=)))
    (let ((marker (cdr binding)))
      (define-key org-mode-map (kbd (car binding))
                  (lambda () (interactive) (my/org-toggle-emphasis marker))))))

(use-package olivetti
  :ensure t
  :bind ("C-c o" . olivetti-mode)
  :custom (olivetti-body-width 90)
  :hook (org-mode . olivetti-mode))

(use-package org-sticky-header
  :ensure t
  :hook (org-mode . org-sticky-header-mode))

(use-package org-modern
  :ensure t
  :hook ((org-mode . org-modern-mode)
         (org-agenda-finalize . org-modern-agenda))
  :init
  (setq org-modern-star 'replace
        org-modern-replace-stars " "
        org-modern-list '((?- . "•") (?+ . "◦") (?* . "▪"))
        org-modern-checkbox '((?X . "☑") (?- . "◩") (?\s . "☐"))
        org-modern-table t
        org-modern-tag t
        org-modern-timestamp t
        org-modern-block-fringe nil
        org-modern-keyword '(("caption" nil) ("name" nil) ("header" nil)
                             ("headers" nil) (t . t))
        org-modern-block-name '(("quote" "❝" "❞")
                                ("src" nil nil)
                                (t "▏" "▏"))))

(defconst my/org-src-metadata
  "^[ \t]*#\\+\\(caption\\|name\\|headers?\\|attr_[[:alnum:]_]+\\):[ \t]*\\(.*\\)$")

(defun my/org-src-label (language args)
  "Build a label for LANGUAGE and ARGS, moving to the first metadata line."
  (let ((title (propertize (if (string-empty-p language) "⌘" (concat "⌘  " language))
                           'face 'my/org-src-title))
        name captions headers vars)
    (while (and (not (bobp))
                (save-excursion (forward-line -1) (looking-at my/org-src-metadata)))
      (forward-line -1)
      (let ((value (string-trim (match-string-no-properties 2))))
        (pcase (downcase (match-string-no-properties 1))
          ("name" (setq name value))
          ("caption" (push value captions))
          ((or "header" "headers") (push value headers)))))
    (if (not (or name captions)) title
      (dolist (line (append headers (list args)))
        (dolist (arg (ignore-errors (org-babel-parse-header-arguments line t)))
          (when (eq (car arg) :var) (push (format "%s" (cdr arg)) vars))))
      (concat title
              (when name
                (propertize (format "  ‹%s›" name) 'face 'font-lock-function-name-face))
              (when captions
                (propertize (concat "  " (string-join captions " ")) 'face 'my/org-src-title))
              (when vars
                (propertize (concat "  ƒ " (truncate-string-to-width
                                            (string-join (nreverse vars) " · ")
                                            70 nil nil "…"))
                            'face 'font-lock-variable-name-face))))))

(defconst my/org-src-marker "^[ \t]*#\\+\\(begin\\|end\\)_src\\b")

(defun my/org-src-start (pos)
  "Find the opening delimiter at or before POS without invoking the parser."
  (save-excursion
    (save-match-data
      (goto-char pos)
      (beginning-of-line)
      (let ((case-fold-search t))
        (when (or (looking-at "^[ \t]*#\\+begin_src\\b")
                  (and (re-search-backward my/org-src-marker nil t)
                       (equal (downcase (match-string-no-properties 1)) "begin")))
          (point))))))

(defun my/org-extend-src-region ()
  "Start fontification at the opening delimiter of a partial block."
  (when-let* ((start (my/org-src-start font-lock-beg))
              ((< start font-lock-beg)))
    (setq font-lock-beg start)
    t))

(defvar-local my/org-active-src nil)
(defvar-local my/org-src-edit-line nil
  "Line selected for editing before JIT redisplay moves point.")

(defun my/org-src-display (part reveal)
  "Reveal the original text of PART while editing its delimiter."
  (if-let* ((label (overlay-get part 'my/org-label)))
      (overlay-put part 'display (unless reveal label))
    (overlay-put part 'invisible (unless reveal t))))

(defun my/org-src-update ()
  "Reveal only the delimiter line being edited."
  (setq my/org-src-edit-line (line-beginning-position))
  (let ((part (cl-find-if (lambda (ov) (overlay-get ov 'my/org-delimiter))
                          (overlays-at my/org-src-edit-line))))
    (unless (eq part my/org-active-src)
      (when my/org-active-src (my/org-src-display my/org-active-src nil))
      (when part (my/org-src-display part t))
      (setq my/org-active-src part))))

(defun my/org-src-decorate ()
  "Decorate the matched source header and advance past the closing line."
  (let* ((lang (or (match-string-no-properties 1) ""))
         (args (match-string-no-properties 2))
         (top (line-end-position))
         (label (my/org-src-label lang args))
         (start (point))
         (help (buffer-substring-no-properties start top)))
    (goto-char top)
    (when (re-search-forward "^[ \t]*#\\+end_src[ \t]*$" nil t)
      (let* ((bottom (match-beginning 0))
             (limit (progn (forward-line) (point)))
             (block (make-overlay start bottom))
             (head (make-overlay start top))
             (foot (make-overlay bottom limit))
             (padding (propertize "  " 'face 'org-block)))
        (overlay-put block 'my/org-delimiters (list head foot))
        (overlay-put block 'line-prefix padding)
        (overlay-put block 'wrap-prefix padding)
        (overlay-put head 'help-echo help)
        (overlay-put head 'my/org-label (propertize label 'help-echo help))
        (dolist (part (list head foot))
          (overlay-put part 'my/org-delimiter t)
          (overlay-put part 'priority 10)
          (overlay-put part 'evaporate t)
          (if (and my/org-src-edit-line
                   (<= (overlay-start part) my/org-src-edit-line)
                   (< my/org-src-edit-line (overlay-end part)))
              (setq my/org-active-src part)
            (my/org-src-display part nil)))
        (overlay-put block 'evaporate t)))))

(defun my/org-block-padding (beg end)
  "Refresh block decorations even when redisplay begins inside a block."
  (save-excursion
    (save-match-data
      (let ((case-fold-search t))
        (goto-char (or (my/org-src-start beg) beg))
        (beginning-of-line)
        (save-excursion
          (goto-char end)
          (beginning-of-line)
          (while (looking-at-p my/org-src-metadata) (forward-line))
          (setq end (line-end-position)))
        (dolist (block (overlays-in (point) end))
          (when-let* ((parts (overlay-get block 'my/org-delimiters)))
            (goto-char (min (point) (max (point-min) (overlay-start block))))
            (setq end (max end (min (point-max) (overlay-end block))))
            (mapc #'delete-overlay parts)
            (delete-overlay block)))
        (while (and (< (point) end)
                    (re-search-forward
                     "^[ \t]*#\\+begin_src\\b[ \t]*\\([^ \t\n]*\\)\\(.*\\)$" end t))
          (beginning-of-line)
          (my/org-src-decorate))))))

(defun my/org-block-layout ()
  "Keep source labels and native highlighting in sync."
  (add-hook 'font-lock-extend-region-functions #'my/org-extend-src-region 90 t)
  (add-hook 'jit-lock-functions #'my/org-block-padding 90 t)
  (add-hook 'post-command-hook #'my/org-src-update nil t))

(with-eval-after-load 'org
  (dolist (face '(org-block org-block-begin-line))
    (set-face-attribute face nil :extend t))
  (set-face-attribute 'org-block-end-line nil :inherit 'shadow
                      :extend nil :background 'unspecified))
(add-hook 'org-mode-hook #'my/org-block-layout)

(setq org-fontify-quote-and-verse-blocks t
      org-src-fontify-natively t
      org-pretty-entities t
      org-startup-with-inline-images t
      org-image-max-width 0.9)

(with-eval-after-load 'org
  (set-face-attribute 'org-quote nil :slant 'italic :extend t))

(use-package org-download
  :ensure t
  :after org
  :bind (:map org-mode-map ("C-c v" . org-download-screenshot))
  :hook (org-mode . org-download-enable)
  :init
  (setq org-download-screenshot-method "wl-paste --type image/png > %s"
        org-download-method 'directory
        org-download-image-dir "./images"
        org-download-heading-lvl nil))

(use-package org-fragtog
  :ensure t
  :init
  (when (and (executable-find "latex") (executable-find "dvisvgm"))
    (setq org-preview-latex-default-process 'dvisvgm
          org-startup-with-latex-preview t)
    (add-hook 'org-mode-hook #'org-fragtog-mode)))

(keymap-global-set "C-c a" #'org-agenda)
(use-package org-super-agenda
  :ensure t
  :after org-agenda
  :config
  (setq org-super-agenda-groups
        '((:name "Просрочено" :deadline past)
          (:name "Сегодня" :time-grid t :scheduled today :deadline today)
          (:name "Высокий приоритет" :priority "A")
          (:name "Остальные задачи" :todo "TODO")))
  (org-super-agenda-mode 1))

(setq org-directory (expand-file-name "~/syn/org/")
      org-id-locations-file (expand-file-name "org-id-locations" my/state-directory))

(use-package org-roam
  :ensure t
  :demand t
  :init
  (setq org-roam-directory (file-truename (expand-file-name "notes/" org-directory))
        org-roam-db-location (expand-file-name "org-roam.db" my/state-directory))
  (make-directory org-roam-directory t)
  :bind (("C-c n f" . org-roam-node-find)
         ("C-c n i" . org-roam-node-insert)
         ("C-c n c" . org-roam-capture)
         ("C-c n b" . org-roam-buffer-toggle))
  :config
  (org-roam-db-autosync-mode 1))

(use-package d2-mode
  :ensure t
  :demand t
  :mode "\\.d2\\'")

(use-package mermaid-mode
  :ensure t
  :demand t
  :mode ("\\.mmd\\'" "\\.mermaid\\'"))

;; Load Babel backends last because both major modes define executors.
(use-package ob-d2
  :ensure t
  :demand t)

(use-package ob-mermaid
  :ensure t
  :demand t
  :init
  (when-let* ((cli (or (executable-find "mmdc")
                       (let ((path (expand-file-name "~/.volta/bin/mmdc")))
                         (when (file-executable-p path) path)))))
    (setq ob-mermaid-cli-path cli
          mermaid-mmdc-location cli)))

(setq org-plantuml-exec-mode 'plantuml)

(defun my/org-preview-diagram ()
  "Refresh the image link produced by the current diagram block."
  (when (and (display-images-p) (derived-mode-p 'org-mode))
    (save-excursion
      (when (and org-babel-current-src-block-location
                 (progn (goto-char org-babel-current-src-block-location)
                        (looking-at-p "[ \t]*#\\+begin_src[ \t]+\\(?:d2\\|mermaid\\|dot\\|plantuml\\)\\b")))
        (when-let* ((result (org-babel-where-is-src-block-result)))
          (goto-char result)
          (forward-line)
          (org-link-preview-region nil t (point) (org-babel-result-end)))))))

(add-hook 'org-babel-after-execute-hook #'my/org-preview-diagram)

(setq org-confirm-babel-evaluate t)
(org-babel-do-load-languages
 'org-babel-load-languages
 '((emacs-lisp . t) (shell . t) (python . t) (C . t)
   (js . t) (sql . t) (dot . t) (plantuml . t) (d2 . t) (mermaid . t)))

(defun my/babel-arguments (language)
  "Return common and LANGUAGE-specific Babel arguments and their choices."
  (let ((symbol (intern-soft (concat "org-babel-header-args:" language))))
    (org-babel-combine-header-arg-lists
     org-babel-common-header-args-w-values
     (when (and symbol (boundp symbol)) (symbol-value symbol))
     (pcase language
       ("sql" '((engine (postgresql postgres sqlite mysql))
                (dbhost . :any) (dbport . :any) (dbuser . :any) (database . :any)))
       ("d2" '((flags . :any)))
       ("mermaid" '((theme (default neutral dark forest))
                    (width . :any) (height . :any) (scale (1 2 3))
                    (background-color (transparent white))
                    (mermaid-config-file . :any) (css-file . :any)
                    (puppeteer-config-file . :any)))
       ("dot" '((cmd (dot neato fdp sfdp twopi circo))))
       ("plantuml" '((java . :any)))))))

(defun my/babel-data-names ()
  "List named tables and source blocks in the current document."
  (org-element-map (org-element-parse-buffer 'element) '(table src-block)
    (lambda (element) (org-element-property :name element))))

(defun my/babel-capf ()
  "Complete Babel syntax at point without evaluating blocks."
  (let* ((case-fold-search t)
         (end (point))
         (line (buffer-substring-no-properties (line-beginning-position) end))
         (token (car (last (split-string line "[ \t]"))))
         (beg (- end (length token)))
         (manual (memq this-command '(my/completion-menu completion-at-point)))
         candidates kind)
    (cond
     ((string-match "^[ \t]*#\\+begin_src[ \t]+\\([^ \t]*\\)\\'" line)
      (setq candidates (delete-dups
                        (append (mapcar (lambda (entry) (symbol-name (car entry)))
                                        org-babel-load-languages)
                                '("bash" "sh" "json" "yaml" "typescript" "rust" "text")))
            kind 'module))
     ((string-match "^[ \t]*#\\+\\(?:begin_src[ \t]+\\([^ \t]+\\)\\|headers?:\\)[ \t]+" line)
      (let* ((lang (or (match-string 1 line) ""))
             (args (my/babel-arguments lang))
             (prefix (substring line 0 (- (length line) (length token)))))
        (cond
         ((string-prefix-p ":" token)
          (setq candidates (mapcar (lambda (arg) (concat ":" (symbol-name (car arg)))) args)
                kind 'property))
         ((and (string-match "[ \t]:var[ \t]+\\'" prefix)
               (string-match "^[^=]+=\\([^=]*\\)\\'" token))
          (setq beg (+ beg (match-beginning 1))
                candidates (my/babel-data-names)
                kind 'reference))
         ((string-match "[ \t]:\\([[:alnum:]_-]+\\)\\(?:[ \t]+[^: \t][^ \t]*\\)*[ \t]+\\'" prefix)
          (let ((values (cdr (assq (intern-soft (downcase (match-string 1 prefix))) args))))
            (when (listp values)
              (setq candidates (mapcar #'symbol-name (flatten-tree values))
                    kind 'value))))
         ((and manual (string-empty-p token))
          (setq candidates (mapcar (lambda (arg) (concat ":" (symbol-name (car arg)))) args)
                kind 'property)))))
     ((or (string-match "^[ \t]*#\\+call:[ \t]*\\([^ \t(]*\\)\\'" line)
          (string-match "<<\\([^<> \t]*\\)\\'" line))
      (setq beg (+ (line-beginning-position) (match-beginning 1))
            candidates (org-babel-src-block-names)
            kind 'reference))
     ((string-match "^[ \t]*\\(#\\+[[:alpha:]_]*\\)\\'" line)
      (setq candidates '("#+begin_src" "#+end_src" "#+name:" "#+caption:"
                         "#+header:" "#+call:" "#+results:" "#+property:")
            kind 'keyword)))
    (when candidates
      (list beg end candidates :exclusive 'no
            :company-kind (lambda (_) kind)
            :annotation-function
            (lambda (item)
              (pcase item
                (":results" "  формат и размещение вывода")
                (":var" "  входная переменная")
                (":exports" "  что экспортировать")
                (":engine" "  движок SQL")
                (":file" "  файл результата")
                (":flags" "  параметры D2")
                (":theme" "  тема Mermaid")
                (":scale" "  масштаб изображения")
                (":cmd" "  движок Graphviz")
                (":tangle" "  файл для выгрузки")
                (":session" "  сеанс выполнения")
                (":noweb" "  подстановка именованных блоков")
                (":dir" "  рабочий каталог")))))))

(defun my/babel-completion-setup ()
  "Give Babel markup priority over completion inside code."
  (add-hook 'completion-at-point-functions #'my/babel-capf -60 t))

(add-hook 'org-mode-hook #'my/babel-completion-setup)

(defun my/jid-input ()
  "Read JSON from the region, an Org block or its result, or the buffer."
  (cond
   ((use-region-p) (buffer-substring-no-properties (region-beginning) (region-end)))
   ((derived-mode-p 'org-mode)
    (save-excursion
      (let ((element (org-element-at-point)))
        (when (and (org-element-type-p element 'src-block)
                   (not (member (org-element-property :language element) '("json" "json-ts"))))
          (goto-char (or (org-babel-where-is-src-block-result)
                         (user-error "No saved result for this block")))
          (forward-line)
          (setq element (org-element-at-point)))
        (pcase (org-element-type element)
          ('table
           (unless (org-at-table-p)
             (goto-char (org-element-property :post-affiliated element)))
           (string-trim (org-table-get-field (when (zerop (org-table-current-column)) 1))))
          ((or 'src-block 'example-block 'fixed-width 'export-block)
           (org-element-property :value element))
          (_ (user-error "Select JSON or move to a JSON block or its result"))))))
   (t (buffer-substring-no-properties (point-min) (point-max)))))

(defun my/jid ()
  "Explore JSON in a dedicated local Vterm session."
  (interactive)
  (unless (executable-find "jid") (user-error "jid is missing from PATH"))
  (require 'vterm)
  (let* ((data (my/jid-input))
         (default-directory (expand-file-name "~/"))
         (coding-system-for-write 'utf-8-unix)
         (file (make-temp-file "emacs-jid-" nil ".json" data))
         (path (shell-quote-argument file))
         (vterm-kill-buffer-on-exit nil)
         (vterm-shell (format "sh -c 'rm -f -- \"$1\" && exec jid -p' jid %s < %s"
                              path path)))
    (condition-case err
        (vterm-other-window (generate-new-buffer-name "*jid*"))
      (error (delete-file file) (signal (car err) (cdr err))))))

(with-eval-after-load 'org
  (keymap-set org-mode-map "C-c j" #'my/jid))
(dolist (mode '(json-mode js-json-mode json-ts-mode))
  (add-hook (intern (format "%s-hook" mode))
            (lambda () (local-set-key (kbd "C-c j") #'my/jid))))

(use-package org-transclusion
  :ensure t
  :bind (:map org-mode-map
              ("C-c n t" . org-transclusion-add)
              ("C-c n T" . org-transclusion-remove)))

(use-package org-remark
  :ensure t
  :demand t
  :bind (("C-c n m" . org-remark-mark)
         ("C-c n o" . org-remark-open)
         ("C-c n r" . org-remark-remove))
  :init
  (setq org-remark-notes-file-name (expand-file-name "marginalia.org" org-directory))
  :config
  (org-remark-global-tracking-mode 1))
