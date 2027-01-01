# DZMarket - Suivi prochaine version

Updated: 2027-01-01
Cette fiche ne contient que les constats utiles
depuis les dernieres releases. Elle ne remplace ni les logs de production ni
les tests de release.

## 1.0.13 - corrige dans le code le 2027-01-01, pas encore publie

- "Contacter" n'ecrit plus rien a la place de l'acheteur : la conversation se cree au premier
  message envoye (`startConversation`). Inactif pour le proprietaire de l'annonce.
- Fiche mobile : numero et bouton "Appeler" affiches, stock masque pour un vehicule. Le web
  etait bon depuis novembre ; la fiche etroite avait sa propre copie, incomplete et jamais testee.
- Versions installees : `20270101210000_reject_auto_contact_message.sql`, repetee en production
  dans une transaction annulee, PAS ENCORE APPLIQUEE. Essai reel sur Galaxy S21 Ultra : bon.
- A decider : touche retour Android, ferme l'app depuis une annonce (`context.go`, pas de `PopScope`).

## 1.0.12+55 - 2027-01-01, meme code sur les trois plateformes

- Web en ligne (55) ; Play production versionCode 55 `completed` (diffusion Google a
  verifier) ; iOS envoye a la revue Apple (`WAITING_FOR_REVIEW`, sortie automatique).
- Contenu : profil sans champ absent de la base, creation du profil manquant a la
  connexion, echec de suppression de compte dans `app_errors` ; les mobiles recoivent
  aussi le panneau des notifications et le filtre du profil public (web depuis decembre).
- A tester sur un vrai telephone : appareil photo iPhone (jamais essaye).
- Communes : noms arabes toujours absents en base (affichage latin voulu en repli) ;
  il faut un jeu de donnees fourni par le fondateur, ne rien inventer.
- Limite connue des photos (1.0.11) : a court de memoire, Android peut fermer l'app pendant
  la photo ; la photo et le formulaire sont alors perdus.

## Audit vehicules et parite - 2026-12-08

Build 51 publie le 2026-12-08 (commit `82896e8`) :

| Plateforme | Etat verifie le 2026-12-08 |
| --- | --- |
| Web | 1.0.10+51 en ligne (`version.json`) |
| Android (Play) | versionCode 51, piste production, `completed` |
| iOS (App Store) | 1.0.10 (51) publiee le 2026-12-08 21:55 UTC (verifie le 2026-12-17) |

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
2. FAIT en 1.0.11 : etat du produit traduit partout (`condition_label.dart`).
3. Vehicules : remplacer "Acheter maintenant" par un bouton de contact.
4. Prix : afficher "Prix a discuter" pour un prix symbolique ; aide DA/centimes.
5. Contraintes SQL sur prix, annee, kilometrage et numero de contact.

## Audit des erreurs - 2026-12-08 (a faire, rien de corrige)

Lecture seule de `app_errors` (39 lignes depuis le 08/11, surtout reseau).
Pas d'urgence. Devient urgent si le "Null check" revient chez plusieurs
utilisateurs, si des utilisateurs ne peuvent plus se connecter, ou si les 504
se multiplient sur une meme journee.

6. FAIT en 1.0.11 : `mounted` avant `setState` dans les 3 `catch` de
   `_signIn()` (trace prod : `sign_in_page.dart:121`). Reste : ne pas faire
   echouer une connexion reussie si la lecture du profil echoue (`signIn`).
7. FAIT en 1.0.12 : l'app n'envoie plus `lang` ni `preferences` (absents de
   `profiles`). La langue reste gardee sur l'appareil seulement. Si la colonne est
   ajoutee un jour : nullable, sans defaut, les versions installees l'appliquent.
8. FAIT le 2026-12-24 (`job-runner`, serveur) : le suivi ecrit seulement
   `status` et `tracking_number` de `shipments`, ignore les commandes annulees
   ou livrees, utilise l'adresse Ecotrack du vendeur et attend 1 h apres des
   cles refusees. Reste : prevenir le vendeur, et verifier la reconnaissance
   des statuts (recherche de mots) sur une vraie reponse transporteur.
9. Erreurs 504 (corps vide) : celle du 2027-01-01 12:29 n'existe pas dans les journaux
   de la passerelle, qui n'a rendu aucun 504 en 2 h. Elle vient du reseau du telephone,
   dans la meme rafale que le point 11. Les 7 anciennes : non verifiees.
10. `job-runner` : environ 2 700 appels `post_order_event` par heure sans
    effet, et une requete `events` en 400 chaque minute (repli correct).
11. CLOS le 2027-01-01 : les 400 du websocket viennent du reseau du telephone, qui
   retire l'en-tete `Upgrade` (reproduit : meme reponse de 62 octets). Rien a corriger.
12. FAIT en 1.0.11 : `app_version` dans le contexte de `app_errors` (constante
    `lib/src/app_version.dart`, alignee sur pubspec par un test) ; heure locale.
13. FAIT le 2027-01-01 (serveur) : messages, conversations et marques de lecture en direct,
    sans nouvelle version (`realtime.md`). Reste pour la 1.0.13 : les notifications. Retirer
    d'abord l'alerte locale de `notification_service.dart`, qui ferait doublon avec le push.

## Archives (deplaces tels quels, a lire seulement si la tache les concerne)

- `follow-ups-roadmap.md` : a surveiller, a planifier, supervision admin.
- `follow-ups-fixes-android.md` : correctifs Android de novembre 2026.
- `follow-ups-fixes-text.md` : direction du texte FR/AR et horodatage du chat.
- `follow-ups-description-newline.md` : bug des sauts de ligne de la description.
- `release-log-web-2026-11.md` : deploiements web de novembre 2026.
- `release-log-mobile-1-0-10.md` : release mobile 1.0.10+49/50.
- `vehicle-history-1.md`, `-2.md`, `-3.md` : historique de la categorie Vehicules.
- Garde-fou web : voir `web-release.md`.
