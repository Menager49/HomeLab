# 11. Valider la configuration OPNsense (tests de connectivité)

Après avoir monté OPNsense ([étape 7](07-opnsense.md)), créé les VM de la DMZ et
paramétré la route LAN → DMZ ([étape 10](10-route-box.md)), on
vérifie que la **politique de cloisonnement** est respectée :

| Règle attendue                                 | Sens                      |
| ---------------------------------------------- | ------------------------- |
| Tout le monde accède à **Internet**            | LAN → 🌐, DMZ → 🌐        |
| Le **LAN** peut joindre les services de la DMZ | LAN → DMZ (ports publiés) |
| La **DMZ ne peut PAS initier** vers le LAN     | DMZ → LAN ❌ (isolation)   |
|                                                |                           |

## 11.1 Plan d'adressage testé

> Les valeurs `IP_*` sont des **placeholders** : remplacez-les par les adresses
> réelles de votre réseau. Les sous-réseaux `192.168.0.0/24` (LAN) et
> `192.168.10.0/24` (DMZ) ainsi que la passerelle `192.168.10.1` sont ceux
> utilisés en exemple dans tout ce tutoriel.

| Hôte                | IP                | Zone              |
|---------------------|-------------------|-------------------|
| Laptop              | `IP_LAPTOP`       | LAN domestique    |
| Box / passerelle    | `IP_BOX`          | LAN domestique    |
| OPNsense (WAN)      | `IP_OPNSENSE_WAN` | LAN domestique    |
| OPNsense (LAN/DMZ)  | `192.168.10.1`    | DMZ (passerelle)  |
| VM Nginx            | `IP_VM_NGINX`     | DMZ               |
| VM Test             | `IP_VM_TEST`      | DMZ               |

## 11.2 Tester automatiquement (`test-connectivity.sh`)

Le script [`test-connectivity.sh`](../test-connectivity.sh) (à la racine du dépôt)
rejoue les tests de cette étape et **compare chaque résultat à la politique de
cloisonnement attendue** (et non « est-ce que ça répond ? »). Il détecte
automatiquement la zone de l'hôte (LAN ou DMZ) à partir de son IP, puis :

- vérifie les pings **autorisés** (Internet, LAN → DMZ) et **interdits**
  (DMZ → LAN : un hôte LAN joignable depuis la DMZ → `FAIL`) ;
- en option (`--ssh`), distingue un paquet **droppé** (timeout = bloqué ✅) d'un
  refus TCP (port joint).

### 11.2.1 Utilisation

