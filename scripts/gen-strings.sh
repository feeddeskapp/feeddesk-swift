#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEFAULT_SOURCE="$ROOT/../shared/i18n"
[ -d "$DEFAULT_SOURCE" ] || DEFAULT_SOURCE="$ROOT/i18n"
SOURCE_DIR="${1:-$DEFAULT_SOURCE}"
DEST_DIR="$ROOT/Sources/FeedDesk/Resources/i18n"

if [ ! -d "$SOURCE_DIR" ]; then
  echo "i18n kaynak klasörü bulunamadı: $SOURCE_DIR" >&2
  exit 1
fi

if [ ! -f "$SOURCE_DIR/tr.json" ]; then
  echo "Kaynak dil dosyası eksik: $SOURCE_DIR/tr.json" >&2
  exit 1
fi

mkdir -p "$DEST_DIR"
find "$DEST_DIR" -maxdepth 1 -name '*.json' -delete

count=0
for file in "$SOURCE_DIR"/*.json; do
  code="$(basename "$file" .json)"
  if ! plutil -convert xml1 -o /dev/null "$file" >/dev/null 2>&1; then
    echo "Geçersiz JSON: $file" >&2
    exit 1
  fi
  cp "$file" "$DEST_DIR/$code.json"
  count=$((count + 1))
done

echo "$count dil dosyası kopyalandı → $DEST_DIR"
