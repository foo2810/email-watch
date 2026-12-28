# AGENTS.md

Guidelines for coding agents working in `email-watch`.

## Concept

- Zero runtime dependencies; runs using only the Python standard library.
- A minimal CLI watcher designed to compose easily with other tools.

## Purpose & Scope

- `email-watch` watches an IMAP mailbox (via `IDLE`) for newly added emails
  and emits each message in RFC 5322 format.
- It serves both as a CLI tool (`email-watch`) and a minimal Python library
  exposing `email_watch.watch_emails` (`__all__`).
- Out of scope: built-in OAuth authentication (users are expected to use an
  external proxy such as `email-oauth2-proxy`).

## Project Structure

- `src/email_watch/__init__.py` — Public API re-export (`watch_emails`).
- `src/email_watch/cli.py` — Argument parsing, password file loading,
  `stdout` output, and exit status handling.
- `src/email_watch/core.py` — IMAP modified UTF-7 encode/decode, UID and
  message fetching, `IDLE` waiting, and the watcher loop.
- `src/email_watch/logging.py` — Logger supporting normal and systemd
  prefixes, multi-line prefixing, and opt-in `--debug` output.
- `examples/` — Usage examples reading emails from `stdin`:
  `watch-emails.sh`, `watch-emails.py`, `watch-emails-async.py`.
- `pyproject.toml`, `uv.lock`, `.python-version` — Build, lint, and type-check
  configuration.

## Tech Stack

- Python `>=3.14` (pinned to `3.14` in `.python-version`).
- Package manager & build backend: `uv` (`uv_build>=0.10.2,<0.11.0`).
- Dev tools (`dependency-groups.dev`): `pyright[nodejs]`, `ruff`, `ty`.
- No automated test suite exists yet.

## Runtime Contracts & Invariants

- **Output separation**: Write RFC 5322 email messages to `stdout` separated
  by NUL (`\0`) with `flush=True`. Write all logs exclusively to `stderr` via
  `email_watch.logging`.
- **Non-destructive reads**: Fetch message bodies with `(BODY.PEEK[])` so the
  server's `SEEN` flag is never modified.
- **IDLE timeout**: Keep `IDLE` timeout at most 29 minutes (`1740` seconds) to
  avoid server inactivity disconnects.
- **Secrets**: Never pass passwords as CLI arguments (keep `-P` file input) and
  never print passwords or credentials in logs or tracebacks.

## Design & Implementation Rules

1. **Checks must pass**: After making changes, `pyright`, `ty`, and `ruff` must
   all pass.
   ```bash
   uv run ruff check
   uv run pyright
   uv run ty check
   ```
2. **Scoped `ruff` exclusions**: Only suppress `ruff` checks for long string
   literals that cannot reasonably be wrapped (e.g., `# noqa: E501`). Keeping
   those strings intact preserves tool output as a debugging hint and makes
   them easy to locate with `grep`.
3. **Small, incremental changes**: Do not write large patches. Plan work as a
   sequence of small, meaningful changes so code review and `git bisect` stay
   easy.
4. **Occam's razor**: When multiple rules, designs, or implementations achieve
   the same goal, prefer the simpler one.
5. **No unapproved runtime dependencies**: Ask before adding any runtime
   dependency.
