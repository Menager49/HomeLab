# 5. Création des ressources dans Pangolin

Une **ressource** publie un service interne derrière une URL HTTPS publique
(`https://<sous-domaine>.mondomaine.fr`), avec terminaison TLS et, au besoin,
authentification.

On illustre ici la création d'**1 ressource** qui expose un **service local du
VPS** à travers le site `local`. La pile de base
([`config_pangolin/docker-compose.template.pangolin.yml`](../config_pangolin/docker-compose.template.pangolin.yml))
n'embarque pas de service web local prêt à publier ; l'exemple ci-dessous prend
donc un service que **vous ajouteriez** à la pile (un Grafana, par exemple,
écoutant sur le port `3000`).

## 5.1 Ressource (→ service local)

1. Dans Pangolin : **Resources → Add Resource**.
2. **Name** : un nom parlant (ex. `grafana`).
3. **Site** : `local` *(le site local créé à l'étape précédente)*.
4. **HTTP Settings → Target** : `http://<conteneur>:<port>` (ex.
   `http://grafana:3000`) — nom du conteneur + port sur le réseau Docker
   `pangolin_frontend`.
5. **Health Check** : **activé**, avec la méthode **HTTP** → Pangolin vérifie
   périodiquement que la cible répond avant de lui router du trafic.
6. **Enable TLS** : **activé** → Traefik servira la ressource en HTTPS avec un
   certificat Let's Encrypt (wildcard `*.mondomaine.fr` via le challenge DNS OVH).
7. **Platform SSO** : **activé** → l'accès est protégé par l'authentification
   Pangolin : un utilisateur doit être connecté/autorisé pour atteindre le service.

Validez. La ressource est accessible via l'URL affichée par Pangolin
(ex. `https://grafana.mondomaine.fr`).

### 5.1.1 Pourquoi un nom de conteneur comme cible ?

Un service local exposé de cette façon n'a **pas besoin de publier de port sur
l'hôte** : il suffit qu'il soit rattaché au réseau Docker `pangolin_frontend`.
Pangolin/Traefik, sur ce même réseau, l'atteint alors par son **nom de
conteneur** — c'est exactement le rôle d'un site **Local**. Pensez aussi à
configurer le service pour son URL publique si besoin (ex. variable
`GF_SERVER_ROOT_URL` pour Grafana).

## 5.2 Modèle pour les ressources suivantes

Pour chaque nouveau service, répétez la même logique :

| Champ            | Service local (VPS)         | Service maison (tunnel `home`)                |
| ---------------- | --------------------------- | --------------------------------------------- |
| **Site**         | `local` (Local)             | `home` (Newt)                                 |
| **Target**       | `http://<conteneur>:<port>` | `http://IP_VM_NGINX:80` (puis aiguillage NPM) |
| **Health Check** | activé (HTTP)               | activé (HTTP)                                  |
| **Enable TLS**   | activé                      | Désactivé                                     |
| **Platform SSO** | selon le service            | selon le service                              |

> ℹ️ Côté `home`, **toutes** les ressources ciblent la VM Nginx
> (`IP_VM_NGINX:80`) : c'est **NPM** qui distribue ensuite vers le bon service
> selon le nom de domaine. Détails et exemples à l'[étape 12](12-test-chaine.md)
> et à l'[étape 13](13-heberger-services.md).

> 🔐 **Platform SSO** : à activer pour les interfaces d'admin (Grafana, etc.).
> À **désactiver** pour les services qui gèrent leur propre authentification et
> doivent rester publics (ex. Vaultwarden, qui doit être joignable par les
> clients sans passer par le SSO Pangolin). Voir l'[étape 13](13-heberger-services.md).

## Étape suivante

➡️ [6. Mise en place du serveur maison — Proxmox](06-proxmox.md)
