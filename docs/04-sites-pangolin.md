# 4. Création des sites dans Pangolin

Dans Pangolin, un **site** représente un point d'extrémité où vivent vos services :
soit **en local sur le VPS**, soit **à distance via un tunnel** (le serveur maison
se connecte au VPS).

On crée ici **2 sites** :

| Site       | Type de connexion          | Où s'exécutent les services           |
|------------|----------------------------|---------------------------------------|
| `local`    | **Local**                  | Sur le VPS (conteneurs de la pile)    |
| `home`     | **Newt** (via systemd)     | Sur le serveur à la maison            |

## 4.1 Site `local` — type *Local*

Ce site cible les services qui tournent **directement sur le VPS** (conteneurs de
la pile, ou tout service que vous y ajouteriez — un Grafana, par exemple),
accessibles par Traefik sur le réseau Docker `pangolin_frontend`.

1. Dans Pangolin : **Sites → Add Site**.
2. **Name** : `local`
3. **Method / Type** : **Local**
4. Validez.

Aucun agent à installer : Pangolin/Traefik atteint ces services par leur nom de
conteneur (ex. `mon-service:3000`) sur le réseau Docker commun.

## 4.2 Site `home` — type *Newt* (tunnel, via systemd)

Ce site représente le **serveur à la maison**. Il établit un **tunnel sortant**
(Newt → Gerbil/WireGuard), donc **aucun port à ouvrir sur la box**.

### 4.2.1 Créer le site dans Pangolin

1. **Sites → Add Site**.
2. **Name** : `home`
3. **Method / Type** : **Newt**.
4. Pangolin affiche une commande/des identifiants de connexion contenant :
   - l'**endpoint** (ex. `https://pangolin.mondomaine.fr`)
   - un **NEWT_ID**
   - un **NEWT_SECRET**

   Conservez ces valeurs pour la configuration du service systemd ci-dessous.

### 4.2.2 Où installer le client Newt ?

Le client `newt` s'installe sur le **serveur à la maison**, en tant que service
systemd (démarrage auto + redémarrage en cas de coupure). Dans cette
architecture, il tourne précisément sur la **VM Nginx Proxy Manager** située dans
la DMZ.

➡️ L'installation complète du tunnel (binaire, `/etc/newt/newt.env`,
`/etc/systemd/system/newt.service`) est détaillée à l'étape
[9. Nginx Proxy Manager & tunnel Newt](09-nginx-proxy-manager.md). Gardez les
identifiants `NEWT_ID` / `NEWT_SECRET` affichés ici pour cette étape.

> Au préalable, vous devez avoir monté l'infrastructure maison : Proxmox et ses
> réseaux ([étape 6](06-proxmox.md)), puis OPNsense et la DMZ
> ([étape 7](07-opnsense.md)).

### 4.2.3 Vérifier la connexion

Une fois Newt lancé (étape 9), le site `home` doit apparaître **Connected /
Online** dans Pangolin. Le tunnel est établi : les ressources rattachées à ce
site pointeront vers les services du serveur maison.

## Étape suivante

➡️ [5. Création des ressources dans Pangolin](05-ressources-pangolin.md)
