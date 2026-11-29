#!/bin/bash
#
# Linux Bash Cleaner - Web Server Temizleyici
# Geliştirici: Sedat Yıldız
# Versiyon: 2.2.0
# Güncelleme Tarihi: 29.11.2026
# GitHub: https://github.com/sedatyildiznet/linuxbashcleaner
#

# sh (POSIX) ile cagrildiginda otomatik olarak bash'a gecilir;
# aksi halde process substitution vb. bash ozellikleri hata verir.
# Eski bash surumleri "sh" adiyla cagrilinca posix modu acar ve bu modda
# process substitution desteklemez; o yuzden posix modu da yakalanir.
if [ -z "${BASH_VERSION:-}" ]; then
    exec bash "$0" "$@"
elif [ -o posix ]; then
    exec env -u SHELLOPTS bash "$0" "$@"
fi

# Terminalde Turkce/UTF-8 karakterlerin duzgun goruntulenmesi icin
# (C.UTF-8 yoksa mevcut yerel ayar korunur; PuTTY tarafinda
#  Window > Translation > UTF-8 secilmelidir)
if locale -a 2>/dev/null | grep -qi "^C\.UTF-8\|^C\.utf8"; then
    export LANG=C.UTF-8
    export LC_ALL=C.UTF-8
fi

# Renk tanımlamaları
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
MAGENTA='\033[0;35m'
CYAN='\033[0;36m'
WHITE='\033[1;37m'
NC='\033[0m' # No Color
BOLD='\033[1m'

# Versiyon bilgisi
VERSION="2.2.0"
VERSION_DATE="29.11.2026"

# Log dosyası yolu
LOG_FILE="/root/temizlikci.log"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Spinner kareleri
SPINNER=('⠋' '⠙' '⠹' '⠸' '⠼' '⠴' '⠦' '⠧' '⠇' '⠏')

# Görev sayaçları
TASK_COUNT=0
TASK_BYTES=0
TASK_ERRORS=0
TASK_START=0
TASK_FRAME=0
TASK_MODE=""
TASK_TITLE=""

# Boyut formatlama ( insan-okur GB/MB )
fmt_bytes() {
    local b="${1:-0}"
    if [ "$b" -lt 1024 ]; then
        echo "${b}B"
    elif [ "$b" -lt 1048576 ]; then
        echo "$(( b / 1024 ))KiB"
    elif [ "$b" -lt 1073741824 ]; then
        echo "$(( b / 1048576 ))MiB"
    else
        echo "$(( b / 1073741824 ))GiB"
    fi
}

# Süre formatlama
fmt_elapsed() {
    local s="${1:-0}"
    if [ "$s" -lt 60 ]; then
        echo "${s}sn"
    elif [ "$s" -lt 3600 ]; then
        echo "$((s / 60))dk $((s % 60))sn"
    else
        echo "$((s / 3600))sa $(((s % 3600) / 60))dk"
    fi
}

# Banner fonksiyonu
show_banner() {
    clear
    echo -e "${CYAN}${BOLD}"
    echo "  ════════════════════════════════════════════════════════════"
    echo "    WEB SERVER TEMİZLEYİCİ - Linux Bash Cleaner Script"
    echo "  ════════════════════════════════════════════════════════════"
    echo -e "${NC}"
    echo -e "  ${CYAN}Geliştirici:${NC} ${WHITE}Sedat Yıldız${NC}"
    echo -e "  ${CYAN}Versiyon:${NC}     ${WHITE}v${VERSION}${NC}"
    echo -e "  ${CYAN}Güncelleme:${NC}   ${WHITE}${VERSION_DATE}${NC}"
    echo ""
}

# Menü gösterimi
show_menu() {
    echo -e "${CYAN}${BOLD}  TEMİZLEME İŞLEMLERİ${NC}"
    echo -e "${CYAN}  ────────────────────────────────────────────────────────────${NC}"
    printf "  ${GREEN}%2s${NC}  %s\n" "0" "Bash Scripti Güncelle"
    printf "  ${GREEN}%2s${NC}  %s\n" "1" "Yedek Dosyalarını Temizle (.tar.gz backup-*)"
    printf "  ${GREEN}%2s${NC}  %s\n" "2" "Log Dosyalarını Temizle (.gz)"
    printf "  ${GREEN}%2s${NC}  %s\n" "3" "Sıkıştırılmış Dosyaları Temizle"
    printf "  ${GREEN}%2s${NC}  %s\n" "4" "Ses ve Video Dosyalarını Temizle"
    printf "  ${GREEN}%2s${NC}  %s\n" "5" "Program Dosyalarını Temizle"
    printf "  ${GREEN}%2s${NC}  %s\n" "6" "Belirli Boyuttan Büyük Dosyaları Temizle"
    printf "  ${GREEN}%2s${NC}  %s\n" "7" "Belirli Tarihten Eski Dosyaları Temizle"
    echo ""

    echo -e "${YELLOW}${BOLD}  GELİŞMİŞ İŞLEMLER${NC}"
    echo -e "${YELLOW}  ────────────────────────────────────────────────────────────${NC}"
    printf "  ${RED}%2s${NC}  %s\n" "10" "Tüm Gereksiz Dosyaları Temizle"
    printf "  ${RED}%2s${NC}  %s\n" "11" "Otomatik Günlük Temizleme Kurulumu (Cron)"
    printf "  ${GREEN}%2s${NC}  %s\n" "12" "Otomatik Silinen Dosyaların Loglarını Görüntüle"
    printf "  ${CYAN}%2s${NC}  %s\n" "13" "En Çok Yer Kaplayan Dosyaları Bul ve Göster"
    printf "  ${CYAN}%2s${NC}  %s\n" "14" "Boş Dizinleri Temizle"
    printf "  ${CYAN}%2s${NC}  %s\n" "15" "Dry-Run Modu (Sadece Göster, Silme)"
    printf "  ${CYAN}%2s${NC}  %s\n" "16" "Kullanıcı Bazlı Temizleme"
    echo ""

    echo -e "${BLUE}${BOLD}  SİSTEM BİLGİLERİ${NC}"
    echo -e "${BLUE}  ────────────────────────────────────────────────────────────${NC}"
    printf "  ${BLUE}%2s${NC}  %s\n" "20" "Disk Bilgilerini Görüntüle"
    printf "  ${BLUE}%2s${NC}  %s\n" "21" "CPU Bilgilerini Görüntüle"
    printf "  ${BLUE}%2s${NC}  %s\n" "22" "RAM Bilgilerini Görüntüle"
    printf "  ${BLUE}%2s${NC}  %s\n" "23" "Anlık Kaynak Tüketimini Görüntüle"
    echo ""

    echo -e "${BLUE}${BOLD}  ANALİZ VE RAPORLAMA${NC}"
    echo -e "${BLUE}  ────────────────────────────────────────────────────────────${NC}"
    printf "  ${BLUE}%2s${NC}  %s\n" "24" "Disk Kullanım Analizi ve Raporu"
    printf "  ${BLUE}%2s${NC}  %s\n" "25" "İstatistik Raporu Oluştur"
    printf "  ${BLUE}%2s${NC}  %s\n" "26" "Kullanıcı Bazlı Disk Kullanımı"
    echo ""

    echo -e "${CYAN}  ────────────────────────────────────────────────────────────${NC}"
    printf "  ${WHITE}%2s${NC}  %s\n" "99" "Çıkış"
    echo -e "${CYAN}  ────────────────────────────────────────────────────────────${NC}"
    echo ""
}

