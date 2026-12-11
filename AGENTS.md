# Agent Instructions

Always use semantic commit messages.

## Project Structure

Dotfiles repo managed by [mise](https://mise.jdx.dev/) via the `[dotfiles]` section of `mise.toml`, which maps each tool's config directory to its `$HOME`/`~/.config` location and is applied with `mise bootstrap dotfiles apply`.

Each directory holds configuration for one tool:

```
zsh/          Shell config
nvim/         Neovim
starship/     Status line
mise/         mise config + plugin
git/          .gitconfig, .gitignore_global
npm/          .npmrc (GitHub Packages registry for @mimiskelda; token from $GITHUB_PACKAGES_TOKEN)
antigravity/  Antigravity (agy) skills and custom agents (personal machine only)
acpx/         acpx ACP client config (personal machine only)
claude/       Claude Code architect/orchestrator/worker agents, dispatch scripts, slash commands (personal and server machines, via mise.personal.toml / mise.server.toml)
bin/          Scripts
bootstrap     One-command new-machine setup entry point: ./bootstrap <profile> (profiles: mise.<role>.toml or [env_sets] in mise/miserc.toml)
```

All configs are plain data/script files — there are no sources to compile and no runtime packages.