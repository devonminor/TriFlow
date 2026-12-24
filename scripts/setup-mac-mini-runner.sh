#!/usr/bin/env bash
set -euo pipefail

# One-time setup script to turn your Mac Mini into a $0/month GitHub Actions
# self-hosted runner for devonminor/TriFlow (works completely headlessly over SSH / Tailscale).
#
# Usage:
#   ./scripts/setup-mac-mini-runner.sh <GITHUB_RUNNER_REGISTRATION_TOKEN>
#   (or run with no arguments to be prompted for the token)

REPO_URL="https://github.com/devonminor/TriFlow"
RUNNER_DIR="${RUNNER_DIR:-$HOME/actions-runner-triflow}"
RUNNER_NAME="${RUNNER_NAME:-$(scutil --get LocalHostName 2>/dev/null || hostname -s)-triflow}"

export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

echo "==> Checking macOS build prerequisites..."
XCODE_DIR="$(xcode-select -p 2>/dev/null || true)"
if [[ "$XCODE_DIR" != *"/Xcode"*".app/"* ]]; then
  echo "WARNING: xcode-select currently points to: ${XCODE_DIR:-<unset>}"
  if [[ -d "/Applications/Xcode.app/Contents/Developer" ]]; then
    echo "Switching xcode-select to /Applications/Xcode.app (may prompt for sudo password)..."
    sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
    sudo xcodebuild -license accept || true
  else
    echo "ERROR: Full Xcode.app is not installed in /Applications/Xcode.app."
    echo "Install Xcode from the Mac App Store (or via 'xcodes'), then re-run this script."
    exit 1
  fi
fi

if ! command -v brew >/dev/null 2>&1; then
  echo "ERROR: Homebrew not found. Install it from https://brew.sh first."
  exit 1
fi

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "==> Installing XcodeGen..."
  HOMEBREW_NO_AUTO_UPDATE=1 brew install xcodegen
else
  echo "==> XcodeGen already installed: $(xcodegen --version)"
fi

TOKEN="${1:-}"
if [[ -z "$TOKEN" ]]; then
  echo ""
  echo "Get a 1-time runner token from:"
  echo "  https://github.com/devonminor/TriFlow/settings/actions/runners/new"
  echo "(Look for the --token XXXXX value in the Configure box.)"
  read -r -p "Paste runner registration token: " TOKEN
fi

if [[ -z "$TOKEN" ]]; then
  echo "ERROR: Runner registration token is required."
  exit 1
fi

ARCH="$(uname -m)"
if [[ "$ARCH" == "arm64" ]]; then
  RUNNER_ARCH="arm64"
else
  RUNNER_ARCH="x64"
fi

echo "==> Fetching latest GitHub Actions macOS ($RUNNER_ARCH) runner..."
LATEST_TAG="$(curl -fsSL https://api.github.com/repos/actions/runner/releases/latest | python3 -c 'import json,sys; print(json.load(sys.stdin)["tag_name"])')"
VERSION="${LATEST_TAG#v}"
TARBALL="actions-runner-osx-${RUNNER_ARCH}-${VERSION}.tar.gz"
DOWNLOAD_URL="https://github.com/actions/runner/releases/download/${LATEST_TAG}/${TARBALL}"

mkdir -p "$RUNNER_DIR"
cd "$RUNNER_DIR"

if [[ -f "./svc.sh" ]]; then
  echo "==> Stopping existing runner service (if running)..."
  ./svc.sh stop >/dev/null 2>&1 || true
  ./svc.sh uninstall >/dev/null 2>&1 || true
fi

if [[ ! -f "./config.sh" ]]; then
  echo "==> Downloading $TARBALL..."
  curl -fL -o "$TARBALL" "$DOWNLOAD_URL"
  tar xzf "$TARBALL"
  rm -f "$TARBALL"
fi

echo "==> Registering runner '$RUNNER_NAME' with $REPO_URL..."
./config.sh \
  --url "$REPO_URL" \
  --token "$TOKEN" \
  --name "$RUNNER_NAME" \
  --labels "self-hosted,macOS,${RUNNER_ARCH},triflow" \
  --unattended \
  --replace

echo "==> Installing and starting background launchd service..."
./svc.sh install
if ./svc.sh start; then
  ./svc.sh status
else
  echo "NOTE: launchd user service could not start in this headless SSH session."
  echo "Starting runner in the background with nohup instead (logs: $RUNNER_DIR/runner.log)..."
  nohup ./run.sh > "$RUNNER_DIR/runner.log" 2>&1 </dev/null &
  sleep 2
  pgrep -fl "Runner.Listener" || true
fi

echo ""
echo "DONE! Your Mac Mini is now a \$0/month GitHub Actions runner for TriFlow."
echo "You can close SSH — builds will run automatically in the background whenever triggered."
