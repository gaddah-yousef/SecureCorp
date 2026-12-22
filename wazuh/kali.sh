#!/bin/bash
set -euo pipefail
test "$(dpkg --print-architecture)" = amd64
if dpkg-query -W -f='${Status}' wazuh-agent 2>/dev/null | grep -q 'ok installed'; then
  echo 'Agent déjà installé'
  exit 1
fi
tmp=$(mktemp -d)
cd "$tmp"
curl -fSs --max-time 180 https://packages.wazuh.com/4.x/apt/pool/main/w/wazuh-agent/wazuh-agent_4.14.12-1_amd64.deb -o agent.deb
echo '10400dd31d93939bf2720bf4d93db5818d067b23dc6cbe90d936b414ab020f6b  agent.deb' | sha256sum -c -
WAZUH_MANAGER=192.168.20.10 WAZUH_AGENT_NAME=pc01 dpkg -i agent.deb
rm agent.deb
cd /
rmdir "$tmp"
systemctl daemon-reload
systemctl enable --now wazuh-agent
systemctl is-active wazuh-agent
