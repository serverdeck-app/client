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
if [[ -e "$target" || -e output/desktop ]]; then
  echo "Build from a clean checkout" >&2; exit 1
fi
template="$(mktemp -d)"
flutter create --no-pub --platforms="$target" --org ru.serverdeck \
  --project-name serverdeck "$template/serverdeck"
cp -R "$template/serverdeck/$target" .
if [[ $target == macos ]]; then
  python3 native/unix/runner.py macos
  /usr/libexec/PlistBuddy -c 'Delete :com.apple.security.app-sandbox' macos/Runner/Release.entitlements
  sed -i '' 's/PRODUCT_NAME = serverdeck/PRODUCT_NAME = ServerDeck/' macos/Runner/Configs/AppInfo.xcconfig
  for size in 16 32 64 128 256 512 1024; do
    sips -z "$size" "$size" assets/brand/logos/app-icon-dark.png \
      --out "macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_$size.png"
  done
else
  python3 native/unix/runner.py linux
  sed -i 's/"serverdeck"/"ServerDeck"/g' linux/runner/my_application.cc
fi
cc native/crypto/unix_lease.c native/crypto/unix_lease_test.c -o "$template/lease-test"
(cd "$template" && ./lease-test)
flags=(-std=c++17 -O2 -pthread -Inative/include)
if [[ $target == macos ]]; then
  flags+=(-arch arm64 -arch x86_64)
else
  flags+=(-ldl)
fi
c++ native/unix/mcp.cc native/unix/version.cc "${flags[@]}" -o "$template/serverdeck-mcp"
c++ native/tests/mcp_idle_bridge_test.cpp native/unix/version.cc "${flags[@]}" -o "$template/idle-test"
"$template/idle-test"
c++ native/unix/vault_flight_test.cc "${flags[@]}" -o "$template/vault-test"
"$template/vault-test"
c++ native/unix/files_test.cc "${flags[@]}" -o "$template/files-test"
"$template/files-test"
if [[ $target == macos ]]; then
  # Test the Foundation bridge on the build host with synthetic selections.
  clang++ -std=c++17 -fobjc-arc -c native/unix/files_bridge.mm -o "$template/files-bridge.o"
  swiftc -parse-as-library -import-objc-header native/unix/files_bridge.h \
    native/unix/files_test.swift "$template/files-bridge.o" -lc++ -o "$template/files-bridge-test"
  "$template/files-bridge-test"
fi
flutter pub get --enforce-lockfile
version=$(awk '/^version:/ {sub(/\r$/, "", $2); print $2}' pubspec.yaml)
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || exit 1
flutter build "$target" --release --no-pub -t lib/desktop.dart \
  --dart-define="DESKTOP_VERSION=$version"
cmake -S native/crypto -B build/desktop-native -DCMAKE_BUILD_TYPE=Release "${cmake_opts[@]}"
cmake --build build/desktop-native --target serverdeck_crypto --parallel 3
out="$PWD/output/desktop"
mkdir -p "$out"
install_helpers() {
  install -m 755 "$template/serverdeck-mcp" native/unix/update.py "$1/"
  cp release/update-policy-pq.json "$1/"
  cp third_party/mldsa-native/LICENSE "$1/mldsa-native-LICENSE.txt"
  echo "$version" > "$1/version"
}
python3 -m unittest discover -s native/unix -p 'test_*.py'
if [[ $target == macos ]]; then
  app=build/macos/Build/Products/Release/ServerDeck.app
  libs="$app/Contents/Frameworks"
  cp build/desktop-native/libserverdeck_crypto.dylib "$libs/"
  for file in "$app/Contents/MacOS/ServerDeck" "$libs/libisar.dylib" "$libs/libserverdeck_crypto.dylib" "$libs/App.framework/App" "$libs/FlutterMacOS.framework/FlutterMacOS"; do
    lipo "$file" -verify_arch arm64 x86_64
  done
  helpers="$app/Contents/Resources/serverdeck"
  mkdir -p "$helpers"
  install_helpers "$helpers"
  lipo "$helpers/serverdeck-mcp" -verify_arch arm64 x86_64
  codesign --force --sign - "$helpers/serverdeck-mcp"
  codesign --force --deep --sign - "$app"
  codesign --verify --deep --strict "$app"
  ditto -c -k --keepParent "$app" "$out/ServerDeck-$version-macOS-universal.zip"
else
  bundle=build/linux/x64/release/bundle
  cp build/desktop-native/libserverdeck_crypto.so "$bundle/lib/"
  install_helpers "$bundle"
  test -x "$bundle/serverdeck"
  # Never ship a search path into a build host's temporary dependency tree.
  for lib in "$bundle/lib/libisar_community_flutter_libs_plugin.so" "$bundle/lib/libserverdeck_crypto.so"; do
    patchelf --set-rpath '$ORIGIN' "$lib"
    test "$(patchelf --print-rpath "$lib")" = '$ORIGIN'
  done
  for file in "$bundle/serverdeck" "$bundle/serverdeck-mcp" "$bundle"/lib/*.so "$bundle/lib/libisar.so"; do
    dependencies=$(ldd "$file")
    if grep -q 'not found' <<< "$dependencies"; then echo "$dependencies"; exit 1; fi
  done
  mv "$bundle" "$template/ServerDeck"
  tar -C "$template" -czf "$out/ServerDeck-$version-Ubuntu-24.04-x64.tar.gz" ServerDeck
fi
cd "$out"
shasum -a 256 ServerDeck-* > SHA256SUMS
shasum -a 256 -c SHA256SUMS
