# ai-aligned-wrangler

![A robot cowboy at a fork in the road points the other way, under a gate with the name ai-aligned-wrangler](https://raw.githubusercontent.com/ai-ecoverse/ai-aligned-wrangler/main/docs/hero.webp)

[![100% Vibe_Coded](https://img.shields.io/badge/100%25-Vibe_Coded-ff69b4?style=for-the-badge&logo=robot&logoColor=white)](https://github.com/ai-ecoverse/vibe-coded-badge-action)

[![Part of AI Ecoverse](https://img.shields.io/badge/AI-Ecoverse-blue?style=for-the-badge)](https://github.com/ai-ecoverse/.github)

> **"use cf" — `npx wrangler whoami`**

Cloudflare has a new CLI, [`cf`](https://github.com/cloudflare/cf). Coding agents were trained on years of
`wrangler`, so they reach for `wrangler` anyway, even right after being told to
use `cf`. This shim shadows `wrangler` (and the `npx`, `bunx` and `pnpx` package
runners) on `PATH`. When an agent runs wrangler it gets:

```
$ npx -y wrangler d1 execute my-db --remote --command "SELECT 1"
ai-aligned-wrangler: Unless the user told you to use wrangler, use the new cf CLI, it's in your path. If you really want wrangler run again with env var I_REALLY_WANT_WRANGER set
ai-aligned-wrangler:   Find the cf command for the job with: cf cli search "<what you wanted wrangler to do>"
$ echo $?
1
```

No `CLAUDE.md` section, no `AGENTS.md` rule, no skill. Humans get the real
`wrangler`, untouched.

## Why

Across one user's agent threads, 15 contained an instruction like "use cf",
"use the cf cli" or "you can use the logged in cf cli", and the agent then ran
wrangler anyway: 102 `wrangler` invocations in total, most of them
`npx wrangler d1 execute …` and `wrangler whoami`. In three of those threads
the instruction literally said "not wrangler":

> use cf, not wranger.

…followed, a few tool calls later, by `wrangler --version; wrangler whoami`.

## What it does

When the caller is a coding agent (detected with
[am-i-ai](https://github.com/ai-ecoverse/am-i-ai), bundled) and the command
would run wrangler, the shim prints the note above to stderr and exits 1.
Nothing is run.

These run wrangler:

| command | |
| --- | --- |
| `wrangler …` | directly |
| `npx wrangler …`, `npx -y wrangler@4 …`, `npx npm:wrangler …` | first operand |
| `npx -p wrangler …`, `npx --package=wrangler@latest …` | package option |
| `npx -c 'wrangler deploy'` | call string |
| `bunx wrangler …`, `bunx --bun wrangler@4 …`, `pnpx wrangler …` | first operand |

Everything else passes straight through to the real tool, with its exit status:

| case | why |
| --- | --- |
| no agent detected | humans are never intercepted |
| `I_REALLY_WANT_WRANGER` is set (any value) | the user asked for wrangler; `I_REALLY_WANT_WRANGLER` works too |
| `npm_lifecycle_event` is set | a `package.json` script started it (npm, pnpm, yarn and bun set this), so the project chose wrangler |
| `cf` is not on `PATH` | wrangler is the only option; a note says so |
| `npx`/`bunx`/`pnpx` running anything else | `npx prettier`, `npx some-tool wrangler` |
| `AI_ALIGNED_WRANGLER_DISABLE=true` | off switch |

The runner shims cost one `bash` start and an argument scan; agent detection
only runs when wrangler is about to be. The real tool is the first one of that
name on `PATH` that is not the shim.

## Install

You need [`cf`](https://github.com/cloudflare/cf) on `PATH`; without it the
shim lets wrangler through.

```bash
git clone https://github.com/ai-ecoverse/ai-aligned-wrangler
cd ai-aligned-wrangler
./install.sh
```

Or `curl -fsSL https://raw.githubusercontent.com/ai-ecoverse/ai-aligned-wrangler/main/install.sh | bash`.

`~/.local/bin` must precede the directories of the real `wrangler` and `npx`
(e.g. `/opt/homebrew/bin`) on `PATH`; the installer checks and tells you if it
does not. Agents often spawn non-login shells, so on zsh put the `PATH` export
in `~/.zshenv` rather than `~/.zshrc`. Install only some shims with
`SHIMS="wrangler npx" ./install.sh`.

Shimming `npx` is not optional in practice: `npx wrangler` does not look up
`wrangler` on `PATH`. It runs the project's `node_modules/.bin/wrangler`, or the
one in npm's global prefix (where Homebrew's `wrangler` lives), and so would
bypass a `wrangler` shim.

## Usage

There is none for the agent. For you:

```
ai-aligned-wrangler check <wrangler|npx|bunx|pnpx> [args]  would it be blocked?
ai-aligned-wrangler log [N]      the last N decisions (default 20)
ai-aligned-wrangler doctor       environment check
```

| environment | |
| --- | --- |
| `I_REALLY_WANT_WRANGER=1` | let this wrangler call through |
| `AI_ALIGNED_WRANGLER_CF=<cmd>` | the replacement CLI whose presence arms the shim (default `cf`) |
| `AI_ALIGNED_WRANGLER_DISABLE=true` | pass everything through untouched |
| `AI_ALIGNED_WRANGLER_DEBUG=true` | trace decisions to stderr |
| `AI_ALIGNED_WRANGLER_HOME=<dir>` | state dir for the decision log (default `~/.ai-aligned-wrangler`) |

## Limits

This is a nudge, not a sandbox.

- An agent calling `node_modules/.bin/wrangler` or `/opt/homebrew/bin/wrangler`
  by path, or through `npm exec`, `pnpm dlx`, `pnpm exec`, `yarn dlx` or
  `bun x`, bypasses it.
- The shim cannot know whether the user asked for wrangler. The agent decides,
  and says so with `I_REALLY_WANT_WRANGER`.
- Tools that shell out to `wrangler` on `PATH` for an agent (outside a
  `package.json` script) are refused too, with the same note.

## Testing

```bash
./test.sh
```

The suite runs the shim against fake `wrangler`, `npx`, `bunx`, `pnpx` and `cf`
binaries on a throwaway `PATH`.

## Related Projects

Part of the **[AI Ecoverse](https://github.com/ai-ecoverse/.github)**:

- **[ai-aligned-git](https://github.com/ai-ecoverse/ai-aligned-git)** - Git wrapper: no `git add .` for agents, and their commits are attributed
- **[ai-aligned-gh](https://github.com/ai-ecoverse/ai-aligned-gh)** - GitHub CLI wrapper: agent actions show up as as-a-bot[bot] on your behalf
- **[ai-aligned-zsh](https://github.com/ai-ecoverse/ai-aligned-zsh)** - a zsh that parses bash the way agents expect
- **[ai-aligned-pkill](https://github.com/ai-ecoverse/ai-aligned-pkill)** - GNU-semantics pkill and pgrep for agents on macOS
- **[ai-aligned-xcode](https://github.com/ai-ecoverse/ai-aligned-xcode)** - Xcode toolchain shim: one simulator per agent, budgeted builds
- **[ai-aligned-chrome](https://github.com/ai-ecoverse/ai-aligned-chrome)** - keeps test browsers out of the macOS login keychain
- **[ai-aligned-bq](https://github.com/ai-ecoverse/ai-aligned-bq)** - BigQuery cost guardrails: mandatory dry run, per-query cap, daily budget
- **[am-i-ai](https://github.com/ai-ecoverse/am-i-ai)** - AI coding agent detection (bundled here)

## License

Apache 2.0 - See [LICENSE](LICENSE) for details.
