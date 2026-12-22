#!/bin/bash
set -eu
cd /root/securecorp
install -o root -g wazuh -m750 soc-incident /var/ossec/active-response/bin/
f=/var/ossec/etc/ossec.conf
cp -an "$f" "$f.before-services"
if ! grep -q soc-incident "$f"; then cat response.xml >>"$f"; fi
sed -i -e 's|<email_notification>no|<email_notification>yes|' -e 's|<smtp_server>.*</smtp_server>|<smtp_server>127.0.0.1</smtp_server>|' -e 's|<email_from>.*</email_from>|<email_from>wazuh@securecorp.test</email_from>|' -e 's|<email_to>.*</email_to>|<email_to>socops@securecorp.test</email_to>|' "$f"
for x in analysisd maild execd; do /var/ossec/bin/wazuh-$x -t; done
systemctl restart wazuh-manager
