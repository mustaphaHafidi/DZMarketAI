# DZMarket - Vehicles history 3: state, decisions, release sequencing

Updated: 2026-12-09. Moved verbatim from next-release-follow-ups.md (history, French). Read only if the task needs it.

## Nouvelle categorie "Vehicules" (suite : etat, decisions, sequencement)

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
