#!/usr/bin/env bash
# automate_full_clone.sh
# Fully automate steps 1-5:
# 1) Mirror the site
# 2) Make internal links root-relative (optional)
# 3) Add README/LICENSE/.nojekyll
# 4) Initialize git, commit, set branch
# 5) Create GitHub repo (if needed), push, and enable Pages
#
# Requirements (install on your machine before running):
#  - wget (or httrack; this script uses wget)
#  - git
#  - gh (GitHub CLI) authenticated (gh auth login)
#  - perl (for portable in-place replace)
#
# Usage:
#   ./automate_full_clone.sh \
#     --domain "https://delta-integrated-solutions-501.created.app/" \
#     --owner sanish-coder \
#     --repo delta \
#     --target ~/site-clone-delta
#
# Defaults (can be overridden with flags):
#   domain: https://delta-integrated-solutions-501.created.app/
#   owner: sanish-coder
#   repo: delta
#   branch: main
#   target: ./site-clone
#   visibility: public
#   replace-links: true
#   create-404: true
#   use-ssh: false
#
set -euo pipefail

# Defaults
DOMAIN="https://delta-integrated-solutions-501.created.app/"
OWNER="sanish-coder"
REPO="delta"
BRANCH="main"
TARGET_DIR="./site-clone"
VISIBILITY="public"      # "public" or "private"
DO_REPLACE=true
CREATE_404=true
USE_SSH=false

print_usage() {
  cat <<EOF
Usage: $0 [options]

Options:
  --domain URL         Site URL to mirror (default: ${DOMAIN})
  --owner OWNER        GitHub owner (user or org) (default: ${OWNER})
  --repo NAME          GitHub repo name (default: ${REPO})
  --branch NAME        Branch to push (default: ${BRANCH})
  --target DIR         Local target directory (default: ${TARGET_DIR})
  --visibility public|private  Repo visibility (default: ${VISIBILITY})
  --no-replace         Do NOT rewrite domain links to root-relative
  --no-404             Do NOT copy index.html to 404.html
  --ssh                Use SSH remote (git@github.com:owner/repo.git) instead of HTTPS
  -h|--help            Show this help
EOF
}

# Parse args
while [[ $# -gt 0 ]]; do
  case "$1" in
    --domain) DOMAIN="$2"; shift 2 ;;
    --owner) OWNER="$2"; shift 2 ;;
    --repo) REPO="$2"; shift 2 ;;
    --branch) BRANCH="$2"; shift 2 ;;
    --target) TARGET_DIR="$2"; shift 2 ;;
    --visibility) VISIBILITY="$2"; shift 2 ;;
    --no-replace) DO_REPLACE=false; shift ;;
    --no-404) CREATE_404=false; shift ;;
    --ssh) USE_SSH=true; shift ;;
    -h|--help) print_usage; exit 0 ;;
    *) echo "Unknown arg: $1"; print_usage; exit 1 ;;
  esac
done

echo "Parameters:"
echo "  domain:     $DOMAIN"
echo "  owner:      $OWNER"
echo "  repo:       $REPO"
echo "  branch:     $BRANCH"
echo "  target dir: $TARGET_DIR"
echo "  visibility: $VISIBILITY"
echo "  rewrite links: $DO_REPLACE"
echo "  create 404 fallback: $CREATE_404"
echo "  use ssh remote: $USE_SSH"
echo

# Check dependencies
for cmd in wget git gh perl; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "ERROR: Required command not found: $cmd"
    echo "Install it (brew/apt/etc.) and run again."
    exit 1
  fi
done

# Ensure gh is authenticated
if ! gh auth status >/dev/null 2>&1; then
  echo "ERROR: GitHub CLI (gh) is not authenticated. Run: gh auth login"
  exit 1
fi

# Create target dir
mkdir -p "$TARGET_DIR"
TARGET_DIR="$(cd "$TARGET_DIR" && pwd)"
echo "Working in: $TARGET_DIR"

