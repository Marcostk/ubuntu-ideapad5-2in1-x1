#!/bin/bash
# UbuntoARM: remove o kernel de teste, a entrada do GRUB e o log. Rode a partir do 7.3.0-15.
# Uso: sudo bash remover.sh
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "rode com sudo" >&2; exit 1; }
case "$(uname -r)" in *-jg-*) echo "reinicie no kernel 7.3.0-15 antes de remover" >&2; exit 1;; esac
systemctl disable --now ubuntoarm-teste-log.service 2>/dev/null || true
rm -f /etc/systemd/system/ubuntoarm-teste-log.service /usr/local/sbin/ubuntoarm-teste-log /etc/grub.d/42_ubuntoarm_teste \
  /etc/grub.d/42_ubuntoarm_reserva
systemctl daemon-reload
grub-editenv - unset next_entry
apt-mark unhold linux-image-7.3.3-jg-6-qcom-x1e linux-modules-7.3.3-jg-6-qcom-x1e
dpkg --purge linux-image-7.3.3-jg-6-qcom-x1e linux-modules-7.3.3-jg-6-qcom-x1e
/usr/local/sbin/ubuntoarm-protege   # sem o kernel do Jens, volta o padrão para o 7.3.0-15
update-grub
echo "Removido. Os logs ficaram em /var/log/ubuntoarm-teste."
