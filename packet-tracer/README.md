# Réseau Cisco Packet Tracer

Responsable : Ikram Ech-charqy. Ouvrir [la topologie Earth Eyes](earth-eyes-network.pkt) dans Cisco Packet Tracer 9.0.1. Le fichier est la sauvegarde du projet réseau.

## Topologie et adressage

```text
Nœuds 1, 2, 3 ─────────────── Fa0/1–3 ┐
Server0 (cible MQTT / Syslog)  Fa0/4   │
Smartphone0 ⇄ Access Point0 ── Fa0/5   ├─ Switch0 Gi0/1 ═ 802.1Q ═ Gi0/0 Router0
PC0 (administration) ───────── Fa0/6   │                             Gi0/1 → ISP → internet-server
```

`IoT0` représente `noeud1`, le Raspberry Pi qui pilote la pompe. `IoT1` et `IoT2` représentent `noeud2` et `noeud3` du [simulateur Python](../iot/README.md). Le switch est un 2960-24TT et les routeurs sont des 2911. Les standards et l’adressage de la maquette sont définis par [le plan v4](../docs/Plan-projet-IoT-v4.pdf) et [le contrat d’intégration](../docs/contrats.md).

| VLAN | Usage | Sous-réseau | Passerelle | Port du switch | Adresses observées ou réservées |
| --- | --- | --- | --- | --- | --- |
| 10 | Capteurs | `192.168.10.0/24` | `192.168.10.1` | `Fa0/1–Fa0/3` | Baux `192.168.10.21` à `192.168.10.23` |
| 20 | Serveurs | `192.168.20.0/24` | `192.168.20.1` | `Fa0/4` | `192.168.20.10`, Server0 et destination MQTT/Syslog |
| 30 | Mobiles | `192.168.30.0/24` | `192.168.30.1` | `Fa0/5` | Baux DHCP, dont `192.168.30.21` |
| 99 | Administration | `192.168.99.0/24` | `192.168.99.1` | `Fa0/6` | Switch `192.168.99.2`, PC `192.168.99.21` |
| WAN | Router0 ↔ ISP | `203.0.113.0/30` | `203.0.113.1` (ISP) | — | `203.0.113.2` sur Router0 `Gi0/1` |
| Externe | Serveur de test | `198.51.100.0/24` | `198.51.100.1` (ISP) | — | `198.51.100.10` |

Le trunk `Gi0/1` de Switch0 transporte les VLAN 10, 20, 30 et 99 avec marquage 802.1Q. Router0 utilise le routage inter-VLAN par sous-interfaces `Gi0/0.10`, `.20`, `.30` et `.99`. Les pools DHCP `CAPTEURS`, `MOBILES` et `ADMIN` sont sur Router0, avec les adresses .1 à .20 exclues dans chacun de ces VLAN. Les serveurs sont adressés statiquement.

Le point d’accès relie `EarthEyes-WiFi` au VLAN 30. Il utilise le canal 6 en 2,4 GHz et WPA2-PSK avec AES. Les adresses WAN du laboratoire appartiennent à des plages de documentation pour le scénario simulé.

## Commandes de configuration

Le switch utilise `vlan`, `name`, `interface range`, `switchport mode access` et `switchport access vlan` pour les ports du tableau. La configuration de la liaison montante est :

```ios
interface GigabitEthernet0/1
 switchport mode trunk
 switchport trunk allowed vlan 10,20,30,99
```

Les sous-interfaces utilisent `encapsulation dot1Q` avec l’ID du VLAN et `ip address` avec la passerelle du tableau. Pour les trois pools DHCP, les commandes IOS sont `ip dhcp excluded-address`, `ip dhcp pool`, `network` et `default-router`.

L’ACL est appliquée **en entrée** sur `Gi0/0.10`. Elle autorise les requêtes DHCP client vers serveur et les connexions TCP des capteurs vers les ports MQTT du serveur `192.168.20.10`. Le refus final couvre les autres flux IPv4 routés depuis le VLAN 10. Les communications de couche 2 au sein de ce VLAN ne traversent pas cette ACL.

```ios
ip access-list extended SECURITE_IOT
 permit udp any eq 68 any eq 67
 permit tcp 192.168.10.0 0.0.0.255 host 192.168.20.10 eq 1883
 permit tcp 192.168.10.0 0.0.0.255 host 192.168.20.10 eq 8883
 deny ip any any
interface GigabitEthernet0/0.10
 ip access-group SECURITE_IOT in
```

Le port 1883 est prévu dans le scénario réseau du plan. Le broker Mosquitto du livrable Python écoute uniquement en TLS sur 8883. Router0 applique le PAT aux VLAN 20, 30 et 99. Le VLAN 10 reste hors du PAT.

```ios
interface GigabitEthernet0/0.20
 ip nat inside
interface GigabitEthernet0/0.30
 ip nat inside
interface GigabitEthernet0/0.99
 ip nat inside
interface GigabitEthernet0/1
 ip address 203.0.113.2 255.255.255.252
 ip nat outside
 no shutdown
access-list 1 permit 192.168.20.0 0.0.0.255
access-list 1 permit 192.168.30.0 0.0.0.255
access-list 1 permit 192.168.99.0 0.0.0.255
ip nat inside source list 1 interface GigabitEthernet0/1 overload
ip route 0.0.0.0 0.0.0.0 203.0.113.1
logging host 192.168.20.10
service timestamps log datetime msec
```

Router0 et Switch0 envoient leurs événements vers le collecteur UDP 514, visible dans `Server0 > Services > SYSLOG`. L’IOS simulé a signalé que `logging trap informational` n’était pas pris en charge. La configuration a été sauvegardée avec `copy running-config startup-config`.

## État des vérifications

| Domaine | Observation dans le projet et les consoles ouvertes | Vérification à refaire |
| --- | --- | --- |
| VLAN et trunk | `show vlan brief` affiche les quatre VLAN sur les ports prévus. `show interfaces trunk` affiche `Gi0/1` en 802.1Q, état `trunking`. | Contrôler les VLAN autorisés et l’état des sous-interfaces avec `show ip interface brief` et `show ip route`. Tester un trajet inter-VLAN autorisé depuis le PC. |
| DHCP et Wi-Fi | `show ip dhcp binding` affiche trois baux capteurs, un mobile et un poste d’administration. Le point d’accès affiche le SSID prévu, le canal 6 et AES. | Renouveler les baux. Vérifier l’association WPA2 du smartphone et sa passerelle. |
| ACL | `show access-lists` affiche le DHCP, les deux ports MQTT et le refus final. La console confirme l’application à `Gi0/0.10` en entrée. | Employer un PDU TCP en mode Simulation pour chaque port MQTT admis vers Server0, puis TCP 80 et ICMP pour tester les refus. Vérifier les compteurs ACL. |
| NAT/PAT | `show ip nat translations` contient trois traductions ICMP du poste `192.168.99.21` vers `198.51.100.10`, via `203.0.113.2`. `show ip nat statistics` confirme les interfaces. | Depuis le PC, relancer `ping 198.51.100.10` et observer les entrées. Vérifier ensuite le scénario mobile. |
| Syslog | Server0 contient des événements de configuration et des changements d’état du WAN émis par Router0. | Sur une copie du fichier, provoquer un nouvel événement IOS et relever sa réception sur Server0. |

Les preuves ci-dessus concernent l’environnement simulé. Les essais TLS avec le broker réel sont consignés dans le [bilan IoT](../docs/iot-tests.md).