# Step 1: Mirror the site with wget
echo
echo "==> Mirroring site: $DOMAIN"
# Use wget flags:
# -E: adjust extensions
# -H: span hosts (not needed usually)
# -k: convert links
# -K: backup original files (not used here)
# -p: page requisites
# -nd + --no-host-directories: avoid host dir
# We'll use --no-host-directories to keep files directly under target dir
wget_opts=( --mirror --convert-links --adjust-extension --page-requisites --no-parent --no-host-directories --execute robots=off )
echo "Running: wget ${wget_opts[*]} \"$DOMAIN\" -P \"$TARGET_DIR\""
wget "${wget_opts[@]}" "$DOMAIN" -P "$TARGET_DIR"

echo "Mirror complete."

# Step 2: Make internal links root-relative (optional)
if $DO_REPLACE; then
  echo
  echo "==> Rewriting absolute links referencing the original domain to root-relative..."
  # Escape slashes for perl
  # We'll replace occurrences of DOMAIN with '/'
  # Remove trailing slash when building search string (handle both with/without trailing slash)
  domain_escaped=$(perl -e 'use URI::Escape; $d=shift; $d=~s{/$}{}; print $d; ' "$DOMAIN")
  # We'll search for both forms: with and without trailing slash
  DOMAIN_NO_SLASH="${DOMAIN%/}"
  # Use perl in-place (portable)
  find "$TARGET_DIR" -type f \( -iname "*.html" -o -iname "*.htm" -o -iname "*.css" -o -iname "*.js" \) -print0 \
    | xargs -0 -n1 perl -0777 -pe "s|${DOMAIN_NO_SLASH}/|/|g; s|${DOMAIN_NO_SLASH}|/|g" -i.bak || true
  # Remove backup files created by perl (-i.bak)
  find "$TARGET_DIR" -type f -name "*.bak" -delete || true
  echo "Rewrite done."
else
  echo "Skipping link rewrite (--no-replace)."
fi

# Step 3: Add README, LICENSE, .nojekyll if missing
echo
echo "==> Ensuring README.md, LICENSE, and .nojekyll exist"

if [[ ! -f "$TARGET_DIR/README.md" ]]; then
  cat > "$TARGET_DIR/README.md" <<'EOF'
# delta

Static clone of https://delta-integrated-solutions-501.created.app/

This repository contains a static copy of the site for hosting on GitHub Pages.

Notes:
- Server-side logic (forms, APIs, logins) will not work from this static clone.
- If the site uses client-side routing (SPA), copy index.html to 404.html to enable correct routing on Pages.
EOF
  echo "Created README.md"
else
  echo "README.md already exists; skipping."
fi

if [[ ! -f "$TARGET_DIR/LICENSE" ]]; then
  YEAR="$(date +%Y)"
  cat > "$TARGET_DIR/LICENSE" <<EOF
MIT License

Copyright (c) ${YEAR} ${OWNER}

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
EOF
  echo "Created LICENSE"
else
  echo "LICENSE already exists; skipping."
fi

if [[ ! -f "$TARGET_DIR/.nojekyll" ]]; then
  touch "$TARGET_DIR/.nojekyll"
  echo "Created .nojekyll"
else
  echo ".nojekyll already exists; skipping."
fi

# Step 4: Initialize git, add, commit
echo
echo "==> Git init / commit"
cd "$TARGET_DIR"

if [[ ! -d .git ]]; then
  git init
  echo "Initialized git repository."
else
  echo "Git repo already present."
fi

git add --all

# Commit
if git rev-parse --verify HEAD >/dev/null 2>&1; then
  if git diff --cached --quiet; then
    echo "No staged changes to commit."
  else
    git commit -m "Update static clone: mirrored site and prepared for GitHub Pages"
  fi
else
  git commit -m "Initial static clone of ${DOMAIN}"
fi

