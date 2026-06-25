# 12. Tester la chaîne complète (VM de test)

Avant de publier de vrais services, on valide **toute la chaîne** avec une page
« Hello World  ! » servie par une VM de test. Si elle s'affiche en HTTPS depuis
Internet, c'est que tous les maillons fonctionnent :

```
Internet
   │  https://test.mondomaine.fr
   ▼
VPS : Pangolin/Traefik ──(tunnel Newt)──▶ VM Nginx (NPM) :80
                                              │  proxy host test.mondomaine.fr
                                              ▼
                                       VM Test (conteneur nginx) :80 / :443
```

## 12.1 Test en HTTP
### 12.1.1 Créer la ressource `test` dans Pangolin

**Resources → Add Resource** :

| Champ           | Valeur                          |
|-----------------|---------------------------------|
| Name            | `test`                          |
| Site            | `home`                          |
| Target          | `http://IP_VM_NGINX:80`         |
| Domaine public  | `test.mondomaine.fr`            |
| Enable TLS      | activé                          |
| Platform SSO    | désactivé (page de test)        |

→ Pangolin envoie le trafic de `test.mondomaine.fr` dans le tunnel vers la **VM
Nginx** (`IP_VM_NGINX`, port `80`). C'est ensuite NPM qui aiguille selon le nom
de domaine.

### 12.1.2 Créer le proxy host dans Nginx Proxy Manager

Dans l'interface NPM (`http://IP_VM_NGINX:81`) → **Hosts → Proxy Hosts → Add
Proxy Host**.

Onglet **Details** :

| Champ                  | Valeur                |
|------------------------|-----------------------|
| Domain Names           | `test.mondomaine.fr`  |
| Scheme                 | `http`                |
| Forward Hostname / IP  | `IP_VM_TEST`          |
| Forward Port           | `80`                |
| Block Common Exploits  | ✅ activé             |
| Websockets Support     | ✅ activé             |

> NPM reçoit la requête (transmise par Pangolin sur le port 80) et la fait
> correspondre au proxy host grâce à l'en-tête **Host** `test.mondomaine.fr`,
> puis la renvoie vers la VM de test (`IP_VM_TEST:80`).
>
> - **Block Common Exploits** : filtre des motifs d'attaque courants (injections,
>   chemins suspects…).
> - **Websockets Support** : autorise les connexions WebSocket à travers le
>   proxy (utile pour les applis temps réel ; sans effet néfaste sur une page
>   statique).

### 12.1.3 Vérifier

Depuis n'importe quel navigateur :

```
https://test.mondomaine.fr
```

Vous devez voir **« Hello World ! »**, en HTTPS (cadenas valide). 🎉

Dans l'interface **goaccess** accessible sur http://IP_VM_NGINX:7881 vous devriez avoir une nouvel entrée a chaque chargement de la page.

## 12.2 Test en HTTPS

Pour chiffrer aussi le segment interne (Pangolin → NPM en HTTPS au lieu de HTTP),
activez le certificat wildcard sur le proxy host, puis basculez la ressource
Pangolin en HTTPS.


### 12.2.1 Activer le SSL sur le proxy host (NPM)

1. Dans **Nginx Proxy Manager → Hosts → Proxy Hosts**.
2. Sur la ligne `test.mondomaine.fr`, cliquez sur les **⋮ (3 points) → Edit**.
3. Dans scheme Passer le http en https
4. Dans Forward Port passer de 80 a 443
5. Allez dans l'onglet **SSL**.
6. **SSL Certificate** : sélectionnez le wildcard **`*.mondomaine.fr`**.
7. Activez **Force SSL** et **HTTP/2 Support**.  
8. Cliquez sur **Save**.



### 12.2.2 Passer la ressource Pangolin en HTTPS

Sur le portail **Pangolin**, ouvrez la ressource **`test`** et modifiez la cible :

| Champ                  | Valeur                          |
|------------------------|---------------------------------|
| Méthode                | `HTTPS` *(au lieu de `HTTP`)*   |
| Port                   | `443` *(au lieu de `80`)*       |
| TLS Server Name        | `test.mondomaine.fr`            |
| Custom Host Header     | `test.mondomaine.fr`            |

> Pangolin contacte alors NPM en **HTTPS sur le port 443**. Le **TLS Server Name**
> (SNI) et le **Custom Host Header** à `test.mondomaine.fr` permettent à NPM de
> présenter le bon certificat et de retrouver le proxy host correspondant.

Rechargez `https://test.mondomaine.fr` : la page « Hello World » doit toujours
s'afficher, désormais chiffrée de bout en bout.

Une fois ce test concluant, remplacez la VM de test par vos vrais services
([étape 13](13-heberger-services.md)) : la mécanique est identique (ressource
Pangolin sur le site `home` → proxy host NPM → service).

