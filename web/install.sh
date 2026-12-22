#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
test -f /usr/share/modsecurity-crs/owasp-crs.load
if ! test -e /etc/ssl/private/securecorp.key; then
  openssl req -x509 -newkey rsa:3072 -nodes -days 180 -subj /CN=www.securecorp.test \
    -addext 'subjectAltName=DNS:www.securecorp.test,DNS:intranet.securecorp.test' \
    -keyout /etc/ssl/private/securecorp.key -out /etc/ssl/certs/securecorp.crt 2>/dev/null
fi
install -D -m644 index.html /var/www/securecorp/index.html
install -m644 securecorp.conf /etc/apache2/sites-available/
a2enmod ssl security2
a2ensite securecorp
if ! apache2ctl configtest; then a2dissite securecorp; exit 1; fi
systemctl reload apache2
sleep 2
openssl x509 -in /etc/ssl/certs/securecorp.crt -noout -fingerprint -sha256
apache2ctl -t -D DUMP_INCLUDES 2>&1 | grep -c '/modsecurity-crs/rules/'
python3 - <<'PY'
import http.client, ssl
ctx = ssl.create_default_context(cafile="/etc/ssl/certs/securecorp.crt")
for value, expected in [("normal", 200), ("verify-waf", 403)]:
    client = http.client.HTTPSConnection("www.securecorp.test", context=ctx, timeout=5)
    client.request("GET", "/", headers={"X-SecureCorp-Test": value})
    status = client.getresponse().status
    client.close()
    if status != expected:
        raise SystemExit(f"HTTP {status}, expected {expected}")
PY
echo 'HTTPS 200 / WAF 403'
