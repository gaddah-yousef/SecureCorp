#!/bin/bash
set -euo pipefail
cd /root/securecorp
install -d -m750 /etc/filebeat/certs
install -m600 filebeat*.pem root-ca.pem /etc/filebeat/certs/
install -m600 filebeat.yml wazuh-template.json /etc/filebeat/
tar -xzf wazuh-filebeat-0.4.tar.gz -C /usr/share/filebeat/module
if ! test -f /var/lib/filebeat/filebeat.keystore; then filebeat keystore create; fi
printf admin | filebeat keystore add username --stdin --force
filebeat keystore add password --stdin --force <index-admin.pass
filebeat test output
systemctl enable --now filebeat
printf admin | /var/ossec/bin/wazuh-keystore -f indexer -k username
/var/ossec/bin/wazuh-keystore -f indexer -k password <index-admin.pass
f=/var/ossec/etc/ossec.conf
sed -i '/<vulnerability-detection>/,/<\/vulnerability-detection>/s/<enabled>no/<enabled>yes/;/<indexer>/,/<\/indexer>/s/<enabled>no/<enabled>yes/;s|https://0.0.0.0:9200|https://127.0.0.1:9200|' "$f"
/var/ossec/bin/wazuh-modulesd -t
systemctl restart wazuh-manager