# Log fonksiyonu
log_message() {
    local message="$1"
    local timestamp
    printf -v timestamp '%(%Y-%m-%d %H:%M:%S)T' -1 2>/dev/null || timestamp="$(date '+%Y-%m-%d %H:%M:%S')"
    echo "[$timestamp] $message" >> "$LOG_FILE"
}

# ============================================================
# CANLI İLERLEME PANELİ (SSH kopmasını önler)
# ============================================================

# Görev başlığı: çerçeveli panel açar
task_begin() {
    TASK_TITLE="$1"
    TASK_COUNT=0
    TASK_BYTES=0
    TASK_ERRORS=0
    TASK_START=$SECONDS
    TASK_FRAME=0
    echo -e "${CYAN}${BOLD}  ╭──────────────────────────────────────────────────────╮${NC}"
    printf "  ${CYAN}${BOLD}│${NC} ${WHITE}${BOLD}%-50s${NC} ${CYAN}${BOLD}│${NC}\n" "$TASK_TITLE"
    echo -e "${CYAN}${BOLD}  ╰──────────────────────────────────────────────────────╯${NC}"
    echo -e "${YELLOW}  Süre sunucu büyüklüğüne göre değişebilir; işlem sırasında ekran sürekli güncellenir...${NC}"
    echo ""
}

