#!/usr/bin/env bash
# "Başlarken" ekranının sesini yerine koyar. Ses paketin içinde kilitli durur (ses dosyaları herkese açık paylaşılmaz);
# kilit kodu sorulur. Kullanım:  sudo bash /opt/veliakademisi/uygulama/baslarken.sh
set -euo pipefail
BURASI="$(cd "$(dirname "$0")" && pwd)"
HEDEF="${SES_KLASORU:-/opt/veliakademisi/ses}"
BEKLENEN="0b132157ea679123916a393f0165c5e369cfa04038352aaeafdce7b802b3a16f"
[ -d "$HEDEF" ] || { echo "  HATA   ses klasörü yok: $HEDEF"; exit 1; }
[ -w "$HEDEF" ] || { echo "  HATA   yönetici olarak çalışmalı: başına sudo yazın."; exit 1; }
read -r -p "Kod: " KOD
g="$(mktemp -d)"; trap 'rm -rf "$g"' EXIT
openssl enc -d -aes-256-cbc -pbkdf2 -iter 600000 -in "$BURASI/baslarken-sesi.enc" -out "$g/s.mp3" -pass stdin <<< "$KOD" 2>/dev/null || true
if [ "$(sha256sum "$g/s.mp3" 2>/dev/null | cut -d' ' -f1)" != "$BEKLENEN" ]; then
  echo "  HATA   kod yanlış; hiçbir şey değişmedi. Komutu yeniden çalıştırın."; exit 1
fi
install -m 644 "$g/s.mp3" "$HEDEF/baslarken.mp3"
echo "  TAMAM  ses yerine kondu"
