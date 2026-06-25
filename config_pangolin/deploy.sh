#!/bin/bash
set -e

# Se place dans le dossier de déploiement Pangolin (à côté du docker-compose.yml)
cd "$(dirname "$0")"

# Charge les variables d'environnement (.env : domaine, mail, secrets, OVH)
if [ ! -f .env ]; then
  echo "Erreur : .env introuvable (cp .env.example .env puis renseigner les valeurs)." >&2
  exit 1
fi
set -a
source .env
set +a

# Variables autorisées pour la substitution (envsubst ne touche qu'à celles-ci)
VARS='${BASE_DOMAIN} ${ACME_EMAIL} ${PANGOLIN_SECRET} ${CROWDSEC_LAPI_KEY} ${CROWDSEC_FIREWALL_BOUNCER_KEY}'

# Génère les fichiers de conf à partir des templates
envsubst "$VARS" < config/config.template.yml                 > config/config.yml
envsubst "$VARS" < config/traefik/traefik_config.template.yml > config/traefik/traefik_config.yml
envsubst "$VARS" < config/traefik/dynamic_config.template.yml > config/traefik/dynamic_config.yml

# Page de bannissement du plugin CrowdSec (référencée par banHTMLFilePath).
# Sans ce fichier, Traefik refuse de charger le middleware crowdsec.
if [ ! -f config/traefik/ban.html ]; then
  curl -fsSL -o config/traefik/ban.html \
    https://raw.githubusercontent.com/maxlerebourg/crowdsec-bouncer-traefik-plugin/refs/heads/main/ban.html
fi

# (Re)déploie la stack Docker (publie le LAPI CrowdSec sur 127.0.0.1:8080)
sudo docker compose up -d

# Firewall bouncer hôte (hors Docker) : il interroge le LAPI via le port publié
# 127.0.0.1:8080, donc il doit être (re)démarré APRÈS la stack Docker.
# Rendu dans un fichier temporaire d'abord : si le template manque ou qu'envsubst
# échoue, set -e arrête le script AVANT d'écraser le fichier existant.
if [ -d /etc/crowdsec/bouncers ]; then
  # Attendre que le LAPI accepte les connexions sur le port publié
  for _ in $(seq 1 30); do
    curl -s -o /dev/null http://127.0.0.1:8080/ && break || sleep 1
  done
  tmp="$(mktemp)"
  envsubst "$VARS" < config/crowdsec-firewall-bouncer.template.yaml > "$tmp"
  sudo install -m 600 "$tmp" /etc/crowdsec/bouncers/crowdsec-firewall-bouncer.yaml
  rm -f "$tmp"
  sudo systemctl restart crowdsec-firewall-bouncer
fi
