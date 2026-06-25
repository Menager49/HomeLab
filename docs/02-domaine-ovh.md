# 2. Mise en place du domaine OVH

On configure ici le nom de domaine (acheté chez OVH) pour qu'il pointe vers le
VPS, et on crée les **clés API OVH** qui permettront à Traefik de générer
automatiquement les certificats TLS (challenge DNS Let's Encrypt).

## 2.1 Acheter le domaine

Achetez votre domaine depuis l'espace client OVH (ex. `mondomaine.fr`).
Dans toute la suite, remplacez `mondomaine.fr` par votre domaine réel.

## 2.2 Configurer la zone DNS

Dans **OVH → Noms de domaine → mondomaine.fr → Zone DNS**, ajoutez les
enregistrements suivants, où `IP_VPS` est l'IP publique de votre VPS :

| Type | Sous-domaine        | Cible    | Rôle                                   |
|------|---------------------|----------|----------------------------------------|
| A    | `@` (racine)        | `IP_VPS` | Domaine racine                          |
| A    | `*` (wildcard)      | `IP_VPS` | Tous les sous-domaines → VPS            |
| A    | `pangolin`          | `IP_VPS` | Dashboard Pangolin                      |

> 💡 L'enregistrement **wildcard `*`** est pratique : chaque nouvelle ressource
> (`vaultwarden.mondomaine.fr`, `nextcloud.mondomaine.fr`…) pointera
> automatiquement vers le VPS, sans toucher à la zone DNS à chaque fois.

Attendez la propagation DNS (quelques minutes à quelques heures). Vérifiez :

```bash
dig +short pangolin.mondomaine.fr
# doit renvoyer IP_VPS
```

## 2.3 Créer les clés API OVH

Traefik utilise l'API OVH pour résoudre le **challenge DNS-01** et obtenir des
certificats wildcard (`*.mondomaine.fr`) sans exposer de port.

1. Rendez-vous sur : <https://api.ovh.com/createToken/>
2. Renseignez :
   - **Account ID / Login** : votre identifiant OVH
   - **Validity** : `Unlimited` (illimité)
   - **Rights** : ajoutez les droits suivants sur la zone DNS

| Méthode | Chemin           |
| ------- | ---------------- |
| GET     | `/domain/zone/*` |
| POST    | `/domain/zone/*` |
| PUT     | `/domain/zone/*` |
| DELETE  | `/domain/zone/*` |
| GET     | `/domain/zone/`  |

3. Validez. OVH vous fournit **trois valeurs** :
   - `Application Key`
   - `Application Secret`
   - `Consumer Key`

Conservez-les : elles iront dans le fichier `.env` du VPS (étape suivante) sous
les noms :

```env
OVH_KEY=<Application Key>
OVH_APP_SECRET=<Application Secret>
OVH_CONSUMER_KEY=<Consumer Key>
```

> Ces variables sont injectées dans le conteneur `traefik` via le
> [`docker-compose`](../config_pangolin/docker-compose.template.pangolin.yml) :
> `OVH_APPLICATION_KEY`, `OVH_APPLICATION_SECRET`, `OVH_CONSUMER_KEY`, avec
> `OVH_ENDPOINT=ovh-eu`.

## Étape suivante

➡️ [3. Installation de Pangolin sur le VPS](03-installation-pangolin.md)
