;;; bacon-emacs.el --- Bacon script support for Emacs -*- lexical-binding: t; -*-
;;
;; SPDX-License-Identifier: AGPL-3.0-or-later
;; Copyright (C) 2026 Zach Podbielniak
;;
;; Major mode and LSP support for Bacon scripts (hybrid shell/C):
;; .strip, .bacon, .bcon and .bcn files, and any file with a
;; `#!/usr/bin/env bacon' shebang.
;; Integrates with eglot (Emacs 29+).
;;
;; Requirements: Emacs 29+, bacon-language-server
;;
;;; Code:

;; ============================================================================
;; Configuration
;; ============================================================================

(defvar bacon-cmd '("bacon-language-server")
  "Command (as a list) used to start the bacon-language-server.
The first element is the binary name or path; additional elements are argv.")

(defvar bacon-auto-start t
  "When non-nil, automatically start the LSP server when a Bacon file is opened.")

(defvar bacon-root-dir-patterns '("Makefile" "config.yaml" ".git" ".bacon")
  "List of file/directory names used to detect the project root.
`bacon-mode' walks up the directory tree from the current file looking for
any of these markers.  The first containing directory found becomes the root.")

;; ============================================================================
;; Syntax / Font-lock
;; ============================================================================

(defvar bacon-mode-font-lock-keywords
  `(;; Shell-style line comments  #.*$
    ;; Must come before preprocessor so '#' lines get Comment, not PreProc,
    ;; when there is no keyword after the '#'.
    ("#.*$" . font-lock-comment-face)
    ;; C-style block comments /* ... */
    ,@(when t '(("/\\*\\(?:[^*]\\|\\*[^/]\\)*\\*/" . font-lock-comment-face)))
    ;; C-style line comments  //.*$
    ("//.*$" . font-lock-comment-face)
    ;; TODO / FIXME / HACK / NOTE / XXX annotations inside comments
    ("\\b\\(TODO\\|FIXME\\|HACK\\|NOTE\\|XXX\\)\\b" . font-lock-warning-face)
    ;; Preprocessor directives  ^#include, ^#define, ^#ifdef, etc.
    ;; Matches leading whitespace so indented directives are still highlighted.
    ("^\\s-*#\\(include\\|define\\|ifdef\\|ifndef\\|endif\\|elif\\|else\\|if\\|undef\\|pragma\\|error\\|warning\\)\\b"
     . font-lock-preprocessor-face)
    ;; GLib / GObject type names
    ("\\b\\(gint\\|guint\\|glong\\|gulong\
\\|gint8\\|guint8\\|gint16\\|guint16\\|gint32\\|guint32\\|gint64\\|guint64\
\\|gfloat\\|gdouble\\|gboolean\\|gchar\\|guchar\
\\|gpointer\\|gconstpointer\\|gsize\\|gssize\
\\|GObject\\|GObjectClass\\|GType\\|GError\
\\|GList\\|GSList\\|GHashTable\\|GVariant\\|GBytes\
\\|GString\\|GArray\\|GPtrArray\\|GByteArray\
\\|GDateTime\\|GMainLoop\\|GValue\\|GClosure\\|GSignalFlags\
\\|GInputStream\\|GOutputStream\\|GFile\\|GCancellable\
\\|GAsyncResult\\|GTask\\|GSource\\|GIOChannel\\|GKeyFile\\)\\b"
     . font-lock-type-face)
    ;; C language keywords (control flow, storage class, misc)
    ("\\b\\(auto\\|break\\|case\\|const\\|continue\\|default\\|do\\|else\
\\|enum\\|extern\\|for\\|goto\\|if\\|inline\\|register\\|return\
\\|sizeof\\|typeof\\|static\\|struct\\|switch\\|typedef\\|union\
\\|void\\|volatile\\|while\\)\\b"
     . font-lock-keyword-face)
    ;; C primitive types
    ("\\b\\(char\\|double\\|float\\|int\\|long\\|short\\|signed\\|unsigned\
\\|size_t\\|ssize_t\\)\\b"
     . font-lock-type-face)
    ;; Shell control-flow keywords
    ("\\b\\(if\\|then\\|else\\|elif\\|fi\\|for\\|in\\|do\\|done\
\\|while\\|until\\|case\\|esac\\|function\\|return\\|local\
\\|export\\|readonly\\|declare\\|typeset\\|unset\\|shift\
\\|break\\|continue\\|exit\\|trap\\|exec\\|eval\\|source\\|select\\)\\b"
     . font-lock-keyword-face)
    ;; Shell builtins
    ("\\b\\(echo\\|cd\\|pwd\\|ls\\|cat\\|grep\\|sed\\|awk\\|find\
\\|mkdir\\|rm\\|cp\\|mv\\|chmod\\|chown\\|read\\|printf\\|test\
\\|true\\|false\\|set\\|unset\\|export\\|alias\\|unalias\\|type\
\\|which\\|command\\|builtin\\|jobs\\|fg\\|bg\\|wait\\|kill\\|hash\
\\|pushd\\|popd\\|dirs\\|history\\)\\b"
     . font-lock-builtin-face)
    ;; Shell variables  $VAR  ${VAR}  ${VAR:-default}  $?  $!  $$  $#  $@  $*  $0-$9
    ("\\$\\(?:{[^}]+}\\|[a-zA-Z_][a-zA-Z0-9_]*\\|[?!$#@*0-9]\\)"
     . font-lock-variable-name-face)
    ;; GLib g_ functions  g_malloc, g_strdup, etc.
    ("\\bg_[a-z_][a-z0-9_]*\\b" . font-lock-function-name-face)
    ;; GLib G_ macros  G_OBJECT, G_TYPE_CHECK_INSTANCE_CAST, etc.
    ("\\bG_[A-Z_][A-Z0-9_]*\\b" . font-lock-function-name-face)
    ;; Double-quoted strings with escape sequences
    ("\"\\(?:[^\"\\\\]\\|\\\\.\\)*\"" . font-lock-string-face)
    ;; Single-quoted strings (literal — no escape expansion in bash)
    ("'[^']*'" . font-lock-string-face)
    ;; Numeric literals: hex (0x…), octal (0…), integer, float
    ("\\b\\(?:0[xX][0-9a-fA-F]+\\|0[0-7]+\\|[0-9]+\\(?:\\.[0-9]+\\(?:[eE][+-]?[0-9]+\\)?\\)?\\)\\b"
     . font-lock-constant-face))
  "Font-lock keyword list for `bacon-mode'.
Covers the hybrid shell/C syntax used by Bacon scripts.  Derived from
the Vim syntax definition in syntax/strip.vim.")

;; ============================================================================
;; Major mode
;; ============================================================================

;;;###autoload
(define-derived-mode bacon-mode prog-mode "Bacon"
  "Major mode for Bacon scripts (hybrid shell/C language).

Provides syntax highlighting for shell keywords, C keywords, GLib/GObject
types and functions, preprocessor directives, strings, and comments.
Integrates with eglot (Emacs 29+) for LSP features via `bacon-language-server'.

Indentation uses hard TABs (width 4) matching the bacon C style.
Comments use the shell convention:  # comment

\\{bacon-mode-map}"
  ;; Comment style: shell-style by default (bacon convention)
  (setq-local comment-start "# ")
  (setq-local comment-end   "")
  ;; Indentation: hard TABs, width 4 — matches ftplugin/strip.lua
  (setq-local tab-width        4)
  (setq-local indent-tabs-mode t)
  ;; No auto line-wrapping
  (setq-local fill-column 0)
  ;; Font-lock
  (setq-local font-lock-defaults '(bacon-mode-font-lock-keywords))
  ;; Auto-start LSP when the mode activates
  (bacon--maybe-start-lsp))

;; ============================================================================
;; Eglot / LSP integration
;; ============================================================================

(defun bacon--root-dir ()
  "Detect the Bacon project root directory for the current buffer.
Walks up from the buffer's file (or `default-directory') looking for any of
the marker files listed in `bacon-root-dir-patterns'.  Returns the directory
path or nil if none is found."
  (locate-dominating-file
   (or buffer-file-name default-directory)
   (lambda (dir)
     (seq-some (lambda (p) (file-exists-p (expand-file-name p dir)))
               bacon-root-dir-patterns))))

(defun bacon--maybe-start-lsp ()
  "Start eglot for the current buffer if `bacon-auto-start' is non-nil.
Silently skips startup when `bacon-language-server' is not found in PATH."
  (when (and bacon-auto-start
             (executable-find (car bacon-cmd)))
    (eglot-ensure)))

;; Register the server with eglot once eglot is available.
(with-eval-after-load 'eglot
  (add-to-list 'eglot-server-programs `(bacon-mode . ,bacon-cmd)))

