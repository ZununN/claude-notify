# claude-notify

Скилл для [Claude Code](https://claude.com/claude-code): по триггеру `call me` / `уведоми меня`
в конце запроса Claude присылает macOS-уведомление о результате задачи.

- уведомление со звуком (звук каждый раз новый, по кругу из системных);
- **висит, пока по нему не кликнут** (стиль Alerts);
- **клик закрывает уведомление и открывает то, откуда Claude был запущен**: Terminal, iTerm,
  встроенный терминал Android Studio / VS Code и т.д.

Внутри — маленькое Swift-приложение `ClaudeNotify.app` на `UNUserNotificationCenter`
(без зависимостей, ставится в `~/Applications`). Оно нужно потому, что `terminal-notifier` на
macOS 14+ уведомлений не показывает, а `osascript display notification` не умеет по клику
активировать чужое приложение.

Требования: macOS 12+, Xcode Command Line Tools (`swiftc`).

## Установка

```bash
git clone https://github.com/ZununN/claude-notify.git ~/.claude/skills/notify
bash ~/.claude/skills/notify/install.sh
```

`install.sh` собирает и ставит `ClaudeNotify.app`, затем macOS покажет системный диалог
«Claude Code хочет присылать уведомления» — нажми **Разрешить**. Если случайно нажать
«Не разрешать», включи вручную: Системные настройки → Уведомления → Claude Code.

Затем `install.sh` откроет настройки уведомлений «Claude Code» — выбери стиль
**Предупреждения** (Alerts), иначе уведомление будет баннером и пропадёт само через несколько
секунд. macOS 14 не даёт задать этот стиль из приложения, поэтому шаг ручной, один раз.

Если репозиторий лежит в другом месте — сделай символическую ссылку:
`ln -s /path/to/claude-notify ~/.claude/skills/notify`.

## Использование без Claude

```bash
~/.claude/skills/notify/notify.sh "Сборка прошла" ["Заголовок"] ["Glass"]
NOTIFY_ACTIVATE=com.apple.Safari ~/.claude/skills/notify/notify.sh "Открой Safari по клику"
NOTIFY_ACTIVATE= ~/.claude/skills/notify/notify.sh "Ничего не открывать"
```

## Что где

| Файл | Зачем |
|---|---|
| `SKILL.md` | описание скилла для Claude Code (триггеры, как звать) |
| `notify.sh` | звук + определение вызвавшего приложения + вызов `ClaudeNotify` |
| `ClaudeNotify/main.swift`, `Info.plist` | само уведомление и обработка клика |
| `install.sh` | сборка, установка в `~/Applications`, запрос разрешения |

Секция `call tg` в `SKILL.md` — отправка в Telegram через MCP, под мой контакт; при использовании
поправь или удали.
