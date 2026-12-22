# Utiliser SecureCorp

Les services sont internes au laboratoire. Démarrer d’abord **ubuntga**, puis **ubuntu24**. La station Kali **zex22** est facultative pour tester les services. Depuis le bureau Ubuntu24, utiliser le navigateur de la VM et son DNS interne. Les noms en `.test` ne sont pas publiés sur Internet.

## Connexions

| Service | Adresse | Compte |
|---|---|---|
| Wazuh Dashboard | https://soc.securecorp.test | admin |
| Grafana | https://grafana.securecorp.test/d/securecorp/ | admin |
| Intranet | https://www.securecorp.test | Aucun |
| IMAP | mail.securecorp.test, port 993 avec TLS | socops |
| SMTP | mail.securecorp.test, port 587 avec STARTTLS | socops |
| Partage Samba | smb://192.168.20.10/SOC | socops |
| Annuaire | ldaps://ldap.securecorp.test:636 | uid=socops,dc=securecorp,dc=test |
| Prometheus | http://127.0.0.1:9090 sur Ubuntu24 | Accès local |

Les services SMTP, IMAP, Samba et LDAP partagent le même identifiant et le même mot de passe initial dans ce laboratoire. Les bases d’authentification restent séparées. Modifier le mot de passe d’un service ne le change pas sur les autres. La messagerie est limitée au domaine interne. La boîte du SOC est `socops@securecorp.test`.

Les certificats sont autosignés. Vérifier leur empreinte depuis Ubuntu24 avant de leur faire confiance sur un client. Le site www utilise un certificat distinct.

```bash
openssl x509 -in /etc/ssl/certs/securecorp-services.crt -noout -dates -fingerprint -sha256
openssl x509 -in /etc/ssl/certs/securecorp.crt -noout -dates -fingerprint -sha256
```

### Identifiants

Sur **ubuntu24**, ouvrir un terminal privé. N’afficher que le mot de passe nécessaire. Ne jamais envoyer ces fichiers dans le chat ou les déposer dans Git.

| Mot de passe | Commande locale |
|---|---|
| Wazuh Dashboard | `sudo cat /root/securecorp/index-admin.pass` |
| Grafana | `sudo cat /root/securecorp/grafana.pass` |
| Compte du laboratoire | `sudo cat /root/securecorp/analyst.pass` |

## Vérifications

Sur ubuntu24, exécuter les contrôles suivants. Les commandes de consultation ne modifient pas la configuration.

```bash
sudo python3 /root/securecorp/check.py
sudo /var/ossec/bin/agent_control -l
sudo tail -5 /var/log/securecorp/incidents.jsonl
sudo wg show wg-soc
sudo df -h / /srv/securecorp /var/ossec/tmp /var/ossec/queue/vd
free -h
```

Le réseau WireGuard relie exclusivement la passerelle 10.77.0.1 et le serveur 10.77.0.2. Depuis ubuntu24, tester avec `ping -c 3 10.77.0.1`. Les flux ordinaires du LAN continuent de suivre la route existante.

### Tester une réponse automatique

La commande suivante demande explicitement le refus d’une requête de test. Elle doit renvoyer HTTP 403.

```bash
curl --cacert /etc/ssl/certs/securecorp.crt -I -H 'X-SecureCorp-Test: verify-waf' https://www.securecorp.test/
```

La règle Wazuh 30411 déclenche le script `soc-incident`. Le script écrit un enregistrement dans `/var/log/securecorp/incidents.jsonl` et envoie au maximum un courriel toutes les cinq minutes. La limite porte sur les messages, pas sur les fiches d’incident. Les notifications natives Wazuh de niveau 12 ou plus sont distinctes.

## Stockage et sauvegarde

Conserver le disque système et **SecureCorpData.vdi** ensemble. Le volume compressé Btrfs est un fichier du second disque. Ne pas déplacer ou supprimer ce fichier pendant que la VM fonctionne. Les deux montages du scanner doivent être actifs avant le démarrage du manager. Surveiller également la place sur le disque C de Windows.

Les scripts du dossier services décrivent le déploiement de ce laboratoire. Certains initialisent des comptes, des certificats ou des volumes. Ne pas les rejouer en bloc sur une VM configurée.