# Step 5: Create GitHub repo (if not exists) and push
echo
echo "==> Create or prepare GitHub repository ${OWNER}/${REPO}"

# Determine remote URL
if $USE_SSH; then
  REMOTE_URL="git@github.com:${OWNER}/${REPO}.git"
else
  REMOTE_URL="https://github.com/${OWNER}/${REPO}.git"
fi

# Attempt to create the repo via gh (if it already exists, gh will error; we'll catch and continue)
set +e
if [[ "$VISIBILITY" == "public" ]]; then
  GH_VIS_FLAG="--public"
else
  GH_VIS_FLAG="--private"
fi

# Attempt repo creation if it doesn't exist
if ! gh repo view "${OWNER}/${REPO}" >/dev/null 2>&1; then
  echo "Repository does not exist yet on GitHub. Creating ${OWNER}/${REPO} (visibility: ${VISIBILITY})..."
  # Use current directory as source, but we prefer to create then set remote & push to avoid gh auto-push issues in some configs.
  gh repo create "${OWNER}/${REPO}" $GH_VIS_FLAG --confirm >/dev/null 2>&1
  if [[ $? -ne 0 ]]; then
    echo "Warning: gh repo create failed (maybe due to permissions). Continuing and attempting to set remote and push if possible."
  else
    echo "Repository created."
  fi
else
  echo "Repository already exists on GitHub."
fi
set -e

# Set remote URL (create or update origin)
if git remote get-url origin >/dev/null 2>&1; then
  echo "Updating 'origin' remote to ${REMOTE_URL}"
  git remote set-url origin "$REMOTE_URL"
else
  echo "Adding 'origin' remote ${REMOTE_URL}"
  git remote add origin "$REMOTE_URL"
fi

# Ensure branch name
git branch -M "$BRANCH"

echo "Pushing to ${REMOTE_URL} (branch ${BRANCH})..."
git push -u origin "$BRANCH"

# SPA fallback: copy index.html to 404.html to support client-side routing (optional)
if $CREATE_404; then
  if [[ -f index.html ]] && [[ ! -f 404.html ]]; then
    echo "Creating 404.html from index.html to support client-side routing..."
    cp index.html 404.html
    git add 404.html
    git commit -m "Add 404.html fallback for SPA routing" || true
    git push
  else
    echo "404.html already exists or index.html missing; skipping 404 fallback."
  fi
fi

# Try to enable GitHub Pages via gh api
echo
echo "==> Enabling GitHub Pages (main/root) via GitHub API (gh)"
set +e
# POST /repos/:owner/:repo/pages may return 201/204 or require different auth; try it and on failure instruct manual steps.
gh api -X POST "/repos/${OWNER}/${REPO}/pages" -f source="{\"branch\":\"${BRANCH}\",\"path\":\"/\"}" >/dev/null 2>&1
API_EXIT=$?
set -e

if [[ $API_EXIT -eq 0 ]]; then
  echo "GitHub Pages request submitted."
  echo "It may take a minute to publish."
else
  echo "Could not programmatically enable Pages (gh api returned exit ${API_EXIT})."
  echo "Please enable Pages in the repository UI: Settings → Pages → Source: Branch = ${BRANCH}, Folder = /(root) → Save"
fi

# Construct expected Pages URL
PAGES_URL="https://${OWNER}.github.io/${REPO}/"

echo
echo "Done."
echo "Repository: https://github.com/${OWNER}/${REPO}"
echo "Expected Pages URL (after enabling): ${PAGES_URL}"
echo
echo "Notes / next steps:"
echo " - If some assets still point to the original domain, run a manual search and fix them:"
echo "     grep -R \"${DOMAIN%/}\" -n ."
echo " - If push fails due to auth, ensure 'gh auth login' was run or configure your git credentials/SSH keys."
echo " - If Pages is not yet live, wait a minute or visit the Pages settings to confirm."
echo
exit 0