Copiez le script sur chaque hôte à tester (laptop, VM Nginx, VM test), adaptez le
**bloc de configuration** en tête de fichier (ou les variables d'environnement) à
vos IP réelles, puis rendez-le exécutable :

```bash
# créer / coller le contenu du script et adapter le bloc de configuration
sudo nano test-connectivity.sh

# le rendre exécutable (réservé au propriétaire)
sudo chmod +x test-connectivity.sh
sudo chmod 700 test-connectivity.sh
```

Lancez-le ensuite :

```bash
./test-connectivity.sh            # pings seuls, zone auto-détectée
./test-connectivity.sh --ssh      # ajoute les tests SSH (DMZ -> LAN)
./test-connectivity.sh --zone dmz # force la zone si l'auto-détection échoue
```

Les IP peuvent aussi être passées par variables d'environnement, par ex. :

```bash
IP_VM_NGINX=192.168.10.133 IP_OPNSENSE_WAN=192.168.0.18 ./test-connectivity.sh
```

Le script termine avec le code de sortie **`0`** (politique respectée), **`1`**
(au moins un écart `FAIL`) ou **`2`** (zone non reconnue), ce qui le rend
utilisable en cron ou en CI.

> Les sections suivantes (11.3 et 11.4) détaillent les **résultats attendus** et
> leur interprétation — utiles pour comprendre ce que le script valide ou si vous
> préférez exécuter les tests à la main.

## 11.3 Matrice de connectivité (`ping -c 3`)

Légende : ✅ = 100 % reçu · ❌ = 100 % perdu · — = non testé

| Source ↓ \ Destination → | 8.8.8.8 | Box  | OPN WAN | Laptop | OPN DMZ | Nginx | VM test |
| ------------------------ | :-----: | :--: | :-----: | :----: | :-----: | :---: | :-----: |
| **Laptop** (LAN)         |    ✅    |  ✅   |    ✅    |   —    |    —    |   ✅   |    ✅    |
| **OPNsense** (WAN)       |    ✅    |  ✅   |    —    |   ✅    |    ✅    |   ✅   |    ✅    |
| **Nginx** (DMZ)          |    ✅    |  ❌   |    ❌    |   ❌    |    ✅    |   —   |    —    |
| **VM test** (DMZ)        |    ✅    | ⚠️ ✅ |    ❌    |   ❌    |    ✅    |   —   |    —    |

### 11.3.1 Tests SSH

| Depuis        | Vers          | Commande                   | Résultat  | Interprétation                       |
| ------------- | ------------- | -------------------------- | --------- | ------------------------------------ |
| Laptop (LAN)  | OPNsense WAN  | `ssh root@IP_OPNSENSE_WAN` | ✅ pass    | Admin du firewall depuis le LAN : OK |
| Laptop (LAN)  | Laptop (lui)  | `ssh user@IP_LAPTOP`       | ✅ pass    | Connexion locale : OK                |
| Nginx (DMZ)   | OPNsense WAN  | `ssh root@IP_OPNSENSE_WAN` | ⛔ *empty* | Bloqué (paquet droppé, ça « pend »)  |
| Nginx (DMZ)   | Laptop (LAN)  | `ssh user@IP_LAPTOP`       | ⛔ *empty* | Bloqué : DMZ → LAN interdit ✅        |
| VM test (DMZ) | OPNsense WAN  | `ssh root@IP_OPNSENSE_WAN` | ⛔ *empty* | Bloqué ✅                             |
| VM test (DMZ) | Laptop (LAN)  | `ssh user@IP_LAPTOP`       | ⛔ *empty* | Bloqué ✅                             |

> *empty* (la commande reste suspendue sans réponse) est le comportement
> **attendu** d'un paquet **droppé** par la règle `Block` : OPNsense ne renvoie
> rien, le client attend le timeout. C'est le signe que l'isolation fonctionne.

### 11.3.2 Vérifier la route par défaut des VM de la DMZ

Sur **la VM Nginx ET la VM test**, la passerelle par défaut doit être OPNsense
(`192.168.10.1`). Vérifiez :

```bash
ip route show
```

Résultat **attendu** (sur les deux VM) :

```
default via 192.168.10.1 dev ens18 ...
192.168.10.0/24 dev ens18 proto kernel scope link src 192.168.10.x
```

(le nom d'interface `ens18`/`eth0` peut varier).

- ✅ `default via 192.168.10.1` → la VM sort bien par OPNsense (NAT + filtrage).
- ❌ Une **autre** passerelle par défaut indique que la VM ne sort pas par
  OPNsense : corrigez sa configuration réseau avant d'interpréter les tests de
  cloisonnement.

> 💡 Lancé **depuis un hôte de la DMZ**, `test-connectivity.sh` affiche
> automatiquement la table de routage (`ip route show`), valide que la passerelle
> par défaut est bien `192.168.10.1`, et signale une éventuelle **route
> concurrente injectée par Docker** (collision réseau `192.168.10.0/24` via un
> bridge `br-*`, cf. [étape 1 — `daemon.json`](01-prerequis.md)).

## 11.4 Lecture des résultats

✅ **Ce qui est conforme :**

- **Accès Internet** : tous les hôtes pinguent `8.8.8.8` → le NAT *Outbound* de la
  DMZ et le routage WAN fonctionnent.
- **LAN → DMZ** : le laptop joint la VM Nginx et la VM test → le LAN peut consommer
  les services hébergés en DMZ (via la règle de passage WAN).
- **DMZ → LAN bloqué** : depuis Nginx et VM test, les pings et SSH vers
  `IP_OPNSENSE_WAN` (OPNsense WAN) et `IP_LAPTOP` (laptop) **échouent** → la règle
  `Block` *DMZ → 192.168.0.0/24* joue son rôle. **C'est le cœur de la sécurité de
  la DMZ.**
- **OPNsense** voit tout (il est aux deux pieds des réseaux) : normal.

### 11.4.1 (Optionnel) Durcir l'isolation DMZ → box

Si vous souhaitez qu'**aucune** machine de la DMZ ne joigne le LAN — **box
`IP_BOX` comprise** — vérifiez la règle `Block` (`Firewall → Rules → LAN`) :

1. **Source** = **`Network`** `192.168.10.0/24` (et **non** *Single host*).
2. **Destination** = `Network` `192.168.0.0/24` (inclut bien la box).
3. Règle `Block` placée **AVANT** le `Pass DMZ → any` (première règle qui
   correspond gagne).

Attendu après durcissement : `ping IP_BOX` depuis la DMZ → `100% loss`,
tandis que `ping 8.8.8.8` reste ✅ (sortie Internet via NAT).



## 11.5 Synthèse

| Objectif de sécurité / fonctionnel | Statut    |
|------------------------------------|-----------|
| Route LAN → DMZ (box sans hairpin) | ℹ️ Prérequis : route via `IP_OPNSENSE_WAN` (cf. [étape 10](10-route-box.md)) |
| DMZ → Internet                     | ✅ OK     |
| LAN → DMZ (services)               | ✅ OK     |
| DMZ → LAN hôtes (OPNsense WAN, laptop) | ✅ Bloqué |
| DMZ → box (durcissement)           | ⏳ Optionnel (règle `Block` → Source `Network`) |


## Étape suivante

➡️ Une fois ces tests réussis, la configuration OPNsense est validée. Vous pouvez
poursuivre avec le [12 test de la chaîne complète](12-test-chaine.md).
