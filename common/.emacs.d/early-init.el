;;; early-init.el --- Early startup -*- lexical-binding: t; -*-

(menu-bar-mode -1)
(tool-bar-mode -1)
(scroll-bar-mode -1)
(add-to-list 'default-frame-alist '(internal-border-width . 10))

(setq frame-resize-pixelwise t
      frame-inhibit-implied-resize 'force)
(add-to-list 'default-frame-alist '(height . 0.85))

(add-to-list 'default-frame-alist '(font . "Iosevka Nerd Font Mono-12"))
(add-to-list 'default-frame-alist '(alpha-background . 92))

(require 'xdg)
(setq package-user-dir (expand-file-name "emacs-new/elpa" (xdg-data-home)))
(when (native-comp-available-p)
  (startup-redirect-eln-cache
   (expand-file-name "emacs-new/eln-cache/" (xdg-cache-home))))
