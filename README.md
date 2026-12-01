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
