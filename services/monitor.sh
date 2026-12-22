#!/bin/bash
set -eu
cd /root/securecorp
umask 077
cp -an /etc/prometheus/prometheus.yml prometheus.before
cat >/etc/prometheus/prometheus.yml <<'EOF'
global:
  scrape_interval: 30s
scrape_configs:
- job_name: prometheus
  static_configs:
  - targets: ['127.0.0.1:9090']
- job_name: ubuntu24
  static_configs:
  - targets: ['127.0.0.1:9100']
EOF
chmod 644 /etc/prometheus/prometheus.yml
promtool check config /etc/prometheus/prometheus.yml
sed -i '/^ARGS=/d' /etc/default/prometheus
echo 'ARGS="--web.listen-address=127.0.0.1:9090 --storage.tsdb.retention.time=3d --storage.tsdb.retention.size=350MB"' >>/etc/default/prometheus
sed -i '/^ARGS=/d' /etc/default/prometheus-node-exporter
echo 'ARGS="--web.listen-address=127.0.0.1:9100"' >>/etc/default/prometheus-node-exporter
systemctl restart prometheus-node-exporter prometheus
for name in soc grafana; do
  port=5601
  if [ "$name" = grafana ]; then port=3000; fi
  cat >"/etc/apache2/sites-available/securecorp-$name.conf" <<EOF
<VirtualHost *:443>
  ServerName $name.securecorp.test
  SSLEngine on
  SSLCertificateFile /etc/ssl/certs/securecorp-services.crt
  SSLCertificateKeyFile /etc/ssl/private/securecorp-services.key
  SSLProtocol -all +TLSv1.2 +TLSv1.3
  ProxyRequests Off
  ProxyPreserveHost On
  RequestHeader set X-Forwarded-Proto "https"
  <Location />
    Require ip 127.0.0.1 192.168.10.0/24 192.168.20.0/24
  </Location>
  ProxyPass / http://127.0.0.1:$port/ upgrade=websocket timeout=120
  ProxyPassReverse / http://127.0.0.1:$port/
</VirtualHost>
EOF
done
a2enmod proxy_http headers
a2ensite securecorp-soc securecorp-grafana
apache2ctl configtest
systemctl reload apache2
