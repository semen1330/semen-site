#!/usr/bin/env bash
# check-site.sh — проверка статического сайта перед публикацией.
#
# Windows: запускать через Git Bash, например:
#   & 'C:\Program Files\Git\bin\bash.exe' ./check-site.sh
#
# Что проверяет:
#   1. Заглушки __NAME__ и TODO в html/css/js и похожих файлах.
#   2. Картинки тяжелее 300 КБ.
#   3. Битые ссылки: внешние — через curl, локальные — по файлам и якорям.
#   4. Наличие 404.html и favicon.
#
# Использование:
#   ./check-site.sh [папка] [--strict] [--no-external]
#
# По умолчанию проверяется текущая папка. Папки .git, node_modules, tmp,
# template и assets-old пропускаются: в template заглушки лежат намеренно.
# Код возврата: 0 — чисто, 1 — есть ошибки, 2 — неверные аргументы.

set -u

VERSION="1.0"
STRICT=0
CHECK_EXTERNAL=1
TIMEOUT="${CHECK_SITE_TIMEOUT:-15}"
CURL_UA="Mozilla/5.0 (compatible; check-site/1.0)"
ROOT_ARG=""

usage() {
    cat <<'EOF'
check-site.sh — проверка статического сайта

Использование:
  ./check-site.sh [папка] [--strict] [--no-external]

  папка          что проверять (по умолчанию текущая)
  --strict       считать предупреждения ошибками
  --no-external  не проверять внешние ссылки через curl
  -h, --help     эта справка

Переменные:
  CHECK_SITE_TIMEOUT=15  таймаут curl на одну ссылку, секунды
  NO_COLOR=1             отключить цвета

Проверяются: __NAME__, TODO, картинки > 300 КБ, битые ссылки,
404.html и favicon.
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        --strict) STRICT=1 ;;
        --no-external) CHECK_EXTERNAL=0 ;;
        -h|--help) usage; exit 0 ;;
        --) shift; break ;;
        -*)
            printf 'Неизвестный параметр: %s\n\n' "$1" >&2
            usage >&2
            exit 2
            ;;
        *)
            if [ -n "$ROOT_ARG" ]; then
                printf 'Лишний аргумент: %s\n\n' "$1" >&2
                usage >&2
                exit 2
            fi
            ROOT_ARG="$1"
            ;;
    esac
    shift
done

# Всё после -- считаем папкой, если она ещё не задана.
if [ $# -gt 0 ] && [ -z "$ROOT_ARG" ]; then
    ROOT_ARG="$1"
fi

ROOT="${ROOT_ARG:-.}"

# Путь вида C:\site из PowerShell переводим в /c/site для Git Bash.
if [[ "$ROOT" =~ ^[A-Za-z]:[\\/] ]] && command -v cygpath >/dev/null 2>&1; then
    # cygpath не понимает обратные слэши — сначала заменяем их на прямые.
    ROOT="${ROOT//\\//}"
    ROOT="$(cygpath -u "$ROOT")"
fi

if [ ! -d "$ROOT" ]; then
    printf 'Папка не найдена: %s\n' "$ROOT" >&2
    exit 2
fi

cd "$ROOT" || exit 2
ROOT="$(pwd -P)"

case "$TIMEOUT" in
    ''|*[!0-9]*) TIMEOUT=15 ;;
esac

if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
    C_RED=$'\033[31m'
    C_GREEN=$'\033[32m'
    C_YELLOW=$'\033[33m'
    C_DIM=$'\033[2m'
    C_OFF=$'\033[0m'
else
    C_RED=''
    C_GREEN=''
    C_YELLOW=''
    C_DIM=''
    C_OFF=''
fi

errors=0
warnings=0

ok()   { printf '  %s[OK]%s   %s\n'   "$C_GREEN" "$C_OFF" "$*"; }
fail() { errors=$((errors + 1)); printf '  %s[FAIL]%s %s\n' "$C_RED" "$C_OFF" "$*"; }
warn() { warnings=$((warnings + 1)); printf '  %s[WARN]%s %s\n' "$C_YELLOW" "$C_OFF" "$*"; }

# Нормализация пути: realpath есть в Git Bash и Linux; на macOS — запасной вариант.
normalize_path() {
    if command -v realpath >/dev/null 2>&1; then
        realpath -m -- "$1"
        return
    fi
    local dir base
    dir=$(dirname -- "$1")
    base=$(basename -- "$1")
    (cd -- "$dir" 2>/dev/null && printf '%s/%s\n' "$(pwd -P)" "$base") || printf '%s\n' "$1"
}

# Убираем HTML-комментарии, чтобы примеры вида <img src="..."> в подсказках
# не считались настоящими ссылками. Многострочные комментарии тоже.
strip_html_comments() {
    awk '
        {
            line = $0
            out = ""
            while (length(line) > 0) {
                if (in_comment) {
                    p = index(line, "-->")
                    if (p == 0) { line = ""; break }
                    line = substr(line, p + 3)
                    in_comment = 0
                } else {
                    p = index(line, "<!--")
                    if (p == 0) { out = out line; line = ""; break }
                    out = out substr(line, 1, p - 1)
                    line = substr(line, p + 4)
                    in_comment = 1
                }
            }
            if (out != "") print out
        }
    ' "$1"
}

