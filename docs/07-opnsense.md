# 7. Mise en place d'OPNsense

OPNsense est le **pare-feu/routeur** de la maison. Il sépare le **LAN domestique**
(`192.168.0.0/24`) de la **DMZ** (`192.168.10.0/24`) où vit la VM Nginx.

> ⚠️ **Mapping important** dans cette architecture :
> - le **WAN** d'OPNsense est connecté au **LAN domestique** (`vmbr0`) — c'est par
>   là qu'OPNsense reçoit Internet via la box ;
> - le **LAN** d'OPNsense est la **DMZ** (`vmbr10`, `192.168.10.0/24`).

## 7.1 Créer la VM OPNsense sur Proxmox

1. **Create VM** dans Proxmox, attachez l'ISO OPNsense.
2. Dans **Hardware**, ajoutez **deux cartes réseau** :
   - `net0` → bridge **`vmbr0`** (futur **WAN**), *Firewall* **décoché**.
   - `net1` → bridge **`vmbr10`** (futur **LAN/DMZ**), *Firewall* **décoché**.
3. Démarrez la VM et installez OPNsense sur le disque :
   - à l'invite de connexion de l'environnement live, utilisez le compte
     `installer` avec le mot de passe `opnsense` ;
   - attention : le clavier de l'installateur est en **QWERTY** par défaut ;
   - lors du choix du système de fichiers, sélectionnez **UFS** ;
   - terminez l'installation, retirez/détachez l'ISO, puis redémarrez la VM.

> 🔎 **Notez les adresses MAC** des deux cartes (Proxmox → VM → Hardware). Elles
> servent à identifier quel `vtnetX` correspond à `vmbr0`/`vmbr10` lors de
> l'assignation des interfaces (section 7.2).

## 7.2 Console OPNsense → Assign Interfaces

Cette étape se fait depuis la **console Proxmox de la VM OPNsense**, connecté en
direct sur la machine virtuelle, pas depuis l'interface web d'administration
OPNsense.

Dans le menu console OPNsense, choisissez **Assign interfaces** puis répondez :

```text
Do you want to configure VLANs now? [y/N] => N
Enter the WAN interface name: => vtnet0
Enter the LAN interface name: => vtnet1
Do you want to proceed? [y/N] => y
```

Mapping attendu dans cette architecture :

| Interface OPNsense | Interface VM | Bridge Proxmox | Rôle |
|--------------------|--------------|----------------|------|
| `WAN`              | `vtnet0`     | `vmbr0`        | LAN domestique / accès Internet via la box |
| `LAN`              | `vtnet1`     | `vmbr10`       | DMZ `192.168.10.0/24` |

> Vérifiez la correspondance `vtnetX` ↔ MAC ↔ bridge à l'aide des adresses MAC
> relevées en 7.1 avant de valider.

Ensuite, toujours depuis la **console Proxmox** de la VM OPNsense, ouvrez le
**Shell** et désactivez temporairement le filtrage pf :

```bash
pfctl -d
```

Vous pouvez alors accéder à l'interface web OPNsense depuis le LAN domestique
pour configurer le reste des paramètres.

## 7.3 System → Settings → Administration (activer SSH)

Depuis l'interface web OPNsense, activez l'accès SSH pour pouvoir administrer la
VM plus facilement sans repasser par la console Proxmox.

**System → Settings → Administration** :
- **Cocher** *Enable Secure Shell*
- Sauvegarder avec **Save**
- Appliquer les changements si OPNsense le demande

## 7.4 Interfaces → WAN (désactiver les filtres « réseaux privés »)

Le WAN d'OPNsense étant ici un **réseau privé** (le LAN domestique), il faut
lever les blocages par défaut :

**Interfaces → WAN** :
- **Décocher** *Block private networks*
- **Décocher** *Block bogon networks*

Sans ça, OPNsense bloquerait le trafic venant de `192.168.0.0/24` (considéré
comme « privé » donc illégitime sur un vrai WAN).

## 7.5 Désactiver les règles automatiques d'administration

Pour que les règles de filtrage restent explicites et maîtrisées :

**Firewall → Settings → Advanced** :
- **Cocher** *Disable administration anti-lockout rule*

**System → Settings → Administration** :
- **Cocher** *Disable web GUI redirect rule*

## 7.6 Interfaces → LAN (adresse de la DMZ)

**Interfaces → LAN** :
- **Cocher** *Enable Interface*
- **IPv4 Configuration Type** : `Static IPv4`
- **IPv4 address** : `192.168.10.1/24`

C'est la **passerelle de la DMZ**.

## 7.7 Services → DHCP (Dnsmasq) pour la DMZ

**Services → Dnsmasq DNS & DHCP → DHCP ranges** → *edit* :

| Champ         | Valeur           |
| ------------- | ---------------- |
| Interface     | `LAN`            |
| Start address | `192.168.10.100` |
| End address   | `192.168.10.199` |

Les VM de la DMZ obtiendront une IP dans cette plage. (On donnera de préférence
une **IP fixe** à la VM Nginx, ex. `192.168.10.133` — voir étape 9.)

## 7.8 Firewall → Aliases (réutilisables dans les règles)

**Firewall → Aliases** → créez trois alias :

| Name           | Type    | Content                                    |
| -------------- | ------- | ------------------------------------------ |
| `DMZ_VM_hosts` | Host(s) | IP des VM de la DMZ                         |
| `DMZ_VM_Nginx` | Host(s) | IP de la VM Nginx (ex. `192.168.10.133`)   |
| `DMZ_ports`    | Port(s) | Ports à ouvrir (ex. `22`, `80`, `443`)     |


Ces alias rendent les règles lisibles et faciles à maintenir (on ajoute un hôte
ou un port sans toucher aux règles).

