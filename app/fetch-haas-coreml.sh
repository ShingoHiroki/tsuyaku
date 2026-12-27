#!/bin/bash
# HaasCoreML（Haas-ja を Mac で動かす公式の Swift パッケージ）を vendor/haas-coreml/ に取得する。
# パッケージがリポジトリの途中のフォルダーにあり、Package.swift から URL で指定できないため、手元に置いて参照する。
# 使い方（リポジトリのルートで）：bash app/fetch-haas-coreml.sh（app/build-app.sh も、なければ自動で実行する）
set -euo pipefail
cd "$(dirname "$0")/.."

# 中身が変わらないよう、コミットで固定する（git がコミットの ID で中身を照らし合わせる）
COMMIT="e8764a8b01a3db66b1260eb43b424c3a3536828a"
REPO="https://github.com/third-intelligence/Haas-ASR.git"
DEST="vendor/haas-coreml"
# Swift 6.3 で「式が複雑で型を判定できない」と止まる1行を、同じ計算のまま2つの式に分ける
PATCH="app/patches/haas-coreml.patch"
# コミットかパッチが変わったら取り直すよう、両方を合わせた値を VERSION に書いて比べる
VERSION="$COMMIT $(shasum -a 256 "$PATCH" | cut -d' ' -f1)"

if [ -f "$DEST/VERSION" ] && [ "$(cat "$DEST/VERSION")" = "$VERSION" ] && [ -f "$DEST/Package.swift" ]; then
    echo "取得済み: $DEST（${COMMIT:0:7}）"
    exit 0
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

echo "HaasCoreML ${COMMIT:0:7} を取得中"
git init -q "$WORK"
git -C "$WORK" fetch -q --depth 1 --filter=blob:none "$REPO" "$COMMIT"
git -C "$WORK" -c remote.origin.url="$REPO" -c remote.origin.promisor=true \
    checkout -q "$COMMIT" -- ondevice/coreml/swift LICENSE

patch -s -p1 -d "$WORK/ondevice/coreml/swift" < "$PATCH"

rm -rf "$DEST"
mkdir -p vendor
mv "$WORK/ondevice/coreml/swift" "$DEST"
mv "$WORK/LICENSE" "$DEST/LICENSE"
echo "$VERSION" > "$DEST/VERSION"
echo "作成: $(pwd)/$DEST"
