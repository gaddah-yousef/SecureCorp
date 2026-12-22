#!/bin/bash
set -eu
cd /root/securecorp
umask 077
d=/etc/wazuh-dashboard
f=$d/opensearch_dashboards.yml
cp -an "$f" "$f.before-soc"
install -m644 root-ca.pem "$d/root-ca.pem"
sed -i -E '/^(server\.(host|port|ssl\.)|opensearch\.(hosts|username|password|ssl\.)|opensearch_security.cookie.secure)/d' "$f"
cat >>"$f" <<EOF

server.host: "127.0.0.1"
server.port: 5601
server.ssl.enabled: false
opensearch.hosts: ["https://127.0.0.1:9200"]
opensearch.ssl.verificationMode: full
opensearch.ssl.certificateAuthorities: ["/etc/wazuh-dashboard/root-ca.pem"]
opensearch.username: kibanaserver
opensearch_security.cookie.secure: true
EOF
export OPENSEARCH_DASHBOARDS_PATH_CONF="$d"
/usr/share/wazuh-dashboard/bin/opensearch-dashboards-keystore add opensearch.password --stdin --force --allow-root <index-kibanaserver.pass
chown wazuh-dashboard:wazuh-dashboard "$d/opensearch_dashboards.keystore"
chmod 600 "$d/opensearch_dashboards.keystore"
chown root:wazuh-dashboard "$f"
chmod 640 "$f"
cfg=/usr/share/wazuh-dashboard/data/wazuh/config
install -d -m750 -o wazuh-dashboard -g wazuh-dashboard "$(dirname "$cfg")" "$cfg"
python3 api.py
chown wazuh-dashboard:wazuh-dashboard "$cfg/wazuh.yml"
chmod 600 "$cfg/wazuh.yml"
systemctl daemon-reload
systemctl enable --now wazuh-dashboard
