# 1. Prérequis

Avant de commencer, vous devez disposer des éléments suivants.

## 1.1 Matériel / services

| Élément              | Détail                                                                 |
|----------------------|------------------------------------------------------------------------|
| **Un VPS public**    | Avec IP fixe publique. 2 vCPU / 2–4 Go RAM suffisent pour démarrer.     |
| **Un nom de domaine**| Acheté chez OVH dans ce tutoriel (ex. `mondomaine.fr`).                 |
| **Un serveur maison**| Le serveur qui hébergera réellement vos services (LAN, derrière la box).|

## 1.2 Système d'exploitation (VPS)

Une distribution Linux récente (Debian 12 ou Ubuntu 22.04/24.04 recommandée),
avec un accès **SSH** et un utilisateur disposant de `sudo`.

## 1.3 Logiciels à installer sur le VPS

- **Docker** et le plugin **Docker Compose** — voir l'annexe
  [Installation de Docker](installation-docker.md)
- **git**, **curl**, **gettext-base** (fournit `envsubst`, utilisé par `deploy.sh`)

Installez d'abord Docker en suivant l'[annexe dédiée](installation-docker.md),
puis les outils du tutoriel :

```bash
sudo apt update
sudo apt install -y git curl gettext-base
```

Vérification :

```bash
docker --version
docker compose version
envsubst --version
```

## 1.4 Configurer les plages réseau de Docker (sur **chaque** hôte Docker)

> ✅ **À faire sur toute VM qui exécute Docker** (VM Nginx, VM de
> services de la DMZ…), **avant** le premier `docker compose up`.

Par défaut, Docker crée ses réseaux de bridge dans `172.17.0.0/16`, puis `172.18`,
`172.19`… et peut aussi piocher dans `192.168.0.0/16`. Or, sur le serveur maison,
vos réseaux **physiques** utilisent justement `192.168.0.0/24` (LAN) et
`192.168.10.0/24` (DMZ). Si Docker crée un bridge dans l'un de ces sous-réseaux,
l'hôte se retrouve avec **deux interfaces sur le même réseau** : la table de
routage devient ambiguë et les règles iptables de Docker **cassent le routage de
la VM** (symptôme typiquement rencontré sur la VM Nginx).

Pour l'éviter durablement, contraignez les plages d'adresses **par défaut** de
Docker à un espace qui n'entre jamais en conflit avec vos réseaux `192.168.x`.
Créez `/etc/docker/daemon.json` :

```json
{
  "default-address-pools": [
    {
      "base": "172.30.0.0/16",
      "size": 24
    }
  ]
}
```

puis redémarrez Docker pour appliquer :

```bash
sudo systemctl restart docker
```

Docker découpera désormais ses réseaux en `/24` à l'intérieur de `172.30.0.0/16`
(`172.30.0.0/24`, `172.30.1.0/24`, …, soit 256 réseaux possibles), **jamais**
dans vos plages `192.168.x`.

## 1.5 Ports à ouvrir sur le VPS (firewall)

Le pare-feu du VPS doit autoriser au minimum :

| Port        | Protocole | Usage                                   |
|-------------|-----------|-----------------------------------------|
| `22`        | TCP       | SSH (administration)                    |
| `80`        | TCP       | HTTP (redirection + challenge ACME)     |
| `443`       | TCP/UDP   | HTTPS (et HTTP/3 QUIC en UDP)           |
| `51820`     | UDP       | Tunnel WireGuard (Gerbil)               |
| `21820`     | UDP       | Tunnel WireGuard (Gerbil, secondaire)   |

Exemple avec `ufw` :

```bash
sudo ufw allow 22/tcp
sudo ufw allow 80/tcp
sudo ufw allow 443
sudo ufw allow 51820/udp
sudo ufw allow 21820/udp
sudo ufw enable
```

> Ces ports correspondent à ceux exposés par le service `gerbil` dans
> [`config_pangolin/docker-compose.template.pangolin.yml`](../config_pangolin/docker-compose.template.pangolin.yml).

## Étape suivante

➡️ [2. Mise en place du domaine OVH](02-domaine-ovh.md)
