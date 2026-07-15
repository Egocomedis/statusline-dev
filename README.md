# statusline-dev

Кастомный statusline для Claude Code: модель, прогресс-бар контекста, лимиты (5h/7d),
графики входящих/исходящих токенов за сессию и за всё время, кэш write/read.

Установлен как `~/.claude/statusline.sh`, подключён через `~/.claude/settings.json`:

```json
"statusLine": { "type": "command", "command": "~/.claude/statusline.sh" }
```

Копия здесь — рабочая версия проекта; после правок в `~/.claude/statusline.sh`
переносить изменения сюда и коммитить.