;; ============================================================================
;; CLI helper — run bacon sub-commands and display output
;; ============================================================================

(defun bacon--run-cli-display (args title)
  "Run the bacon CLI with ARGS, displaying output in a buffer titled TITLE.
The current buffer's file name is appended to ARGS automatically when the
buffer is visiting a file.  Output is shown immediately in a pop-up buffer
and refreshed when the process exits."
  (let* ((buf  (get-buffer-create (format "*%s*" title)))
         (file (buffer-file-name)))
    ;; Clear previous output
    (with-current-buffer buf
      (let ((inhibit-read-only t))
        (erase-buffer)))
    ;; Spawn the process
    (make-process
     :name   "bacon-cli"
     :buffer buf
     :command (append (list (car bacon-cmd))
                      args
                      (when file (list file)))
     :sentinel
     (lambda (proc _event)
       (unless (process-live-p proc)
         (display-buffer (process-buffer proc)))))
    ;; Show the buffer right away so the user sees it filling in
    (display-buffer buf)))

;; ============================================================================
;; Interactive commands
;; ============================================================================

;;;###autoload
(defun bacon-start ()
  "Start the bacon LSP server for the current buffer via eglot."
  (interactive)
  (if (executable-find (car bacon-cmd))
      (eglot-ensure)
    (message "bacon-emacs: `%s' not found in PATH" (car bacon-cmd))))

