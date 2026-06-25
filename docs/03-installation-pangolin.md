# 3. Installation de Pangolin sur le VPS

On déploie ici la pile complète (Pangolin, Gerbil, Traefik, CrowdSec) à partir de la l'installer de pangolin.

## 3.1 Récupérer les fichiers sur le VPS

Connectez-vous en SSH au VPS :

```bash
# Création du dossier de téléchargement de la config pangolin
mkdir -p ~/pangolin && cd ~/pangolin

# Télécharger l'installer
curl -fsSL https://static.pangolin.net/get-installer.sh | bash

# Lancer l'installation avec crowdsec
sudo ./installer --crowdsec
```

## 3.2 Paramétrage de l'installation

L'installer pose une série de questions. Répondez comme suit :

| Question de l'installer                      | Réponse                  |
| -------------------------------------------- | ------------------------ |
| Installation directory                       | `/opt/pangolin`          |
| Create the directory ?                       | `yes`                    |
| Set ownership to the current user ?          | `yes`                    |
| Pangolin Enterprise (Professional) version ? | `No`                     |
| Use PostgreSQL ?                             | `No`                     |
| Base domain                                  | `mondomaine.fr`          |
| Pangolin dashboard domain                    | `pangolin.mondomaine.fr` |
| Let's Encrypt email (SSL + login admin)      | `mon-email@example.com`  |
| Enable Gerbil (WireGuard tunnels) ?          | `Yes`                    |
| Configure email (SMTP, optional)             | `No`                     |
| Enable IPv6 on the server ?                  | `No`                     |
| Use MaxMind GeoLite2 ?                       | `Yes`                    |
| Proceed with the installation ?              | `Yes`                    |
| Run Pangolin with                            | `docker`                 |
| Install crowdsec                             | `Yes`                    |
| Manage crowdsec                              | `Yes`                    |

