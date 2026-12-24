#!/bin/sh
set -eu

# Apple Xcode Cloud post-clone script
# Installs XcodeGen, generates TriFlow.xcodeproj from project.yml, and runs TriCore unit tests.

export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
REPO_ROOT="${CI_PRIMARY_REPOSITORY_PATH:-$(cd "$(dirname "$0")/.." && pwd)}"
cd "$REPO_ROOT"

echo "==> [Xcode Cloud] Preparing TriFlow in $REPO_ROOT"

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "==> Installing XcodeGen via Homebrew..."
  HOMEBREW_NO_AUTO_UPDATE=1 brew install xcodegen
fi

echo "==> Generating TriFlow.xcodeproj via XcodeGen..."
xcodegen generate

echo "==> Running TriCore Swift Package unit tests..."
(cd TriCore && swift test)

echo "==> [Xcode Cloud] Post-clone setup complete."
