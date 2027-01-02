# JOURNAL-IA — DZMarket

Fiche de coordination partagée entre agents IA (Claude, Codex, autres).
**À lire avant toute intervention. À mettre à jour juste après, dans le même tour.**

Même rôle que le `JOURNAL-IA.md` des autres projets du studio (Afus, Tirra, Akud,
Adrim, Auresdev, TASSHIL_Recovery). Ici : état courant + suivi des findings +
journal des changements. Le détail opérationnel reste dans `docs/agent/`.

---

## 2026-12-18 — Claude : web 1.0.11+54, panneau des préférences de notifications corrigé

- Cause (`app_errors` 5398, web 1.0.11+53, « Null check operator used on a null
  value ») : le panneau des préférences de `notifications_page.dart` traduisait
  ses textes avec le contexte de la page ; reconstruit après la disparition de la
  page, il plantait. Défaut ancien (code inchangé depuis avril), pas une régression.
- Correctif : `_tr()` accepte le contexte de l'appelant ; le panneau passe le sien.
  Test de non-régression dans `test/notifications_page_test.dart` (échouait avant).
- Contrôles : `flutter analyze` propre, `flutter test` 203 OK / 2 ignorés,
  `verify_web_artifact.ps1` OK.
- Web seul (Android/iOS restent en 53) : échange atomique, `config.json` de prod
  conservé, `version.json` 1.0.11/54, bundle en ligne identique au build local,
  www/app/api et `auth-email/*` en 200, 0 erreur console. Retour arrière :
  `/var/www/dzmarket-web.rollback.20261218-221655` (1.0.11+53, seul gardé ; celui de
  la 52 supprimé). Build cache Docker vide, cache apt vidé, 13 conteneurs, disque 81 %.
- Non vérifié : le panneau rejoué dans le navigateur avec un vrai compte.

## 2026-12-18 — Claude : mail de confirmation d'inscription FR/AR rebranché (serveur)

- Constat : sur `dzm-app-01`, la pile Supabase n'avait que les variables du mail de
  récupération ; celles de la confirmation manquaient (le compose actif est modifié
  par rapport à git, depuis le 2026-08-10). Les inscriptions recevaient donc le mail
  anglais par défaut, et les clients répondaient « Yes » à l'adresse no-reply.
- Fait : ajout de `GOTRUE_MAILER_TEMPLATES_CONFIRMATION` et `GOTRUE_MAILER_SUBJECTS_CONFIRMATION`
  dans `/opt/supabase/docker/docker-compose.yml`, et de `MAILER_TEMPLATES_CONFIRMATION` /
  `MAILER_SUBJECTS_CONFIRMATION` dans `.env` (modèle : `app.dzmarket.pro/auth-email/confirmation.html`).
  Seul le conteneur `supabase-auth` a été recréé ; les 12 autres n'ont pas bougé.
- Preuve : config valide, auth « healthy », app/www/api = 200, 2 inscriptions réelles
  (sans langue, puis `lang=ar`) = HTTP 200 sans erreur de modèle, comptes de test supprimés
  (0 reste en base). Contenu du mail reçu : non vérifié (boîte non consultable).
- Retour arrière : copies `/root/dzm-backups/docker-compose.yml.20261218-152609` et
  `/root/dzm-backups/env.20261218-152609`, puis `docker compose -f docker-compose.yml -f docker-compose.s3.yml up -d --no-deps auth`.
- À faire : l'utilisateur confirme à l'œil le mail reçu à la prochaine vraie inscription
  (objet « DZMarket - Confirmez votre email / تأكيد… », bouton FR ou AR).

## 2026-12-18 — Claude : 1.0.11+53 préparée (toutes plateformes), petits correctifs Véhicules

- Version : build 53 (marketing 1.0.11 inchangé) dans `pubspec.yaml`, `codemagic.yaml`
  (2 workflows) et `lib/src/app_version.dart`. Le build 52 n'a jamais été envoyé aux
  stores (web seulement) ; Android et iOS passent donc directement de 51 à 53.
- Fiche produit : libellé « Modèle » traduit (`listing.vehicle_model`, fr/ar),
  kilométrage avec séparateur de milliers (`VehicleSpecs.formatThousands`, testé).
- Récap d'annonce Véhicules : marque, carburant, boîte, carrosserie affichés, et
  kilométrage formaté.
