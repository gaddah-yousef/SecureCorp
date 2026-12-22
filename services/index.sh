#!/bin/bash
set -euo pipefail
cd /root/securecorp
umask 077
mountpoint -q /var/lib/wazuh-indexer
if ! test -s root-ca.pem; then
  openssl req -x509 -newkey rsa:3072 -nodes -days 1095 -subj /CN=SecureCorp-Indexer-CA -keyout ca.key -out root-ca.pem 2>/dev/null
fi
for pair in admin:admin indexer:node-1 filebeat:filebeat; do
  name=${pair%:*}
  if ! test -s "$name.pem"; then
    openssl req -newkey rsa:2048 -nodes -subj "/C=US/L=California/O=Wazuh/OU=Wazuh/CN=${pair#*:}" -keyout "$name-key.pem" -out "$name.csr" 2>/dev/null
    openssl x509 -req -in "$name.csr" -CA root-ca.pem -CAkey ca.key -CAcreateserial -days 730 -out "$name.pem" -extfile <(printf 'subjectAltName=DNS:localhost,IP:127.0.0.1\nextendedKeyUsage=serverAuth,clientAuth\n')
  fi
done
d=/etc/wazuh-indexer
install -d -o wazuh-indexer -g wazuh-indexer -m750 "$d/certs"
install -m600 -o wazuh-indexer -g wazuh-indexer root-ca.pem admin*.pem indexer*.pem "$d/certs/"
sed -i 's/^network.host:.*/network.host: "127.0.0.1"/' "$d/opensearch.yml"
sed -i 's/^-Xms.*/-Xms768m/;s/^-Xmx.*/-Xmx768m/' "$d/jvm.options"
sysctl -w vm.max_map_count=262144
echo 'vm.max_map_count=262144' >/etc/sysctl.d/95-securecorp.conf
python3 - <<'PY'
from pathlib import Path
import subprocess,secrets,re
p=Path('/etc/wazuh-indexer/opensearch-security/internal_users.yml')
lines=p.read_text().splitlines()
for n,s in enumerate(lines):
    if re.match(r'^\w+:',s): user=s.split(':')[0]
    if s.strip().startswith('hash:'):
        secret=Path('index-'+user+'.pass')
        if not secret.exists(): secret.write_text(secrets.token_hex(18))
        h=subprocess.check_output(['htpasswd','-niBC','11',user],input=secret.read_bytes()+b'\n').decode().strip().split(':')[1]
        lines[n]='  hash: "'+h.replace('$2y$', '$2a$')+'"'
p.write_text('\n'.join(lines)+'\n')
PY
systemctl daemon-reload
systemctl enable --now wazuh-indexer
bash /usr/share/wazuh-indexer/bin/indexer-security-init.sh
printf 'user = "admin:%s"\ncacert = "/root/securecorp/root-ca.pem"\n' "$(cat index-admin.pass)" >curl.cfg
curl --retry 8 --retry-delay 5 -fsS -K curl.cfg https://127.0.0.1:9200/_cluster/health
