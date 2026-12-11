# dotfiles

A collection of configuration files for a modern, efficient development environment on macOS and Linux.

## Overview

This repository uses [mise](https://mise.jdx.dev/) to manage runtimes and CLI tools, and links configuration files into place via the `[dotfiles]` section of `mise.toml`. It is designed to be a "one-command" setup for new machines.

### Key Components

- **Shell:** `zsh` with custom functions and aliases.
- **Editor:** `Neovim` (LazyVim based).
- **Terminal Emulators:** `Ghostty`, `Rex`.
- **Status Line:** `starship`.
- **Interactive tools:** `television`, `herdr`.
- **Tool Management:** `mise` for managing runtimes and CLI tools.

## Getting Started

To set up a new machine, clone this repository and run the bootstrap script:

```bash
git clone https://github.com/JFenstermacher/dotfiles.git ~/.dotfiles
cd ~/.dotfiles
./bootstrap
```

### What the Bootstrap Script Does:

1.  **Installs Mise:** The primary tool manager.
2.  **Installs Dependencies:** Uses `mise install` to fetch all required CLI tools.
3.  **Applies Dotfiles:** Uses `mise bootstrap dotfiles apply` to symlink the entries declared under `[dotfiles]` in `mise.toml` into `$HOME`.

## Rex Copy Mode

Press `Ctrl-a`, then `[` to open the focused pane's screen and retained scrollback in a read-only Neovim overlay with the terminal colors preserved. It starts at the newest output and uses standard Neovim motions and `/` search. Select with `v`, `V`, or `Ctrl-v`; yanking (`y`, `yy`, or `y{motion}`) copies plain text to the Rex client's clipboard without color codes and closes the overlay. Press `q` to close it without copying.

Copy mode loads at most the newest 5,000 lines or 128 KiB of styled output, whichever limit it hits first. The status line shows `[capped]` when older output was omitted. This only limits the Neovim view; Rex keeps its own scrollback.

If the pane is running a full-screen app on the alternate screen, Rex captures only that screen. Run `rex config reload` after changing the Rex bindings.

## Rex Repository Picker

Press `Ctrl-a`, then `p` to open Regent’s repository inventory in a floating picker. Each row shows `owner/repo`, prefixed with 🟢 for a local checkout or ⚪ when not checked out. Type to filter, press `Enter` to switch to the selected repository’s session, or `Esc` to dismiss. The picker reads Regent’s inventory; use `regent repo sync --owner <owner>` to populate it from GitHub without cloning repositories.

When creating a session, Regent clones a missing checkout using GitHub SSH. To let the picker switch the visible session, enable **Remote Control** in Rex Settings → **Rex Server**. If checkout or switching fails, the picker keeps the error visible until you press `Enter`.

## Claude Orchestrator

Personal machine only. Run `orch` (`claude --agent orchestrator`, Fable 5.2) inside a Regent-managed checkout. The orchestrator scopes each request and runs `~/.claude/bin/regent-dispatch`, which creates a `<effort>/<prefix>` worktree with `regent branch add`, then opens a Rex session `<owner>/<repo>@<branch>` without switching focus, with an `agent` pane running `claude --agent worker` on Opus 5.5 and the task as its first prompt.

Workers delegate exploration and independent work to subagents. They send only questions back, using `~/.claude/bin/ask-orchestrator`, which pastes the question into the orchestrator's pane. The orchestrator relays each question to you and sends your answer back with `~/.claude/bin/rex-prompt`.

After verifying and committing, a worker gets one code review from Antigravity with `~/.claude/bin/agy-review`, passing the task's success criteria on stdin. Claude Code has no ACP client, so the script uses [acpx](https://github.com/openclaw/acpx) (`~/.acpx/config.json` registers `agy acp --agent review-lead` as the `agy-review` agent, with read-only tool approval). The `review-lead` agy agent (`antigravity/.gemini/config/agents/`) runs on Gemini 4 Neon and only orchestrates: it invokes three `review-pass` subagents on Gemini 4 Hydrogen in parallel, each with one skill from `antigravity/` that owns a group of concerns: `review-correctness` (control flow, edge cases, concurrency, resource lifecycle), `review-safety` (security and trust boundaries, contracts with callers, tests), and `review-design` (success criteria, scope, data flow, layout, slop). Each pass returns findings as JSON (`file`, `line`, `severity`, `claim`, `evidence`, `fix`), and the lead merges them into one reply tagged by concern. Claude Sonnet 5.5 (`claude -p`, read-only tools) then checks every finding against the code and marks it confirmed, rejected, or duplicate, and the script prints only the confirmed ones under a `VERDICT:` line. A pass the lead reports as failed is skipped and noted; a lead run that fails or returns unusable JSON is retried once. The whole review runs once per worktree: after a review is printed, the script leaves `review-done` in the worktree's git dir and refuses later runs with exit status 4, so a worker can't loop review → fix → review. Exit status 3 means every pass was rejected because agy is out of credits or quota. The worker then skips the review and doesn't retry.

## Per-Machine Overrides

Shared dotfiles live in the repo and apply to every machine. Where a machine needs to diverge, add a machine-local file that the shared config picks up conditionally:

- **git identity:** `git/.gitconfig` includes `~/.gitconfig.work`. Create that file only on the work machine (git silently skips a missing `[include]` path, so the file's presence is the switch). `.gitconfig.work` is gitignored, so it never gets committed.
- **Environment-split configs:** `mise.<env>.toml` files are committed (e.g. `mise.personal.toml`) and loaded when `MISE_ENV=<env>` is set on that machine. Use these for per-machine divergence beyond git. Personal-only global tools and bootstrap packages (such as Tailscale) live in `mise/dotfiles.personal.toml`, which `mise.personal.toml` links to `~/.config/mise/conf.d/dotfiles-personal.toml`: on other machines the link is never made, so mise never loads it. Keep it outside `mise/.config/mise`, whose `symlink-each` mapping would link it everywhere.

## Dotfile Modules

Managed under `[dotfiles]` in `mise.toml`:

| Source | Target | Mode |
|---|---|---|
| `ghostty/` | `~/.config/ghostty` | symlink |
| `rex/` | `~/.config/rex` | symlink |
| `antigravity/` | `~/.gemini/config/{skills,agents}` | symlink-each (personal only, `mise.personal.toml`) |
| `mise/` | `~/.config/mise` | symlink-each |
| `git/` | `~/.gitconfig`, `~/.gitignore_global` | symlink |
| `starship/` | `~/.config/starship.toml` | symlink |
| `television/` | `~/.config/television` | symlink-each |
| `zsh/` | `~/.config/zsh`, `~/.zshenv` | symlink |
| `nvim/` | `~/.config/nvim`, `~/.config/nvim-writing` | symlink |
| `herdr/` | `~/.config/herdr` | symlink-each |
| `claude/` | `~/.claude/{agents,bin,commands}`, `~/.claude/settings.json` | symlink; copy for `settings.json` (personal only, `mise.personal.toml`) |
| `acpx/` | `~/.acpx/config.json` | symlink (personal only, `mise.personal.toml`) |

Run `mise bootstrap dotfiles apply` after editing any of these to sync them out.