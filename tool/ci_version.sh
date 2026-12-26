#!/usr/bin/env bash
# Fall Line version convention. RELEASE_TAG overrides the pubspec build name.
set -euo pipefail
cd "$(dirname "$0")/.."

tag="${RELEASE_TAG:-}"
if [[ -z "$tag" ]]; then
  version=$(awk '$1 == "version:" {split($2,a,"+"); print a[1]; exit}' pubspec.yaml)
  tag="v$version"
fi
if [[ ! "$tag" =~ ^v([0-9]{1,6})\.([0-9]{1,2})\.([0-9]{1,2})$ ]]; then
  echo "::error::Expected vX.Y.Z with minor and patch between 0 and 99." >&2
  exit 1
fi
major=$((10#${BASH_REMATCH[1]}))
minor=$((10#${BASH_REMATCH[2]}))
patch=$((10#${BASH_REMATCH[3]}))
name="$major.$minor.$patch"
number=$((major * 10000 + minor * 100 + patch))
# Leave room for the ABI-specific version code offsets.
if ((number < 1 || number > 2099997000)); then
  echo "::error::Version $name is outside the Android build number range." >&2
  exit 1
fi

{
  echo "build_name=$name"
  echo "build_number=$number"
  echo "release_tag=${RELEASE_TAG:-}"
} >>"${GITHUB_OUTPUT:-/dev/stdout}"
echo "Version $name, build number $number" >&2
