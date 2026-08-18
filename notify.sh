#!/bin/bash
# Уведомление macOS со звуком.
#   - звук меняется при каждом вызове (по кругу, все системные из /System/Library/Sounds);
#   - уведомление висит, пока по нему не кликнут;
#   - клик закрывает уведомление и активирует приложение, из которого скрипт был
#     вызван (Terminal, iTerm, Android Studio, VS Code и т.д.).
#
# Использование: notify.sh "текст" ["заголовок"] ["звук"]
#   $3 задан    -> используется именно этот звук (позиция перебора не сдвигается)
#   $3 не задан -> берётся следующий звук из круга
#
# Переменные окружения:
#   NOTIFY_ACTIVATE -- bundle id приложения, которое активировать по клику
#                      (перекрывает автоопределение; пустая строка отключает)

SOUNDS_DIR="/System/Library/Sounds"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/claude-notify"
STATE_FILE="$STATE_DIR/sound-index"
LOCK_DIR="$STATE_FILE.lock"
CLAUDE_NOTIFY="$HOME/Applications/ClaudeNotify.app/Contents/MacOS/ClaudeNotify"

message="$1"
title="${2:-Claude Code}"
requested_sound="$3"

if [ -z "$message" ]; then
    echo "notify.sh: нужен текст уведомления" >&2
    exit 2
fi
mkdir -p "$STATE_DIR"

# ---------------------------------------------------------------- звуки ----
sounds=()
while IFS= read -r f; do
    sounds+=("$(basename "$f" .aiff)")
done < <(find "$SOUNDS_DIR" -maxdepth 1 -name '*.aiff' 2>/dev/null | sort)

sound_exists() {
    local s
    for s in "${sounds[@]}"; do
        [ "$s" = "$1" ] && return 0
    done
    return 1
}

release_lock() { rmdir "$LOCK_DIR" 2>/dev/null; }

# Следующий звук из круга. Чтение и запись индекса идут под блокировкой, иначе
# два параллельных вызова получат один и тот же звук.
next_sound() {
    local tries=0 idx=0
    while [ "$tries" -lt 50 ] && ! mkdir "$LOCK_DIR" 2>/dev/null; do
        # лок старше минуты считаем протухшим
        if [ -z "$(find "$LOCK_DIR" -maxdepth 0 -mmin -1 2>/dev/null)" ]; then
            rmdir "$LOCK_DIR" 2>/dev/null
            continue
        fi
        sleep 0.1
        tries=$((tries + 1))
    done
    trap release_lock EXIT

    [ -f "$STATE_FILE" ] && idx=$(cat "$STATE_FILE" 2>/dev/null)
    case "$idx" in ''|*[!0-9]*) idx=0 ;; esac
    idx=$((idx % ${#sounds[@]}))
    printf '%s\n' $(((idx + 1) % ${#sounds[@]})) > "$STATE_FILE"

    release_lock
    trap - EXIT
    printf '%s\n' "${sounds[$idx]}"
}

if [ ${#sounds[@]} -eq 0 ]; then
    sound="${requested_sound:-Glass}"
elif [ -n "$requested_sound" ]; then
    if sound_exists "$requested_sound"; then
        sound="$requested_sound"
    else
        echo "notify.sh: звука \"$requested_sound\" нет, беру следующий из круга" >&2
        sound=$(next_sound)
    fi
else
    sound=$(next_sound)
fi

# ------------------------------------------------- приложение для клика ----
# Идём вверх по дереву процессов до первого исполняемого файла внутри .app и
# берём самый внешний бандл (у VS Code / Electron вложены .app-хелперы).
detect_app() {
    local pid="$PPID" depth=0 path
    while [ -n "$pid" ] && [ "$pid" -gt 1 ] && [ "$depth" -lt 25 ]; do
        path=$(ps -o comm= -p "$pid" 2>/dev/null)
        case "$path" in
            *.app/Contents/MacOS/*)
                printf '%s\n' "${path%%.app/*}.app"
                return 0
                ;;
        esac
        pid=$(ps -o ppid= -p "$pid" 2>/dev/null | tr -d ' ')
        depth=$((depth + 1))
    done
    return 1
}

bundle_id_of() {
    [ -n "$1" ] || return 1
    /usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$1/Contents/Info.plist" 2>/dev/null
}

if [ -n "${NOTIFY_ACTIVATE+set}" ]; then
    activate="$NOTIFY_ACTIVATE"          # явное переопределение, в том числе пустое
else
    app=$(detect_app)
    activate=$(bundle_id_of "$app")
    if [ -z "$activate" ]; then
        case "$TERM_PROGRAM" in
            Apple_Terminal) activate="com.apple.Terminal" ;;
            iTerm.app)      activate="com.googlecode.iterm2" ;;
            vscode)         activate="com.microsoft.VSCode" ;;
            ghostty)        activate="com.mitchellh.ghostty" ;;
            WarpTerminal)   activate="dev.warp.Warp-Stable" ;;
            Hyper)          activate="co.zeit.hyper" ;;
        esac
    fi
fi

# --------------------------------------------------------------- показ -----
# Звук играем сами: галка «Воспроизводить звук для уведомлений» в системных
# настройках может быть выключена, а afplay от неё не зависит.
if [ -f "$SOUNDS_DIR/$sound.aiff" ]; then
    afplay "$SOUNDS_DIR/$sound.aiff" >/dev/null 2>&1 &
fi

# ClaudeNotify -- свой бандл на UNUserNotificationCenter (исходник рядом, в
# ClaudeNotify/, ставится через install.sh). Нужен потому, что terminal-notifier
# сидит на устаревшем NSUserNotification и на macOS 14 уведомления не показывает,
# а osascript не умеет по клику активировать чужое приложение.
if [ -x "$CLAUDE_NOTIFY" ]; then
    args=(--message "$message" --title "$title")
    [ -n "$activate" ] && args+=(--activate "$activate")
    "$CLAUDE_NOTIFY" "${args[@]}"
    rc=$?
else
    echo "notify.sh: ClaudeNotify.app не установлен, запусти $(dirname "$0")/install.sh; показываю через osascript (клик ничего не откроет)" >&2
    rc=1
fi

if [ "$rc" -ne 0 ]; then
    # Запасной путь: клик поднимет Script Editor, зато текст с кавычками не
    # ломается -- строки уходят аргументами, а не подстановкой в исходник.
    osascript - "$message" "$title" <<'APPLESCRIPT'
on run argv
    display notification (item 1 of argv) with title (item 2 of argv)
end run
APPLESCRIPT
fi

if [ -n "$activate" ]; then
    echo "🔔 $sound -> ${app:-$activate}"
else
    echo "🔔 $sound"
fi
