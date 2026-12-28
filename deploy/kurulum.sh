#!/usr/bin/env bash
# Veli Akademisi · sunucu kurulumu
#
# Her adım ayrı çalıştırılır ve çıktısı kontrol edilir (KURULUM.md):
#   sudo bash kurulum.sh hazirlik             1) gerekli paketler, .NET denetimi
#   sudo bash kurulum.sh uygulama [paket.zip] 2) kullanıcı, klasörler, ayar dosyası, servis, uygulama
#   sudo bash kurulum.sh nginx                3) nginx ayarı
#   sudo bash kurulum.sh https                4) HTTPS sertifikası (DNS kaydı açıldıktan sonra)
#   sudo bash kurulum.sh sesler <ses.zip>     5) ses dosyaları (yedi hikâye ve Başlarken)
#   sudo bash kurulum.sh yonetici             6) sistem yöneticisi hesabı (ad, kullanıcı adı, şifre sorulur)
#   sudo bash kurulum.sh yedek                7) günlük otomatik yedek
#   sudo bash kurulum.sh guvenlik-duvari      8) güvenlik duvarı (yalnızca SSH, HTTP, HTTPS açık)
#   sudo bash kurulum.sh durum                   her zaman: servis, site ve son günlük satırları
#   sudo bash kurulum.sh ses-guncelle <yeni.zip>            yalnızca değişen ses dosyalarını yerine koyar (eskiler yedeklenir)
#   sudo bash kurulum.sh kayitlari-sil                      BÜTÜN velileri, ilerlemeleri ve cevapları siler (önce yedek alır, onay ister)
#   sudo bash kurulum.sh okul-ekle "Okulun adı"             okul ekler (yönetim ekranı yerine komutla)
#   sudo bash kurulum.sh veli-ekle "Ad" "Sınıf" <okul no>   deneme velisi (yönetim ekranı yerine komutla)
#
# Bir adım hata verirse durur ve neyin tutmadığını yazar; sonraki adıma geçilmez.
set -euo pipefail

ALAN="veliakademisi.bep-uda-projeler.com"
KOK="/opt/veliakademisi"                 # uygulama ve sesler
VERI="/var/lib/veliakademisi"            # veritabanı ve oturum anahtarları (servis yalnızca buraya yazar)
AYAR="/etc/veliakademisi"                # ayarlar.env (site adresi, klasörler, şifre özeti)
YEDEKLER="/var/backups/veliakademisi"
KULLANICI="veliakademisi"
SERVIS="veliakademisi"
BURASI="$(cd "$(dirname "$0")" && pwd)"  # bu betiğin klasörü (kurulum.zip'ten çıkan dosyalar)

baslik() { printf '\n=== %s ===\n' "$1"; }
tamam()  { printf '  TAMAM  %s\n' "$1"; }
dur()    { printf '\n  HATA   %s\n  Kurulum bu adımda durdu. Çıktıyı olduğu gibi gönderin.\n' "$1" >&2
           [ -n "${GITHUB_ACTIONS:-}" ] && echo "::error::kurulum.sh: $1"; exit 1; }

[ "$(id -u)" -eq 0 ] || dur "Bu betik yönetici (root) olarak çalışmalı: başına sudo yazın."

dotnet_yolu() {
  local y; y="$(command -v dotnet || true)"
  [ -n "$y" ] || dur ".NET bulunamadı (dotnet komutu yok)."
  readlink -f "$y"
}

# Uygulamanın kendi komutlarını (yonetici-ekle, okul-ekle, veli-ekle) servisin ayarlarıyla ve servisin kullanıcısıyla çalıştırır.
uygulama_komutu() {
  local d; d="$(dotnet_yolu)"
  ( set -a; . "$AYAR/ayarlar.env"; set +a; export HOME="$VERI"
    cd "$KOK/uygulama" && sudo -E -u "$KULLANICI" -- "$d" "$KOK/uygulama/VeliAkademisi.dll" "$@" )
}

