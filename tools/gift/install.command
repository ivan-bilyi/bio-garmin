#!/bin/bash
# Installs a watch face on a Garmin watch connected to this Mac by cable: finds the watch's disk,
# checks the model, copies the face into GARMIN/Apps without macOS's "._" file, verifies the copy
# and ejects the disk. Part of a gift package made by tools/gift.sh, which fills in the values below.
# Run it from the unpacked package:  bash <this file>  (double-clicking a downloaded script can be
# blocked by macOS). Messages are in Ukrainian, the owner's language. Written for macOS's bash 3.2.
PRG_NAME="@PRG_NAME@"      # the face, next to this script; the same name on the watch
MODEL="@MODEL@"            # the watch it is built for
PARTS="@PARTS@"            # that watch's part numbers, as GarminDevice.xml gives them

here="$(cd "$(dirname "$0")" && pwd)"
prg="$here/$PRG_NAME"

msg() { printf '%s\n' "$*"; }
stop() { printf '\n✗ %s\n\n' "$*"; exit 1; }

msg "Встановлення циферблата на $MODEL"
msg ""
[ -f "$prg" ] || stop "Поруч зі скриптом немає файла $PRG_NAME. Розпакуй архів повністю й запусти скрипт із розпакованої папки."

# The watch is whichever disk has GARMIN/GarminDevice.xml, whatever the disk is called.
find_watch() {
  for v in /Volumes/*; do
    [ -f "$v/GARMIN/GarminDevice.xml" ] && { printf '%s\n' "$v"; return 0; }
  done
  return 1
}

vol="$(find_watch)"
if [ -z "$vol" ]; then
  # Plugged in but not mounted: mount it.
  dev="$(diskutil list external 2>/dev/null | grep -B3 GARMIN | grep -o '/dev/disk[0-9]*' | head -1)"
  if [ -n "$dev" ]; then
    msg "Підключаю диск годинника…"
    diskutil mountDisk "$dev" >/dev/null 2>&1
    sleep 3
    vol="$(find_watch)"
  fi
fi
if [ -z "$vol" ]; then
  for v in /Volumes/GARMIN*; do
    [ -d "$v" ] || continue
    ls "$v" >/dev/null 2>&1 || stop "Диск $(basename "$v") є, але Термінал не має доступу до нього. Дозволь: Системні параметри → Конфіденційність і безпека → Файли й папки → Термінал → Знімні томи. Потім запусти скрипт ще раз."
    stop "Диск $(basename "$v") є, але на ньому немає GARMIN/GarminDevice.xml: я не впізнаю на ньому годинник. Напиши Івану, що в ньому лежить."
  done
  # Garmin's USB vendor id is 0x091E. Connected but no disk: the watch talks MTP, which macOS cannot mount.
  if ioreg -r -c IOUSBHostDevice -l -w0 2>/dev/null | grep -q '"idVendor" = 2334'; then
    stop "Годинник підключено, але диском він не з'являється: він передає файли інакше (MTP). Постав циферблат так, як написано в розділі Б інструкції."
  fi
  stop "Годинника не видно. Підключи його кабелем і зачекай секунд 10. Якщо вже підключено, від'єднай і підключи знову; кабель має бути від Garmin, бо деякі кабелі лише заряджають. Потім запусти скрипт ще раз."
fi

xml="$vol/GARMIN/GarminDevice.xml"
part="$(grep -o '<PartNumber>[^<]*' "$xml" | head -1 | sed 's/<PartNumber>//')"
desc="$(grep -o '<Description>[^<]*' "$xml" | head -1 | sed 's/<Description>//')"
msg "Знайдено годинник: ${desc:-без назви} ($part), диск «$(basename "$vol")»."
case " $PARTS " in
  *" $part "*) ;;
  *)
    msg ""
    msg "Увага: цей циферблат зібрано для $MODEL. Годинник іншої моделі його не прийме."
    printf 'Все одно копіювати? Набери y і Enter; просто Enter скасовує: '
    read -r answer
    case "$answer" in y|Y) ;; *) stop "Скасовано, на годинник нічого не скопійовано." ;; esac
    ;;
esac

apps="$vol/GARMIN/Apps"
mkdir -p "$apps" 2>/dev/null
[ -d "$apps" ] || stop "На годиннику немає папки GARMIN/Apps, і створити її не вдалося."
# A "._" file that macOS leaves beside a copy is taken by the watch for a broken app.
rm -f "$apps"/._* 2>/dev/null
msg "Копіюю ${PRG_NAME}…"
cp -X "$prg" "$apps/$PRG_NAME" || stop "Не вдалося скопіювати (причина від macOS — рядком вище). Якщо там «Operation not permitted», дозволь Терміналу доступ: Системні параметри → Конфіденційність і безпека → Файли й папки → Термінал → Знімні томи. Потім запусти скрипт ще раз."
sync
cmp -s "$prg" "$apps/$PRG_NAME" || stop "Копія на годиннику не збігається з файлом. Запусти скрипт ще раз."
rm -f "$apps"/._* 2>/dev/null
msg "Перевірено: копія на годиннику збігається з файлом."
msg "Від'єдную диск…"
diskutil eject "$vol" >/dev/null 2>&1 || stop "Циферблат скопійовано, але Мак не відпустив диск. Натисни ⏏ біля GARMIN у Finder, потім від'єднай кабель."
msg ""
msg "✓ Готово. Від'єднай кабель: годинник сам установить циферблат."
msg "  Не вибирай bonoos, доки не перевіриш дату й час (розділ В інструкції)."
msg ""
