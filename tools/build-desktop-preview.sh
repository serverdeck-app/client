#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
case "$(uname -s)" in
  Darwin)
    target=macos
    export MACOSX_DEPLOYMENT_TARGET=12.0
    cmake_opts=("-DCMAKE_OSX_ARCHITECTURES=arm64;x86_64")
    export FLUTTER_SWIFT_PACKAGE_MANAGER=false
    ;;
  Linux) target=linux; cmake_opts=(-DCMAKE_C_COMPILER=clang) ;;
  *) echo "Use a macOS or Ubuntu build host" >&2; exit 1 ;;
esac
# Generate the stock runner with the pinned SDK, outside the source tree.
if [[ -e "$target" || -e output/preview ]]; then
  echo "Build from a clean checkout" >&2; exit 1
fi
template="$(mktemp -d)"
flutter create --no-pub --platforms="$target" --org ru.serverdeck.preview \
  --project-name serverdeck "$template/serverdeck"
cp -R "$template/serverdeck/$target" .
if [[ $target == macos ]]; then
  cat native/preview_close.swift native/preview_close_test.swift > "$template/close_test.swift"
  swift "$template/close_test.swift"
  window=macos/Runner/MainFlutterWindow.swift
  sed -i '' 's/super.awakeFromNib()/super.awakeFromNib(); self.delegate = self/' "$window"
  grep -q 'self.delegate = self' "$window"
  cat native/preview_close.swift >> "$window"
  cat >> "$window" <<'SWIFT'
extension MainFlutterWindow: NSWindowDelegate {
  func windowShouldClose(_ sender: NSWindow) -> Bool {
    previewShouldClose { NSApp.terminate(sender) }
  }
}
SWIFT
  # Local preview uses classic Keychain and a native file chooser without App Sandbox.
  /usr/libexec/PlistBuddy -c 'Delete :com.apple.security.app-sandbox' macos/Runner/Release.entitlements
  sed -i '' 's/PRODUCT_NAME = serverdeck/PRODUCT_NAME = ServerDeck/' macos/Runner/Configs/AppInfo.xcconfig
  for size in 16 32 64 128 256 512 1024; do
    sips -z "$size" "$size" assets/brand/logos/app-icon-dark.png \
      --out "macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_$size.png"
  done
else
  sed -i 's/"serverdeck"/"ServerDeck"/g' linux/runner/my_application.cc
fi
cc native/crypto/preview_lease.c native/crypto/preview_lease_test.c -o "$template/lease-test"
(cd "$template" && ./lease-test)
flutter pub get --enforce-lockfile
version=$(awk '/^version:/ {print $2}' pubspec.yaml)
flutter build "$target" --release --no-pub -t lib/preview.dart \
  --dart-define="PREVIEW_VERSION=$version-preview"
cmake -S native/crypto -B build/preview-native -DCMAKE_BUILD_TYPE=Release "${cmake_opts[@]}"
cmake --build build/preview-native --target serverdeck_crypto --parallel 3
out="$PWD/output/preview"
mkdir -p "$out"
if [[ $target == macos ]]; then
  app=build/macos/Build/Products/Release/ServerDeck.app
  libs="$app/Contents/Frameworks"
  cp build/preview-native/libserverdeck_crypto.dylib "$libs/"
  for file in "$app/Contents/MacOS/ServerDeck" "$libs/libisar.dylib" "$libs/libserverdeck_crypto.dylib" "$libs/App.framework/App" "$libs/FlutterMacOS.framework/FlutterMacOS"; do
    lipo "$file" -verify_arch arm64 x86_64
  done
  codesign --force --deep --sign - "$app"
  codesign --verify --deep --strict "$app"
  ditto -c -k --keepParent "$app" "$out/ServerDeck-$version-macOS-universal.zip"
else
  bundle=build/linux/x64/release/bundle
  cp build/preview-native/libserverdeck_crypto.so "$bundle/lib/"
  test -x "$bundle/serverdeck"
  for file in "$bundle/serverdeck" "$bundle"/lib/*.so "$bundle/lib/libisar.so"; do
    dependencies=$(ldd "$file")
    if grep -q 'not found' <<< "$dependencies"; then echo "$dependencies"; exit 1; fi
  done
  mv "$bundle" "$template/ServerDeck"
  tar -C "$template" -czf "$out/ServerDeck-$version-Ubuntu-24.04-x64.tar.gz" ServerDeck
fi
cd "$out"
shasum -a 256 ServerDeck-* > SHA256SUMS
shasum -a 256 -c SHA256SUMS
