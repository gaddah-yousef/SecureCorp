# SecureCorp — Administration système, réseau et SOC

Laboratoire VirtualBox sur trois VM. La passerelle filtre les échanges entre le LAN et les serveurs. Wazuh centralise les événements de Suricata et de ModSecurity. Grafana affiche les métriques collectées par Prometheus.

| Dossier | Rôle |
|---|---|
| [dns](dns) et fichiers à la racine | BIND9, DHCP Kea, routage et pare-feu |
| [suricata](suricata) | Inspection en ligne avec NFQUEUE et deux signatures DNS de test |
| [web](web) | Intranet Apache HTTPS et règle de validation ModSecurity |
| [wazuh](wazuh) | Agents, collecte et règles locales |
| [services](services) | Indexer, Dashboard, notifications, LDAP, Samba, mail, VPN et supervision |

Consulter le [guide d’accès et de vérification](services/ACCES.md). Ces scripts supposent des VM déjà préparées. Avant toute exécution, vérifier les interfaces, les chemins, les volumes et les comptes. Certains scripts modifient les règles réseau ou initialisent le stockage.

## Scénario de validation

L’intranet répond en HTTP 200. Un en-tête de test déclenche un refus HTTP 403 puis la requête normale reçoit de nouveau un code 200. Wazuh enregistre le refus sous la règle 30411 et une réponse automatique génère une notification locale. Un test DNS distinct vérifie les décisions de Suricata.

## Journal du déploiement initial

Instantané Avant-SecureCorp sur chaque VM avant modification. Les instantanés dépendent des disques de base.
| VM | Avant | Réseau VirtualBox actuel | IP cible dans Linux |
|---|---|---|---|
| ubuntga | pont, 5077 Mio | NAT, SOC-LAN, SOC-SERVERS, 3072 Mio | DHCP, 192.168.10.1/24, 192.168.20.1/24 |
| ubuntu24 | NAT + TP-Kea | carte 2 SOC-SERVERS | 192.168.20.10/24 |
| zex22 | NAT + pont déconnecté, 7542 Mio, 5 vCPU | SOC-LAN, 1792 Mio, 2 vCPU | DHCP 192.168.10.100 |
ubuntu24 utilise le profil soc-static sur enp0s8 avec 192.168.20.10/24 et la passerelle 192.168.20.1. Résolution externe vérifiée via 1.1.1.1. Kea inactif sur cette VM. BIND9 déployé depuis dns/ et actif. Le profil soc-static utilise 192.168.20.10 comme DNS local, avec transfert externe vers 1.1.1.1. Tests locaux réussis pour soc, www, DNS sur TCP, MX et ubuntu.com. DNS vérifié depuis la passerelle en UDP. Seulement 12 Go libres sur la racine du serveur avant installation de BIND9. Prévoir de la place supplémentaire pour les index Wazuh.
## Avancement
ubuntga dispose des deux adresses internes prévues sur enp0s8 et enp0s9. Service securecorp-fw actif et activé au démarrage (gateway.sh, iptables-nft, transit IPv4 uniquement). Docker conservé. Kea actif sur 192.168.10.1 UDP 67, configuration kea-dhcp4.conf, original dans /etc/kea/kea-dhcp4.conf~. Réservation zex22 .100, plage .110 à .150. DNS annoncé 192.168.20.10 configuré. Bail zex22 validé par Kea et eth0, ping 2/2 et résolution pc01 depuis ubuntga réussis. Le filtrage local de la passerelle reste à compléter.


## Suricata 8.0.3 sur ubuntga
Le service securecorp-ips est actif et activé au démarrage. Le service standard suricata est désactivé pour éviter deux moteurs. Les scripts et signatures sont dans suricata/. La file NFQUEUE 42 reçoit le trafic IPv4 transféré depuis ou vers enp0s8 et les échanges DNS UDP entre la passerelle et 192.168.20.10. En cas de file sans processus, le trafic passe sans inspection et le firewall reste appliqué. Seules les deux signatures de laboratoire sont chargées avec -S.

| Requête depuis 192.168.20.1 | Résultat observé |
|---|---|
| soc.securecorp.test | SID 1000101, réponse 192.168.20.10 |
| blocked.securecorp.test | SID 1000102, Drop dans fast.log et événement dans eve.json |
| www.securecorp.test après le blocage | Réponse 192.168.20.10 |

