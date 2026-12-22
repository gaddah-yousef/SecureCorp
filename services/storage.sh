#!/bin/bash
set -eu
umask 077
cd /root/securecorp
mountpoint -q /srv/securecorp
test "$(systemctl is-active wazuh-manager)" = inactive
img=/srv/securecorp/wazuh-vd.img
vol=/srv/soc-vd
test ! -e "$img"
test "$(df -BM --output=avail /srv/securecorp |tail -1 |tr -dc 0-9)" -gt 9800
tool=$(find tools -name mkfs.btrfs -type f |head -1)
test -x "$tool"
truncate -s 8G "$img"
"$tool" -L SOCVD -m single "$img"
mkdir -p "$vol"
mount -o loop,compress-force=zstd:3,noatime "$img" "$vol"
cp -a /var/ossec/tmp "$vol/tmp"
cp -a /var/ossec/queue/vd "$vol/vd"
cmp "$vol/tmp/vd_1.0.0_vd_4.13.0.tar.xz" /var/ossec/tmp/vd_1.0.0_vd_4.13.0.tar.xz
mount --bind "$vol/tmp" /var/ossec/tmp
mount --bind "$vol/vd" /var/ossec/queue/vd
cat >> /etc/fstab <<EOF
$img $vol btrfs loop,compress-force=zstd:3,noatime,nofail,x-systemd.requires-mounts-for=/srv/securecorp 0 0
$vol/tmp /var/ossec/tmp none bind,nofail,x-systemd.requires-mounts-for=$vol 0 0
$vol/vd /var/ossec/queue/vd none bind,nofail,x-systemd.requires-mounts-for=$vol 0 0
EOF
mkdir -p /etc/systemd/system/wazuh-manager.service.d
printf '[Unit]\nRequiresMountsFor=/var/ossec/tmp /var/ossec/queue/vd\n[Service]\nExecStartPre=/usr/bin/mountpoint -q /var/ossec/tmp\nExecStartPre=/usr/bin/mountpoint -q /var/ossec/queue/vd\n' >/etc/systemd/system/wazuh-manager.service.d/storage.conf
sed -i 's/^# intervals:/intervals:/;s/^#   request_timeout: 10/  request_timeout: 60/' /var/ossec/api/configuration/api.yaml
printf '[Service]\nTimeoutStartSec=360\nTimeoutStopSec=240\n' >/etc/systemd/system/wazuh-manager.service.d/timeout.conf
systemctl daemon-reload
systemctl start wazuh-manager
