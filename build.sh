#!/usr/bin/env bash
# 在 macOS + Xcode 环境下编译有兽焉系列模块：
#   1) YSYIconCard.dylib  —— 图标卡片美化
#   2) YSYGridMenu.dylib  —— 有兽焉网格模块（悬浮球 + App 宫格）
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUT="$ROOT/out"
MIN_IOS="${MIN_IOS:-15.0}"
ARCHS="${ARCHS:-arm64}"

SDK_PATH="$(xcrun --sdk iphoneos --show-sdk-path)"
mkdir -p "$OUT"
rm -f "$OUT"/*.dylib "$OUT"/*.zip

ARCH_FLAGS=()
for arch in $ARCHS; do
  ARCH_FLAGS+=(-arch "$arch")
done

sign_dylib() {
  local target="$1"
  if command -v ldid >/dev/null 2>&1; then
    ldid -S "$target"
    echo "signed: ldid ($(basename "$target"))"
  else
    codesign --force --sign - --timestamp=none "$target"
    echo "signed: codesign (ad-hoc) ($(basename "$target"))"
  fi
}

echo "SDK: $SDK_PATH"

# ---------------------------------------------------------------------------
# 1. YSYIconCard
# ---------------------------------------------------------------------------
NAME="YSYIconCard"
SRC_FILES=()
while IFS= read -r -d '' file; do
  SRC_FILES+=("$file")
done < <(find "$ROOT/Sources" -maxdepth 1 -name '*.m' -print0)

echo "== $NAME =="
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

sign_dylib "$OUT/$NAME.dylib"
cp "$ROOT/docs/使用说明.txt" "$OUT/使用说明.txt"
( cd "$OUT" && zip -9 -q "$NAME.zip" "$NAME.dylib" "使用说明.txt" )

# ---------------------------------------------------------------------------
# 2. YSYGridMenu（有兽焉网格模块，内嵌角色素材）
# ---------------------------------------------------------------------------
GVERSION="0.0.6"
GNAME="YSYGridMenu_${GVERSION}"
GSRC_FILES=()
while IFS= read -r -d '' file; do
  GSRC_FILES+=("$file")
done < <(find "$ROOT/GridMenu/Sources" -maxdepth 1 -name '*.m' -print0)

echo "== $GNAME =="
python3 "$ROOT/GridMenu/pack_assets.py" "$ROOT/GridMenu/assets" "$OUT/ysy_assets.bin"
echo "Sources: ${GSRC_FILES[*]}"

xcrun --sdk iphoneos clang "${ARCH_FLAGS[@]}" \
  -dynamiclib \
  -fobjc-arc \
  -O2 \
  -Wall \
  -Wno-unused-parameter \
  -isysroot "$SDK_PATH" \
  -miphoneos-version-min="$MIN_IOS" \
  -install_name "@rpath/$GNAME.dylib" \
  -current_version "$GVERSION" \
  -compatibility_version 1.0.0 \
  -framework Foundation \
  -framework UIKit \
  -framework QuartzCore \
  -framework CoreGraphics \
  -framework AVFoundation \
  -framework ImageIO \
  -framework UniformTypeIdentifiers \
  -I "$ROOT/GridMenu/Sources" \
  -Wl,-sectcreate,__DATA,__ysy_assets,"$OUT/ysy_assets.bin" \
  -o "$OUT/$GNAME.dylib" \
  "${GSRC_FILES[@]}"

sign_dylib "$OUT/$GNAME.dylib"
cp "$ROOT/docs/使用说明-网格模块.txt" "$OUT/使用说明-网格模块.txt"
( cd "$OUT" && zip -9 -q "$GNAME.zip" "$GNAME.dylib" "使用说明-网格模块.txt" )

# ---------------------------------------------------------------------------
# 校验信息
# ---------------------------------------------------------------------------
( cd "$OUT" && shasum -a 256 "$NAME.dylib" "$GNAME.dylib" > SHA256SUMS.txt )
cat "$OUT/SHA256SUMS.txt"
ls -lh "$OUT/$NAME.dylib" "$OUT/$GNAME.dylib"