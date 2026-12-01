#!/usr/bin/env bash
# Робить kitty терміналом за замовчуванням у GNOME:
# Ctrl+Alt+T → kitty, іконка в доку замість Console, xdg-terminal → kitty.
set -euo pipefail

# док: замінити Console (або GNOME Terminal) на kitty, а якщо їх нема — додати в кінець
fav=$(gsettings get org.gnome.shell favorite-apps)
if [[ $fav != *kitty.desktop* ]]; then
  if [[ $fav == *org.gnome.Console.desktop* ]]; then fav=${fav/org.gnome.Console.desktop/kitty.desktop}
  elif [[ $fav == *org.gnome.Terminal.desktop* ]]; then fav=${fav/org.gnome.Terminal.desktop/kitty.desktop}
  else fav=${fav%]}", 'kitty.desktop']"; fav=${fav/\[, /[}; fi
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
gsettings set $KS.custom-keybinding:$P name 'Kitty'
gsettings set $KS.custom-keybinding:$P command 'kitty'
gsettings set $KS.custom-keybinding:$P binding '<Control><Alt>t'

# xdg-terminal-exec («Відкрити в терміналі» тощо)
f=~/.config/xdg-terminals.list
[ -f "$f" ] && cp "$f" "$f.bak"
{ echo kitty.desktop; [ -f "$f.bak" ] && grep -vx kitty.desktop "$f.bak" || true; } > "$f.new" && mv "$f.new" "$f"

echo "kitty: Ctrl+Alt+T, док і термінал за замовчуванням налаштовано"
