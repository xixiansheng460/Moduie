#!/usr/bin/env bash
# 在 macOS + Xcode 环境下编译 YSYIconCard.dylib
set -euo pipefail

NAME="YSYIconCard"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUT="$ROOT/out"
MIN_IOS="${MIN_IOS:-15.0}"
ARCHS="${ARCHS:-arm64}"

SDK_PATH="$(xcrun --sdk iphoneos --show-sdk-path)"
mkdir -p "$OUT"
rm -f "$OUT/$NAME.dylib"

SRC_FILES=()
while IFS= read -r -d '' file; do
  SRC_FILES+=("$file")
done < <(find "$ROOT/Sources" -maxdepth 1 -name '*.m' -print0)

ARCH_FLAGS=()
for arch in $ARCHS; do
  ARCH_FLAGS+=(-arch "$arch")
done

echo "SDK: $SDK_PATH"
echo "Sources: ${SRC_FILES[*]}"

xcrun --sdk iphoneos clang "${ARCH_FLAGS[@]}" \
  -dynamiclib \
  -fobjc-arc \
  -O2 \
  -Wall \
  -Wno-unused-parameter \
  -isysroot "$SDK_PATH" \
  -miphoneos-version-min="$MIN_IOS" \
  -install_name "@rpath/$NAME.dylib" \
  -current_version 1.0.0 \
  -compatibility_version 1.0.0 \
  -framework Foundation \
  -framework UIKit \
  -framework QuartzCore \
  -framework CoreGraphics \
  -I "$ROOT/Sources" \
  -o "$OUT/$NAME.dylib" \
  "${SRC_FILES[@]}"

lipo -info "$OUT/$NAME.dylib"

if command -v ldid >/dev/null 2>&1; then
  ldid -S "$OUT/$NAME.dylib"
  echo "signed: ldid"
else
  codesign --force --sign - --timestamp=none "$OUT/$NAME.dylib"
  echo "signed: codesign (ad-hoc)"
fi

cp "$ROOT/docs/使用说明.txt" "$OUT/使用说明.txt"
( cd "$OUT" && zip -9 -q "$NAME.zip" "$NAME.dylib" "使用说明.txt" )

SHASUM="$(shasum -a 256 "$OUT/$NAME.dylib" | awk '{print $1}')"
printf '%s  %s\n' "$SHASUM" "$NAME.dylib" > "$OUT/SHA256SUMS.txt"

echo "built: $OUT/$NAME.dylib"
echo "sha256: $SHASUM"