for tool in grep find; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        printf 'Не найдена утилита: %s\n' "$tool" >&2
        exit 2
    fi
done

printf '%s\n' "check-site.sh $VERSION — проверка сайта"
printf 'Папка: %s\n' "$ROOT"

# ---------------------------------------------------------------------------
# 1. Заглушки
# ---------------------------------------------------------------------------
printf '\n[1/4] Заглушки __NAME__ и TODO\n'

PLACEHOLDER_INCLUDES=(
    --include='*.html' --include='*.htm' --include='*.css'
    --include='*.js' --include='*.mjs' --include='*.json'
    --include='*.svg' --include='*.xml' --include='*.php'
    --include='*.twig' --include='*.vue' --include='*.jsx' --include='*.tsx'
)
PLACEHOLDER_EXCLUDES=(
    --exclude-dir=.git --exclude-dir=node_modules --exclude-dir=tmp
    --exclude-dir=template --exclude-dir=assets-old
)

placeholder_hits=$(
    grep -RInE --binary-files=without-match \
        "${PLACEHOLDER_INCLUDES[@]}" \
        "${PLACEHOLDER_EXCLUDES[@]}" \
        '__NAME__|(^|[^[:alnum:]_])TODO([^[:alnum:]_]|$)' . 2>/dev/null || true
)

if [ -z "$placeholder_hits" ]; then
    ok 'заглушек нет'
else
    while IFS= read -r hit; do
        [ -n "$hit" ] || continue
        hit="${hit#./}"
        fail "заглушка: $hit"
    done <<< "$placeholder_hits"
fi

# ---------------------------------------------------------------------------
# 2. Тяжёлые картинки
# ---------------------------------------------------------------------------
printf '\n[2/4] Картинки больше 300 КБ\n'

PRUNE=( -name .git -o -name node_modules -o -name tmp -o -name template -o -name assets-old )
IMAGE_NAMES=(
    -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg'
    -o -iname '*.webp' -o -iname '*.gif' -o -iname '*.bmp'
    -o -iname '*.tif' -o -iname '*.tiff' -o -iname '*.avif'
    -o -iname '*.svg' -o -iname '*.ico'
)

image_count=0
heavy_count=0
while IFS= read -r -d '' image; do
    size=$(wc -c < "$image" | tr -d '[:space:]')
    [ -n "$size" ] || continue
    image_count=$((image_count + 1))
    if [ "$size" -gt 307200 ]; then
        rel="${image#./}"
        kb=$(( (size + 1023) / 1024 ))
        heavy_count=$((heavy_count + 1))
        warn "картинка $rel — ${kb} КБ"
    fi
done < <(find . \( "${PRUNE[@]}" \) -prune -o -type f \( "${IMAGE_NAMES[@]}" \) -print0)

if [ "$image_count" -eq 0 ]; then
    ok 'картинок нет'
elif [ "$heavy_count" -eq 0 ]; then
    ok "картинок: $image_count, тяжёлых нет"
fi

# ---------------------------------------------------------------------------
# 3. Ссылки
# ---------------------------------------------------------------------------
printf '\n[3/4] Ссылки\n'

if [ "$CHECK_EXTERNAL" -eq 1 ] && ! command -v curl >/dev/null 2>&1; then
    warn 'curl не найден — внешние ссылки пропущены'
    CHECK_EXTERNAL=0
fi

html_files=()
while IFS= read -r file; do
    [ -n "$file" ] && html_files+=("$file")
done < <(find . \( "${PRUNE[@]}" \) -prune -o -type f \( -iname '*.html' -o -iname '*.htm' \) -print)

