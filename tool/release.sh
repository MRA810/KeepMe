#!/usr/bin/env bash
# Checks the app and builds the signed release files into dist/.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ ! -f android/key.properties ]]; then
  echo 'android/key.properties is missing, so the release cannot be signed.' >&2
  exit 1
fi
version=$(sed -n 's/^version: \(.*\)+.*/\1/p' pubspec.yaml)
flutter analyze
flutter test
flutter build appbundle --release
flutter build apk --release
mkdir -p dist
rm -f dist/*
cp build/app/outputs/bundle/release/app-release.aab "dist/keepme-$version.aab"
cp build/app/outputs/flutter-apk/app-release.apk "dist/keepme-$version.apk"
# The smaller file for nearly every current phone.
flutter build apk --release --split-per-abi --target-platform android-arm64
cp build/app/outputs/flutter-apk/app-arm64-v8a-release.apk \
  "dist/keepme-$version-arm64.apk"
(cd dist && sha256sum keepme-* > SHA256SUMS)
ls -lh dist
