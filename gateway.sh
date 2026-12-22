#!/bin/bash
set -euo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
if [[ ${1:-} == install ]]; then
  install -m 0750 "$0" /usr/local/sbin/securecorp-fw
  cat >/etc/systemd/system/securecorp-fw.service <<'UNIT'
[Unit]
Description=SecureCorp transit filtering and NAT
After=docker.service

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/securecorp-fw
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
UNIT
  systemctl daemon-reload
  systemctl enable --now securecorp-fw
  exit
fi
rules=$(mktemp)
trap 'rm -f "$rules"' EXIT
cat >"$rules" <<'RULES'
*filter
:SC-TRANSIT - [0:0]
-A SC-TRANSIT -i enp0s8 ! -s 192.168.10.0/24 -j DROP
-A SC-TRANSIT -i enp0s9 ! -s 192.168.20.0/24 -j DROP
-A SC-TRANSIT -m conntrack --ctstate INVALID -j DROP
-A SC-TRANSIT -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
-A SC-TRANSIT -i enp0s8 -o enp0s9 -d 192.168.20.10 -p tcp -m multiport --dports 53,443,445,587,636,993 -j ACCEPT
-A SC-TRANSIT -i enp0s8 -o enp0s9 -d 192.168.20.10 -p udp --dport 53 -j ACCEPT
-A SC-TRANSIT -i enp0s8 -o enp0s9 -s 192.168.10.100 -d 192.168.20.10 -p tcp -m multiport --dports 1514,1515 -j ACCEPT
-A SC-TRANSIT -o enp0s3 -d 10.0.0.0/8 -j DROP
-A SC-TRANSIT -o enp0s3 -d 172.16.0.0/12 -j DROP
-A SC-TRANSIT -o enp0s3 -d 192.168.0.0/16 -j DROP
-A SC-TRANSIT -o enp0s3 -p tcp -m multiport --dports 80,443 -j ACCEPT
-A SC-TRANSIT -i enp0s9 -s 192.168.20.10 -o enp0s3 -p udp --dport 53 -j ACCEPT
-A SC-TRANSIT -i enp0s9 -s 192.168.20.10 -o enp0s3 -p tcp --dport 53 -j ACCEPT
-A SC-TRANSIT -m limit --limit 5/min -j LOG --log-prefix "SC-DROP "
-A SC-TRANSIT -j DROP
COMMIT
*nat
:SC-NAT - [0:0]
-A SC-NAT -s 192.168.10.0/24 -j MASQUERADE
-A SC-NAT -s 192.168.20.0/24 -j MASQUERADE
COMMIT
RULES
iptables-restore -w --test --noflush <"$rules"
iptables-restore -w --noflush <"$rules"
hook() {
  local table=$1 chain=$2
  shift 2
  iptables -w -t "$table" -C "$chain" "$@" 2>/dev/null ||
    iptables -w -t "$table" -I "$chain" 1 "$@"
}
for dev in enp0s8 enp0s9; do
  hook filter FORWARD -i "$dev" -j SC-TRANSIT
  hook filter FORWARD -o "$dev" -j SC-TRANSIT
done
hook nat POSTROUTING -o enp0s3 -j SC-NAT
sysctl -w net.ipv4.ip_forward=1
