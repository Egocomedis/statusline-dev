# statusline-dev

Кастомний statusline для Claude Code: модель, прогрес-бар контексту (зайнято/розмір вікна),
ліміти (5h/7d), токени in/out за сесію та за весь час, кеш write/read.

Токени сесії рахуються точно з транскрипту сесії (`transcript_path`, разом із сабагентами),
по унікальних `message.id`; перераховуються лише коли транскрипт виріс. «За весь час» —
сума приростів по сесіях у `~/.claude/token_stats.json` (під `flock`; битий/порожній файл
відновлюється сам, стара копія зберігається як `token_stats.json.broken`).

Кольори truecolor, безпечні для дальтоніків: синій (<50%) → помаранчевий (50–79%) → малиновий (≥80%).
Вимкнути: `STATUSLINE_NO_COLOR=1`.

Потрібні: `bash`, `jq` (1.6+), `flock`, GNU `date`.

Встановлений як `~/.claude/statusline.sh`, підключений через `~/.claude/settings.json`:

```json
"statusLine": { "type": "command", "command": "~/.claude/statusline.sh" }
```

Копія тут — робоча версія проєкту; після правок у `~/.claude/statusline.sh`
переносити зміни сюди й комітити.

## Термінал: Ghostty

`ghostty/config` — рідний вигляд GNOME (libadwaita: заголовок, кнопки, вкладки з «+»),
та сама паперова палітра, JetBrains Mono 13 (ставиться в `~/.local/share/fonts`), без лігатур.

```bash
mkdir -p ~/.config/ghostty && cp ghostty/config ~/.config/ghostty/config && ghostty +validate-config
./setup-gnome.sh          # GNOME: Ctrl+Alt+T, іконка в доку, термінал за замовчуванням → Ghostty
```

## На сервері (SSH)

Кольори й шрифт — локальні, від Ghostty, тож на сервері все виглядає так само.
У конфігу ввімкнено `ssh-terminfo`/`ssh-env`: Ghostty сам доставляє на сервер terminfo `xterm-ghostty`,
тож «unknown terminal type» не буде. На сервер:

```bash
scp statusline.sh user@host:~/.claude/statusline.sh   # там потрібні jq, flock (util-linux)
# у ~/.claude/settings.json на сервері:
# "statusLine": { "type": "command", "command": "~/.claude/statusline.sh" }
```
