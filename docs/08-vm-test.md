# 8. Créer la VM de test dans la DMZ

Avant de déployer Nginx Proxy Manager et de publier des services, créez une VM
simple dans la DMZ. Elle sert de cible neutre pour valider le routage, le
cloisonnement OPNsense et, plus tard, la chaîne complète Pangolin → Newt → NPM.

## 8.1 Créer la VM sur Proxmox

1. **Create VM**, OS au choix (Ubuntu Server suffit).
2. **Hardware → Network Device** : bridge **`vmbr10`** (DMZ), *Firewall* décoché.
3. Configurez sa passerelle par défaut sur `192.168.10.1` (OPNsense).

## 8.2 Vérifier le routage de base

Sur la VM de test :

```bash
ip route show
ping -c 3 8.8.8.8
```

Résultat attendu :

```text
default via 192.168.10.1 dev ens18 ...
```

La VM doit sortir vers Internet via OPNsense. Les tests d'isolation DMZ → LAN
seront faits à l'[étape 11](11-tests-opnsense.md), une fois la VM Nginx créée.

## 8.3 Servir une page de test (Docker)

Pour disposer d'une cible HTTP neutre sur le port 80, déployez un mini serveur
web. Le dossier [`config_vm_test/`](../config_vm_test) du dépôt contient le
nécessaire :

- [`index.html`](../config_vm_test/index.html) — une page « Hello World! » ;
- [`docker-compose.template.yml`](../config_vm_test/docker-compose.template.yml) — un conteneur
  `nginx:alpine` qui sert ce fichier sur le port 80 (aucune commande à préciser,
  c'est le comportement par défaut de nginx).

> Prérequis : Docker installé sur la VM (voir [Annexe — Docker](installation-docker.md)).
> Sur une VM de la DMZ, appliquez aussi le `daemon.json` de l'[étape 1](01-prerequis.md)
> pour éviter la collision réseau Docker ↔ DMZ.

Copiez le dossier sur la VM, puis créez votre `docker-compose.yml` à partir du
modèle :

```bash
cd config_vm_test
cp docker-compose.template.yml docker-compose.yml
```
Créé les certificats pour le https avec :

```bash
sudo openssl req -x509 -nodes -days 365 -newkey rsa:2048 -keyout key.pem -out cert.pem -subj "/CN=IP_VM_TEST"
```
Note : pensé à changer l'ip de la VM TEST

Vérifié que les certificats :

```bash
head cert.pem
```

Il doit commencer par 
```bash
-----BEGIN CERTIFICATE-----
```

Vérifier les fichiers :

config_vm_test/
├── cert.pem
├── default.conf
├── docker-compose.yml
├── index.html
├── key.pem
└── test-connectivity.sh

Lancez la pile (conteneurs HTTP et HTTPS) :

```bash
sudo docker compose --profile http --profile https up -d
```

Vérifiez **en local sur la VM** (isole l'applicatif du réseau) :

```bash
curl http://IP_VM_TEST:80     # doit renvoyer le HTML "Hello World!"

# Vérifier aussi le HTTPS
curl -k https://IP_VM_TEST:443 
```
Note : pensé à précisé -k pour le certificat auto-signé


L'accès **depuis le LAN** (`curl http://IP_VM_TEST/`) sera validé à l'[étape 11](11-tests-opnsense.md) :
il suppose la route LAN → DMZ en place (cf. [étape 10](10-route-box.md)).

## Étape suivante

➡️ [9. Nginx Proxy Manager & tunnel Newt](09-nginx-proxy-manager.md)
