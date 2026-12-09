# DZMarket - Web deployments log (Nov 2026)

Updated: 2026-12-09. Moved verbatim from next-release-follow-ups.md (history, French). Read only if the task needs it.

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