> **Email Let's Encrypt** : l'installer le demande pour *« SSL certificates and
> admin login »* et le champ est **obligatoire**. Il sert à la fois à
> l'**émission des certificats** TLS par Traefik (Let's Encrypt via le DNS
> challenge OVH, voir [3.2.2](#322-configuration-avancée)) et au **login du
> compte administrateur** Pangolin. La terminaison TLS publique se fait sur le
> VPS (client → Traefik en HTTPS) ; le segment interne vers la VM Nginx passe
> ensuite par le tunnel Newt.
>
> **Configure email (SMTP)** : fonctionnalité **optionnelle** (défaut `No`,
> recommandé pour une première installation). Elle peut être ajoutée plus tard ;
> si activée, il faut les détails du serveur SMTP (hôte, port, utilisateur, mot
> de passe).

### 3.2.1 Configuration initiale via le navigateur

Une fois l'installation terminée, ouvrez dans un navigateur la page de
configuration initiale :

```
https://pangolin.mondomaine.fr/auth/initial-setup
```

Cette page réclame un **setup token**. Retournez sur le terminal et récupérez-le
dans les logs Pangolin :

```bash
sudo docker compose logs pangolin
```

Cherchez le bloc suivant et recopiez la valeur du token :

```
=== SETUP TOKEN EXISTS ===
pangolin  | Token: aEZAEAE
```

Ici le token est `aEZAEAE` : c'est cette valeur qu'il faut recopier sur le site.

#### 3.2.1.1 Créer un compte administrateur

Terminez la configuration initiale de l'utilisateur administrateur :

- Collez le **setup token** récupéré dans les logs de Pangolin
- Saisissez votre **adresse e-mail d'administrateur**
- Définissez un **mot de passe sécurisé**
- Vérifiez votre e-mail (si l'envoi d'e-mails est configuré)

#### 3.2.1.2 Créer votre première organisation

Après vous être connecté :

- Saisissez le **nom de l'organisation** et sa **description**
- Cliquez sur **« Créer l'organisation »**



### 3.2.2 Configuration avancée


Dans une infrastructure **Pangolin auto-hébergée (self-hosted)**, **Traefik** joue le rôle de **proxy inverse (reverse proxy)**. Il reçoit le trafic HTTPS, demande les certificats auprès de **Let’s Encrypt**, puis redirige les requêtes vers les ressources Pangolin.

Un **certificate resolver** (résolveur de certificats) de Traefik est un bloc de configuration nommé qui indique à Traefik **comment obtenir et renouveler les certificats SSL/TLS**. Il définit notamment la méthode utilisée pour valider la propriété du domaine auprès de Let’s Encrypt et générer les certificats nécessaires.

```bash
# Aller dans le dossier du docker compose
cd /opt/pangolin

# Arrrêt des conteneurs
sudo docker compose down
```

Une fois la pile arrêtée, on modifie la configuration générée par l'installer
pour passer du **HTTP challenge** (par défaut) au **DNS challenge OVH**. Le DNS
challenge permet d'obtenir des **certificats wildcard** (`*.mondomaine.fr`) sans
exposer le port 80.

#### 3.2.2.1 Déploiement rapide

Le plus simple est de **ne pas modifier les fichiers à la main** : remplacez les
fichiers générés par l'installer par ceux fournis dans le dossier `config/` du
dépôt (versions déjà adaptées au DNS challenge OVH et à CrowdSec). Ces fichiers
sont des **templates** dont les valeurs sensibles (domaine, mail, secrets) sont
externalisées dans le `.env` (voir [3.3](#33-créer-le-fichier-env)) :

```bash
# Depuis le dossier de déploiement (à côté du docker-compose.yml)
config/
├── config.template.yml              → config/config.yml
└── traefik/
    ├── traefik_config.template.yml  → config/traefik/traefik_config.yml
    └── dynamic_config.template.yml  → config/traefik/dynamic_config.yml
```

Copiez ces fichiers par-dessus ceux générés par l'installer, renseignez le
`.env`, puis lancez le déploiement (voir [3.4](#34-lancer-pangolin)) :

```bash
# Le compose du dépôt : retirez « .template » du nom pour obtenir le
# docker-compose.yml attendu par deploy.sh (et par l'installer Pangolin)
cp docker-compose.template.pangolin.yml docker-compose.yml

cp .env.example .env   # puis renseignez les valeurs
./deploy.sh   # source .env + envsubst des templates + docker compose up -d
```

> **Convention de nommage** : tous les fichiers du dépôt suffixés `.template`
> sont des modèles. Quand vous les recopiez sur l'hôte, **retirez `.template` du
> nom** pour obtenir le fichier final (ex. `docker-compose.template.pangolin.yml`
> → `docker-compose.yml`). Les `config/*.template.yml` sont en plus rendus
> automatiquement par `deploy.sh` (`envsubst`) ; le `docker-compose.yml`, lui,
> doit être copié à la main — sans ce fichier, `deploy.sh` (`docker compose up`)
> échoue faute de fichier de configuration.

Le script `deploy.sh` charge le `.env` et génère les fichiers finaux à
partir des templates (`envsubst`) avant de (re)lancer la pile. La section
suivante détaille, fichier par fichier, les modifications appliquées si vous
préférez les comprendre ou les faire manuellement.


#### 3.2.2.2 Liste des modifications

Modifications apportées aux fichiers générés par l'installer pour passer au DNS
challenge OVH, activer le certificat wildcard et brancher CrowdSec.

##### 3.2.2.2.1 `config/traefik/traefik_config.yml`

Remplacez le bloc `httpChallenge` du résolveur par un `dnsChallenge` OVH :

```yaml
# Avant
certificatesResolvers:
  letsencrypt:
    acme:
      httpChallenge:
        entryPoint: web
```

```yaml
# Après
certificatesResolvers:
  letsencrypt:
    acme:
      dnsChallenge:
        provider: "ovh"
```

##### 3.2.2.2.2 `config/traefik/dynamic_config.yml`

Sous le routeur `next-router`, en dessous de `certResolver`, ajoutez le bloc
`domains` pour demander le certificat wildcard :

```yaml
    next-router:
      ...
      tls:
        certResolver: letsencrypt
        domains:
          - main: "mondomaine.fr"
            sans:
              - "*.mondomaine.fr"
```

Dans le middleware CrowdSec (`crowdsec:` → `plugin:` → `crowdsec:`), ajoutez le
chemin de la page de bannissement :

```yaml
    crowdsec:
      plugin:
        crowdsec:
          banHTMLFilePath: /etc/traefik/ban.html
          ...
```

##### 3.2.2.2.3 `docker-compose.yml`

Dans le conteneur **traefik**, ajoutez les variables d'environnement OVH
(lues depuis le `.env`, voir [3.3](#33-créer-le-fichier-env)) :

```yaml
  traefik:
    ...
    environment:
      - OVH_ENDPOINT=ovh-eu
      - OVH_APPLICATION_KEY=${OVH_KEY}
      - OVH_APPLICATION_SECRET=${OVH_APP_SECRET}
      - OVH_CONSUMER_KEY=${OVH_CONSUMER_KEY}
```

Dans le conteneur **crowdsec**, ajoutez les logs de l'hôte en lecture seule et
exposez le port de la LAPI **en local uniquement** (`127.0.0.1`), pour que le
firewall bouncer de l'hôte puisse l'interroger sans exposer la LAPI sur le
réseau :

```yaml
  crowdsec:
    ...
    ports:
      - 127.0.0.1:8080:8080
    volumes:
      - /var/log/auth.log:/var/log/auth.log:ro
      - /var/log/syslog:/var/log/syslog:ro
```

##### 3.2.2.2.4 `config/config.yml`

Dans `domains.domain1`, activez le certificat wildcard et le résolveur :

```yaml
domains:
    domain1:
        base_domain: "mondomaine.fr"
        prefer_wildcard_cert: true
        cert_resolver: "letsencrypt"
```


##### 3.2.2.2.5 Ajouter une page de bannissement — incluse dans le `deploy.sh`

Récupérez la page `ban.html` (référencée par `banHTMLFilePath` en
[3.2.2.2.2](#32222-configtraefikdynamic_configyml)) dans `config/traefik/` :

```bash
cd config/traefik
sudo wget https://raw.githubusercontent.com/maxlerebourg/crowdsec-bouncer-traefik-plugin/refs/heads/main/ban.html
```




#### 3.2.2.3 Sources CrowdSec — `config/crowdsec/acquis.d/`

Créez `config/crowdsec/acquis.d/syslog.yaml` :

```yaml
filenames:
  - /var/log/auth.log
  - /var/log/syslog
labels:
  type: syslog
```

Créez `config/crowdsec/acquis.d/journalctl.yaml` :

```yaml
source: journalctl
journalctl_filter:
  - "--directory=/var/log/host/"
labels:
  type: syslog
```

#### 3.2.2.4 Journaliser iptables dans journalctl

Pour que CrowdSec puisse analyser les paquets bloqués, ajoutez sur l'**hôte**
une règle de journalisation iptables :

```bash
iptables -A INPUT -j LOG --log-prefix "iptables: "
```

### 3.2.3 Protéger l'hôte avec le firewall bouncer

Par défaut, seules les requêtes transitant par Traefik sont protégées par le
bouncer CrowdSec. Pour étendre cette protection à votre système **hôte** (par
exemple aux connexions SSH), suivez les étapes ci-dessous.

#### 3.2.3.1 Installer le firewall bouncer

```bash
# Dans le dossier utilisateur
cd ~/pangolin

# Installer le dépôt CrowdSec
curl -s https://install.crowdsec.net | sudo sh

# Installer le firewall bouncer (iptables)
sudo apt install crowdsec-firewall-bouncer-iptables
```


#### 3.2.3.2 Générer une clé API

Générez une clé API que le firewall bouncer utilisera pour communiquer avec le
conteneur Docker CrowdSec :

```bash
sudo docker exec -it crowdsec cscli bouncers add vps-firewall
```

Collez la clé renvoyée dans le champ `CROWDSEC_FIREWALL_BOUNCER_KEY` du fichier .env

```bash
sudo nano /opt/pangolin/.env
```

Si besoin pour la `CROWDSEC_LAPI_KEY` il faut recréer le traefik-bouncer :

```bash
# Suppression 
sudo docker exec -it crowdsec cscli bouncers delete traefik-bouncer

# Création pour récupérer la clé
sudo docker exec -it crowdsec cscli bouncers add traefik-bouncer
```

Collez la clé renvoyée dans le champ `CROWDSEC_LAPI_KEY` du fichier .env

Puis redémarrez le service :

```bash
sudo systemctl restart crowdsec-firewall-bouncer
```

Relancer le `deploy`

```bash
sudo ./deploy.sh
```

#### 3.2.3.3 Vérifier la communication

Vérifiez que le firewall bouncer dialogue bien avec CrowdSec :

```bash
docker exec crowdsec cscli metrics
```

La sortie doit faire apparaître le bouncer `vps-firewall` :

```
+------------------------------------------------------------------+
| Local API Bouncers Metrics                                       |
+---------------------------+----------------------+--------+------+
| Bouncer                   | Route                | Method | Hits |
+---------------------------+----------------------+--------+------+
| traefik-bouncer           | /v1/decisions/stream | HEAD   | 2    |
| traefik-bouncer@10.0.4.20 | /v1/decisions        | GET    | 3    |
| vps-firewall              | /v1/decisions/stream | GET    | 84   | <---------
+---------------------------+----------------------+--------+------+
```






## 3.3 Créer le fichier `.env`

Toutes les valeurs sensibles ou propres à votre installation (domaine, mail,
secrets, identifiants OVH) sont centralisées dans un fichier `.env`. Elles sont
injectées dans les fichiers de configuration au déploiement :

- `deploy.sh` génère `config/config.yml`, `config/traefik/traefik_config.yml`
  et `config/traefik/dynamic_config.yml` à partir des templates `*.template.yml`
  (`envsubst`) — voir [3.2.2.1](#3221-déploiement-rapide) ;
- `docker compose` lit en plus directement les variables `OVH_*` (DNS challenge).

Partez du modèle fourni puis renseignez vos valeurs :

```bash
cp .env.example .env
nano .env
```

```env
# --- Domaine ---
# Les sous-domaines en sont dérivés (ex: pangolin.${BASE_DOMAIN})
BASE_DOMAIN=mondomaine.fr

# --- Mail ACME / Let's Encrypt ---
ACME_EMAIL=mon-email@example.com

# --- Secrets applicatifs ---
PANGOLIN_SECRET=votre_secret_pangolin                  # openssl rand -base64 32
CROWDSEC_LAPI_KEY=votre_cle_lapi_crowdsec              # voir 3.2.3.2
CROWDSEC_FIREWALL_BOUNCER_KEY=votre_cle_firewall       # voir 3.2.3.2

# --- OVH (certificats TLS via DNS challenge) ---
OVH_KEY=votre_application_key
OVH_APP_SECRET=votre_application_secret
OVH_CONSUMER_KEY=votre_consumer_key
```

> ⚠️ Respectez le nom `OVH_CONSUMER_KEY` (et non `OVH_CONSUMER`) : c'est celui
> attendu par le `docker-compose.yml` (`OVH_CONSUMER_KEY=${OVH_CONSUMER_KEY}`).
>
> 💡 `PANGOLIN_SECRET` reprend le secret généré par l'installer (présent dans
> `config/config.yml` avant le passage aux templates) ; `CROWDSEC_LAPI_KEY` est
> la clé du bouncer Traefik utilisée dans `dynamic_config.yml` ;
> `CROWDSEC_FIREWALL_BOUNCER_KEY` est la clé du firewall bouncer de l'hôte
> (voir [3.2.3.2](#3232-générer-une-clé-api)).

Protégez le fichier :

```bash
chmod 600 .env
```



## 3.4 Lancer Pangolin

Lancez le déploiement : le script charge le `.env`, génère les fichiers de
configuration à partir des templates (`envsubst`), puis (re)démarre la pile.

```bash
./deploy.sh
```

> Pour relancer la pile **sans** régénérer la configuration :
> `sudo docker compose up -d`.

Vérifiez l'état des conteneurs :

```bash
sudo docker compose ps
sudo docker compose logs -f traefik   # suivre l'obtention des certificats
```

## 3.5 `.gitignore` recommandé

Pour ne jamais publier de secrets :

```gitignore
.env

# Fichiers générés à partir des *.template.yml par deploy.sh
config/config.yml
config/traefik/traefik_config.yml
config/traefik/dynamic_config.yml

# Données runtime
config/letsencrypt/
config/crowdsec/db/
config/traefik/logs/
data/
*.mmdb
```

## Étape suivante

➡️ [4. Création des sites dans Pangolin](04-sites-pangolin.md)
