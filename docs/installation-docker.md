# Annexe — Installation de Docker (dépôt officiel)

Cette annexe installe **Docker Engine** et le plugin **Compose** depuis le dépôt
APT **officiel** de Docker — méthode recommandée sur Ubuntu/Debian. À réaliser sur
**chaque hôte qui exécute Docker** : le VPS, la VM Nginx et toute VM de services
de la DMZ.

> ℹ️ Procédure écrite pour **Ubuntu**. Sur **Debian**, remplacez `ubuntu` par
> `debian` dans les deux URL `download.docker.com/linux/...` ci-dessous.

## 1. Installer les prérequis

```bash
sudo apt update
sudo apt install -y ca-certificates curl gnupg
```

## 2. Ajouter la clé GPG officielle de Docker

```bash
sudo install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg
sudo chmod a+r /etc/apt/keyrings/docker.gpg
```

## 3. Ajouter le dépôt Docker

```bash
echo \
"deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu \
$(. /etc/os-release && echo "$VERSION_CODENAME") stable" | \
sudo tee /etc/apt/sources.list.d/docker.list > /dev/null
```

## 4. Installer Docker Engine + Compose

```bash
# mettre à jour le dépôt
sudo apt update

# installer docker
sudo apt install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
```

## 5. Vérifier l'installation

```bash
docker --version
docker compose version
```

## 6. (Optionnel) Utiliser Docker sans `sudo`

```bash
sudo usermod -aG docker "$USER"
# puis se reconnecter (ou : newgrp docker)
```

---

> ➡️ **Étape suivante indispensable** : configurer les plages réseau par défaut
> de Docker (`/etc/docker/daemon.json`) **avant** le premier `docker compose up`,
> pour éviter toute collision avec vos réseaux `192.168.x`. Voir
> [1. Prérequis — Configurer les plages réseau de Docker](01-prerequis.md).
