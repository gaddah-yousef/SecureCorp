"""Read-only checks on ubuntu24. Run with sudo python3 check.py."""
import base64
import http.client
import json
import ssl
import subprocess
from pathlib import Path

root=Path('/root/securecorp')
def get(host,port,path,cert=None,account=None):
    headers={}
    if account:
        name,filename=account
        secret=(root/filename).read_text().strip()
        headers['Authorization']='Basic '+base64.b64encode((name+':'+secret).encode()).decode()
    if cert:
        api=http.client.HTTPSConnection(host,port,timeout=45,context=ssl.create_default_context(cafile=str(cert)))
    else:
        api=http.client.HTTPConnection(host,port,timeout=45)
    api.request('GET',path,headers=headers)
    response=api.getresponse()
    body=response.read()
    api.close()
    if response.status != 200:
        raise RuntimeError(f'{host} {path} HTTP {response.status}')
    return json.loads(body)

def index(path):
    return get('127.0.0.1',9200,path,root/'root-ca.pem',('admin','index-admin.pass'))

def dashboard():
    return get('soc.securecorp.test',443,'/api/status',root/'lab.crt',('admin','index-admin.pass'))['status']['overall']

def grafana():
    return get('grafana.securecorp.test',443,'/api/dashboards/uid/securecorp',root/'lab.crt',('admin','grafana.pass'))['dashboard']['title']

def prom():
    return [(r['metric']['job'],r['value'][1]) for r in get('127.0.0.1',9090,'/api/v1/query?query=up')['data']['result']]

if __name__=='__main__':
    for svc in 'named apache2 postfix dovecot smbd slapd wg-quick@wg-soc prometheus prometheus-node-exporter grafana-server wazuh-manager wazuh-indexer filebeat wazuh-dashboard'.split():
        print(svc,subprocess.getoutput('systemctl is-active '+svc),flush=True)
    for name,test in [('Prometheus',prom),('Grafana',grafana),('Dashboard',dashboard),
                      ('Indexer',lambda:index('/_cluster/health')['status']),
                      ('Alerts',lambda:index('/wazuh-alerts-*/_count')['count']),
                      ('Vulnerabilities',lambda:index('/wazuh-states-vulnerabilities-*/_count')['count'])]:
        try:
            print(name,test(),flush=True)
        except Exception as error:
            print(name,type(error).__name__,str(error)[:140],flush=True)
