# Web Release Gate

Updated: 2026-12-09

Use this before staging any DZMarket web artifact.

1. Build the exact intended source state.
2. Run `powershell -ExecutionPolicy Bypass -File .\scripts\verify_web_artifact.ps1`.
3. Stage and atomically swap the complete `build\web` artifact while preserving
   the production `config.json` and one rollback.
4. Verify `www`, `app`, `robots.txt`, `sitemap.xml`, and the two icon-font URLs return HTTP 200. Check the
   sign-in page console has no font or favicon 404 errors.

Never deploy a partial selection of files from `build\web`.

For a feature with a database migration, a successful web build is not enough:
apply and verify the migration first, then execute the feature's acceptance
gate (for vehicles, `vehicle-release.md`) before the atomic release swap.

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
