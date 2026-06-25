# 10. Paramétrer la route vers la DMZ (côté box)

La plupart des box grand public ne savent **pas** router vers un sous-réseau
qu'elles ne gèrent pas (ici `192.168.10.0/24`) : un poste du LAN qui vise une VM
de la DMZ envoie alors ses paquets à la box (passerelle par défaut), qui les jette
→ `No route to host`. Résultat : les accès `LAN → DMZ` échouent **alors que la
configuration OPNsense est correcte** (le trafic part vers la mauvaise passerelle).

La solution : faire connaître la route `192.168.10.0/24 → IP_OPNSENSE_WAN` (l'IP
WAN d'OPNsense, qui, elle, sait router vers la DMZ). Deux approches ci-dessous.

## 10.1 Diagnostic

Depuis un poste du LAN, vérifiez par où il route vers la DMZ :

```bash
ip route get IP_VM_DMZ        # ex. ip route get 192.168.10.123
```

- ✅ Attendu : `… via IP_OPNSENSE_WAN dev …` → le poste route bien par OPNsense.
- ❌ Si vous voyez `via IP_BOX` (la box) ou `No route to host` → la route manque,
  appliquez l'une des solutions ci-dessous.

## 10.2 Solution recommandée : route statique sur la box

Si votre box le permet (souvent *Réseau → Routage / Routes statiques*), ajoutez
**une seule** route, valable pour **tous** les postes du LAN :

| Champ                 | Valeur                |
|-----------------------|-----------------------|
| Réseau de destination | `192.168.10.0`        |
| Masque                | `255.255.255.0` (/24) |
| Passerelle            | `IP_OPNSENSE_WAN`     |

La box renverra alors d'elle-même le trafic DMZ vers OPNsense : aucun réglage par
poste n'est nécessaire.

> ⚠️ Beaucoup de box grand public **n'offrent pas** de routes statiques (ou les
> ignorent pour le trafic local). Si c'est le cas, ou si la route ne prend pas
> effet, utilisez la solution de repli ci-dessous.

## 10.3 Repli : route par poste LAN

À défaut de route sur la box, ajoutez la route **sur chaque poste du LAN** qui
doit atteindre la DMZ.

### 10.3.1 Correctif temporaire (validation immédiate)

```bash
sudo ip route add 192.168.10.0/24 via IP_OPNSENSE_WAN
ip route get IP_VM_DMZ        # doit désormais afficher: via IP_OPNSENSE_WAN
```

### 10.3.2 Correctif persistant (NetworkManager — laptop WiFi/Ethernet)

La route ajoutée par `ip route add` est **perdue au reboot**. Pour la rendre
permanente, attachez-la à la connexion NetworkManager utilisée sur le réseau
maison :

```bash
# repérer le NOM de la connexion active (colonne NAME) :
sudo nmcli -g NAME,DEVICE connection show --active

# remplacer "MonSSID" par ce nom, puis :
nmcli connection modify "MonSSID" +ipv4.routes "192.168.10.0/24 IP_OPNSENSE_WAN"
nmcli connection up "MonSSID"
```

> La route est liée à la connexion (donc au SSID en WiFi) : elle ne s'appliquera
> que sur votre réseau maison, et est à reproduire sur la connexion **filaire** si
> vous utilisez parfois l'Ethernet. Sous **Netplan**, ajoutez plutôt sous
> l'interface : `routes: [{to: 192.168.10.0/24, via: IP_OPNSENSE_WAN}]` puis
> `sudo netplan apply`.

## Étape suivante

➡️ [11. Valider la configuration OPNsense (tests de connectivité)](11-tests-opnsense.md)
— une fois que `ip route get IP_VM_DMZ` renvoie bien `via IP_OPNSENSE_WAN`.
