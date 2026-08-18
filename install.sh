#!/bin/bash
# Собирает ClaudeNotify.app из ClaudeNotify/ и ставит в ~/Applications,
# затем запрашивает у macOS разрешение на уведомления (появится системный
# диалог -- нажми «Разрешить»). Повторный запуск безопасен: пересобирает и
# переустанавливает бандл, разрешение спрашивает только если его ещё нет.
set -e

SRC="$(cd "$(dirname "$0")" && pwd)/ClaudeNotify"
APP="$HOME/Applications/ClaudeNotify.app"
BUILD="$(mktemp -d)"
trap 'rm -rf "$BUILD"' EXIT

chmod +x "$(dirname "$SRC")/notify.sh" "$0"   # после git clone права могут потеряться

command -v swiftc >/dev/null || { echo "нужен swiftc: xcode-select --install"; exit 1; }

echo "→ сборка"
swiftc -O -o "$BUILD/ClaudeNotify" "$SRC/main.swift" -framework AppKit -framework UserNotifications

echo "→ установка в $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$SRC/Info.plist" "$APP/Contents/Info.plist"
cp "$BUILD/ClaudeNotify" "$APP/Contents/MacOS/ClaudeNotify"
# Ad-hoc подпись: без неё Центр уведомлений не примет запрос разрешения.
codesign --force --sign - "$APP" >/dev/null
# Регистрируем бандл в LaunchServices, чтобы система знала, кого запускать по клику.
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP" 2>/dev/null || true

echo "→ разрешение на уведомления"
"$APP/Contents/MacOS/ClaudeNotify" --setup

# Стиль «Предупреждения» (уведомление висит до клика) macOS 14 сама из Info.plist
# не берёт -- его нужно один раз выбрать руками. Открываем нужную страницу.
echo "→ последний шаг: в открывшихся настройках выбери стиль «Предупреждения» (Alerts) для «Claude Code»"
open "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Contents/Info.plist")"
echo "готово: $(dirname "$SRC")/notify.sh \"текст\""
