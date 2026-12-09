# DZMarket - Suivi prochaine version

Updated: 2026-12-09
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

## Archives (deplaces tels quels, a lire seulement si la tache les concerne)

- `follow-ups-roadmap.md` : a surveiller, a planifier, supervision admin.
- `follow-ups-fixes-android.md` : correctifs Android de novembre 2026.
- `follow-ups-fixes-text.md` : direction du texte FR/AR et horodatage du chat.
- `follow-ups-description-newline.md` : bug des sauts de ligne de la description.
- `release-log-web-2026-11.md` : deploiements web de novembre 2026.
- `release-log-mobile-1-0-10.md` : release mobile 1.0.10+49/50.
- `vehicle-history-1.md`, `-2.md`, `-3.md` : historique de la categorie Vehicules.
- Garde-fou web : voir `web-release.md`.
