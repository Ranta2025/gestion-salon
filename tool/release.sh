#!/usr/bin/env bash
# Publishes a GitHub release that the updater in Ajustes can install.
#   1. Bump `version:` in pubspec.yaml (e.g. 1.3.0+5001; the +N code must grow).
#   2. Commit it and push: the release tags that exact commit.
#   3. tool/release.sh "Qué cambió en esta versión"
# Needs android/key.properties, JAVA_HOME, Go, the NDK and `gh` logged in.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="${JAVA_HOME:+$JAVA_HOME/bin:}$PATH" # apksigner runs `java`
repo=Ranta2025/gestion-salon
# Certificate of every published APK: phones reject updates signed by another.
cert=4eadd4b6ebc79a5f50e38ac49c1554399d4e64459357966f39664e42c4351b22
notes=${1:?Usage: tool/release.sh "release notes"}
fail() { echo "$1" >&2; exit 1; }

[[ -f android/key.properties ]] || fail "android/key.properties is missing."
[[ -z "$(git status --porcelain)" ]] || fail "There are uncommitted changes."
commit=$(git rev-parse HEAD)
version=$(sed -n 's/^version: *//p' pubspec.yaml)
[[ "$version" =~ ^([0-9.]+)\+([0-9]+)$ ]] || fail "Bad version '$version'."
name=${BASH_REMATCH[1]}
code=${BASH_REMATCH[2]}
# 1.0.0 and 1.1.0 were split by processor, which adds up to 4000 to the code.
(( code >= 5000 )) || fail "versionCode must be 5000 or more."
# A draft is what a run that was cut short leaves behind: it is reused.
draft=$(gh release view "v$name" --repo "$repo" --json isDraft --jq .isDraft \
  2>/dev/null || true)
[[ "$draft" != false ]] ||
  fail "Release v$name already exists; bump the version first."
gh api "repos/$repo/commits/$commit" --silent 2>/dev/null ||
  fail "Commit $commit is not on GitHub yet: push first."
prev_url=$(gh api "repos/$repo/releases/latest" \
  --jq '.assets[]? | select(.name=="update.json") | .browser_download_url')
if [[ -n "$prev_url" ]]; then
  prev_code=$(curl -fsSL "$prev_url" |
    python3 -c 'import json,sys; print(json.load(sys.stdin)["versionCode"])')
  (( code > prev_code )) ||
    fail "versionCode $code must be greater than the published $prev_code."
fi

flutter analyze --no-fatal-infos
flutter test
# Always from source: the compiled library is not part of the commit.
(cd native/whatsapp && go vet . && go test .)
native/whatsapp/build.sh android/arm64 android/arm

flutter build apk --release --target-platform android-arm,android-arm64 \
  --android-project-arg armOnly=true
apk=build/app/outputs/flutter-apk/app-release.apk
if unzip -l "$apk" | grep -q ' lib/x86'; then
  fail "The APK contains libraries for emulators."
fi
signer=$(ls -d "${ANDROID_HOME:-$HOME/Android/Sdk}"/build-tools/*/apksigner | tail -1)
"$signer" verify --print-certs "$apk" | grep -q "SHA-256 digest: $cert" ||
  fail "The APK is not signed with the key of the published versions."

mkdir -p build/release
cp "$apk" build/release/gestion-salon.apk
sha=$(sha256sum build/release/gestion-salon.apk | cut -d' ' -f1)
NAME=$name CODE=$code SHA=$sha NOTES=$notes REPO=$repo python3 - \
  > build/release/update.json <<'PY'
import json, os
env = os.environ
print(json.dumps({
    "versionName": env["NAME"],
    "versionCode": int(env["CODE"]),
    "apkUrl": f"https://github.com/{env['REPO']}/releases/download/v{env['NAME']}/gestion-salon.apk",
    "sha256": env["SHA"],
    "notes": env["NOTES"],
}, ensure_ascii=False, indent=2))
PY

# A draft is never "latest": the app keeps seeing the previous version until
# both files are online. If an upload fails, run this script again.
if [[ -z "$draft" ]]; then
  gh release create "v$name" --repo "$repo" --target "$commit" --draft \
    --title "Gestión Salón $name" --notes "$notes"
else
  gh release edit "v$name" --repo "$repo" --target "$commit" --notes "$notes"
fi
gh release upload "v$name" build/release/gestion-salon.apk --repo "$repo" --clobber
gh release upload "v$name" build/release/update.json --repo "$repo" --clobber
gh release edit "v$name" --repo "$repo" --draft=false --latest
echo "Published v$name ($code) sha256=$sha"
