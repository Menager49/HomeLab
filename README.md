# Homelab — Héberger ses propres services derrière un VPS

Ce dépôt documente la mise en place d'un **homelab** permettant d'héberger ses
propres services auto-hébergés (Vaultwarden, Nextcloud, etc.) de façon sécurisée
et accessible depuis Internet, **sans exposer directement son réseau domestique**.

L'exposition se fait via un **VPS public** qui sert de passerelle (reverse proxy +
tunnel chiffré). Le serveur à la maison reste derrière sa box, sans ouverture de
port, et se connecte au VPS par un tunnel sortant.

---

## Architecture

```
                                  Internet
                                     │
                                     ▼
                         ┌───────────────────────┐
                         │       VPS public      │
                         │   (IP fixe, OVH/...)  │
                         │  Pangolin · Traefik   │
                         │  Gerbil · CrowdSec    │
                         └───────────┬───────────┘
                                     │  Newt (sortant,  chiffré)
                                     ▼
        ═══════════════ Serveur maison — Proxmox ═══════════════

   x···················· LAN domestique (192.168.0.0/24) ····················x
   :                                                                         :
   :   ┌──────────────────┐               ┌───────────────────────┐          :
   :   │  Laptop (config) │               │      OPNsense (VM)    │          :
   :   │   192.168.0.10   │───────────────│  WAN   192.168.0.13   │          :
   :   └──────────────────┘               │  LAN   192.168.10.1   │          :
   :                                      └───────────┬───────────┘          :
   x·········································································x
                                                       │  DMZ
                                                       ▼
   x─·─·─·─·─·─·─·─·─ DMZ (192.168.10.0/24) ─·─·─·─·─·─·─·─·─·─·─·─·─·─·─·─x
   |                                                                       |
   |                       ┌────────────────────────┐                      |
   |                       │       VM Nginx         │                      |
   |                       │     192.168.10.133     │                      |
   |                       │  Newt · NPM · GoAccess │                      |
   |                       └───────────┬────────────┘                      |
   |                       ┌───────────┴────────────┐                      |
   |             ┌─────────┴──────────┐   ┌─────────┴──────────┐           |
   |             │     VM Vault       │   │   VM Nextcloud     │           |
   |             │   192.168.10.134   │   │   192.168.10.135   │           |
   |             │   (Vaultwarden)    │   │    (Nextcloud)     │           |
   |             └────────────────────┘   └────────────────────┘           |
   |                                                                       |
   x─·─·─·─·─·─·─·─·─·─·─·─·─·─·─·─·─·─·─·─·─·─·─·─·─·─·─·─·─·─·─·─·─·─·─·─x
```

