#!/bin/bash
set -eu
cd "$(dirname "$0")"
named-checkzone securecorp.test db.securecorp.test
backup=$(mktemp -d /root/bind-before-soc.XXXXXX)
echo "$backup"
cp -a /etc/bind/named.conf.{local,options} "$backup/"
test ! -e /etc/bind/db.securecorp.test
rollback() {
  cp -a "$backup"/named.conf.* /etc/bind/
  mv /etc/bind/db.securecorp.test "$backup/" || true
  systemctl restart named
}
trap rollback ERR
install -m 0644 -g bind named.conf.local named.conf.options db.securecorp.test /etc/bind/
named-checkconf -z
systemctl restart named
systemctl is-active named
trap - ERR
