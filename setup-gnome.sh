#!/usr/bin/env bash
# Робить термінал основним у GNOME: Ctrl+Alt+T, іконка в доку замість Console/kitty, xdg-terminal.
# ./setup-gnome.sh            → Ghostty
# ./setup-gnome.sh kitty      → kitty
set -euo pipefail
case "${1:-ghostty}" in
  ghostty) DESK=com.mitchellh.ghostty.desktop; CMD=ghostty; NAME=Ghostty ;;
  kitty)   DESK=kitty.desktop;                 CMD=kitty;   NAME=Kitty ;;
  *) echo "невідомий термінал: $1 (ghostty|kitty)" >&2; exit 1 ;;
esac

# док: замінити інший термінал на наш, а якщо жодного нема — додати в кінець
fav=$(gsettings get org.gnome.shell favorite-apps)
if [[ $fav != *"$DESK"* ]]; then
  done_=0
  for old in com.mitchellh.ghostty.desktop kitty.desktop org.gnome.Console.desktop org.gnome.Terminal.desktop org.gnome.Ptyxis.desktop; do
    if [[ $fav == *"'$old'"* ]]; then fav=${fav/"'$old'"/"'$DESK'"}; done_=1; break; fi
  done
  [ $done_ = 1 ] || { fav=${fav%]}", '$DESK']"; fav=${fav/\[, /[}; }
  gsettings set org.gnome.shell favorite-apps "$fav"
fi

# Ctrl+Alt+T: власне сполучення, додаємо до наявних, не затираючи їх
KS=org.gnome.settings-daemon.plugins.media-keys
P=/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/kitty/
list=$(gsettings get $KS custom-keybindings)
if [[ $list != *"$P"* ]]; then
  if [[ $list == "@as []" || $list == "[]" ]]; then list="['$P']"; else list=${list%]}", '$P']"; fi
  gsettings set $KS custom-keybindings "$list"
fi
gsettings set $KS.custom-keybinding:$P name "$NAME"
gsettings set $KS.custom-keybinding:$P command "$CMD"
gsettings set $KS.custom-keybinding:$P binding '<Control><Alt>t'

# xdg-terminal-exec («Відкрити в терміналі» тощо)
f=~/.config/xdg-terminals.list
[ -f "$f" ] && cp "$f" "$f.bak"
{ echo "$DESK"; [ -f "$f.bak" ] && grep -vx "$DESK" "$f.bak" || true; } > "$f.new" && mv "$f.new" "$f"

echo "$NAME: Ctrl+Alt+T, док і термінал за замовчуванням налаштовано"