## 7.9 Firewall → NAT → Outbound (sortie Internet de la DMZ)

**Firewall → NAT → Outbound** :
- **Mode** : `Hybrid outbound NAT`
- Ajoutez une règle :

| Champ                | Valeur                         |
|----------------------|--------------------------------|
| Interface            | `WAN`                          |
| Address Family       | `IPv4`                         |
| Protocol             | `TCP/UDP`                      |
| Source address       | `192.168.10.0/24` (Network)    |
| Source port          | `any`                          |
| Destination address  | `any`                          |
| Destination port     | `any`                          |
| Translation target   | `Interface address`            |

→ Les machines de la DMZ peuvent **accéder à Internet** (masquées derrière l'IP
WAN d'OPNsense).

## 7.10 Firewall → NAT → Port Forward (publier la VM Nginx)

**Firewall → NAT → Port Forward** : on redirige les ports entrants du WAN vers la
**VM Nginx** (`IP_VM_Nginx`, ex. `192.168.10.133`).

| Interface | Protocol | Dest. address | Dest. port | Redirect target | Redirect port | Description |
|-----------|----------|---------------|------------|-----------------|---------------|-------------|
| WAN       | TCP      | WAN address   | `HTTP` (80)  | `IP_VM_Nginx`  | `HTTP` (80)   | NPM HTTP    |
| WAN       | TCP      | WAN address   | `HTTPS` (443)| `IP_VM_Nginx`  | `HTTPS` (443) | NPM HTTPS   |
| WAN       | TCP      | WAN address   | `7881`       | `IP_VM_Nginx`  | `7881`        | GoAccess    |
| WAN       | TCP      | WAN address   | `81`         | `IP_VM_Nginx`  | `81`          | NPM Admin   |

> OPNsense crée automatiquement une règle de filtrage associée à chaque
> port-forward (option *Filter rule association*). Pensez à vérifier qu'elle
> autorise bien le trafic attendu.

## 7.11 Firewall → Rules

### 7.11.1 Règles WAN

**Firewall → Rules → WAN** → ajoutez ces règles :

1. **Autoriser le LAN domestique vers les services publiés en DMZ** :

| Champs           | Valeurs                    |
| ---------------- | -------------------------- |
| Action           | `Pass`                     |
| Interface        | `WAN`                      |
| Direction        | `in`                       |
| Protocol         | `TCP`                      |
| Source           | `192.168.0.0/24` (Network) |
| Destination      | `DMZ_VM_hosts` (alias)     |
| Destination port |  `DMZ_ports` (alias)       |

   → Autorise le **LAN domestique** à atteindre les services publiés de la DMZ,
   sur les seuls ports déclarés dans `DMZ_ports`.

2. **Autoriser le ping du LAN domestique vers OPNsense** :

| Champs      | Valeurs                    |
| ----------- | -------------------------- |
| Action      | `Pass`                     |
| Interface   | `WAN`                      |
| Direction   | `in`                       |
| Protocol    | `ICMP`                     |
| ICMP Type   | `echo request`             |
| Source      | `192.168.0.0/24` (Network) |
| Destination | `This Firewall`            |

3. **Autoriser le ping du LAN domestique vers la DMZ** :

| Champs      | Valeurs                     |
| ----------- | --------------------------- |
| Action      | `Pass`                      |
| Interface   | `WAN`                       |
| Direction   | `in`                        |
| Protocol    | `ICMP`                      |
| ICMP Type   | `echo request`              |
| Source      | `192.168.0.0/24` (Network)  |
| Destination | `192.168.10.0/24` (Network) |

> Dans OPNsense, utilisez le type **Network** pour les valeurs en `/24`. Le type
> **Single host** est réservé à une seule adresse IP, par exemple `192.168.10.133`.

### 7.11.2 Règles LAN (= DMZ)

**Firewall → Rules → LAN** → ajoutez **dans cet ordre** (l'ordre compte : la
première règle qui correspond gagne) :

1. **Bloquer DMZ → LAN domestique** (isolation) :

| Champs      | Valeurs                     |
| ----------- | --------------------------- |
| Action      | `Block`                     |
| Interface   | `LAN`                       |
| Direction   | `in`                        |
| Protocol    | `any`                       |
| Source      | `192.168.10.0/24` (Network) |
| Destination | `192.168.0.0/24` (Network)  |

2. **Autoriser DMZ → tout le reste** (Internet) :

| Champs      | Valeurs                     |
| ----------- | --------------------------- |
| Action      | `Pass`                      |
| Interface   | `LAN`                       |
| Protocol    | `any`                       |
| Source      | `192.168.10.0/24` (Network) |
| Destination | `any`                       |

→ Résultat : la DMZ peut sortir sur Internet **mais ne peut pas initier de
connexion vers le LAN domestique**. C'est tout l'intérêt d'une DMZ : si la VM
Nginx (exposée) est compromise, elle ne peut pas rebondir sur le réseau familial.

À la fin, dans **Firewall → Rules → LAN**, vérifiez l'ordre des règles et
réordonnez-les si nécessaire : la règle **Block DMZ → LAN domestique** doit être
placée au-dessus de la règle **Pass DMZ → tout le reste**. Appliquez ensuite les
changements.

> 📝 **Note** : dans la liste d'origine, ces deux dernières règles étaient
> classées sous « Rules → WAN » mais portaient `Interface : LAN`. Ce sont bien
> des règles **LAN** : créez-les sous **Firewall → Rules → LAN**.

## Étape suivante

➡️ [8. Créer la VM de test dans la DMZ](08-vm-test.md)

> ✅ Une fois les VM de la DMZ en place, validez le cloisonnement avec les tests
> de connectivité de l'[étape 11](11-tests-opnsense.md).
