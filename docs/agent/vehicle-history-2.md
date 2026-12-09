# DZMarket - Vehicles history 2: first prod test, migration, scope

Updated: 2026-12-09. Moved verbatim from next-release-follow-ups.md (history, French). Read only if the task needs it.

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
