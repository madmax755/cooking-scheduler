#!/usr/bin/env bash
# Stable tag pushes, published releases and explicit tags retain their versions.
# Manual builds without a tag bump the latest release tag or pubspec version.
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ "${EVENT_NAME:-}" == release ]]; then
  RELEASE_TAG="${RELEASE_EVENT_TAG:?Missing release tag}"
elif [[ "${REF:-}" == refs/tags/v* ]]; then
  RELEASE_TAG="${REF#refs/tags/}"
elif [[ -n "${DISPATCH_TAG:-}" ]]; then
  RELEASE_TAG="$DISPATCH_TAG"
else
  # Read remote refs without overwriting any tags in the checkout.
  latest=$(git ls-remote --refs --tags origin 'refs/tags/v*' |
    awk -F/ 'NF == 3 && $NF ~ /^v[0-9]+\.[0-9]+\.[0-9]+$/ {print $NF}' |
    sort -V | tail -n 1)
  base=$(GITHUB_OUTPUT=/dev/stdout RELEASE_TAG="$latest" tool/ci_version.sh |
    sed -n 's/^build_number=//p')
  case "${BUMP:-patch}" in
    patch) next=$((base + 1)) ;;
    minor) next=$(((base / 100 + 1) * 100)) ;;
    major) next=$(((base / 10000 + 1) * 10000)) ;;
    *) echo "::error::Expected patch, minor or major." >&2; exit 1 ;;
  esac
  RELEASE_TAG="v$((next / 10000)).$((next / 100 % 100)).$((next % 100))"
fi
if [[ "${EVENT_NAME:-}" == release || "${EVENT_NAME:-}" == push ]] &&
   [[ ! "$RELEASE_TAG" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "::notice::Ignoring non-stable tag $RELEASE_TAG."
  exit 0
fi
export RELEASE_TAG
tool/ci_version.sh
echo 'should_release=true' >>"${GITHUB_OUTPUT:-/dev/stdout}"
