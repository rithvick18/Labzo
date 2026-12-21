#!/usr/bin/env bash
# Run at the repository root with the existing production key configured.
set -euo pipefail
tag=$(python3 tool/check_release.py "$@")
: "${PH_BUILD_TOOLS:?Set PH_BUILD_TOOLS to the Android SDK build-tools directory}"
unset PH_UNSIGNED_VALIDATION
output="local-release/$tag"
if [[ -e "$output" ]]; then
  echo "Output already exists: $output" >&2
  exit 1
fi
mkdir -p local-release
stage=$(mktemp -d "local-release/.${tag}.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
for edition in classroom research; do
  export PH_APPLICATION_ID=io.github.rithvick18.ph_analyzer
  research=false
  if [[ "$edition" == research ]]; then
    PH_APPLICATION_ID+=.research
    research=true
  fi
  flutter build apk --release --no-pub --dart-define="PH_GEMINI_RESEARCH=$research"
  apk="$stage/Labzo-$tag-$edition.apk"
  cp build/app/outputs/flutter-apk/app-release.apk "$apk"
  python3 tool/check_release.py --apk "$apk" --edition "$edition" --build-tools "$PH_BUILD_TOOLS"
done
(cd "$stage" && shasum -a 256 ./*.apk > SHA256SUMS && shasum -a 256 -c SHA256SUMS)
mv "$stage" "$output"
