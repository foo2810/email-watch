# Coding Agent Review Setup

This directory holds agent-agnostic review assets for `email-watch`.
Repository conventions and invariants remain in [`AGENTS.md`](../AGENTS.md).

## Layout

- `agents/prompts/review.md` — Shared review specification (single source of
  truth, adapted from `run-gemini-cli`'s `gemini-review.toml`).
- `agents/scripts/setup.sh` — Generates native review definitions for a
  coding agent from `agents/prompts/review.md` into gitignored paths.
- `agents/scripts/review.sh` — Normalizes a Review Target (intent, scope, and
  patch), runs `setup.sh` if needed, and invokes the selected agent.
- `.github/workflows/pr-review.yml` — Thin GitHub Actions trigger that runs
  `setup.sh gemini`, invokes `google-github-actions/run-gemini-cli` with the
  generated `/email-watch-review` command (not `pr-code-review`), and posts the
  Markdown result with `gh pr comment`.

Agent-specific generated files (`.agents/`, `.gemini/`, `.claude/`, `.codex/`,
`.cursor/`, Copilot instruction files, etc.) are intentionally gitignored.

## Local Usage

Run `setup.sh` directly if you only want to generate the agent definition:

```bash
agents/scripts/setup.sh agy      # .agents/skills/email-watch-review/SKILL.md
agents/scripts/setup.sh gemini   # .gemini/commands/email-watch-review.toml
agents/scripts/setup.sh all
```

Run a review with `review.sh` (runs `setup.sh` automatically unless
`--no-setup` is passed):

```bash
# Review current branch against main (default agent: agy)
agents/scripts/review.sh

# Review an explicit commit range
agents/scripts/review.sh --base main --head HEAD

# Review a single commit
agents/scripts/review.sh --commit <sha>

# Review a patch file or stdin
agents/scripts/review.sh --patch path/to/change.patch
git diff | agents/scripts/review.sh --patch -

# Switch agent or inspect the normalized Review Target without running an agent
agents/scripts/review.sh --agent gemini --base main
agents/scripts/review.sh --target-only --base main
```

You can also set `REVIEW_AGENT` in your environment to change the default agent
for `review.sh`.

## GitHub Actions Setup

The PR review workflow runs on `pull_request` (`opened`, `reopened`,
`synchronize`, `ready_for_review`), skips draft PRs and external fork PRs, and
cancels superseded runs for the same PR.

1. Create a Gemini API key in Google AI Studio (if using a Google AI Pro plan,
   link the monthly $10 credit benefit to a billing account with the required
   minimum $5 prepaid balance; promotional credits are consumed first).
2. Store the key as a repository secret:

   ```bash
   gh secret set GEMINI_API_KEY
   ```

## Adding Another Coding Agent

1. Add a generator function in `agents/scripts/setup.sh` that reads
   `agents/prompts/review.md` and writes the target agent's native format to a
   gitignored location.
2. Add the invocation branch in `agents/scripts/review.sh`.
3. Add the generated file/directory paths to `.gitignore` if not already
   listed.

## Note on Cross-Agent Consistency

Although every supported agent receives the same shared specification from
`agents/prompts/review.md` and the same normalized Review Target, review output
and style can still vary across agents because each coding agent has its own
built-in system prompts and tool implementations. This variance is an expected
trade-off of supporting multiple coding agents without locking into a single
vendor.
