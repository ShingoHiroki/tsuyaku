#!/bin/bash
# sherpa-onnx（ReazonSpeech を動かす音声認識のライブラリ）の Mac 用の静的ライブラリとヘッダーを vendor/sherpa-onnx/ に取得する。
# 取得したファイルは、公開されている SHA-256 と照らし合わせ、違えば止める。
# 使い方（リポジトリのルートで）：bash app/fetch-sherpa-onnx.sh（app/build-app.sh も、ライブラリがなければ自動で実行する）
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="v2.0.3"
ARCHIVE="sherpa-onnx-${VERSION}-osx-arm64-static-no-tts-lib"
ARCHIVE_SHA256="02d0059b66a8fcd20d711962943b37b59b499536077e6c3a42bb64c3d750455f"
HEADER_SHA256="1f738de63a206328253ff471edda96b011fa1bd6f2a028f82967a7761abc2edd"
DEST="vendor/sherpa-onnx"

# 版を上げたときに古いライブラリを使い続けないよう、取得した版を VERSION に書いて比べる
if [ -f "$DEST/VERSION" ] && [ "$(cat "$DEST/VERSION")" = "$VERSION" ] \
    && [ -f "$DEST/lib/libsherpa-onnx-c-api.a" ] && [ -f "$DEST/include/c-api.h" ]; then
    echo "取得済み: $DEST（${VERSION}）"
    exit 0
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

echo "sherpa-onnx ${VERSION} を取得中（約21MB）"
curl -fsSL -o "$WORK/lib.tar.bz2" \
    "https://github.com/k2-fsa/sherpa-onnx/releases/download/${VERSION}/${ARCHIVE}.tar.bz2"
curl -fsSL -o "$WORK/c-api.h" \
    "https://raw.githubusercontent.com/k2-fsa/sherpa-onnx/${VERSION}/sherpa-onnx/c-api/c-api.h"

echo "${ARCHIVE_SHA256}  $WORK/lib.tar.bz2" | shasum -a 256 -c -
echo "${HEADER_SHA256}  $WORK/c-api.h" | shasum -a 256 -c -

tar -xjf "$WORK/lib.tar.bz2" -C "$WORK"
rm -rf "$DEST"
mkdir -p "$DEST/include"
mv "$WORK/$ARCHIVE/lib" "$DEST/lib"
mv "$WORK/c-api.h" "$DEST/include/c-api.h"
echo "$VERSION" > "$DEST/VERSION"
echo "作成: $(pwd)/$DEST"
