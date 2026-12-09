# DZMarket - Android fixes log (Nov 2026)

Updated: 2026-12-09. Moved verbatim from next-release-follow-ups.md (history, French). Read only if the task needs it.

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
