#!/bin/bash
# UbuntoARM: instala o kernel 7.3.3-jg-6 do Jens Glathe como opção EXTRA de boot, sem mexer no 7.3.0-15.
# O GRUB continua com o 7.3.0-15 como padrão; o teste só roda uma vez, com testar.sh.
# Antes, baixe para pacotes/ o linux-image e o linux-modules 7.3.3-jg-6 (arm64.deb) da pasta do Jens:
#   https://github.com/jglathe/linux_ms_dev_kit#kernel-packages
# Uso: sudo bash instalar.sh
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
V=7.3.3-jg-6-qcom-x1e; A=7.3.0-15-qcom-x1e
[ "$(id -u)" = 0 ] || { echo "rode com sudo" >&2; exit 1; }
[ "$(cat /sys/class/dmi/id/product_name)" = 83GH ] || { echo "este teste é só para o 83GH" >&2; exit 1; }
( cd pacotes && sha256sum -c SHA256SUMS )   # gerado do .changes do Jens

# kernel que o GRUB carrega sozinho: acha a entrada do "set default" e lê a linha linux dela
padrao() {
  local id; id=$(grep -oE 'set default="gnulinux[^"]*"' "$1" | head -1 | cut -d'"' -f2); id=${id##*>}
  awk -v id="'$id'" 'index($0,"menuentry ")&&index($0,id){f=1} f&&$1=="linux"{sub(".*/vmlinuz-","",$2);print $2;exit}' "$1"
}

antes=$(sha256sum /boot/vmlinuz-$A /boot/initrd.img-$A)
dpkg -i pacotes/linux-modules-${V}_*.deb pacotes/linux-image-${V}_*.deb
[ -s /boot/vmlinuz-$V ] || { echo "ERRO: faltou /boot/vmlinuz-$V" >&2; exit 1; }
[ -s /boot/initrd.img-$V ] || { echo "ERRO: faltou o initrd do kernel de teste" >&2; exit 1; }
lsinitrd /boot/initrd.img-$V | grep '83GH/qcadsp8380.mbn' >/dev/null || { echo "ERRO: initrd sem o firmware do 83GH" >&2; exit 1; }

# log do boot de teste no disco, sincronizado a cada segundo (um reset apaga o que o journal não gravou)
cat > /usr/local/sbin/ubuntoarm-teste-log <<'L'
#!/bin/sh
d=/var/log/ubuntoarm-teste/$(date +%Y%m%d-%H%M%S); mkdir -p "$d"
{ date; uname -a; cat /proc/cmdline; tr -d '\0' < /proc/device-tree/model; echo; } > "$d/info.txt"
dmesg -w > "$d/kernel.txt" 2>&1 &
journalctl -b -f -n all -o short-monotonic --no-hostname > "$d/journal.txt" 2>&1 &
while sleep 1; do sync "$d"/*.txt "$d"; done
L
chmod 0755 /usr/local/sbin/ubuntoarm-teste-log
cat > /etc/systemd/system/ubuntoarm-teste-log.service <<'L'
[Unit]
Description=UbuntoARM: log do kernel de teste (só em kernels -jg-)
ConditionKernelVersion=*-jg-*
DefaultDependencies=no
After=systemd-remount-fs.service systemd-journald.service
Before=sysinit.target

[Service]
ExecStart=/usr/local/sbin/ubuntoarm-teste-log

[Install]
WantedBy=sysinit.target
L
systemctl daemon-reload; systemctl enable ubuntoarm-teste-log.service

# entrada própria no GRUB: mesmos parâmetros do kernel atual, mas com as mensagens na tela
uuid=$(findmnt -n -o UUID /)
cat > /etc/grub.d/42_ubuntoarm_teste <<L
#!/bin/sh
cat <<'G'
menuentry 'TESTE: kernel 7.3.3-jg-6 (Jens Glathe)' --id ubuntoarm-teste-jg {
	insmod gzio
	insmod part_gpt
	insmod ext2
	search --no-floppy --fs-uuid --set=root $uuid
	linux /boot/vmlinuz-$V root=UUID=$uuid ro clk_ignore_unused pd_ignore_unused cma=128M efi=noruntime arm64.nopauth loglevel=7 panic=0 console=tty0
	initrd /boot/initrd.img-$V
}
G
L
chmod 0755 /etc/grub.d/42_ubuntoarm_teste
update-grub

echo; echo "=== conferência"
[ "$antes" = "$(sha256sum /boot/vmlinuz-$A /boot/initrd.img-$A)" ] && echo "OK  kernel atual ($A) intacto" || { echo "ERRO: o kernel atual mudou, NÃO reinicie" >&2; exit 1; }
[ "$(padrao /boot/grub/grub.cfg)" = "$A" ] && echo "OK  padrão do GRUB continua $A" || { echo "ERRO: padrão do GRUB mudou, NÃO reinicie" >&2; exit 1; }
grep -q "gnulinux-$A-advanced-$uuid'" /boot/grub/grub.cfg && echo "OK  entrada do $A existe" || { echo "ERRO: sumiu a entrada do $A" >&2; exit 1; }
grep -q ubuntoarm-teste-jg /boot/grub/grub.cfg && echo "OK  entrada de teste criada"
echo "Pronto. Para testar uma vez: sudo bash $PWD/testar.sh"
