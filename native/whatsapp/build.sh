#!/usr/bin/env bash
# Compiles this package to android/app/libs/whatsapp.aar (not committed).
# Run it once after cloning and after any change here or in go.mod.
# Needs Go, a JDK and the Android NDK. Extra arguments limit the processors,
# e.g. native/whatsapp/build.sh android/arm64
set -euo pipefail
cd "$(dirname "$0")"
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Android/Sdk}"
if [[ -z "${ANDROID_NDK_HOME:-}" ]]; then
  ANDROID_NDK_HOME=$(ls -d "$ANDROID_HOME"/ndk/* | sort -V | tail -1)
  export ANDROID_NDK_HOME
fi
export PATH="${JAVA_HOME:+$JAVA_HOME/bin:}$PATH" # gomobile runs `javac`
bin=$PWD/../../build/gomobile
mkdir -p "$bin" ../../android/app/libs
GOBIN=$(cd "$bin" && pwd)
export GOBIN PATH="$GOBIN:$PATH"
# The versions pinned in go.mod.
go install golang.org/x/mobile/cmd/gomobile golang.org/x/mobile/cmd/gobind
targets=${*:-android/arm64 android/arm android/amd64}
gomobile bind -target="${targets// /,}" -androidapi 24 \
  -javapkg com.gestionsalon -trimpath -ldflags="-s -w" \
  -o ../../android/app/libs/whatsapp.aar .
ls -lh ../../android/app/libs/whatsapp.aar
