# DZMarket - Vehicles history 1: contact phone, edit, delivery, release decision

Updated: 2026-12-09. Moved verbatim from next-release-follow-ups.md (history, French). Read only if the task needs it.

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
