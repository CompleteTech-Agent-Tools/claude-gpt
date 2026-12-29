<!-- showcase:banner:start -->
<p align="center">
  <img src="docs/images/banner.png" alt="claude-gpt by CompleteTech LLC" width="100%">
</p>
<!-- showcase:banner:end -->

<!-- showcase:nav:start -->
**CompleteTech LLC** · [All repositories](https://github.com/CompleteTech-LLC) · [Contributing](https://github.com/CompleteTech-LLC/.github/blob/main/CONTRIBUTING.md) · [Security](https://github.com/CompleteTech-LLC/.github/blob/main/SECURITY.md)
<!-- showcase:nav:end -->

<div align="center">

# claude-gpt

<!-- showcase:badges:start -->
![Language Shell](https://img.shields.io/badge/language-Shell-1E3A8A)
![Type CLI tool](https://img.shields.io/badge/type-CLI%20tool-005ADD)
![License MIT](https://img.shields.io/badge/license-MIT-64748B)
[![Tests](https://github.com/CompleteTech-Agent-Tools/claude-gpt/actions/workflows/test.yml/badge.svg)](https://github.com/CompleteTech-Agent-Tools/claude-gpt/actions/workflows/test.yml)
<!-- showcase:badges:end -->

<!-- showcase:tagline:start -->
<!-- showcase:tagline:generated sha256=a65ed9d03a562eab3c1a0cfe996d19882e59ba3d842fcb1f174c0df805b0c2f9 -->
**Run Claude Code on OpenAI models with your ChatGPT plan, leaving your normal setup untouched.**
<!-- showcase:tagline:end -->

</div>

---

## About

`claude-gpt` starts the Claude Code you already have, but with OpenAI models behind it. You keep the same terminal interface, tools, subagents, skills and hooks, and sign in with your ChatGPT plan instead of an API key.

```bash
claude            # your normal Claude Code, unchanged
claude --openai   # the same interface on GPT models
```

- **Your normal setup stays as it is.** GPT sessions use their own config folder, history and sign-ins.
- **Several accounts, kept apart.** Each account has its own sign-in and its own local gateway. You choose which one a session uses.
- **OpenAI's own sign-in route.** Accounts connect with [Sign in with ChatGPT](https://developers.openai.com/siwc/token-sharing-open-source), which OpenAI documents for open-source and local apps. The launcher refuses an account that is not connected that way.
- **Local only.** The gateway listens on `127.0.0.1` and needs a random key made for each account.

This is an unofficial project. It is not affiliated with, endorsed by or supported by Anthropic or OpenAI.

## Install

You need Linux on x86-64 or ARM64, Bash, `curl`, `jq`, `openssl`, and [Claude Code](https://code.claude.com/docs/en/setup). For accounts, you need a ChatGPT plan that includes Codex.

```bash
git clone https://github.com/CompleteTech-Agent-Tools/claude-gpt.git
cd claude-gpt
./install.sh --shell-function
```

Open a new terminal afterwards. `--shell-function` adds one small function to `~/.bashrc` or `~/.zshrc` so that `claude --openai` works. Leave it out and use the `claude-gpt` command instead; they do the same thing.

The installer downloads one program, [CLIProxyAPI](https://github.com/router-for-me/CLIProxyAPI) 8.1.40, and checks it against a checksum stored in this repository.

## Quick Start

```bash
claude --openai --login --account you@example.com
claude --openai
```

Sign-in opens your browser twice: once for Codex, and once to allow use of your plan. Check that the browser shows the right OpenAI account both times. The first account you connect becomes the default.

## Usage

`--openai` comes first, then any of the options below, then normal Claude Code options.

| Command | What it does |
|---|---|
| `claude --openai` | Start on the default account |
| `claude --openai --account NAME` | Start on a specific account |
| `claude --openai --resume` | Pass any Claude Code option through |
| `claude --openai --login --account NAME` | Connect an account, or finish a sign-in |
| `claude --openai --accounts` | List accounts and whether they are ready |
| `claude --openai --set-default NAME` | Choose the default account |
| `claude --openai --stop --account NAME` | Stop that account's gateway |

An account name can be an email address or a short name such as `work`. If you use an email address, sign-in stops when the browser is logged in to a different account.

### Fast and Ultrafast

In a GPT session, type `/fast` or `/ultrafast` to choose a speed. Repeat the active command to return to Standard. Both commands accept `on`, `off`, and `status`. The lightning bolt beside the prompt shows your selection. The next request uses it without changing models or reasoning effort.

| Model | Fast | Ultrafast |
|---|---|---|
| GPT-6.3 Astra (Opus and Fable) | Yes | No |
| GPT-6.2 Astra | Yes | Yes |
| GPT-6.2 Sol (Sonnet) | Yes | Yes |
| GPT-6 Luna (Haiku) | Yes | No |

For example, start with `claude --openai --model gpt-6.2-astra` and run `/ultrafast`. In an existing session, use `/model gpt-6.2-astra` first. Selecting an unsupported speed leaves your current selection in place. Changing models, clearing the conversation, or starting or resuming a session resets the selection to Standard.

Speed requests depend on your [OpenAI plan and workspace permissions](https://learn.chatgpt.com/docs/agent-configuration/speed). Both speeds can [use more of your allowance or credits](https://learn.chatgpt.com/docs/pricing#speed-multipliers). The indicator shows the speed requested. OpenAI decides whether to serve it. If you previously forced a speed with `CLAUDE_CODE_EXTRA_BODY`, remove that override first. Standard leaves existing request fields alone.

Run `./install.sh` to update an existing installation, then open a new GPT session. These commands use a bundled [Claude Code mod](https://code.claude.com/docs/en/plugins/mods/overview), tested on 2.1.358. They require mods and access to model request hooks. Plain `claude` keeps its own `/fast` command.

## Configuration

Claude Code's model names map to OpenAI models. Set a variable to use a different one:

| In Claude Code | OpenAI model | Variable |
|---|---|---|
| Opus, Fable | `gpt-6.3-astra` | `CLAUDE_GPT_OPUS` |
| Sonnet | `gpt-6.2-sol` | `CLAUDE_GPT_SONNET` |
| Haiku | `gpt-6-luna` | `CLAUDE_GPT_HAIKU` |

On first install, `~/.claude-openai` gets links to your `CLAUDE.md` and skills, and a copy of your hooks and theme. Plugins, MCP servers and permission settings are not copied, so add the ones you want there.

| Location | Contents |
|---|---|
| `~/.claude-openai` | Settings and history for GPT sessions |
| `~/.local/share/claude-gpt/accounts` | Sign-ins and gateway settings, readable only by you |

To remove the tool, run `./uninstall.sh`. It keeps your sign-ins and history and tells you where they are.

## Workflow Diagram

<p align="center">
  <img src="docs/images/overview.png" alt="A terminal connected through an adapter to four account modules, with one account active" width="720">
</p>

```mermaid
flowchart LR
    you["claude --openai"] --> launcher["claude-gpt<br>picks the account"]
    launcher --> cc["Claude Code<br>separate config"]
    cc -->|Anthropic Messages| gw["CLIProxyAPI<br>127.0.0.1, one per account"]
    gw -->|OpenAI Responses| api["OpenAI API"]
    plain["claude"] --> normal["Your normal Claude Code"]
```

The launcher sets a few environment variables and loads the `gpt-speed` mod for that Claude Code process. The mod keeps the speed selection in memory and sets `service_tier` only on Messages requests for the selected model going to the local gateway. The gateway translates between the two APIs and starts on demand, through systemd when it is available.

## Development

```bash
node --test tests/speed.mjs      # speed commands and request routing
claude plugin validate speed     # check the mod with Claude Code
./tests/smoke.sh                 # no account needed
REAL_CLAUDE=1 ./tests/smoke.sh   # also drives your installed Claude Code
```

The smoke test installs into a throwaway home folder and runs the real gateway against a fake OpenAI server. With `REAL_CLAUDE=1` it also checks the speed tiers that reach the server for GPT-6.2 Astra and Sol.

## Notes

- **Not a supported setup.** Anthropic [does not support](https://code.claude.com/docs/en/llm-gateway) using Claude Code with other companies' models, so an update to Claude Code can break this.
- **Tested so far:** file edits, chained tool calls, a subagent and web search, with Claude Code 2.1.358 in December 2026.
- **Features that need a claude.ai login do not work** in GPT sessions, including Remote Control and voice dictation.
- **Long conversations:** Claude Code assumes a 1M-token context for these models, which may be more than your model allows. To compact earlier, set both `CLAUDE_CODE_DISABLE_1M_CONTEXT=1` and `CLAUDE_CODE_MAX_CONTEXT_TOKENS=272000` (or your model's real limit) before you start.
- **Plan limits still apply.** Accounts are never rotated or pooled. Follow OpenAI's terms for each account you connect.
- **Updating the gateway:** its version and checksums are pinned in `install.sh`.

## License

Code and documentation are licensed under the MIT License; see `LICENSE`. CLIProxyAPI is a separate MIT-licensed project that the installer downloads.

<!-- showcase:credit:start -->
<!-- generated-by: github-showcase-skill v=1.0.0 std=ct-std-v1 -->
<p align="center"><sub>README styled with <a href="https://github.com/CompleteTech-Skills/github-showcase-skill">github-showcase-skill</a> by CompleteTech LLC · <a href="https://github.com/CompleteTech-Skills/github-showcase-skill#quick-start">Get the skill</a></sub></p>
<!-- showcase:credit:end -->

<!-- showcase:footer:start -->
<p align="center">
  <a href="https://www.complete.tech">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/CompleteTech-Skills/github-showcase-skill/main/assets/brand/logo-dark.png">
      <img src="https://raw.githubusercontent.com/CompleteTech-Skills/github-showcase-skill/main/assets/brand/logo.png" alt="CompleteTech LLC" width="200">
    </picture>
  </a>
  <br>
  Built by <a href="https://www.complete.tech">CompleteTech LLC</a> · Innovation at Every Integration
</p>
<!-- showcase:footer:end -->
