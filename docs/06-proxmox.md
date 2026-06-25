# 6. Mise en place du serveur maison — Proxmox

Le serveur à la maison est un **Dell Wyse** sur lequel on installe **Proxmox VE**
(hyperviseur). Il hébergera deux VM :

- **OPNsense** : pare-feu / routeur qui isole une **DMZ** du reste du LAN.
- **VM Nginx** : reverse proxy local (Nginx Proxy Manager) + client tunnel Newt,
  placée **dans la DMZ**.

## 6.1 Installer Proxmox VE

1. Téléchargez l'ISO Proxmox VE depuis <https://www.proxmox.com/downloads>.
2. Créez une clé USB bootable et installez Proxmox sur le Dell Wyse.
3. Accédez à l'interface web : `https://IP_PROXMOX:8006`.

## 6.2 Créer les deux réseaux (bridges Linux)

On crée deux ponts réseau dans **Datacenter → (nœud) → System → Network** :

| Bridge   | Rôle                  | Détail                                                    |
|----------|-----------------------|----------------------------------------------------------|
| `vmbr0`  | **LAN**               | Relié à la carte réseau physique → réseau domestique     |
| `vmbr10` | **DMZ**               | Pont **interne** (sans port physique) → réseau isolé      |

- **`vmbr0`** connecte les VM au **LAN domestique** (`192.168.0.0/24` dans ce
  tutoriel). Il est associé à l'interface physique du Dell Wyse (ex. `enp0s31f6`).
- **`vmbr10`** est un pont **sans interface physique** (« Bridge ports » vide) :
  il forme un réseau **DMZ** (`192.168.10.0/24`) isolé, dont la seule sortie sera
  OPNsense.

Exemple de configuration `vmbr10` :

| Champ           | Valeur          |
|-----------------|-----------------|
| Name            | `vmbr10`        |
| Bridge ports    | *(vide)*        |
| IPv4/CIDR       | *(vide)*        |
| Autostart       | ✅              |

> 💡 Laisser `vmbr10` sans IP côté Proxmox : c'est OPNsense (et non l'hôte
> Proxmox) qui jouera la passerelle de la DMZ (`192.168.10.1`).

## 6.3 Désactiver le firewall Proxmox sur les bridges

Pour éviter que le pare-feu de Proxmox n'interfère avec celui d'OPNsense (qui
gère toute la sécurité), on **désactive le firewall Proxmox** au niveau des
cartes réseau des VM (`vmbr0` **et** `vmbr10`).

Cela se fait par VM, dans **Hardware → Network Device → décocher *Firewall***
(voir étapes 7 et 9). On laisse OPNsense maître du filtrage.

## 6.4 Schéma logique

```
                    Internet
                       │
              Box / routeur domestique
                       │  LAN 192.168.0.0/24
        ┌──────────────┴───────────────────────────┐
        │            Proxmox                       │
        │                                          │
        │   vmbr0 (LAN)            vmbr10 (DMZ)    │
        │      │                      │            │
        │   ┌──┴───────── OPNsense ───┴──┐         │
        │   │ WAN=vtnet0 (vmbr0)         │         │
        │   │ LAN=vtnet1 (vmbr10)=.1     │         │
        │   └────────────────────────────┘         │
        │                          │  DMZ 192.168.10.0/24
        │                   ┌──────┴────────┐       │
        │                   │  VM Nginx     │ .133  │
        │                   │  NPM + Newt   │       │
        │                   └───────────────┘       │
        └───────────────────────────────────────────┘
```

## Étape suivante

➡️ [7. Mise en place d'OPNsense](07-opnsense.md)
