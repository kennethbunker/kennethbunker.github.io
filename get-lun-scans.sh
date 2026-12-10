#!/bin/bash
# Download the 28 missing LUN page scans into img/lun/
#
# Run this from your own Terminal (not Cowork), because Cowork's network
# proxy blocks images.lun.com.
#
#   cd ~/Library/CloudStorage/Dropbox/GitHub/kennethbunker.github.io
#   bash get-lun-scans.sh
#
# For each date it sweeps the edition page by page, looks for the column
# headline in that page's HTML, and when it matches downloads the full-size
# page scan and converts it to img/lun/YYYYMMDD.jpeg.

set -u
export LC_CTYPE=C

OUT="img/lun"
MAXPAGE=40
UA="Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36"
MONTHS=(ene jan feb feb mar mar abr apr may may jun jun jul jul ago aug sep sep oct oct nov nov dic dec)

mkdir -p "$OUT"
[ -d "$OUT" ] || { echo "Run this from the repo root (img/lun not found)."; exit 1; }

# date|headline
ITEMS=(
"20251118|El elemento Carter"
"20250323|¿Un outsider?"
"20250225|Inconsistencia sistémica"
"20250115|Los aprendices"
"20240517|Desestabilizar para avanzar"
"20221029|El proceso constituyente al congelador"
"20220625|Scanner"
"20220530|El trecho final"
"20220430|Los caminos a la nueva Constitución"
"20220420|Fuera de control"
"20211221|Diez temas de la elección"
"20210916|Una cuerda delicada"
"20210516|Llegar a acuerdos"
"20210506|La estrategia de Yasna"
"20191019|La teoría del iceberg"
"20191011|La falla de San Ramón"
"20190328|Mucho ruido pocas nueces"
"20190313|Whatsapp"
"20181125|Costo político"
"20181019|La astuta"
"20181016|Hay que pedir la renuncia"
"20181002|Fallo de la Haya"
"20180917|El ascenso de los evangélicos"
"20180516|Fin al chipe libre"
"20180403|Mejor ser panelista que político"
"20180328|Adónde va ese tuiteo"
"20180122|Posverdad y el Banco Mundial"
"20180102|Los tres gabinetes de Piñera"
)

mon_en () { # 01 -> jan
  case "$1" in
    01) echo jan;; 02) echo feb;; 03) echo mar;; 04) echo apr;;
    05) echo may;; 06) echo jun;; 07) echo jul;; 08) echo aug;;
    09) echo sep;; 10) echo oct;; 11) echo nov;; 12) echo dec;;
  esac
}

# strip accents and lowercase, so headline matching survives encoding differences.
# LC_ALL=C keeps BSD tr/sed from choking on UTF-8 bytes.
norm () {
  local s
  s=$(printf '%s' "$1" | iconv -f UTF-8 -t ASCII//TRANSLIT 2>/dev/null) || s="$1"
  [ -z "$s" ] && s="$1"
  printf '%s' "$s" | LC_ALL=C tr '[:upper:]' '[:lower:]' \
    | LC_ALL=C tr -c 'a-z0-9' ' ' | LC_ALL=C tr -s ' '
}

FOUND=0; MISSED=0; MISSING_LIST=""

for item in "${ITEMS[@]}"; do
  D="${item%%|*}"; TITLE="${item#*|}"
  Y="${D:0:4}"; M="${D:4:2}"; DD="${D:6:2}"
  ISO="$Y-$M-$DD"; MON=$(mon_en "$M")
  NT=$(norm "$TITLE")
  KEY=$(printf '%s' "$NT" | cut -c1-24)   # first chars are enough to match
  KEY=$(printf '%s' "$KEY" | LC_ALL=C sed 's/ *$//')
  if [ ${#KEY} -lt 6 ]; then KEY="$NT"; fi

  if [ -f "$OUT/$D.jpeg" ]; then echo "skip  $D  already have it"; continue; fi

  echo "scan  $D  $TITLE"
  HIT=""
  for ((P=1; P<=MAXPAGE; P++)); do
    HTML=$(curl -sS -m 25 -A "$UA" \
      "https://www.lun.com/Pages/NewsDetail.aspx?dt=$ISO&EsAviso=0&PaginaId=$P&bodyid=0" 2>/dev/null)
    [ -z "$HTML" ] && continue
    # once past the last page the edition stops naming itself
    PT=$(printf '%s' "$HTML" | LC_ALL=C sed 's/<[^>]*>/ /g')
    if printf '%s' "$(norm "$PT")" | LC_ALL=C grep -qF "$KEY"; then HIT=$P; break; fi
  done

  if [ -z "$HIT" ]; then
    echo "      not found in pages 1-$MAXPAGE"
    MISSED=$((MISSED+1)); MISSING_LIST="$MISSING_LIST $D"
    continue
  fi

  echo "      page $HIT, downloading"
  BASE="https://images.lun.com/lunservercontents/NewsPaperPages/$Y/$MON/$DD"
  OK=0
  for EXT in webp jpg png; do
    if curl -fsS -m 60 -A "$UA" -o "/tmp/lun_$D.$EXT" "$BASE/p_${ISO}_pag${HIT}.$EXT" 2>/dev/null; then
      if sips -s format jpeg -s formatOptions 86 "/tmp/lun_$D.$EXT" --out "$OUT/$D.jpeg" >/dev/null 2>&1; then
        OK=1
      else
        cp "/tmp/lun_$D.$EXT" "$OUT/$D.$EXT"   # keep the original if sips can't convert
        OK=1
        echo "      sips could not convert, kept $OUT/$D.$EXT"
      fi
      rm -f "/tmp/lun_$D.$EXT"
      break
    fi
  done

  if [ "$OK" = 1 ]; then
    echo "      saved $OUT/$D.jpeg"
    FOUND=$((FOUND+1))
  else
    echo "      image download failed"
    MISSED=$((MISSED+1)); MISSING_LIST="$MISSING_LIST $D"
  fi
  sleep 1
done

echo
echo "-----------------------------------------"
echo "downloaded: $FOUND    still missing: $MISSED"
[ -n "$MISSING_LIST" ] && echo "missing dates:$MISSING_LIST"
echo
echo "Now tell Claude it finished and it will relink those entries to the scans."
