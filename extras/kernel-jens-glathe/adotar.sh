#!/bin/bash
# UbuntoARM: torna o kernel do Jens (7.3.3-jg-6) o boot automático e deixa o 7.3.0-15 como reserva no menu.
# Confere tudo no fim; se algo não bater, volta ao que estava. Uso: sudo bash adotar.sh
set -uo pipefail
cd "$(dirname "$(readlink -f "$0")")"
V=7.3.0-15-qcom-x1e; N=7.3.3-jg-6-qcom-x1e; P=/usr/local/sbin/ubuntoarm-protege
GD=/etc/default/grub.d; CFG=/boot/grub/grub.cfg
[ "$(id -u)" = 0 ] || { echo "rode com sudo" >&2; exit 1; }
for k in $V $N; do
  [ -s /boot/vmlinuz-$k ] && [ -s /boot/initrd.img-$k ] && [ -d /usr/lib/modules/$k/kernel ] || { echo "kernel $k incompleto; nada foi mudado" >&2; exit 1; }
done
uuid=$(findmnt -n -o UUID /); [ -n "$uuid" ] || { echo "UUID da raiz não encontrado" >&2; exit 1; }

B=$(mktemp -d /var/tmp/ubuntoarm-adotar.XXXXXX)
cp -a $P $B/protege; cp -a $GD/ubuntoarm-default.cfg $B/default.cfg
[ -e /etc/grub.d/42_ubuntoarm_teste ] && cp -a /etc/grub.d/42_ubuntoarm_teste $B/42_teste
desfaz() {
  echo "ERRO: $1. Voltando ao que estava..." >&2
  cp -a $B/protege $P; cp -a $B/default.cfg $GD/ubuntoarm-default.cfg
  [ -e $B/42_teste ] && cp -a $B/42_teste /etc/grub.d/42_ubuntoarm_teste
  rm -f /etc/grub.d/42_ubuntoarm_reserva $GD/ubuntoarm-menu.cfg
  update-grub && echo "Desfeito: o padrão continua o $V." >&2
  exit 1
}

install -m 0755 ../../base-overlay/usr/local/sbin/ubuntoarm-protege $P || desfaz "não consegui instalar a proteção"
cat > $GD/ubuntoarm-menu.cfg <<'C' || desfaz "não consegui gravar o menu"
# UbuntoARM: menu visível por 5 s, para poder escolher o kernel reserva
GRUB_TIMEOUT_STYLE=menu
GRUB_TIMEOUT=5
C
rm -f /etc/grub.d/42_ubuntoarm_teste
cat > /etc/grub.d/42_ubuntoarm_reserva <<L || desfaz "não consegui gravar a entrada reserva"
#!/bin/sh
cat <<'G'
menuentry 'RESERVA: Ubuntu com o kernel antigo (7.3.0-15)' --id ubuntoarm-reserva {
	insmod gzio
	insmod part_gpt
	insmod ext2
	search --no-floppy --fs-uuid --set=root $uuid
	linux /boot/vmlinuz-$V root=UUID=$uuid ro clk_ignore_unused pd_ignore_unused cma=128M efi=noruntime arm64.nopauth quiet splash console=tty0
	initrd /boot/initrd.img-$V
}
G
L
chmod 0755 /etc/grub.d/42_ubuntoarm_reserva
# log de boot só nos primeiros 5 minutos: no uso diário não precisa gravar no disco a cada segundo
if [ -f /usr/local/sbin/ubuntoarm-teste-log ]; then
  sed -i 's/^while sleep 1; do/for i in $(seq 300); do sleep 1;/' /usr/local/sbin/ubuntoarm-teste-log
  sh -n /usr/local/sbin/ubuntoarm-teste-log || desfaz "script de log inválido"
fi

$P; update-grub || desfaz "update-grub falhou"
grub-editenv - unset next_entry

echo; echo "=== conferência"
grub-script-check $CFG || desfaz "grub.cfg inválido"
echo "OK  menu do GRUB válido"
grep "set default=\"gnulinux-advanced-$uuid>gnulinux-$N-advanced-$uuid\"" $CFG >/dev/null || desfaz "o padrão não ficou no kernel novo"
grep "gnulinux-$N-advanced-$uuid'" $CFG >/dev/null || desfaz "falta a entrada do kernel novo"
echo "OK  boot automático: $N"
grep "ubuntoarm-reserva" $CFG >/dev/null && grep "/boot/vmlinuz-$V " $CFG >/dev/null || desfaz "falta a entrada reserva"
echo "OK  reserva no menu: $V"
for p in linux-image-$V linux-modules-$V linux-image-$N linux-modules-$N; do apt-mark showhold | grep -x "$p" >/dev/null || desfaz "$p não ficou protegido"; done
echo "OK  os dois kernels protegidos contra remoção e atualização"
rm -rf "$B"
echo "Pronto. Pode reiniciar normalmente."
