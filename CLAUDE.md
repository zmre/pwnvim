# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

pwnvim is a Nix flake-based, portable Neovim configuration. All plugins and dependencies are declared in `flake.nix` and managed through Nix, ensuring reproducible builds across machines. The configuration is self-contained and doesn't rely on `~/.config/nvim`.

## Build Commands

```bash
# Run directly from GitHub (ephemeral)
nix run github:zmre/pwnvim

# Build locally (creates ./result symlink)
nix build

# Development shell with all dependencies
nix develop

# Update dependencies, build, push to cachix, and show diff
./update.sh

# Local validation suite (lint, startup, plugin load, checkhealth, keymaps)
./check.sh
```

## CI/Testing

GitHub Actions runs on push/PR to main:
- Builds on both `ubuntu-latest` and `macos-latest`
- Uses cachix for binary caching (zmre cache)
- Runs `nix build .#checks.<system>.default` (luacheck + startup test) and `./check.sh`
- `check.sh` drives shared validation helpers in `test/validate.lua` (plugin load, keymap conflicts)
- A pre-commit hook (`.githooks/pre-commit`, wired up by the devShell) runs `nix flake check` or `check.sh`

## Architecture

### Entry Point Flow
`flake.nix` → `init.lua` → loads modules in order:
1. `pwnvim/filetypes.lua` - Filetype detection, autocmds for programming mode
2. `pwnvim/options.lua` - Vim settings, colorschemes (catppuccin/onedark), Neovide GUI config
3. `pwnvim/mappings.lua` - All keybindings (leader is `,`)
4. `pwnvim/abbreviations.lua` - Text abbreviations
5. `pwnvim/plugins.lua` - Thin facade re-exporting per-concern modules from `pwnvim/plugins/`:
   - `ui.lua` - File tree (oil.nvim), git signs, status line, breadcrumbs
   - `diagnostics.lua` - LSP, formatters (conform.nvim), linters (nvim-lint)
   - `picker.lua` - snacks.nvim: picker plus dashboard, bigfile, quickfile, bufdelete, indent, scroll, terminal, zen, gitbrowse, gh
   - `completions.lua` - blink.cmp completion engine
   - `llms.lua` - CodeCompanion AI integration; `llmcli.lua` - sidekick.nvim AI CLI launcher; `agentic.lua` - ACP AI chat sidebar
   - `review.lua` - Code review: typed, per-branch comments over codediff (`:Review`, `,cr*`). Self-contained, no plugin behind it
   - `notes.lua` - Zettelkasten/zk, render-markdown
   - `presenting.lua` - presenting.nvim slideshows (`:Presenting`, `,ns`); markdown slides split on `---` via treesitter (skips frontmatter, code fences, setext underlines)
   - `misc.lua` - Autopairs, matchup, yazi file manager; `pick_folder.lua` - custom folder picker
   - Per-plugin helpers: `lualine.lua`, `treesitter.lua`, `gitsigns.lua`, `oil.lua`, `todo-comments.lua`, `outline.lua`

### Key Patterns

**Dependencies in flake.nix**: All external tools (LSPs, formatters, linters) are declared in the `dependencies` list and made available via `extraMakeWrapperArgs` PATH prefix.

**Plugin Management**: Plugins split into `requiredPlugins` (always loaded) and `optionalPlugins` (lazy-loaded via `packadd`).

**SimpleUI Mode**: Detects limited terminals (`SIMPLEUI=1`, Apple Terminal, linux console) and falls back to 16-color ir_black theme without nerd fonts.

**Paths injected from Nix**: `flake.nix` injects paths as Lua globals in `customRC`:
- `prettier_path` - Prettier binary
- `lldb_path_base` - LLDB debugger for Rust DAP
- `rustanalyzer_path` - rust-analyzer binary
- `treesitter_grammars_path` - Nix-managed treesitter parser directory

### Language Support

Full IDE experience for: Rust, TypeScript/Svelte, Nix, Lua, Python, Markdown/Zettelkasten

Key LSP configs in `plugins.lua` under `M.diagnostics()`:
- Rust: rustaceanvim with rust-analyzer, clippy, lldb debugging
- TypeScript: ts_ls + eslint_d + prettier
- Nix: nixd + alejandra formatter + statix linter
- Python: pyright + black + mypy/ruff

### Notable Files

- `pwnvim/markdown.lua` - Custom markdown features: fold expressions, URL title fetching, daily/meeting notes, zk integration
- `pwnvim/signs.lua` - Diagnostic sign configuration
- `pwnvim/tasks.lua` - Markdown task/checkbox helpers (toggle done, schedule, etc.)
- `pwnvim/icalguy.lua` - Insert today's calendar (`,nic`) and reminders (`,nir`) via ical-guy JSON (macOS, Homebrew-installed)
- `pwnvim/hledger.lua` - hledger journal editing support
- `pwnvim/filemerge.lua` - Buffer-vs-disk conflict resolution: 3-way `git merge-file` against a snapshot taken at load/save, shown as a YOURS | RESULT | DISK diff tab (`:FileMerge`, `,fm`); `:FileDiff` for a plain 2-way. Works around two nvim 0.12 diff bugs (render-markdown segfault on close, `linematch` breaking 3-way `:diffget`); see comments there. Auto-reload itself lives in `M.autoreload()` in `options.lua`
- `pwnvim/plugins/` - Per-concern and per-plugin config modules (see Entry Point Flow)
- `test/validate.lua` - Shared validation helpers used by `check.sh`
- `cheatsheet.md` - Comprehensive keybinding reference

## Key Bindings

Leader key: `,` (comma). Press and wait for which-key popup.

Common prefixes:
- `,f` - Fuzzy finding (snacks.picker)
- `,l` - LSP operations
- `,g` - Git operations (gs=status, gb=branches, gm=commits, gB=browse, gi=issues, gp=PRs)
- `,n` - Notes/writing
- `,r` - Rust-specific commands
- `,d` - Debugging (DAP)
- `Ctrl-\` or `Ctrl-'` - Toggle terminal (snacks.terminal)

Function keys: F2 (file browser), F3 (grep), F7 (outline), F9 (zen mode)
