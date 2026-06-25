# 9. Nginx Proxy Manager & tunnel Newt

Dernière brique du serveur maison : la **VM Nginx**, placée dans la **DMZ**. Elle
héberge :

- **Nginx Proxy Manager (NPM)** : reverse proxy local + interface d'admin ;
- **GoAccess** : analyse des logs d'accès ;
- **Newt** : le client de tunnel qui relie cette VM au VPS Pangolin.

Référence compose : [`config_nginx/docker-compose.template.VM_Nginx.yml`](../config_nginx/docker-compose.template.VM_Nginx.yml).

## 9.1 Créer la VM Nginx sur Proxmox

1. **Create VM**, OS **Ubuntu Server**.
2. **Hardware → Network Device** : bridge **`vmbr10`** (DMZ), *Firewall*
   **décoché**.
3. Installez Ubuntu Server.
4. Donnez-lui une **IP fixe** dans la DMZ, ex. `192.168.10.133` (= `IP_VM_Nginx`
   utilisée dans les port-forwards OPNsense). La passerelle est `192.168.10.1`
   (OPNsense).
5. Installez Docker + le plugin Compose (voir l'annexe
   [Installation de Docker](installation-docker.md)), puis configurez le
   `/etc/docker/daemon.json` de l'[étape 1](01-prerequis.md).

## 9.2 Déployer Nginx Proxy Manager + GoAccess

Créez un dossier `npm` et placez-y un `.env` et un `docker-compose.yml` (copie de
[`config_nginx/docker-compose.template.VM_Nginx.yml`](../config_nginx/docker-compose.template.VM_Nginx.yml)) :

```bash
mkdir -p ~/npm && cd ~/npm
cp /chemin/vers/docker-compose.template.VM_Nginx.yml docker-compose.yml
```

Fichier `~/npm/.env` :

```env
# IP de cette VM dans la DMZ (utilisée par GoAccess pour l'URL WebSocket)
IP_VM_NGINX=192.168.10.133
```

> La variable `IP_VM_NGINX` est consommée par le service `goaccess`
> (`--ws-url=ws://${IP_VM_NGINX}:7880`) dans le compose.

Lancez la pile :

```bash
docker compose up -d
docker compose ps
```


Ports exposés par cette pile (cohérents avec les port-forwards OPNsense de
l'étape 7) :

| Port   | Service                | Publié via OPNsense |
|--------|------------------------|---------------------|
| `80`   | NPM (HTTP)             | ✅                  |
| `443`  | NPM (HTTPS)            | ✅                  |
| `81`   | NPM (interface admin)  | ✅                  |
| `7881` | GoAccess (rapport web) | ✅                  |
| `7880` | GoAccess (WebSocket)   | interne             |

### 9.2.1 Premier accès à NPM

Interface d'admin : `http://IP_VM_Nginx:81` (ou via le port-forward depuis le
LAN). Identifiants par défaut au premier login :

```
Email    : admin@example.com
Password : changeme
```

Changez-les immédiatement.

## 9.3 Installer le tunnel Newt (systemd)

Newt relie cette VM au VPS Pangolin. Récupérez le `NEWT_ID` et le `NEWT_SECRET`
créés lors de l'ajout du site `home` ([étape 4](04-sites-pangolin.md)).

### 9.3.1 Installer le binaire

```bash
sudo curl -fsSL -o /usr/local/bin/newt \
  https://github.com/fosrl/newt/releases/latest/download/newt_linux_amd64
sudo chmod +x /usr/local/bin/newt
```

### 9.3.2 Fichier d'environnement `/etc/newt/newt.env`

```bash
sudo mkdir -p /etc/newt
```

```env
# /etc/newt/newt.env
NEWT_ID=le_newt_id_fourni_par_pangolin
NEWT_SECRET=le_newt_secret_fourni_par_pangolin
PANGOLIN_ENDPOINT=https://pangolin.mondomaine.fr
```

```bash
sudo chmod 600 /etc/newt/newt.env
```

### 9.3.3 Unité systemd `/etc/systemd/system/newt.service`

```ini
[Unit]
Description=Newt Tunnel
Wants=network-online.target
After=network-online.target

[Service]
Type=simple
User=root
Group=root
EnvironmentFile=/etc/newt/newt.env
ExecStart=/usr/local/bin/newt
Restart=always
RestartSec=5
UMask=0077

NoNewPrivileges=true
PrivateTmp=true

[Install]
WantedBy=multi-user.target
```

> `newt` lit `NEWT_ID`, `NEWT_SECRET` et `PANGOLIN_ENDPOINT` directement depuis
> les variables d'environnement fournies par `EnvironmentFile` : aucun argument
> en ligne de commande n'est nécessaire. Les options `NoNewPrivileges`,
> `PrivateTmp` et `UMask=0077` renforcent l'isolation du service.

### 9.3.4 Activer et démarrer

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now newt.service
sudo systemctl status newt.service
journalctl -u newt.service -f      # suivre l'établissement du tunnel
```

De retour dans Pangolin, le site **`home`** doit passer **Connected / Online**.

## 9.4 Certificat SSL wildcard (DNS challenge OVH)

Pour servir les services en HTTPS depuis NPM, générez un **certificat wildcard**
`*.mondomaine.fr` via un **DNS challenge** OVH (pas besoin d'exposer le port 80) :

1. Dans **Nginx Proxy Manager**, allez dans **SSL Certificates**.
2. Cliquez sur **Add SSL Certificate** → **Let's Encrypt**.
3. **Domain Names** : `*.mondomaine.fr` (ajoutez `mondomaine.fr` si besoin du
   domaine nu).
4. Cochez **Use a DNS Challenge**.
5. **DNS Provider** : **OVH**.
6. Collez les **clés API OVH** dans le bloc de credentials (celles créées à
   l'[étape 2](02-domaine-ovh.md)) :

   ```ini
   dns_ovh_endpoint = ovh-eu
   dns_ovh_application_key = VOTRE_APPLICATION_KEY
   dns_ovh_application_secret = VOTRE_APPLICATION_SECRET
   dns_ovh_consumer_key = VOTRE_CONSUMER_KEY
   ```

7. Renseignez votre **e-mail**, acceptez les conditions Let's Encrypt, puis
   **Save**.

> 💡 Un seul certificat wildcard couvre **tous** les sous-domaines : réutilisez-le
> ensuite dans chaque *Proxy Host* (onglet **SSL → choisir le certificat
> `*.mondomaine.fr`**).

## 9.5 Chaîne complète

```
Internet
   │  https://<service>.mondomaine.fr
   ▼
VPS : Traefik/Pangolin ──(tunnel Newt/WireGuard)──▶ VM Nginx (DMZ)
                                                       │
                                                  Nginx Proxy Manager
                                                       │
                                                  service final
```

Deux chemins d'accès coexistent :
- **Public** (depuis Internet) : via le VPS et le tunnel Newt → NPM.
- **Local** (depuis le LAN domestique) : via les **port-forwards OPNsense**
  (80/443/81/7881) directement vers NPM.

## Étape suivante

➡️ [10. Paramétrer la route vers la DMZ (côté box)](10-route-box.md)
— pour que les postes du LAN sachent atteindre la DMZ, avant de valider l'isolation et le routage.
