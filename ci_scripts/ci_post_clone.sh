#!/bin/bash
set -euo pipefail

# Xcode Cloud post-clone for Revela.
# project.yml is the source of truth — the .xcodeproj is generated, never
# committed. Install XcodeGen and produce it before Xcode Cloud looks for it.

# Stop at once when this version is already on sale (shared guard, pinned). Goes on if it can't be fetched.
if guard=$(curl -fsSL --max-time 20 https://raw.githubusercontent.com/blaineam/ark/269cfb610acf7041a0ebe5f9124fed78f88bf99e/ci/xcc-version-guard.sh); then
  bash -c "$guard" xcc-version-guard "${CI_PRIMARY_REPOSITORY_PATH:-.}" || exit 1
fi

echo "=== Revela: Xcode Cloud post-clone ==="

cd "$CI_PRIMARY_REPOSITORY_PATH"

# Guard: this workflow should only run for app-code changes. The workflow's
# Files-and-Folders start condition (Revela/, project.yml, ci_scripts/) is
# the real gate; this in-script check is the belt to that suspender so a
# docs-only build fails FAST and loud instead of burning 20 compute-minutes.
if git rev-parse HEAD~1 >/dev/null 2>&1; then
    CHANGED=$(git diff --name-only HEAD~1 HEAD || true)
    if [ -n "$CHANGED" ] && ! echo "$CHANGED" | grep -qE '^(Revela/|project\.yml|ci_scripts/)'; then
        echo "No app code changed in this commit:"
        echo "$CHANGED" | sed 's/^/  /'
        echo "Skipping — tighten the workflow's Files-and-Folders start condition if this keeps triggering."
        exit 1
    fi
fi

echo "Installing XcodeGen…"
brew install xcodegen

echo "Generating Xcode project…"
xcodegen generate

echo "=== post-clone complete ==="
