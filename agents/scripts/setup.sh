#!/usr/bin/env bash
set -euo pipefail

usage() {
    cat >&2 <<'EOF'
Usage: agents/scripts/setup.sh <agent>

Generate agent-specific review definitions from agents/prompts/review.md.
Generated files are placed in gitignored directories and are not meant to be
committed.

Supported agents:
  agy      Generate Antigravity skill (.agents/skills/email-watch-review/SKILL.md)
  gemini   Generate Gemini CLI command (.gemini/commands/email-watch-review.toml)
  all      Generate definitions for all supported agents
EOF
}

if [[ $# -ne 1 ]]; then
    usage
    exit 1
fi

target_agent="$1"
case "$target_agent" in
    -h|--help)
        usage
        exit 0
        ;;
    agy|gemini|all)
        ;;
    *)
        echo "Error: unsupported agent '$target_agent'." >&2
        usage
        exit 1
        ;;
esac

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "$script_dir/../.." && pwd)"
prompt_file="$repo_root/agents/prompts/review.md"

if [[ ! -f "$prompt_file" ]]; then
    echo "Error: shared prompt not found: $prompt_file" >&2
    exit 1
fi

setup_agy() {
    local dest_dir="$repo_root/.agents/skills/email-watch-review"
    local dest_file="$dest_dir/SKILL.md"
    mkdir -p "$dest_dir"

    {
        cat <<'EOF'
---
name: email-watch-review
description: Review a patch, commit, or commit range against the repository codebase using the shared review specification.
---

EOF
        cat "$prompt_file"
    } > "$dest_file"

    echo "Generated Antigravity review skill: $dest_file" >&2
}

setup_gemini() {
    local dest_dir="$repo_root/.gemini/commands"
    local dest_file="$dest_dir/email-watch-review.toml"
    mkdir -p "$dest_dir"

    python3 - "$prompt_file" "$dest_file" <<'PY'
import sys
from pathlib import Path

prompt_path = Path(sys.argv[1])
dest_path = Path(sys.argv[2])

prompt_text = prompt_path.read_text(encoding="utf-8")
full_prompt = (
    prompt_text.rstrip()
    + "\n\n## Review Target\n\n"
    + "<review-target>\n{{args}}\n</review-target>\n"
)

# Use a TOML basic multiline string with backslashes and triple quotes escaped.
escaped = full_prompt.replace("\\", "\\\\").replace('"""', '\\"\\"\\"')
toml = (
    'description = "Review a patch or commit range against the codebase"\n'
    f'prompt = """\n{escaped}"""\n'
)
dest_path.write_text(toml, encoding="utf-8")
PY

    echo "Generated Gemini CLI review command: $dest_file" >&2
}

case "$target_agent" in
    agy)
        setup_agy
        ;;
    gemini)
        setup_gemini
        ;;
    all)
        setup_agy
        setup_gemini
        ;;
esac
