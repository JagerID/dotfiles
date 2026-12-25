;;; morg.el --- generated from config.org -*- lexical-binding: t -*-

(require 'morg-templates)

  (defvar root-dir             (expand-file-name "~/syn"))
  (defvar books-dir            (expand-file-name "books/"        root-dir))
  (defvar org-dir              (expand-file-name "org/"          root-dir))
  (defvar org-notes-dir        (expand-file-name "notes/"        org-dir))
  (defvar org-notes-file       (expand-file-name "index.org"     org-dir))
  (defvar org-attachments-dir  (expand-file-name "attachments/"  org-dir))
  (defvar org-tasks-file       (expand-file-name "tasks.org"     org-dir))
  (defvar org-agenda-fls       (list org-tasks-file))
  (make-directory books-dir            t)
  (make-directory org-notes-dir        t)
  (make-directory (expand-file-name "inbox/" org-notes-dir) t)
  (make-directory (expand-file-name "terms/" org-notes-dir) t)
  (make-directory (expand-file-name "daily/" org-notes-dir) t)
  (make-directory (expand-file-name "trips/" org-notes-dir) t)
  (make-directory org-attachments-dir  t)

  (defvar morg-trip-last-file nil
    "Последний файл поездки (если capture не из открытого trips/).")

  ;; --- поездка: один файл -------------------------------------------------------
  ;; Траты — строки под днём: «- 32 TRY батончик» или одна «- 97 TRY».
  ;; Остаток дня D = дни с #+trip_start по D × #+per_day минус траты строго до D.
  ;; Имя файла: slug #+title + «--» + #+trip_start, правится при сохранении.

  (defun morg-trip-file ()
    "Файл поездки: текущий trips/-буфер или выбор; запомнить."
    (if (morg-trip--this-file-p)
        (setq morg-trip-last-file buffer-file-name)
      (let* ((dir (expand-file-name "trips/" org-notes-dir))
             (files (directory-files dir t "\\.org\\'"))
             (names (mapcar #'file-name-nondirectory files))
             (default (when (and morg-trip-last-file
                                 (file-exists-p morg-trip-last-file))
                        (file-name-nondirectory morg-trip-last-file)))
             (choice
              (if (null names)
                  (user-error "Нет файлов в %s — создайте поездку (C-c n c T)" dir)
                (completing-read
                 (if default (format "Поездка (default %s): " default) "Поездка: ")
                 names nil t nil nil default))))
        (setq morg-trip-last-file (expand-file-name choice dir)))))

  (defvar org-capture-plist) ;; объявлен в org-capture; помечаем спецпеременной до загрузки org

  (defvar morg-trip-capture-answers nil
    "Ответы мастера новой поездки на время одного org-capture.")

  (defvar morg-trip-capture-token nil
    "org-capture-plist, для которого собраны `morg-trip-capture-answers'.")

  (defvar-local morg-trip--balance-ran nil
    "Не-nil, если этот буфер только что посчитал `morg-trip-balance'.")

  (defun morg-trip--reset-answers-if-new-capture ()
    (unless (eq morg-trip-capture-token org-capture-plist)
      (setq morg-trip-capture-token org-capture-plist
            morg-trip-capture-answers nil)))

  (defun morg-trip--answer (key ask)
    "Запомнить ответ ASK под KEY на время текущего capture."
    (morg-trip--reset-answers-if-new-capture)
    (or (plist-get morg-trip-capture-answers key)
        (let ((v (funcall ask)))
          (setq morg-trip-capture-answers
                (plist-put morg-trip-capture-answers key v))
          v)))

  (defun morg-trip--ask-number (prompt default)
    (let ((s (string-trim (read-string prompt default))))
      (if (string-empty-p s) default s)))

  (defun morg-trip-start-date (_node)
    (morg-trip--answer :start
      (lambda () (org-read-date nil nil nil "Начало поездки: "))))

  (defun morg-trip-end-date (_node)
    (morg-trip--answer :end
      (lambda () (org-read-date nil nil nil "Конец поездки: "))))

  (defun morg-trip-per-day (_node)
    (morg-trip--answer :per
      (lambda () (morg-trip--ask-number "Суточные, ₽ в день: " "3000"))))

  (defun morg-trip-budget (_node)
    (morg-trip--answer :budget
      (lambda () (morg-trip--ask-number "Всего выдано, ₽: " "195000"))))

  (defun morg-trip-rub-per-try (_node)
    (morg-trip--answer :try
      (lambda () (morg-trip--ask-number "Курс, ₽ за 1 ₺: " "1.67"))))

  (defun morg-trip-rub-per-usd (_node)
    (morg-trip--answer :usd
      (lambda () (morg-trip--ask-number "Курс, ₽ за 1 $: " "46.88"))))

  (defun morg-trip-read-date ()
    "Дата траты (YYYY-MM-DD). Пустой ввод — сегодня, можно «-1» или календарь."
    (org-read-date nil nil nil "Дата траты: "))

  (defun morg-trip--keyword (name)
    "Значение #+NAME: в текущем буфере или nil."
    (let ((v (cdr (assoc-string name (org-collect-keywords (list name))))))
      (when (consp v) (setq v (car v)))
      (setq v (and (stringp v) (string-trim v)))
      (unless (or (null v) (string-empty-p v)) v)))

  (defun morg-trip--num (cell)
    "Число из ячейки или строки. Запятая — десятичный разделитель."
    (cond ((numberp cell) (float cell))
          ((stringp cell)
           (let ((s (string-trim cell)))
             (when (string-match "\\`[-+]?[0-9]+\\(?:[.,][0-9]+\\)?\\'" s)
               (string-to-number (subst-char-in-string ?, ?. s)))))
          (t nil)))

  (defun morg-trip--keyword-num (name)
    (morg-trip--num (morg-trip--keyword name)))

  (defun morg-trip--fmt (n)
    "Деньги без хвостовых нулей."
    (let ((s (replace-regexp-in-string "\\.?0+\\'" "" (format "%.2f" n))))
      (if (string-empty-p s) "0" s)))

  (defun morg-trip--fmt-or (n)
    (if (numberp n) (morg-trip--fmt n) "?"))

  (defun morg-trip--date-cell (cell)
    (let ((s (format "%s" (or cell ""))))
      (when (string-match "\\([0-9]\\{4\\}-[0-9]\\{2\\}-[0-9]\\{2\\}\\)" s)
        (match-string 1 s))))

  (defun morg-trip--next-date (date)
    (format-time-string
     "%Y-%m-%d"
     (time-add (org-read-date nil t (concat date " 12:00")) 86400)))

  (defun morg-trip--date-range (start end)
    (let (acc)
      (while (and start end (not (string< end start)))
        (push start acc)
        (setq start (morg-trip--next-date start)))
      (nreverse acc)))

  (defun morg-trip--day-index (start date)
    "Номер DATE, считая START первым днём."
    (let ((n 1) (d start))
      (while (string< d date)
        (setq d (morg-trip--next-date d)
              n (1+ n)))
      n))

  (defun morg-trip--stamp (date)
    (format-time-string (org-time-stamp-format)
                        (org-read-date nil t (concat date " 12:00"))))

  (defun morg-trip-days-skeleton ()
    "Заголовки дней от начала до конца поездки. Курсор — на сегодняшнем."
    (morg-trip--reset-answers-if-new-capture)
    (let* ((start (plist-get morg-trip-capture-answers :start))
           (end (plist-get morg-trip-capture-answers :end))
           (today (format-time-string "%Y-%m-%d"))
           (in (and start end (not (string< today start)) (not (string< end today)))))
      (if (not (and start end))
          "%?"
        (concat
         (unless in "%?\n")
         (mapconcat
          (lambda (d)
            (format "** %s\n%s" (morg-trip--stamp d)
                    (if (and in (string= d today)) "%?\n" "")))
          (morg-trip--date-range start end)
          "\n")))))

  (defun morg-trip--rates ()
    (list :try (morg-trip--keyword-num "RUB_PER_TRY")
          :usd (morg-trip--keyword-num "RUB_PER_USD")
          :eur (morg-trip--keyword-num "RUB_PER_EUR")))

  (defun morg-trip--to-rub (amount currency rates)
    (pcase currency
      ("RUB" amount)
      ("TRY" (let ((r (plist-get rates :try))) (and r (* amount r))))
      ("USD" (let ((r (plist-get rates :usd))) (and r (* amount r))))
      ("EUR" (let ((r (plist-get rates :eur))) (and r (* amount r))))
      (_ nil)))

  (defun morg-trip--sym (currency)
    (pcase currency
      ("RUB" "₽") ("TRY" "₺") ("USD" "$") ("EUR" "€") (_ currency)))

  (defun morg-trip--format-buckets (by)
    (mapconcat (lambda (k)
                 (format "%s %s" (morg-trip--fmt (gethash k by)) (morg-trip--sym k)))
               (sort (hash-table-keys by) #'string<)
               " + "))

  (defconst morg-trip--expense-re
    (concat "^[ \t]*[-+][ \t]+"
            "\\([0-9]+\\(?:[.,][0-9]+\\)?\\)[ \t]*"
            "\\(TRY\\|RUB\\|USD\\|EUR\\|₺\\|₽\\|\\$\\|€\\)"
            "\\(?:[ \t]+\\(.*\\)\\)?[ \t]*$")
    "Строка траты: «- 32 TRY батончик» или «- 97 TRY».")

  (defun morg-trip--parse-currency (raw)
    (pcase (upcase (string-trim raw))
      ((or "TRY" "₺") "TRY")
      ((or "RUB" "₽") "RUB")
      ((or "USD" "$") "USD")
      ((or "EUR" "€") "EUR")
      (c c)))

  (defun morg-trip--parse-expense-line (line)
    "Из строки траты вернуть (amount currency) или nil."
    (when (string-match morg-trip--expense-re line)
      (let* ((raw-amt (match-string 1 line))
             (raw-cur (match-string 2 line))
             (amt (morg-trip--num raw-amt))
             (cur (and raw-cur (morg-trip--parse-currency raw-cur))))
        (and amt cur (list amt cur)))))

  (defun morg-trip--day-body-end ()
    "Конец тела текущего заголовка дня (до следующего ** или *)."
    (save-excursion
      (forward-line 1)
      (let ((end (point-max)))
        (when (re-search-forward "^\\*\\{1,2\\} " nil t)
          (setq end (match-beginning 0)))
        end)))

  (defun morg-trip--collect-expenses ()
    "Все траты из дней: список (date amount currency)."
    (let (acc)
      (save-excursion
        (goto-char (point-min))
        (while (re-search-forward "^\\*\\* " nil t)
          (let* ((head (buffer-substring (line-beginning-position)
                                         (line-end-position)))
                 (date (morg-trip--date-cell head))
                 (end (and date (morg-trip--day-body-end))))
            (when date
              (save-excursion
                (forward-line 1)
                (while (< (point) end)
                  (let* ((line (buffer-substring (line-beginning-position)
                                                (line-end-position)))
                         (exp (morg-trip--parse-expense-line line)))
                    (when exp
                      (push (list date (nth 0 exp) (nth 1 exp)) acc)))
                  (forward-line 1)))))))
      (nreverse acc)))

  (defun morg-trip--spent-before (rows date rates)
    "Траты строго раньше DATE: как ввели и сумма в ₽ (или nil)."
    (let ((by (make-hash-table :test #'equal))
          (rub 0.0)
          (ok t)
          (any nil))
      (dolist (row rows)
        (when (string< (car row) date)
          (setq any t)
          (let ((part (morg-trip--to-rub (nth 1 row) (nth 2 row) rates)))
            (puthash (nth 2 row) (+ (nth 1 row) (gethash (nth 2 row) by 0.0)) by)
            (if part (setq rub (+ rub part)) (setq ok nil)))))
      (list (if any (morg-trip--format-buckets by) "0")
            (and ok rub))))

  (defun morg-trip--label (alloc alloc-try raw left left-try)
    (let ((a (format "%s ₽ / %s ₺" (morg-trip--fmt alloc) (morg-trip--fmt-or alloc-try)))
          (l (format "%s ₽ / %s ₺" (morg-trip--fmt-or left) (morg-trip--fmt-or left-try))))
      (if (equal raw "0") a (format "%s − %s = %s" a raw l))))

  (defun morg-trip--report (&optional rows)
    "Алист (дата . подпись) и строки таблицы остатка, без шапки."
    (let* ((rows (or rows (morg-trip--collect-expenses)))
           (start (or (morg-trip--keyword "TRIP_START")
                      (user-error "Нет #+trip_start")))
           (end (morg-trip--keyword "TRIP_END"))
           (per (or (morg-trip--keyword-num "PER_DAY")
                    (user-error "Нет #+per_day")))
           (rates (morg-trip--rates))
           (try (or (plist-get rates :try)
                    (user-error "Нет #+rub_per_try")))
           (today (format-time-string "%Y-%m-%d"))
           (last (if (and end (string< end today)) end today))
           (days (if (string< last start) nil (morg-trip--date-range start last)))
           labels table)
      (dolist (d days)
        (let* ((alloc (* per (morg-trip--day-index start d)))
               (spent (morg-trip--spent-before rows d rates))
               (raw (nth 0 spent))
               (rub (nth 1 spent))
               (alloc-try (/ alloc try))
               (left (and rub (- alloc rub)))
               (left-try (and left (/ left try))))
          (push (cons d (morg-trip--label alloc alloc-try raw left left-try)) labels)
          (push (list d (morg-trip--fmt alloc) (morg-trip--fmt alloc-try)
                      raw (morg-trip--fmt-or left) (morg-trip--fmt-or left-try))
                table)))
      (cons (nreverse labels) (nreverse table))))

  (defun morg-trip-balance (&optional _rows)
    "Таблица остатка. Траты читает из строк под днями.
Подписи дней дописывает `morg-trip-sync-headings'."
    (let ((table (cdr (morg-trip--report))))
      (setq morg-trip--balance-ran t)
      (cons '("день" "выделено ₽" "выделено ₺" "траты раньше" "остаток ₽" "остаток ₺")
            (cons 'hline table))))

  (defun morg-trip--set-suffix (label)
    (beginning-of-line)
    (if (re-search-forward " :: " (line-end-position) t)
        (delete-region (match-beginning 0) (line-end-position))
      (end-of-line))
    (insert " :: " label))

  (defun morg-trip--ensure-days-root ()
    (goto-char (point-min))
    (unless (re-search-forward "^\\* Дни\\s-*$" nil t)
      (goto-char (point-min))
      (if (re-search-forward "^\\* " nil t)
          (progn (beginning-of-line) (insert "* Дни\n\n"))
        (goto-char (point-max))
        (unless (bolp) (insert "\n"))
        (insert "* Дни\n"))))

  (defun morg-trip--upsert-day (date label)
    (goto-char (point-min))
    (re-search-forward "^\\* Дни\\s-*$")
    (beginning-of-line)
    (let* ((start (line-end-position))
           (end (save-excursion (org-end-of-subtree t) (copy-marker (point) t)))
           (stamp (morg-trip--stamp date))
           found)
      (goto-char start)
      (while (and (not found) (re-search-forward "^\\*\\* " end t))
        (when (morg-trip--date-cell
               (buffer-substring (line-beginning-position) (line-end-position)))
          (when (string= date (morg-trip--date-cell
                               (buffer-substring (line-beginning-position)
                                                 (line-end-position))))
            (setq found (line-beginning-position)))))
      (if found
          (progn (goto-char found) (morg-trip--set-suffix label))
        (goto-char start)
        (let (inserted)
          (while (and (not inserted) (re-search-forward "^\\*\\* " end t))
            (let ((d (morg-trip--date-cell
                      (buffer-substring (line-beginning-position) (line-end-position)))))
              (when (and d (string< date d))
                (beginning-of-line)
                (insert (format "** %s :: %s\n\n" stamp label))
                (setq inserted t))))
          (unless inserted
            (goto-char end)
            (unless (bolp) (insert "\n"))
            (insert (format "** %s :: %s\n\n" stamp label)))))
      (set-marker end nil)))

  (defun morg-trip--update-headings (labels)
    (save-excursion
      (morg-trip--ensure-days-root)
      (dolist (pair labels)
        (morg-trip--upsert-day (car pair) (cdr pair)))))

  (defun morg-trip-sync-headings (&optional rows)
    "Проставить остаток в заголовки дней."
    (morg-trip--update-headings (car (morg-trip--report rows))))

  (defun morg-trip--after-balance-block ()
    "После babel-блока balance обновить подписи дней."
    (when morg-trip--balance-ran
      (setq morg-trip--balance-ran nil)
      (morg-trip-sync-headings)))

  (add-hook 'org-babel-after-execute-hook #'morg-trip--after-balance-block)

  (defun morg-trip-refresh ()
    "Пересчитать подписи дней и таблицу остатка (если есть блок)."
    (interactive)
    (save-excursion
      (morg-trip-sync-headings)
      (when-let* ((pos (org-babel-find-named-block "balance")))
        (goto-char pos)
        (org-babel-execute-src-block))))

  (defun morg-trip-capture-refresh ()
    "Пересчёт остатка в конце capture. Ошибка не отменяет трату."
    (condition-case err
        (morg-trip-refresh)
      (error (message "Запись сохранена, остаток не обновился: %s"
                      (error-message-string err)))))

  (defun morg-trip--this-file-p ()
    (and buffer-file-name
         (file-in-directory-p
          (expand-file-name buffer-file-name)
          (file-name-as-directory (expand-file-name "trips/" org-notes-dir)))))

  (defun morg-trip--goto-or-create-day (date)
    "Встать на заголовок дня DATE; создать под * Дни, если нет."
    (morg-trip--ensure-days-root)
    (goto-char (point-min))
    (re-search-forward "^\\* Дни\\s-*$")
    (let* ((start (line-end-position))
           (end (save-excursion (org-end-of-subtree t) (point)))
           (stamp (morg-trip--stamp date))
           found)
      (goto-char start)
      (while (and (not found) (re-search-forward "^\\*\\* " end t))
        (when (equal date (morg-trip--date-cell
                           (buffer-substring (line-beginning-position)
                                             (line-end-position))))
          (setq found (line-beginning-position))))
      (if found
          (goto-char found)
        (goto-char start)
        (let (inserted)
          (while (and (not inserted) (re-search-forward "^\\*\\* " end t))
            (let ((d (morg-trip--date-cell
                      (buffer-substring (line-beginning-position)
                                        (line-end-position)))))
              (when (and d (string< date d))
                (beginning-of-line)
                (insert (format "** %s\n\n" stamp))
                (forward-line -2)
                (setq inserted t))))
          (unless inserted
            (goto-char end)
            (unless (bolp) (insert "\n"))
            (insert (format "** %s\n" stamp))
            (forward-line -1))))))

  (defun morg-trip-goto-expense-day ()
    "Для capture: спросить дату и встать на этот день."
    (morg-trip--goto-or-create-day (morg-trip-read-date)))

  (defun morg-trip--slugify (title)
    "Slug для имени файла; org-roam, если загружен."
    (if (fboundp 'org-roam-node-slugify)
        (org-roam-node-slugify title)
      (let ((s (downcase (replace-regexp-in-string "[^[:alnum:]]+" "_" title))))
        (string-trim s "_"))))

  (defun morg-trip-sync-filename ()
    "Имя файла поездки: slug #+title, затем -- и #+trip_start."
    (when (and (morg-trip--this-file-p) (morg-trip--keyword "TRIP_START"))
      (ignore-errors (require 'org-roam))
      (let* ((title (or (morg-trip--keyword "TITLE") "trip"))
             (start (morg-trip--keyword "TRIP_START"))
             (slug (morg-trip--slugify title))
             (new (expand-file-name (format "%s--%s.org" slug start)
                                    (file-name-directory buffer-file-name))))
        (when (and (not (string-empty-p slug))
                   (not (string-equal (file-truename buffer-file-name)
                                      (file-truename new))))
          (when (file-exists-p new)
            (user-error "Уже есть файл %s" (file-name-nondirectory new)))
          (if (file-exists-p buffer-file-name)
              (progn (rename-file buffer-file-name new t)
                     (set-visited-file-name new t t))
            (set-visited-file-name new t))
          (when (fboundp 'org-roam-db-update-file)
            (ignore-errors (org-roam-db-update-file new)))))))

  (defun morg-trip--before-save ()
    "Перед сохранением: имя файла и подписи остатка."
    (morg-trip-sync-filename)
    (when (morg-trip--keyword "TRIP_START")
      (condition-case err
          (morg-trip-sync-headings)
        (error (message "Остаток не пересчитался: %s"
                        (error-message-string err))))))

  (defun morg-trip--open-refresh ()
    (when (and (not (buffer-modified-p))
               (morg-trip--keyword "TRIP_START"))
      (let ((before (buffer-string)))
        (condition-case err
            (morg-trip-refresh)
          (error (message "Остаток поездки не пересчитался: %s"
                          (error-message-string err))))
        (when (string= before (buffer-string))
          (set-buffer-modified-p nil)))))

  (defun morg-trip--setup-file ()
    (when (morg-trip--this-file-p)
      (add-hook 'before-save-hook #'morg-trip--before-save nil t)
      (unless (bound-and-true-p org-capture-mode)
        (morg-trip--open-refresh))))

  (add-hook 'org-mode-hook #'morg-trip--setup-file)

  (defvar morg-capture-templates
    '(("t" "задача" entry
       (file+headline org-tasks-file "Inbox")        ; всегда tasks.org → Inbox
       "* TODO %?\n")
      ("s" "задача с датой" entry
       (file+headline org-tasks-file "Inbox")
       "* TODO %?\nSCHEDULED: %^t\n")                ; спросит дату, попадёт в agenda
      ("l" "задача со ссылкой" entry
       (file+headline org-tasks-file "Inbox")
       "* TODO %?\n%a\n")
      ;; трата: строка под выбранным днём в том же файле поездки
      ("e" "трата" item
       (file+function morg-trip-file morg-trip-goto-expense-day)
       "- %^{Сумма} %^{Валюта|TRY|RUB|USD|EUR} %^{Заметка}"
       :immediate-finish t
       :before-finalize morg-trip-capture-refresh)))

  (defvar my/org-babel-languages
    '((emacs-lisp . t)                 ; сводки трат в файлах поездок
      (shell      . t)
      (python     . t)
      (plantuml   . t)
      (sql        . t)
      (js         . t)                   ; нужен node
      (C          . t)
      (mermaid    . t)
      (d2         . t)
      (dot        . t)))

  (defun my/split-ctrl-i ()
    "В GUI-фрейме сделать C-i отдельной клавишей, не равной TAB."
    (when (display-graphic-p)
      (define-key input-decode-map [?\C-i] [C-i])))

  (defun my/org-toggle-emphasis (m)
    "Обернуть выделение (или слово у курсора) маркером M или снять его."
    (let* ((c (char-to-string m))
           (r (if (use-region-p)
                  (cons (region-beginning) (region-end))
                (bounds-of-thing-at-point 'word))))
      (if (null r)
          (progn (insert c c) (backward-char))   ; нет слова: пустая пара
        (let ((b (car r)) (e (cdr r)))
          (save-excursion
            (if (and (eq (char-before b) m) (eq (char-after e) m))
                (progn (goto-char e) (delete-char 1)   ; маркеры снаружи: снять
                       (goto-char b) (delete-char -1))
              (goto-char e) (insert c)                 ; иначе обернуть
              (goto-char b) (insert c)))
          (deactivate-mark)))))

  (defun my/org-bold ()   (interactive) (my/org-toggle-emphasis ?*))
  (defun my/org-italic () (interactive) (my/org-toggle-emphasis ?/))
  (defun my/org-code ()   (interactive) (my/org-toggle-emphasis ?~))

  (my/split-ctrl-i)
  (add-hook 'server-after-make-frame-hook #'my/split-ctrl-i)

  ;; --- размеры заголовков -------------------------------------------------
  ;; множитель к высоте основного шрифта; уровни 5-8 всегда 1.0
  (defvar morg-heading-presets
    '(("обычный"    . ((org-document-title . 1.8) (org-level-1 . 1.5) (org-level-2 . 1.3)
                       (org-level-3 . 1.15) (org-level-4 . 1.05)))
      ("крупный"    . ((org-document-title . 2.2) (org-level-1 . 1.8) (org-level-2 . 1.5)
                       (org-level-3 . 1.3) (org-level-4 . 1.15)))
      ("компактный" . ((org-document-title . 1.4) (org-level-1 . 1.2) (org-level-2 . 1.1)
                       (org-level-3 . 1.0) (org-level-4 . 1.0))))
    "Пресеты размеров заголовков: имя -> список (лицо . множитель).")

  (defvar morg-heading-preset "обычный"
    "Текущий пресет из `morg-heading-presets'.")

  ;; цвета заголовков: «Ocean ladder» (бирюзовый → голубой → синий → серо-синий)
  (defvar morg-heading-colors
    '((org-document-title . "#d6f5f0")
      (org-level-1 . "#73daca") (org-level-2 . "#7dcfff")
      (org-level-3 . "#7aa2f7") (org-level-4 . "#9aa5ce")
      (org-level-5 . "#73daca") (org-level-6 . "#7dcfff")
      (org-level-7 . "#7aa2f7") (org-level-8 . "#9aa5ce"))
    "Цвета заголовков: лицо -> цвет.")

  (defun morg-apply-heading-sizes (&rest _)
    "Применить текущий пресет размеров и цвета заголовков."
    (dolist (spec (cdr (assoc morg-heading-preset morg-heading-presets)))
      (set-face-attribute (car spec) nil :height (cdr spec) :weight 'bold))
    (dolist (face '(org-level-5 org-level-6 org-level-7 org-level-8))
      (set-face-attribute face nil :height 1.0 :weight 'bold))
    (dolist (spec morg-heading-colors)
      (when (facep (car spec))
        (set-face-attribute (car spec) nil :foreground (cdr spec)))))

  (defun morg-set-heading-preset (name)
    "Интерактивно переключить пресет размеров заголовков."
    (interactive (list (completing-read "Размер заголовков: "
                                        (mapcar #'car morg-heading-presets) nil t)))
    (setq morg-heading-preset name)
    (morg-apply-heading-sizes))

  (with-eval-after-load 'org
    (morg-apply-heading-sizes))
  ;; смена темы перезаписывает лица, применяем заново (Emacs 29+)
  (add-hook 'enable-theme-functions #'morg-apply-heading-sizes)

  ;; --- цвет обычного текста в org (вместо синеватого цвета темы) -----------
  ;; nil — оставить цвет темы
  (defvar morg-text-color "#ffffff")

  ;; --- olivetti: текст колонкой по центру ----------------------------------
  (use-package olivetti
    :custom
    (olivetti-body-width        100)
    (olivetti-minimum-body-width 60)
    :bind ("C-c o" . olivetti-mode))      ; переключатель

  ;; --- таблицы: valign отключён ---------------------------------------------
  ;; valign сам перерисовывает строки-разделители |---+---| и перекрывает линии
  ;; из morg--table-prettify (они выходили белыми). Шрифт моноширинный, поэтому
  ;; столбцы и так ровные. Нужен valign (широкие символы, смешанные шрифты) —
  ;; верните (use-package valign :hook (org-mode . valign-mode)), но линии
  ;; разделителей тогда будут рисоваться им, а не нашим кодом.

  ;; --- цвета и лица текста (палитра tokyo-night) --------------------------
  (defun morg-apply-text-faces (&rest _)
    "Цвета жирного, курсива, цитат, блоков, ссылок, метаданных и свойств."
    (let ((bg-block  "#1f2335")
          (bg-edge   "#181925")
          (muted     "#565f89")
          (muted-2   "#414868"))
      (dolist (spec
               `((bold               :foreground "#ffffff" :weight bold)
                 (italic             :foreground "#9ece6a" :slant italic)
                 (org-quote          :foreground "#a9b1d6" :background ,bg-block
                                     :slant italic :extend t)
                 ;; «карточка»: код слегка подкрашен тем же оттенком, что и шапка #+caption:
                 (org-block          :background ,(if (fboundp 'morg--mix)
                                                      (morg--mix "#7dcfff" (morg--base-bg) 0.05)
                                                    bg-block)
                                     :extend t)
                 ;; выполненные пункты списка: приглушены и зачёркнуты
                 (org-checkbox-done-text :foreground ,muted :strike-through t)
                 (org-headline-done  :foreground ,muted)
                 (org-block-begin-line :foreground ,muted :background unspecified
                                     :slant normal :extend t)
                 (org-block-end-line :foreground ,muted :background unspecified
                                     :slant normal :extend t)
                 (org-link           :foreground "#7dcfff" :underline nil)
                 ;; ~код~ как inline-код в чате Claude: красноватый текст на мягком фоне
                 (org-code           :foreground "#ff7a93" :background "#2b2f47")
                 ,@(when morg-text-color    ; таблицы того же цвета, что и текст
                     `((org-table        :foreground ,morg-text-color)
                       (org-table-row    :foreground ,morg-text-color)
                       (org-table-header :foreground ,morg-text-color)))
                 (org-meta-line      :foreground ,muted :slant italic)
                 (org-document-info-keyword :foreground ,muted :slant italic)
                 (org-document-info  :foreground ,muted :slant italic)   ; значения #+date, #+author
                 (org-drawer         :foreground ,muted-2)
                 (org-special-keyword :foreground ,muted-2 :slant italic)
                 (org-property-value :foreground ,muted)
                 (org-modern-horizontal-rule :foreground ,muted-2
                                     :strike-through ,muted-2)))
        (when (facep (car spec))
          (apply #'set-face-attribute (car spec) nil (cdr spec))))))

  (with-eval-after-load 'org
    (morg-apply-text-faces))
  (add-hook 'enable-theme-functions #'morg-apply-text-faces)

  ;; --- подсветка текущего заголовка ---------------------------------------
  (defface morg-current-heading
    '((t :background "#292e42" :extend t))
    "Фон строки заголовка, в поддереве которого находится курсор.")

  (defvar-local morg--heading-overlay nil)

  ;; --- ведущие звёздочки вложенных заголовков --------------------------------
  ;; org-indent прячет их лицом org-hide (цвет текста = цвету фона), но на подсвеченной
  ;; строке (hl-line, текущий заголовок) они проступают тёмными пятнами. Заменяем их
  ;; пустым местом той же ширины: выравнивание не меняется, самих звёздочек не видно.
  (defun morg--hide-leading-stars ()
    "Font-lock: группа 1 — ведущие звёздочки; показать пробелом такой же ширины."
    (let ((n (- (match-end 1) (match-beginning 1))))
      (put-text-property (match-beginning 1) (match-end 1)
                         'display `(space :width ,n)))
    nil)

  (with-eval-after-load 'org
    (font-lock-add-keywords
     'org-mode '(("^\\(\\*+\\)\\*[ \t]" (1 (morg--hide-leading-stars)))) t))

  ;; --- TODO-ключевые слова и даты задачи: всё в одной строке --------------------
  ;; Только отображение (display): текст в файле не меняется.
  ;;  * вместо кружка заголовка и слова TODO/NEXT/... — одна цветная иконка статуса;
  ;;  * строка SCHEDULED/DEADLINE/CLOSED под заголовком прячется, а её содержимое
  ;;    показывается в конце строки заголовка:  "○ Задача #тег  󰃭 25 ноя · ⚑ 30 ноя".
  ;; Выключить/включить: M-x morg-todo-pretty-toggle (C-c n T).
  (defvar morg-todo-pretty t "Не-nil — рисовать задачи в одну строку.")

  (defvar morg-todo-style
    '(("TODO"   "#f7768e" "nf-md-checkbox_blank_circle_outline" "○")
      ("NEXT"   "#7aa2f7" "nf-md-arrow_right_circle"            "▶")
      ("WAIT"   "#e0af68" "nf-md-timer_sand"                    "⏳")
      ("DONE"   "#9ece6a" "nf-md-check_circle"                  "✔")
      ("CANCEL" "#565f89" "nf-md-close_circle"                  "✘"))
    "(КЛЮЧЕВОЕ-СЛОВО ЦВЕТ ИМЯ-ИКОНКИ-NERD ЗАПАСНОЙ-СИМВОЛ).")

  (defvar morg--todo-cache (make-hash-table :test 'equal))

  (defun morg--nicon (name fallback color)
    "Иконка nerd-icons NAME (или FALLBACK), окрашенная в COLOR."
    (let ((s (copy-sequence
              (or (ignore-errors
                    (cond ((string-prefix-p "nf-fa-" name) (nerd-icons-faicon name))
                          (t (nerd-icons-mdicon name))))
                  fallback))))
      (add-face-text-property 0 (length s) `(:foreground ,color) nil s)
      s))

  (defun morg--todo-string (kw)
    "Иконка статуса KW и пробел (с кэшем)."
    (or (gethash kw morg--todo-cache)
        (puthash kw
                 (pcase-let ((`(,_ ,color ,icon ,fb) (assoc kw morg-todo-style)))
                   (propertize (concat (morg--nicon icon fb color) " ")
                               'help-echo kw 'mouse-face 'highlight))
                 morg--todo-cache)))

  (defun morg--todo-style ()
    "Font-lock: группа 1 — последняя звёздочка вместе с ключевым словом."
    (when morg-todo-pretty
      (let ((kw (match-string-no-properties 2)))
        (when (assoc kw morg-todo-style)
          (put-text-property (match-beginning 1) (match-end 1)
                             'display (morg--todo-string kw)))))
    nil)

  (defconst morg--months ["янв" "фев" "мар" "апр" "мая" "июн"
                          "июл" "авг" "сен" "окт" "ноя" "дек"])

  (defun morg--plan-label (kind y m d rest raw)
    "Подпись для одной даты планирования (KIND — SCHEDULED/DEADLINE/CLOSED)."
    (let* ((diff (- (time-to-days (encode-time 0 0 0 d m y))
                    (time-to-days (current-time))))
           (day (pcase diff
                  (0 "сегодня") (1 "завтра") (-1 "вчера")
                  (_ (concat (format "%d %s" d (aref morg--months (1- m)))
                             (if (= y (nth 5 (decode-time))) "" (format " %d" y))))))
           (tm  (and (string-match "[0-9]+:[0-9]+" rest) (concat " " (match-string 0 rest))))
           (rep (and (string-match "[.+]*\\+[0-9]+[dwmy]" rest)
                     (concat " ↻" (match-string 0 rest))))
           (late (and (< diff 0) (not (equal kind "CLOSED"))))
           (color (cond ((equal kind "CLOSED") "#565f89")
                        ((or late (equal kind "DEADLINE")) "#f7768e")
                        (t "#e0af68")))
           (icon (pcase kind
                   ("SCHEDULED" (morg--nicon "nf-fa-calendar" "▣" color))
                   ("DEADLINE"  (morg--nicon "nf-fa-flag" "⚑" color))
                   (_           (morg--nicon "nf-fa-check" "✔" color)))))
      ;; при наведении в эхо-области показывается исходная разметка (RAW)
      (propertize
       (concat icon " "
               (propertize (concat day (or tm "") (or rep ""))
                           'face `(:foreground ,color :weight ,(if late 'bold 'normal))))
       'help-echo raw 'mouse-face 'highlight)))

  (defun morg--planning-style ()
    "Font-lock: совпадение — строка заголовка + строка планирования под ней."
    (when morg-todo-pretty
      (let* ((beg (match-beginning 0))
             (end (match-end 0))
             (eol (save-excursion (goto-char beg) (line-end-position)))
             (line (buffer-substring-no-properties (1+ eol) end))
             (pos 0) parts)
        (while (string-match
                "\\(SCHEDULED\\|DEADLINE\\|CLOSED\\): *[<[]\\([0-9]+\\)-\\([0-9]+\\)-\\([0-9]+\\)\\([^]>\n]*\\)[]>]"
                line pos)
          (push (morg--plan-label (match-string 1 line)
                                  (string-to-number (match-string 2 line))
                                  (string-to-number (match-string 3 line))
                                  (string-to-number (match-string 4 line))
                                  (match-string 5 line)
                                  (match-string 0 line))
                parts)
          (setq pos (match-end 0)))
        (when parts
          ;; перевод строки после заголовка заменяем на даты, а саму строку прячем
          (put-text-property eol (1+ eol) 'display
                             (concat "  " (mapconcat #'identity (nreverse parts)
                                                     (propertize "  ·  " 'face 'shadow))))
          (put-text-property (1+ eol) end 'display ""))))
    nil)

  (defconst morg--planning-re "[ \t]*\\(?:SCHEDULED\\|DEADLINE\\|CLOSED\\):")

  (defun morg--extend-planning-region ()
    "Font-lock: захватывать заголовок и строку планирования вместе."
    (let (changed)
      (save-excursion
        (goto-char font-lock-beg)
        (beginning-of-line)
        (when (and (not (bobp)) (looking-at morg--planning-re))
          (forward-line -1)
          (setq font-lock-beg (point) changed t))
        (goto-char font-lock-end)
        (unless (bolp) (forward-line 1))
        (when (looking-at morg--planning-re)
          (setq font-lock-end (line-end-position) changed t)))
      changed))

  (defun morg--todo-setup ()
    "Подключить стилизацию задач в буфере (после org-modern, чтобы перебить его звёздочки)."
    (setq-local font-lock-multiline t)
    (add-hook 'font-lock-extend-region-functions #'morg--extend-planning-region t t)
    (font-lock-add-keywords
     nil
     '(("^\\**\\(\\*[ \t]+\\(TODO\\|NEXT\\|WAIT\\|DONE\\|CANCEL\\)\\)\\(?:[ \t]\\|$\\)"
        (1 (morg--todo-style)))
       ("^\\*+ [^\n]*\n[ \t]*\\(?:SCHEDULED\\|DEADLINE\\|CLOSED\\):[^\n]*"
        (0 (morg--planning-style))))
     t))

  (add-hook 'org-mode-hook #'morg--todo-setup 90)

  (defun morg-todo-pretty-toggle ()
    "Включить/выключить красивое отображение задач в одну строку."
    (interactive)
    (setq morg-todo-pretty (not morg-todo-pretty))
    (with-silent-modifications
      (remove-text-properties (point-min) (point-max) '(display nil)))
    (font-lock-flush)
    (message "Красивые задачи: %s" (if morg-todo-pretty "вкл" "выкл")))
  (global-set-key (kbd "C-c n T") #'morg-todo-pretty-toggle)
  ;; подсказки (help-echo) показывать в эхо-области, а не всплывающим окном:
  ;; на Wayland всплывающие подсказки у тебя не работали
  (tooltip-mode -1)

  (defvar-local morg--heading-range nil
    "(НАЧАЛО КОНЕЦ ТИК): участок от текущего заголовка до следующего (любого уровня).
Пока точка внутри него и текст не менялся, пересчитывать подсветку не нужно.")

  (defun morg-highlight-heading ()
    "Подсветить заголовок текущего поддерева (вызывается после каждой команды)."
    (unless (and morg--heading-range
                 (= (nth 2 morg--heading-range) (buffer-chars-modified-tick))
                 (<= (nth 0 morg--heading-range) (point) (nth 1 morg--heading-range)))
      (let ((pos (save-excursion
                   (condition-case nil
                       (progn (org-back-to-heading t) (point))
                     (error nil)))))
        (setq morg--heading-range
              (list (or pos (point-min))
                    (save-excursion
                      (if pos (goto-char pos) (goto-char (point-min)))
                      (end-of-line)
                      (if (outline-next-heading) (point) (point-max)))
                    (buffer-chars-modified-tick)))
        (cond
         ((null pos)
          (when (overlayp morg--heading-overlay)
            (delete-overlay morg--heading-overlay)))
         (t
          (let ((end (min (point-max)
                          (1+ (save-excursion (goto-char pos) (line-end-position))))))
            (if (overlayp morg--heading-overlay)
                (move-overlay morg--heading-overlay pos end)
              (setq morg--heading-overlay (make-overlay pos end nil t))
              (overlay-put morg--heading-overlay 'face 'morg-current-heading)
              (overlay-put morg--heading-overlay 'priority 10))))))))

  ;; --- результаты org-babel ------------------------------------------------
  (require 'ansi-color)

  (defun morg-babel-ansi-colors ()
    "Раскрасить ANSI-коды в результате блока под курсором.
Для shell-команд нужен вывод с цветом, например `ls --color=always'."
    (when-let* ((beg (org-babel-where-is-src-block-result))
                (end (save-excursion (goto-char beg) (org-babel-result-end))))
      (save-excursion
        (ansi-color-apply-on-region beg end))))

  (defvar morg-babel-fold-threshold 15
    "Результат длиннее этого числа строк сворачивается после выполнения.")

  (defun morg-babel-fold-long-result ()
    "Свернуть длинный результат блока под курсором (раскрыть: C-c C-v t)."
    (when-let ((beg (org-babel-where-is-src-block-result)))
      (save-excursion
        (goto-char beg)
        (let ((end (org-babel-result-end)))
          (when (> (count-lines beg end) morg-babel-fold-threshold)
            (goto-char beg)
            (org-babel-hide-result-toggle t))))))

  (defun morg--show-images (buf beg end)
    "Показать картинки-ссылки между маркерами BEG и END в буфере BUF."
    (when (and (buffer-live-p buf) (display-graphic-p))
      (with-current-buffer buf
        (condition-case err
            (save-excursion
              (cond ((fboundp 'org-display-inline-images)
                     (org-display-inline-images t t (marker-position beg) (marker-position end)))
                    ((fboundp 'org-link-preview-region)
                     (org-link-preview-region t t (marker-position beg) (marker-position end)))))
          (error (message "Не удалось показать картинку: %s" (error-message-string err)))))
      (set-marker beg nil) (set-marker end nil)))

  (defun morg-babel-show-images ()
    "После выполнения блока сразу показать картинки в его результате (d2, dot, plantuml,
python/matplotlib с :file …). Срабатывает через короткую паузу: файл уже записан,
результат вставлен."
    (when-let* ((beg (org-babel-where-is-src-block-result))
                (end (save-excursion (goto-char beg) (org-babel-result-end))))
      (let ((b (copy-marker beg)) (e (copy-marker end)) (buf (current-buffer)))
        (run-with-timer 0.2 nil #'morg--show-images buf b e))))

  (defun morg-babel-hide-success-output ()
    "Закрыть окно stderr после успешного запуска (например d2: «success: ...»).
Если в выводе есть что-то про ошибку, окно остаётся."
    (when-let* ((buf (get-buffer "*Org-Babel Error Output*"))
                (win (get-buffer-window buf)))
      (when (with-current-buffer buf
              (let ((text (buffer-string)))
                (and (string-match-p "success:" text)
                     (not (string-match-p "err" text)))))
        (delete-window win))))

  (add-hook 'org-babel-after-execute-hook #'morg-babel-hide-success-output)

  (defun morg-visual-setup ()
    "Визуальные настройки для org-буферов."
    (setq-local line-spacing 0.25)        ; межстрочный интервал
    ;; страховка: ispell-дополнение слов в org-буферах не нужно (см. common.el)
    (setq-local completion-at-point-functions
                (remq 'ispell-completion-at-point completion-at-point-functions))
    (when morg-text-color
      (face-remap-add-relative 'default :foreground morg-text-color))
    (add-hook 'post-command-hook #'morg-highlight-heading nil t)
    (olivetti-mode 1)                     ; выключить в буфере: C-c o
    (add-hook 'after-save-hook #'morg-fit-width nil t)
    (morg-fit-width))

  ;; --- olivetti: ширина текста подстраивается под самую широкую таблицу ----
  (defvar morg-olivetti-base-width 100
    "Обычная ширина текста; расширяется только если в буфере есть таблица шире.")

  (defun morg-fit-width ()
    "Расширить olivetti под самую широкую таблицу в буфере."
    (when (and (derived-mode-p 'org-mode) (bound-and-true-p olivetti-mode))
      (let ((w morg-olivetti-base-width))
        (save-excursion
          (goto-char (point-min))
          (while (re-search-forward "^[ \t]*|.*$" nil t)
            (setq w (max w (+ 4 (string-width (match-string 0)))))))
        (olivetti-set-width (min w (max morg-olivetti-base-width
                                        (- (window-total-width) 4)))))))

  (advice-add 'org-table-align :after (lambda (&rest _) (morg-fit-width)))

  ;; --- PlantUML: путь к jar ------------------------------------------------
  ;; Arch: sudo pacman -S plantuml  (jar обычно в /usr/share/java/plantuml/)
  ;; Если jar лежит в другом месте, добавьте путь в список.
  (defvar morg-plantuml-jar
    (seq-find #'file-exists-p
              (list "/usr/share/java/plantuml/plantuml.jar"
                    "/usr/share/plantuml/plantuml.jar"
                    (expand-file-name "plantuml.jar" user-emacs-directory)))
    "Путь к plantuml.jar или nil, если не найден.")

  (unless morg-plantuml-jar
    (message "plantuml.jar не найден: поставьте пакет plantuml или поправьте morg-plantuml-jar"))

  ;; общий файл настроек (-config): если его нет, создаём с тёмным оформлением.
  ;; Хотите стиль по умолчанию — очистите файл, оставив только комментарии.
  (defvar morg-plantuml-config (expand-file-name "plantuml.cfg" user-emacs-directory)
    "Файл настроек PlantUML, передаётся через -config.")

  (unless (file-exists-p morg-plantuml-config)
    (let ((coding-system-for-write 'utf-8))
      (with-temp-file morg-plantuml-config
        (insert "' Common PlantUML settings (passed with -config)\n"
                "skinparam backgroundColor #1a1b26\n"
                "skinparam shadowing false\n"
                "skinparam defaultFontColor #ffffff\n"
                "skinparam ArrowColor #a9b1d6\n"
                "skinparam ArrowFontColor #ffffff\n"
                "skinparam rectangle {\n"
                "  BackgroundColor #24283b\n"
                "  BorderColor #565f89\n"
                "  FontColor #ffffff\n"
                "}\n"))))

  ;; --- Mermaid: диаграммы в Org (<mm TAB) ----------------------------------
  ;; Для C-c C-c нужен mmdc в PATH: npm install -g @mermaid-js/mermaid-cli
  (use-package mermaid-mode
    :demand t  ; загрузить до ob-mermaid, оба определяют org-babel-execute:mermaid
    :mode ("\\.mmd\\'" "\\.mermaid\\'"))

  (use-package ob-mermaid
    :defer t)

  ;; Превью не выполняет Babel и не использует параметры из заголовка блока.
  (defvar-local morg-mermaid--timer nil)
  (defvar-local morg-mermaid--overlays nil)
  (defvar-local morg-mermaid--process nil)

  (defun morg-mermaid--render (overlay body)
    "Передать BODY в mmdc и показать PNG под блоком."
    (let ((default-directory temporary-file-directory)
          (output (generate-new-buffer " *mermaid-png*")))
      (with-current-buffer output (set-buffer-multibyte nil))
      (setq morg-mermaid--process
            (make-process
             :name "mermaid-preview" :buffer output :noquery t
             :command '("mmdc" "-i" "-" "-o" "-" "-e" "png" "-q")
             :connection-type 'pipe :coding '(binary . utf-8-unix)
             :stderr nil
             :sentinel
             (lambda (proc _event)
               (when (memq (process-status proc) '(exit signal))
                 (unwind-protect
                     (when-let* ((buf (overlay-buffer overlay)))
                       (with-current-buffer buf
                         (when (and (eq proc morg-mermaid--process)
                                    (equal body (overlay-get overlay 'body)))
                           (let* ((data (with-current-buffer output (buffer-string)))
                                  (image (and (zerop (process-exit-status proc))
                                              (create-image data 'png t :max-width 900))))
                             (overlay-put overlay 'after-string
                                          (if image
                                              (concat "\n" (propertize " " 'display image))
                                            (propertize "\nMermaid: ошибка превью"
                                                        'face 'warning 'help-echo data)))))))
                   (kill-buffer output)
                   (when-let* ((buf (process-get proc 'source)))
                     (with-current-buffer buf
                       (when (eq proc morg-mermaid--process)
                         (setq morg-mermaid--process nil)
                         (unless morg-mermaid--timer (morg-mermaid--schedule))))))))))
      (process-put morg-mermaid--process 'source (current-buffer))
      (process-send-string morg-mermaid--process body)
      (process-send-eof morg-mermaid--process)))

  (defun morg-mermaid--refresh (buf)
    "Обновить изменённые блоки по очереди, не запуская несколько браузеров сразу."
    (when (buffer-live-p buf)
      (with-current-buffer buf
        (setq morg-mermaid--timer nil)
        (save-excursion
          (save-restriction
            (widen)
            (goto-char (point-min))
            (let ((old morg-mermaid--overlays) (case-fold-search t))
              (setq morg-mermaid--overlays nil)
              (while (re-search-forward "^[ \t]*#\\+begin_src[ \t]+mermaid\\_>" nil t)
                (when-let* ((block (org-element-at-point))
                            ((eq (org-element-type block) 'src-block))
                            (body (org-element-property :value block))
                            ((not (string-blank-p body))))
                  (let* ((beg (line-beginning-position))
                         (ov (seq-find (lambda (o) (eq beg (overlay-start o))) old)))
                    (goto-char (org-element-property :end block))
                    (skip-chars-backward " \t\n")
                    (unless ov (setq ov (make-overlay beg (point))))
                    (move-overlay ov beg (point))
                    (setq old (delq ov old))
                    (push ov morg-mermaid--overlays)
                    (unless (or morg-mermaid--process (equal body (overlay-get ov 'body)))
                      (overlay-put ov 'body body)
                      (morg-mermaid--render ov body)))))
              (mapc #'delete-overlay old)))))))

  (defun morg-mermaid--schedule (&rest _)
    (when morg-mermaid--timer (cancel-timer morg-mermaid--timer))
    (setq morg-mermaid--timer
          (run-with-idle-timer 0.6 nil #'morg-mermaid--refresh (current-buffer))))

  (defun morg-mermaid--stop ()
    (when morg-mermaid--timer (cancel-timer morg-mermaid--timer))
    (setq morg-mermaid--timer nil)
    (when-let* ((proc morg-mermaid--process))
      (setq morg-mermaid--process nil)
      (delete-process proc))
    (mapc #'delete-overlay morg-mermaid--overlays)
    (setq morg-mermaid--overlays nil))

  (define-minor-mode morg-mermaid-preview-mode
    "Показывать диаграммы Mermaid прямо в Org."
    :lighter nil
    (if morg-mermaid-preview-mode
        (progn
          (add-hook 'after-change-functions #'morg-mermaid--schedule nil t)
          (add-hook 'change-major-mode-hook #'morg-mermaid--stop nil t)
          (add-hook 'kill-buffer-hook #'morg-mermaid--stop nil t)
          (morg-mermaid--schedule))
      (remove-hook 'after-change-functions #'morg-mermaid--schedule t)
      (morg-mermaid--stop)))

  (defun morg-mermaid--enable ()
    (when (and (display-images-p) (image-type-available-p 'png)
               (executable-find "mmdc") (not (file-remote-p default-directory)))
      (morg-mermaid-preview-mode 1)))

  (add-hook 'org-mode-hook #'morg-mermaid--enable)

  ;; --- D2: диаграммы в org-блоках ------------------------------------------
  ;; нужен бинарник `d2' в PATH. Использование:
  ;;   #+begin_src d2 :file ~/syn/org/attachments/имя.png :flags "--pad 20"
  ;; (результат только файл, поэтому :file обязателен; тема/раскладка через :flags,
  ;;  например "--theme ID --layout elk"; список тем: `d2 themes')
  ;; Пакеты стоят до (use-package org), чтобы быть установленными к загрузке языков.
  (use-package d2-mode
    :mode "\\.d2\\'")

  (use-package ob-d2
    :defer t)

  (use-package org
    :bind (("C-c c" . org-capture)
           ("C-c a" . org-agenda)
           :map org-mode-map
           ("C-b"   . my/org-bold)
           ("<C-i>" . my/org-italic)
           ("C-c h" . morg-set-heading-preset))
    :hook ((org-babel-after-execute . morg-babel-show-images)
           (org-babel-after-execute . morg-babel-ansi-colors)
           (org-babel-after-execute . morg-babel-fold-long-result)
           (org-mode                . morg-visual-setup))
    :custom
    (org-ellipsis                         " ▾")

    ;; рекомендации org-modern
    (org-auto-align-tags                  nil)
    (org-tags-column                      0)
    (org-catch-invisible-edits            'show-and-error)
    (org-special-ctrl-a/e                 t)
    (org-insert-heading-respect-content   t)
    (org-directory                        org-dir)
    (org-default-notes-file               org-notes-file)
    (org-attach-dir                       org-attachments-dir)

    (org-startup-indented                 t)
    (org-hide-emphasis-markers            t)
    (org-hidden-keywords                  '(title author date)) ; без "#+title:", видно под курсором
    (org-fontify-done-headline            t)    ; заголовки DONE приглушены
    (org-pretty-entities                  t)
    (org-use-sub-superscripts             '{})  ; rack_id остаётся текстом, индекс только a_{b}
    (org-link-descriptive                 t)
    (org-support-shift-select             t)

    (org-startup-with-inline-images       t)
    (org-image-actual-width               '(500))

    (org-return-follows-link              t)
    (org-log-done                         'time)
    (org-enforce-todo-dependencies        t)

    (org-image-max-width                  'window)
    (org-image-align                      'center)

    (org-refile-targets                   '((org-agenda-files :maxlevel . 3)))
    (org-refile-use-outline-path          'file)
    (org-outline-path-complete-in-steps   nil)

    (org-agenda-files                     org-agenda-fls)
    (org-capture-templates                morg-capture-templates)
    (org-todo-keywords                    '((sequence "TODO(t)" "NEXT(n)" "WAIT(w)" "|" "DONE(d)" "CANCEL(c)")))

    ;; статусы заметок: взаимоисключающая группа (работает в C-c C-q);
    ;; надёжная смена статуса в roam: morg-set-status / morg-status-advance
    (org-tag-persistent-alist             '((:startgroup)
                                            ("draft"  . ?d)
                                            ("review" . ?r)
                                            ("done"   . ?x)
                                            (:endgroup)
                                            ("question"    . ?q)))

    (org-plantuml-jar-path                morg-plantuml-jar)
    (org-plantuml-exec-mode               'jar)
    (org-plantuml-args
     (list "-headless" "-charset" "UTF-8"          ; UTF-8 нужен для кириллицы
           "-config" morg-plantuml-config))

    (org-confirm-babel-evaluate           nil)
    (org-src-fontify-natively             t)
    (org-src-tab-acts-natively            t)
    (org-src-content-indentation          0)
    :config
    (org-babel-do-load-languages 'org-babel-load-languages my/org-babel-languages))

  ;; --- TypeScript в org-babel ------------------------------------------------------
  ;; JavaScript выполняет встроенный ob-js (через node). Пакет ob-typescript не берём:
  ;; он компилирует код через tsc с ключом --outFile, который в TypeScript 6 объявлен
  ;; устаревшим (ошибка TS5101). Вместо этого свой исполнитель: код сохраняется во
  ;; временный файл .ts и запускается напрямую.
  ;;   - если в PATH есть tsx (npm install -g tsx) — запускаем им (понимает весь TypeScript);
  ;;   - иначе node (Node 23.6+ сам вырезает типы; enum и namespace не поддерживаются).
  ;; Установка: sudo pacman -S nodejs npm ; npm install -g tsx
  ;; После установки — M-x my/refresh-shell-env, чтобы Emacs увидел новый PATH.
  (defvar morg-typescript-command nil
    "Команда запуска .ts-файла; nil — выбрать автоматически (tsx, иначе node).")

  (defun morg--typescript-command ()
    (or morg-typescript-command
        (if (executable-find "tsx") "tsx" "node --no-warnings")))

  (with-eval-after-load 'org
    (require 'ob-js)
    (defvar org-babel-default-header-args:typescript '((:results . "output")))
    (defvar org-babel-default-header-args:ts '((:results . "output")))
    (add-to-list 'org-babel-tangle-lang-exts '("typescript" . "ts"))
    (add-to-list 'org-babel-tangle-lang-exts '("ts" . "ts"))

    (defun org-babel-execute:typescript (body params)
      "Выполнить src-блок typescript: результат — вывод программы (console.log)."
      (let* ((vars (org-babel--get-vars params))              ; :var x=имя → const x = …;
             (prologue
              (mapconcat
               (lambda (v)
                 (format "const %s = %s;" (car v)
                         (if (fboundp 'org-babel-js-var-to-js)
                             (org-babel-js-var-to-js (cdr v))
                           (format "%S" (cdr v)))))
               vars "\n"))
             (full (if vars (concat prologue "\n" body) body))
             (file (org-babel-temp-file "ts-" ".ts")))
        (with-temp-file file (insert full))
        (org-babel-eval (format "%s %s" (morg--typescript-command)
                                (org-babel-process-file-name file))
                        "")))

    (defalias 'org-babel-execute:ts #'org-babel-execute:typescript)
    ;; #+begin_src javascript — то же, что js
    (unless (fboundp 'org-babel-execute:javascript)
      (defalias 'org-babel-execute:javascript #'org-babel-execute:js)))

  ;; --- быстрые блоки: <src TAB, <c TAB и т.д. (org-tempo) -----------------
  ;; ключ = то, что пишется после "<". Сначала дополняем alist, потом грузим
  ;; org-tempo, чтобы он сразу создал шаблоны.
  (with-eval-after-load 'org
    (dolist (tpl '(("src" . "src")
                   ("cc"  . "src C")           ; "c" занято стандартным center
                   ("sh"  . "src shell")
                   ("el"  . "src emacs-lisp")
                   ("py"  . "src python")
                   ("sql" . "src sql")
                   ("js"  . "src js")
                   ("ts"  . "src typescript")
                   ("n"   . "note")
                   ("t"   . "tip")
                   ("w"   . "warning")
                   ("im"  . "important")        ; "i" занято org-tempo (#+index)
                   ("qs"  . "question")
                   ("ssh" . "src sh :dir /ssh:user@host:~/ :results output")  ; TRAMP
                   ("pu"  . "src plantuml :file ~/syn/org/attachments/.png")
                   ("mm"  . "src mermaid :file ~/syn/org/attachments/.png")
                   ("d2"  . "src d2 :file ~/syn/org/attachments/.png :flags \"--pad 20\"")))
      (add-to-list 'org-structure-template-alist tpl t))
    (require 'org-tempo)
    ;; callout с кодом внутри: <nsql TAB, <nsh TAB, <nel TAB
    (dolist (spec '(("nsql" . "sql") ("nsh" . "shell") ("nel" . "emacs-lisp")))
      (tempo-define-template
       (concat "morg-note-" (car spec))
       `("#+begin_note" n "*Что делает:* " p n
         ;; вложенный src — с отступом в 2 пробела (вне callout отступа нет)
         ,(concat "  #+begin_src " (cdr spec)) n "  " p n "  #+end_src" n "#+end_note" n)
       (concat "<" (car spec))
       "callout note с src-блоком"
       'org-tempo-tags)))

  ;; --- поиск по заметкам: C-f в org-файлах --------------------------------
  ;; consult-org-roam-search ищет по ВСЕМ заметкам roam (нужен ripgrep).
  ;; Поиск по строкам текущего буфера в org уезжает на C-c s.
  ;; В остальных режимах C-f остаётся consult-line.
  (use-package consult-org-roam
    :after (org org-roam consult)
    :custom (consult-org-roam-grep-func #'consult-ripgrep)
    :bind (:map org-mode-map
                ("C-f"   . consult-org-roam-search)
                ("C-c s" . consult-line))
    :config (consult-org-roam-mode 1))

  ;; асинхронный запуск блоков: добавьте заголовок :async, например
  ;; #+begin_src shell :async yes   (не работает вместе с :session)
  (use-package ob-async
    :after org)

  (use-package org-roam
    :bind (("C-c n f" . org-roam-node-find)
           ("C-c n i" . org-roam-node-insert)
           ("C-c n l" . org-roam-buffer-toggle)
           ("C-c n c" . org-roam-capture)
           ("C-c n r" . org-roam-ref-find)
           ("C-c n d" . org-roam-dailies-capture-today)
           ("C-c n t" . org-roam-dailies-goto-today))
    :custom
    (org-roam-complete-everywhere           t)
    ;; сортировка в C-c n f: недавно изменённые заметки сверху
    (org-roam-node-default-sort             'file-mtime)
    ;; теги в списке поиска (C-c n f, C-c n i)
    (org-roam-node-display-template         "${morg-line}")
    (org-roam-directory                     org-notes-dir)
    (org-roam-dailies-directory             "daily/")
    (org-roam-capture-templates             morg-roam-capture-templates)
    (org-roam-dailies-capture-templates     morg-roam-dailies-capture-templates)
    :config
    (org-roam-db-autosync-mode 1))

  (use-package org-roam-ui
    :after org-roam
    :custom (org-roam-ui-follow t))

  ;; vertico по умолчанию пересортировывает кандидатов (история/длина/алфавит)
  ;; и ломает порядок org-roam; на время org-roam-node-find отключаем это
  (define-advice org-roam-node-find (:around (fn &rest args) keep-mtime-order)
    (let ((vertico-sort-function nil))
      (apply fn args)))

  ;; --- теги: статусы, режим изучения, статистика ---------------------------
  (defvar morg-status-tags '("draft" "review" "done")
    "Статусы заметки, взаимоисключающие. Порядок = путь продвижения.")

  (defvar morg-study-tags (append morg-status-tags '("question"))
    "Теги для фильтров режима изучения и для статистики.")

  (defun morg--node-status ()
    "Текущий статус заметки в точке или nil."
    (seq-find (lambda (tag) (member tag morg-status-tags))
              (org-roam-node-tags (org-roam-node-at-point 'assert))))

  (defun morg-set-status (status)
    "Поставить заметке статус STATUS, сняв прежний (статусы взаимоисключающие)."
    (interactive (list (completing-read "Статус: " morg-status-tags nil t)))
    (let ((old (seq-filter (lambda (tag) (member tag morg-status-tags))
                           (org-roam-node-tags (org-roam-node-at-point 'assert)))))
      (when old (org-roam-tag-remove old))
      (org-roam-tag-add (list status))
      (message "Статус: %s" status)))

  (defun morg-status-advance ()
    "Перевести заметку на следующий статус: draft → review → done."
    (interactive)
    (let* ((cur  (morg--node-status))
           (next (if cur
                     (cadr (member cur morg-status-tags))
                   (car morg-status-tags))))
      (if next
          (morg-set-status next)
        (message "Уже «%s», дальше некуда" cur))))

  (defun morg-find-by-tag (tag)
    "Режим изучения: поиск заметок только с тегом TAG (например, «draft»)."
    (interactive
     (list (completing-read "Тег: "
                            (delete-dups (append morg-study-tags
                                                 (org-roam-tag-completions)))
                            nil nil)))
    (org-roam-node-find nil nil
                        (lambda (node) (member tag (org-roam-node-tags node)))))

  (defun morg-status-stats ()
    "Показать, сколько заметок на каждом статусе (и с тегом «question»)."
    (interactive)
    (let ((rows (org-roam-db-query
                 [:select [tag (funcall count *)] :from tags :group-by tag])))
      (message "%s"
               (mapconcat (lambda (tag)
                            (format "%s: %d" tag (or (cadr (assoc tag rows)) 0)))
                          morg-study-tags "  ·  "))))

  ;; --- входящее, обзор, задачи проектов -------------------------------------------------
  (defun morg-inbox-process ()
    "Разобрать заметку из inbox/: вынести в корень notes/, тег inbox заменить на draft."
    (interactive)
    (let ((inbox (expand-file-name "inbox/" org-roam-directory)))
      (unless (and buffer-file-name (string-prefix-p inbox buffer-file-name))
        (user-error "Это не заметка из inbox/"))
      (let ((new (expand-file-name (file-name-nondirectory buffer-file-name)
                                   org-roam-directory)))
        (when (file-exists-p new) (user-error "В notes/ уже есть %s" new))
        (save-buffer)
        (rename-file buffer-file-name new)
        (set-visited-file-name new nil t)        ; буфер теперь смотрит на новый файл
        (org-roam-tag-remove (list "inbox"))
        (org-roam-tag-add (list "draft"))
        (save-buffer)
        (message "Вынесено из inbox: %s" (file-name-nondirectory new)))))

  (defun morg-review ()
    "Недельный обзор: список входящих заметок (разобрать — C-c n x) и пустые/новые."
    (interactive)
    (let ((n (length (org-roam-db-query
                      [:select [nodes:id] :from tags :left-join nodes
                       :on (= tags:node-id nodes:id)
                       :where (like tag (quote "%\"inbox\"%"))]))))
      (if (zerop n)
          (message "Входящих нет — обзор можно начать с C-c a (повестка)")
        (message "Входящих: %d — открой и разбери (C-c n x вынесет заметку из inbox)" n)
        (morg-find-by-tag "inbox"))))

  (defun morg--project-files ()
    "Файлы заметок с тегом project (из базы org-roam)."
    (when (and (featurep 'org-roam) (boundp 'org-roam-db-location)
               (file-exists-p org-roam-db-location))
      (ignore-errors
        (mapcar #'car
                (org-roam-db-query
                 [:select :distinct [nodes:file] :from tags :left-join nodes
                  :on (= tags:node-id nodes:id)
                  :where (like tag (quote "%\"project\"%"))])))))

  ;; повестка (C-c a) и refile видят tasks.org и все заметки-проекты: TODO, NEXT, даты
  ;; из проектов попадают в общий обзор без ручной правки org-agenda-files
  (define-advice org-agenda-files (:filter-return (files) morg-projects)
    (delete-dups (append files (morg--project-files))))

  (global-set-key (kbd "C-c n w") #'morg-review)
  (global-set-key (kbd "C-c n x") #'morg-inbox-process)
  (global-set-key (kbd "C-c n g") #'org-roam-tag-add)
  (global-set-key (kbd "C-c n G") #'org-roam-tag-remove)
  (global-set-key (kbd "C-c n s") #'morg-set-status)
  (global-set-key (kbd "C-c n n") #'morg-status-advance)
  (global-set-key (kbd "C-c n q") #'morg-find-by-tag)
  (global-set-key (kbd "C-c n p") #'morg-status-stats)


  ;; --- теги как #хэштеги с лёгкой заливкой (обычный текст) -----------------
  ;; В буфере ":a:b:" в конце заголовка и в #+filetags показывается как чипы
  ;; " #a "  " #b " (только отображение, текст файла не меняется): яркий цвет
  ;; текста + лёгкий фон того же цвета, без рамки. Пробелы по краям чипа входят
  ;; в заливку, между чипами обычный зазор. Статусы — свои цвета, остальные — один.
  (require 'cl-lib)
  (require 'color)     ; color-rgb-to-hex

  (defvar morg-tag-colors
    '(("draft"    . "#ff7a93")            ; коралловый
      ("review"   . "#ffc857")            ; янтарный
      ("done"     . "#8fe388")            ; ярко-зелёный
      ("question" . "#6ea8ff")            ; синий
      ("inbox"    . "#ff9e64")            ; оранжевый: ждёт разбора
      ("project"  . "#bb9af7")            ; фиолетовый
      ("moc"      . "#73daca"))           ; мятный: карта темы
    "Яркие цвета тегов-статусов.")

  (defvar morg-tag-default-color "#7fd6e8"
    "Цвет всех остальных тегов (не статусов): яркий бирюзово-голубой.")

  (defvar morg-tag-tint 0.20
    "Насколько цвет тега подмешивается в фон чипа (0 — нет, 1 — сплошной).")

  (defun morg--mix (fg bg amount)
    "Смешать цвет FG с фоном BG: AMOUNT 0..1 — доля FG. Возвращает \"#rrggbb\"."
    (let ((f (color-name-to-rgb fg))
          (b (color-name-to-rgb bg)))
      (apply #'color-rgb-to-hex
             (append (cl-mapcar (lambda (x y) (+ y (* (- x y) amount))) f b)
                     '(2)))))

  (defun morg--base-bg ()
    "Цвет фона по умолчанию (для подмешивания цветов тегов и callout-блоков)."
    (or (face-background 'default nil t) "#1a1b26"))

  (defun morg--tag-face (tag)
    "Лицо чипа для тега TAG (строка без двоеточий): цвет текста + лёгкий фон."
    (let ((fg (or (cdr (assoc tag morg-tag-colors)) morg-tag-default-color)))
      `(:foreground ,fg :background ,(morg--mix fg (morg--base-bg) morg-tag-tint))))

  (defun morg--hashtagify ()
    "Показать группу тегов (группа 1 в данных совпадения) как чипы \" #a \"."
    (save-match-data
      (let ((beg (match-beginning 1))
            (end (match-end 1))
            colons)
        (save-excursion
          (goto-char beg)
          (while (search-forward ":" end t)
            (push (1- (point)) colons)))
        (setq colons (nreverse colons))
        (let ((n (length colons)) (i 0))
          (dolist (p colons)
            (let* ((prev (and (> i 0) (nth (1- i) colons)))
                   (next (and (< i (1- n)) (nth (1+ i) colons)))
                   (face-prev (and prev (morg--tag-face
                                         (buffer-substring-no-properties (1+ prev) p))))
                   (face-next (and next (morg--tag-face
                                         (buffer-substring-no-properties (1+ p) next)))))
              ;; двоеточие = закрыть предыдущий чип + зазор + открыть следующий
              (put-text-property
               p (1+ p) 'display
               (concat (and face-prev (propertize " " 'face face-prev))
                       (and face-prev face-next " ")
                       (and face-next (propertize " #" 'face face-next))))
              (when face-next
                (add-face-text-property (1+ p) next face-next)))
            (setq i (1+ i))))))
    nil)

  (with-eval-after-load 'org
    (font-lock-add-keywords
     'org-mode
     '(("^\\*+ .*?[ \t]+\\(:[[:alnum:]_@#%:]+:\\)[ \t]*$" (1 (morg--hashtagify)))
       ("^#\\+filetags:[ \t]+\\(:[[:alnum:]_@#%:]+:\\)"   (1 (morg--hashtagify))))
     t)
    (add-hook 'org-mode-hook
              (lambda ()
                (setq-local font-lock-extra-managed-props
                            (cl-union '(display invisible line-height)
                                      font-lock-extra-managed-props)))))

  ;; org-roam-node-find / node-insert: заголовок | тема (папка) | теги.
  ;; Колонка тегов выравнивается по пикселям через (space :align-to (- right N)),
  ;; поэтому не «ползёт» из-за ширины букв, иконок и отступов у тегов.
  ;; Колонка темы — фиксированной ширины, стоит левее тегов.
  (defvar morg-roam-tags-columns 44
    "Сколько колонок справа в списке org-roam отдано под теги.")

  (defvar morg-roam-topic-columns 14
    "Ширина колонки темы (папки) слева в списке org-roam.")

  (with-eval-after-load 'org-roam
    (cl-defmethod org-roam-node-morg-tags ((node org-roam-node))
      (mapconcat (lambda (tag)
                   (propertize (concat " #" tag " ") 'face (morg--tag-face tag)))
                 (org-roam-node-tags node) " "))

    (cl-defmethod org-roam-node-morg-topic ((node org-roam-node))
      "Тема заметки: путь папки относительно roam; «/» — корень."
      (let* ((rel (file-relative-name (org-roam-node-file node) org-roam-directory))
             (dir (file-name-directory rel)))
        (truncate-string-to-width (if dir (directory-file-name dir) "/")
                                  morg-roam-topic-columns nil ?\s "…")))

    (cl-defmethod org-roam-node-morg-line ((node org-roam-node))
      (let* ((cols  morg-roam-tags-columns)
             (room  (max 20 (- (window-width (minibuffer-window))
                               cols morg-roam-topic-columns 6)))
             (topic (propertize (org-roam-node-morg-topic node)
                                'face '(:foreground "#7982a9")))
             (title (truncate-string-to-width
                     (org-roam-node-title node) room nil nil "…"))
             (tags  (truncate-string-to-width
                     (org-roam-node-morg-tags node) (1- cols) nil nil "…")))
        ;; заголовок | тема | теги: обе правые колонки выровнены по пикселям
        (concat title " "
                (propertize " " 'display
                            `(space :align-to (- right ,(+ cols morg-roam-topic-columns 2))))
                topic
                (propertize " " 'display `(space :align-to (- right ,cols)))
                tags))))

  ;; --- таблицы: первая строка (над первой горизонтальной линией) жирная -----
  ;; Шапкой считается строка таблицы, за которой сразу идёт линия |---+---| и
  ;; перед которой нет других строк таблицы.
  (defface morg-table-header-row
    '((t :inherit bold))
    "Лицо первой (шапочной) строки таблицы Org.")

  (defun morg--table-header-matcher (limit)
    "Найти строку-шапку таблицы до LIMIT (для font-lock)."
    (let (found)
      (while (and (not found)
                  (re-search-forward "^[ \t]*|[^-\n].*$" limit t))
        (let* ((md   (match-data))
               (beg  (match-beginning 0))
               (prev-ok (save-excursion
                          (goto-char beg)
                          (or (bobp)
                              (progn (forward-line -1)
                                     (not (looking-at-p "[ \t]*|"))))))
               (next-ok (save-excursion
                          (goto-char beg)
                          (forward-line 1)
                          (looking-at-p "[ \t]*|-"))))
          (when (and prev-ok next-ok)
            (set-match-data md)
            (setq found t))))
      found))

  (with-eval-after-load 'org
    (font-lock-add-keywords
     'org-mode
     '((morg--table-header-matcher (0 'morg-table-header-row prepend)))
     t))

  ;; --- таблицы: тонкие линии из рамочных символов ---------------------------
  ;; Только отображение (текст файла остаётся обычным org-таблицей):
  ;;   |  в строках данных   -> │
  ;;   |---+---|             -> ├───┼───┤  (┌┬┐ если это верх таблицы, └┴┘ — низ)
  ;; Одно и то же начертание у вертикальных и горизонтальных линий, поэтому
  ;; они одной толщины. У строк таблицы отключается межстрочный интервал
  ;; (line-height t на переводе строки), чтобы линии не рвались между строками.
  (defvar morg-table-line-color "#7d88b8"
    "Цвет линий таблиц (nil — цвет текста).")

  (defun morg--table-glyph (ch pos beg last top bottom)
    "Символ-рамка для CH в строке-линии: POS — позиция, BEG/LAST — края строки."
    (cond ((eq ch ?-) "─")
          ((eq ch ?+) (cond (top "┬") (bottom "┴") (t "┼")))
          ((= pos beg)  (cond (top "┌") (bottom "└") (t "├")))
          ((= pos last) (cond (top "┐") (bottom "┘") (t "┤")))
          (t "│")))

  (defun morg--table-prettify (limit)
    "Для font-lock: нарисовать линии таблиц Org в области до LIMIT."
    (while (re-search-forward "^[ \t]*\\(|.*\\)$" limit t)
      (let* ((beg  (match-beginning 1))
             (bol  (line-beginning-position))
             (end  (save-excursion
                     (goto-char (match-end 1))
                     (skip-chars-backward " \t")
                     (point)))
             (last (1- end))
             (hline (save-excursion (goto-char beg) (looking-at-p "|-[-+|]*[ \t]*$")))
             (top    (save-excursion (goto-char bol)
                                     (or (bobp)
                                         (progn (forward-line -1)
                                                (not (looking-at-p "[ \t]*|"))))))
             (bottom (save-excursion (goto-char bol)
                                     (forward-line 1)
                                     (not (looking-at-p "[ \t]*|")))))
        (save-excursion
          (goto-char beg)
          (while (< (point) end)
            (let ((ch (char-after)))
              (when (or (eq ch ?|) (and hline (memq ch '(?- ?+))))
                (put-text-property
                 (point) (1+ (point)) 'display
                 (propertize (if hline
                                 (morg--table-glyph ch (point) beg last top bottom)
                               "│")
                             'face (and morg-table-line-color
                                        `(:foreground ,morg-table-line-color))))))
            (forward-char 1)))
        ;; line-height = t на символе перевода строки: у этой строки межстрочный
        ;; интервал игнорируется (свойство line-spacing лишь увеличивает интервал,
        ;; уменьшить им нельзя), поэтому вертикальные линии не рвутся
        (let ((eol (line-end-position)))
          (when (< eol (point-max))
            (put-text-property eol (1+ eol) 'line-height t)))))
    nil)

  (with-eval-after-load 'org
    (font-lock-add-keywords 'org-mode '(morg--table-prettify) t))

  ;; --- callout-блоки как в Obsidian ------------------------------------------
  ;; #+begin_note ... #+end_note (а также tip / warning / important / question):
  ;; тело блока слегка подкрашено цветом типа, строки begin/end — цветные и жирные.
  ;; Внутрь можно класть обычные src-блоки (см. шаблоны <nsql, <nsh, <nel).
  (defvar morg-callout-colors
    '(("note"      . "#7dcfff")
      ("tip"       . "#9ece6a")
      ("warning"   . "#e0af68")
      ("important" . "#f7768e")
      ("question"  . "#7aa2f7")
      ("quote"     . "#9aa5ce")            ; цитаты: курсив, приглушённый серо-синий
      ("example"   . "#73daca"))
    "Типы callout-блоков и их цвета.")
  (defvar morg-callout-body-tint 0.08 "Насколько цвет типа подмешан в фон тела блока.")

  (defvar morg--callout-names
    (regexp-opt (mapcar #'car morg-callout-colors))
    "Регулярное выражение с именами callout-блоков.")

  (defun morg--callout-color (name)
    "Цвет типа блока NAME."
    (or (cdr (assoc (downcase name) morg-callout-colors)) "#7fd6e8"))

  (defun morg--callout-body-face ()
    "Лицо тела блока; тип берётся из группы 1 совпадения morg--callout-matcher."
    `(:background ,(morg--mix (morg--callout-color (match-string-no-properties 1))
                              (morg--base-bg)
                              morg-callout-body-tint)
      ,@(when (string-equal-ignore-case (match-string-no-properties 1) "quote")
          '(:slant italic))                 ; цитаты курсивом
      :extend t))

  (defun morg--callout-head-face (name)
    "Лицо строк #+begin_/#+end_ для типа NAME."
    ;; Только цвет и жирность, без своего фона: фон строк даёт тело блока,
    ;; иначе он накладывается на фон иконки org-modern (двойная подсветка).
    `(:foreground ,(morg--callout-color name) :weight bold))

  (defun morg--callout-matcher (limit)
    "Для font-lock: найти блок #+begin_X ... #+end_X; совпадение 0 — весь блок, 1 — тип."
    (let (found)
      (while (and (not found)
                  (re-search-forward
                   (concat "^[ \t]*#\\+begin_\\(" morg--callout-names "\\)\\_>") limit t))
        (let ((bb (match-beginning 0))
              (tb (match-beginning 1))
              (te (match-end 1))
              (name (match-string-no-properties 1)))
          (when (re-search-forward
                 (concat "^[ \t]*#\\+end_" (regexp-quote name) "\\_>.*$") nil t)
            ;; тело включает строку #+end_ вместе с переводом строки: иначе
            ;; :extend не срабатывает и красится только видимый символ-замена
            (set-match-data (list bb (min (point-max) (1+ (point))) tb te))
            (setq found t))))
      found))

  (defun morg--callout-extend-region ()
    "Если правка внутри callout-блока, перекрасить блок целиком."
    (let ((re (concat "^[ \t]*#\\+\\(begin\\|end\\)_" morg--callout-names "\\_>"))
          (changed nil))
      (save-excursion
        (goto-char font-lock-beg)
        (when (and (re-search-backward re nil t)
                   (string-equal-ignore-case (match-string 1) "begin"))
          (setq font-lock-beg (line-beginning-position) changed t)))
      (save-excursion
        (goto-char font-lock-end)
        (when (and (re-search-forward re nil t)
                   (string-equal-ignore-case (match-string 1) "end"))
          (setq font-lock-end (line-end-position) changed t)))
      changed))

  (defun morg--callout-src-fontify (limit)
    "Подсветить синтаксис src-блоков, вложенных в callout (Org сам их не трогает).
Только красит и всегда возвращает nil — для font-lock это «ничего не найдено»."
    (while (re-search-forward
            "^[ \t]*#\\+begin_src[ \t]+\\([^ \t\n]+\\)[^\n]*\n" limit t)
      (let ((lang (match-string-no-properties 1))
            (beg (match-end 0)))
        (when (and (save-excursion
                     (goto-char beg)
                     (and (re-search-backward
                           (concat "^[ \t]*#\\+\\(begin\\|end\\)_" morg--callout-names "\\_>")
                           nil t)
                          (string-equal-ignore-case (match-string 1) "begin")))
                   (re-search-forward "^[ \t]*#\\+end_src" nil t))
          (let ((end (match-beginning 0)))
            (ignore-errors (org-src-font-lock-fontify-block lang beg end))))))
    nil)

  (font-lock-add-keywords
   'org-mode
   `(morg--callout-src-fontify          ; раньше фона: фон блока накладывается поверх
     (morg--callout-matcher (0 (morg--callout-body-face) prepend))
     (,(concat "^[ \t]*\\(#\\+\\(?:begin\\|end\\)_\\(" morg--callout-names "\\)\\_>.*\\)$")
      (1 (morg--callout-head-face (match-string-no-properties 2)) prepend)))
   t)

  (add-hook 'org-mode-hook
            (lambda ()
              (add-hook 'font-lock-extend-region-functions
                        #'morg--callout-extend-region t t)))

  ;; --- отступ у src-блоков, вложенных в callout ---------------------------------
  (defvar morg-callout-src-indent 2 "Отступ вложенного в callout src-блока.")

  (defun morg--in-callout-p ()
    "Не-nil, если точка внутри callout-блока (между #+begin_X и #+end_X)."
    (save-excursion
      (beginning-of-line)
      (and (re-search-backward
            (concat "^[ \t]*#\\+\\(begin\\|end\\)_" morg--callout-names "\\_>") nil t)
           (string-equal-ignore-case (match-string 1) "begin"))))

  (defun morg--tempo-indent-nested (fn &rest args)
    "После <s TAB (и др.) внутри callout сдвинуть вставленный src-блок."
    (let ((inside (morg--in-callout-p))
          (start (line-beginning-position))
          (marker (point-marker)))
      (apply fn args)
      (when (and inside (> (point-max) start))
        (save-excursion
          (goto-char start)
          (let* ((ind (max morg-callout-src-indent (current-indentation)))
                 (end (when (re-search-forward "^[ \t]*#\\+end_src" nil t)
                        (copy-marker (line-end-position)))))
            (when end
              (goto-char start)
              (while (<= (point) end)
                (unless (or (looking-at-p "[ \t]*$") (>= (current-indentation) ind))
                  (indent-line-to ind))
                (forward-line 1)))))
        (when (looking-at-p "[ \t]*$")      ; точка на пустой строке кода — встать после отступа
          (end-of-line)))
      (set-marker marker nil)))

  (with-eval-after-load 'org-tempo
    (advice-add 'org-tempo-complete-tag :around #'morg--tempo-indent-nested))

  (defun morg-indent-nested-src ()
    "Сдвинуть на `morg-callout-src-indent' все src-блоки внутри callout в буфере."
    (interactive)
    (save-excursion
      (goto-char (point-min))
      (let ((n 0))
        (while (re-search-forward "^\\([ \t]*\\)#\\+begin_src\\_>" nil t)
          (let ((bol (match-beginning 0))
                (cur (current-indentation)))
            (when (and (< cur morg-callout-src-indent)
                       (save-excursion (goto-char bol) (morg--in-callout-p)))
              (let ((shift (- morg-callout-src-indent cur))
                    (end (save-excursion
                           (when (re-search-forward "^[ \t]*#\\+end_src" nil t)
                             (copy-marker (line-end-position))))))
                (when end
                  (goto-char bol)
                  (while (<= (point) end)
                    (unless (looking-at-p "[ \t]*$")
                      (insert (make-string shift ?\s)))
                    (forward-line 1))
                  (setq n (1+ n)))))))
        (message "Сдвинуто src-блоков в callout: %d" n))))
  ;; C-c n i обычно занят org-roam-node-insert, поэтому C-c n >
  (with-eval-after-load 'org
    (define-key org-mode-map (kbd "C-c n >") #'morg-indent-nested-src))

  ;; --- #+caption: как заголовок блока ----------------------------------------------
  ;; Подпись над src-блоком / таблицей: яркий жирный текст на мягком фоне во всю
  ;; ширину, сразу над блоком. Описание «что делает блок» пишите так:
  ;;   #+caption: Создать и поднять мост
  ;;   #+begin_src shell ...
  (defvar morg-caption-color "#7dcfff" "Цвет подписи #+caption:.")
  (defvar morg-caption-tint  0.10     "Насколько цвет подписи подмешан в фон строки.")

  (defun morg--caption-line-face ()
    `(:background ,(morg--mix morg-caption-color (morg--base-bg) morg-caption-tint)
      :extend t))

  (defun morg--caption-text-face ()
    `(:foreground ,morg-caption-color :weight bold))

  (with-eval-after-load 'org
    (font-lock-add-keywords
     'org-mode
     '(("^[ \t]*#\\+caption:[ \t]*\\(.*\\)\\(?:\n\\|\\'\\)"
        (0 (morg--caption-line-face) prepend)
        (1 (morg--caption-text-face) prepend)))
     t))

  ;; --- src-блоки: служебные строки скрыты, пока курсор не в блоке ---------------
  ;; Вне блока он выглядит так:
  ;;     ▍ shell  Создать и поднять мост      ← язык (приглушённо) и текст #+caption:
  ;;     ip l a br0 type bridge ...           ← код
  ;; Строки #+begin_src и #+end_src и параметры (:results, :dir …) не видны.
  ;; Если подписи нет, остаётся строка «<> язык» без параметров.
  ;; Как только курсор оказывается на подписи, на begin/end или в коде, всё показывается.
  (defvar morg-hide-src-delimiters t
    "Прятать служебные строки src-блоков, пока курсор не внутри блока.")
  (defvar morg-caption-lang-color "#565f89" "Цвет названия языка в подписи.")

  (defconst morg--affil-re
    "^[ \t]*#\\+\\(?:caption\\|name\\|header\\|attr_[[:alnum:]_]+\\):"
    "Строки-описания, которые стоят над блоком (подпись, имя, заголовки).")

  (defvar-local morg--active-block nil
    "(НАЧАЛО . КОНЕЦ) src-блока под курсором вместе с подписью, иначе nil.")

  (defun morg--src-bounds ()
    "(НАЧАЛО . КОНЕЦ) src-блока под точкой вместе со строками-подписями над ним, иначе nil."
    (save-excursion
      (beginning-of-line)
      (let (b e)
        (while (looking-at-p morg--affil-re) (forward-line 1))
        (cond
         ((looking-at-p "[ \t]*#\\+begin_src\\_>")
          (setq b (point)))
         ((looking-at-p "[ \t]*#\\+end_src\\_>")
          (setq e (line-end-position))
          (when (and (re-search-backward "^[ \t]*#\\+\\(begin\\|end\\)_src\\_>" nil t)
                     (string-equal-ignore-case (match-string 1) "begin"))
            (setq b (match-beginning 0))))
         (t
          (end-of-line)
          (when (and (re-search-backward "^[ \t]*#\\+\\(begin\\|end\\)_src\\_>" nil t)
                     (string-equal-ignore-case (match-string 1) "begin"))
            (setq b (match-beginning 0)))))
        (when b
          (unless e
            (goto-char b)
            (when (re-search-forward "^[ \t]*#\\+end_src\\_>.*$" nil t)
              (setq e (point))))
          (when e
            (goto-char b)
            (while (and (not (bobp))
                        (progn (forward-line -1) (looking-at-p morg--affil-re)))
              (setq b (point)))
            (cons b e))))))

  (defun morg--block-active-p (pos)
    "Не-nil, если POS внутри блока, на котором сейчас курсор."
    (and morg--active-block
         (<= (car morg--active-block) pos (cdr morg--active-block))))

  (defun morg--update-active-block ()
    "После каждой команды: запомнить блок под курсором и перерисовать затронутые блоки."
    (when morg-hide-src-delimiters
      (let ((new (morg--src-bounds))
            (old morg--active-block))
        (unless (equal new old)
          (setq morg--active-block new)
          (dolist (r (list old new))
            (when r
              (font-lock-flush (max (point-min) (car r))
                               (min (point-max) (1+ (cdr r))))))))))

  (defun morg--caption-above-p (pos)
    "Не-nil, если над строкой в POS (через строки-описания) есть #+caption: или #+name:."
    (save-excursion
      (goto-char pos)
      (let (found (case-fold-search t))
        (while (and (not (bobp))
                    (progn (forward-line -1) (looking-at-p morg--affil-re)))
          (when (looking-at-p "[ \t]*#\\+\\(?:caption\\|name\\):") (setq found t)))
        found)))

  (defun morg--hide-line (bol eol)
    "Убрать строку BOL…EOL вместе с переводом строки (display \"\")."
    (put-text-property bol (min (point-max) (1+ eol)) 'display ""))

  ;; --- #+name: у src-блока ------------------------------------------------------------
  ;; Имя блока (#+name: fetch) нужно, чтобы ссылаться на него из других блоков
  ;; (:var x=fetch, <<fetch>>, #+call:). Вне блока оно не выводится отдельной строкой:
  ;;   - есть #+caption: — имя показывается в подписи:  ▍ shell  ‹fetch›  Текст подписи
  ;;   - подписи нет    — само имя становится подписью: ▍ shell  fetch
  ;; Под курсором (внутри блока) показываются настоящие строки.
  (defvar morg-name-color "#bb9af7" "Цвет имени блока (#+name:) в подписи.")

  (defun morg--affil-group (pos)
    "Для группы строк-описаний, в которой лежит строка POS: (ИМЯ CAPTION-P ЯЗЫК).
ЯЗЫК — язык src-блока, который идёт сразу за группой, иначе nil."
    (save-match-data
      (save-excursion
        (let ((case-fold-search t) name cap)
          (goto-char pos)
          (beginning-of-line)
          ;; подняться к началу группы
          (while (and (not (bobp))
                      (save-excursion (forward-line -1) (looking-at-p morg--affil-re)))
            (forward-line -1))
          ;; пройти группу вниз
          (while (looking-at-p morg--affil-re)
            (cond ((looking-at "[ \t]*#\\+name:[ \t]*\\(.*?\\)[ \t]*$")
                   (setq name (match-string-no-properties 1)))
                  ((looking-at-p "[ \t]*#\\+caption:") (setq cap t)))
            (forward-line 1))
          (list (and name (not (string-empty-p name)) name)
                cap
                (when (looking-at "[ \t]*#\\+begin_src[ \t]+\\([^ \t\n]+\\)")
                  (match-string-no-properties 1)))))))

  (defvar morg-vars-max-width 70 "Максимальная ширина показа переменных :var в подписи.")
  (defvar morg-vars-color "#e0af68" "Цвет строки с переменными :var под подписью блока.")

  (defun morg--vars-marker ()
    "Иконка «tune» перед переменными; если глиф не отображается — «ƒ»."
    (let ((icon (and (display-graphic-p) (fboundp 'nerd-icons-mdicon)
                     (ignore-errors (nerd-icons-mdicon "nf-md-tune")))))
      (if (and (stringp icon) (> (length icon) 0) (char-displayable-p (aref icon 0)))
          ;; шрифт иконки (face от nerd-icons) сохраняем, цвет — наш
          (propertize icon 'face (list `(:foreground ,morg-vars-color)
                                       (get-text-property 0 'face icon)))
        (propertize "ƒ" 'face `(:foreground ,morg-vars-color)))))

  (defun morg--block-vars-string (begin-bol)
    "Строка «  <иконка> x=fetch  ·  n=5» из :var заголовка src-блока, чья строка #+begin_src начинается в
BEGIN-BOL; nil, если переменных нет."
    (save-excursion
      (goto-char begin-bol)
      (when (looking-at "[ \t]*#\\+begin_src[ \t]+[^ \t\n]+\\(.*\\)$")
        (let (vars in)
          (dolist (tok (split-string (match-string-no-properties 1)))
            (cond ((string-prefix-p ":" tok) (setq in (equal tok ":var")))
                  (in (push tok vars))))
          (when vars
            (concat
             "  " (morg--vars-marker) " "
             (propertize
              (truncate-string-to-width
               (string-join (nreverse vars) "  ·  ") morg-vars-max-width nil nil "…")
              'face `(:foreground ,morg-vars-color :weight normal :slant normal))))))))

  (defun morg--caption-block-begin (pos)
    "Начало строки #+begin_src, идущей за подписью в строке POS (через строки #+name:), иначе nil."
    (save-excursion
      (goto-char pos)
      (forward-line 1)
      (while (looking-at-p "[ \t]*#\\+[nN][aA][mM][eE]:") (forward-line 1))
      (when (looking-at-p "[ \t]*#\\+begin_src\\_>") (point))))

  (defun morg--style-caption ()
    "font-lock: #+caption:. Группа 1 — «#+caption: » с пробелами; показать «▍ язык  ‹имя›  »."
    (let ((bol (match-beginning 0)) (eol (match-end 0))
          (pb (match-beginning 1)) (pe (match-end 1)))
      (when (and morg-hide-src-delimiters (not (morg--block-active-p bol)))
        (let* ((grp  (morg--affil-group bol))
               (name (nth 0 grp))
               (lang (nth 2 grp)))
          (put-text-property
           pb pe 'display
           (concat (propertize "▍ " 'face `(:foreground ,morg-caption-color :weight bold))
                   (when lang
                     (propertize (concat lang "  ")
                                 'face `(:foreground ,morg-caption-lang-color
                                         :weight normal :slant normal)))
                   (when (and name lang)
                     (propertize (concat "‹" name "›  ")
                                 'face `(:foreground ,morg-name-color
                                         :weight normal :slant normal)))))
        ;; переменные :var блока — после подписи (свёрнутый блок: см. morg--style-src-begin)
        (let ((b (morg--caption-block-begin bol)))
          (when (and b (< eol (point-max))
                     (not (and (fboundp 'org-fold-folded-p)
                               (org-fold-folded-p (save-excursion (goto-char b)
                                                                  (line-end-position))))))
            (let ((v (morg--block-vars-string b)))
              (when v (put-text-property eol (1+ eol) 'display (concat "\n" v "\n")))))))))
    nil)

  (defun morg--style-name ()
    "font-lock: #+name:. Группа 1 — «#+name: ». Только для имён src-блоков."
    (let ((bol (match-beginning 0)) (eol (match-end 0))
          (pb (match-beginning 1)) (pe (match-end 1)))
      (when (and morg-hide-src-delimiters (not (morg--block-active-p bol)))
        (let* ((grp  (morg--affil-group bol))
               (cap  (nth 1 grp))
               (lang (nth 2 grp)))
          (when lang                      ; имя таблицы и т. п. не трогаем
            (if cap
                (morg--hide-line bol eol) ; имя уйдёт в подпись
              ;; подписи нет — имя играет её роль
              (put-text-property
               pb pe 'display
               (concat (propertize "▍ " 'face `(:foreground ,morg-caption-color :weight bold))
                       (propertize (concat lang "  ")
                                   'face `(:foreground ,morg-caption-lang-color
                                           :weight normal :slant normal))))
              (add-face-text-property bol (min (point-max) (1+ eol))
                                      (morg--caption-line-face) t)
              (add-face-text-property pe eol
                                      `(:foreground ,morg-name-color :weight bold) t))))))
    nil)

  (defun morg--style-src-begin ()
    "font-lock: #+begin_src. Группа 1 — параметры после языка."
    (let ((bol (match-beginning 0)) (eol (match-end 0))
          (pb (match-beginning 1)) (pe (match-end 1)))
      (when (and morg-hide-src-delimiters (not (morg--block-active-p bol)))
        (if (morg--caption-above-p bol)
            (if (and (fboundp 'org-fold-folded-p) (org-fold-folded-p eol))
                ;; блок свёрнут: прячем и перевод строки подписи, чтобы стрелка свёртки
                ;; (org-ellipsis) оказалась на строке подписи, сразу после текста
                (let ((pos bol) (v (morg--block-vars-string bol)))
                  (if v
                      ;; есть :var — строка begin_src превращается в строку переменных,
                      ;; стрелка свёртки встаёт в её конце
                      (put-text-property bol eol 'display v)
                    (put-text-property bol eol 'display "")
                    (save-excursion
                      (goto-char bol)
                      (while (and (> pos (point-min))
                                  (progn (forward-line -1)
                                         (looking-at-p "[ \t]*#\\+[nN][aA][mM][eE]:")))
                        (setq pos (point))))
                    (when (> pos (point-min))
                      (put-text-property (1- pos) pos 'display ""))))
              (morg--hide-line bol eol))               ; язык уже в подписи
          (when (< pb pe) (put-text-property pb pe 'invisible t)))))
    nil)

  (defun morg--style-src-end ()
    "font-lock: #+end_src прячется целиком."
    (when (and morg-hide-src-delimiters (not (morg--block-active-p (match-beginning 0))))
      (morg--hide-line (match-beginning 0) (match-end 0)))
    nil)

  ;; --- результаты: #+RESULTS: и строки «: …» --------------------------------------
  (defvar morg-result-color "#9ece6a" "Цвет полосы и фона блока результата.")

  (defun morg--style-results-label ()
    "#+RESULTS[хеш]: вместо служебной строки показываем «↳ результат»."
    (put-text-property (match-beginning 1) (match-end 1) 'display
                       (propertize "↳ результат"
                                   'face `(:foreground ,morg-caption-lang-color :slant italic)))
    nil)

  (defun morg--style-result-colon ()
    "Двоеточие в начале строки результата → тонкая цветная полоса."
    (put-text-property (match-beginning 1) (match-end 1) 'display
                       (propertize "▏" 'face `(:foreground ,morg-result-color)))
    nil)

  (defun morg--result-line-face ()
    `(:background ,(morg--mix morg-result-color (morg--base-bg) 0.07) :extend t))

  (defvar morg--block-keywords
    '(("^[ \t]*\\(#\\+caption:[ \t]*\\).*$"
       (0 (morg--style-caption)))
      ("^[ \t]*\\(#\\+[nN][aA][mM][eE]:[ \t]*\\).*$"
       (0 (morg--style-name)))
      ("^[ \t]*#\\+begin_src[ \t]+[^ \t\n]+\\([^\n]*\\)$"
       (0 (morg--style-src-begin)))
      ("^[ \t]*#\\+end_src\\_>.*$"
       (0 (morg--style-src-end)))
      ("^[ \t]*\\(#\\+[rR][eE][sS][uU][lL][tT][sS]\\(?:\\[[^]\n]*\\]\\)?:\\)"
       (0 (morg--style-results-label)))
      ("^[ \t]*\\(:\\)\\(?: .*\\)?\\(?:\n\\|\\'\\)"
       (0 (morg--result-line-face) prepend)
       (1 (morg--style-result-colon))))
    "Дополнительные font-lock-правила для блоков кода и результатов.")

  (defun morg--setup-block-hiding ()
    ;; в самом конце списка правил: org-modern тоже ставит display на begin/end,
    ;; последнее слово должно остаться за нами
    (font-lock-add-keywords nil morg--block-keywords t)
    (setq morg--active-block nil)
    (add-hook 'post-command-hook #'morg--update-active-block nil t))
  (add-hook 'org-mode-hook #'morg--setup-block-hiding 90)   ; 90 = после org-modern-mode

  ;; --- S-TAB сворачивает и блоки кода --------------------------------------------------
  ;; S-TAB (org-global-cycle) ходит по кругу: обзор → оглавление → показать всё.
  ;; Хук `org-cycle-hook' получает новое состояние. «обзор» и «оглавление» заодно сворачивают
  ;; все блоки (и src, и example…), поэтому после раскрытия заголовка клавишей TAB блоки
  ;; остаются свёрнутыми; «показать всё» раскрывает их обратно.
  (defun morg--cycle-blocks (state)
    "Свернуть блоки при STATE overview/contents, раскрыть при all."
    (when (derived-mode-p 'org-mode)
      (pcase state
        ((or 'overview 'contents)
         (cond ((fboundp 'org-fold-hide-block-all) (org-fold-hide-block-all))
               ((fboundp 'org-hide-block-all) (org-hide-block-all))))
        ('all
         (cond ((fboundp 'org-fold-show-all) (org-fold-show-all '(blocks)))
               ((fboundp 'org-show-block-all) (org-show-block-all)))))
      ;; подпись блока зависит от того, свёрнут ли он, — перерисовать
      (font-lock-flush)))
  (add-hook 'org-cycle-hook #'morg--cycle-blocks)

  ;; --- таблицы: подсветка текущей строки и столбца ---------------------------------
  ;; Пока курсор в таблице, строка и столбец с курсором слегка подкрашены
  ;; (на пересечении — ярче). Выключить: (setq morg-table-highlight nil).
  (defvar morg-table-highlight t)
  (defvar morg-table-hl-color "#7aa2f7")
  (defvar-local morg--table-overlays nil)
  (defvar-local morg--table-hl-state nil)

  (defun morg--table-hl-clear ()
    (mapc #'delete-overlay morg--table-overlays)
    (setq morg--table-overlays nil
          morg--table-hl-state nil))

  (defun morg--table-hl-update ()
    "После каждой команды: подсветить строку и столбец таблицы под курсором."
    (when morg-table-highlight
      (if (not (org-at-table-p))
          (when morg--table-overlays (morg--table-hl-clear))
        (let* ((bol (line-beginning-position))
               (cell (max 1 (how-many "|" bol (point))))
               (state (list bol cell (buffer-chars-modified-tick))))
          (unless (equal state morg--table-hl-state)
            (morg--table-hl-clear)
            (setq morg--table-hl-state state)
            (let ((row-face `(:background ,(morg--mix morg-table-hl-color (morg--base-bg) 0.14)
                              :extend t))
                  (col-face `(:background ,(morg--mix morg-table-hl-color (morg--base-bg) 0.10)))
                  ov)
              ;; текущая строка
              (setq ov (make-overlay bol (min (point-max) (1+ (line-end-position)))))
              (overlay-put ov 'face row-face)
              (overlay-put ov 'priority 5)
              (push ov morg--table-overlays)
              ;; столбец во всех строках таблицы (кроме разделителей |---+---|)
              (save-excursion
                (goto-char (org-table-begin))
                (let ((end (org-table-end)))
                  (while (< (point) end)
                    (unless (org-at-table-hline-p)
                      (let ((eol (line-end-position)) pipes)
                        (save-excursion
                          (while (search-forward "|" eol t)
                            (push (1- (point)) pipes)))
                        (setq pipes (nreverse pipes))
                        (let ((s (nth (1- cell) pipes))
                              (e (nth cell pipes)))
                          (when (and s e)
                            (setq ov (make-overlay (1+ s) e))
                            (overlay-put ov 'face col-face)
                            (overlay-put ov 'priority 6)
                            (push ov morg--table-overlays)))))
                    (forward-line 1))))))))))

  (defun morg--setup-table-hl ()
    (add-hook 'post-command-hook #'morg--table-hl-update nil t))
  (add-hook 'org-mode-hook #'morg--setup-table-hl)

  ;; --- определения: «Термин — описание» ----------------------------------------------
  ;; Автоматически выделяется термин (1–4 слова) перед тире « — » или « – » (с пробелами)
  ;; в начале строки, пункта списка или предложения. Слово «это» писать не нужно.
  ;; Дефис « - » намеренно не считается: он слишком часто встречается в обычном тексте.
  ;; Не срабатывает в заголовках, таблицах и src-блоках.
  ;; Выключить: (setq morg-definition-highlight nil), затем M-x font-lock-flush.
  (defvar morg-definition-highlight t)

  (defface morg-definition-term
    '((t :foreground "#ff9e64" :weight bold))
    "Лицо термина в определении «Термин — описание».")

  (defconst morg--definition-re
    (concat
     "\\(?:^[ \t]*\\(?:\\(?:[-+*]\\|[0-9]+[.)]\\)[ \t]+\\)?"   ; начало строки / пункта списка
     "\\|[.!?][ \t]+\\)"                                        ; или начало предложения
     "\\(\\(?:[[:alnum:]_/]+\\(?:[-.][[:alnum:]_/]+\\)*\\)"     ; первое слово (можно с - и .)
     "\\(?:[ \t]+[[:alnum:]_/]+\\(?:[-.][[:alnum:]_/]+\\)*\\)\\{0,3\\}"  ; ещё до трёх слов
     "\\(?:[ \t]+([^()\n]\\{1,40\\})\\)?\\)"                           ; необязательно: (перевод)
     "\\(?:[ \t]+[~=][^~=\n]+[~=]\\)?"                                 ; необязательно: ~код~ (не в группе 1)
     "[ \t]+[—–]\\(?:[ \t]\\|$\\)")                                    ; тире, дальше пробел или конец строки
    "Регулярное выражение определения; группа 1 — термин.")

  (defun morg--definition-face ()
    "Font-lock: вернуть лицо термина (группа 1) или nil, если здесь подсвечивать не надо."
    (when morg-definition-highlight
      (save-match-data
        (save-excursion
          (goto-char (match-beginning 1))
          (unless (or (org-at-heading-p)
                      (org-at-table-p)
                      (org-in-src-block-p)
                      (save-excursion        ; строки #+caption:, #+begin_… и т. п.
                        (beginning-of-line)
                        (looking-at-p "[ \t]*#")))
            'morg-definition-term)))))

  (with-eval-after-load 'org
    (font-lock-add-keywords
     'org-mode `((,morg--definition-re (1 (morg--definition-face) prepend))) t))

  ;; --- язык src-блока -> режим для подсветки -----------------------------------------
  ;; Org по имени языка сам ищет режим вида <язык>-mode. Режима rust-mode у нас нет
  ;; (только встроенный rust-ts-mode), а смену major-mode-remap-alist Org не учитывает —
  ;; поэтому в #+begin_src rust подсветки не было. Указываем режимы явно:
  ;; запись ("rust" . rust-ts) означает режим rust-ts-mode (Org сам добавляет "-mode").
  (with-eval-after-load 'org
    (dolist (pair '(("rust" . rust-ts)
                    ("c"    . c-ts)
                    ("C"    . c-ts)
                    ("ini"        . my/ini)
                    ("init"       . my/ini)
                    ("js"         . js-ts)
                    ("javascript" . js-ts)
                    ("ts"         . typescript-ts)
                    ("typescript" . typescript-ts)
                    ;; zsh/bash/shell подсвечиваются режимом sh-mode (отдельного zsh-mode нет)
                    ("zsh"   . sh)
                    ("bash"  . sh)
                    ("shell" . sh)))
      (setf (alist-get (car pair) org-src-lang-modes nil nil #'equal) (cdr pair)))
    ;; json: режима json-mode в Emacs нет, и блок #+begin_src json не подсвечивался.
    ;; Берём json-ts-mode (если установлена грамматика json), иначе встроенный js-json-mode.
    (setf (alist-get "json" org-src-lang-modes nil nil #'equal)
          (if (and (fboundp 'treesit-language-available-p)
                   (treesit-language-available-p 'json))
              'json-ts
            'js-json)))

  ;; --- свёртка объектов и массивов JSON прямо в блоке ----------------------------------
  ;; В src-блоке json (в том числе в результате, :wrap src json) TAB на строке, которая
  ;; заканчивается на «{» или «[», сворачивает всё до парной скобки в «{ … }»; ещё раз TAB —
  ;; раскрывает. C-c n j — свернуть/раскрыть все вложенные объекты блока сразу.
  ;; Свёртка — оверлеи (временные пометки поверх текста): файл не меняется.
  (defun morg--json-open-pos ()
    "Позиция «{»/«[» в конце текущей строки или nil."
    (save-excursion
      (end-of-line)
      (skip-chars-backward " \t")
      (when (memq (char-before) '(?{ ?\[))
        (1- (point)))))

  (defun morg--json-match (open limit)
    "Позиция скобки, парной OPEN (строки в кавычках пропускаются), не дальше LIMIT."
    (save-excursion
      (goto-char (1+ open))
      (let ((depth 1) found)
        (while (and (not found) (< (point) limit)
                    (re-search-forward "[]\"[{}]" limit t))
          (let ((c (char-before)))
            (cond ((eq c ?\")
                   (while (and (< (point) limit) (not (eq (char-after) ?\")))
                     (forward-char (if (eq (char-after) ?\\) 2 1)))
                   (forward-char 1))
                  ((memq c '(?{ ?\[)) (setq depth (1+ depth)))
                  (t (setq depth (1- depth))
                     (when (zerop depth) (setq found (1- (point))))))))
        found)))

  (defun morg--json-fold-at (open limit)
    "Свернуть (или раскрыть, если уже свёрнуто) контейнер с открывающей скобкой в OPEN."
    (let ((ov (cl-find-if (lambda (o) (and (overlay-get o 'morg-jfold)
                                           (= (overlay-start o) (1+ open))))
                          (overlays-at (1+ open)))))
      (if ov
          (progn (delete-overlay ov) 'unfolded)
        (when-let ((close (morg--json-match open limit)))
          (when (> close (1+ open))
            (let ((o (make-overlay (1+ open) close nil t nil)))
              (overlay-put o 'morg-jfold t)
              (overlay-put o 'evaporate t)
              (overlay-put o 'display (propertize " … " 'face 'shadow))
              (overlay-put o 'isearch-open-invisible #'delete-overlay)
              'folded))))))

  (defun morg--json-block ()
    "(НАЧАЛО . КОНЕЦ) содержимого json-блока под точкой или nil."
    (when (and (derived-mode-p 'org-mode) (org-in-src-block-p))
      (let ((el (org-element-at-point)))
        (when (and (eq (org-element-type el) 'src-block)
                   (equal (downcase (or (org-element-property :language el) "")) "json"))
          (cons (org-element-property :post-affiliated el)
                (org-element-property :end el))))))

  (defun morg-json-fold-toggle ()
    "TAB в json-блоке на строке с «{»/«[» в конце: свернуть/раскрыть. Иначе nil (обычный TAB)."
    (when-let ((blk (morg--json-block))
               (open (morg--json-open-pos)))
      (morg--json-fold-at open (cdr blk))
      t))

  (defun morg-json-fold-all ()
    "Свернуть все вложенные объекты json-блока под точкой; если уже что-то свёрнуто — раскрыть всё."
    (interactive)
    (let ((blk (or (morg--json-block) (user-error "Поставьте курсор в src-блок json")))
          (any nil))
      (dolist (o (overlays-in (car blk) (cdr blk)))
        (when (overlay-get o 'morg-jfold) (setq any t) (delete-overlay o)))
      (unless any
        (save-excursion
          (goto-char (car blk))
          (forward-line 2)                        ; верхний контейнер оставляем открытым
          (while (< (point) (cdr blk))
            (when-let ((open (morg--json-open-pos)))
              (morg--json-fold-at open (cdr blk)))
            (forward-line 1))))
      (message (if any "JSON раскрыт" "Вложенные объекты свёрнуты (TAB на строке — раскрыть)"))))

  (with-eval-after-load 'org
    (add-hook 'org-tab-first-hook #'morg-json-fold-toggle)
    (define-key org-mode-map (kbd "C-c n j") #'morg-json-fold-all))

  ;; --- результат JSON подсвечивается как JSON ----------------------------------------
  ;; Обычный :results output вставляется строками «: …» без подсветки. Если вывод блока —
  ;; корректный JSON, он вставляется как #+begin_src json … #+end_src, и Org подсвечивает
  ;; его режимом json. Определение «это JSON» — по настоящему разбору (json-parse-string),
  ;; а не по первому символу. Не применяется, если в :results уже указан формат
  ;; (verbatim, raw, table, code, silent …) — так можно отключить для одного блока:
  ;;   #+begin_src zsh :results output verbatim replace
  (defvar morg-results-auto-json t "Подсвечивать результат-JSON как src-блок json.")
  (defvar morg-results-json-max 300000 "Не разбирать вывод длиннее стольких символов.")

  (defun morg--json-string-p (s)
    (and (stringp s)
         (< (length s) morg-results-json-max)
         (string-match-p "\\`[ \t\n]*[{[]" s)
         (condition-case nil
             (progn (json-parse-string s) t)
           (error
            ;; вывод внешней программы мог прийти «сырыми байтами» (не UTF-8-строкой):
            ;; перекодируем туда-обратно, а если и так не вышло — медленный парсер json.el
            (condition-case nil
                (progn (json-parse-string
                        (decode-coding-string (encode-coding-string s 'utf-8) 'utf-8))
                       t)
              (error
               (condition-case nil
                   (progn (require 'json) (json-read-from-string s) t)
                 (error nil))))))))

  (defun morg--js-object-string-p (s lang)
    "Похоже ли S на вывод console.log объекта/массива из блока js/ts (не JSON)."
    (and (stringp s)
         (member lang '("js" "javascript" "ts" "typescript"))
         (< (length s) morg-results-json-max)
         (string-match-p "\\`[ \t\n]*[{[]" s)
         (string-match-p "[}\\]][ \t\n]*\\'" s)))

  (defun morg--results-json-advice (args)
    "Фильтр аргументов org-babel-insert-result: JSON → «code» с языком json,
вывод console.log из js/ts (объект с ключами без кавычек) → «code» с языком js."
    (let* ((result (nth 0 args))
           (params (nth 1 args))
           (lang   (nth 4 args))
           (new-lang
            (when (and morg-results-auto-json
                       (not (seq-intersection
                             params '("silent" "none" "table" "vector" "list" "raw" "file"
                                      "link" "graphics" "html" "latex" "org" "drawer"
                                      "code" "pp" "verbatim"))))
              (cond ((morg--json-string-p result) "json")
                    ((morg--js-object-string-p result lang) "js")))))
      ;; диагностика: вывод похож на JSON, но не преобразован — сказать почему (в *Messages*)
      (when (and (not new-lang) (stringp result)
                 (string-match-p "\\`[ \t\n]*[{[]" result))
        (message "morg-json: пропущено; :results=%S lang=%S длина=%d; %s"
                 params lang (length result)
                 (cond ((not morg-results-auto-json) "morg-results-auto-json = nil")
                       ((seq-intersection params '("silent" "none" "table" "vector" "list" "raw" "file"
                                                   "link" "graphics" "html" "latex" "org" "drawer"
                                                   "code" "pp" "verbatim"))
                        "в :results есть слово, отключающее преобразование")
                       (t (condition-case err
                              (progn (json-parse-string result) "JSON корректен?!")
                            (error (format "ошибка разбора: %S" err)))))))
      (if new-lang
          (let ((a (append args (make-list (max 0 (- 5 (length args))) nil))))
            (setf (nth 1 a) (cons "code" params))
            (setf (nth 4 a) new-lang)
            a)
        args)))

  (with-eval-after-load 'ob-core
    (advice-add 'org-babel-insert-result :filter-args #'morg--results-json-advice))

  ;; Выполнение блока всегда в UTF-8: временные файлы (запрос psql, скрипт shell) пишутся и
  ;; читаются как UTF-8, поэтому Emacs не спрашивает «Select coding system», а вывод
  ;; программ с кириллицей не превращается в «сырые байты» — даже если демон запущен
  ;; без UTF-8-локали.
  (define-advice org-babel-execute-src-block (:around (fn &rest args) morg-utf8)
    (let ((coding-system-for-read  'utf-8)
          (coding-system-for-write 'utf-8))
      (apply fn args)))

  ;; --- фоновый запуск блоков и время выполнения --------------------------------------
  ;; Фоновый запуск (пакет ob-async): блок с заголовком :async выполняется в отдельном
  ;; процессе Emacs, пока вы продолжаете работать; на месте результата сначала стоит
  ;; #+RESULTS[хеш]:, потом приходит вывод. Пример:
  ;;   #+begin_src zsh :async :results output replace
  ;; Ограничения: блоки с :session не поддерживаются; запросы пароля (TRAMP /sudo::)
  ;; в фоне не работают; typescript в фоне не запускается (запуск .ts определён в этом
  ;; конфиге, а фоновый процесс его не видит) — ts-блоки быстрые, оставьте их обычными.
  (use-package ob-async
    :after org
    :custom
    (ob-async-no-async-languages-alist '("ipython" "typescript" "ts")))

  ;; Время выполнения показывается в эхо-области: «⏱ zsh: 1.42 с».
  (defvar morg-babel-show-time t "Показывать время выполнения src-блока.")
  (defvar morg-babel-time-min 0.3 "Не показывать, если быстрее (секунды); 0 — показывать всегда.")
  (defvar morg--babel-running nil "Очередь фоновых блоков: (МОМЕНТ-СТАРТА . ЯЗЫК).")
  (defvar morg--babel-sync nil "Не-nil, пока обычный (не фоновый) блок выполняется.")

  (defun morg--babel-report (secs label)
    (when (and morg-babel-show-time (>= secs morg-babel-time-min))
      (message "⏱ %s: %s" label
               (if (< secs 1)
                   (format "%d мс" (round (* secs 1000)))
                 (format "%.2f с" secs)))))

  (defun morg--babel-timing-advice (orig &rest args)
    "Вокруг org-babel-execute-src-block: засечь время обычного блока или поставить в очередь фоновый."
    (let* ((info   (or (nth 1 args) (ignore-errors (org-babel-get-src-block-info))))
           (lang   (or (nth 0 info) "блок"))
           (params (nth 2 info))
           (async  (and (assq :async params)
                        (not (equal (cdr (assq :async params)) "no"))
                        (not (member lang (bound-and-true-p ob-async-no-async-languages-alist)))
                        (null (cdr (assq :session params)))))
           (start  (float-time)))
      (if async
          (progn (setq morg--babel-running
                       (append morg--babel-running (list (cons start lang))))
                 (apply orig args))
        (prog1 (let ((morg--babel-sync t)) (apply orig args))
          (morg--babel-report (- (float-time) start) lang)))))

  (defun morg--babel-async-done ()
    "org-babel-after-execute-hook: фоновый блок завершился — показать, сколько он шёл."
    (unless morg--babel-sync
      (when-let* ((entry (pop morg--babel-running)))
        (morg--babel-report (- (float-time) (car entry)) (concat (cdr entry) " (фон)")))))

  (with-eval-after-load 'org
    ;; depth -100: самая внешняя обёртка, чтобы видеть и фоновые запуски (их ob-async
    ;; перехватывает и до исходной функции не доходит)
    (advice-add 'org-babel-execute-src-block :around #'morg--babel-timing-advice
                '((depth . -100)))
    (add-hook 'org-babel-after-execute-hook #'morg--babel-async-done))

  ;; --- переход к блоку по имени (#+name:) ------------------------------------------
  ;; C-c n b — список всех именованных блоков и таблиц заметки (язык и подпись справа),
  ;; выбор переносит курсор к блоку (вернуться — C-u C-SPC). Курсор на «x=имя» в строке
  ;; #+begin_src … :var x=имя …, #+header: или #+call: и C-c C-o — прыжок к блоку-источнику.
  (defun morg--named-blocks ()
    "Список (ИМЯ ПОЗИЦИЯ ОПИСАНИЕ) для всех #+name: в буфере, в порядке появления."
    (let (res (case-fold-search t))
      (save-excursion
        (save-restriction
          (widen)
          (goto-char (point-min))
          (while (re-search-forward "^[ \t]*#\\+name:[ \t]*\\([^ \t\n]+\\)" nil t)
            (let ((name (match-string-no-properties 1))
                  (pos (line-beginning-position))
                  caption kind)
              (forward-line 1)
              (while (looking-at-p morg--affil-re)
                (when (looking-at "[ \t]*#\\+caption:[ \t]*\\(.*\\)$")
                  (setq caption (match-string-no-properties 1)))
                (forward-line 1))
              (setq kind (cond ((looking-at "[ \t]*#\\+begin_src[ \t]+\\([^ \t\n]+\\)")
                                (match-string-no-properties 1))
                               ((looking-at-p "[ \t]*|") "таблица")
                               (t "")))
              (push (list name pos (string-trim
                                    (concat kind (when (and caption (not (string-empty-p caption)))
                                                   (concat " · " caption)))))
                    res)))))
      (nreverse res)))

  (defun morg--goto-named (pos)
    (push-mark)
    (widen)
    (goto-char pos)
    (when (fboundp 'org-fold-show-context) (org-fold-show-context 'link-search))
    (recenter 3))

  (defun morg-goto-named-block ()
    "Перейти к именованному блоку/таблице (#+name:) этой заметки."
    (interactive)
    (let ((blocks (morg--named-blocks)))
      (unless blocks (user-error "В этой заметке нет #+name:"))
      (let* ((table
              (lambda (str pred action)
                (if (eq action 'metadata)
                    `(metadata
                      (display-sort-function . identity)
                      (annotation-function
                       . ,(lambda (c)
                            (let ((d (nth 2 (assoc c blocks))))
                              (and d (not (string-empty-p d)) (concat "  " d))))))
                  (complete-with-action action (mapcar #'car blocks) str pred))))
             (choice (completing-read "Блок: " table nil t)))
        (morg--goto-named (nth 1 (assoc choice blocks))))))

  (defun morg--follow-var-reference ()
    "org-open-at-point-functions: курсор на «x=имя» в заголовке блока — перейти к блоку «имя»."
    (when (save-excursion
            (beginning-of-line)
            (looking-at-p "[ \t]*#\\+\\(?:begin_src\\|headers?:\\|call:\\)"))
      (let* ((beg (save-excursion (skip-chars-backward "^ \t\n") (point)))
             (end (save-excursion (skip-chars-forward "^ \t\n") (point)))
             (tok (buffer-substring-no-properties beg end))
             (name (cond ((string-match "=\\([^ \t\n(\\[]+\\)" tok) (match-string 1 tok))
                         ((string-match "\\`\\([^ \t\n(\\[=]+\\)" tok) (match-string 1 tok))))
             (hit (and name (assoc name (morg--named-blocks)))))
        (when hit
          (morg--goto-named (nth 1 hit))
          t))))

  (with-eval-after-load 'org
    (define-key org-mode-map (kbd "C-c n b") #'morg-goto-named-block)
    (add-hook 'org-open-at-point-functions #'morg--follow-var-reference))

  ;; --- подсказки (corfu) для org-babel ---------------------------------------------
  ;; Работает через capf — тот же механизм, что у подсказок по PostgreSQL. Подсказывает:
  ;;   #+<TAB>                  — ключевые слова (#+name:, #+caption:, #+call: …)
  ;;   #+begin_src <TAB>        — языки блоков
  ;;   #+begin_src zsh :<TAB>   — все заголовочные аргументы (:results, :exports, :dir …)
  ;;   … :results <TAB>         — значения аргумента (output, replace, silent …)
  ;;   … :var x=<TAB>           — имена блоков и таблиц из этого файла
  ;;   <<<TAB>                  — имена блоков для noweb внутри src-блока
  ;;   #+call: <TAB>            — имена блоков
  ;; Справа от варианта серым написано, что он делает.
  (defconst morg--babel-header-args
    '((":results" "что делать с результатом"
       (("output"   . "то, что программа вывела (stdout)")
        ("value"    . "значение последнего выражения (по умолчанию)")
        ("replace"  . "заменить прежний результат (по умолчанию)")
        ("append"   . "дописать после прежнего результата")
        ("prepend"  . "вставить перед прежним результатом")
        ("silent"   . "не вставлять в буфер, показать в эхо-области")
        ("none"     . "ничего не вставлять")
        ("table"    . "как таблица Org")
        ("vector"   . "то же, что table")
        ("list"     . "как список Org")
        ("scalar"   . "одно значение как есть")
        ("verbatim" . "дословно (строки «: …»)")
        ("raw"      . "вставить как есть, без оформления")
        ("code"     . "завернуть в src-блок")
        ("org"      . "вставить как разметку Org")
        ("html"     . "в блок export html")
        ("latex"    . "в блок export latex")
        ("pp"       . "красиво распечатать (pretty print)")
        ("drawer"   . "обернуть в drawer :RESULTS:")
        ("file"     . "результат — файл (см. :file)")
        ("link"     . "ссылка на файл")
        ("graphics" . "результат — картинка")))
      (":exports" "что попадёт в экспорт"
       (("code" . "только код") ("results" . "только результат")
        ("both" . "код и результат") ("none" . "ничего")))
      (":eval" "когда разрешён запуск блока"
       (("never" . "не запускать") ("no" . "не запускать") ("query" . "спрашивать")
        ("never-export" . "не запускать при экспорте") ("no-export" . "не запускать при экспорте")
        ("query-export" . "спрашивать при экспорте")))
      (":var" "передать переменную: x=имя-блока, x=5" nil)
      (":session" "общая сессия интерпретатора для блоков" nil)
      (":async" "выполнять в фоне, не блокируя Emacs" (("yes")))
      (":dir" "каталог запуска (в т. ч. TRAMP: /ssh:host:/путь/)" nil)
      (":cache" "кешировать результат, пока код не менялся" (("yes") ("no")))
      (":noweb" "подстановка <<имя>> другого блока"
       (("yes" . "подставлять всегда") ("no") ("tangle" . "только при tangle")
        ("no-export" . "кроме экспорта") ("strip-export") ("eval" . "только при запуске")))
      (":tangle" "выгрузить код в файл" (("yes" . "в файл с именем заметки") ("no")))
      (":file" "файл для результата (картинки, графики)" nil)
      (":file-ext" "расширение файла результата" nil)
      (":output-dir" "каталог для файла результата" nil)
      (":file-desc" "подпись ссылки на файл" nil)
      (":mkdirp" "создавать каталоги при tangle" (("yes") ("no")))
      (":hlines" "сохранять горизонтальные линии таблиц" (("yes") ("no")))
      (":colnames" "первая строка таблицы — заголовки" (("yes") ("no") ("nil")))
      (":rownames" "первый столбец таблицы — имена строк" (("yes") ("no")))
      (":wrap" "обернуть результат в блок" (("src") ("example") ("quote") ("export")))
      (":prologue" "текст, добавляемый перед кодом" nil)
      (":epilogue" "текст, добавляемый после кода" nil)
      (":post" "обработать результат другим блоком" nil)
      (":shebang" "строка #! для tangle" nil)
      (":cmdline" "аргументы командной строки" nil)
      (":stdin" "что подать на стандартный ввод" nil)
      (":comments" "комментарии-ссылки при tangle"
       (("no") ("link") ("yes") ("org") ("both") ("noweb")))
      (":padline" "пустая строка перед блоком при tangle" (("yes") ("no")))
      (":sep" "разделитель полей (CSV)" nil)
      (":engine" "СУБД для sql" (("postgresql") ("mysql") ("sqlite")))
      (":database" "имя базы данных" nil)
      (":dbhost" "хост СУБД" nil)
      (":dbport" "порт СУБД" nil)
      (":dbuser" "пользователь СУБД" nil)
      (":flags" "ключи программы (d2, plantuml …)" nil))
    "Заголовочные аргументы org-babel: (ИМЯ ОПИСАНИЕ ((ЗНАЧЕНИЕ . ОПИСАНИЕ) …)).")

  (defconst morg--babel-keywords
    '(("#+name:"      . "имя блока/таблицы для ссылок")
      ("#+caption:"   . "подпись")
      ("#+header:"    . "заголовочные аргументы отдельной строкой")
      ("#+call:"      . "вызвать именованный блок")
      ("#+begin_src"  . "блок кода")
      ("#+property:"  . "свойство для всего файла")
      ("#+startup:"   . "параметры отображения файла")
      ("#+filetags:"  . "теги всего файла")
      ("#+attr_html:" . "атрибуты для HTML-экспорта"))
    "Ключевые слова для подсказки после «#+».")

  (defun morg--babel-names ()
    "Алист (ИМЯ . описание) для всех #+name: в буфере."
    (let (res (case-fold-search t))
      (save-excursion
        (save-restriction
          (widen)
          (goto-char (point-min))
          (while (re-search-forward "^[ \t]*#\\+name:[ \t]*\\([^ \t\n]+\\)" nil t)
            (push (cons (match-string-no-properties 1)
                        (format "именованный блок, строка %d" (line-number-at-pos)))
                  res))))
      (nreverse res)))

  (defun morg--babel-languages ()
    (mapcar (lambda (l) (cons l nil))
            (delete-dups
             (append (mapcar (lambda (x) (symbol-name (car x)))
                             (bound-and-true-p my/org-babel-languages))
                     '("zsh" "bash" "sh" "ts" "typescript" "js" "javascript" "rust"
                       "python" "sql" "emacs-lisp" "C" "yaml" "json" "toml" "text")))))

  (defconst morg--babel-lang-extensions
    '(("zsh" . "sh") ("bash" . "sh") ("sh" . "sh") ("shell" . "sh")
      ("ts" . "ts") ("typescript" . "ts") ("js" . "js") ("javascript" . "js")
      ("rust" . "rs") ("python" . "py") ("sql" . "sql") ("emacs-lisp" . "el")
      ("C" . "c") ("c" . "c") ("yaml" . "yaml") ("json" . "json") ("toml" . "toml")
      ("text" . "txt") ("plantuml" . "puml") ("mermaid" . "mmd") ("d2" . "d2") ("dot" . "dot"))
    "Язык блока -> расширение файла (по нему подбирается иконка).")

  (defun morg--babel-lang-icon (lang)
    "Иконка nerd-icons для языка src-блока, иначе пустая строка."
    (if (fboundp 'nerd-icons-icon-for-extension)
        (concat (nerd-icons-icon-for-extension
                 (or (cdr (assoc lang morg--babel-lang-extensions)) lang))
                " ")
      ""))

  ;; иконки для заголовочных аргументов и ключевых слов (nerd-icons, набор mdicon)
  (defconst morg--babel-icons
    '((":dir" . "nf-md-folder") (":output-dir" . "nf-md-folder_outline")
      (":file" . "nf-md-file") (":file-ext" . "nf-md-file") (":file-desc" . "nf-md-file")
      (":tangle" . "nf-md-file_export") (":mkdirp" . "nf-md-folder_plus")
      (":async" . "nf-md-lightning_bolt") (":eval" . "nf-md-play")
      (":results" . "nf-md-clipboard_text") (":exports" . "nf-md-export")
      (":var" . "nf-md-code_braces") (":session" . "nf-md-console")
      (":cache" . "nf-md-cached") (":noweb" . "nf-md-puzzle")
      (":hlines" . "nf-md-table") (":colnames" . "nf-md-table") (":rownames" . "nf-md-table")
      (":sep" . "nf-md-table_column") (":wrap" . "nf-md-wrap")
      (":prologue" . "nf-md-console_line") (":epilogue" . "nf-md-console_line")
      (":shebang" . "nf-md-console_line") (":cmdline" . "nf-md-console_line")
      (":stdin" . "nf-md-keyboard") (":post" . "nf-md-function")
      (":comments" . "nf-md-comment") (":padline" . "nf-md-format_line_spacing")
      (":engine" . "nf-md-database") (":database" . "nf-md-database")
      (":dbhost" . "nf-md-server") (":dbport" . "nf-md-server") (":dbuser" . "nf-md-account")
      (":flags" . "nf-md-flag")
      ("#+name:" . "nf-md-label") ("#+caption:" . "nf-md-format_title")
      ("#+header:" . "nf-md-cog") ("#+call:" . "nf-md-play")
      ("#+begin_src" . "nf-md-code_tags") ("#+property:" . "nf-md-tag")
      ("#+startup:" . "nf-md-rocket_launch") ("#+filetags:" . "nf-md-tag_multiple")
      ("#+attr_html:" . "nf-md-language_html5"))
    "Имя варианта подсказки -> имя иконки nerd-icons (mdicon).")

  (defun morg--babel-icon-str (name)
    "Иконка по имени NAME плюс пробел; пустая строка, если иконки нет или nerd-icons не загружен."
    (or (and name (fboundp 'nerd-icons-mdicon)
             (let ((i (ignore-errors (nerd-icons-mdicon name))))
               (and (stringp i) (concat i " "))))
        ""))

  (defun morg--babel-icon (cand)
    "Иконка для аргумента или ключевого слова CAND."
    (morg--babel-icon-str (or (cdr (assoc cand morg--babel-icons)) "nf-md-cog_outline")))

  (defun morg--babel-name-icon (_cand)
    "Иконка для имён блоков из #+name:."
    (morg--babel-icon-str "nf-md-label_outline"))

  (defun morg--babel-result (start end alist &optional space prefix-fn)
    "Результат для capf: ALIST из (ВАРИАНТ . ОПИСАНИЕ); SPACE — добавить пробел после выбора;
PREFIX-FN — функция ВАРИАНТ -> строка, которая показывается слева (иконка)."
    (append
     (list start end
           (lambda (str pred action)
             (if (eq action 'metadata)
                 '(metadata (display-sort-function . identity))
               (complete-with-action action (mapcar #'car alist) str pred)))
           :annotation-function
           (lambda (c) (let ((d (cdr (assoc c alist)))) (when d (concat "  " d))))
           :exclusive 'no)
     (when prefix-fn
       (list :affixation-function
             (lambda (cands)           ; при affixation аннотацию нужно вернуть суффиксом
               (mapcar (lambda (c)
                         (list c (funcall prefix-fn c)
                               (let ((d (cdr (assoc c alist))))
                                 (if d (propertize (concat "  " d) 'face 'completions-annotations) ""))))
                       cands))))
     (when space
       (list :exit-function
             (lambda (_ status) (when (eq status 'finished) (insert " ")))))))

  (defun morg--babel-capf ()
    "capf для строк #+begin_src / #+header: / #+call: и ключевых слов #+…."
    (when (derived-mode-p 'org-mode)
      (let* ((pt (point))
             (bol (line-beginning-position))
             (case-fold-search t))
        (cond
         ;; <<имя>> внутри src-блока
         ((and (looking-back "<<\\([^<>\n ]*\\)" bol)
               (org-in-src-block-p))
          (morg--babel-result (match-beginning 1) pt (morg--babel-names)
                              nil #'morg--babel-name-icon))
         ;; #+call: имя
         ((looking-back "^[ \t]*#\\+call:[ \t]*\\([^ \t(\n]*\\)" bol)
          (morg--babel-result (match-beginning 1) pt (morg--babel-names)
                              nil #'morg--babel-name-icon))
         ;; #+begin_src язык
         ((looking-back "^[ \t]*#\\+begin_src[ \t]+\\([^ \t\n]*\\)" bol)
          (morg--babel-result (match-beginning 1) pt (morg--babel-languages) t
                              #'morg--babel-lang-icon))
         ;; #+ключевое-слово
         ((and (looking-back "^[ \t]*\\(#\\+[[:alpha:]_]*\\)" bol)
               (not (org-in-src-block-p)))
          (morg--babel-result (match-beginning 1) pt morg--babel-keywords t
                              #'morg--babel-icon))
         ;; заголовочные аргументы в #+begin_src язык … / #+header: …
         ((save-excursion
            (goto-char bol)
            (looking-at-p "[ \t]*#\\+\\(?:begin_src[ \t]+[^ \t\n]+\\|headers?:\\)[ \t]"))
          (let* ((start (save-excursion (skip-chars-backward "^ \t") (max (point) bol)))
                 (tok (buffer-substring-no-properties start pt))
                 (before (buffer-substring-no-properties bol start))
                 (key (when (string-match
                             "\\(?:\\`\\|[ \t]\\)\\(:[[:alnum:]_-]+\\)\\(?:[ \t]+[^: \t][^ \t]*\\)*[ \t]+\\'"
                             before)
                        (match-string 1 before))))
            (cond
             ((string-prefix-p ":" tok)           ; имя аргумента
              (morg--babel-result
               start pt
               (mapcar (lambda (a) (cons (car a) (nth 1 a))) morg--babel-header-args)
               t #'morg--babel-icon))
             ((and (equal key ":var") (string-match "=" tok))   ; x=<имя блока>
              (morg--babel-result (+ start (match-end 0)) pt (morg--babel-names)
                                   nil #'morg--babel-name-icon))
             (key                                 ; значение аргумента
              (let ((vals (nth 2 (assoc key morg--babel-header-args))))
                (when vals (morg--babel-result start pt vals)))))))))))

  (defun morg--setup-babel-capf ()
    (add-hook 'completion-at-point-functions #'morg--babel-capf -90 t))
  (add-hook 'org-mode-hook #'morg--setup-babel-capf)

  ;; --- org-tidy: прячет блоки :PROPERTIES: (в том числе :ID: у заметок roam) -------
  (use-package org-tidy
    :hook (org-mode . org-tidy-mode)
    :custom
    (org-tidy-top-property-style 'invisible)   ; блок свойств в начале заметки — совсем скрыт
    (org-tidy-properties-style   'inline))     ; у заголовков — маленький значок

  ;; --- ссылки: цвет по типу ----------------------------------------------------------
  (with-eval-after-load 'org
    (org-link-set-parameters "id"    :face '(:foreground "#7dcfff"))                ; заметки roam
    (org-link-set-parameters "http"  :face '(:foreground "#7aa2f7" :underline t))
    (org-link-set-parameters "https" :face '(:foreground "#7aa2f7" :underline t))
    (org-link-set-parameters "file"  :face '(:foreground "#9ece6a")))

  (use-package org-modern
    :hook (org-mode . org-modern-mode)
    :config
    (morg-apply-text-faces)               ; org-modern-horizontal-rule появляется после загрузки

    :custom
    (org-modern-star                '("◉" "○" "✸" "✿" "◆" "▶"))
    (org-modern-horizontal-rule     t)       ; ----- превращается в линию
    (org-modern-block-fringe        nil)     ; с org-indent фринж у блоков не нужен
    (org-modern-list                '((?* . "•") (?+ . "‣") (?- . "–")))
    (org-modern-checkbox            '((?X . "☑") (?- . "◪") (?\s . "☐")))
    (org-modern-timestamp           t)
    (org-modern-todo                nil)     ; плашки TODO рисуем сами (morg--todo-style)
    (org-modern-priority            t)
    (org-modern-progress            t)
    (org-modern-table               nil)     ; линии таблиц рисуем сами (morg--table-prettify)
    ;; caption/title/date/author оформляем сами (morg--style-caption, org-hidden-keywords),
    ;; остальные ключевые слова org-modern рисует как раньше
    (org-modern-keyword             '(("caption") ("name") ("title") ("date") ("author") (t . t)))
    (org-modern-tag                 nil)     ; теги рисуем сами, как #хэштеги (см. выше)
    (org-modern-hide-stars          nil)     ; ведущие звёздочки прячет morg--hide-leading-stars
    (org-modern-todo-faces
     '(("TODO"   :background "#f7768e" :foreground "#1a1b26" :weight bold)
       ("NEXT"   :background "#7aa2f7" :foreground "#1a1b26" :weight bold)
       ("WAIT"   :background "#e0af68" :foreground "#1a1b26" :weight bold)
       ("DONE"   :background "#9ece6a" :foreground "#1a1b26" :weight bold)
       ("CANCEL" :background "#565f89" :foreground "#1a1b26" :weight bold)))
    (org-modern-block-name
     `((t . t)
       ;; <> и </> — иконки nerd-icons: узкие, как картинки (обычные символы шире)
       ("src"       ,(concat (nerd-icons-faicon "nf-fa-angle_left")
                             (nerd-icons-faicon "nf-fa-angle_right"))
                    ,(nerd-icons-faicon "nf-fa-code"))
       ;; у callout-блоков конец — просто цветная полоса (текст — один пробел)
       ("note"      ,(nerd-icons-faicon "nf-fa-info_circle")         " ")
       ("tip"       ,(nerd-icons-faicon "nf-fa-lightbulb_o")         " ")
       ("warning"   ,(nerd-icons-faicon "nf-fa-exclamation_triangle") " ")
       ("important" ,(nerd-icons-faicon "nf-fa-exclamation_circle")  " ")
       ("question"  ,(nerd-icons-faicon "nf-fa-question_circle")     " ")
       ("quote"     "❝" "❞")
       ("example"   "»–" "–«"))))

  ;; org-appear: разметка (*жирный*, /курсив/, ~код~), ссылки, сущности и скрытые
  ;; ключевые слова (#+title: и т. п.) показываются полностью только под курсором
  (use-package org-appear
    :hook (org-mode . org-appear-mode)
    :custom
    (org-appear-autoemphasis    t)
    (org-appear-autolinks       t)
    (org-appear-autosubmarkers  t)
    (org-appear-autoentities    t)
    (org-appear-autokeywords    t)
    (org-appear-trigger         'always))

  (require 'morg-pg)                     ; подсказки PostgreSQL в sql-блоках

  ;; --- вставка картинок ------------------------------------------------------
  ;; C-c n v — вставить картинку из буфера обмена (скриншот, «Копировать картинку»);
  ;; C-c n I — вставить картинку из файла (копия кладётся в attachments/);
  ;; а также M-x yank-media (в org-mode зарегистрирован обработчик image/*).
  ;; Для чтения буфера обмена на Wayland нужен пакет wl-clipboard (команда wl-paste).
  (defun morg--image-target (ext)
    "Новое уникальное имя файла картинки с расширением EXT в attachments/."
    (make-directory org-attachments-dir t)
    (expand-file-name (format-time-string (concat "img-%Y%m%d-%H%M%S." ext))
                      org-attachments-dir))

  (defun morg--image-ext (mime)
    "Расширение файла по MIME-типу."
    (pcase mime
      ((or "image/jpeg" "image/jpg") "jpg")
      ("image/svg+xml" "svg")
      (_ (or (cadr (split-string mime "/")) "png"))))

  (defun morg--image-refresh ()
    "Показать картинки в буфере."
    (cond ((fboundp 'org-link-preview-refresh) (org-link-preview-refresh))
          ((fboundp 'org-redisplay-inline-images) (org-redisplay-inline-images))))

  (defun morg--image-insert-link (file)
    "Вставить в точку ссылку на FILE на отдельной строке и показать картинку."
    (unless (bolp) (insert "\n"))
    (insert (format "[[file:%s]]\n" (abbreviate-file-name file)))
    (morg--image-refresh)
    (message "Картинка: %s" (abbreviate-file-name file)))

  (defun morg--yank-image (mimetype data)
    "Обработчик `yank-media': сохранить DATA в файл и вставить ссылку."
    (let ((file (morg--image-target (morg--image-ext (format "%s" mimetype))))
          (coding-system-for-write 'binary))
      (write-region data nil file nil 'silent)
      (morg--image-insert-link file)))

  (defun morg--wl-paste-image ()
    "Забрать картинку из буфера обмена через wl-paste; вернуть имя файла или nil."
    (when (executable-find "wl-paste")
      (let* ((types (with-temp-buffer
                      (when (eq 0 (ignore-errors (call-process "wl-paste" nil t nil "--list-types")))
                        (split-string (buffer-string) "\n" t))))
             (mime (seq-find (lambda (ty) (string-prefix-p "image/" ty)) types)))
        (when mime
          (let ((file (morg--image-target (morg--image-ext mime)))
                (coding-system-for-read 'binary))
            (if (and (eq 0 (call-process "wl-paste" nil (list :file file) nil "--type" mime))
                     (> (or (file-attribute-size (file-attributes file)) 0) 0))
                file
              (ignore-errors (delete-file file))
              nil))))))

  (defun morg-paste-image ()
    "Вставить картинку из буфера обмена в заметку (файл сохраняется в attachments/)."
    (interactive)
    (let ((file (morg--wl-paste-image)))
      (cond (file (morg--image-insert-link file))
            ((fboundp 'yank-media) (yank-media))
            (t (user-error "В буфере обмена нет картинки (и нет wl-paste)")))))

  (defun morg-insert-image-file (src)
    "Скопировать картинку SRC в attachments/ и вставить ссылку на неё."
    (interactive "fКартинка: ")
    (let ((file (morg--image-target (or (file-name-extension src) "png"))))
      (copy-file src file t)
      (morg--image-insert-link file)))

  (add-hook 'org-mode-hook
            (lambda ()
              (when (fboundp 'yank-media-handler)
                (yank-media-handler "image/.*" #'morg--yank-image))))
  (with-eval-after-load 'org
    (define-key org-mode-map (kbd "C-c n v") #'morg-paste-image)
    (define-key org-mode-map (kbd "C-c n I") #'morg-insert-image-file))

  (provide 'morg)
