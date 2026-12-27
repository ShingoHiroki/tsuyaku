#!/bin/bash
# Haas-ja-v1.5 の Core ML 版（int8）のモデルを models/haas/ に取得する（約666MB）。
# 取得したファイルは SHA-256 と照らし合わせ、通ったものだけを置く。取得済みのファイルが合わなければ、消して取り直す。
# 話者を登録するためのモデル（speaker.mlpackage）は使わないため、取得しない。
# 使い方（リポジトリのルートで）：bash app/fetch-haas-model.sh
set -euo pipefail
cd "$(dirname "$0")/.."

# 配布元が差し替えても同じ中身を取るよう、Hugging Face のコミットで固定する
COMMIT="d94a9ea278fe0b23d2e4fcc3c4d5e11d547ee061"
BASE="https://huggingface.co/third-intelligence/Haas-ja-v1.5-CoreML/resolve/${COMMIT}/Haas-ja-v1.5-int8"
DEST="models/haas/Haas-ja-v1.5-int8"
FILES=(
    "config.json 22737bb36eca13f11ef4b123a3c15fe663ce24e397ae503cb0600ccbc7044013"
    "decoder.bin 204b6001f3b2e7b7bd0e1092f74b2ce65eac72ba6fb7016ea93a9c59aa74a02a"
    "encoder.mlpackage/Manifest.json 1c975d88700f7a8e5c8da44ff991174a18965684f75346c3c2a593cc8b8aa7b6"
    "encoder.mlpackage/Data/com.apple.CoreML/model.mlmodel 05536687edd6169dc6dc263e6e1ec9db129a6dc62a6e07a5e4c35a4f29c00c52"
    "encoder.mlpackage/Data/com.apple.CoreML/weights/weight.bin b45ac06e13e2e069ece599b3d7843116289e23652cb005340ef5b84886963420"
    "mel_filterbank.f32 eb5cf9eb93b8038062ebc849b14ec85098abe1c915bc22262be8ad336bcf563a"
    "mel_window.f32 6a66c2c694505b41b8987c4885a618e1a32612b43a4935a208a3c9c956b22d02"
    "tokenizer.json 84b89b105a1fad5df41331da14326f3edb80ecb9970a9bda5f1892b5c278a832"
    "vocab.json 156c91933e9297a962ace483cf6a82af744e973c68ed6087b9b283ea0ed5c0d0"
)

matches() {
    echo "$2  $1" | shasum -a 256 -c - >/dev/null 2>&1
}

for entry in "${FILES[@]}"; do
    name="${entry%% *}"
    sha="${entry##* }"
    mkdir -p "$(dirname "$DEST/$name")"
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
        # HaasCoreML は encoder.mlpackage の更新日時で、変換済みのキャッシュを使い回すか決める。
        # 中のファイルを替えてもフォルダーの日時は変わらないため、更新して変換し直させる
        case "$name" in encoder.mlpackage/*) touch "$DEST/encoder.mlpackage" ;; esac
    fi
    echo "OK: $name"
done
echo "作成: $(pwd)/$DEST"