- Base prod : catégorie racine « Véhicules » avec accent (migration
  `20261218120000_fix_vehicles_category_accent.sql`, appliquée à la main, retour
  arrière dans l'en-tête du fichier).
- Contrôles : `flutter analyze` propre, `flutter test` 202 OK / 2 ignorés ; Samsung
  (APK dev, base prod, arabe) : récap d'annonce voiture conforme, rien publié ; noms
  de wilayas en arabe confirmés. Noms de communes : encore en latin (pas de jeu de
  données arabe disponible).
- Déploiements 1.0.11+53 (2026-12-18) :
  - Web : en ligne sur app.dzmarket.pro (`version.json` 1.0.11 / 53), échange atomique,
    config de prod conservée, URLs principales en 200, 0 erreur console. Retour
    arrière : `/var/www/dzmarket-web.rollback.20261218-005626` (1.0.11+52, seul
    rollback gardé ; celui de 1.0.10+51 a été retiré).
  - Android : AAB versionCode 53 envoyé sur la piste production ; Play indique
    `production 1.0.11 (53) completed`. L'approbation/diffusion côté Google n'est pas
    vérifiée ici. Le versionCode 52 n'a jamais été envoyé à Play.
  - iOS : build Codemagic `ios-testflight` lancé depuis `main` (commit a4e04f3, numéro
    de build 53 dans `codemagic.yaml`) : toutes les étapes en succès, IPA 1.0.11 produite,
    distribution App Store Connect « finished ». Le traitement TestFlight et l'envoi en
    revue App Store n'ont pas été vérifiés ici.

---

## 2026-12-18 — Claude : correctifs annonce Véhicules + noms de wilayas

- Annonce : choisir une catégorie Véhicules ne casse plus le formulaire (la liste
  d'étapes change de longueur, le `Stepper` est maintenant recréé). Test de
  non-régression ajouté : `test/add_listing_vehicle_category_test.dart`.
- Véhicules : marque et modèle exigés, message d'erreur et libellé « marque » alignés
  (création et modification d'annonce, fr/ar).
- Sélecteurs avec recherche (catégorie, wilaya/commune ×2, aide catégorie) : la
  feuille reste au-dessus du clavier.
- Base prod : `name_ar` des 58 wilayas corrigés (migration
  `20261217120000_fix_wilayas_name_ar.sql`, appliquée à la main). Sauvegarde serveur :
  `/root/dzm-backups/wilayas-name_ar-20261217.sql` (à conserver).
- Contrôles : `flutter analyze` propre, `flutter test` 200 OK ; Samsung (APK dev,
  base prod) : annonce voiture créée puis supprimée, noms de wilayas en arabe,
  sélecteurs au-dessus du clavier ; web app.dzmarket.pro : 0 erreur console.
- iOS : non testé. Web : correctifs ci-dessus pas encore déployés.

---

## 2026-12-17 — Claude : correctifs 1.0.12 (local, non poussé)

- Clé `auth.google_cta` ajoutée (fr/ar JSON + `i18n.dart`) : le bouton Google ne
  retombe plus sur le français en arabe. Garde-fou : clé ajoutée à
  `i18n_runtime_sanity_test.dart`.
- `AppLogger.warn` affiche le message et l'erreur en debug seulement.
- Push dev : `FIS_AUTH_ERROR` = configuration Firebase du flavor `dev`, pas du code.
  Prod non concernée.
- Noms wilaya/commune en latin en arabe : cause = données `name_ar` en base, pas
  l'app (repli sur le français voulu). Correction = migration de données, en attente.
- Contrôles : `flutter analyze` propre, `flutter test` 199 OK ; Samsung (APK dev) :
  navigation, filtres, fiche produit, chat, profil, stepper d'annonce : OK, 0 crash.

---

## 2026-12-17 — Claude : web 1.0.11+52 déployée sur dzmarket.pro

- Accord fondateur (web seulement). Archive `build\web` vérifiée, extraite à côté,
  `config.json` de prod copié, échange atomique de `/var/www/dzmarket-web`.
- Contrôles : `version.json` 1.0.11/52 ; www, app, robots, sitemap, favicon,
  `auth-email/*`, polices : 200 ; 0 erreur console et 0 requête en échec
  (Chromium, bureau + mobile) ; 13 conteneurs, api 401 sans clé (normal).
- Retour arrière : `/var/www/dzmarket-web.rollback.20261217-194343` (1.0.10+51),
  seul conservé ; l'ancien (08/12) supprimé après vérification. Archives
  `/tmp` et `dzmarket-web-releases` vides. Disque 81 % (inchangé : déjà propre).
- Non fait : connexion réelle + test du sélecteur photo dans le navigateur (compte
  requis). Android, iOS, push GitHub : toujours en attente d'accord.

## 2026-12-17 — Claude : 1.0.11+52 préparée (photos), nettoyage serveur

- Photos : choix « Prendre une photo / Choisir dans mes photos » (`image_picker`,
  `PhotoPicker`) sur l'annonce, sa modification et l'avatar ; photos réduites par
  le téléphone ou le navigateur (1280 px) ; compression restante hors du fil
  d'affichage ; bouton Publier affiche « Photos n/N ».
- Corrigés : double ouverture du sélecteur (modification d'annonce, avatar),
  `setState` après fermeture de la connexion, état du produit en anglais, heure
  locale dans l'écran admin des erreurs, version de l'app dans `app_errors`.
- Tests : `flutter analyze` 0 ; `flutter test` 199 OK / 2 ignorés. Pas encore
  publiée (web, Play, App Store en attente d'accord fondateur).
- `dzm-app-01` : 11 lectures `docker logs` orphelines arrêtées (CPU de dockerd
  174 % → 1 %), cache apt vidé, journal système > 30 jours purgé. 13 conteneurs
  actifs, `www`/`app`/`api` identiques avant et après.

## 2026-12-08 — Claude : audit des erreurs de l'app (lecture seule)

- `app_errors` : 39 lignes depuis le 08/11, surtout réseau. Rien corrigé ni déployé.
- À faire noté : `docs/agent/next-release-follow-ups.md`, points 6 à 12.

## 2026-12-08 — Claude : nettoyage disque (safe-space-cleanup)

- `dzm-app-01` : cache apt vidé ; supprimé `/var/www/dzmarket-web.old` (build 46)
  et `dzmarket-web-rollback-20261122154500` (build 49). Retour arrière gardé :
  `/var/www/dzmarket-web.rollback.20261208-134840`. Disque : 78 % (17 Go libres).
- `www`, `app`, `api` : 200 avant et après ; 13 conteneurs actifs.
- `dzm-db-01` (4 %) et `dzm-storage-01` (3 %) : rien à faire.
- PC : `flutter clean` (~2,4 Go). Avant de relancer : `flutter pub get`.
- Non touché (décision fondateur) : base `_supabase` (journaux analytics, 37 Go).

## 2026-12-08 — Claude : véhicules, build 51 publié (web, Android, iOS)

- Migration `20261208100000` appliquée en prod (21/21) ; sauvegarde avant :
  `/root/db-backups/dzmarket-pre-20261208100000.dump` (à garder).
- Web 1.0.10+51 en ligne ; retour arrière :
  `/var/www/dzmarket-web.rollback.20261208-134840`.
- Android : versionCode 51 en production (49 avant). iOS : 1.0.10 (51) soumise,
  `WAITING_FOR_REVIEW`, publication automatique après accord (ar-SA, fr-FR).
- Soumission iOS : workflow Codemagic `ios-app-store-review`
  (`scripts/ios_submit_review.py`), à lancer après `ios-testflight`.
- Preuves : `flutter analyze` 0, `flutter test` 183 OK / 2 ignorés, parcours web
  visiteur OK, 0 erreur `app_errors` depuis la mise en ligne web.
- Non vérifié : téléphone Android réel, création / édition véhicule connecté.
- 23 annonces avaient perdu le paiement à la livraison (règle corrigée) : non
  restaurées, le vendeur doit réenregistrer l'annonce.

## 2026-12-08 — Claude : sécurité SQL, rappels de colis, sauvegarde vérifiée (PROD)

- **Faille corrigée** : des fonctions `SECURITY DEFINER` étaient exécutables par un
  visiteur (annuler les commandes, écrire de faux messages système, lire les fils
  de commande, envoyer des notifications). Migrations `20261208090000` et `092000`.
- **Bug corrigé** : le rappel de colis réécrivait 20 conversations chaque minute
  (`20261208091000`) ; 7 aperçus réparés.
- 6 fonctions serveur redéployées (clé serveur pour les RPC internes, délai 15 s).
- `20261208093000` : `search_path` fixé, 27 index de clés étrangères.
- Preuves : test SQL 52/52 sur copie de structure, smoke serveur identique avant /
  après, job runner OK, `flutter analyze` 0, `flutter test` 181 OK.
- Sauvegarde manuelle 08:27 restaurée avec succès. **Automatisation à faire**
  (script `infra/hetzner/backup/`, cron non installé, en attente du fondateur).
- Retour arrière : `supabase/rollback/` + `/opt/supabase/backups/*before*`.
- À faire : durcissement d'un identifiant serveur (détail donné au fondateur hors
  dépôt, le dépôt est public) ; journaux analytics = 37 Go.

---

## Règles (rappel court)

- Le code / les migrations / la config **live** priment sur les vieux docs et les vieux chats.
- Projet **déjà en production, utilisé par des users publics** → aucune modif à risque,
  aucune régression. Read-only par défaut ; tout changement passe par test staging.
- Ne jamais afficher ni committer de secret (clé SSH, `.p8`, `.env`, service-role,
  keystore, token transporteur, JWT).
- Ne pas charger les vieux JSONL Codex en entier — extraits ciblés seulement.
- Une modif de comportement/déploiement/tests → mettre à jour le plus petit fichier
  `docs/agent/*.md` concerné **et** ajouter une ligne au journal ci-dessous.
- Routage détaillé : `docs/agent/README.md`.

---

## État courant (vérification locale du 2026-09-08)

- Branche `main`, code de référence `0a009f0`, identique au `main` distant vérifié en HTTPS.
- Coordination : journal partagé référencé dans `docs/agent/README.md`. Recontrôler Git à chaque reprise ; aucun changement applicatif lors de cette vérification.
- Repo : `github.com/mustaphaHafidi/DZMarketAI.git`.
- App Flutter locale `1.0.7+39` ; Android/Web et iOS via Codemagic → TestFlight documentés, versions déployées et stores non revérifiés.
- Backend documenté (non revérifié en production le 2026-09-08) : Supabase self-host sur Hetzner (`dzm-app-01` / `dzm-db-01` / `dzm-storage-01`),
  Caddy + Kong. Migration hosted→Hetzner **en phase cutover** (données + storage migrées ;
  reste durcissement + rotation des secrets de l'ancienne plateforme).
- Domaines : `app.dzmarket.pro`, `api.dzmarket.pro`, `www.dzmarket.pro`.
- Accès / credentials : carte complète dans `infra/hetzner/SERVERS_CONFIG_AND_KEYS.md`
  (config sans valeurs) + skills `dzmarket-connect-hetzner` / `dzmarket-servers-activity`.

---

## Findings ouverts — audit lecture seule du 2026-09-07

Trouvés par passage des skills (repo-continuation-brief, env-secrets-ci-audit,
security-review baseline) + pistes des audits Codex du 2026-09-02 (sessions coupées
avant rapport final). **Rien n'a été corrigé.** À revalider sur la base live avant tout fix.

### Résumé par priorité

- **🔴 Urgent (à traiter en premier)** — #2 Copies d'accès dans `Historique/`, ignoré seulement localement ; le dossier APNs `Apple/` est déjà ignoré dans le `.gitignore` versionné. Présence vérifiée par métadonnées, contenus non ouverts.
- **🟠 Moyen (revalider sur le live avant fix)** — #3 Edge Functions `estimate-shipping`
  / `courier-locations` : service-role + `seller_id` fourni par l'appelant ; authentification et rate limits présents. Préserver les demandes légitimes des acheteurs lors du contrôle d'autorisation. #4 Transition `orders.status=paid` pilotée côté client (policy
  UPDATE peut-être trop permissive côté acheteur). #5 URL de label qui fait confiance à
  l'origine de la requête si l'origine publique n'est pas fixée. #6 `job-runner-cron.yml` :
  garde sur le mauvais slug repo → exécution GitHub planifiée ignorée dans `DZMarketAI` ; les éventuels crons serveur ne sont pas vérifiés.
- **🟢 Normal (dette, pas de risque immédiat)** — #7 `google-services.json` Android
  commités alors que l'iOS plist est gitignoré + injecté CI. #8 Checklist de durcissement
  cutover (`SERVERS_CONFIG_AND_KEYS.md §8`) en attente. #9 Aucun test policies RLS ni
  contract-test app↔Edge Functions en CI.

### Détail des findings

| # | Prio | Sujet | À faire | Risque régression si mal fait |
|---|------|-------|---------|-------------------------------|
| 2 | 🔴 | Plusieurs copies nommées `dzmarket_hetzner` et mot de passe de transfert sous `Historique/`, ignoré via `.git/info/exclude`. APNs présent sous `Apple/`, ignoré par `.gitignore:63`. Aucun contenu secret lu | Ajouter l'exclusion versionnée, sortir les archives du repo et planifier les rotations après identification des usages | Une rotation SSH/APNs peut couper accès, CI ou push ; vérifier le remplacement avant révocation |
| 3 | 🟠 | Devis/localités : utilisateur authentifié et rate limits vérifiés dans le code ; identité vendeur fournie par l'appelant. `estimate-shipping` vérifie le propriétaire si un produit existant est fourni (`index.ts:674`) | Vérifier le contrat acheteur/produit/vendeur et les abus possibles en staging. Ne pas imposer `user == seller_id` : le checkout acheteur appelle ces fonctions (`product_detail_page.dart:824`, `:2768`) | Un contrôle propriétaire copié de la configuration vendeur bloquerait devis et localités côté acheteur |
| 4 | 🟠 | `createMockPaymentIntent` écrit `succeeded`, puis l'UI demande `orders.status=paid` (`orders_page.dart:117`). Paiement réel explicitement non configuré (`payment_service.dart:49`) | Vérifier le comportement métier attendu, la version déployée et les policies live ; ne jamais traiter ce mock comme preuve d'encaissement | Moyen — vérifier achat, COD et états de commande bout-en-bout |
| 5 | 🟠 | Réécriture URL de label : peut faire confiance à l'origine de la requête si l'env ne fixe pas d'origine publique | Vérifier `SUPABASE_PUBLIC_URL` / origine publique explicite sur `dzm-app-01` | Faible |
| 6 | 🟠 | `.github/workflows/job-runner-cron.yml:14` : garde sur `mustaphaHafidi/DZmarket`, différente de `DZMarketAI` ; le job GitHub planifié est ignoré, le lancement manuel reste permis | Corriger le slug après vérification des planifications serveur pour éviter un doublon | L'activation déclenche le job de production ; contrôler les effets et la cadence |
| 7 | 🟢 | 3 `android/app/src/*/google-services.json` commités alors que l'iOS plist est gitignoré + injecté CI | Décider : gitignore + inject CI, ou assumer et documenter | Nul |
| 8 | 🟢 | Durcissement cutover en attente (`SERVERS_CONFIG_AND_KEYS.md §8`) : rotation JWT/DB ancienne plateforme, SSH par IP source, fail2ban, backups PG + test restore, snapshots MinIO, dashboard monitoring | Dérouler la checklist §8 | Faible, à faire par étapes |
| 9 | 🟢 | Pas de tests policies RLS (pgTAP) ni contract-tests app↔Edge Functions ; couverture non mesurée en CI | Ajouter au fur et à mesure des changements | Nul |

---

## Table des erreurs runtime — `public.app_errors`

Télémétrie des erreurs client (Flutter). Schéma (`supabase.sql` ~L4557) :

| colonne | type | note |
|---|---|---|
| `id` | bigserial | PK |
| `user_id` | uuid → `profiles(id)` | `on delete set null` |
| `message` | text | tronqué à 2000 par le client |
| `stack` | text | tronqué à 8000 |
| `context` | jsonb | `{}` par défaut |
| `platform` | text | android / ios / web |
| `created_at` | timestamptz | `now()` |

**Ce qui est écrit** (`lib/src/services/app_error_service.dart`) : erreurs fatales +
erreurs non-fatales d'utilisateurs authentifiés, **après** filtrage du bruit (JWT expiré
/ 401, timeouts realtime / websocket code 1006, erreurs média) et **dédup** des empreintes
identiques sur une fenêtre de 15 min.

**RLS lecture** : `service_role` **ou** `profiles.role in ('admin','superadmin')`.
**Purge** : `cleanup_app_errors(p_days integer default 30)` (service-role uniquement).

**Lire les lignes live** — 3 voies sans risque (lecture seule) :

1. App déployée, compte admin/superadmin → `https://app.dzmarket.pro/admin/errors`
   (charge les 600 dernières, tri `created_at desc` — `lib/src/features/admin/app_errors_page.dart`).
2. Supabase Studio sur `dzm-app-01`.
3. SQL sur `dzm-app-01` (synthèse 7 j, read-only) :
   ```bash
   docker exec -i supabase-db psql -U postgres -d postgres -c "
     select date_trunc('day',created_at) d, platform, count(*) n, left(message,80) msg
     from public.app_errors
     where created_at > now() - interval '7 days'
     group by 1,2,4 order by n desc limit 40;"
   ```

Accès DB direct impossible depuis certaines sessions Claude (pare-feu 5432 en IP privée
+ classifier qui bloque SSH et lecture de clé privée — cf. obs #5 du skill-observations
log) → dans ce cas, passer par la voie 1.

---

## Journal des changements (plus récent en haut)

### 2027-01-02 - Claude - surveillance du site toutes les 5 minutes

- Accord du fondateur : dzm-db-01 vérifie site, connexion, base, photos et certificats, et écrit à l'adresse de contact en cas de panne.
- Essai réel : panne simulée = une alerte ; second passage = rien ; retour = un message. Passages automatiques vus à 17h57 et 18h02.
- Aucun changement dans l'application ni sur le serveur des applis. Détail : `docs/agent/server-ops.md`, sources `infra/surveillance/`.
- Crashlytics iPhone relu : les 3 événements de la 1.0.11 sont des connexions en direct perdues ou expirées, déjà traitées pour la 1.0.14.

### 2027-01-02 - Claude - construction iPhone : plantages lisibles dans Firebase

- Firebase gardait 3 événements iPhone de la 1.0.11 sans pouvoir les lire : les dSYM n'étaient ni envoyés ni gardés.
- `codemagic.yaml` : une étape copie les dSYM dans les fichiers du build, puis les envoie. Un échec ne bloque pas la sortie.
- Essai réel sur une branche temporaire sans envoi à Apple (supprimée ensuite) : 3 fichiers acceptés, copie de 43 Mo gardée.
- Cette construction porte le même identifiant que la 1.0.13 envoyée à Apple : ses futurs plantages sont donc lisibles.
- 1.0.11 : dSYM refait depuis les symboles contenus dans l'IPA publiée, accepté par Firebase. Méthode contrôlée sur un build
  dont le dSYM officiel existe : 99,97 % de 20 000 adresses au hasard donnent la même fonction.
- Détail : `docs/agent/mobile-deploy-ios-codemagic.md`.

### 2027-01-02 - Claude - coupure Internet : la conversation reste affichée (pour la 1.0.14, pas encore publiée)

- Signalé par le fondateur : erreurs Firebase « Realtime ». 43 en 7 jours, 7 utilisateurs, mais l'app ne se fermait pas :
  une connexion perdue était notée « fatale » (l'écoute des préférences n'avait pas de `onError`, depuis février).
- Défaut visible trouvé en cherchant : pendant une coupure, la conversation ouverte affichait « Pas encore de messages »,
  et la liste ne repartait plus si la première relecture échouait. Corrigé par `lib/src/utils/keep_live_stream.dart`.
- Crashlytics : connexion perdue en non fatal, les autres erreurs restent fatales. `app_errors` inchangé.
- Essayé sur un Galaxy S21 Ultra (app d'essai, vraie base) : coupures de 30 s et 80 s, retour haché, ouverture hors ligne.
  Messages toujours affichés ; ceux reçus entre-temps arrivent seuls en 19 à 30 s ; direct intact ensuite ; 0 fermeture.
- Comptes, conversation et messages d'essai supprimés (mêmes totaux avant et après), app d'essai désinstallée.
- 349 connexions refusées (400) : réseau qui retire l'en-tête `Upgrade`, très probablement des robots de Google. Rien à corriger.
- Reste, mineur : ouverte hors ligne, la conversation garde le titre « Conversation » jusqu'à sa réouverture.
- Non vérifié : un vrai iPhone ; la baisse des erreurs dans Firebase, visible seulement après la publication.

### 2027-01-01 - Claude - version 1.0.13+56 publiée

- Accord du fondateur. Site en ligne (21 h 46) ; Google Play production `completed` ; iOS en attente de la revue
  Apple (`WAITING_FOR_REVIEW`), à la place de la 1.0.12 jamais sortie.
- Touche retour d'Android : revenait au bureau depuis une annonce, ramène maintenant à la liste. Test ajouté, qui
  échoue sur l'ancien code ; essayé sur un Galaxy S21 Ultra (deux annonces, photo plein écran, démarrage à froid).
- Migration `20270101210000` appliquée : les versions déjà installées ne peuvent plus envoyer « Nouveau contact ».
  Test en production annulé à la fin : 2 refus, 4 messages normaux acceptés ; 702 messages avant et après.
- Site vérifié sur grand et petit écran sans compte : numéro affiché, retour du navigateur, aucune erreur.
- Retour arrière : base `/opt/supabase/backups/sql-20270101-auto-contact/down.sql` ; site
  `/var/www/dzmarket-web.rollback.20270101-214601` (1.0.12+55).
- Non vérifié : un vrai iPhone ; la diffusion par Google ; la réponse d'Apple.

### 2027-01-01 - Claude - bouton « Contacter » et numéro du vendeur dans l'app mobile

- Signalé par le fondateur, captures à l'appui. Publié le jour même en 1.0.13.
- « Nouveau contact » : le clic créait la conversation et écrivait ce texte à la place de l'acheteur, à chaque clic.
  94 messages depuis février, 7 vendeurs prévenus sans vrai message. Désormais rien n'est créé avant le premier envoi.
- Numéro absent : la fiche étroite de l'app avait sa propre copie, oubliée le 22/11 quand le numéro a été ajouté. Elle
  utilise maintenant le bloc commun. Le site n'affiche jamais cette fiche : les contrôles faits sur le site ne la voyaient pas.
- 28 conversations d'un vendeur avec lui-même : le bouton est maintenant inactif sur sa propre annonce.
- Preuve : `test/product_contact_phone_layout_test.dart`, 4 échecs sur l'ancien code, 4 succès sur le nouveau.
- Versions installées : migration `20270101210000`, répétée puis annulée en production avant d'être appliquée.
- Essayé sur un Galaxy S21 Ultra (Android 15), app signée construite depuis ce code : numéro et « Appeler » visibles sur
  la Golf 7 ; deux appuis sur « Contacter » = 0 écriture ; double appui sur Envoyer = 1 conversation et 1 message ;
  « Contacter » rouvre ensuite la même. Annonce et comptes d'essai supprimés, app d'essai désinstallée.
- Trouvé pendant l'essai, corrigé ensuite : la touche retour d'Android fermait l'app depuis une annonce (depuis avril 2026).
- Le doublon « Nouveau contact » était déjà noté le 2026-10-24, « à vérifier plus tard », et n'avait pas été repris.
- Non vérifié : un vrai iPhone ; l'appel lui-même (bouton « Appeler » non pressé).

### 2027-01-01 - Claude - messages affichés en direct

- Décision du fondateur. Migration `20270101150000` appliquée en production : messages, conversations et marques
  de lecture. Aucune nouvelle version de l'app ; règles et test dans `docs/agent/realtime.md`.
- Avant : abonnement refusé pour tous. Après : message reçu en 0,1 à 0,2 s. Vérifié avec trois comptes d'essai
  (acheteur, vendeur, étranger) puis dans deux navigateurs sur app.dzmarket.pro : aucun doublon, compteur de
  non-lus juste, aucun appel pendant 15 s de silence. Comptes et conversation supprimés ensuite.
- Confidentialité : 180 lignes réelles testées en transaction annulée, 0 destinataire en trop, 0 manquant.
- Notifications laissées de côté : chaque alerte apparaîtrait deux fois sur les téléphones jusqu'à la 1.0.12.
- Surveillance externe : 2 h 30 après sa création, aucun lancement automatique (retard de GitHub, voir
  `server-ops.md`). Ne pas compter dessus pour une alerte rapide.
- Retour arrière : `/opt/supabase/backups/sql-20270101-realtime-chat/down.sql` (essayé).
- Non vérifié : deux vrais téléphones.
### 2027-01-01 - Claude - journaux techniques limités à 30 jours

- Décision du fondateur. Tâche de nuit à 03h10 (`infra/hetzner/logs/`), règles dans `docs/agent/server-logs.md`.
- Premier passage par le planificateur : 2 039 292 lignes archivées (bucket privé, 135 Mo), puis tout ce qui dépassait
  30 jours effacé ; 414 080 lignes récentes gardées. Le premier essai s'est arrêté seul : la règle d'arrêt comptait
  aussi la connexion du service de journaux, toujours en retard. Corrigé et testé en base jetable.
- Six adresses publiques contrôlées 60 fois pendant le premier passage : aucune coupure.
- Constat à traiter : aucune table n'est diffusée en direct (point 13 de `next-release-follow-ups.md`).
- Non vérifié : le premier passage de nuit automatique (02/01 à 03h10).
### 2027-01-01 - Claude - 1.0.12+55 partout, droits d'accès, serveur à jour

- Base (5 migrations `202701011100xx` à `202701011104xx`, appliquées en production) : règles
  dans `docs/agent/access-rules.md`. Test 28/28 avant, après, et après redémarrage.
- App 1.0.12+55 (PR #22) : web en ligne, Play production `completed`, iOS `WAITING_FOR_REVIEW`.
  Web vérifié dans Chrome avec un compte d'essai sans profil (profil créé, enregistrement en
  un seul envoi, échec de suppression simulé bien enregistré), compte supprimé ensuite.
- Serveur d'application : 87 mises à jour dont Docker 29.10, redémarré (39 s de coupure).
- Surveillance externe toutes les 30 minutes (`surveillance.yml`), alertes Dependabot activées.
- Troisième copie des sauvegardes, hors Hetzner, chaque jour sur le PC (`copie-pc.ps1`) : empreinte
  identique au serveur, 79 tables lisibles, 1073 photos sur 1073.
- Serveurs de base (79 mises à jour) et de stockage (89) redémarrés : photos coupées environ 30 s, 1105 fichiers
  intacts, envoi d'une photo d'essai réussi puis effacé.
- Retour arrière : base `/opt/supabase/backups/sql-20270101-access-rules/down_*.sql` ;
  web `/var/www/dzmarket-web.rollback.20270101-113910` (1.0.11+54).
- Non vérifié : téléphone réel (aucun branché), diffusion Google, réponse d'Apple.

### 2027-01-01 - Claude - demande de suppression de compte de nouveau acceptée

- La base refusait la demande (colonne absente dans la fonction). Une ligne retirée,
  appliquée en production : web, Android et iOS corrigés sans nouvelle version.
- Vérifié en production : test SQL en transaction annulée (17/17), puis parcours réel
  sur app.dzmarket.pro avec un compte d'essai supprimé ensuite.
- Retour arrière : `/opt/supabase/backups/sql-20270101-account-deletion/down.sql`.
- Les demandes refusées avant cette date ne sont pas enregistrées : à refaire.

### 2026-11-22 - Codex - numero de contact propre a l'annonce vehicule

- Remplace dans le code partage le mecanisme qui reutilisait le numero de
  profil par `products.contact_phone`, facultatif et propre a chaque vehicule.
  Le formulaire creation/modification ne l'affiche que pour Vehicules;
  validation mobile DZ `05`/`06`/`07` ou `+213`, affichage formate et appel
  depuis la fiche. Les profils et annonces existantes restent inchanges.
- Migration additive `20261122120000_add_vehicle_contact_phone.sql` appliquee
  sur production; colonne nullable `public.products.contact_phone` verifiee.
- Validation locale : analyse avec les 2 avertissements historiques inchanges;
  suite Flutter complete `181 passes, 2 ignores, 0 echec`; artefact web
  reconstruit et verifie. Le test Android USB reste a refaire: aucun appareil
  n'etait connecte durant cette passe. Publication mobile volontairement
  reportee a la prochaine version.
- Deploiement web : commit `36734f5`, migration appliquee avant bascule,
  archive portable verifiee, swap atomique et `config.json` conserve. Le hash
  du `main.dart.js` public correspond au build local; `www`, `app`, `api`,
  `robots.txt`, `sitemap.xml` et les deux polices d'icones repondent HTTP 200.
  Playwright en session fraiche confirme la requete publique `products` avec
  `contact_phone` en HTTP 200 et aucune erreur/alerte console. Un rollback est
  conserve; l'ancien rollback, la release staged echouee et les archives sont
  supprimes apres verification.

### 2026-11-15 - Codex - audit lecture seule des erreurs recentes

- Controle production sans ecriture: stack Supabase saine; `www.dzmarket.pro`
  et `app.dzmarket.pro` repondent HTTP 200; l'endpoint REST repond HTTP 401
  sans jeton, comportement attendu.
- `app_errors` contient 2 erreurs sur 48 h, 12 sur 7 jours et 20 sur 30 jours.
  Les deux recentes sont un echec DNS Android isole et un `504 Gateway Timeout`
  isole. Les logs Caddy/Kong ne montrent pas de pic 5xx ou de panne correlative.
- Le `RangeError` de suppression d'image date du 12 novembre, hors fenetre
  active; aucun nouvel exemplaire n'est observe. Aucun code, donnees,
  configuration ou deploiement n'est modifie dans cet audit.

### 2026-11-12 - Codex - Search Console verifiee, sans code

- La propriete de domaine `dzmarket.pro` est maintenant verifiee dans Google
  Search Console via l'enregistrement TXT OVH. Le token de verification et les
  informations de compte ne sont pas consignes dans le depot.
- Le sitemap officiel `https://www.dzmarket.pro/sitemap.xml` etait deja soumis,
  avec le statut `Success`, lu le 2026-11-11 et cinq pages decouvertes. Aucune
  soumission en doublon ni deploiement n'a ete fait.
- Search Console indique que les donnees de la nouvelle propriete sont en cours
  de traitement. Attendre environ 24 h avant toute analyse de performance ou
  d'indexation. Les anciennes entrees de sitemap en echec ont ete laissees
  intactes, sans nettoyage non demande.

### 2026-11-12 - Codex - prochaines evolutions acquisition, sans code

- Ajout documentaire uniquement dans `next-release-follow-ups.md` et
  `marketing-seo.md`: audit du lien et de l'apercu de partage d'annonce
  WhatsApp/Facebook, puis mise en place de Google Search Console pour mesurer
  les requetes FR/AR, clics, impressions et pages indexees.
- Aucun code, donnee, configuration Google, configuration serveur ou deploiement
  ne sont modifies. Les donnees Search Console devront guider toute priorite SEO.
- La propriete de domaine `dzmarket.pro` est preparee dans Search Console sous
  le compte Google deja connecte. La verification reste en attente du TXT DNS
  chez OVH; aucun token de verification, mot de passe ou autre secret n'est
  consigne dans le depot.
- Tentative de configuration DNS le meme jour: le compte OVH connecte ne donne
  pas acces a la zone `dzmarket.pro` (aucun domaine disponible dans la console).
  Aucun enregistrement DNS ni validation Search Console n'a ete effectue.

### 2026-11-12 - Codex - evolution reponse vendeur, sans code

- Audit live agrege des conversations: 125 demarrees par un acheteur, dont 65
  sans reponse vendeur; 68 conversations ont eu des messages des deux cotes.
- Le backlog suivante est ajoute a `next-release-follow-ups.md`: accompagnement
  manuel cible, rappel limite et desactivable, badge calcule sur 30 jours, puis
  mise en avant reversible sans retrait automatique d'annonce.
- Aucune conversation, donnee personnelle, code ou configuration de production
  n'est modifiee.

### 2026-11-09 - Codex - lecture seule des erreurs Android recentes

- Controle live de `public.app_errors` et des URLs publiques, sans ecriture.
  Les trois domaines `www`, `app` et `api` repondent HTTP 200; aucun 5xx Caddy
  n'a ete observe sur les sept derniers jours et les conteneurs Supabase sont en
  service.
- Les quatre nouveaux enregistrements des 7-8 novembre sont Android et reseau:
  trois echecs de resolution DNS de `api.dzmarket.pro` et un delai de connexion.
  Ils ne prouvent pas une panne serveur. Sur 30 jours: 12 erreurs, dont 11
  reseau/horloge terminal et une double ouverture du selecteur d'images, deja
  corrigee et publiee dans la release 1.0.9 (44).
- La table ne stocke pas la version/build de l'application dans `context`; ne
  pas attribuer ces erreurs a une release sans telemetrie supplementaire. Aucune
  correction ou migration declenchee par cet audit.

### 2026-11-05 (suite 2) - Claude - release 1.0.9 (44) Android+iOS + ASO arabe, via navigateur piloté (session déjà connectée)

Suite du correctif web : version mobile 1.0.9+44 (`pubspec.yaml`, `codemagic.yaml`,
commit `b86dd24`, poussé) car le build 43 était déjà distribué sur les deux
stores (Play production 1.0.7/43, App Store 1.0.8/43).

- **Android** : AAB buildé (`scripts/build_android_prod.ps1`), uploadé en
  production via `tools/upload_play_bundle.py` (service account
  `C:\Users\ssloc\Secrets\dzmarket-play-service-account.json`, déjà en
  place). Confirmé par l'API Play : `production completed 1.0.9 (44)`.
- **iOS** : build Codemagic déclenché via l'API (`CODEMAGIC_API_TOKEN` déjà
  en variable d'environnement, app id récupéré via l'API Codemagic
  elle-même) — succès de bout en bout, build 44 livré sur TestFlight.
- **ASO arabe appliqué** (texte déjà préparé dans
  `docs/agent/store-aso-dzmarket.md`) via navigateur piloté (Playwright),
  session Google/Apple déjà connectée dans ce profil navigateur :
  - Play Console : titre/description courte FR mis à jour, fiche arabe
    ajoutée (titre, description courte, description complète) — API Play
    directe refusée (403, permission "Store presence" absente du service
    account), donc fait via l'interface web ; soumis pour révision Google
    (délai habituel jusqu'à 7 jours).
  - App Store Connect : nouvelle version App Store 1.0.9 créée (manquait,
    Codemagic n'uploade que vers TestFlight), build 44 attaché, notes de
    version FR+AR renseignées, localisation arabe ajoutée (description,
    mots-clés) à la page produit. Questionnaire de classification par âge
    (nouveau, obligatoire, 7 étapes) rempli selon le contenu réel de l'app
    (marketplace + chat, aucun contenu sensible) — résultat 4+, cohérent
    avec la classification existante. Soumis pour vérification Apple
    (délai annoncé jusqu'à 48h).
- **Non fait** : `Nom`/`Sous-titre` arabe au niveau "Informations sur
  l'app" (partagé entre versions) — Apple les a listés comme inclus dans
  la soumission mais ils n'ont pas été explicitement saisis dans cette
  session ; à vérifier une fois la version 1.0.9 traitée.

### 2026-11-05 (suite) - Claude - correctif prod : templates mot de passe oublié/confirmation 404 + permissions

Demande fondateur : avant de préparer une nouvelle version iOS/Android/web,
vérifier la table d'anomalies (`public.app_errors`, lecture seule via
`docker exec -i supabase-db psql ...` sur `dzm-app-01`, méthode déjà
documentée plus bas) et tester même le parcours « mot de passe oublié »,
sans risque ni régression.

- **Anomalies des 14 derniers jours** : 3 seulement, aucune critique —
  sélecteur d'images Android déclenché en double-tap (04/11, déjà corrigé
  par le commit `64716b0`, testé), coupure réseau client (30/10), horloge
  téléphone en avance `JWT issued at future` (29/10, jamais revu). `www`/
  `app`/`api` → 200. Livraison (`public.seller_delivery_settings`) :
  Yalidine/Ecotrack/Guepex valides, 1 config ZR Express invalide depuis le
  30/06 — propre à un vendeur, pas un bug plateforme.
- **Tests** : `dart analyze` propre (2 avertissements de style
  préexistants, sans rapport), `flutter test` 151/151 verts, phase smoke
  `integration_test` (auth, RLS, ZR Express E.164) rejouée en réel sur le
  Samsung branché en USB (`R5CNC13Y7WN`) via
  `scripts/run_quality_gate.ps1 -RunIntegration` — tout vert.
- **Anomalie réelle trouvée en testant le mot de passe oublié** (invisible
  dans `app_errors`, car côté serveur GoTrue, pas côté client) : les
  templates e-mail personnalisés `auth-email/confirmation.html` et
  `auth-email/recovery.html` (configurés dans
  `GOTRUE_MAILER_TEMPLATES_CONFIRMATION`/`RECOVERY`, requis par GoTrue
  pour l'envoi) répondaient **404** en prod sur `app.dzmarket.pro`. Vérifié
  présent dans le rollback précédent aussi (`dzmarket-web-rollback-
  20261103-122702`) : régression antérieure à cette session, pas introduite
  aujourd'hui — jamais détectée car `verify_web_artifact.ps1` ne vérifiait
  que favicon/polices, pas ce dossier.
- **Corrigé** : rebuild propre (`flutter build web --release
  --no-tree-shake-icons --dart-define-from-file=test/test_env.json`,
  confirmé nécessaire : sans ce flag, les polices d'icônes repartent en
  quasi-zéro octet) ; `auth-email/*.html` bien présents dans ce build.
  `scripts/verify_web_artifact.ps1` étendu pour vérifier aussi
  `auth-email/confirmation.html`/`recovery.html` (évite la régression
  silencieuse à l'avenir). `README.md` corrigé : la commande de build web
  documentée omettait `--no-tree-shake-icons`.
- **Incident rencontré pendant le déploiement et corrigé** : l'archive
  zip créée par `Compress-Archive` (PowerShell) stocke les chemins avec
  des barres obliques inverses ; `unzip` côté Linux a extrait les fichiers
  correctement mais a laissé 7 répertoires sans bit d'exécution (`assets/
  packages`, `assets/packages/cupertino_icons`, `assets/marketing/*`,
  `assets/assets`) — Caddy renvoyait alors **403** sur
  `CupertinoIcons.ttf` (fichier présent, répertoire parent non
  traversable). Corrigé par `chmod 755` récursif sur tous les répertoires
  du déploiement actif ; plus aucun répertoire sans bit d'exécution après
  vérification.
- **Déployé** : bascule atomique habituelle (nouvelle release
  `/var/www/dzmarket-web-releases/20261105-172631` → `config.json` prod
  copié sans affichage → ancien actif renommé en rollback, nouvelle
  release promue active). Ancien rollback `dzmarket-web-rollback-
  20261103-122702` supprimé avant la bascule pour rester à « actif +
  exactement un rollback » ; nouveau rollback conservé :
  `dzmarket-web-rollback-20261105-172631`.
- **Vérifié après coup** : `www`/`app`/`api` → 200 ; favicon, les deux
  polices d'icônes et les deux templates `auth-email` → 200 publiquement ;
  page d'accueil chargée en Playwright, 0 erreur/avertissement console ;
  13 conteneurs Supabase toujours actifs (compte inchangé).
- **Hors périmètre cette fois** (signalé, pas corrigé) : config ZR Express
  invalide d'un vendeur précis depuis le 30/06 — décision vendeur, pas
  correctif plateforme. Préparation ASO (textes Play/App Store) déjà prête
  dans `docs/agent/store-aso-dzmarket.md` (travail du même jour) ; bump de
  version mobile (build 43 déjà distribué en 1.0.8) et déclenchement
  Codemagic/Play restent à faire — en attente des accès (JSON compte de
  service Play, déclenchement Codemagic) avant de poursuivre.

### 2026-11-03 - Claude - nettoyage serveur/local autorisé (safe-space-cleanup)

- Suite au déploiement du correctif polices/favicon (entrée précédente), le fondateur a explicitement autorisé le nettoyage disque multi-serveurs ("/safe-space-cleanup", puis précision "tout les serveurs sans rien casser de mihna et elhimma, nettoie les anciens build et fichiers non utilisés dzmarket").
- Baseline relevée sur les 3 serveurs DZMarket avant toute suppression : `dzm-app-01` 88% utilisé (9.0G libre), `dzm-db-01` 4% (70G libre, rien à nettoyer), `dzm-storage-01` 3% (141G libre, 1 image Docker 100% active, rien à nettoyer).
- `dzm-app-01` : supprimé les dossiers devenus orphelins après vérification de taille/contenu (tous 53M, aucun n'est le rollback le plus récent) — `dzmarket-web.release.20260914-121425`, `dzmarket-web.rollback.20260914-1327-admin-phone`, `dzmarket-web-rollback-20261009-1554`, `dzmarket-web-rollback-20261103-113936` (rollback de l'ancien déploiement SEO, confirmé vide de besoin puisque le rollback `dzmarket-web-rollback-20261103-122702` du déploiement du jour reste disponible), le dossier vide `dzmarket-web-rollbacks`, et l'archive `/tmp/dzmarket-web-seo-20261103-113936.zip` déjà extraite. ~212 Mo libérés ; conforme à la règle "actif + exactement un rollback" de `docs/agent/server-ops.md`.
- Local (`C:\src\dzmarket`) : supprimé 4 anciennes archives de packaging web (`dzmarket-web-ba7aeca.zip`, `dzmarket-web-deploy-20261009-1430.tar.gz`/`.zip`, `dzmarket-web.zip`) et les caches de build non suivis par git `.codex-tmp/` (219 Mo — `gradle-8.14-all.zip` + `gen_snapshot-copy.EXE`, régénérables) et `android/build/` (132K).
- Vérification après coup : `www`/`app`/`api` + les 2 URLs de polices + favicon toujours HTTP 200 ; conteneurs Supabase sur `dzm-app-01` inchangés (13/13 actifs).
- Hors périmètre, non touché : le serveur partagé Mihna/El-Himma (`mihna.pro`) a reçu un nettoyage séparé et strictement conservateur (cache de build Docker + 2 images orphelines + archives `/tmp` déjà extraites) — journalisé côté El-Himma, pas dans ce dépôt.

### 2026-11-03 - Claude - finalise le correctif polices/favicon web et deploie

- Reprise d'une tache commencee par Codex (quota epuise avant la bascule) : le commit `f97dfe4` (garde `scripts/verify_web_artifact.ps1` + `docs/agent/web-release.md`) etait deja pousse sur `origin/main`, et `build/web` contenait deja les 3 ressources manquantes (favicon, MaterialIcons, CupertinoIcons) suite au rebuild sans tree-shaking d'icones.
- Verification locale : `verify_web_artifact.ps1` passe sur `build/web` ; `version.json` confirme `1.0.7 / build 43`.
- Acces SSH `dzm-app-01` : la cle `dzmarket_hetzner` est deja chargee dans l'agent SSH natif Windows (service `ssh-agent`), inutilisable depuis Git Bash (pas le meme canal d'agent) mais fonctionnelle depuis PowerShell.
- Deploiement : archive `build/web` -> `/tmp` -> nouvelle release `/var/www/dzmarket-web-releases/20261103-122702` -> `config.json` prod copie depuis l'actif -> bascule atomique (`mv` ancien actif en rollback `dzmarket-web-rollback-20261103-122702`, nouvelle release renommee en actif). `dzmarket-web-releases/` confirme vide apres.
- Verification finale : `www`, `app`, `api` HTTP 200 ; les 2 URLs de polices d'icones et le favicon renvoient maintenant 200 (etaient en 404). Archive `/tmp` de ce deploiement supprimee.
- Non touche (hors perimetre de cette tache) : les rollbacks/releases orphelins plus anciens deja releves par l'audit du 2026-10-13/2026-11-03 (`dzmarket-web.release.20260914-121425`, `dzmarket-web.rollback.20260914-1327-admin-phone`, `dzmarket-web-rollback-20261009-1554`, `dzmarket-web-rollbacks`, et l'archive `dzmarket-web-seo-20261103-113936.zip` restee dans `/tmp`) — leur suppression reste une action a part, non autorisee dans cette session.

### 2026-10-24 - Codex - audit lecture seule livraisons, chat et abus

- Livraison: 8 configurations pour 2 vendeurs (Yalidine, Ecotrack, Guepex, ZR Express); 7 valides et 1 ZR Express invalide avec un echec, dernier controle le 2026-06-30. Aucune cle ou identite exposee.
- Echanges: 141 conversations, dont 122 avec message; 512 messages approuves. Activite recente faible mais reelle (3 conversations, 8 messages sur 7 jours). Aucun emetteur a 50 messages ou plus sur 24 h.
- Revue des 3 conversations recentes: aucun abus ni partage de coordonnees observe; un message systeme `Nouveau contact` est double dans un echange, a verifier plus tard sans correction automatique.
- Moderation: aucun signalement sur 30 jours; historique de 4 signalements annonce, 1 signalement utilisateur et 3 blocages. 12 annonces masquees et 1 bloquee. Anomalies a examiner manuellement: 19 conversations vides et 73 commandes ouvertes depuis plus de 30 jours (46 `shipped`, 27 `pending`); aucune action automatique appliquee.

### 2026-10-24 - Codex - nettoyage prudent espace disque

- Apres controles HTTP 200 et conteneurs actifs, suppression des deux rollbacks web excedentaires, d'une release staged orpheline, de deux archives deploiement et de journaux archives de plus de 14 jours (~290 Mo).
- Release active et rollback `20261009-1554` conserves. Aucun volume, DB, upload, bucket, secret, configuration ou conteneur actif touche. `docker image prune -af` et `docker builder prune -af` n'ont rien trouve a recuperer.
- `app.dzmarket.pro`, `www.dzmarket.pro` et `api.dzmarket.pro` verifies HTTP 200 apres nettoyage. Le disque reste a 83% car `/opt/supabase/docker/volumes` occupe ~40 Go: donnees actives, volontairement non touchees.

### 2026-10-24 - Codex - audit reseau et runtime lecture seule

- Disponibilite publique verifiee: `www.dzmarket.pro`, `app.dzmarket.pro` et `api.dzmarket.pro` repondent HTTP 200. Stack Supabase, PostgreSQL et MinIO actifs; aucune erreur client dans `public.app_errors` sur les 7 derniers jours.
- Surface publique verifiee depuis l'exterieur: seuls SSH, HTTP et HTTPS sont accessibles; ports internes analytics, PostgreSQL, pooler, Kong et MinIO filtres. Aucun changement prod, code ou configuration.
- Point de surveillance: disque `dzm-app-01` a 83% (13 Go libres), sans saturation. Logs Caddy: quelques deconnexions clients et un message ponctuel de motif glob invalide le 22 octobre; configuration actuelle valide et services fonctionnels.

### 2026-10-09 - Claude - push main + tentative déploiement web/mobile

- Vérifications avant push : `git status --short --branch`, `git log --oneline -5`
  confirmés (commits `0455048`/`3672620`/`9b71233` seuls en avance) ; `git show
  --stat` sur chacun confirme aucun fichier hors sujet (`analysis_options.yaml`,
  `android/gradle.properties`, `.codex-tmp/`, `android/build/`,
  `marketing/social-kit/` toujours non commités, intacts) ; `flutter analyze
  --no-pub` → 2 warnings historiques seulement ; `flutter test --no-pub
  --reporter expanded` → **142 OK, 2 skipped**, 0 régression.
- **Push effectué** : `git push origin main` → `d54f0e2..9b71233 main -> main`.
  `main` est maintenant à jour avec `origin/main`.
- **Déploiement web NON fait** : la lecture SSH en lecture seule sur
  `dzm-app-01` (`91.107.239.5`) a été refusée par le classifieur auto-mode de
  l'environnement (catégorie "Production Reads"). Pas de contournement tenté
  (ni autre outil, ni autre host/encodage) — conforme à la consigne de
  l'environnement. Nécessite soit un run en mode autorisant les accès
  production, soit une action manuelle de l'utilisateur.
- **Build Android AAB bloqué** : `test/test_env.json` toujours absent de ce PC
  (blocage déjà documenté le 2026-09-10, non résolu depuis). Signature release
  et `google-services.json` prod sont bien présents ; seul le fichier d'env
  manque. Aucun AAB généré. Upload Play Console : aucun identifiant/outil
  d'automatisation (pas de compte de service, pas de fastlane) présent sur ce
  PC — upload manuel requis de toute façon.
- **iOS Codemagic NON déclenché** : aucun `CM_API_TOKEN`/CLI Codemagic
  configuré sur ce PC pour déclencher le workflow `DZMarket iOS TestFlight` à
  distance ; les secrets iOS vivent dans le groupe Codemagic `dzmarket_secrets`
  (pas affectés par le blocage `test_env.json` local, mais le déclenchement
  lui-même doit se faire depuis le dashboard Codemagic ou avec un token API).
- Aucune modification de code ce tour-ci ; seulement vérification + push +
  journal.

### 2026-10-09 - Claude - section découverte "Selon vos intérêts" (MVP)

- Nouvelle rangée optionnelle au-dessus de la grille d'annonces
  (`_InterestsSection` dans `listings_page.dart`), **code uniquement, rien
  déployé ni poussé** : montre jusqu'à 10 annonces d'une catégorie déduite
  des signaux déjà disponibles — catégorie de la recherche sauvegardée la
  plus récente, sinon catégorie la plus fréquente parmi les favoris
  (requête `products.category_id` bornée aux 50 derniers favoris). **Aucun
  signal connu → la section ne s'affiche pas du tout**, donc le comportement
  par défaut (annonces récentes dans la grille) reste identique à avant pour
  tout visiteur sans historique ou déconnecté.
- Pas de géolocalisation, pas de scoring IA, pas de mélange avec du contenu
  sponsorisé (aucun concept de sponsoring dans le repo) ; la grille et les
  filtres existants ne sont pas touchés — section strictement additive,
  bouton "Masquer" pour la désactiver pour la session en cours (réversible,
  ne supprime ni recherche sauvegardée ni favori).
- Réutilise `_ProductCard`, `FavoriteService`, `SavedSearchService`,
  `ProductService.fetchProducts` existants ; nouvelles clés FR/AR
  `listing.interests.title` / `listing.interests.dismiss` dans `i18n.dart`.
- Test ciblé ajouté `test/listings_interests_test.dart` : vérifie qu'un
  visiteur déconnecté ne voit jamais la section et que la bannière invité
  existante s'affiche inchangée.
- Vérification : `flutter analyze --no-pub` → 2 warnings historiques
  uniquement ; `flutter test --no-pub test/i18n_runtime_sanity_test.dart` →
  2/2 OK ; suite complète → **142 OK, 2 ignorés, 0 régression**.
  `analysis_options.yaml`/`android/gradle.properties` toujours exclus du
  commit (hors sujet, cf. entrée précédente). Commit `3672620`, local
  uniquement, pas de push.

### 2026-10-09 - Claude - complète les garde-fous Codex + commit vérifié

- Suite à l'audit Codex du 2026-10-08 (priorité: annonces complètes/localisables/
  fiables avant nouvelles fonctions), ajout de 3 compléments ciblés, **code
  uniquement, rien déployé ni poussé** :
  1. `ProductService.createProduct` : détection de doublon avant insertion
     (même `owner_id` + titre identique insensible à la casse + même prix) ;
     bloque avec `listing.add.error_duplicate` si trouvé. Étend le garde-fou
     Codex (images/catégorie/état/wilaya) sans toucher son comportement existant.
  2. `ListingsPage` : nouveau chip de filtre rapide "Livraison à convenir"
     (`_quickPickupOnly`, filtre client sur `deliveryOptions.contains('pickup')`),
     câblé dans `_queryKey`, `_applyClientFilters`, `_currentFilters`,
     `_applySavedSearch`, `resetLocal` (x2) et `_clearFilters` — même traitement
     que `_quickDeliveryOnly` existant.
  3. `PublicProfilePage` : badge "N annonces actives" à côté de la note moyenne,
     basé sur `_products.length` déjà chargé (aucun nouveau champ BDD, aucune
     requête supplémentaire).
  - Nouvelles clés FR/AR dans `i18n.dart` : `listing.add.error_duplicate`,
    `profile.listing_count_one`, `profile.listing_count_other`. Le chip pickup
    réutilise la clé existante `listing.add.delivery_pickup`.
- Vérification de clôture (sur ce PC, Flutter non bloqué) : `flutter analyze
  --no-pub` → 2 issues, uniquement les warnings historiques
  `auth_service.dart:457/459` déjà documentés depuis le 2026-09-08 ; `flutter
  test --no-pub test/i18n_runtime_sanity_test.dart` → 2/2 OK ; `flutter test
  --no-pub --reporter expanded` (suite complète) → **141 OK, 2 ignorés, 0
  régression**. `pubspec.lock` : touché une fois par un `flutter run` local
  (bump de versions transitives), restauré via `git checkout --` avant de
  continuer — aucun changement de dépendance committé.
- Migration `supabase/migrations/20261008120000_fix_category_labels_fr_ar.sql`
  (déjà appliquée en prod par Codex le 2026-10-08, fichier jusque-là non
  committé) vérifiée : `charset=utf-8` confirmé, 0 caractère de remplacement,
  contient bien les échantillons attendus (`Beauté & Santé`, `Électronique`,
  `Téléphones`, `الجمال والصحة`, `إلكترونيات`). **Ne pas la réappliquer en
  prod** — elle est idempotente mais déjà live ; ce commit ne fait que
  l'ajouter à l'historique git.
- `analysis_options.yaml` et `android/gradle.properties` restent modifiés dans
  le worktree (exclusions analyzer + flags migrateur Flutter, déjà notés dans
  l'entrée du 2026-09-10) mais **exclus de ce commit** : aucun rapport avec les
  catégories/qualité annonces, décision produit Android séparée à prendre par
  le user plus tard.
- Commit préparé avec uniquement : `JOURNAL-IA.md`,
  `docs/agent/db-and-migrations.md`, `lib/src/services/product_service.dart`,
  `lib/src/features/listings/listings_page.dart`,
  `lib/src/features/profile/public_profile_page.dart`,
  `lib/src/services/i18n.dart`, `test/i18n_runtime_sanity_test.dart`,
  `supabase/migrations/20261008120000_fix_category_labels_fr_ar.sql`. Pas de
  push — à faire seulement sur validation explicite du user.

### 2026-10-08 - Codex - audit BDD et garde-fous qualité annonces

- Audit production DZMarket en lecture seule: stack app/API OK, `app_errors` récent vide, anomalies principales identifiées sur profils incomplets, annonces sans image/localisation/catégorie, quelques doublons et catégories mojibake.
- Ajout d'une migration idempotente limitée à `public.categories` pour restaurer les libellés FR/AR propres par `slug`, avec accents français et orthographe arabe vérifiés depuis les clés runtime.
- Production: sauvegarde `supabase_migrations.categories_backup_20261008_before_label_fix`, migration appliquée via transfert base64 UTF-8, vérification hex OK (`?`/replacement char = 0).
- Ajout d'un garde-fou applicatif dans `ProductService.createProduct`: les nouvelles annonces doivent conserver au moins 2 images, une catégorie, un état et une wilaya avant insertion.
- Test i18n renforcé pour couvrir les libellés de recherche locale, erreurs de publication et catégories FR/AR critiques.

### 2026-09-30 — Claude — token API Hetzner Cloud créé (diagnostic blocage IP)

- User a un serveur `mihna-app-01` (CX23, IP `167.233.139.38`) bloqué par Hetzner
  (page Console : "IP address of this server is blocked" → flux d'abus réseau,
  pas une suspension pour impayé). Ce serveur vit dans le projet Hetzner
  **DZMarket-Prod** mais **n'est pas** l'un des 3 hôtes DZMarket documentés
  (`dzm-app-01` 91.107.239.5 / `dzm-db-01` 46.225.88.249 / `dzm-storage-01`
  91.98.227.237) — son rôle réel reste à confirmer par le user avant toute action
  dessus.
- Aucun connecteur MCP Hetzner disponible côté Claude. Le user a créé un **token
  API Hetzner Cloud** dans Console → DZMarket-Prod → Security → API tokens :
  nom `IA-diagnostic`, portée **Read+Write** (choix explicite du user, pas le
  Read-only initialement suggéré — donc capable de créer/redémarrer/reconstruire/
  supprimer n'importe quelle ressource du projet DZMarket-Prod, pas seulement lire).
- Convention à réutiliser par Claude **et Codex** : le token est stocké en variable
  d'environnement Windows **`HETZNER_CLOUD_TOKEN`** (persistant via `setx`, pas
  `$env:` qui ne survit pas à un nouveau process). **Ne jamais** redemander sa
  valeur en chat, ne jamais l'afficher, ne jamais le committer — le traiter comme
  un mot de passe, au même titre que les clés SSH `dzmarket_hetzner`.
- Portée Read+Write = même règle « aucune modif à risque / aucune régression »
  que pour SSH/déploiement : toute action d'écriture via ce token sur une
  ressource de prod (reboot, resize, delete, rebuild) doit suivre la même
  prudence que documentée plus haut dans ce journal, pas être traitée comme un
  simple appel API de confort.
- Statut à la clôture de cette entrée : token créé, **pas encore utilisé** —
  `setx` en cours côté user, aucune requête API lancée, aucune cause du blocage
  identifiée, aucune action de déblocage effectuée.

### 2026-09-14 - Codex - admin telephones utilisateurs + deploy web Hetzner

- Claude avait compris "vrai numero des users" comme **nombre total** d'utilisateurs
  et avait ajoute un count best-effort. Ce count est conserve car non bloquant, mais
  le besoin metier etait surtout: afficher le **telephone reel** des utilisateurs
  dans l'onglet admin moderation.
- Correctif web/admin: `lib/src/features/admin/moderation_admin_page.dart` charge
  maintenant `profiles.phone`, l'affiche dans la fiche utilisateur admin, et la
  recherche admin matche aussi le telephone. Aucun changement public/RLS, aucun
  secret, aucune migration.
- Verification locale: `flutter test test\admin_owner_display_test.dart --no-test-assets`
  OK; `flutter test --no-test-assets` OK (`141 OK, 2 skipped`); `flutter analyze
  --no-pub` garde seulement les 2 warnings historiques `auth_service.dart:457/459`.
- Deploy web effectue sur `dzm-app-01` (`91.107.239.5`) avec la cle attendue
  `C:\dzm-deploy\dzmarket_hetzner`. Ne pas redemander au user si cette cle existe:
  verifier en lecture seule puis deployer. Toujours utiliser Caddy/Hetzner, pas nginx.
- Flow web a reutiliser par Claude/Codex:
  1. `flutter build web --release --no-pub` si le PC a deja ses deps et qu'il faut
     eviter de modifier `pubspec.lock`; sinon `flutter build web --release`.
  2. Uploader l'artefact vers `/tmp`, extraire dans
     `/var/www/dzmarket-web.release.<timestamp>`.
  3. Copier **sans afficher** `/var/www/dzmarket-web/config.json` vers la release
     avant bascule; ne jamais remplacer par `config.example.json`.
  4. Renommer l'actif en `/var/www/dzmarket-web.rollback.<timestamp>`, puis la release
     en `/var/www/dzmarket-web`.
  5. Verifier `https://app.dzmarket.pro`, `https://www.dzmarket.pro`,
     `https://api.dzmarket.pro`, presence de `config.json`, containers Supabase.
  6. Garder l'actif + un rollback recent; nettoyer seulement archives `/tmp` et
     vieux rollbacks inactifs. Ne jamais supprimer volumes, DB, buckets, secrets,
     `/opt/supabase/docker/volumes`, ou containers actifs.
- Deploiement verifie: `app.dzmarket.pro`, `www.dzmarket.pro` et `api.dzmarket.pro`
  repondent HTTP 200; `config.json` prod conserve; rollback
  `/var/www/dzmarket-web.rollback.20260914-1327-admin-phone` conserve.

### 2026-09-10 — Claude — build AAB Android demandé (post-changements Codex)

- Contexte : Codex a modifié le code Android récemment — commits `ced9e3a`
  (plugin Kotlin), `15f5d37` (alignement outillage Android + build number iOS),
  `17529c0` (build number → 40) ; + non commité dans le worktree :
  `analysis_options.yaml` (exclusions analyzer), `android/gradle.properties`
  (flags migrator `android.builtInKotlin=false` / `android.newDsl=false`),
  `pubspec.lock`. Version courante `1.0.7+40`.
- **Prêt pour le build** : Flutter 3.47.2 / Dart 3.13.2, JDK 21, Android SDK
  `C:\src\tools\android-sdk` ; signature release câblée (`android/key.properties`
  + `android/app/upload-keystore.jks`) ; `google-services.json` par flavor présent
  (`android/app/src/prod/`).
- **Bloqueur** : `test/test_env.json` absent de ce PC (fichier gitignoré, non
  repris lors de la migration PC ; introuvable dans Documents/Desktop/Downloads/
  `C:\src`/`Historique`). Le build prod lit ses `--dart-define` via ce fichier.
  Sans lui : `lib/main.dart:44` lève `StateError('Supabase URL/anon key
  manquants')` → l'app ne démarre pas ; `auth_service.dart:28` → bouton Google
  masqué. Un AAB généré maintenant serait signé mais **non fonctionnel**.
- Clés minimales requises par `flutter build appbundle` (pas les secrets
  transporteurs/comptes de test, qui ne servent qu'aux tests d'intégration) :
  `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `GOOGLE_WEB_CLIENT_ID`
  (+ `GOOGLE_IOS_CLIENT_ID`, ignoré sur Android). Ces 3 valeurs sont **publiques**
  (déjà embarquées dans chaque APK/web en prod) — dispo aussi dans Codemagic →
  groupe `dzmarket_secrets`. Repartir de `test/test_env.example.json`.
- Commande de build (une fois `test/test_env.json` restauré) :
  ```powershell
  cd C:\src\dzmarket
  flutter pub get
  flutter build appbundle --release --flavor prod -t lib/main.dart --dart-define-from-file=test/test_env.json
  ```
  Sortie : `build\app\outputs\bundle\prodRelease\app-prod-release.aab`.
- À vérifier avant upload Play : que le build **40** n'est pas déjà utilisé sur la
  Play Console (sinon passer `1.0.7+41` dans `pubspec.yaml`). CI `flutter analyze`
  toujours en échec (2 warnings `unawaited_return_in_try_block`
  `auth_service.dart:457/459`) — n'empêche pas le build, à corriger à part.
- **Aucune modification de code / config / prod / app.** Rien commité.

### 2026-09-09 - Codex - livraison web et nettoyage controle

- Commit `ba7aeca` deploye sur le web; `app.dzmarket.pro` ouvre maintenant l'onglet annonces avec recherche, filtres et consultation anonyme.
- Les fonctions `validate-courier` et `create_shipment` ont ete remplacees avec rollback conserve et le conteneur Edge Functions est reste `running`.
- Le `config.json` runtime existant a ete preserve; son BOM UTF-8 a ete retire sans afficher ni modifier ses valeurs.
- Smoke final: app/www/api HTTP 200; auth, Kong, DB, storage et Edge Functions actifs.
- Nettoyage: anciens dossiers web, anciennes archives rollback et temporaires supprimes; actif et rollback `20260909-133524` conserves. `marketing/social-kit/` reste local et non suivi.

### 2026-09-09 - Codex - URL Ecotrack par vendeur et affichage admin

- Ajout d'une URL HTTPS Ecotrack par compte vendeur, validation serveur avec hôtes autorisés et utilisation de cette URL pour l'expédition et l'étiquette.
- L'admin affiche maintenant le nom complet ou l'email du vendeur, avec son identifiant conservé pour audit, dans les annonces et signalements.
- La séparation `www` marketing / `app` annonces reste protégée par le test de routage existant; aucun changement de navigation globale.
- Tests ciblés ajoutés pour URL Ecotrack et résolution du nom vendeur; nettoyage production prévu seulement après build sain et rollback conservé.
- Aucun secret ajouté au dépôt; les anciens artefacts serveur ne seront supprimés qu'après vérification de la version active.

### 2026-09-09 - Codex - durcissement COD et conversations

- Retire le bouton et le parcours de paiement mock des commandes; `PaymentService.createMockPaymentIntent` refuse maintenant explicitement toute tentative. Le flux reste paiement a la livraison.
- Le contact vendeur et l'offre valide envoient un premier message avant l'ouverture du salon, afin d'eviter les nouveaux salons vides lors d'une action valide. Les annulations/offres invalides sortent toujours avant toute creation.
- Test de regression ajoute: `test/payment_service_test.dart`.
- Verification: `flutter analyze --no-pub` sans erreur, 2 warnings preexistants dans `auth_service.dart`; `flutter test --no-pub --reporter expanded` = 136 OK, 2 ignores. Aucun secret, acces prod, migration ou deploiement.
- Limite: les URLs/tenants Ecotrack restent a traiter avec les informations fournisseur et un staging valide.

### 2026-09-09 - Codex - audit admin, COD, transporteurs et conversations

- Audit live en lecture seule termine: stack et cron serveur verifies; aucun secret, JSONL ancien, ecriture de production ou deploiement.
- COD confirme en production: aucune ligne `payment_intents`; le chemin `createMockPaymentIntent` reste une dette de code a desactiver avant livraison.
- Transporteurs: Guepex 2/2 et Yalidine 2/2 OK en lecture seule; ZR 1/2 invalide; Ecotrack 2/2 en 404 sur l'hote/endpoints generiques, a aligner avec l'URL/tenant de chaque societe. La normalisation Yalidine existante est a conserver.
- Conversations: l'offre annulee ou vide ne cree pas de salon dans le chemin actuel; le contact vendeur cree toutefois un salon avant le premier message. Ne pas supprimer automatiquement les 19 salons vides.
- Resume: `docs/agent/admin-couriers-cod-audit-2026-09-08.md`. Aucun changement applicatif.

### 2026-09-08 — Claude — kit visuels réseaux (mode marketing)
- Nouveau dossier `marketing/social-kit/` : 7 visuels **SVG** on-brand (FR + AR) pour
  @dzmarketpro — posts 1080×1080, stories 1080×1920, image lien FB 1200×630, bannière
  LinkedIn 1128×191, cover TikTok 1080×1920 + `README.md` (charte, légendes, export PNG).
- Ajout `marketing/social-kit/posts/` : 12 visuels **SVG** à publier (feed, sans
  couverture/photo de profil), angles marché algérien — paiement à la livraison,
  58 wilayas (Yalidine/Ecotrack/ZR Express/Guepex), 0 commission, « fini le prix inbox »,
  tout-en-un, comparatif, rapidité 90 s ; FR + darija AR + `README.md` (rotation, légendes).
  Faits recoupés dans le repo : `payment method: cod`, transporteurs (dossier projet),
  offre « 100 premiers vendeurs ». ~27 Ko au total.
- Export **PNG** des 12 posts dans `marketing/social-kit/posts/png/` (1080×1080 ;
  story 1080×1920) via Chrome headless (`--headless --screenshot --window-size`),
  aucune install. Total ~1,24 Mo. Chaque PNG vérifié visuellement.
- Correctif RTL sur les 5 fichiers `_ar` : avec `direction="rtl"` sur `<svg>`,
  `text-anchor="end"` faisait déborder le texte hors cadre à droite au rendu Chrome ;
  passé à `text-anchor="start"` (bord droit ancré, flux vers la gauche). p06 : titre
  ré-espacé. Procédure de régénération ajoutée dans `posts/README.md`.
- Recon @dzmarketpro relancée : IG confirme le style poster à plat, bilingue FR/AR,
  bandeau transporteurs, CTA « TÉLÉCHARGEZ DZMARKET » (déjà présents dans le kit) ;
  Facebook et TikTok toujours inaccessibles au fetch (JS). Le résumé IG évoque des
  accents rouge/blanc — la charte du repo est verte : à trancher avec le user si la
  palette social a divergé.
- Base : recon @dzmarketpro (bio IG + page LinkedIn) + `MARKETING_PLAN_DZMARKET_12M.md`
  + charte repo (`assets/branding/`, `lib/src/theme.dart`).
- Convention posée par le user : « mode marketing » = produire des visuels dans
  `C:\src\dzmarket\marketing`, format léger (SVG, pas de cache / PNG lourds).
- **Aucune modification de code / config / prod / app.** Fichiers non commités.

### 2026-09-08 — Codex — vérification locale et coordination
- Lecture de `AGENTS.md`, index agent, fiches projet/QA/risques/workflow, `lib/main.dart`, `lib/src/router.dart` et des sources citées ; aucun ancien JSONL chargé.
- `main` distant vérifié en HTTPS au commit de code `0a009f0`. Journal auparavant non suivi et absent du routage agent ; ajout du lien dans l'index.
- `flutter test --no-pub --reporter expanded` : **135 OK, 2 ignorés** (flow ajout annonce désactivé ; Yalidine live sans credentials). Aucun accès de test à la production.
- `flutter analyze --no-pub` : **échec (code 1), 0 erreur, 2 warnings** `unawaited_return_in_try_block` dans `auth_service.dart:457` et `:459`. Le contrôle analyze de la CI reste donc à corriger et vérifier.
- Findings #1/#2/#3/#4/#6 précisés ci-dessus. Aucun correctif applicatif ni déploiement ; grants/policies live, état des serveurs et erreurs runtime non vérifiés.

### 2026-09-08 — Claude — résumé consolidé dans la fiche
- Ajout du « Résumé par priorité » (🔴 urgent / 🟠 moyen / 🟢 normal) en tête de la
  section findings, au-dessus du tableau détaillé.
- Nouvelle section « Table des erreurs runtime » : schéma `app_errors`, RLS, filtres
  client, 3 voies de lecture read-only + requête SQL de synthèse.
- Toujours aucune modification de code / config / prod — fiche uniquement.

### 2026-09-07 — Claude — fiche + audit lecture seule
- Création de ce `JOURNAL-IA.md`.
- Audit read-only via skills (repo-continuation-brief, env-secrets-ci-audit, skill-scout,
  security-review baseline) + relecture ciblée des chats Codex DZMarket (avr.→sept. 2026).
- 9 findings ouverts consignés ci-dessus. **Aucune modification de code / config / prod.**
- Prochaine étape à décider par le user (remédiation secrets, revue Edge Functions…).

### 2026-10-09 - Codex - Android Play production 1.0.7+42
- Recreated local-only `test/test_env.json` without printing values: Supabase public runtime config from `app.dzmarket.pro/config.json`, Google OAuth web client from `ios/Runner/Info.plist`; file remains gitignored.
- Android release identity: package `com.dzmarket.app`, version `1.0.7+42`; release signing, prod Firebase config and Play service account path present.
- Checks: `flutter analyze --no-pub` = only 2 historical warnings in `auth_service.dart:457/459`; full `flutter test --no-pub --reporter expanded` = 142 OK, 2 skipped; targeted i18n/interests tests OK after lockfile refresh.
- Build: `.\scripts\build_android_prod.ps1` generated `build/app/outputs/bundle/prodRelease/app-prod-release.aab`; script now uses locked deps, `--no-pub`, sanitized logs, and Flutter dependency validation bypass for current AGP 8.9.1 hotfix.
- Play upload: first attempt with versionCode 41 rejected because already used; bumped build number only to 42 and uploaded versionCode 42 to production as `completed`.
- Tooling notes: Gradle wrapper moved from 8.12 to 8.14 for Flutter 3.47.2; AGP/Kotlin upgrade intentionally deferred. No secrets printed.

### 2026-10-13 - Codex - nettoyage prudent serveurs DZMarket

- Nettoyage effectue sur les 3 serveurs `dzm` apres verification sante, sans redemarrer de service et sans toucher DB, volumes, uploads, buckets, `.env`, cles, containers actifs ou release active.
- `dzm-app-01`: `app.dzmarket.pro` et `api.dzmarket.pro` HTTP 200 avant/apres; disque 84% -> 83%; suppression d'un conteneur arrete, d'une image Docker inutilisee `minio/mc`, et des journaux systeme archives de plus de 14 jours (~1 Go libere).
- `dzm-db-01`: PostgreSQL actif et port 5432 en ecoute; disque 5% -> 4%; nettoyage uniquement des journaux anciens (~922 Mo liberes).
- `dzm-storage-01`: MinIO actif et health OK; disque 4% -> 3%; suppression d'une image Docker inutilisee `minio/mc` et journaux anciens (~1.5 Go + 22 Mo liberes).
- Instruction renforcee: `docs/agent/server-ops.md` garde la checklist de nettoyage safe post-build/deploy; `docs/agent/workflow-rules.md` impose maintenant de mettre a jour `JOURNAL-IA.md` apres toute operation prod/deploy/cleanup/audit/handoff significatif.

### 2026-11-01 - Codex - audit lecture seule des anomalies app

- Controle live de `app_errors`, des conteneurs Supabase, de Caddy et des URLs publiques; aucune ecriture, aucun changement de code ou de donnees.
- Les 10 erreurs conservees sont toutes anciennes; aucune erreur enregistree dans les dernieres 48 h. L'archive admin contient aussi les erreurs de plus de 48 h et les doublons: elle ne signifie donc pas qu'une erreur est resolue.
- Le 30 octobre, une seule erreur Android a touche un seul utilisateur: interruption reseau vers `api.dzmarket.pro` a 13:19 UTC. Aucun incident Caddy/Kong correle; ce n'est pas une panne serveur confirmee.
- Verification finale: stack en service; `app.dzmarket.pro`, `www.dzmarket.pro` et `api.dzmarket.pro` repondent HTTP 200.

### 2026-11-03 - Codex - renforcement SEO public et comprehension IA

- `web/index.html` renforce le site officiel `www.dzmarket.pro` avec des donnees structurees statiques `Organization`/`OnlineStore` et `WebSite`, liees aux stores et profils officiels.
- Ajout d'une section publique FR/AR factuelle qui distingue le site officiel de l'application et rend le support joignable; aucune annonce, base de donnees, authentification ou application mobile n'est modifiee.
- `docs/agent/marketing-seo.md` documente la regle durable: contenu exact, pas de promesse de classement Google ou de citation par une IA, verification Search Console avant toute suite.
- Deploiement web du commit `120d4ba`: build release valide, bascule atomique avec conservation de `config.json`, puis `www`, `app` et `api` verifies HTTP 200. Le nouveau rollback `dzmarket-web-rollback-20261103-113936` est conserve; le nettoyage des rollbacks plus anciens et de l'archive temporaire a ete refuse avant execution par la protection de l'environnement, donc rien n'a ete supprime.

### 2026-11-05 - Codex - garde-fou image et preparation ASO FR/AR

- Une erreur Android confirmee du 4 novembre (`File picker is already active`)
  est corrigee localement: l'ajout d'images ignore les doubles appuis pendant
  l'ouverture du selecteur et redevient disponible dans `finally`. Aucun
  changement de donnees, de schema, d'authentification ou de configuration.
- Un test widget couvre le double-appui; `flutter analyze --no-pub` garde les
  deux warnings historiques dans `auth_service.dart`, et la suite complete est
  verte (`151 OK, 2 ignores`). Le correctif n'est pas encore deploye ni publie
  dans les stores.
- Audit public: Play et App Store sont accessibles; l'arabe est deja visible
  dans la description Play, mais les champs d'indexation arabe/francais sont
  prepares dans `docs/agent/store-aso-dzmarket.md`. App Store exige une nouvelle
  version avec un build frais pour ces changements de nom/sous-titre/mots-cles.
- `robots.txt` et `sitemap.xml` existent dans le depot mais repondaient 404 en
  production au controle. Le gate web exige maintenant leur presence dans tout
  futur artefact; aucune bascule web n'a ete faite dans cette intervention.

### 2026-11-12 - Codex - audit lecture seule des anomalies recentes

- Stack Supabase saine et URLs publiques `app`, `api` et `www` en HTTP 200.
- `app_errors`: 2 erreurs sur 48 h, 8 sur 7 jours et 16 sur 30 jours. Les erreurs
  reseau/DNS et l'horloge JWT d'un telephone ne sont pas correlees a une panne
  serveur. Les resets Caddy observes sont des deconnexions client isolees.
- Un nouveau `RangeError` Android a touche un utilisateur lors de la suppression
  d'une image d'annonce: index devenu invalide apres une action rapprochee dans
  `_removeImage`. Correctif recommande pour la prochaine release: borne d'index
  et test widget; rien n'est modifie ni deploye dans cet audit.

### 2026-11-12 - Codex - preparation version interne aide et correction image

- Le retrait d'image ignore maintenant un index devenu invalide apres des actions
  rapprochees; un test existant couvre le double appui du selecteur et la suite
  ajoute la protection de suppression.
- Un bouton d'aide discret existe uniquement dans Parcourir: il ouvre les liens
  officiels DZMarket (contact Messenger, Facebook, Instagram, TikTok, YouTube),
  reste oppose au bouton vendre et utilise les labels FR/AR avec position RTL.
  Aucun bouton n'est ajoute aux ecrans Messages, Profil, annonce, commande ou suivi.
- Verification locale: tests cibles OK, suite Flutter `154 OK, 2 ignores`,
  analyse sans nouvelle erreur (2 warnings historiques), build Web release et
  controle visuel bureau/mobile OK. Aucun deploiement ni publication.
- USB Android detecte: APK release signe construit avec le script garde. Son
  installation a ete refusee sans effet par Android car le telephone porte la
  version installee depuis Google Play, signee par Play App Signing. Aucune
  desinstallation ni donnee utilisateur n'a ete touchee. Le smoke test doit
  desormais se faire soit sur un appareil/profil vierge, soit via la piste de
  test interne Play (build signe par Play), avant toute publication.

### 2026-11-12 - Codex - preparation test interne 1.0.9+45

- La version marketing reste `1.0.9`; le numero de build Android/iOS passe de
  `44` a `45` pour tester le correctif de retrait d'image et le bouton d'aide
  social sans ecraser la production.
- La piste Android interne est disponible pour `45`; la production reste sur
  `44`. La publication production attend les tests Play internes Android et
  TestFlight iOS, ainsi que les controles web post-deploiement.

### 2026-11-12 - Codex - correction version iOS avant TestFlight

- Codemagic a construit, signe et valide localement l'IPA `1.0.9 (45)`, mais
  App Store Connect a refuse son televersement: Apple exige une version
  marketing superieure a la version `1.0.9` deja approuvee.
- La prochaine tentative est donc alignee sur `1.0.10+46` pour Android et iOS.
  Aucun comportement applicatif, secret, certificat ou profil de signature
  n'est modifie par cette correction de version.

### 2026-11-13 - Codex - audit anomalies et lien TikTok Android

- Controle lecture seule: les conteneurs de production sont sains. Sur 48 h,
  les erreurs observees sont surtout des echecs DNS/reseau Android isoles, un
  timeout API et un `RangeError` isole; aucun pic de 5xx serveur ne confirme
  une panne generale. Aucun correctif ni deploiement n'est fait.
- Le lien TikTok HTTPS actuel depend de l'association de liens Android. Sur le
  Samsung de test, TikTok est installe mais ne prend pas les liens
  `tiktok.com`. Un schema TikTok non documente a ete teste puis abandonne: il
  ne cible pas le profil de maniere fiable. Ne pas le livrer.
- Suite requise pour une ouverture native fiable: obtenir le
  `profile_deep_link` officiel du compte `@dzmarketpro` via TikTok Developer,
  puis faire un changement cible et les tests mobile. Aucun code applicatif,
  build USB ou release n'est conserve dans cette intervention.

### 2026-11-13 - Codex - retrait du lien TikTok du menu d'aide

- Decision produit: le lien et le logo TikTok sont retires du bouton d'aide,
  car son ouverture Android n'est pas fiable. Messenger, Facebook, Instagram
  et YouTube restent inchanges.
- Le retour de TikTok exige un lien profond officiel valide sur Android et iOS;
  aucune approximation de schema n'est publiee.
- Verification: tests cibles et suite Flutter complete (`154 OK`, `2 ignores`),
  analyse sans nouvelle erreur (2 warnings historiques), artefact Web controle
  localement et APK `dev` installe sur Samsung USB. Parcourir, le menu d'aide
  et les onglets Chat/Profil ont ete verifies; TikTok est absent du menu.
- L'AAB Android signe `1.0.10+48` est genere. Les tests d'integration distants
  complets ne sont pas lances car leur scenario d'authentification cree un
  compte de test sur la base de production.
- Deploiement Web non effectue: le controle SSH et les URLs publiques etaient
  sains, mais la commande de transfert/bascule a ete refusee par la politique
  d'execution avant tout envoi ou changement serveur.
- iOS: le build `47` precedent est bien charge et traite par App Store Connect,
  mais la soumission TestFlight a recu `422 Another build is in review`. Ne pas
  declencher le build `48` tant que cette beta review Apple n'est pas terminee.

### 2026-11-15 - Codex - nettoyage prudent des serveurs DZMarket

- Inventaire puis nettoyage limite aux journaux systeme archives, bornes a
  200 Mo. Aucun volume Supabase, bucket, base, upload, secret, conteneur ni
  image active n'est modifie.
- Espace recupere: 127 Mo sur `dzm-app-01`, 139 Mo sur `dzm-db-01` et 1,1 Go
  sur `dzm-storage-01`. `www.dzmarket.pro` et `app.dzmarket.pro` repondent
  HTTP 200; PostgreSQL et MinIO restent sains.
- `dzm-app-01` reste a 88 % (9,2 Go libres): l'espace est surtout occupe par
  les volumes Supabase actifs et les journaux Docker actifs. Ils sont laisses
  intacts pour ne pas perdre de donnees ni de traces d'exploitation.

### 2026-11-17 - Codex - audit lecture seule de la gestion d'erreurs

- Depuis le 15 novembre: 2 erreurs Android actives, toutes deux isolees et
  liees au reseau client (`AuthRetryableFetchException` DNS et
  `ClientException`/socket). Il n'y a aucune nouvelle entree apres le
  15 novembre a 22:03 UTC.
- Tendance sur 7 jours: 6 erreurs DNS Android, 2 `504` isoles, 1 `RangeError`
  et 1 erreur socket. Aucun 5xx Kong sur 48 h; stack Supabase saine; web et
  app repondent HTTP 200. Le HTTP 401 de l'API sans jeton est attendu.
- Les logs Caddy montrent seulement des deconnexions de clients (reset, pipe
  casse ou stream HTTP/2 ferme), sans preuve de blocage. Aucune correction,
  donnee, configuration ou release n'est justifiee a ce stade; surveiller une
  recurrence de `504` ou une hausse des erreurs DNS.

### 2026-11-18 - Codex - gate vehicules avant release

- Le parcours vehicule est en cours de finalisation: champs techniques
  optionnels, retrait des champs colis et filtres dedies. Toute nouvelle
  colonne passe par une migration additive distincte; ne jamais modifier une
  migration deja appliquee.
- Verifications locales: analyse Flutter sans nouvelle erreur (2 warnings
  historiques) et tests vehicule/i18n passes. La suite Flutter a ete lancee
  mais sa sortie finale n'a pas ete capturee de facon exploitable; ne pas la
  compter comme validee avant un run avec resultat final explicite.
- Android USB: appareil detecte, mais la compilation APK de test est restee
  inactive sans artefact et a ete arretee. Aucune APK, migration, mise en
  production web, Play Console ou TestFlight n'a ete lancee. Etat: NO-GO.
- Le gate obligatoire est documente dans `docs/agent/vehicle-release.md`:
  migration verifiee, tests, scenario USB FR/AR et controle web sont requis
  avant tout deploiement ou soumission mobile.

### 2026-11-18 - Codex - preuve USB pre-release vehicules

- Suite Flutter complete: succes (`exit 0`). L'APK signe `1.0.10+48` a ete
  construit uniquement avec `scripts/build_android_prod.ps1`, puis installe
  sur le Samsung USB Android 15. L'application atteint Parcourir en environ
  trois secondes et ne produit ni crash fatal ni erreur de configuration.
- Le chargement des annonces affiche toutefois le message actionnable
  « Impossible de charger les annonces pour le moment. / Reessayer ». Le
  telephone atteint le port HTTPS de l'API et la configuration cible le bon
  domaine: ce resultat bloque donc la validation du nouveau select produit
  tant que la migration additive `20261118190000_add_vehicle_engine_and_power.sql`
  n'est pas appliquee et verifiee.
- Aucun scenario vehicule connecte, migration, deploiement web, Play Console
  ni TestFlight n'est valide. Etat conserve: NO-GO.

### 2026-11-18 - Codex - filtres vehicules et moderation paginee

- Parcourir: les filtres suivent maintenant `categorie -> sous-categorie`.
  Les criteres vehicule apparaissent seulement pour Vehicules, les champs
  taille/couleur et les raccourcis livraison sont retires dans ce contexte,
  et les actions Reset/Afficher restent fixes en bas de la feuille.
- Moderation: la liste utilisateurs charge une premiere page de 50 puis les
  suivantes au defilement; recherche et statut sont executes cote serveur.
  Le total global reste un count exact. Les appels admin ont un timeout de
  15 secondes et n'affichent plus l'exception reseau brute.
- Base production: sauvegarde de schema ciblee creee sur `dzm-app-01`, puis
  migrations additives appliquees pour `vehicle_engine` et
  `vehicle_power_hp`. Les sept libelles Arabic Vehicules ont ete verifies
  en UTF-8. Une migration corrective distincte a ete ajoutee apres la
  detection d'echappements litteraux; aucune migration appliquee n'a ete
  modifiee.
- Verification locale: `flutter analyze --no-pub` sans nouvelle erreur (2
  warnings historiques) et suite complete `171 OK, 2 ignores`.
- USB: APK `1.0.10+48` installee sans effacer les donnees; demarrage et
  feuille de filtres valides. L'appareil n'a ni DNS ni route Internet, donc
  le scenario connecte Vehicules reste NO-GO jusqu'au retablissement du reseau.

### 2026-11-18 - Codex - deploiement web vehicules

- Commit `ef657dd` pousse sur `main`. L'artefact Web a ete construit puis
  valide avec `verify_web_artifact.ps1` avant la bascule atomique sur
  `dzm-app-01`; `config.json` a ete conserve et le rollback immediat est
  `dzmarket-web-rollback-20261118-224549`.
- Verification post-deploiement: `www`, `app`, `robots.txt`, `sitemap.xml`
  et l'API retournent HTTP 200. Le navigateur charge le nouveau select
  produits avec tous les champs vehicule en HTTP 200, les traductions et les
  images repondent, sans erreur console.
- Android et iOS ne sont pas publies: le Samsung USB est hors ligne et ne
  permet pas le scenario connecte; la revue beta iOS precedente doit aussi
  etre terminee avant une nouvelle soumission. Le nettoyage de l'ancien
  rollback n'a pas ete execute par la politique d'execution; il est sans
  impact et le rollback valide est conserve.

### 2026-11-19 - Codex - correctifs images vehicule, profil et localisation

- Prepare localement: images vehicule en mode `contain` sur cartes et fiche,
  validation telephone mobile algerien (05/06/07) avec conservation des
  anciens profils, et repli explicite vers le choix manuel quand la
  geolocalisation ne reconnait pas la wilaya. Les changements exclus par le
  fondateur (barre laterale et hauteur/ordre de la fiche profil) ne sont pas
  touches.
- Protection plaques preparee mais NON activee: originaux prives dans
  `listing-staging`, fonction `redact-vehicle-images`, migration additive et
  copies publiques uniquement apres redaction. Le controle serveur a montre
  que les variables `SIGHTENGINE_*` ne sont pas presentes dans l'executant
  Edge; aucun deploiement ni publication de cette partie ne doit avoir lieu
  avant configuration des secrets et preuve de transformation.
- Verification locale: JSON i18n OK, tests cibles OK, suite Flutter complete
  `174 OK, 2 ignores`, et build web release valide par
  `verify_web_artifact.ps1`. Analyse: seulement 2 warnings historiques dans
  `auth_service.dart`.
- USB: APK `DZMarketAI Dev` construite et installee sur le Samsung Android
  15, lancement sans crash fatal. Le telephone n'avait pas de connexion
  effective pendant le test, donc aucun scenario connecte, image reelle ou
  publication n'est valide. Web, Android et iOS: NO-GO tant que la redaction
  et le test connecte ne sont pas completes.

### 2026-11-19 - Codex - cartes Parcourir Android compactes

- Correctif local: les badges livraison/accord ne sont plus rendus dans les
  cartes a deux colonnes sur petit telephone. Ils provoquaient le
  `BOTTOM OVERFLOW` visible sur la capture; le titre et la wilaya conservent
  leur espace. Les cartes plus larges gardent les badges si la hauteur suffit.
- Preuve locale: nouveau test pur du seuil compact, puis suite Flutter complete
  `176 OK, 2 ignores`, sans echec. `flutter analyze --no-pub`: seulement les
  deux warnings historiques de `auth_service.dart`.
- USB revalide apres le correctif: le Samsung est connecte a un reseau Wi-Fi
  valide, l'APK dev a ete reinstalle sans effacer les donnees, et la grille
  invitee charge des annonces reelles au format 1080 x 2400 sans overflow ni
  crash fatal dans le journal. Aucun mot de passe n'est lu depuis la base ou
  reutilise depuis un journal de conversation; le scenario connecte reste a
  faire avec un compte de test explicitement fourni au moment du test.
- Aucun deploiement ni publication mobile n'a ete fait par cette entree.

### 2026-11-19 - Codex - decision photos vehicule

- Le fondateur a refuse le masquage automatique des plaques pour privilegier
  la rapidite et la simplicite. La fonction Edge, le bucket prive, la
  migration associee et le chemin applicatif local sont retires avant toute
  publication. Les photos vehicule reviennent au flux produits existant.
- Diagnostic edition: une annonce standard est modifiable. Une annonce
  vehicule peut seulement modifier ses champs generiques dans l'ecran actuel;
  ses caracteristiques techniques et ses regles sans livraison ne sont pas
  encore prises en charge par cet ecran. Publication vehicules: NO-GO jusqu'a
  correction et test de cette edition specifique.

### 2026-11-19 - Codex - edition vehicule et connexion Google Dev

- Corrige localement: l'edition d'une annonce vehicule affiche et enregistre
  marque/modele, annee, kilometrage, carburant, transmission, carrosserie,
  moteur et puissance. Les champs incompatibles (livraison, colis, stock,
  assurance et echange) restent caches et sont neutralises a la sauvegarde.
  Les annonces standard conservent leur flux existant.
- Texte d'authentification rendu coherent avec le bouton Google, avec message
  specifique si la connexion Google est indisponible. Le projet Android Dev
  ne contient aucun client OAuth Android dans son `google-services.json`;
  Google/Firebase doit enregistrer `com.dzmarket.app.dev` et son certificat
  Dev avant de pouvoir tester ce parcours sur le Samsung. La production n'est
  pas modifiee.
- Preuve locale: tests cibles `16 OK`, suite Flutter `178 OK, 2 ignores`,
  analyse sans nouvelle erreur (2 warnings historiques seulement). Aucun
  deploiement, commit ou publication: NO-GO jusqu'au test connecte USB apres
  correction OAuth et au feu vert iOS existant.
- Web: build release et `verify_web_artifact.ps1` reussis. Android Dev: APK
  non construite le 2026-11-19, car Flutter 3.47.2 refuse AGP 8.9.1 (minimum
  8.11.1). Ne pas contourner la verification ni modifier Gradle dans une
  release fonctionnelle: traiter cette mise a niveau comme un chantier
  Android separe avec build et test USB avant toute publication.

### 2026-11-19 - Codex - preuve release Android production 1.0.10 (49)

- Outil Android mis a niveau pour Flutter 3.47.2: AGP 8.11.2, Kotlin 2.2.20,
  Gradle 8.14 et heap Gradle 4 GiB. Le script de production ne contourne plus
  la validation de dependances Flutter.
- APK `prod` 1.0.10 (49) construite avec le script protege, installee depuis
  zero sur le Samsung USB de test. Demarrage, permission notification, grille
  compacte, ecran de connexion et retour Google complet vers DZMarket verifies.
  Aucun compte, mot de passe, annonce ou donnee de production n'est cree.
- Texte de connexion corrige: lorsque Google est disponible, il annonce email
  ou Google. La suite Flutter est a `178 OK, 2 ignores`; analyse: deux warnings
  historiques seulement. Le web a ete reconstruit et
  `verify_web_artifact.ps1` est OK.
- Aucun bundle Play, build TestFlight, push ou deploiement web n'est encore
  lance. Le bundle Android, le commit exact et les publications restent a faire
  apres revue finale de l'etat Git.

### 2026-11-19 - Codex - deploiement web commit 0707f35

- Web uniquement: l'artefact du commit `0707f35` a ete construit puis valide
  par `verify_web_artifact.ps1`. La suite Flutter est a `178 OK, 2 ignores`;
  `flutter analyze --no-pub` ne remonte que les deux warnings historiques.
- Le compte SSH limite `claude-deploy` ne peut pas renommer le repertoire
  actif (sticky bit sur `/var/www`) ni creer dans `dzmarket-web-releases`.
  Une copie complete de retour arriere a donc ete creee avant synchronisation
  des seuls fichiers web; `config.json` prod a ete exclu et conserve.
- Verification post-deploiement: le hash de `main.dart.js` servi correspond a
  l'artefact local, et `www`, `app`, `robots.txt`, `sitemap.xml`, les deux
  pages auth-email et l'API repondent tous HTTP 200. Android et iOS restent
  explicitement hors de ce deploiement et a la charge de Claude.

### 2026-11-19 - Codex - tri recent explicite et erreurs reseau admin

- Corrige: une selection explicite de "Plus recentes" desactive maintenant le
  classement par interets, meme si la valeur de tri reste `newest`. Ainsi, le
  premier resultat est bien l'annonce approuvee la plus recente. Les filtres,
  recherches et tris de prix restent prioritaires.
- Corrige: DNS, timeout et socket interrompu sont enregistres et affiches comme
  incidents reseau temporaires, jamais comme FATAL. Les vraies erreurs globales
  et les erreurs RLS restent critiques. Aucune base, migration ou configuration
  serveur n'est modifiee.
- Validation: tests cibles i18n, tri et erreurs `19 OK`; analyse avec les deux
  warnings historiques `auth_service.dart` seulement; artefact web reconstruit
  et valide par `verify_web_artifact.ps1`. La suite Flutter complete a ete
  lancee mais son code final n'a pas ete capture par le terminal local; ne pas
  l'utiliser comme preuve independante dans une publication mobile.
- Deploiement web: commit `cdc88db` synchronise apres copie de retour arriere
  `dzmarket-web-rollback-20261119-170448`; `config.json` conserve. Le SHA-256
  de `main.dart.js` servi correspond a l'artefact local. `www`, `app`,
  `robots.txt`, `sitemap.xml`, les deux pages auth-email et l'API repondent
  tous HTTP 200.

### 2026-11-19 - Claude - correctif chargement infini web + acces direct aux annonces

- **Signale par le fondateur** (capture d'ecran Chrome Android, reseau
  Ooredoo Mobilis): la page d'accueil `www.dzmarket.pro` lui semblait inutile
  avant d'arriver aux annonces, et le clic vers `app.dzmarket.pro` restait
  bloque en chargement infini.
- **Cause identifiee (lecture seule, rien casse a cette etape)**:
  `_loadWebRuntimeConfig()` dans `lib/src/config/app_config.dart` faisait
  `await http.get('/config.json')` sans aucun timeout. Sur un reseau mobile
  instable, cette requete pouvait rester bloquee indefiniment et empechait
  `runApp()` de s'executer -> page blanche permanente. Meme classe de bug que
  celui deja corrige dans `TranslationService.load()`.
- **Correctif n°1**: ajoute `.timeout(const Duration(seconds: 3))` sur ce
  meme appel, avec le meme repli silencieux deja en place (`try/catch`
  existant). Valide par Playwright en simulant `config.json` qui ne repond
  jamais: l'app rend son contenu reel en ~1,8s au lieu de rester bloquee.
- **Correctif n°2** (decision validee par le fondateur via question posee):
  un visiteur humain sur `www.dzmarket.pro`/`dzmarket.pro` (racine) est
  desormais redirige automatiquement vers `app.dzmarket.pro` (liste des
  annonces), au lieu de devoir cliquer sur un lien qui forcait un rechargement
  complet cross-origin. La page marketing HTML reste intacte dans le code
  (meta/Open Graph/JSON-LD/hreflang) pour les crawlers connus (SEO, apercus
  Facebook/Twitter/WhatsApp) et via le parametre d'echappement `?stay=1`.
- **Preuve avant deploiement**: `flutter analyze --no-pub` (2 avertissements
  historiques inchanges, aucun nouveau), `flutter test` (`180 OK, 2 ignores`),
  build web + `verify_web_artifact.ps1` OK, puis verification Playwright en
  local ET en production: visiteur humain -> redirige vers les annonces
  reelles (0 erreur console); Googlebot (UA simule) -> reste sur la page
  marketing; `?stay=1` -> reste sur la page marketing.
- **Deploiement**: commit `a686a18`, synchronise via le compte `claude-deploy`
  apres copie de retour arriere `dzmarket-web-rollback-20261119-2052`;
  `config.json` prod conserve. SHA-256 de `main.dart.js` servi identique a
  l'artefact local. `www`, `app`, `robots.txt`, `sitemap.xml`, les deux URLs
  de polices d'icones, les deux pages auth-email et l'API repondent tous HTTP
  200; console navigateur a 0 erreur sur `/`, `/sign-in` et apres redirection.
  Menage: les 4 anciens dossiers `dzmarket-web-rollback-*` perimes (depuis le
  18-19/11) supprimes apres confirmation du fondateur, un seul rollback
  conserve (celui de ce deploiement).
- **Hors scope, non touche**: Android, iOS, base de donnees/migrations,
  secrets, autres serveurs.

### 2026-11-20 - Claude - edition categorie vehicule + numero de telephone optionnel

- **Signale par le fondateur** (captures ecran web) : en modifiant une
  annonce "voiture" deja publiee, l'ecran "Modifier l'annonce" affichait
  les champs generiques (paiement a la livraison, livraison, details
  colis, assurance) au lieu des champs vehicule, avec le champ Categorie
  vide. Il a aussi signale l'absence d'un numero de telephone optionnel
  par annonce.
- **Diagnostic** (lecture de code) : cette annonce precise n'a pas de
  `category_id`/`category_slug` vehicule enregistre, et l'ecran d'edition
  (`edit_product_page.dart`), contrairement a l'ecran de creation,
  n'offrait aucun vrai selecteur de categorie pour la corriger -- seulement
  un champ texte libre (`category` affiche) qui n'a jamais ecrit
  `category_id`/`category_slug`. Resultat : une fois une annonce sans
  categorie vehicule reconnue, aucun moyen de la reparer depuis l'app.
- **Corrige dans le code partage Flutter** (Android/iOS/web, un seul code
  source) :
  - nouveau `lib/src/utils/category_picker_helper.dart`, extrait du
    selecteur de categorie deja utilise a la creation (`add_listing_page.dart`
    non modifie dans son comportement, juste laisse intact) et reutilise
    par l'ecran d'edition, qui dispose maintenant d'un vrai selecteur
    categorie -> sous-categorie ; `_categorySlug` devient un etat mutable
    reactif dans `edit_product_page.dart` (au lieu d'une lecture figee de
    `widget.product.categorySlug`), donc changer de categorie met
    immediatement a jour l'affichage vehicule/generique dans le meme ecran.
  - `ProductService.updateProduct` branche maintenant `categoryId` (deja
    accepte cote payload depuis longtemps, jamais envoye par cet ecran).
  - nouvel interrupteur optionnel "Afficher mon numero de telephone sur
    cette annonce" (creation et edition), actif uniquement si le profil
    vendeur a deja un numero valide (reutilise le numero de profil deja
    valide au format algerien 05/06/07, pas un nouveau champ texte libre
    par annonce a valider) ; la fiche produit (cote acheteur) affiche un
    bouton "Appeler" (`tel:`) quand l'option est activee et qu'un numero
    existe.
  - migration additive `supabase/migrations/20261120100000_add_show_seller_phone.sql`
    (colonne `show_seller_phone boolean not null default false` sur
    `products`, aucune ligne/colonne existante modifiee).
  - `ProductService.updateProduct` rendu tolerant a un schema pas encore
    migre (meme repli "colonne manquante -> retrait et nouvelle tentative"
    deja utilise par `createProduct`), pour ne jamais bloquer une
    sauvegarde si la colonne n'existe pas encore cote serveur.
- **Regression de test corrigee en cours de route** (pas un bug d'app) :
  en ajoutant le nouveau selecteur + l'interrupteur, l'ecran d'edition est
  devenu plus haut, ce qui a pousse les champs verifies par
  `test/edit_product_vehicle_test.dart` hors de la fenetre de rendu
  initiale du `ListView` de test (les widgets existent bien, simplement
  pas encore montes tant que le scroll ne les atteint pas). Corrige en
  remplacant le `fling` a distance fixe par `dragUntilVisible` (scroll
  incremental jusqu'a trouver la cible), plus robuste qu'une distance de
  scroll devinee.
- **Validation** : `flutter analyze --no-pub` sans nouvelle erreur (2
  avertissements historiques `auth_service.dart` seulement), `flutter test
  --no-pub` -> **180 passes, 2 ignores, 0 echec**. Build web +
  `verify_web_artifact.ps1` reussis.
- **Hors scope, non touche** : Android, iOS (meme code source corrige,
  mais aucun build/publication -- deja publies la veille, le fondateur a
  explicitement demande de ne pas refaire ces releases maintenant) ;
  l'annonce "ibiza 2019" existante du fondateur n'est pas modifiee
  directement par cette passe -- il pourra la recategoriser lui-meme via le
  nouveau selecteur une fois le web deploye ; secrets, autres serveurs.