# Tek dosya satırı yazdır ve altta durum çizgisini yenile
task_file() {
    local mark="$1"
    local color="$2"
    local path="$3"
    local size="$4"
    local disp="$path"
    if [ ${#path} -gt 58 ]; then
        disp="${path:0:32}…${path: -24}"
    fi
    printf "  \033[K${color}${mark}${NC} ${disp}"
    if [ -n "$size" ]; then
        printf " ${CYAN}(%s)${NC}" "$size"
    fi
    printf "\n"
    task_tick
}

# Durum çizgisi: spinner + sayaçlar + süre (her 0.25 sn'de bir yenilenir)
task_tick() {
    local elapsed=$((SECONDS - TASK_START))
    local frame="${SPINNER[$TASK_FRAME]}"
    TASK_FRAME=$(( (TASK_FRAME + 1) % ${#SPINNER[@]} ))
    local stats=""
    if [ "$TASK_MODE" = "list" ]; then
        stats="Bulunan: ${YELLOW}${BOLD}${TASK_COUNT}${NC} ${YELLOW}│${NC} Toplam: ${MAGENTA}${BOLD}$(fmt_bytes ${TASK_BYTES:-0})${NC}"
    elif [ "$TASK_MODE" = "delete" ]; then
        stats="Silinen: ${GREEN}${BOLD}${TASK_COUNT}${NC} ${YELLOW}│${NC} Kazanılan: ${MAGENTA}${BOLD}$(fmt_bytes ${TASK_BYTES:-0})${NC}"
    else
        stats="Silinen: ${GREEN}${BOLD}${TASK_COUNT}${NC}"
    fi
    printf "\r\033[K  ${CYAN}%s${NC} ${BLUE}%s...${NC} ${YELLOW}|${NC} %b ${YELLOW}|${NC} ${WHITE}%s${NC}   " "$frame" "${TASK_LABEL:-Çalışıyor}" "$stats" "$(fmt_elapsed $elapsed)"
}

# Görev sonu: durum çizgisini temizle, çerçeveli özet göster
task_end() {
    local elapsed=$((SECONDS - TASK_START))
    printf "\r\033[K"
    echo ""
    echo -e "${GREEN}${BOLD}  ╭──────────────────────────────────────────────────────╮${NC}"
    if [ "$TASK_MODE" = "list" ]; then
        printf "  ${GREEN}│${NC} ${WHITE}Toplam dosya:${NC} ${BOLD}%s${NC} ${WHITE}│ Toplam boyut:${NC} ${BOLD}%s${NC}\n" "$TASK_COUNT" "$(fmt_bytes ${TASK_BYTES:-0})"
    elif [ "$TASK_MODE" = "dirs" ]; then
        printf "  ${GREEN}│${NC} ${WHITE}Silinen boş dizin:${NC} ${BOLD}%s${NC}\n" "$TASK_COUNT"
    else
        printf "  ${GREEN}│${NC} ${WHITE}Silinen dosya:${NC} ${BOLD}%s${NC} ${WHITE}│ Kazanılan alan:${NC} ${BOLD}%s${NC}\n" "$TASK_COUNT" "$(fmt_bytes ${TASK_BYTES:-0})"
    fi
    if [ ${TASK_ERRORS:-0} -gt 0 ]; then
        printf "  ${GREEN}│${NC} ${RED}Hata sayısı:${NC} ${BOLD}%s${NC}\n" "$TASK_ERRORS"
    fi
    printf "  ${GREEN}│${NC} ${WHITE}Süre:${NC} ${BOLD}%s${NC}\n" "$(fmt_elapsed $elapsed)"
    if [ "$TASK_MODE" != "list" ]; then
        printf "  ${GREEN}│${NC} ${CYAN}Detaylı log:${NC} %s\n" "$LOG_FILE"
    fi
    echo -e "${GREEN}${BOLD}  ╰──────────────────────────────────────────────────────╯${NC}"
    echo ""
}

# Tek dosyayı işle (mode: delete | list | dirs)
task_process() {
    local mode="$1"
    local path="$2"
    local size
    case "$mode" in
        delete)
            if [ -f "$path" ]; then
                size=$(stat -c%s "$path" 2>/dev/null || stat -f%z "$path" 2>/dev/null)
                size=${size:-0}
                if rm -f "$path" 2>/dev/null; then
                    TASK_COUNT=$((TASK_COUNT + 1))
                    TASK_BYTES=$((TASK_BYTES + size))
                    log_message "SİLİNDİ: $path (Boyut: $(fmt_bytes $size))"
                    task_file "✓" "$GREEN" "$path" "$(fmt_bytes $size)"
                else
                    TASK_ERRORS=$((TASK_ERRORS + 1))
                    log_message "HATA: $path silinemedi"
                    task_file "✗" "$RED" "$path" ""
                fi
            fi
            ;;
        list)
            if [ -f "$path" ]; then
                size=$(stat -c%s "$path" 2>/dev/null || stat -f%z "$path" 2>/dev/null)
                size=${size:-0}
                TASK_COUNT=$((TASK_COUNT + 1))
                TASK_BYTES=$((TASK_BYTES + size))
                task_file "•" "$YELLOW" "$path" "$(fmt_bytes $size)"
            fi
            ;;
        dirs)
            if rmdir "$path" 2>/dev/null; then
                TASK_COUNT=$((TASK_COUNT + 1))
                log_message "SİLİNDİ (Dizin): $path"
                task_file "✓" "$GREEN" "$path" ""
            fi
            ;;
    esac
}

# Canlı akış motoru: find'i arka planda çalıştırır, veri akarken işler,
# veri gelmezken spinner döndürür; NUL ayrımlı güvenli okuma yapar.
# Kullanım: task_stream MODE /find/argümanları...
task_stream() {
    local mode="$1"
    local label="$2"
    shift 2
    TASK_LABEL="$label"
    local chunk partial rc path
    partial=""
    exec 9< <(find "$@" -print0 2>/dev/null)
    while :; do
        chunk=""
        IFS= read -r -d '' -t 0.25 -u 9 chunk
        rc=$?
        if [ $rc -eq 0 ]; then
            path="${partial}${chunk}"
            partial=""
            task_process "$mode" "$path"
        elif [ $rc -gt 128 ]; then
            partial="${partial}${chunk}"
            task_tick
        else
            if [ -n "${partial}${chunk}" ]; then
                task_process "$mode" "${partial}${chunk}"
            fi
            break
        fi
    done
    exec 9<&-
}

# Uzun süren tek atımlık komutlar için spinner
# Kullanım: run_spinner "Açıklama" çıktı_dosyası komut argümanları...
run_spinner() {
    local desc="$1"
    local outfile="$2"
    shift 2
    "$@" > "$outfile" 2>/dev/null &
    local pid=$!
    local i=0
    while kill -0 "$pid" 2>/dev/null; do
        printf "\r\033[K  ${CYAN}${SPINNER[$i]}${NC} ${BLUE}%s...${NC}   " "$desc"
        i=$(( (i + 1) % ${#SPINNER[@]} ))
        sleep 0.25
    done
    wait "$pid"
    local rc=$?
    printf "\r\033[K"
    return $rc
}

# ============================================================
# TEMİZLEME İŞLEMLERİ
# ============================================================

# Temizleme fonksiyonu (canlı panel ile)
clean_files() {
    local category="$1"
    local patterns="$2"
    local description="$3"

    clear
    echo -e "${CYAN}${BOLD}  $description${NC}"
    echo -e "${CYAN}  ────────────────────────────────────────────────────────────${NC}"
    echo ""
    echo -e "${RED}${BOLD}UYARI: Bu işlem geri alınamaz!${NC}"
    echo -e "${YELLOW}Dosyalar tek geçişte taranıp doğrudan silinecektir. Silinenler ekranda canlı listelenir.${NC}"
    echo ""
    echo -e "${YELLOW}Emin misiniz? (e/h):${NC} "
    read -r confirmation

    if [[ ! "$confirmation" =~ ^([Ee]|[Ee]vet)$ ]]; then
        echo -e "${YELLOW}İşlem iptal edildi.${NC}"
        sleep 2
        return
    fi

    echo ""
    TASK_MODE="delete"
    task_begin "$description"
    log_message "=== $description başlatıldı ==="

    local pattern_array=($patterns)
    for pattern in "${pattern_array[@]}"; do
        task_stream delete "TaranÃ±yor: $pattern" /home/* -name "$pattern" -type f
    done

    task_end
    log_message "=== $description tamamlandı - Silinen: $TASK_COUNT, Hata: $TASK_ERRORS ==="

    read -p "Devam etmek için Enter'a basın..."
}

# Güncelleme fonksiyonu
update_script() {
    clear
    echo -e "${CYAN}${BOLD}  BASH SCRIPT GÜNCELLEME${NC}"
    echo -e "${CYAN}  ────────────────────────────────────────────────────────────${NC}"
    echo ""
    echo -e "${CYAN}Mevcut Versiyon:${NC} ${WHITE}v${VERSION}${NC} (${VERSION_DATE})"
    echo -e "${BLUE}Bash script güncelleniyor, lütfen bekleyiniz...${NC}"
    echo ""

    cd "$SCRIPT_DIR" || exit 1

    # Yedekleme
    if [ -f temizlikci.sh ]; then
        cp temizlikci.sh temizlikci.sh.backup.$(date +%Y%m%d_%H%M%S)
        echo -e "${GREEN}✓ Eski script yedeklendi${NC}"
    fi

    # Güncelleme
    if run_spinner "temizlikci.sh indiriliyor" /dev/null wget -q https://raw.githubusercontent.com/sedatyildiznet/linuxbashcleaner/master/temizlikci.sh -O temizlikci.sh.new; then
        mv temizlikci.sh.new temizlikci.sh
        chmod +x temizlikci.sh
        echo -e "${GREEN}✓ temizlikci.sh güncellendi${NC}"
    else
        rm -f temizlikci.sh.new
        echo -e "${RED}✗ temizlikci.sh güncellenemedi${NC}"
    fi

    if run_spinner "temizlikci-cron.sh indiriliyor" /dev/null wget -q https://raw.githubusercontent.com/sedatyildiznet/linuxbashcleaner/master/temizlikci-cron.sh -O temizlikci-cron.sh.new; then
        mv temizlikci-cron.sh.new temizlikci-cron.sh
        chmod +x temizlikci-cron.sh
        echo -e "${GREEN}✓ temizlikci-cron.sh güncellendi${NC}"
    else
        rm -f temizlikci-cron.sh.new
        echo -e "${RED}✗ temizlikci-cron.sh güncellenemedi${NC}"
    fi

    # Log dosyası oluştur
    touch "$LOG_FILE" 2>/dev/null
    chmod 644 "$LOG_FILE" 2>/dev/null

    echo ""
    echo -e "${GREEN}${BOLD}Güncelleme tamamlandı!${NC}"
    sleep 2
    exec bash "$SCRIPT_DIR/temizlikci.sh"
}

# Cron kurulumu
setup_cron() {
    clear
    echo -e "${CYAN}${BOLD}  CRON OTOMATİK TEMİZLEME KURULUMU${NC}"
    echo -e "${CYAN}  ────────────────────────────────────────────────────────────${NC}"
    echo ""

    # Mevcut cron kontrolü
    if crontab -l 2>/dev/null | grep -q "temizlikci-cron.sh"; then
        echo -e "${YELLOW}Cron job zaten kurulu!${NC}"
        echo ""
        crontab -l 2>/dev/null | grep "temizlikci-cron.sh"
        echo ""
        echo -e "${YELLOW}Yeniden kurmak istiyor musunuz? (e/h):${NC} "
        read -r reconfirm
        if [[ ! "$reconfirm" =~ ^([Ee]|[Ee]vet)$ ]]; then
            echo -e "${YELLOW}İşlem iptal edildi.${NC}"
            sleep 2
            return
        fi
        # Mevcut cron job'u kaldır
        crontab -l 2>/dev/null | grep -v "temizlikci-cron.sh" | crontab -
    fi

    echo -e "${BLUE}Cron bash script başlatılıyor...${NC}"

    # Log dosyası oluştur
    touch "$LOG_FILE" 2>/dev/null

    # Cron job ekle
    (crontab -l 2>/dev/null; echo "0 0 * * * bash $SCRIPT_DIR/temizlikci-cron.sh >> $LOG_FILE 2>&1") | crontab -

    echo ""
    echo -e "${GREEN}${BOLD}✓ Crontab başarıyla ayarlandı!${NC}"
    echo ""
    echo -e "${CYAN}Cron zamanlaması:${NC} Her gün saat 00:00'da çalışacak"
    echo -e "${CYAN}Log dosyası:${NC} $LOG_FILE"
    echo ""
    log_message "Cron job kuruldu - Her gün 00:00'da otomatik temizleme aktif"

    read -p "Devam etmek için Enter'a basın..."
}

# Log görüntüleme
view_logs() {
    clear
    echo -e "${CYAN}${BOLD}  TEMİZLEME LOGLARI${NC}"
    echo -e "${CYAN}  ────────────────────────────────────────────────────────────${NC}"
    echo ""

    if [ ! -f "$LOG_FILE" ] || [ ! -s "$LOG_FILE" ]; then
        echo -e "${YELLOW}Log dosyası bulunamadı veya boş.${NC}"
    else
        echo -e "${BLUE}Son 50 satır:${NC}"
        echo ""
        tail -n 50 "$LOG_FILE"
    fi

    echo ""
    read -p "Devam etmek için Enter'a basın..."
}

# Disk bilgileri
show_disk_info() {
    clear
    echo -e "${BLUE}${BOLD}  DİSK BİLGİLERİ${NC}"
    echo -e "${BLUE}  ────────────────────────────────────────────────────────────${NC}"
    echo ""
    df -h
    echo ""
    read -p "Devam etmek için Enter'a basın..."
}

# CPU bilgileri
show_cpu_info() {
    clear
    echo -e "${BLUE}${BOLD}  CPU BİLGİLERİ${NC}"
    echo -e "${BLUE}  ────────────────────────────────────────────────────────────${NC}"
    echo ""
    echo -e "${BLUE}İşlemci Modeli:${NC}"
    grep "model name" /proc/cpuinfo | head -1 | cut -d: -f2 | sed 's/^[ \t]*//'
    echo ""
    echo -e "${BLUE}Toplam Çekirdek Sayısı:${NC} $(grep -c processor /proc/cpuinfo)"
    echo ""
    echo -e "${BLUE}Detaylı Bilgi:${NC}"
    cat /proc/cpuinfo | head -20
    echo ""
    read -p "Devam etmek için Enter'a basın..."
}

# RAM bilgileri
show_ram_info() {
    clear
    echo -e "${BLUE}${BOLD}  RAM BİLGİLERİ${NC}"
    echo -e "${BLUE}  ────────────────────────────────────────────────────────────${NC}"
    echo ""
    echo -e "${BLUE}Bellek Kullanımı:${NC}"
    free -h
    echo ""
    echo -e "${BLUE}Detaylı Bilgi:${NC}"
    cat /proc/meminfo | head -20
    echo ""
    read -p "Devam etmek için Enter'a basın..."
}

# Sistem kaynak tüketimi
show_resource_usage() {
    clear
    echo -e "${BLUE}${BOLD}  ANLIK KAYNAK TÜKETİMİ${NC}"
    echo -e "${BLUE}  ────────────────────────────────────────────────────────────${NC}"
    echo ""
    echo -e "${YELLOW}Çıkmak için 'q' tuşuna basın${NC}"
    echo ""
    top
}

# Boyut bazlı temizleme (canlı panel ile)
clean_by_size() {
    clear
    echo -e "${CYAN}${BOLD}  BOYUT BAZLI DOSYA TEMİZLEME${NC}"
    echo -e "${CYAN}  ────────────────────────────────────────────────────────────${NC}"
    echo ""
    echo -e "${BLUE}Örnek: 100M (100MB), 1G (1GB), 500M (500MB)${NC}"
    echo -e "${YELLOW}Minimum dosya boyutu giriniz (örn: 100M):${NC} "
    read -r size_input

    if [ -z "$size_input" ]; then
        echo -e "${RED}Boyut girilmedi!${NC}"
        sleep 2
        return
    fi

    if ! [[ "$size_input" =~ ^[0-9]+[KMGTkmgt]?$ ]]; then
        echo -e "${RED}Geçersiz boyut formatı! Örnek: 100M, 500M, 1G${NC}"
        sleep 2
        return
    fi

    echo ""
    echo -e "${RED}${BOLD}UYARI: Bu işlem geri alınamaz!${NC}"
    echo -e "${YELLOW}Belirtilen boyuttan büyük dosyalar tek geçişte taranıp doğrudan silinecektir. Silinenler ekranda canlı listelenir.${NC}"
    echo ""
    echo -e "${YELLOW}Emin misiniz? (e/h):${NC} "
    read -r confirmation

    if [[ ! "$confirmation" =~ ^([Ee]|[Ee]vet)$ ]]; then
        echo -e "${YELLOW}İşlem iptal edildi.${NC}"
        sleep 2
        return
    fi

    echo ""
    TASK_MODE="delete"
    task_begin "BOYUT BAZLI TEMİZLEME (> $size_input)"
    log_message "=== Boyut bazlı temizleme başlatıldı - Minimum boyut: $size_input ==="

    task_stream delete "TaranÃ±yor: boyutu $size_input Ã¼zeri dosyalar" /home/* -type f -size +"$size_input"

    task_end
    log_message "=== Boyut bazlı temizleme tamamlandı - Silinen: $TASK_COUNT, Toplam alan: $TASK_BYTES ==="
    read -p "Devam etmek için Enter'a basın..."
}

# Tarih bazlı temizleme (canlı panel ile)
clean_by_date() {
    clear
    echo -e "${CYAN}${BOLD}  TARİH BAZLI DOSYA TEMİZLEME${NC}"
    echo -e "${CYAN}  ────────────────────────────────────────────────────────────${NC}"
    echo ""
    echo -e "${BLUE}Örnek: 30 (30 günden eski), 90 (90 günden eski)${NC}"
    echo -e "${YELLOW}Kaç günden eski dosyalar temizlensin? (örn: 30):${NC} "
    read -r days_input

    if ! [[ "$days_input" =~ ^[0-9]+$ ]]; then
        echo -e "${RED}Geçersiz gün sayısı!${NC}"
        sleep 2
        return
    fi

    echo ""
    echo -e "${RED}${BOLD}UYARI: Bu işlem geri alınamaz!${NC}"
    echo -e "${YELLOW}$days_input günden eski dosyalar tek geçişte taranıp doğrudan silinecektir. Silinenler ekranda canlı listelenir.${NC}"
    echo ""
    echo -e "${YELLOW}Emin misiniz? (e/h):${NC} "
    read -r confirmation

    if [[ ! "$confirmation" =~ ^([Ee]|[Ee]vet)$ ]]; then
        echo -e "${YELLOW}İşlem iptal edildi.${NC}"
        sleep 2
        return
    fi

    echo ""
    TASK_MODE="delete"
    task_begin "TARİH BAZLI TEMİZLEME ($days_input günden eski)"
    log_message "=== Tarih bazlı temizleme başlatıldı - $days_input günden eski dosyalar ==="

    task_stream delete "TaranÃ±yor: $days_input gÃ¼nden eski dosyalar" /home/* -type f -mtime +"$days_input"

    task_end
    log_message "=== Tarih bazlı temizleme tamamlandı - Silinen: $TASK_COUNT ==="
    read -p "Devam etmek için Enter'a basın..."
}

# En çok yer kaplayan dosyaları bul (spinner ile)
find_largest_files() {
    clear
    echo -e "${CYAN}${BOLD}  EN ÇOK YER KAPLAYAN DOSYALAR${NC}"
    echo -e "${CYAN}  ────────────────────────────────────────────────────────────${NC}"
    echo ""
    echo -e "${YELLOW}Kaç dosya gösterilsin? (örn: 20):${NC} "
    read -r limit_input

    if ! [[ "$limit_input" =~ ^[0-9]+$ ]]; then
        limit_input=20
    fi

    echo ""
    local tmp
    tmp=$(mktemp)
    run_spinner "Dosya boyutları hesaplanıyor" "$tmp" find /home/* -type f -exec du -h {} +

    if [ -s "$tmp" ]; then
        sort -rh "$tmp" | head -n "$limit_input" | nl
    else
        echo -e "${GREEN}✓ Dosya bulunamadı.${NC}"
    fi
    rm -f "$tmp"

    echo ""
    read -p "Devam etmek için Enter'a basın..."
}

# Boş dizinleri temizle (canlı panel ile)
clean_empty_dirs() {
    clear
    echo -e "${CYAN}${BOLD}  BOŞ DİZİNLERİ TEMİZLEME${NC}"
    echo -e "${CYAN}  ────────────────────────────────────────────────────────────${NC}"
    echo ""

    echo -e "${RED}${BOLD}UYARI: Bu işlem geri alınamaz!${NC}"
    echo -e "${YELLOW}Boş dizinler tek geçişte taranıp doğrudan silinecektir. Silinenler ekranda canlı listelenir.${NC}"
    echo ""
    echo -e "${YELLOW}Emin misiniz? (e/h):${NC} "
    read -r confirmation

    if [[ ! "$confirmation" =~ ^([Ee]|[Ee]vet)$ ]]; then
        echo -e "${YELLOW}İşlem iptal edildi.${NC}"
        sleep 2
        return
    fi

    echo ""
    TASK_MODE="dirs"
    task_begin "BOŞ DİZİN TEMİZLEME"
    log_message "=== Boş dizin temizleme başlatıldı ==="

    local total=0
    local tur=1
    while :; do
        TASK_COUNT=0
        task_stream dirs "BoÅ dizinler taranÃ±yor" /home/* -depth -type d -empty
        total=$((total + TASK_COUNT))
        [ $TASK_COUNT -eq 0 ] && break
        tur=$((tur + 1))
        [ $tur -gt 5 ] && break
        echo -e "${BLUE}  -- ${BOLD}${tur}. tur:${NC} ${BLUE}silinen dizinlerin boşalttığı üst dizinler kontrol ediliyor --${NC}"
    done
    TASK_COUNT=$total

    task_end
    log_message "=== Boş dizin temizleme tamamlandı - Silinen: $TASK_COUNT ==="
    read -p "Devam etmek için Enter'a basın..."
}

# Dry-run modu (canlı panel ile, tüm eşleşmeler listelenir)
dry_run_mode() {
    clear
    echo -e "${CYAN}${BOLD}  DRY-RUN MODU (SADECE GÖSTER)${NC}"
    echo -e "${CYAN}  ────────────────────────────────────────────────────────────${NC}"
    echo ""
    echo -e "${GREEN}Bu modda dosyalar silinmez, sadece gösterilir.${NC}"
    echo ""
    echo -e "${YELLOW}Hangi kategoriyi kontrol etmek istersiniz?${NC}"
    echo -e "${GREEN}  (1)${NC} Yedek Dosyaları"
    echo -e "${GREEN}  (2)${NC} Log Dosyaları"
    echo -e "${GREEN}  (3)${NC} Sıkıştırılmış Dosyalar"
    echo -e "${GREEN}  (4)${NC} Medya Dosyaları"
    echo -e "${GREEN}  (5)${NC} Program Dosyaları"
    echo -e "${GREEN}  (10)${NC} Tümü"
    echo ""
    echo -e "${CYAN}Seçiminiz:${NC} "
    read -r dry_choice

    local patterns=""
    local description=""

    case $dry_choice in
        1) patterns="backup-*.tar.gz"; description="Yedek Dosyaları" ;;
        2) patterns="*.gz"; description="Log Dosyaları" ;;
        3) patterns="*.tar.gz *.gz *.zip *.rar"; description="Sıkıştırılmış Dosyalar" ;;
        4) patterns="*.mp3 *.mp4 *.flv *.avi *.wmv *.dat *.swf"; description="Medya Dosyaları" ;;
        5) patterns="*.exe *.bat *.psd *.cdr"; description="Program Dosyaları" ;;
        10) patterns="backup-*.tar.gz *.gz *.tar.gz *.zip *.rar *.mp3 *.mp4 *.flv *.avi *.wmv *.dat *.exe *.bat *.psd *.cdr *.swf *.wpress"; description="Tüm Gereksiz Dosyalar" ;;
        *)
            echo -e "${RED}Geçersiz seçim!${NC}"
            sleep 2
            return
            ;;
    esac

    echo ""
    TASK_MODE="list"
    task_begin "DRY-RUN: $description"

    local pattern_array=($patterns)
    for pattern in "${pattern_array[@]}"; do
        task_stream list "TaranÃ±yor: $pattern" /home/* -name "$pattern" -type f
    done

    task_end
    read -p "Devam etmek için Enter'a basın..."
}

# Kullanıcı bazlı temizleme (canlı panel ile)
clean_by_user() {
    clear
    echo -e "${CYAN}${BOLD}  KULLANICI BAZLI TEMİZLEME${NC}"
    echo -e "${CYAN}  ────────────────────────────────────────────────────────────${NC}"
    echo ""
    echo -e "${BLUE}Mevcut kullanıcılar:${NC}"
    ls -1 /home/ 2>/dev/null | head -20
    echo ""
    echo -e "${YELLOW}Kullanıcı adını giriniz (örn: user1):${NC} "
    read -r user_input

    if [ -z "$user_input" ] || [ ! -d "/home/$user_input" ]; then
        echo -e "${RED}Geçersiz kullanıcı adı!${NC}"
        sleep 2
        return
    fi

    echo ""
    echo -e "${YELLOW}Hangi dosya türlerini temizlemek istersiniz?${NC}"
    echo -e "${GREEN}  (1)${NC} Yedek Dosyaları"
    echo -e "${GREEN}  (2)${NC} Log Dosyaları"
    echo -e "${GREEN}  (3)${NC} Sıkıştırılmış Dosyalar"
    echo -e "${GREEN}  (4)${NC} Medya Dosyaları"
    echo -e "${GREEN}  (5)${NC} Program Dosyaları"
    echo -e "${GREEN}  (10)${NC} Tümü"
    echo ""
    echo -e "${CYAN}Seçiminiz:${NC} "
    read -r user_choice

    local patterns=""
    local description=""

    case $user_choice in
        1) patterns="backup-*.tar.gz"; description="Yedek Dosyaları" ;;
        2) patterns="*.gz"; description="Log Dosyaları" ;;
        3) patterns="*.tar.gz *.gz *.zip *.rar"; description="Sıkıştırılmış Dosyalar" ;;
        4) patterns="*.mp3 *.mp4 *.flv *.avi *.wmv *.dat *.swf"; description="Medya Dosyaları" ;;
        5) patterns="*.exe *.bat *.psd *.cdr"; description="Program Dosyaları" ;;
        10) patterns="backup-*.tar.gz *.gz *.tar.gz *.zip *.rar *.mp3 *.mp4 *.flv *.avi *.wmv *.dat *.exe *.bat *.psd *.cdr *.swf *.wpress"; description="Tüm Gereksiz Dosyalar" ;;
        *)
            echo -e "${RED}Geçersiz seçim!${NC}"
            sleep 2
            return
            ;;
    esac

    echo ""
    echo -e "${RED}${BOLD}UYARI: Bu işlem geri alınamaz!${NC}"
    echo -e "${YELLOW}/home/$user_input dizinindeki $description tek geçişte taranıp doğrudan silinecektir. Silinenler ekranda canlı listelenir.${NC}"
    echo ""
    echo -e "${YELLOW}Emin misiniz? (e/h):${NC} "
    read -r confirmation

    if [[ ! "$confirmation" =~ ^([Ee]|[Ee]vet)$ ]]; then
        echo -e "${YELLOW}İşlem iptal edildi.${NC}"
        sleep 2
        return
    fi

    echo ""
    TASK_MODE="delete"
    task_begin "KULLANICI BAZLI TEMİZLEME: $user_input"
    log_message "=== Kullanıcı bazlı temizleme başlatıldı - Kullanıcı: $user_input, Kategori: $description ==="

    local pattern_array=($patterns)
    for pattern in "${pattern_array[@]}"; do
        task_stream delete "TaranÃ±yor: $pattern" "/home/$user_input" -name "$pattern" -type f
    done

    task_end
    log_message "=== Kullanıcı bazlı temizleme tamamlandı - Silinen: $TASK_COUNT ==="
    read -p "Devam etmek için Enter'a basın..."
}

# Disk kullanım analizi (spinner ile)
disk_usage_analysis() {
    clear
    echo -e "${BLUE}${BOLD}  DİSK KULLANIM ANALİZİ${NC}"
    echo -e "${BLUE}  ────────────────────────────────────────────────────────────${NC}"
    echo ""

    echo -e "${BLUE}Genel Disk Kullanımı:${NC}"
    df -h
    echo ""

    echo -e "${BLUE}Kullanıcı Bazlı Disk Kullanımı:${NC}"
    echo ""
    local usage_tmp
    usage_tmp=$(mktemp)
    run_spinner "Kullanıcı dizin boyutları hesaplanıyor" "$usage_tmp" bash -c 'for d in /home/*; do [ -d "$d" ] && printf "%s %s\n" "$(basename "$d")" "$(du -sh "$d" 2>/dev/null | cut -f1)"; done'
    while read -r uname usize; do
        [ -n "$uname" ] && echo -e "  ${CYAN}$uname:${NC} $usize"
    done < "$usage_tmp"
    rm -f "$usage_tmp"
    echo ""

    echo -e "${BLUE}En Çok Yer Kaplayan 10 Dizin:${NC}"
    local top_tmp
    top_tmp=$(mktemp)
    run_spinner "Dizin boyutları hesaplanıyor" "$top_tmp" du -h /home/*
    sort -rh "$top_tmp" | head -10 | nl
    rm -f "$top_tmp"

    echo ""
    read -p "Devam etmek için Enter'a basın..."
}

# İstatistik rapor içeriği (stdout'a yazar; run_spinner dosyaya yönlendirir)
stats_report() {
    echo "═══════════════════════════════════════════════════════════════"
    echo "  WEB SERVER TEMİZLEYİCİ - İSTATİSTİK RAPORU"
    echo "  Oluşturulma Tarihi: $(date '+%Y-%m-%d %H:%M:%S')"
    echo "═══════════════════════════════════════════════════════════════"
    echo ""
    echo "DİSK KULLANIMI:"
    echo "───────────────────────────────────────────────────────────────"
    df -h
    echo ""
    echo "KULLANICI BAZLI KULLANIM:"
    echo "───────────────────────────────────────────────────────────────"
    for user_dir in /home/*; do
        if [ -d "$user_dir" ]; then
            echo "$(basename "$user_dir"): $(du -sh "$user_dir" 2>/dev/null | cut -f1)"
        fi
    done
    echo ""
    echo "DOSYA TÜRÜ BAZLI SAYILAR:"
    echo "───────────────────────────────────────────────────────────────"
    echo "Yedek Dosyaları (.tar.gz backup-*): $(find /home/* -name 'backup-*.tar.gz' -type f 2>/dev/null | wc -l)"
    echo "Log Dosyaları (.gz): $(find /home/* -name '*.gz' -type f 2>/dev/null | wc -l)"
    echo "Zip Dosyaları: $(find /home/* -name '*.zip' -type f 2>/dev/null | wc -l)"
    echo "Rar Dosyaları: $(find /home/* -name '*.rar' -type f 2>/dev/null | wc -l)"
    echo "MP3 Dosyaları: $(find /home/* -name '*.mp3' -type f 2>/dev/null | wc -l)"
    echo "MP4 Dosyaları: $(find /home/* -name '*.mp4' -type f 2>/dev/null | wc -l)"
    echo "EXE Dosyaları: $(find /home/* -name '*.exe' -type f 2>/dev/null | wc -l)"
    echo ""
    echo "EN BÜYÜK 20 DOSYA:"
    echo "───────────────────────────────────────────────────────────────"
    find /home/* -type f -exec du -h {} + 2>/dev/null | sort -rh | head -20
    echo ""
    echo "BOŞ DİZİN SAYISI:"
    echo "───────────────────────────────────────────────────────────────"
    echo "$(find /home/* -type d -empty 2>/dev/null | wc -l) boş dizin bulundu"
}

# İstatistik raporu (spinner ile)
generate_statistics() {
    clear
    echo -e "${BLUE}${BOLD}  İSTATİSTİK RAPORU OLUŞTURMA${NC}"
    echo -e "${BLUE}  ────────────────────────────────────────────────────────────${NC}"
    echo ""

    local report_file="/root/temizlikci-rapor-$(date +%Y%m%d_%H%M%S).txt"

    run_spinner "Rapor oluşturuluyor" "$report_file" stats_report

    echo -e "${GREEN}${BOLD}✓ Rapor oluşturuldu!${NC}"
    echo -e "${CYAN}Rapor dosyası:${NC} $report_file"
    echo ""
    cat "$report_file"
    echo ""
    read -p "Devam etmek için Enter'a basın..."
}

# Kullanıcı bazlı disk kullanımı (spinner ile)
user_disk_usage() {
    clear
    echo -e "${BLUE}${BOLD}  KULLANICI BAZLI DİSK KULLANIMI${NC}"
    echo -e "${BLUE}  ────────────────────────────────────────────────────────────${NC}"
    echo ""

    echo -e "${BLUE}Kullanıcı Dizin Boyutları:${NC}"
    echo ""
    local tmp
    tmp=$(mktemp)
    run_spinner "Kullanıcı disk kullanımı hesaplanıyor" "$tmp" bash -c 'for d in /home/*; do [ -d "$d" ] && printf "%-20s %15s %15s\n" "$(basename "$d")" "$(du -sh "$d" 2>/dev/null | cut -f1)" "$(find "$d" -type f 2>/dev/null | wc -l)"; done'

    printf "%-20s %15s %15s\n" "Kullanıcı" "Boyut" "Dosya Sayısı"
    echo "───────────────────────────────────────────────────────────────"
    sort -k2 -hr "$tmp"
    rm -f "$tmp"

    echo ""
    read -p "Devam etmek için Enter'a basın..."
}

# Ana döngü
main() {
    while true; do
        show_banner
        show_menu
        echo -ne "${CYAN}${BOLD}Seçiminiz: ${NC}"
        read -r secenek

        case $secenek in
            0)
                update_script
                ;;
            1)
                clean_files "backup" "backup-*.tar.gz" "YEDEK DOSYALARI TEMİZLEME"
                ;;
            2)
                clean_files "logs" "*.gz" "LOG DOSYALARI TEMİZLEME"
                ;;
            3)
                clean_files "archive" "*.tar.gz *.gz *.zip *.rar" "SIKIŞTIRILMIŞ DOSYALAR TEMİZLEME"
                ;;
            4)
                clean_files "media" "*.mp3 *.mp4 *.flv *.avi *.wmv *.dat *.swf" "SES VE VİDEO DOSYALARI TEMİZLEME"
                ;;
            5)
                clean_files "programs" "*.exe *.bat *.psd *.cdr" "PROGRAM DOSYALARI TEMİZLEME"
                ;;
            6)
                clean_by_size
                ;;
            7)
                clean_by_date
                ;;
            10)
                clean_files "all" "backup-*.tar.gz *.gz *.tar.gz *.zip *.rar *.mp3 *.mp4 *.flv *.avi *.wmv *.dat *.exe *.bat *.psd *.cdr *.swf *.wpress" "TÜM GEREKSİZ DOSYALARI TEMİZLEME"
                ;;
            11)
                setup_cron
                ;;
            12)
                view_logs
                ;;
            13)
                find_largest_files
                ;;
            14)
                clean_empty_dirs
                ;;
            15)
                dry_run_mode
                ;;
            16)
                clean_by_user
                ;;
            20)
                show_disk_info
                ;;
            21)
                show_cpu_info
                ;;
            22)
                show_ram_info
                ;;
            23)
                show_resource_usage
                ;;
            24)
                disk_usage_analysis
                ;;
            25)
                generate_statistics
                ;;
            26)
                user_disk_usage
                ;;
            99)
                clear
                echo -e "${GREEN}${BOLD}Çıkılıyor...${NC}"
                echo -e "${CYAN}İyi günler!${NC}"
                exit 0
                ;;
            *)
                echo ""
                echo -e "${RED}${BOLD}✗ Hatalı bir numara girdiniz!${NC}"
                sleep 2
                ;;
        esac
    done
}

# Script başlatılıyor
main
