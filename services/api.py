"""Configure the loopback Wazuh manager connection for this new lab."""
import base64,http.client,json,secrets,ssl
from pathlib import Path

def call(method,path,auth,data=None):
    conn=http.client.HTTPSConnection('127.0.0.1',55000,timeout=75,context=ssl._create_unverified_context())
    conn.request(method,'/'+path,json.dumps(data) if data else None,{'Authorization':auth,'Content-Type':'application/json'})
    r=conn.getresponse()
    body=r.read()
    if r.status!=200:
        raise RuntimeError((path,r.status))
    j=json.loads(body)
    if j.get('error') or j['data'].get('total_failed_items',0):
        raise RuntimeError(path)
    return j['data']

def login(name,password):
    auth='Basic '+base64.b64encode((name+':'+password).encode()).decode()
    return 'Bearer '+call('GET','security/user/authenticate',auth)['token']

admin=Path('api-wazuh.pass')
token=login('wazuh',admin.read_text() if admin.exists() else 'wazuh')
users=call('GET','security/users',token)['affected_items']
for name in ['wazuh-wui','wazuh']:
    path=Path('api-'+name+'.pass')
    if not path.exists():
        pending=path.with_suffix('.pending')
        if not pending.exists():
            pending.write_text(secrets.token_hex(18)+'aA7!')
        password=pending.read_text()
        uid=next(x['id'] for x in users if x['username']==name)
        call('PUT','security/users/'+str(uid),token,dict(password=password))
        pending.rename(path)
    login(name,path.read_text())
cfg=Path('/usr/share/wazuh-dashboard/data/wazuh/config/wazuh.yml')
cfg.write_text('hosts:\n  - default:\n      url: https://127.0.0.1\n      port: 55000\n      username: wazuh-wui\n      password: "'+Path('api-wazuh-wui.pass').read_text()+'"\n      run_as: false\n')
