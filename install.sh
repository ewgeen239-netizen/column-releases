#!/bin/bash
# Установка Column на Mac одной командой:
#   curl -fsSL https://raw.githubusercontent.com/ewgeen239-netizen/column-releases/main/install.sh | bash
#
# Что делает:
#   1. берёт описание последней версии (latest.json) из релизов этого репозитория;
#   2. скачивает zip и сверяет его SHA-512 с описанием;
#   3. ставит Column.app в /Applications (или ~/Applications, если нет прав);
#   4. снимает с приложения отметку «скачано из интернета», чтобы macOS не просила
#      подтверждать запуск (сборка не подписана сертификатом Apple Developer).
# Ничего, кроме Column.app, не трогает.
set -euo pipefail

REPO="ewgeen239-netizen/column-releases"
FEED="https://github.com/$REPO/releases/latest/download"
BUNDLE_ID="app.column.studio"

bold() { printf '\033[1m%s\033[0m\n' "$*"; }
fail() { printf '\033[31m✗ %s\033[0m\n' "$*" >&2; exit 1; }

[ "$(uname -s)" = "Darwin" ] || fail "Column работает только на macOS."
[ "$(uname -m)" = "arm64" ] || fail "Нужен Mac на Apple Silicon (M1 и новее)."
major=$(sw_vers -productVersion | cut -d. -f1)
[ "$major" -ge 12 ] || fail "Нужна macOS 12 Monterey или новее."

tmp=$(mktemp -d -t column-install)
trap 'rm -rf "$tmp"' EXIT

# пропала связь — пробуем заново, а не ждём бесконечно
bold "→ Ищу последнюю версию Column…"
curl -fsSL --connect-timeout 10 --max-time 30 --retry 3 --retry-all-errors -o "$tmp/latest.json" "$FEED/latest.json" || fail "Не получилось связаться с GitHub."
json() { /usr/bin/plutil -extract "$1" raw -o - "$tmp/latest.json"; }
[ "$(json bundleId)" = "$BUNDLE_ID" ] || fail "Странное описание версии."
version=$(json version)
url=$(json zip.url)
sum=$(json zip.sha512)
case "$url" in "https://github.com/$REPO/releases/download/"*) ;; *) fail "Чужой адрес файла." ;; esac

bold "→ Скачиваю Column ${version}…"
curl -fL --connect-timeout 10 --speed-limit 1000 --speed-time 30 --retry 3 --retry-all-errors --progress-bar -o "$tmp/column.zip" "$url" || fail "Загрузка оборвалась, попробуй ещё раз."
[ "$(shasum -a 512 "$tmp/column.zip" | cut -d' ' -f1)" = "$sum" ] || fail "Контрольная сумма не сходится — файл повреждён."

/usr/bin/ditto -x -k "$tmp/column.zip" "$tmp/app"
app="$tmp/app/Column.app"
[ -d "$app" ] || fail "В архиве нет Column.app."
[ "$(/usr/bin/plutil -extract CFBundleIdentifier raw -o - "$app/Contents/Info.plist")" = "$BUNDLE_ID" ] || fail "Архив собран не для Column."

dest="/Applications"
[ -w "$dest" ] || { dest="$HOME/Applications"; mkdir -p "$dest"; }

if pgrep -xq Column; then
  bold "→ Закрываю запущенный Column…"
  osascript -e 'tell application id "app.column.studio" to quit' >/dev/null 2>&1 || true
  for _ in $(seq 1 20); do pgrep -xq Column || break; sleep 0.5; done
fi

bold "→ Ставлю в ${dest}…"
rm -rf "$dest/Column.app"
/usr/bin/ditto "$app" "$dest/Column.app"
/usr/bin/xattr -dr com.apple.quarantine "$dest/Column.app" 2>/dev/null || true

printf '\033[32m✓ Column %s установлен.\033[0m Дальше он обновляется сам.\n' "$version"
open "$dest/Column.app"