Journaux sous /var/log/suricata/. Pour retirer les règles de file et arrêter l’inspection, utiliser sudo systemctl disable --now securecorp-ips. Pour la réactiver, sudo systemctl enable --now securecorp-ips. Le test complémentaire depuis zex22 traverse FORWARD.
## Poste client zex22
Kali Linux identifié au démarrage. Carte 1 SOC-LAN 08:00:27:21:c3:9b, carte 2 désactivée. La réservation 192.168.10.100 et le nom pc01.securecorp.test sont désormais affectés à zex22. Ancienne configuration Kea sur la passerelle dans /etc/kea/kea-dhcp4.conf.before-zex22. Fedora est éteinte et conserve sa configuration. Ne pas restaurer un instantané pour changer de poste si des données plus récentes doivent être conservées.
## Validation du 22 décembre 2026 depuis zex22
Après redémarrage, Kea démarrait avant enp0s8. Le fichier kea-securecorp.conf correspond au complément systemd /etc/systemd/system/kea-dhcp4-server.service.d/securecorp.conf de la passerelle. Service relancé et bail confirmé. Refaire un démarrage à froid pour confirmer la correction.

| Test | Résultat |
|---|---|
| Route par défaut et bail | 192.168.10.1 et 192.168.10.100 |
| soc.securecorp.test | 192.168.20.10, alerte 1000101 |
| blocked.securecorp.test | Drop 1000102 depuis 192.168.10.100 |
| HTTPS example.com | HTTP 200 et compteur NAT du LAN non nul |
| HTTPS www.securecorp.test | 200 avec certificat vérifié explicitement |
| En-tête X-SecureCorp-Test avec valeur verify-waf | 403 par la règle locale 1000201 |

### Serveur web
Apache existant conservé sur le port 80. Site HTTPS séparé sur 443. Paquets libapache2-mod-security2 et modsecurity-crs avec 32 fichiers de règles inclus. Le test 403 vérifie la règle locale uniquement. Fichiers dans web/. Le certificat autosigné est valable 180 jours. Son empreinte SHA-256 a été comparée sur le serveur et Kali. Le certificat public est dans ~/soclab.crt sur Kali, sans modification du magasin de confiance global. Pour reproduire le test depuis Kali, utiliser curl --cacert ~/soclab.crt https://www.securecorp.test/. Les navigateurs pourront afficher un avertissement de confiance. Le tableau de bord Wazuh est accessible sur https://soc.securecorp.test.
## Wazuh 4.14.12 — 22 décembre 2026
Manager local Node2 sur ubuntu24. Agents 001 fw01 sur ubuntga et 002 pc01 sur zex22 actifs après redémarrage du manager. Collecte TCP 1514, API sur 127.0.0.1:55000 uniquement. Les inscriptions TCP 1515 ont été désactivées après enrôlement dans la section auth de /var/ossec/etc/ossec.conf. Le dépôt APT Wazuh de la passerelle est désactivé pour éviter de dépasser la version du manager. Mettre à jour le manager avant les agents. Le fichier /soc.swap de 1 Gio sur ubuntu24 est actif uniquement pour cette session de démarrage. Il reste environ 8 Gio libres sur la racine. Surveiller la croissance des journaux. L’indexeur, le tableau de bord et la détection de vulnérabilités ont été activés ensuite.

Sur ubuntu24, consulter les agents avec sudo /var/ossec/bin/agent_control -l et les alertes avec sudo tail -f /var/ossec/logs/alerts/alerts.json. Les fichiers wazuh/ contiennent les ajouts de configuration et scripts de laboratoire. configure.sh suppose les paquets déjà installés et les agents configurés. Il ne désactive pas automatiquement les inscriptions après enrôlement.

| Heure UTC | Origine | Règle observée |
|---|---|---|
| 09:18:00 | fw01 | 86601, alerte et blocage DNS Suricata |
| 09:21:54 | fw01 | 86601, requête DNS depuis Kali après exclusion des événements stats |
| 09:21:54 | Node2 | 30411, refus ModSecurity et 31101, accès HTTP 403 |

La règle native 30411 a déclenché sur le refus. La règle locale 110201 ne constitue pas une détection supplémentaire vérifiée. Les événements stats de Suricata restent sur la passerelle. Aucune nouvelle erreur de décodage JSON observée entre 09:20:52 et la fin des tests.
