# dotfiles

A collection of configuration files for a modern, efficient development environment on macOS and Linux.

## Overview

This repository uses [mise](https://mise.jdx.dev/) to manage runtimes and CLI tools, and links configuration files into place via the `[dotfiles]` section of `mise.toml`. It is designed to be a "one-command" setup for new machines.

### Key Components

- **Shell:** `zsh` with custom functions and aliases.
- **Editor:** `Neovim` (LazyVim based).
- **Terminal Emulators:** `Rex`.
- **Status Line:** `starship`.
- **Tool Management:** `mise` for managing runtimes and CLI tools.

## Getting Started

To set up a new machine, clone this repository and run the bootstrap script:

```bash
git clone https://github.com/JFenstermacher/dotfiles.git ~/.dotfiles
cd ~/.dotfiles
./bootstrap [profile]    # e.g. personal, server; omit it to fuzzy-pick one
```

The profile picks which `mise.<env>.toml` files load on this node (see [Node Profiles](#node-profiles)). Bootstrap saves it to `~/.config/mise/miserc.local.toml`, so later runs (`./bootstrap`, `mise install`, `mise dot apply`) reuse it without an argument or `MISE_ENV`.

### What the Bootstrap Script Does:

1.  **Fetches gum:** Downloads [gum](https://github.com/charmbracelet/gum) (checksum-pinned, cached in `~/.cache/dotfiles-bootstrap`) for the picker and log output, unless one is already on `PATH`. Without it, output is plain and a profile argument is required.
2.  **Installs Mise:** The primary tool manager.
3.  **Saves the node profile:** Uses the argument, or a fuzzy picker of the profiles in the repo when run interactively (the saved profile is listed first), or the saved profile when not interactive. Writes `~/.config/mise/miserc.local.toml` and links `mise/miserc.toml` to `~/.config/mise/miserc.toml`.
4.  **Installs Dependencies:** Uses `mise install` to fetch all required CLI tools.
5.  **Applies Dotfiles:** Uses `mise bootstrap dotfiles apply` to symlink the entries declared under `[dotfiles]` in `mise.toml` into `$HOME`.
6.  **Trusts `~/regent` for Claude Code:** Runs `claude/trust-dir`, which sets `projects["$HOME/regent"].hasTrustDialogAccepted = true` in `~/.claude.json`, so Regent's workers under `~/regent` don't stall at Claude Code's "do you trust this folder?" prompt. It changes only that key, replaces the file atomically, creates a minimal file if there is none, and does nothing when the entry is already there. The file itself is never linked or versioned (Claude Code rewrites it and it holds account data). On an existing machine, re-run `./bootstrap` or just `mise exec -- claude/trust-dir` from the dotfiles, ideally with no Claude Code session open.
7.  **Applies System Config:** Runs `mise bootstrap --only packages,files,services` for the profile's `[bootstrap.*]` sections (system packages, files under `/etc`, system services), using sudo where needed. On `server` nodes this sets up rootless k3s (see below).

## Rex Copy Mode

Press `Ctrl-a`, then `[` to enter Rex's built-in copy mode on the focused pane. It uses Rex's default vi-style keys: `h`/`j`/`k`/`l`, `w`/`b`/`e`, `0`/`^`/`$`, `g`/`G`, `Ctrl-u`/`Ctrl-d` to move; `v`, `V`, or `Ctrl-v` to select; `y` or `Enter` to copy the selection to the Rex client's clipboard and leave; `D` to copy to the end of the line; `/` or `?` to search, then `n`/`N`. Press `q` or `Esc` to leave without copying.

Run `rex config reload` after changing the Rex bindings.

## Rex Regent Keys

The Regent actions (`rex/.config/rex/actions/regent.lua`) run the `regent` CLI against the local daemon and act on the Rex client the key was pressed in:

- `Ctrl-a`, `p`, `s`: the projects overview (`regent project overview`), the `overview` window of the `projects` session. Its list (`regent project overview --view`) shows every open tracker project. Enter starts that project's orchestrator the first time, or switches to it, and the list stays open. `/` filters on key, label and title (Esc clears), `s` shows all statuses, `r` refreshes, `a` shows or hides the architect, `j`/`k` move, and `Ctrl-C` quits. The task list's `p` opens it too.
- `Ctrl-a`, `r`: pick one of this machine's checkouts (`regent repo checkouts`) and open it in its own session, `FORGE:OWNER/REPO` (`regent repo switch`). A repository the machine hasn't cloned yet is opened from a terminal with `regent repo switch OWNER/REPO`, which clones it.
- `Ctrl-a`, `p`, `m`: send one request to every running orchestrator.
- `Ctrl-a`, `a`: the overview with the architect's pane shown (`regent architect`); `Ctrl-a`, `Shift-a` hides or shows that pane (`regent architect --toggle`) without ending its conversation, from any pane, including the architect's own, where the list's `a` can't be pressed.

The first `regent` command starts the daemon, which keeps that command's environment, and the hub's daemon needs `REGENT_TRACKER_SKULD_TOKEN` from it. The token is exported from a machine-local file in `~/.personal/zsh`, which `.zshrc` sources; Rex's server never reads shell startup files, so when the token is missing from its environment the actions load those files first. A daemon already started without the token keeps running without it: `regent daemon stop`, and the next command starts it again.

## Claude Orchestrator

Personal and server machines. Regent runs one orchestrator per project (`claude --agent orchestrator`, Fable 5.2), in that project's window of the `projects` session. A project is a tracker project, identified by its key (`HM-5`), with a short label the orchestrator chooses. The orchestrator scopes each request and dispatches it with `regent worker dispatch`, which creates a `<effort>/<prefix>` worktree on a node Regent picks and opens a Rex session `<forge>:<owner>/<repo>@<branch>` without switching focus, with an `agent` pane running `claude --agent worker` on Opus 5.5 and the task as its first prompt.

Workers delegate exploration and independent work to subagents. They send only questions back, and one completion notice, with `regent message send`, which reaches the orchestrator by the project's key. The orchestrator relays each question to you and sends your answer back with `regent message answer`.

After verifying and committing, a worker gets one code review from Antigravity with `~/.claude/bin/agy-review`, passing the task's success criteria on stdin. Claude Code has no ACP client, so the script uses [acpx](https://github.com/openclaw/acpx) (`~/.acpx/config.json` registers `agy acp --agent review-lead` as the `agy-review` agent, with read-only tool approval). The `review-lead` agy agent (`antigravity/.gemini/config/agents/`) runs on Gemini 4 Neon and only orchestrates: it invokes three `review-pass` subagents on Gemini 4 Hydrogen in parallel, each with one skill from `antigravity/` that owns a group of concerns: `review-correctness` (control flow, edge cases, concurrency, resource lifecycle), `review-safety` (security and trust boundaries, contracts with callers, tests), and `review-design` (success criteria, scope, data flow, layout, slop). Each pass returns findings as JSON (`file`, `line`, `severity`, `claim`, `evidence`, `fix`), and the lead merges them into one reply tagged by concern. Claude Sonnet 5.5 (`claude -p`, read-only tools) then checks every finding against the code and marks it confirmed, rejected, or duplicate, and the script prints only the confirmed ones under a `VERDICT:` line. A pass the lead reports as failed is skipped and noted; a lead run that fails or returns unusable JSON is retried once. The whole review runs once per worktree: after a review is printed, the script leaves `review-done` in the worktree's git dir and refuses later runs with exit status 4, so a worker can't loop review → fix → review. Exit status 3 means every pass was rejected because agy is out of credits or quota. The worker then skips the review and doesn't retry.

## Per-Machine Overrides

Shared dotfiles live in the repo and apply to every machine. Where a machine needs to diverge, add a machine-local file that the shared config picks up conditionally:

- **git identity:** `git/.gitconfig` includes `~/.gitconfig.work`. Create that file only on the work machine (git silently skips a missing `[include]` path, so the file's presence is the switch). `.gitconfig.work` is gitignored, so it never gets committed.
- **Environment-split configs:** see [Node Profiles](#node-profiles).

## Node Profiles

Each node has one profile, saved in `~/.config/mise/miserc.local.toml` (`env = ["<profile>"]`, written by `./bootstrap <profile>`). mise reads it before any config file, so it decides which `mise.<env>.toml` files load on top of `mise.toml`:

- **A role** is a committed `mise.<role>.toml`, and is a profile by the same name. `mise.personal.toml` is for the personal Mac. `mise.server.toml` is for server nodes: it links only the claude config, with no Tailscale and no agy.
- **A combined profile** is an `[env_sets]` entry in `mise/miserc.toml`, such as `gpu-server = ["server", "gpu"]`, which loads `mise.server.toml` and then `mise.gpu.toml`. Bootstrap links this file to `~/.config/mise/miserc.toml` itself rather than through `[dotfiles]`, because mise must read it before any config.
- **Role-only tools** go in a conf.d fragment that only that role links. `mise/dotfiles.personal.toml` (personal tools and bootstrap packages such as Tailscale) is linked by `mise.personal.toml` to `~/.config/mise/conf.d/dotfiles-personal.toml`; on other nodes the link is never made, so mise never loads it. Keep such fragments outside `mise/.config/mise`, whose `symlink-each` mapping links everything in it to every node. (`[dotfiles]` can't go in an `include`d file, which is why roles link fragments instead.)
- **k3s (server):** `mise/dotfiles.server.toml` (linked into conf.d by `mise.server.toml`) runs k3s in [rootless mode](https://docs.k3s.io/advanced#running-rootless-servers-experimental) (experimental) as the systemd user service `dev.mise.k3s-rootless`, from mise's `k3s` tool. It also declares the host prerequisites: the `uidmap`, `slirp4netns` and `fuse-overlayfs` apt packages, cgroup controller delegation for user services (`/etc/systemd/system/user@.service.d/delegate.conf`, effective after the user manager restarts), an AppArmor profile that lets mise's k3s create user namespaces on Ubuntu, and a drop-in for the unit settings mise's service keys lack, such as `Delegate=yes`. The kubeconfig is `~/.kube/k3s.yaml`. Ports below 1024 are published +10000 (80 → 10080). The kubelet runs with `local-storage-capacity-isolation=false`, because it can't read disk stats for a ZFS root in an Incus container and otherwise exits; that means no ephemeral-storage requests, limits or eviction. Lingering (`sudo loginctl enable-linger $USER`) isn't managed by mise. To upgrade, bump the k3s version in both `[tools]` and the service `command`, then run `mise bootstrap --only packages,files,services`; the service restarts on the new binary.
- **OS and architecture:** mise picks the right binary for each platform by itself. To skip a tool on some platforms, add `os` to its entry: `os = ["macos"]`, `os = ["linux/arm64", "macos/arm64"]`.

Run `mise config ls` to see which files a node loads.

## Dotfile Modules

Managed under `[dotfiles]` in `mise.toml`:

| Source | Target | Mode |
|---|---|---|
| `rex/` | `~/.config/rex` | symlink |
| `antigravity/` | `~/.gemini/config/{skills,agents}` | symlink-each (personal only, `mise.personal.toml`) |
| `mise/` | `~/.config/mise` | symlink-each |
| `git/` | `~/.gitconfig`, `~/.gitignore_global` | symlink |
| `starship/` | `~/.config/starship.toml` | symlink |
| `zsh/` | `~/.config/zsh`, `~/.zshenv` | symlink |
| `nvim/` | `~/.config/nvim`, `~/.config/nvim-writing` | symlink |
| `claude/` | `~/.claude/{agents,bin,commands}`, `~/.claude/settings.json` | symlink; copy for `settings.json` (`mise.personal.toml` and `mise.server.toml`) |
| `acpx/` | `~/.acpx/config.json` | symlink (personal only, `mise.personal.toml`) |

Run `mise bootstrap dotfiles apply` after editing any of these to sync them out.