#!/bin/bash
# UbuntoARM: boota o kernel de teste UMA vez. Se resetar ou travar, o boot seguinte volta ao 7.3.0-15 sozinho.
# Uso: sudo bash testar.sh
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "rode com sudo" >&2; exit 1; }
grep -q ubuntoarm-teste-jg /boot/grub/grub.cfg || { echo "rode instalar.sh antes" >&2; exit 1; }
read -rp "Salve tudo. Enter reinicia no kernel de teste (Ctrl-C cancela)... " _
grub-reboot ubuntoarm-teste-jg
grub-editenv list | grep '^next_entry=ubuntoarm-teste-jg$' >/dev/null || { echo "o GRUB não aceitou o boot único" >&2; exit 1; }
systemctl reboot
