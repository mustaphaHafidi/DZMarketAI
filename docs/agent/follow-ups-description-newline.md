# DZMarket - Listing description newline bug (Nov 2026)

Updated: 2026-12-09. Moved verbatim from next-release-follow-ups.md (history, French). Read only if the task needs it.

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