if [ ${#html_files[@]} -eq 0 ]; then
    warn 'HTML-файлов нет — ссылки проверять негде'
else
    declare -A seen=()
    links_checked=0
    links_broken=0

    # Атрибут вместе с кавычками: href="..." или src='...'.
    ATTR_RE="(^|[[:space:]])(href|src)[[:space:]]*=[[:space:]]*[\"'][^\"']*[\"']"

    for file in "${html_files[@]}"; do
        while IFS= read -r attr; do
            [ -n "$attr" ] || continue
            url="${attr#*=}"
            url=$(printf '%s' "$url" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')

            case "$url" in
                \"*\") url="${url:1:${#url}-2}" ;;
                \'*\') url="${url:1:${#url}-2}" ;;
            esac
            url=$(printf '%s' "$url" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')

            url="${url//&amp;/&}"
            url="${url//&#38;/&}"

            [ -n "$url" ] || continue

            url_lc=$(printf '%s' "$url" | tr '[:upper:]' '[:lower:]')
            case "$url_lc" in
                '#'|mailto:*|tel:*|javascript:*|data:*|blob:*|sms:*|ftp:*|file:*) continue ;;
            esac

            # Один и тот же относительный URL из разных файлов может вести
            # в разные места, поэтому ключ — файл + ссылка.
            seen_key="$file|$url"
            if [ -n "${seen[$seen_key]:-}" ]; then
                continue
            fi
            seen[$seen_key]=1

            # Протокол-относительная ссылка //example.com/page.
            case "$url" in
                //*)
                    url="https:$url"
                    url_lc=$(printf '%s' "$url" | tr '[:upper:]' '[:lower:]')
                    ;;
            esac

            if [[ "$url_lc" == http://* || "$url_lc" == https://* ]]; then
                [ "$CHECK_EXTERNAL" -eq 1 ] || continue
                links_checked=$((links_checked + 1))

                curl_url="${url%%#*}"
                code=$(curl -sS -L --max-time "$TIMEOUT" --connect-timeout 5 \
                    -A "$CURL_UA" -o /dev/null -w '%{http_code}' \
                    "$curl_url" 2>/dev/null) || code="000"

                case "$code" in
                    2??|3??) ;;
                    000)
                        links_broken=$((links_broken + 1))
                        fail "ссылка $file → $url — нет соединения"
                        ;;
                    *)
                        links_broken=$((links_broken + 1))
                        fail "ссылка $file → $url — HTTP $code"
                        ;;
                esac
                continue
            fi

            links_checked=$((links_checked + 1))

            # Локальная ссылка: отделяем #якорь и ?параметры.
            fragment=""
            case "$url" in
                *\#*) fragment="${url#*#}" ;;
            esac
            link="${url%%#*}"
            case "$link" in
                *\?*) link="${link%%\?*}" ;;
            esac
            link="${link//%20/ }"

            if [ -z "$link" ]; then
                target="$file"
            elif [[ "$link" == /* ]]; then
                target="$ROOT$link"
            else
                target="$(dirname -- "$file")/$link"
            fi
            target=$(normalize_path "$target")

            anchor_file="$target"
            if [ -d "$target" ]; then
                if [ -f "$target/index.html" ]; then
                    anchor_file="$target/index.html"
                else
                    links_broken=$((links_broken + 1))
                    fail "ссылка $file → $url — каталог без index.html"
                    continue
                fi
            elif [ -f "$target" ]; then
                anchor_file="$target"
            else
                links_broken=$((links_broken + 1))
                fail "ссылка $file → $url — файл не найден"
                continue
            fi

            if [ -n "$fragment" ]; then
                case "$anchor_file" in
                    *.html|*.htm|*.HTML|*.HTM) ;;
                    *) continue ;;
                esac

                anchor_found=0
                if grep -qF "id=\"$fragment\"" "$anchor_file" 2>/dev/null ||
                   grep -qF "id='$fragment'" "$anchor_file" 2>/dev/null ||
                   grep -qF "name=\"$fragment\"" "$anchor_file" 2>/dev/null ||
                   grep -qF "name='$fragment'" "$anchor_file" 2>/dev/null; then
                    anchor_found=1
                fi

                if [ "$anchor_found" -eq 0 ]; then
                    links_broken=$((links_broken + 1))
                    fail "ссылка $file → $url — якорь #$fragment не найден"
                fi
            fi
        done < <(strip_html_comments "$file" | grep -oiE "$ATTR_RE" 2>/dev/null || true)
    done

    if [ "$links_broken" -eq 0 ]; then
        ok "ссылок проверено: $links_checked, битых нет"
    else
        printf '  %sПроверено ссылок: %d, битых: %d%s\n' "$C_DIM" "$links_checked" "$links_broken" "$C_OFF"
    fi
fi

# ---------------------------------------------------------------------------
# 4. 404 и favicon
# ---------------------------------------------------------------------------
printf '\n[4/4] 404.html и favicon\n'

if [ -f 404.html ]; then
    ok '404.html на месте'
else
    fail '404.html не найден в корне'
fi

favicon=""
for name in favicon.ico favicon.png favicon.svg; do
    if [ -f "$name" ]; then
        favicon="$name"
        break
    fi
done

if [ -n "$favicon" ]; then
    ok "favicon: $favicon"
elif [ -f index.html ] && grep -qiE '<link[^>]+rel=[^>]*icon' index.html; then
    ok 'favicon подключён через <link rel="icon">'
else
    fail 'favicon не найден: положи favicon.ico/png/svg в корень или добавь <link rel="icon">'
fi

# ---------------------------------------------------------------------------
# Итог
# ---------------------------------------------------------------------------
printf '\nИтог: ошибок — %d, предупреждений — %d\n' "$errors" "$warnings"

if [ "$errors" -gt 0 ]; then
    printf '%sЕсть ошибки — сайт публиковать рано.%s\n' "$C_RED" "$C_OFF"
    exit 1
fi

if [ "$warnings" -gt 0 ] && [ "$STRICT" -eq 1 ]; then
    printf '%sПредупреждения, а включён --strict.%s\n' "$C_YELLOW" "$C_OFF"
    exit 1
fi

printf '%sПроверка пройдена.%s\n' "$C_GREEN" "$C_OFF"
exit 0