;;;###autoload
(defun bacon-stop ()
  "Stop the bacon LSP server attached to the current buffer."
  (interactive)
  (if (eglot-current-server)
      (eglot-shutdown (eglot-current-server))
    (message "bacon-emacs: no LSP server running for this buffer")))

;;;###autoload
(defun bacon-restart ()
  "Restart the bacon LSP server for the current buffer."
  (interactive)
  ;; Shut down existing server, then re-ensure after a short delay so the
  ;; server process has time to exit before we attempt to connect again.
  (when (eglot-current-server)
    (eglot-shutdown (eglot-current-server)))
  (run-with-timer
   0.3 nil
   (lambda ()
     (when (eq major-mode 'bacon-mode)
       (eglot-ensure)))))

;;;###autoload
(defun bacon-status ()
  "Display the status of the bacon LSP server for the current buffer."
  (interactive)
  (if-let ((server (eglot-current-server)))
      (message "bacon-emacs: LSP running — %s" (eglot-server-info server))
    (message "bacon-emacs: LSP not running for this buffer")))

;;;###autoload
(defun bacon-format ()
  "Format the current Bacon buffer using the bacon LSP server."
  (interactive)
  (if (eglot-current-server)
      (eglot-format-buffer)
    (message "bacon-emacs: no LSP server — run `bacon-start' first")))

;;;###autoload
(defun bacon-dump-ast ()
  "Run `bacon dump-ast' on the current file and display the output."
  (interactive)
  (if (buffer-file-name)
      (bacon--run-cli-display '("dump-ast") "Bacon Dump AST")
    (message "bacon-emacs: buffer has no associated file")))

;;;###autoload
(defun bacon-validate ()
  "Run `bacon validate' on the current file and display the output."
  (interactive)
  (if (buffer-file-name)
      (bacon--run-cli-display '("validate") "Bacon Validate")
    (message "bacon-emacs: buffer has no associated file")))

;; ============================================================================
;; Evil Ex command registration
;; ============================================================================

(with-eval-after-load 'evil
  (evil-ex-define-cmd "BaconStart"    #'bacon-start)
  (evil-ex-define-cmd "BaconStop"     #'bacon-stop)
  (evil-ex-define-cmd "BaconStatus"   #'bacon-status)
  (evil-ex-define-cmd "BaconRestart"  #'bacon-restart)
  (evil-ex-define-cmd "BaconFormat"   #'bacon-format)
  (evil-ex-define-cmd "BaconDumpAst"  #'bacon-dump-ast)
  (evil-ex-define-cmd "BaconValidate" #'bacon-validate))

;; ============================================================================
;; Auto-mode association
;; ============================================================================

;;;###autoload
(defconst bacon-file-extensions '("strip" "bacon" "bcon" "bcn")
  "File extensions recognised as Bacon scripts.
`strip' is the original (\"a strip of bacon\"); the others are
accepted aliases.  bacon itself does not care about the extension --- it
will run any file --- so this list exists purely to drive editor
association.")

;;;###autoload
(defconst bacon-auto-mode-regexp
  (concat "\\." (regexp-opt bacon-file-extensions) "\\'")
  "Regexp matching Bacon script file names, for `auto-mode-alist'.")

;;;###autoload
(add-to-list 'auto-mode-alist (cons bacon-auto-mode-regexp 'bacon-mode))

;;;###autoload
(add-to-list 'interpreter-mode-alist '("bacon" . bacon-mode))

(provide 'bacon-emacs)
;;; bacon-emacs.el ends here
