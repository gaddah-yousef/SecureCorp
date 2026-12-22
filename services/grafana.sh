#!/bin/bash
set -eu
cd /root/securecorp
umask 077
test -s grafana.pass || openssl rand -hex 18 >grafana.pass
cat >/etc/grafana/securecorp.env <<EOF
GF_SECURITY_ADMIN_PASSWORD=$(cat grafana.pass)
GF_SERVER_HTTP_ADDR=127.0.0.1
GF_SERVER_ROOT_URL=https://grafana.securecorp.test/
GF_SECURITY_COOKIE_SECURE=true
GF_ANALYTICS_CHECK_FOR_UPDATES=false
GF_ANALYTICS_REPORTING_ENABLED=false
GF_PLUGINS_PREINSTALL_DISABLED=true
EOF
mkdir -p /etc/systemd/system/grafana-server.service.d
printf '[Service]\nEnvironmentFile=/etc/grafana/securecorp.env\n' >/etc/systemd/system/grafana-server.service.d/lab.conf
cat >/etc/grafana/provisioning/datasources/securecorp.yaml <<'EOF'
apiVersion: 1
datasources:
  - name: Prometheus
    uid: secureprom
    type: prometheus
    url: http://127.0.0.1:9090
    access: proxy
    isDefault: true
EOF
cat >/etc/grafana/provisioning/dashboards/securecorp.yaml <<'EOF'
apiVersion: 1
providers:
  - name: SecureCorp
    type: file
    options:
      path: /etc/grafana/lab
EOF
mkdir -p /etc/grafana/lab
chmod 755 /etc/grafana/lab
python3 - <<'PY'
import json
items=[("Collecteurs disponibles","sum(up)","short"),("RAM utilisée","100*(1-node_memory_MemAvailable_bytes/node_memory_MemTotal_bytes)","percent"),("CPU utilisé",'100*(1-avg(rate(node_cpu_seconds_total{mode="idle"}[5m])))',"percent"),("Stockage disponible", 'node_filesystem_avail_bytes{mountpoint=~"/|/srv/securecorp"}',"bytes")]
panels=[dict(id=i+1,title=t,type='stat' if i<2 else 'timeseries',datasource=dict(type='prometheus',uid='secureprom'),targets=[dict(refId='A',expr=q)],gridPos=dict(x=12*(i%2),y=9*(i//2),h=9,w=12),fieldConfig=dict(defaults=dict(unit=u),overrides=[])) for i,(t,q,u) in enumerate(items)]
json.dump(dict(title="SecureCorp · Ubuntu24",uid="securecorp",schemaVersion=39,refresh="30s",panels=panels,time={"from":"now-1h","to":"now"}),open('/etc/grafana/lab/server.json','w'))
PY
chown root:grafana /etc/grafana/{lab/server.json,provisioning/datasources/securecorp.yaml,provisioning/dashboards/securecorp.yaml}
chmod 640 /etc/grafana/{lab/server.json,provisioning/datasources/securecorp.yaml,provisioning/dashboards/securecorp.yaml}
systemctl daemon-reload
systemctl enable --now grafana-server
