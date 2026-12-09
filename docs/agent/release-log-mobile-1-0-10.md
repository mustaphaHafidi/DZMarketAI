# DZMarket - Mobile release 1.0.10+49/50 log

Updated: 2026-12-09. Moved verbatim from next-release-follow-ups.md (history, French). Read only if the task needs it.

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
