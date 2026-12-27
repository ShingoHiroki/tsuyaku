#!/bin/bash
# ReazonSpeech の日英版（sherpa-onnx 用に変換したもの）のモデルを models/reazonspeech/ に取得する（約81MB。自動テストで使う見本の音声3つを含む）。
# 取得したファイルは SHA-256 と照らし合わせ、通ったものだけを置く。取得済みのファイルが合わなければ、消して取り直す。
# 使い方（リポジトリのルートで）：bash app/fetch-reazonspeech-model.sh
set -euo pipefail
cd "$(dirname "$0")/.."

# 配布元が差し替えても同じ中身を取るよう、Hugging Face のコミットで固定する
COMMIT="12b44671ff48b9aed622551d64e02fea9a2cf870"
BASE="https://huggingface.co/csukuangfj/reazonspeech-k2-v2-ja-en/resolve/${COMMIT}"
DEST="models/reazonspeech/sherpa-onnx-zipformer-ja-en-reazonspeech-2025-01-17"
# ファイル名と SHA-256。tokens.txt は Hugging Face が SHA-256 を出していないため、git の blob の ID
#（57f652979f6cb607837a712f7c28267a1cb3a100）が一致する中身から計算した値を書く
FILES=(
    "encoder-epoch-35-avg-1.int8.onnx ead1579e118b821a767242a8eb9272634b0e63ba16f8dfc4d126732406eae268"
    "decoder-epoch-35-avg-1.onnx 90b60985672df5023e187e9d25aa2dc93abc4286bfacf71a35a78a6b76d88df5"
    "joiner-epoch-35-avg-1.int8.onnx c7f4ba40a8ae307a6c30b5c06e2570add04466bcb45bab62699f0ec5d00ed495"
    "tokens.txt 144f8a4f639373a1bdf7eabb2437482ef64b0cc5db24ad27cce65f293e4faa24"
    "test_wavs/test_en_1.wav 02de9b0bea3d4cf7d0d92d2b2de023bbbaa1c952d27e1ab1483e04bb10494ae4"
    "test_wavs/test_ja_2.wav 28b44bf1d69e7b07ccfeb792543a2e72d0a70e27f80977b005ba033c4e9d227b"
    "test_wavs/test_ja_en.wav 177d6b91fb387d46aff455ec86fb972597740cc066377c3b2aaa0d41c5bfa976"
)

matches() {
    echo "$2  $1" | shasum -a 256 -c - >/dev/null 2>&1
}

mkdir -p "$DEST/test_wavs"
for entry in "${FILES[@]}"; do
    name="${entry%% *}"
    sha="${entry##* }"
    if [ -f "$DEST/$name" ] && ! matches "$DEST/$name" "$sha"; then
        echo "中身が合わないため取り直す: $name"
        rm -f "$DEST/$name"
    fi
    if [ ! -f "$DEST/$name" ]; then
        echo "取得中: $name"
        curl -fsSL -o "$DEST/$name.part" "$BASE/$name"
        if ! matches "$DEST/$name.part" "$sha"; then
            rm -f "$DEST/$name.part"
            echo "SHA-256 が合わない: $name" >&2
            exit 1
        fi
        mv "$DEST/$name.part" "$DEST/$name"
    fi
    echo "OK: $name"
done
echo "作成: $(pwd)/$DEST"
