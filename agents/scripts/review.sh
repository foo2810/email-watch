#!/usr/bin/env bash
set -euo pipefail

usage() {
    cat >&2 <<'EOF'
Usage: agents/scripts/review.sh [options]

Normalize a patch/commit review target, set up the selected coding agent if
needed, and run its review definition generated from agents/prompts/review.md.

Target options (choose one; default compares main..HEAD when available):
  --base <ref>          Base commit/branch for range review (with --head)
  --head <ref>          Head commit/branch for range review (default: HEAD)
  --commit <sha>        Review a single commit
  --patch <file|->      Review a patch file (use '-' for stdin)

Context options:
  --pr-title <text>     Include PR title in the Review Target intent section
  --pr-body-file <file> Include PR body from file in the intent section

Execution options:
  --agent <name>        Agent to run: agy | gemini (default: $REVIEW_AGENT or agy)
  --no-setup            Skip calling agents/scripts/setup.sh
  --target-only         Print the normalized Review Target and exit
  -h, --help            Show this help message
EOF
}

agent="${REVIEW_AGENT:-agy}"
base_ref=""
head_ref="HEAD"
commit_sha=""
patch_file=""
pr_title=""
pr_body_file=""
run_setup=1
target_only=0

while [[ $# -gt 0 ]]; do
    case "$1" in
        --agent)
            [[ $# -ge 2 ]] || { echo "Error: --agent requires a value." >&2; exit 1; }
            agent="$2"
            shift 2
            ;;
        --base)
            [[ $# -ge 2 ]] || { echo "Error: --base requires a value." >&2; exit 1; }
            base_ref="$2"
            shift 2
            ;;
        --head)
            [[ $# -ge 2 ]] || { echo "Error: --head requires a value." >&2; exit 1; }
            head_ref="$2"
            shift 2
            ;;
        --commit)
            [[ $# -ge 2 ]] || { echo "Error: --commit requires a value." >&2; exit 1; }
            commit_sha="$2"
            shift 2
            ;;
        --patch)
            [[ $# -ge 2 ]] || { echo "Error: --patch requires a value." >&2; exit 1; }
            patch_file="$2"
            shift 2
            ;;
        --pr-title)
            [[ $# -ge 2 ]] || { echo "Error: --pr-title requires a value." >&2; exit 1; }
            pr_title="$2"
            shift 2
            ;;
        --pr-body-file)
            [[ $# -ge 2 ]] || { echo "Error: --pr-body-file requires a value." >&2; exit 1; }
            pr_body_file="$2"
            shift 2
            ;;
        --no-setup)
            run_setup=0
            shift
            ;;
        --target-only)
            target_only=1
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "Error: unknown option '$1'." >&2
            usage
            exit 1
            ;;
    esac
done

case "$agent" in
    agy|gemini)
        ;;
    *)
        echo "Error: unsupported agent '$agent' (expected: agy or gemini)." >&2
        exit 1
        ;;
esac

mode_count=0
[[ -n "$base_ref" ]] && mode_count=$((mode_count + 1))
[[ -n "$commit_sha" ]] && mode_count=$((mode_count + 1))
[[ -n "$patch_file" ]] && mode_count=$((mode_count + 1))

if [[ "$mode_count" -gt 1 ]]; then
    echo "Error: specify only one of --base, --commit, or --patch." >&2
    exit 1
fi

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "$script_dir/../.." && pwd)"
setup_script="$script_dir/setup.sh"

if [[ "$mode_count" -eq 0 ]]; then
    if git -C "$repo_root" rev-parse --verify main >/dev/null 2>&1; then
        base_ref="main"
    else
        echo "Error: no review target given and branch 'main' was not found." >&2
        usage
        exit 1
    fi
fi

build_target() {
    if [[ -n "$pr_title" || -n "$pr_body_file" ]]; then
        echo "### Pull Request Context"
        if [[ -n "$pr_title" ]]; then
            echo ""
            echo "**Title:** $pr_title"
        fi
        if [[ -n "$pr_body_file" ]]; then
            if [[ ! -f "$pr_body_file" ]]; then
                echo "Error: PR body file not found: $pr_body_file" >&2
                exit 1
            fi
            echo ""
            echo "**Description:**"
            echo ""
            cat "$pr_body_file"
        fi
        echo ""
    fi

    if [[ -n "$patch_file" ]]; then
        echo "### Scope"
        echo ""
        echo "Patch input: \`$patch_file\`"
        echo ""
        echo "### Patch"
        echo ""
        echo '```diff'
        if [[ "$patch_file" == "-" ]]; then
            cat
        else
            if [[ ! -f "$patch_file" ]]; then
                echo "Error: patch file not found: $patch_file" >&2
                exit 1
            fi
            cat "$patch_file"
        fi
        echo '```'
        return
    fi

    if [[ -n "$commit_sha" ]]; then
        git -C "$repo_root" rev-parse --verify "$commit_sha" >/dev/null
        echo "### Intent (Commit)"
        echo ""
        git -C "$repo_root" show --no-patch --format="%H %s%n%n%b" "$commit_sha"
        echo ""
        echo "### Scope (Changed Files)"
        echo ""
        git -C "$repo_root" show --no-patch --stat "$commit_sha"
        echo ""
        echo "### Patch"
        echo ""
        echo '```diff'
        git -C "$repo_root" show --format="" --patch "$commit_sha"
        echo '```'
        return
    fi

    git -C "$repo_root" rev-parse --verify "$base_ref" >/dev/null
    git -C "$repo_root" rev-parse --verify "$head_ref" >/dev/null

    echo "### Intent (Commits in \`$base_ref..$head_ref\`)"
    echo ""
    git -C "$repo_root" log --format="- %h %s%n%w(0,2,2)%b" "$base_ref..$head_ref"
    echo ""
    echo "### Scope (Changed Files)"
    echo ""
    git -C "$repo_root" diff --stat "$base_ref...$head_ref"
    echo ""
    echo "### Patch"
    echo ""
    echo '```diff'
    git -C "$repo_root" diff "$base_ref...$head_ref"
    echo '```'
}

review_target="$(build_target)"

if [[ "$target_only" -eq 1 ]]; then
    printf '%s\n' "$review_target"
    exit 0
fi

if [[ "$run_setup" -eq 1 ]]; then
    "$setup_script" "$agent"
fi

if [[ "$agent" == "agy" ]]; then
    if ! command -v agy >/dev/null 2>&1; then
        echo "Error: 'agy' command not found in PATH." >&2
        exit 1
    fi
    prompt="$(
        printf 'Use the email-watch-review skill to review the following Review Target against the repository codebase.\n\n<review-target>\n%s\n</review-target>\n' "$review_target"
    )"
    exec agy -p "$prompt"
fi

if [[ "$agent" == "gemini" ]]; then
    if ! command -v gemini >/dev/null 2>&1; then
        echo "Error: 'gemini' command not found in PATH." >&2
        exit 1
    fi
    exec gemini -p "/email-watch-review $review_target"
fi
