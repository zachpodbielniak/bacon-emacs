# bacon-emacs

Emacs major mode and LSP integration for Bacon `.strip` files (hybrid shell/C language).

Ported from [bacon-nvim](https://gitlab.com/zachpodbielniak/bacon-nvim).

## What it does

- Activates automatically for any `.strip` file via `auto-mode-alist`
- Provides syntax highlighting covering:
  - Shell-style (`#`) and C-style (`/* */`, `//`) comments
  - C preprocessor directives (`#include`, `#define`, `#ifdef`, etc.)
  - C keywords, types, and primitive types
  - GLib/GObject types (`gint`, `GError`, `GHashTable`, etc.)
  - GLib functions (`g_*`) and macros (`G_*`)
  - Shell keywords (`if`, `then`, `fi`, `for`, `do`, `done`, etc.)
  - Shell builtins (`echo`, `export`, `read`, etc.)
  - Shell variables (`$VAR`, `${VAR}`, `$?`, `$@`, etc.)
  - Strings (double- and single-quoted) and numeric literals
  - `TODO`/`FIXME`/`HACK`/`NOTE`/`XXX` annotations
- Hard-TAB indentation (width 4), matching the bacon C style
- Shell-style comment (`# `) as the default `comment-start`
- Integrates with **eglot** (built-in, Emacs 29+) for full LSP features:
  - Diagnostics, go-to-definition, hover docs, completions, rename, code actions
- Wraps the `bacon` CLI for `dump-ast` and `validate` commands
- Evil Ex commands (`:BaconStart`, `:BaconDumpAst`, etc.) for Vim muscle memory

## Requirements

| Requirement | Version |
|---|---|
| Emacs | 29+ |
| eglot | built-in (Emacs 29+) |
| bacon-language-server | any — must be on `$PATH` |
| bacon CLI (optional) | for `:BaconDumpAst` / `:BaconValidate` |
| evil (optional) | for Ex command aliases |

Build `bacon-language-server` from the bacon source:

```bash
make lsp
# then place the binary somewhere in $PATH
```

## Installation

### packages.el

```elisp
(package! bacon-emacs
  :recipe (:type git
           :host nil
           :repo "https://gitlab.com/zachpodbielniak/bacon-emacs"))
```

Run `doom sync` after adding this.

### config.el

Minimal setup — auto-start uses the defaults:

```elisp
(use-package! bacon-emacs
  :defer t)
```

With custom LSP binary path and leader keybindings:

```elisp
(use-package! bacon-emacs
  :defer t
  :config
  (setq bacon-cmd '("/path/to/bacon-language-server"))
  (setq bacon-auto-start t)
  (map! :leader
        :desc "Bacon dump AST"  "b d" #'bacon-dump-ast
        :desc "Bacon validate"  "b v" #'bacon-validate
        :desc "Bacon format"    "b f" #'bacon-format
        :desc "Bacon status"    "b s" #'bacon-status))
```

## Configuration Variables

| Variable | Default | Description |
|---|---|---|
| `bacon-cmd` | `'("bacon-language-server")` | Command list to start the LSP server. First element is the binary; remaining elements are extra argv. |
| `bacon-auto-start` | `t` | When non-nil, call `eglot-ensure` automatically when `bacon-mode` activates. |
| `bacon-root-dir-patterns` | `'("Makefile" "config.yaml" ".git" ".bacon")` | Marker files used to detect the project root. Searched upward from the buffer's file. |

## Interactive Commands

| Command | Description |
|---|---|
| `bacon-start` | Start the LSP server for the current buffer (`eglot-ensure`). |
| `bacon-stop` | Shut down the LSP server attached to the current buffer. |
| `bacon-restart` | Stop then restart the LSP server (300 ms delay between stop and start). |
| `bacon-status` | Print LSP server status to the minibuffer. |
| `bacon-format` | Format the current buffer via LSP (`eglot-format-buffer`). |
| `bacon-dump-ast` | Run `bacon dump-ast <file>` and show output in `*Bacon Dump AST*`. |
| `bacon-validate` | Run `bacon validate <file>` and show output in `*Bacon Validate*`. |

## Evil Ex Commands

All commands are registered with `evil-ex-define-cmd` and are available from
Evil's Ex prompt (`:`) in any buffer where Evil is active.

| Ex command | Emacs function |
|---|---|
| `:BaconStart` | `bacon-start` |
| `:BaconStop` | `bacon-stop` |
| `:BaconStatus` | `bacon-status` |
| `:BaconRestart` | `bacon-restart` |
| `:BaconFormat` | `bacon-format` |
| `:BaconDumpAst` | `bacon-dump-ast` |
| `:BaconValidate` | `bacon-validate` |

## LSP Features (via eglot)

When `bacon-language-server` is running, the following standard LSP features
are available through eglot's default keybindings:

| Key | Action |
|---|---|
| `M-.` | Go to definition |
| `M-,` | Go back |
| `C-c C-d` | Show documentation (hover) |
| `C-c C-r` | Rename symbol |
| `C-c C-a` | Code actions |
| `C-c C-f` | Format buffer |
| `M-n` / `M-p` | Next / previous diagnostic |

Standard `xref` (`M-.`, `M-?`, `C-M-.`) and flymake diagnostics work
automatically once the server is running.

## License

AGPL-3.0-or-later. See [LICENSE](LICENSE).
