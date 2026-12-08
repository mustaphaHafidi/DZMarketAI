# DZMarket - Suivi prochaine version

Mis a jour : 2026-12-08. Cette fiche ne contient que les constats utiles
depuis les dernieres releases. Elle ne remplace ni les logs de production ni
les tests de release.

## Audit vehicules et parite - 2026-12-08

Build 51 publie le 2026-12-08 (commit `82896e8`) :

| Plateforme | Etat verifie le 2026-12-08 |
| --- | --- |
| Web | 1.0.10+51 en ligne (`version.json`) |
| Android (Play) | versionCode 51, piste production, `completed` |
| iOS (App Store) | 1.0.10 (51) `WAITING_FOR_REVIEW`, publication auto apres accord |

Tant qu'Apple n'a pas approuve, l'App Store sert la 1.0.9 (sans vehicules).
Si Apple refuse : lire le motif dans App Store Connect avant tout nouveau build.

Non verifie : parcours sur un telephone Android reel et creation / edition d'une
annonce vehicule avec un compte connecte (aucun appareil ni compte de test).

Code du 2026-12-08 :

- Edition d'un vehicule depuis "Mes annonces" : le formulaire vehicule revient
  (categorie resolue depuis `category_id`) et la livraison reste "retrait".
- Migration `20261208100000` appliquee en production (rollback + test dans
  `supabase/`, 21/21).

Reste a faire (decisions fondateur) :

1. Confidentialite : suite a planifier avec une mise a jour de l'app (detail
   donne au fondateur hors depot, le depot est public).
2. Etat du produit affiche en anglais ("like new", "good", "fair") sur les cartes
   et la fiche : `_conditionValueLabel` dans `listings_page.dart`.
3. Vehicules : remplacer "Acheter maintenant" par un bouton de contact.
4. Prix : afficher "Prix a discuter" pour un prix symbolique ; aide DA/centimes.
5. Contraintes SQL sur prix, annee, kilometrage et numero de contact.

## Audit des erreurs - 2026-12-08 (a faire, rien de corrige)

Lecture seule de `app_errors` (39 lignes depuis le 08/11, surtout reseau).
Pas d'urgence. Devient urgent si le "Null check" revient chez plusieurs
utilisateurs, si des utilisateurs ne peuvent plus se connecter, ou si les 504
se multiplient sur une meme journee.

6. Connexion : "Null check" quand l'ecran est deja ferme. Tester `mounted`
   avant `setState` dans les 3 `catch` de `_signIn()` (`sign_in_page.dart`),
   ajouter un test, et ne pas faire echouer une connexion reussie si la
   lecture du profil echoue passagerement (`auth_service.dart`, `signIn`).
7. `profiles` n'a ni `lang` ni `preferences` : langue et preferences ne sont
   pas gardees cote serveur, et la creation d'un profil par l'app envoie ces
   champs. Quelques comptes sont sans profil. Migration soumise a l'accord du
   fondateur ; colonnes nullables sans defaut, car les versions installees
   appliquent deja `lang` des qu'il existe.
8. Suivi des colis : le statut n'est jamais mis a jour. `job-runner` lit et
   ecrit des colonnes absentes de `shipments` (`events`, `carrier`, `option`,
   `delivery_mode`).
9. Erreurs 504 sur des requetes profil (7, 2 utilisateurs) : origine non
   prouvee, a confirmer avant tout correctif.
10. `job-runner` : environ 2 700 appels `post_order_event` par heure sans
    effet, et une requete `events` en 400 chaque minute (repli correct).