ayar_yaz() {  # ayar_yaz ANAHTAR DEĞER → ayarlar.env içinde satırı ekler ya da değiştirir (tek tırnakla)
  local f="$AYAR/ayarlar.env" t; t="$(mktemp)"
  grep -v "^$1=" "$f" > "$t" || true
  printf "%s='%s'\n" "$1" "$2" >> "$t"
  install -m 640 -o root -g "$KULLANICI" "$t" "$f"; rm -f "$t"
}

saglik() {  # site yerelde cevap veriyor mu ve cevabı gerçekten bu servis mi veriyor? (en çok 30 sn bekler)
  for _ in $(seq 1 30); do
    local pid; pid="$(systemctl show -p MainPID --value "$SERVIS")"
    if [ "$pid" != "0" ] && ss -ltnpH '( sport = :5080 )' | grep -q "pid=$pid," \
       && [ "$(curl -s http://127.0.0.1:5080/saglik || true)" = "Veli Akademisi çalışıyor." ]; then return 0; fi
    sleep 1
  done
  return 1
}

adim_hazirlik() {
  baslik "1) Hazırlık"
  apt-get update -q
  DEBIAN_FRONTEND=noninteractive apt-get install -y -q unzip sqlite3 curl nginx certbot python3-certbot-nginx openssl
  tamam "paketler kurulu: unzip, sqlite3, curl, nginx, certbot, openssl"
  local d; d="$(dotnet_yolu)"
  tamam ".NET yolu: $d"
  "$d" --list-runtimes | grep -q '^Microsoft.AspNetCore.App 10\.' || dur "ASP.NET Core 10 çalışma ortamı bulunamadı."
  "$d" --list-runtimes | grep '^Microsoft.AspNetCore.App 10\.' | sed 's/^/         /'
  tamam "ASP.NET Core 10 çalışma ortamı var"
  systemctl is-active --quiet nginx || systemctl enable --now nginx   # kapalıysa açılır ve açılışta başlar
  systemctl is-active --quiet nginx && tamam "nginx çalışıyor" || dur "nginx çalışmıyor (başlatılamadı)."
  # 80 numaralı kapıyı (HTTP) nginx'ten başka bir program tutuyorsa site ona gider; kurulum burada durur.
  local kapi; kapi="$(ss -ltnpH '( sport = :80 )' 2>/dev/null | grep -o '("[^"]*"' | tr -d '("' | sort -u | tr '\n' ' ')"
  [ "$(echo "$kapi" | tr -d ' ')" = "nginx" ] && tamam "80 numaralı kapıyı yalnızca nginx kullanıyor" \
    || dur "80 numaralı kapıyı kullanan programlar: '${kapi:-hiçbiri}' (yalnızca nginx olmalı)."
}

adim_uygulama() {
  baslik "2) Uygulama"
  id "$KULLANICI" >/dev/null 2>&1 || useradd --system --no-create-home --home-dir "$VERI" --shell /usr/sbin/nologin "$KULLANICI"
  tamam "servis kullanıcısı: $KULLANICI (oturum açamaz)"
  install -d -m 755 -o root -g root "$KOK" "$KOK/ses"
  install -d -m 750 -o "$KULLANICI" -g "$KULLANICI" "$VERI"
  install -d -m 750 -o root -g "$KULLANICI" "$AYAR"
  install -d -m 700 -o root -g root "$YEDEKLER"
  tamam "klasörler: $KOK, $VERI, $AYAR, $YEDEKLER"
  if [ ! -f "$AYAR/ayarlar.env" ]; then
    install -m 640 -o root -g "$KULLANICI" /dev/null "$AYAR/ayarlar.env"
    ayar_yaz ASPNETCORE_ENVIRONMENT "Production"
    ayar_yaz ASPNETCORE_URLS "http://127.0.0.1:5080"
    ayar_yaz Site__Adres "https://$ALAN"
    ayar_yaz VeriTabani__Yol "$VERI/veliakademisi.db"
    ayar_yaz Ses__Yol "$KOK/ses"
    tamam "ayar dosyası oluşturuldu: $AYAR/ayarlar.env"
  else
    tamam "ayar dosyası zaten var, dokunulmadı: $AYAR/ayarlar.env"
  fi
  sed "s|@DOTNET@|$(dotnet_yolu)|" "$BURASI/veliakademisi.service" > "/etc/systemd/system/$SERVIS.service"
  install -m 755 "$BURASI/guncelle.sh" /usr/local/sbin/veliakademisi-guncelle
  systemctl daemon-reload
  systemctl enable --quiet "$SERVIS"
  tamam "servis tanımlandı ve açılışta başlayacak: $SERVIS"
  /usr/local/sbin/veliakademisi-guncelle "${1:-}"
}

adim_nginx() {
  baslik "3) nginx"
  install -m 644 "$BURASI/nginx-veliakademisi-gunluk.conf" /etc/nginx/conf.d/veliakademisi-gunluk.conf
  install -m 644 "$BURASI/nginx-veliakademisi.conf" /etc/nginx/sites-available/veliakademisi
  ln -sf /etc/nginx/sites-available/veliakademisi /etc/nginx/sites-enabled/veliakademisi
  install -m 644 "$BURASI/logrotate-veliakademisi" /etc/logrotate.d/veliakademisi
  nginx -t 2>&1 | sed 's/^/         /'
  nginx -t >/dev/null 2>&1 || dur "nginx ayarında hata var."
  systemctl reload nginx
  tamam "nginx yeniden yüklendi"
  # "reload" beklemeden döner; nginx yeni ayarı birkaç saniye içinde yükler. En çok 10 sn denenir.
  # Yalnızca "200" yetmez: yeni ayar yüklenmeden önce nginx'in varsayılan sitesi de 200 döner. Sitenin kendi cevabı beklenir.
  local k=""
  for _ in $(seq 1 10); do
    k="$(curl -s -H "Host: $ALAN" http://127.0.0.1/saglik)"
    [ "$k" = "Veli Akademisi çalışıyor." ] && break; sleep 1
  done
  [ "$k" = "Veli Akademisi çalışıyor." ] && tamam "site açılıyor" || dur "site açılmadı (cevap: $(printf '%s' "$k" | head -c 120 | tr '\n' ' '); etkin siteler: $(ls /etc/nginx/sites-enabled | tr '\n' ' '); nginx.conf içerir: $(grep -E '^\s*include' /etc/nginx/nginx.conf | tr -s ' ' | tr '\n' ' '))."
}

adim_https() {
  baslik "4) HTTPS sertifikası"
  local ad ip
  ad="$(getent ahostsv4 "$ALAN" | awk 'NR==1{print $1}')"
  ip="$(hostname -I | tr ' ' '\n' | grep -E '^[0-9.]+$' | head -1)"
  echo "         $ALAN → ${ad:-(bulunamadı)}   sunucunun adresi: $ip"
  [ -n "$ad" ] || dur "DNS kaydı henüz görünmüyor. Turhost'ta A kaydını açtıktan sonra biraz bekleyip yeniden deneyin."
  [ "$ad" = "$ip" ] || echo "  UYARI  Adresler farklı görünüyor; sunucu bir ağ geçidinin arkasındaysa bu normal olabilir. Certbot denetleyecek."
  certbot --nginx -d "$ALAN" --redirect --agree-tos --register-unsafely-without-email --non-interactive
  tamam "sertifika alındı; HTTP istekleri HTTPS'e yönlendiriliyor"
  systemctl list-timers 2>/dev/null | grep -q certbot && tamam "sertifika kendiliğinden yenilenecek (certbot zamanlayıcısı)" \
    || echo "  UYARI  certbot yenileme zamanlayıcısı görünmüyor; durumu gönderin."
}

# Ses paketi: icerik/<hikâye>/ses/*.mp3, icerik/baslarken.mp3 ve her dosyanın özetini tutan sesler.sha256.
# Önce bütün paket özetlerle denetlenir; eksik ya da bozuk tek dosya varsa sunucuda hiçbir ses değişmez.
adim_sesler() {
  baslik "5) Ses dosyaları"
  local z="${1:-}"; [ -f "$z" ] || dur "Ses paketi bulunamadı: '$z'. Kullanım: sudo bash kurulum.sh sesler /root/ElEle_sesler.zip"
  local g; g="$(mktemp -d)"
  unzip -q "$z" -d "$g" || { rm -rf "$g"; dur "Paket açılamadı (yükleme yarım kalmış olabilir)."; }
  [ -f "$g/sesler.sha256" ] || { rm -rf "$g"; dur "Paketin içinde sesler.sha256 yok; bu, El Ele ses paketi değil."; }
  ( cd "$g" && sha256sum --quiet -c sesler.sha256 ) || { rm -rf "$g"; dur "Pakette eksik ya da bozuk ses var (yukarıda). Hiçbir ses değişmedi."; }
  local kod
  for kod in el1 el2 el3 el4 el5 el6 el7; do
    grep -q " icerik/$kod/ses/" "$g/sesler.sha256" || { rm -rf "$g"; dur "$kod hikâyesinin sesleri pakette yok. Hiçbir ses değişmedi."; }
  done
  [ -f "$g/icerik/baslarken.mp3" ] || { rm -rf "$g"; dur "Başlarken sesi pakette yok. Hiçbir ses değişmedi."; }
  for kod in el1 el2 el3 el4 el5 el6 el7; do
    install -d -m 755 "$KOK/ses/$kod"
    cp -f "$g/icerik/$kod/ses/"*.mp3 "$KOK/ses/$kod/"
  done
  install -m 644 "$g/icerik/baslarken.mp3" "$KOK/ses/baslarken.mp3"
  chmod -R a+rX "$KOK/ses"
  echo "         ses dosyası: $(wc -l < "$g/sesler.sha256")"
  rm -rf "$g"
  tamam "sesler yerinde: $KOK/ses"
}

# Yeniden üretilen ses dosyalarını (ör. anlatıcının yeni tonuyla) yerine koyar.
# Zip'in içindeki klasör yapısı önemli değildir; dosya adları sitedekiyle aynı olmalıdır (ör. el1_002.mp3, el2_034a.mp3).
# Adı tanınmayan ya da sitede karşılığı olmayan tek bir dosya bile varsa HİÇBİR dosya değiştirilmez.
# Değiştirilecek dosyaların eski hâlleri önce yedeklenir: /var/backups/veliakademisi/ses-<tarih-saat>/<hikâye>/
adim_ses_guncelle() {
  baslik "Ses dosyalarını güncelleme"
  local z="${1:-}"; [ -f "$z" ] || dur "Zip bulunamadı: '$z'. Kullanım: sudo bash kurulum.sh ses-guncelle /root/yeni-sesler.zip"
  local g; g="$(mktemp -d)"
  unzip -q -j "$z" '*.mp3' -d "$g" 2>/dev/null || { rm -rf "$g"; dur "Zip'in içinde mp3 dosyası bulunamadı."; }
  local f ad kod hata=0 sayi=0
  for f in "$g"/*.mp3; do
    ad="$(basename "$f")"
    if ! [[ "$ad" =~ ^(el[1-7])_[0-9]{3}[abc]?\.mp3$ ]]; then
      echo "  HATA   adı tanınmıyor: $ad"; hata=1; continue; fi
    kod="${BASH_REMATCH[1]}"
    [ -f "$KOK/ses/$kod/$ad" ] || { echo "  HATA   sitede böyle bir ses yok: $kod/$ad"; hata=1; continue; }
    [ -s "$f" ] || { echo "  HATA   dosya boş: $ad"; hata=1; continue; }
    sayi=$((sayi + 1))
  done
  [ "$hata" -eq 0 ] || { rm -rf "$g"; dur "Hiçbir dosya değiştirilmedi. Hatalı dosyaları düzeltip yeniden deneyin."; }
  local yedek; yedek="$YEDEKLER/ses-$(date +%F-%H%M%S)"
  for f in "$g"/*.mp3; do
    ad="$(basename "$f")"; kod="${ad%%_*}"
    install -d -m 700 "$yedek/$kod"
    cp -p "$KOK/ses/$kod/$ad" "$yedek/$kod/$ad"
    install -m 644 "$f" "$KOK/ses/$kod/$ad"
  done
  rm -rf "$g"
  echo "         değiştirilen: $sayi dosya   eski hâlleri: $yedek"
  tamam "ses dosyaları güncellendi (sayfa yenilenince yeni sesler çalar)"
}

adim_yonetici() {
  baslik "6) Sistem yöneticisi hesabı"
  echo "Sistem yöneticisinin adı, kullanıcı adı ve şifresi sorulur (şifre en az 10 karakter; yazarken görünmez, iki kez sorulur)."
  uygulama_komutu yonetici-ekle || dur "Hesap açılamadı (yukarıdaki iletiye bakın)."
  tamam "sistem yöneticisi hesabı açıldı (şifrenin yalnızca özeti saklanır)"
}

adim_yedek() {
  baslik "7) Günlük yedek"
  install -m 755 "$BURASI/yedek.sh" /usr/local/sbin/veliakademisi-yedek
  printf '# Veli Akademisi: her gece 03:30 veritabanı yedeği (son 14 gün)\n30 3 * * * root /usr/local/sbin/veliakademisi-yedek\n' \
    > /etc/cron.d/veliakademisi
  chmod 644 /etc/cron.d/veliakademisi
  /usr/local/sbin/veliakademisi-yedek
  ls -l "$YEDEKLER" | tail -n +2 | sed 's/^/         /'
  tamam "yedek alındı; her gece 03:30'da kendiliğinden alınacak, son 14 gün tutulacak"
}

# Her şeye sıfırdan başlamak için: bütün okulların velileri, ilerlemeleri ve cevapları silinir.
# Okullar ve yönetici hesapları kalır. Silmeden önce ayrı bir yedek alınır. Eski veli bağlantıları bir daha çalışmaz.
adim_kayitlari_sil() {
  baslik "Bütün veli kayıtlarını silme"
  local db="$VERI/veliakademisi.db"; [ -f "$db" ] || dur "Veritabanı bulunamadı: $db"
  local say="select 'veli: '||(select count(*) from Veliler)||'   ilerleme: '||(select count(*) from Ilerlemeler)||'   cevap: '||(select count(*) from Cevaplar)||'   (kalacak) okul: '||(select count(*) from Okullar)||'   hesap: '||(select count(*) from Kullanicilar)"
  echo "         şu an → $(sqlite3 "$db" "$say")"
  local onay; read -r -p "  Hepsi kalıcı olarak silinecek. Onaylamak için SIL yazıp Enter'a basın: " onay
  [ "$onay" = "SIL" ] || dur "Onay verilmedi; hiçbir şey silinmedi."
  install -d -m 700 "$YEDEKLER"
  local y; y="$YEDEKLER/silmeden-once-$(date +%F-%H%M%S).db"
  sqlite3 "$db" ".backup '$y'"; chmod 600 "$y"
  [ "$(sqlite3 "$y" 'pragma integrity_check')" = "ok" ] || dur "Yedek alınamadı; hiçbir şey silinmedi."
  tamam "yedek: $y"
  systemctl stop "$SERVIS"
  # Servisin kullanıcısıyla: dosyaların sahibi değişmesin. secure_delete + vacuum: silinen bilgiler dosyada iz bırakmasın.
  if ! sudo -u "$KULLANICI" sqlite3 "$db" "pragma secure_delete=on; begin; delete from Cevaplar; delete from Ilerlemeler; delete from Veliler; commit; vacuum;" >/dev/null; then
    systemctl start "$SERVIS"; dur "Silinemedi (yukarıdaki iletiye bakın). Site yeniden açıldı."
  fi
  systemctl start "$SERVIS"
  saglik || dur "Site yeniden açılmadı."
  echo "         şimdi → $(sudo -u "$KULLANICI" sqlite3 "$db" "$say")"
  tamam "bütün veli kayıtları silindi; site açık"
}

adim_guvenlik_duvari() {
  baslik "8) Güvenlik duvarı"
  command -v ufw >/dev/null || DEBIAN_FRONTEND=noninteractive apt-get install -y -q ufw
  # SSH'nin gerçekte dinlediği kapı(lar) sunucuya sorulur (bu sunucuda 22 değil; ör. 23422).
  # Bulunamazsa güvenlik duvarı HİÇ açılmaz: yanlış kapı açılırsa SSH ile bir daha bağlanılamaz.
  local ssh_kapilari
  ssh_kapilari="$( { sshd -T 2>/dev/null | awk '$1=="port"{print $2}';
                     ss -ltnpH 2>/dev/null | grep '"sshd"' | awk '{print $4}' | sed 's/.*://'
                     ss -tnpH state established 2>/dev/null | grep '"sshd' | awk '{print $3}' | sed 's/.*://'; } \
                   | grep -E '^[0-9]+$' | sort -un | tr '\n' ' ')"
  [ -n "$(echo "$ssh_kapilari" | tr -d ' ')" ] || dur "SSH'nin kullandığı kapı bulunamadı; güvenlik duvarı açılmadı."
  echo "         SSH kapısı: $ssh_kapilari"
  local k
  for k in $ssh_kapilari; do ufw allow "$k/tcp" >/dev/null; done
  ufw allow 'Nginx Full' >/dev/null
  ufw --force enable >/dev/null
  ufw status | sed 's/^/         /'
  tamam "yalnızca SSH ($ssh_kapilari), HTTP (80) ve HTTPS (443) açık"
}

adim_durum() {
  baslik "Durum"
  systemctl is-active "$SERVIS" | sed 's/^/         servis: /'
  [ -f "$KOK/uygulama/SURUM.txt" ] && sed 's/^/         sürüm: /' "$KOK/uygulama/SURUM.txt"
  saglik && tamam "site yerelde cevap veriyor" || echo "  HATA   site yerelde cevap vermiyor"
  echo "         son günlük satırları:"
  journalctl -u "$SERVIS" -n 15 --no-pager 2>/dev/null | sed 's/^/           /' || true
}

adim_okul_ekle() {
  [ $# -eq 1 ] || dur 'Kullanım: sudo bash kurulum.sh okul-ekle "Okulun adı"'
  uygulama_komutu okul-ekle "$1"
}

adim_veli_ekle() {
  [ $# -eq 3 ] || dur 'Kullanım: sudo bash kurulum.sh veli-ekle "Ad" "Sınıf" <okul no>'
  uygulama_komutu veli-ekle "$1" "$2" "$3"
}

case "${1:-}" in
  hazirlik)        adim_hazirlik ;;
  uygulama)        adim_uygulama "${2:-}" ;;
  nginx)           adim_nginx ;;
  https)           adim_https ;;
  sesler)          adim_sesler "${2:-}" ;;
  yonetici)        adim_yonetici ;;
  yedek)           adim_yedek ;;
  guvenlik-duvari) adim_guvenlik_duvari ;;
  durum)           adim_durum ;;
  ses-guncelle)    adim_ses_guncelle "${2:-}" ;;
  kayitlari-sil)   adim_kayitlari_sil ;;
  okul-ekle)       shift; adim_okul_ekle "$@" ;;
  veli-ekle)       shift; adim_veli_ekle "$@" ;;
  *) sed -n '2,20p' "$0"; exit 1 ;;
esac
