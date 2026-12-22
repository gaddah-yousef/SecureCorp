#!/bin/bash
set -euo pipefail
cd /root/securecorp
umask 077
if ! test -s analyst.pass; then openssl rand -hex 18 >analyst.pass; fi
if ! id socops >/dev/null 2>&1; then
  useradd -m -s /usr/sbin/nologin socops
  echo "socops:$(cat analyst.pass)" | chpasswd
fi
install -d -m700 -o socops -g socops /home/socops/Maildir/{cur,new,tmp} /srv/securecorp/share
chown socops:socops /home/socops/Maildir
if ! test -s lab.key; then
  openssl req -x509 -newkey rsa:3072 -nodes -days 365 -subj /CN=mail.securecorp.test -addext 'subjectAltName=DNS:mail.securecorp.test,DNS:ldap.securecorp.test,DNS:soc.securecorp.test,DNS:grafana.securecorp.test' -keyout lab.key -out lab.crt 2>/dev/null
fi
install -m644 lab.crt /etc/ssl/certs/securecorp-services.crt
install -m600 lab.key /etc/ssl/private/securecorp-services.key
if ! test -e postfix; then cp -a /etc/postfix postfix; fi
postconf -e 'mydestination = $myhostname, Node2, localhost.localdomain, localhost, securecorp.test, mail.securecorp.test' 'home_mailbox = Maildir/' 'default_transport = error:External mail disabled in lab' 'relay_transport = error:External mail disabled in lab' 'smtpd_tls_cert_file = /etc/ssl/certs/securecorp-services.crt' 'smtpd_tls_key_file = /etc/ssl/private/securecorp-services.key'
postconf -M 'submission/inet=submission inet n - y - - smtpd -o smtpd_tls_security_level=encrypt -o smtpd_sasl_auth_enable=yes -o smtpd_sasl_type=dovecot -o smtpd_sasl_path=private/auth -o smtpd_relay_restrictions=permit_sasl_authenticated,reject'
cat >/etc/dovecot/conf.d/99-securecorp.conf <<'EOF'
mail_location = maildir:~/Maildir
ssl = required
ssl_cert = </etc/ssl/certs/securecorp-services.crt
ssl_key = </etc/ssl/private/securecorp-services.key
auth_username_format = %Ln
service auth {
  unix_listener /var/spool/postfix/private/auth {
    mode = 0660
    user = postfix
    group = postfix
  }
}
EOF
doveconf -n >/dev/null
systemctl enable --now dovecot
systemctl restart dovecot postfix
echo MAIL_OK
cp -an /etc/samba/smb.conf smb.before
cat >/etc/samba/smb.conf <<'EOF'
[global]
  server role = standalone server
  interfaces = lo enp0s8
  bind interfaces only = yes
  server min protocol = SMB3
  smb encrypt = required
  map to guest = Never
[SOC]
  path = /srv/securecorp/share
  valid users = socops
  guest ok = no
  read only = no
  create mask = 0600
  directory mask = 0700
EOF
testparm -s >/dev/null
{ cat analyst.pass; cat analyst.pass; } | smbpasswd -s -a socops
systemctl enable --now smbd
systemctl restart smbd
echo SMB_OK
if ! test -e /etc/ldap/slapd.d/cn=config.ldif; then
  openssl rand -hex 24 | tr -d '\n' >ldap-admin.pass
  { echo 'slapd slapd/no_configuration boolean false'
    echo 'slapd slapd/domain string securecorp.test'
    echo 'slapd shared/organization string SecureCorp'
    for i in 1 2; do echo "slapd slapd/password$i password $(cat ldap-admin.pass)"; done
  } | debconf-set-selections
  DEBIAN_FRONTEND=noninteractive dpkg-reconfigure slapd
fi
install -m640 -g openldap lab.key /etc/ldap/soc.key
install -m644 lab.crt /etc/ldap/soc.crt
systemctl start slapd
ldapmodify -Y EXTERNAL -H ldapi:/// <<'EOF'
dn: cn=config
changetype: modify
replace: olcTLSCertificateFile
olcTLSCertificateFile: /etc/ldap/soc.crt
-
replace: olcTLSCertificateKeyFile
olcTLSCertificateKeyFile: /etc/ldap/soc.key
EOF
sed -i 's|^SLAPD_SERVICES=.*|SLAPD_SERVICES="ldapi:/// ldaps:///"|' /etc/default/slapd
systemctl restart slapd
if ! ldapsearch -Q -Y EXTERNAL -H ldapi:/// -b dc=securecorp,dc=test uid=socops |grep -q '^dn:'; then
  tr -d '\n' <analyst.pass >ldap-user.pass
  ldapadd -x -H ldapi:/// -D cn=admin,dc=securecorp,dc=test -y ldap-admin.pass <<EOF
dn: uid=socops,dc=securecorp,dc=test
objectClass: inetOrgPerson
cn: Analyste SOC
sn: SOC
uid: socops
mail: socops@securecorp.test
userPassword: $(slappasswd -T ldap-user.pass)
EOF
fi
echo LDAP_OK
