#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if ! command -v suricata >/dev/null; then
  apt-get install -y --no-install-recommends suricata dnsutils
  systemctl disable --now suricata.service
elif systemctl is-active -q suricata; then
  echo "Existing Suricata detected. Check configuration first."
  exit 1
fi
test -x /usr/bin/suricata
suricata --build-info | grep -i NFQ
host -t A soc.securecorp.test 192.168.20.10
install -m 644 local.rules /etc/suricata/securecorp.rules
install -m 755 queue.sh /usr/local/sbin/securecorp-queue
install -m 644 securecorp-ips.service /etc/systemd/system/
systemctl daemon-reload
args=(-c /etc/suricata/suricata.yaml -S /etc/suricata/securecorp.rules)
suricata -T "${args[@]}"
logs=$(mktemp -d /var/log/suricata/check.XXXXXX)
chown --reference=/var/log/suricata "$logs"
chmod 755 "$logs"
echo "$logs"
suricata "${args[@]}" -l "$logs" -i enp0s9 --runmode single &
pid=$!
trap 'kill -TERM "$pid" 2>/dev/null || true' EXIT
for n in {1..15}; do
  sleep 2
  kill -0 "$pid"
  dig +short +tries=1 +time=2 @192.168.20.10 soc.securecorp.test
  if grep -q 1000101 "$logs/fast.log"; then break; fi
done
grep 1000101 "$logs/fast.log" | tail -1
kill -TERM "$pid"
wait "$pid"
trap - EXIT
systemctl start securecorp-ips
sleep 6
systemctl is-active securecorp-ips
dig +short +tries=1 +time=3 @192.168.20.10 soc.securecorp.test | grep -Fx 192.168.20.10
if dig +tries=1 +time=2 @192.168.20.10 blocked.securecorp.test; then
  echo "Test domain was not blocked"
  exit 1
fi
sleep 2
grep 1000102 /var/log/suricata/fast.log | tail -1
dig +short @192.168.20.10 www.securecorp.test | grep -Fx 192.168.20.10
systemctl enable securecorp-ips
echo "SecureCorp checks passed"