> Cadre **pointillé** = réseau **LAN** ; cadre **tiret-point** = réseau **DMZ**.
> Les IP du laptop, de la VM Vault et de la VM Nextcloud sont des **exemples**
> (mêmes sous-réseaux que le reste de l'infra).

- **Pangolin** : interface d'administration + gestion des tunnels et des ressources.
- **Traefik** : reverse proxy, terminaison TLS (certificats Let's Encrypt via OVH).
- **Gerbil** : serveur WireGuard intégré, gère les tunnels entrants.
- **Newt** : client de tunnel installé sur la VM Nginx (DMZ), connexion sortante.
- **CrowdSec** : détection et blocage des comportements malveillants (analyse des
  logs Traefik + logs de l'hôte `auth.log`/`syslog`/journald).
- **Proxmox** : hyperviseur du serveur maison (Dell Wyse), héberge les VM.
- **OPNsense** : pare-feu/routeur isolant la **DMZ** du LAN domestique.
- **Nginx Proxy Manager + GoAccess** : reverse proxy local et analyse des logs.
- **VM Vault / VM Nextcloud** : VM de services dans la DMZ, derrière la VM Nginx.
- **Laptop (config)** : poste d'administration sur le LAN domestique.

---

## Pile logicielle (sur le VPS)

Voir [`config_pangolin/docker-compose.template.pangolin.yml`](config_pangolin/docker-compose.template.pangolin.yml).

| Service     | Image                  | Rôle                                                                 |
|-------------|------------------------|---------------------------------------------------------------------|
| `pangolin`  | `fosrl/pangolin:1.19.2`| Dashboard + API de gestion                                          |
| `gerbil`    | `fosrl/gerbil:1.4.2`   | Serveur WireGuard (tunnels entrants), expose aussi 80/443           |
| `traefik`   | `traefik:v3.6`         | Reverse proxy + TLS (réseau partagé avec Gerbil)                    |
| `crowdsec`  | `crowdsecurity/crowdsec`| Sécurité : analyse des logs Traefik + logs hôte, plugin bouncer Traefik |

---

## Pile logicielle (sur la VM Nginx — serveur maison)

Voir [`config_nginx/docker-compose.template.VM_Nginx.yml`](config_nginx/docker-compose.template.VM_Nginx.yml).

| Service                | Rôle                                                  |
|------------------------|-------------------------------------------------------|
| `nginx-proxy-manager`  | Reverse proxy local, aiguillage vers les services     |
| `goaccess`             | Analyse des logs d'accès NPM                           |
| `goaccess-web`         | Interface web des rapports GoAccess                    |
| `newt` *(systemd)*     | Client de tunnel vers Gerbil/Pangolin (connexion sortante) |

---

## Sommaire du tutoriel

Les étapes sont numérotées dans l'**ordre de réalisation conseillé** ; le numéro
en tête de chaque fichier `docs/NN-*.md` correspond à cet ordre.

**Partie A — Le VPS (passerelle publique)**

1. [Prérequis](docs/01-prerequis.md)
2. [Mise en place du domaine OVH (DNS + clés API)](docs/02-domaine-ovh.md)
3. [Installation de Pangolin sur le VPS](docs/03-installation-pangolin.md)
4. [Création des sites dans Pangolin](docs/04-sites-pangolin.md)
5. [Création des ressources dans Pangolin](docs/05-ressources-pangolin.md)

**Partie B — Le serveur maison (Proxmox + DMZ)**

6. [Mise en place du serveur maison — Proxmox](docs/06-proxmox.md)
7. [Mise en place d'OPNsense](docs/07-opnsense.md)
8. [Créer la VM de test dans la DMZ](docs/08-vm-test.md)
9. [Nginx Proxy Manager & tunnel Newt](docs/09-nginx-proxy-manager.md)

**Partie C — Vérification & services**

10. [Paramétrer la route vers la DMZ (côté box)](docs/10-route-box.md)
11. [Valider la configuration OPNsense (tests de connectivité)](docs/11-tests-opnsense.md) — automatisable via [`test-connectivity.sh`](test-connectivity.sh)
12. [Tester la chaîne complète (VM de test)](docs/12-test-chaine.md)


> Résumé : préparer le VPS et déclarer le site `home` (étapes 1 → 5), monter le
> serveur maison, créer la DMZ et établir le tunnel Newt (6 → 9), paramétrer la
> route LAN → DMZ et valider l'isolation puis la chaîne complète (10 → 12), et


**Annexes** (référencées par plusieurs étapes)

- [Installation de Docker (dépôt officiel)](docs/installation-docker.md) — à
  appliquer sur chaque hôte Docker (VPS, VM Nginx, VM de services).

---

## Fichiers de configuration

### VPS — dossier [`config_pangolin/`](config_pangolin/)

C'est le dossier de déploiement de la pile Pangolin (là où tourne
`docker compose`). Les fichiers `*.template` sont des **modèles** : recopiez-les
en **retirant `.template` du nom** pour obtenir le fichier final. Les
`config/*.template.yml` sont rendus automatiquement par le script
[`deploy.sh`](deploy.sh) via `envsubst` (injection des variables du `.env`) ; le
`docker-compose.template.pangolin.yml` doit en revanche être copié à la main en
`docker-compose.yml` — c'est ce fichier que `deploy.sh` (`docker compose up`)
attend pour lancer la stack.

| Fichier                                            | Généré en…                             | Description                                                                 |
|----------------------------------------------------|----------------------------------------|-----------------------------------------------------------------------------|
| `docker-compose.template.pangolin.yml`             | `docker-compose.yml`                   | Pile VPS ; les variables `OVH_*` sont injectées au runtime depuis le `.env` |
| `.env.example`                                      | `.env`                                 | Domaine, mail ACME, secrets Pangolin/CrowdSec, clés API OVH                  |
| `config/config.template.yml`                       | `config/config.yml`                    | Configuration Pangolin                                                       |
| `config/traefik/traefik_config.template.yml`       | `config/traefik/traefik_config.yml`    | Configuration statique Traefik (entryPoints, ACME, plugins)                 |
| `config/traefik/dynamic_config.template.yml`       | `config/traefik/dynamic_config.yml`    | Routeurs/middlewares Traefik (CrowdSec, security-headers, badger…)         |
| `config/crowdsec-firewall-bouncer.template.yaml`   | `/etc/crowdsec/bouncers/crowdsec-firewall-bouncer.yaml` | Bouncer pare-feu CrowdSec (hôte, hors Docker) : bannissement iptables/nftables |
| `journalctl.yaml` · `syslog.yaml`                  | `config/crowdsec/acquis.d/`            | Sources de logs analysées par CrowdSec                                       |

Les variables substituées par `deploy.sh` sont `BASE_DOMAIN`,
`ACME_EMAIL`, `PANGOLIN_SECRET`, `CROWDSEC_LAPI_KEY` et
`CROWDSEC_FIREWALL_BOUNCER_KEY` ; les clés OVH
(`OVH_KEY`, `OVH_APP_SECRET`, `OVH_CONSUMER_KEY`) sont lues directement par
Docker Compose au lancement.

### Serveur maison & scripts

| Fichier                                    | Copie finale          | Description                                                                       |
|--------------------------------------------|-----------------------|----------------------------------------------------------------------------------|
| `docker-compose.template.VM_Nginx.yml`     | `docker-compose.yml`  | VM Nginx Proxy Manager + GoAccess (serveur maison)                               |
| `deploy.sh`                       | —                     | Génère les confs Pangolin/Traefik puis (re)déploie la stack VPS                  |
| `test-connectivity.sh`                     | —                     | Tests de connectivité/isolation DMZ↔LAN ([étape 11](docs/11-tests-opnsense.md))   |

> ⚠️ **Ne jamais committer** le fichier `.env`, le dossier `config/letsencrypt/`
> ni les bases de données. Voir [`config_pangolin/.gitignore`](config_pangolin/.gitignore).

---

## Informations

Version de la documentation : 1.0
Dernière mise à jour : 2026-06-25

## Avertissement

Cette documentation est fournie à titre indicatif.
Les commandes proposées peuvent modifier votre système,
vos données ou vos services.

Vérifiez votre environnement avant exécution.
L'auteur ne peut être tenu responsable des dommages résultant
d'une mauvaise utilisation.

## Auteur
Menager49
