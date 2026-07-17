# statusline-dev

Кастомний statusline для Claude Code: модель, прогрес-бар контексту, ліміти (5h/7d),
графіки вхідних/вихідних токенів за сесію та за весь час, кеш write/read.

Встановлений як `~/.claude/statusline.sh`, підключений через `~/.claude/settings.json`:

```json
"statusLine": { "type": "command", "command": "~/.claude/statusline.sh" }
```

Копія тут — робоча версія проєкту; після правок у `~/.claude/statusline.sh`
переносити зміни сюди й комітити.
