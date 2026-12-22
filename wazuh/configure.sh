#!/bin/bash
set -eu
cd "$(dirname "$0")"
f=/var/ossec/etc/ossec.conf
case "$1" in
  fw01) component=wazuh-agent ;;
  ubuntu24) component=wazuh-manager ;;
  *) exit 2 ;;
esac
dpkg-query -W -f='${Status}' "$component" | grep -q 'install ok installed'
if ! grep -qF "$(grep -m1 '<location>' "$1.xml" | sed 's/^ *//')" "$f"; then
    cp -an "$f" "$f.pre-soc"
    cat "$1.xml" >> "$f"
fi
if [[ $component = wazuh-manager ]]; then
    a=/var/ossec/api/configuration/api.yaml
    cp -an "$a" "$a.pre-soc"
    sed -i '/^#\?host:/d' "$a"
    echo 'host: ["127.0.0.1"]' >> "$a"
    sed -i '/<vulnerability-detection>/,/<\/vulnerability-detection>/s/<enabled>yes/<enabled>no/;/<indexer>/,/<\/indexer>/s/<enabled>yes/<enabled>no/' "$f"
    install -m640 -g wazuh securecorp_rules.xml /var/ossec/etc/rules/
    /var/ossec/bin/wazuh-analysisd -t
else
    /var/ossec/bin/wazuh-agentd -t
fi
/var/ossec/bin/wazuh-logcollector -t
systemctl daemon-reload
systemctl enable "$component"
systemctl restart "$component"
