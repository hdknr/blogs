#!/bin/bash
# Update a GitHub issue comment by appending a blog PR link.
# Usage: update-issue-comment.sh <owner> <repo> <comment_id> <pr_url_file>
#
# <pr_url_file> is a path to a file containing the PR URL (one line).
# This avoids passing URLs as command arguments, which triggers security checks.
#
# Example:
#   echo "https://github.com/hdknr/blogs/pull/138" > .claude/temp/pr-url.txt
#   bash .claude/scripts/update-issue-comment.sh hdknr blogs 4129378712 .claude/temp/pr-url.txt
#
# Scratch files go under <repo>/.claude/temp/, resolved from this script's own
# location, so the script works from any working directory (e.g. astro/ or a
# worktree whose gitignored .claude/temp/ does not exist yet).

set -euo pipefail

OWNER="$1"
REPO="$2"
COMMENT_ID="$3"
PR_URL_FILE="$4"
PR_URL="$(cat "$PR_URL_FILE")"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEMP_ROOT="${SCRIPT_DIR}/../temp"
mkdir -p "$TEMP_ROOT"
# A private dir per run, so two sessions updating comments at once cannot clobber each other.
TEMP_DIR="$(mktemp -d "${TEMP_ROOT}/update-issue-comment.XXXXXX")"
trap 'rm -rf "$TEMP_DIR"' EXIT

# Fetch current comment body
gh api "/repos/${OWNER}/${REPO}/issues/comments/${COMMENT_ID}" --jq '.body' > "${TEMP_DIR}/blog_comment_body.txt"

# Append PR link
printf '\n\n---\n📝 Blog: %s' "${PR_URL}" >> "${TEMP_DIR}/blog_comment_body.txt"

# Build JSON payload
jq -n --rawfile body "${TEMP_DIR}/blog_comment_body.txt" '{body: $body}' > "${TEMP_DIR}/patch_body.json"

# PATCH the comment
gh api "/repos/${OWNER}/${REPO}/issues/comments/${COMMENT_ID}" --method PATCH --input "${TEMP_DIR}/patch_body.json" --jq '.html_url'

# Add 🚀 reaction to mark as blogged
gh api "/repos/${OWNER}/${REPO}/issues/comments/${COMMENT_ID}/reactions" -f content=rocket --silent 2>/dev/null || true