11. Websocket temps reel : reponses 400, cause non examinee.
12. Suivi des erreurs : enregistrer la version de l'app dans `app_errors` et
    afficher l'heure locale dans l'ecran admin (aujourd'hui UTC).

## Numero de contact par annonce vehicule - 2026-11-22

- Le precedent interrupteur reutilisait `profiles.phone`, ce qui ne permettait
  pas au vendeur de choisir un numero different pour son vehicule. Il est
  remplace dans le code partage par `products.contact_phone`, nullable et
  propre a l'annonce; les annonces et profils existants ne sont pas modifies.
- Le champ ne parait que pour les vehicules, reste facultatif, accepte
  `05`/`06`/`07` ou `+213`, se normalise en E.164, puis s'affiche avec les
  actions Chat et Appeler. Un vendeur peut le modifier ou l'effacer.
- Migration additive : `20261122120000_add_vehicle_contact_phone.sql`.
  Le web peut etre deploye apres verification de la colonne. Android/iOS
  restent sur la version precedente jusqu'a la prochaine publication mobile.

## Edition categorie vehicule + numero de telephone optionnel - 2026-11-20

Code partage Flutter (Android/iOS/web) corrige/etendu, **deploiement web
seul** cette passe (Android/iOS deja publies la veille, non refaits sur
demande explicite du fondateur).

- Bug corrige : l'ecran "Modifier l'annonce" n'offrait aucun vrai selecteur
  de categorie (slug) -- seulement un texte libre decoratif qui n'ecrivait
  jamais `category_id`/`category_slug`. Une annonce existante sans
  categorie vehicule reconnue restait donc bloquee sur l'affichage
  generique (COD/colis/assurance) sans aucun moyen de la corriger. Corrige
  via un nouveau `lib/src/utils/category_picker_helper.dart` (extrait du
  selecteur deja utilise a la creation) reutilise par l'ecran d'edition ;
  `category_id` est maintenant bien envoye par `ProductService.updateProduct`.
- Nouvelle fonctionnalite : interrupteur optionnel "Afficher mon numero de
  telephone sur cette annonce" (creation + edition), qui reutilise le
  numero de profil vendeur deja valide (format DZ 05/06/07) au lieu d'un
  nouveau champ texte libre par annonce. Bouton "Appeler" sur la fiche
  produit cote acheteur quand active.
- Migration additive `20261120100000_add_show_seller_phone.sql` (colonne
  `show_seller_phone boolean not null default false` sur `products`) --
  statut en prod : **[a completer apres application]**.
- Tests : `flutter analyze` propre (2 avertissements historiques
  seulement), `flutter test` -> **180 passes, 2 ignores, 0 echec**. Deux
  tests (`edit_product_vehicle_test.dart`) adaptes pour scroller
  explicitement jusqu'aux champs verifies (`dragUntilVisible`) -- la page
  est devenue plus haute (nouveau selecteur + interrupteur), pas un bug
  d'affichage.
- Hors scope : Android/iOS non reconstruits/non publies cette passe (meme
  code source corrige) ; l'annonce "ibiza 2019" du fondateur n'est pas
  modifiee directement -- a recategoriser par lui-meme via le nouveau
  selecteur une fois le web deploye.

## Deploiement web - correctif chargement infini + acces direct - 2026-11-19

Web uniquement (commit `a686a18`), mobile non touche.

- `_loadWebRuntimeConfig()` (`lib/src/config/app_config.dart`) manquait de
  timeout sur `http.get('/config.json')` au demarrage web -> page blanche
  permanente possible sur reseau mobile instable (signale par le fondateur
  sur Ooredoo Mobilis). Corrige avec `.timeout(const Duration(seconds: 3))`,
  meme pattern que `TranslationService.load()`.
- `www.dzmarket.pro`/`dzmarket.pro` (racine) redirige desormais
  automatiquement un visiteur humain vers `app.dzmarket.pro`, au lieu d'un
  lien a cliquer qui forcait un rechargement cross-origin complet. Page
  marketing HTML inchangee pour les crawlers connus et via `?stay=1`
  (decision validee par le fondateur).
- Deploye et verifie (hash `main.dart.js`, 9 URLs 200, console 0 erreur en
  local et en prod, redirection/bot/`?stay=1` confirmes par Playwright).
  Voir `JOURNAL-IA.md` (entree du 19 novembre) pour le detail complet.

## Release mobile 1.0.10+49 - 2026-11-19

Tentative de publication mobile uniquement (Android + iOS), web non touche.

- **Repo** : `origin/main` propre, HEAD `6efd7e2`. `pubspec.yaml` et
  `codemagic.yaml` deja alignes sur `1.0.10+49`, aucun bump necessaire.
- **Qualite** : `flutter analyze --no-pub` -> 2 avertissements benins
  preexistants (`auth_service.dart`, `unawaited_return_in_try_block`), aucune
  nouvelle erreur. `flutter test --no-pub --reporter expanded` -> **180
  passes, 0 echec** (2 skip).
- **Build Android prod** : APK puis AAB generes via
  `.\scripts\build_android_prod.ps1` (flavor `prod`, signature release reelle
  via `android/key.properties`), version confirmee `1.0.10+49`.
- **Scenarios USB (Samsung `R5CNC13Y7WN`, APK prod fraichement installe)** :
  demarrage (splash + prompt notification natif, aucun crash) ; connexion
  Google reussie (compte reel du fondateur, deja existant, aucun nouveau
  compte cree) ; profil + bascule Mode vendeur ; parcours/annonces (grille
  sans overflow) ; categorie Vehicules confirmee live en prod avec ses 6
  sous-categories (Voitures, Motos & Scooters, Utilitaires, Camions, Engins,
  Bateaux) ; creation complete d'une annonce Voitures avec tous les champs
  vehicule (marque/modele/annee/kilometrage/carburant/boite/carrosserie),
  livraison forcee sur "a convenir" comme prevu ; modification de l'annonce
  (prix) sauvegardee avec succes ("Annonce mise a jour"). Chat non teste
  (necessite un second compte reel pour un echange de messages, pas
  disponible dans cette session) ; admin non teste (le compte utilise n'a pas
  de role admin, aucune entree admin visible dans son profil).
- **Nettoyage test** : l'annonce de test (`TEST QA Release 1.0.10 49 a
  supprimer`) a ete **archivee** (retiree de toute recherche/liste publique)
  via le menu vendeur. Aucun bouton de suppression definitive n'existe cote
  app pour une annonce (seulement Ouvrir/Modifier/Archiver-Restaurer) ; une
  suppression definitive demanderait une requete SQL directe sur
  `dzm-app-01`, explicitement hors perimetre de cette tache (web/Supabase/
  serveurs) et bloquee par le classificateur de securite de l'agent.
- **Constat UI note (pas corrige, hors perimetre de cette passe)** : l'ecran
  "Modifier l'annonce" existant n'affiche aucun champ specifique vehicule
  (modele/annee/kilometrage/carburant/boite/carrosserie) et le champ
  Categorie y apparait vide — deja documente comme limitation connue
  (`updateProduct` non etendu pour les vehicules lors de l'ajout de la
  categorie). Le prix a bien ete modifiable et sauvegarde.
- **Publication Android (Play Console)** : premier essai d'upload bloque par
  le classificateur de securite de l'agent (action jugee destructive en
  prod). Apres autorisation explicite et repetee du fondateur, second essai
  via `tools/upload_play_bundle.py --track production --status completed`
  **execute avec succes** : reponse API Android Publisher confirmee
  `Uploaded versionCode 49 to production as completed.` (exit code 0).
  **versionCode 49 (1.0.10+49) publie sur la track production.** Verification
  visuelle Play Console non faite depuis cette session (pas d'acces
  navigateur authentifie) — statut de deploiement (pourcentage de
  rollout/review Google) a confirmer cote fondateur.
- **Publication iOS (Codemagic)** : jeton fourni par le fondateur (stocke en
  variable utilisateur Windows, jamais affiche/commite). Workflow
  `ios-testflight` ("DZMarket iOS TestFlight") declenche via l'API sur
  `main` (build Codemagic `6aff3106a662b69e384ea3c4`, commit `9bd2d46`).
  Build IPA reussi (signature via l'integration `app_store_connect`
  existante, aucun certificat/profil/secret modifie) mais **etape
  "Publishing" en echec** : "Failed to publish dzmarket.ipa to App Store
  Connect." **Cause identifiee** : un build iOS anterieur du meme jour
  (Codemagic `6afefe1ebcb86bdf9f72d1a1`, commit `0707f35`, publie avec
  succes sur App Store Connect a 14:00 UTC) avait deja utilise le build
  number `49` pour la version `1.0.10` — Apple refuse la reutilisation
  d'un build number deja enregistre pour la meme version. **Consequence
  importante** : ce build iOS deja present sur TestFlight (0707f35) ne
  contient PAS le correctif `cdc88db` ("tri explicite + classification
  erreurs reseau admin", merge le 19/11 a 17:03, donc apres ce build iOS)
  alors que l'Android deja publie sur Play (versionCode 49) le contient
  bien — **les deux stores ne sont plus sur le meme contenu source sous le
  meme numero de version/build**. Pour publier le code actuel de `main` sur
  iOS, le build number iOS doit etre incremente — fait avec l'accord
  explicite du fondateur (`92ed48b`, `codemagic.yaml` `APP_BUILD_NUMBER`
  `49` -> `50`, Android reste a `49` deja publie).
- **Retry iOS build 50** : workflow `ios-testflight` redeclenche sur
  `main` (commit `92ed48b`, build Codemagic `6aff38fc13f5ba3222d1a627`).
  Tous les steps verts, y compris "Publishing" cette fois. Tache
  "App Store Connect distribution" **`finished` sans erreur** a
  18:13:04 UTC (verifie via polling API, pas suppose). **iOS 1.0.10 (50)
  est maintenant sur TestFlight avec le code actuel de `main`**, y compris
  le correctif `cdc88db`.
- **Statut final** : Android publie (versionCode 49, track production) ;
  iOS publie (build 50, TestFlight, App Store Connect distribution
  confirmee). Les deux stores portent maintenant le meme contenu source
  (`main` a `92ed48b`), sous des numeros de build differents par
  plateforme (Android 49 / iOS 50) — divergence intentionnelle et
  documentee, pas une erreur.

## A corriger - Android

### Tri explicite et erreurs reseau admin (corrige 2026-11-19)

- **Tri** : choisir explicitement "Plus recentes" gardait la valeur interne
  `newest`, identique au defaut. Le classement discret par interets pouvait
  donc rester actif et ne pas montrer l'ordre chronologique attendu.
  L'intention explicite est maintenant conservee et desactive ce classement.
- **Erreurs reseau** : les echecs DNS, timeout et socket interrompu vers
  `api.dzmarket.pro` sont des incidents de connectivite transitoire. Ils sont
  affiches comme tels dans l'admin, sans libelle FATAL; les vraies erreurs
  non reseau restent critiques. Aucune migration ni modification serveur.

### Erreur technique brute affichee dans l'admin Moderation (corrige 2026-11-18)

- **Preuve** : capture du 18/11, onglet "Utilisateurs" de l'admin
  Moderation remplace tout l'ecran par le texte brut de l'exception
  (`ClientException`/`SocketException`, URL interne visible) des qu'un
  appel reseau echoue (ex. coupure transitoire sur `admin-moderation`).
- **Cause confirmee** : `moderation_admin_page.dart`, `_load()` stockait
  `e.toString()` tel quel dans `_error`, affiche directement par
  `_buildBody()`.
- **Correctif** : message generique "Connexion instable. Réessayez."
  (nouvelle cle `admin.moderation.load_error_friendly`, FR/AR) + bouton
  Réessayer qui relance `_load()`. Le detail technique complet reste
  disponible pour l'admin dans l'ecran dedie "Erreurs de l'app"
  (`app_errors_page.dart`, inchange, c'est deja le bon endroit pour ca).

### Blocage ecran de demarrage si le reseau ne repond pas (corrige 2026-11-18)

- **Preuve** : fondateur bloque ~10h sur l'ecran de demarrage un matin.
- **Cause confirmee** : `main.dart` attendait `TranslationService.load()`
  avant `runApp()`, et la requete Supabase dans `translation_service.dart`
  n'avait aucun timeout -- une requete qui restait en suspens (DNS qui
  stall, portail captif) bloquait l'app indefiniment.
- **Correctif** : `.timeout(const Duration(seconds: 3))` ajoute autour de
  la requete Supabase dans `TranslationService.load()`. En cas de lenteur
  reseau, l'app demarre avec les textes embarques (`assets/i18n/*.json`,
  deja charges en premier) au lieu d'attendre.
- **Etat** : corrige, `flutter analyze` + `flutter test` verts (154 passes,
  2 skip, 0 echec).

### Selection d'images declenchee deux fois

- **Preuve** : 2026-11-04 18:24 UTC, un seul utilisateur Android. Erreur
  `PlatformException(already_active, File picker is already active)`.
- **Cause confirmee** : l'ajout d'annonce appelle `FilePicker.platform.pickFiles`
  sans verrou de re-entrance dans
  `lib/src/features/listings/add_listing_page.dart`.
- **Impact** : le second appui sur Ajouter des images echoue. Aucune donnee,
  annonce ou fichier n'est corrompu.
- **Etat** : correctif implemente et valide sur Samsung USB. Il est inclus dans
  l'artefact Android `1.0.10+48`, prepare pour publication.
- **Limite volontaire** : ne pas etendre a l'avatar ou a la modification
  d'annonce sans occurrence confirmee dans ces ecrans.

### Direction du texte melangee FR/AR dans les descriptions d'annonce -- corrige 2026-11-18

- **Demande du fondateur** : conserver le texte tel que tape par le vendeur
  (aucun reformatage automatique, les sauts de ligne qu'il tape sont deja
  preserves depuis le debut du projet via `allowNewlines: true`), mais
  respecter le sens d'ecriture quand une description melange arabe et
  francais -- ne pas melanger visuellement les deux.
- **Cause** : les `Text()` affichant la description sur la fiche produit
  (`product_detail_page.dart`, 3 emplacements actifs) n'avaient pas de
  `textDirection` explicite -- ils heritaient de la direction ambiante de
  l'app (basee sur la langue de l'interface), pas du contenu reel de la
  description. Une description surtout en francais s'affichait en RTL si
  l'app etait en arabe (et inversement), faussant l'alignement et l'ordre
  de la ponctuation/chiffres.
- **Correctif** : nouvelle fonction pure `detectTextDirection()`
  (`lib/src/utils/bidi_text_direction.dart`), regle standard "premier
  caractere fort" (meme heuristique que `dir="auto"` en HTML -- chiffres/
  espaces/ponctuation ignores). Appliquee aux 3 `Text()` actifs de la
  description sur la fiche produit. Aucun changement de logique de saisie,
  aucun reformatage, aucun changement d'IHM visible hors direction du
  texte. Filtres "Parcourir" deja adaptes a la categorie Vehicules
  (verifie : `listings_page.dart` + `product_service.dart` appliquent deja
  annee min/max, kilometrage max, carburant, boite).
- **Tests** : 7 tests unitaires purs ajoutes
  (`test/bidi_text_direction_test.dart`). `flutter analyze` + `flutter
  test` verts (168 passes, 2 skip, 0 echec).

## A realiser - prochaines versions (chat a ameliorer)

### Horodatage des messages sans date (chat) -- corrige 2026-11-18

- **Constat (2026-11-13)** : `chat_room_page.dart` formatait l'heure d'un
  message avec `DateFormat.Hm()` (ligne ~1133), qui n'affichait jamais la
  date. Un vieux message ressemblait visuellement a un message du jour meme.
- **Correctif** : nouvelle methode `_formatMessageTimestamp()` qui affiche
  `dd/MM HH:mm` pour tout message qui ne date pas du jour courant, et
  l'heure seule sinon (comportement inchange pour le jour meme). Un seul
  widget de formatage touche, aucun changement de modele de donnees.
- **Decision du fondateur (2026-11-18)** : inclus dans cette passe malgre
  le report initial du 13/11, a sa demande explicite.

## A surveiller - pas de correctif ni de release urgente

### Lien TikTok retire du menu d'aide

- **Decision du 13 novembre** : TikTok est retire du bouton d'aide sur Web,
  Android et iOS. Sur le Samsung de test, l'association des liens ne cible pas
  fiablement l'application TikTok; conserver ce lien donnerait une sortie
  incoherente de DZMarket.
- **Retour possible** : uniquement avec un `profile_deep_link` officiel du
  compte `@dzmarketpro`, valide sur Android et iOS avant publication.

- **Reseau mobile Android** : deux erreurs entre le 29 octobre et le 4 novembre
  correspondent a une connexion interrompue vers l'API et a une horloge de
  telephone en avance (`JWT issued at future`). Elles ne sont pas reproduites
  cote serveur.
- **Infrastructure** : au controle du 5 novembre, `www`, `app` et `api`
  repondaient HTTP 200; Caddy, Auth, Edge Functions et PostgreSQL etaient sains,
  sans 5xx observe. Les lignes Caddy `client disconnected` ne sont pas une panne
  applicative sans hausse de 5xx ou erreur utilisateur correlee.

## A planifier - acquisition et decouverte

### Partage d'annonce

- Les vendeurs partagent deja leurs annonces vers WhatsApp et Facebook. Avant
  toute evolution, verifier que chaque partage utilise une URL publique,
  canonique et durable de l'annonce, puis que son apercu (titre, image, prix et
  localisation si publique) est correct sur WhatsApp et Facebook.
- Ne pas ajouter de tracking intrusif ni modifier les donnees produit. Mesurer
  plus tard les ouvertures et conversions seulement si un besoin produit est
  confirme et avec une telemetrie anonymisee.

### Google Search Console

- Creer/verifier la propriete de domaine `dzmarket.pro`, soumettre le sitemap
  public apres verification qu'il repond bien publiquement, puis relever chaque
  mois les requetes en arabe et francais, impressions, clics, pages indexees,
  appareils et pays.
- Utiliser ces donnees avant de changer contenu ou SEO. Ne pas promettre une
  position Google; les priorites doivent venir des requetes et pages reelles.

### Reponse vendeur et confiance acheteur

- **Point de depart confirme le 12 novembre** : sur 125 conversations lancees
  par un acheteur, 65 n'ont pas eu de reponse vendeur. Le probleme est concentre
  chez un petit groupe de vendeurs; commencer par un accompagnement manuel,
  sans divulguer leurs coordonnees dans les rapports.
- **1. Accompagnement manuel** : contacter prioritairement les vendeurs ayant
  plusieurs conversations sans reponse, avec un script court et une explication
  du parcours acheteur. Aucun message ou appel automatique sans validation
  metier et consentement applicable.
- **2. Rappel produit** : concevoir une notification ou un rappel in-app apres
  une premiere question acheteur sans reponse. Le rendre idempotent, limite en
  frequence et desactivable; mesurer le taux de reponse avant/apres.
- **3. Badge de reactivite** : afficher "repond rapidement" uniquement sur une
  fenetre glissante de 30 jours, avec un volume minimum de conversations et un
  calcul serveur. Ne pas utiliser un badge manuel ni des donnees historiques
  insuffisantes.
- **4. Visibilite des annonces** : ne pas retirer ni masquer automatiquement
  une annonce. Commencer par un signal d'inactivite et un essai reversible de
  moindre mise en avant, apres mesure et revue manuelle des faux positifs.

## A concevoir - supervision admin complete

L'ecran admin actuel ne couvre que les erreurs Flutter remontees dans
`app_errors`. Une evolution doit donner une vue claire, agregée et protegee de
l'etat de la plateforme, sans exposer de donnees personnelles ni de secrets.

- **Experience utilisateur** : erreurs de parcours, blocages, lenteurs, ecrans
  inaccessibles, erreurs par plateforme/version et regressions apres release.
- **Application et services** : API, Auth, Edge Functions, notifications,
  stockage, chat, commandes et integrations transporteurs.
- **Donnees** : anomalies de coherence, echecs de jobs et migrations, sans
  permettre de modifier ou supprimer des donnees depuis un tableau d'erreurs.
- **Securite** : synthese d'evenements suspects et echec d'autorisation, sans
  afficher tokens, mots de passe, contenus prives ou traces sensibles.
- **Qualite release** : resultat des tests, version deployee, Crashlytics et
  alertes de regression, avec liens vers les preuves techniques reservees aux
  administrateurs autorises.

Commencer par une synthese de sante et des compteurs anonymises; ajouter les
sources une a une, avec tests RLS, pagination et retenue limitee des journaux.

## Garde-fou web a conserver

- Une ancienne livraison web avait omis les polices Material/Cupertino et le
  favicon, ce qui affichait des symboles de remplacement. Le correctif et le
  controle d'artefact sont deja livres dans `scripts/verify_web_artifact.ps1`.
- Avant chaque deploiement web, executer ce controle et verifier dans le navigateur
  que les deux fichiers de police, `favicon.png` et les deux templates
  `auth-email/*.html` repondent HTTP 200. Ce point est deja corrige : ne pas
  creer un nouveau correctif tant que le controle passe.
- `flutter build web` doit toujours utiliser `--no-tree-shake-icons`
  (voir `README.md`) ; sans ce flag les polices d'icones repartent en
  quasi-zero octet.
- Apres `unzip` d'une archive creee par `Compress-Archive` (Windows) sur
  le serveur Linux, verifier qu'aucun repertoire n'a perdu son bit
  d'execution (`find <web-root> -type d -not -perm -u+x,g+x,o+x`) --
  deja rencontre une fois le 5 novembre (403 sur un fichier dont le
  dossier parent etait passe en 644), corrige par `chmod 755` recursif.

## Correctif deploye le 5 novembre (deja en prod, ne pas refaire)

- `auth-email/confirmation.html` et `auth-email/recovery.html`
  repondaient 404 en prod (regression anterieure a cette session, requis
  par `GOTRUE_MAILER_TEMPLATES_CONFIRMATION`/`RECOVERY`) -- corrige par un
  rebuild complet + bascule atomique, verifie 200 publiquement. Voir
  `JOURNAL-IA.md` (entree du 5 novembre) pour le detail.

## Deploiement web du 18 novembre (deja en prod)

- Acces SSH prod debloque le 18/11 : utilisateur dedie `claude-deploy` sur
  `dzm-app-01` uniquement (pas de sudo, pas de mot de passe, cree via la
  cle root le temps de corriger la cause -- le compte n'avait en realite
  jamais ete cree par le script precedent malgre la confirmation "execute
  sans erreur"). ACL `setfacl` + sticky bit ajoutes sur `/var/www` pour que
  ce compte puisse gerer ses propres repertoires de deploiement sans
  toucher aux autres entrees root de `/var/www` (ex. `dzmarket-web.old`).
- Build web (`flutter build web --release --no-tree-shake-icons
  --dart-define-from-file=test/test_env.json`) depuis le commit `8790adc`,
  verifie par `verify_web_artifact.ps1`, bascule atomique avec un seul
  rollback conserve (`dzmarket-web-rollback-20261118-145943`),
  `config.json` prod preserve. Les 5 controles d'URL + `api.dzmarket.pro`
  + console navigateur (0 erreur/avertissement) sont verts.
- **Contenu livre** : correctif direction de texte FR/AR sur la fiche
  produit, horodatage chat, message d'erreur admin Moderation, timeout
  demarrage traductions, et le code client de la categorie "Vehicules"
  (picker, champs specifiques, filtres).

## Description annonce sans saut de ligne -- 2 causes trouvees et corrigees, 1 bug restant -- 18 novembre

- **Cause n°1 (corrigee)** : `InputSanitizer.sanitizeText()` supprimait tous
  les caracteres de controle, y compris `\n`/`\r`, AVANT de consulter le
  parametre `allowNewlines` -- ce parametre n'avait donc jamais eu d'effet
  depuis l'origine du projet. Corrige (voir commit `ecf71bd`), 5 tests
  ajoutes.
- **Cause n°2 (corrigee)** : les `TextField` Description (creation ET
  modification d'annonce) n'avaient pas `keyboardType:
  TextInputType.multiline`. Sans ca, la touche Entree n'insere RIEN du
  tout (ni saut de ligne, ni espace) malgre `maxLines > 1`. Corrige (voir
  commit `4d2b58f`) -- verifie directement au niveau DOM/Flutter : taper
  "A[Entree]B" produit maintenant bien `"A\nB"` dans le modele Flutter.
- **Bug restant, NON corrige, a investiguer separement** : en re-testant
  via l'ecran "Modifier l'annonce" (`edit_product_page.dart`) sur
  l'annonce Fiat Doblo deja publiee, le champ texte affiche bien le
  contenu corrige avec de vrais `\n` juste avant l'enregistrement (verifie
  par lecture directe de la valeur DOM), **mais la requete PATCH reseau
  envoyee au clic sur "Enregistrer" contient encore l'ancien texte sans
  saut de ligne** (verifie par interception directe de la requete HTTP).
  Autrement dit : le modele Flutter est correct, mais quelque chose dans
  le flux de sauvegarde de `_save()` envoie une valeur perimee pour
  `description` au lieu de relire `_descCtrl.text` au moment de l'envoi.
  Cause exacte non trouvee malgre plusieurs heures de tests reproductibles
  (plusieurs sessions navigateur fraiches, verification DOM/reseau a
  chaque etape). A deboguer en re-abordant `edit_product_page.dart`
  `_save()` avec des outils de debug Dart reels (breakpoints / print) plutot
  que par test navigateur externe. **Impact** : une NOUVELLE annonce creee
  depuis zero (via `add_listing_page.dart`) devrait beneficier des deux
  correctifs ci-dessus des la creation ; seule la MODIFICATION d'une
  annonce existante via l'ecran "Modifier" semble toucher ce bug restant
  -- a confirmer. La description de l'annonce Fiat Doblo (id 257) reste
  donc cassee en prod tant que ce point n'est pas resolu ou re-sauvegardee
  manuellement par le fondateur lui-meme (session humaine normale, pas de
  test automatise) une fois ce bug corrige.
- **Meme pattern `keyboardType` manquant repere ailleurs** (hors
  perimetre de cette passe) : bio profil (`profile_page.dart` `_bioCtrl`),
  details signalement (`product_detail_page.dart`), motif litige
  (`profile_page.dart` `reasonCtrl`), details avis public
  (`public_profile_page.dart`), commentaire avis commande
  (`orders_page.dart`), note moderation admin
  (`moderation_admin_page.dart`), message chat (`chat_room_page.dart`,
  `_controller` -- la aussi Entree n'insere rien, meme si le comportement
  voulu pour le chat -- Entree = envoyer vs Entree = nouvelle ligne -- est
  a trancher avec le fondateur avant de toucher ce fichier precis).

### Deploiement web du commit 6612486 -- confirme en prod -- 18 novembre (soir)

- Build (`flutter build web --release --no-tree-shake-icons
  --dart-define-from-file=test/test_env.json`) + `verify_web_artifact.ps1`
  + bascule atomique via `claude-deploy`, un seul rollback conserve
  (`dzmarket-web-rollback-20261118-170834`). Hash `main.dart.js` servi en
  prod identique au build local (`2b9099bafbed08ff934e20113a6d8dc9`) --
  confirme que le code livre est exactement celui des 2 correctifs
  ci-dessus, pas une version intermediaire.
- **Piege d'extraction rencontre et corrige** : `unzip` d'une archive
  `Compress-Archive` (Windows) laisse certains repertoires imbriques
  (ceux qui contiennent eux-memes des sous-repertoires, ex.
  `assets/packages/cupertino_icons`, `assets/marketing/web-tutorial`)
  sans bit d'execution (`drw-rw-r--`). `find <dir> -type d -exec chmod 755
  {} +` (execution groupee avec `+`) ne corrige PAS ce cas : find doit
  d'abord entrer dans le repertoire pour continuer sa recherche, ce qui
  echoue avant que le chmod groupe ne s'applique. Correctif qui marche :
  `find <dir> -type d -exec chmod 755 {} \;` (execution immediate par
  fichier, PAS groupee) -- chaque repertoire est corrige en pre-ordre,
  avant que find tente d'y entrer. A reutiliser pour tout futur deploiement
  web tant que `Compress-Archive` est l'outil de zip cote Windows.
- **Test fonctionnel reel en prod (Playwright)** : formulaire "Nouvelle
  annonce" > categorie Voitures > etape Details > champ Description,
  saisie `LigneA[Entree]LigneB` -> valeur lue dans le DOM =
  `"LigneA\nLigneB"` (vrai saut de ligne). **Confirme : une NOUVELLE
  annonce preserve maintenant les sauts de ligne de bout en bout.** Catalogue
  Vehicules (6 sous-categories) confirme visible et selectionnable dans ce
  meme test. 30 erreurs console `net::ERR_NAME_NOT_RESOLVED`/WebSocket
  observees pendant le test -- meme famille de blip reseau local/WARP deja
  identifiee plus haut dans cette session (confirme transitoire : `curl`
  vers les memes domaines repond 200 en parallele), pas une regression.
  Formulaire abandonne sans publier, aucune annonce creee par ce test.
- **Confirme en passant, inchange** : les champs specifiques vehicule
  (modele/annee/km/carburant/boite/carrosserie) restent absents a l'etape
  Details meme apres ce deploiement -- bug toujours ouvert, voir section
  dediee plus haut.
- **Reste a faire** : le bug #1 ci-dessus (ecran "Modifier l'annonce" qui
  envoie une description perimee) n'est pas corrige par ce deploiement --
  seul le flux de CREATION a ete verifie. L'annonce Fiat Doblo (id 257)
  reste cassee en prod jusqu'a correction de ce bug ou re-saisie manuelle
  par le fondateur.

## Livraison "a convenir" obligatoire pour les vehicules -- confirmation (pas un bug)

- Verifie dans le code : `_isForcedArrangedDelivery()`
  (`add_listing_page.dart`) retourne vrai pour toute annonce vehicule
  (`VehicleSpecs.isVehicleCategory(_categorySlug)`), ce qui force
  `_effectiveDeliveryOptions()` a ne renvoyer que `['pickup']` -- aucune
  option de livraison par transporteur pour les vehicules. C'est le
  comportement voulu, deja decide dans le plan Vehicules (section 2.2 :
  "forcer la livraison en retrait en main propre pour les annonces
  vehicule"), pas un oubli. Confirme aussi cote base : la fonction trigger
  `enforce_pickup_for_large_products()` applique une regle similaire
  (volume/mots-cles) independamment de la categorie, donc une annonce
  peut aussi se retrouver en pickup-only pour cette seconde raison, sans
  rapport avec la categorie vehicule.

## Champs specifiques vehicule absents a l'etape Details -- toujours non resolu

- Deja note plus haut (migration Vehicules du 18/11) : les champs
  Modele/Annee/Kilometrage/Carburant/Boite/Carrosserie ne s'affichent pas
  a l'etape "Details" du formulaire de creation, malgre
  `_isVehicleListing` qui devrait correctement valoir `true`
  (`VehicleSpecs.isVehicleCategory(_categorySlug)`, verifie correct par
  lecture de code). Le forcage de livraison (voir section ci-dessus)
  fonctionne correctement pour la meme categorie au meme moment du
  formulaire, ce qui ecarte une simple erreur de `_categorySlug` jamais
  renseigne. Cause exacte non trouvee par lecture de code seule -- a
  reprendre avec des outils de debug Dart reels plutot qu'une nouvelle
  tentative de lecture statique.

## Bug trouve en testant la migration Vehicules en prod -- 18 novembre

- **Constat** : premiere annonce reelle creee en prod (Fiat Doblo, compte
  du fondateur, categorie Voitures) pour valider la migration de bout en
  bout. La categorie se selectionne bien (Vehicules > Voitures), et le
  forcage de la livraison en "a convenir" fonctionne (confirme visible a
  l'etape 6, switch transporteur desactive). **Mais l'etape 3 "Details" ne
  montre pas les champs specifiques vehicule** (Modele, Annee,
  Kilometrage, Carburant, Boite, Carrosserie) attendus par
  `add_listing_page.dart` (`if (_isVehicleListing) ...`, lignes ~2127+).
  Reproduit 2 fois de suite (formulaire recharge a neuf, cache
  `flutter.cache.categories.v5` vide a chaque fois) : toujours absent.
  `VehicleSpecs.isVehicleCategory()` est un simple test de prefixe
  (`startsWith('vehicles-')`), independant du cache -- donc pas une cause
  de cache. A investiguer : `_isVehicleListing` ne se met peut-etre pas a
  jour au bon moment apres la selection de categorie (setState manquant,
  ou la section vehicule lue depuis une valeur capturee avant la
  selection). Pas bloquant pour publier (les champs sont optionnels), mais
  la fonctionnalite vehicule n'offre pas encore ses champs dedies en
  prod.
- Annonce publiee malgre tout avec succes (titre/description/prix/
  localisation seuls) -- preuve que l'ensemble categorie+migration+
  publication fonctionne de bout en bout, seul ce sous-ensemble de champs
  reste a corriger.

## Migration categorie "Vehicules" appliquee en prod -- 18 novembre

- Migration `20261118120000_add_vehicle_category_and_fields.sql` appliquee
  le 18/11 directement sur `supabase-db` (conteneur sur `dzm-app-01`, pas
  un serveur `dzm-db-01` separe comme documente ailleurs -- verifie via
  `docker ps` : la stack Supabase self-hosted tourne entierement sur
  `dzm-app-01`) via `docker exec -i supabase-db psql ... --single-transaction
  -v ON_ERROR_STOP=1`, apres sauvegarde de `public.categories` (donnees) et
  du schema de `public.products` dans `/root/backups/` sur le serveur.
  Verifie : 7 lignes `categories` (`vehicles` + 6 enfants, `parent_id`
  correct) et 6 colonnes `vehicle_*` sur `products` (`vehicle_model`,
  `vehicle_year`, `vehicle_mileage_km`, `vehicle_fuel`,
  `vehicle_transmission`, `vehicle_body_type`). La categorie "Vehicules"
  est donc maintenant active en prod -- plus "inerte" comme note plus haut.
- Accord explicite du fondateur pour cette migration (choix via question
  structuree, 2026-11-18) avant toute execution, conformement a la regle du
  projet sur les migrations de production.

## Nouvelle categorie "Vehicules" (code livre 2026-11-18, migration appliquee le meme jour -- voir section ci-dessus)

- **Perimetre** : categorie racine `vehicles` + 6 sous-categories
  (Voitures, Motos & Scooters, Utilitaires, Camions, Engins, Bateaux --
  decision revisee le 18/11, voir plus bas). Champs specifiques a la
  creation d'annonce (modele, annee,
  kilometrage, carburant, boite, carrosserie) -- marque/annee/kilometrage
  recommandes, rien de bloquant pour le vendeur presse. Pas de
  plaque/VIN/papiers (volontairement exclu). Livraison forcee en retrait en
  main propre pour ces annonces (pas de COD/transporteur).
- **Fichiers touches** : migration
  `supabase/migrations/20261118120000_add_vehicle_category_and_fields.sql`
  (colonnes nullables sur `products` + lignes `categories`),
  `lib/src/utils/vehicle_specs.dart` (nouveau, codes/labels partages),
  `add_listing_page.dart` (creation), `listings_page.dart` (filtres),
  `product_detail_page.dart` (fiche produit), `product.dart` +
  `product_service.dart` (modele/requetes). Traductions FR/AR ajoutees
  dans `assets/i18n/{fr,ar}.json`.
- **Hors perimetre de cette passe (volontaire)** : aucune mise en avant
  payante (demarre gratuit comme le reste du catalogue), pas de champ sur
  l'ecran de modification d'annonce existant (`updateProduct` reste
  inchange -- edition des specs vehicule a prevoir dans une passe
  ulterieure si demande), pas d'ajout aux recherches sauvegardees.
- **A verifier avant d'appliquer la migration en prod** : confirmer qu'une
  contrainte unique existe bien sur `categories.slug` (la migration utilise
  `on conflict (slug)`) -- non verifie ici faute d'acces SSH/DB dans cette
  session. `flutter analyze` + `flutter test` verts (154 passes, 2 skip)
  valident uniquement le code Flutter, pas la migration SQL elle-meme.
- **Etat (mis a jour 2026-11-18)** : code pret localement. Test reel sur le
  Samsung branche (R5CNC13Y7WN) fait : phase smoke
  (`auth_flow_test`, `security_state_test`,
  `shipping_validation_zrexpress_test`), 3/3 verts via
  `run_quality_gate.ps1 -RunIntegration -DeviceId R5CNC13Y7WN
  -IntegrationPhase smoke`. Harnais de charge k6 (`load/*.js` +
  `scripts/run_k6_phase.ps1`) verifie fonctionnel par un run volontairement
  petit (5 VUs/30s, scenario `listings`, lecture seule) contre
  `api.dzmarket.pro` : p95=178ms, 0% erreur, seuils respectes -- k6 installe
  localement (`winget install GrafanaLabs.k6`), absent avant cette session.
  Build et migration SQL restent non deployes : l'acces SSH prod
  (`root@91.107.239.5`, cle `dzmarket_hetzner`) est **rejete par le
  serveur** (`Permission denied (publickey,password)`, verifie en direct,
  pas un probleme de passphrase cote agent) -- la cle locale n'est
  actuellement plus autorisee sur `dzm-app-01`/`dzm-db-01`, ou l'acces a
  change. Blocage reel, pas une supposition : a lever par le fondateur
  (nouvelle cle, ou reautoriser l'actuelle) avant toute application de
  migration ou tout build/deploiement serveur.
- **Test d'integration vehicule ecrit, pret a s'activer tout seul** :
  `integration_test/vehicle_listing_flow_test.dart` (nouveau) cree un
  compte vendeur jetable (meme pattern que `auth_flow_test.dart`), cherche
  la categorie `vehicles-cars` en base, et si elle existe, publie une
  annonce voiture complete (marque/modele/annee/kilometrage/carburant/
  boite/carrosserie), verifie que les 6 champs ressortent identiques en
  base, puis supprime l'annonce de test. Si la categorie n'existe pas
  encore (cas actuel, migration non appliquee), le test s'arrete
  proprement sans echec -- il s'activera reellement tout seul des que la
  migration sera appliquee en prod, sans repasser par une session de code.
  Execute 2 fois sur le Samsung branche pour verifier : 1er essai, une
  vraie coupure reseau transitoire sur l'appel `profiles` (meme famille que
  les erreurs reseau Android deja repertoriees plus haut, pas un bug du
  code) ; 2e essai, vert et rapide (2s), confirme le skip propre attendu.
- **Verifie via navigateur (Playwright) contre la prod** : `app.dzmarket.pro`
  charge normalement (annonces reelles visibles, aucune regression), le
  panneau "Catégorie" liste les categories existantes sans "Vehicules" --
  coherent avec la migration non appliquee, pas une anomalie.
- **Validation ajoutee (2026-11-18, suite 2e avis)** : marque/modele +
  annee + kilometrage sont maintenant reellement requis a l'etape
  "Details" quand la categorie est un vehicule (`_validateStep`), pas
  seulement "recommandes" sans controle comme dans la 1ere passe.
- **Verifie, pas un bug** : la suppression rapide d'une image
  (`_removeImage`) est synchrone (pas d'`await` entre l'appui et la mise a
  jour de la liste) et deja protegee par `canRemovePickedFile` -- pas de
  risque de double-suppression comme pour l'ancien bug du selecteur de
  fichiers. Rien a corriger ici sans cas reproductible.
- **Decision tranchee par le fondateur (2026-11-18, revision)** : la liste
  des sous-categories vehicules passe de 4 (Voitures / Motos & Scooters /
  Camions & Utilitaires / Pieces & Accessoires auto) a 6 : Voitures / Motos
  & Scooters / Utilitaires / Camions / Engins / Bateaux -- "Pieces &
  Accessoires" retiree. Verifie contre le concurrent principal du marche
  algerien (Ouedkniss) : son propre menu vehicules liste Voitures,
  Utilitaire, Motos & Scooters, Camion, Engin (entre autres) -- "Utilitaires"
  / "Camions" / "Engins" correspondent donc a une segmentation deja eprouvee
  sur ce marche. Aucune trace d'une categorie "Bateaux" chez ce concurrent
  (pas de precedent trouve), gardee ici par decision du fondateur -- a
  surveiller comme categorie a faible volume potentiel. Migration et tests
  mis a jour en consequence (slugs `vehicles-utility`, `vehicles-equipment`,
  `vehicles-boats` ajoutes ; `vehicles-parts` retire).
- **Sequencement de release (suite 2e avis, accepte)** : ce correctif ne
  doit pas partir dans le meme build que les correctifs de fiabilite
  (demarrage Android, erreur admin). Deux versions separees : "Release A"
  fiabilite (deja prete, testee, zero risque) livree en premier ; "Release
  B" vehicules testee et livree separement, avec son propre bump de
  version. Le code des deux vit deja dans ce repo, seul le decoupage en
  builds/versions distincts reste a faire au moment du build.

## Decision de release

- Hotfix web deja deploye le 5 novembre (templates auth-email + permissions
  de repertoires) -- pas d'action supplementaire cote web pour l'instant.
- La release `1.0.10+48` est construite et validee localement pour retirer
  TikTok du menu d'aide. Sa publication multi-plateforme est en attente de la
  fin de la beta review Apple existante et d'un canal d'execution autorisant la
  bascule Web. Ne pas publier Android seul afin de garder les menus coherents.
- La categorie "Vehicules" ci-dessus est un changement supplementaire,
  distinct de la release `1.0.10+48` -- a bumper separement (nouveau build)
  une fois teste reellement, pas a fusionner silencieusement dans
  `1.0.10+48` deja valide pour autre chose.
