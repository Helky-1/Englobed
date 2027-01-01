# Fiche de gel — MAIN-05 (campagne de validation RP-31)

- **SHA complet gelé :** 4177bdd005acce17053c0a61884e2d6bbc798c54
- **Branche :** main (HEAD = origin/main = distant réel vérifié par API GitHub le 2026-12-31)
- **Date du gel :** 2026-12-31 (session MAIN-05)
- **État du working tree :** propre (0 staged, 0 unstaged, 0 non suivi) ; index inchangé ; aucune opération Git en cours
- **Promisor :** remote.origin.promisor=true, partialclonefilter=blob:none (2 packs, 5032 objets) — aucun lazy-fetch autorisé ni survenu
- **Version Swift :** ABSENTE du sandbox (which swift → absent)
- **Version Xcode :** ABSENTE (Linux x86_64, pas macOS ; uname : Linux 6.18.62 x86_64)
- **SDK tvOS :** ABSENT (pas de Xcode)
- **Version macOS :** N/A — environnement Linux (noyau 6.18.62)
- **Configuration de build :** non exécutable ici ; référence = project.yml (tvOS 26.6, Swift 5.0, XcodeGen) + scripts/make-ipa.sh (Release, generic/platform=tvOS)
- **Outils disponibles :** python3 3.12.16, curl 8.14.1, jq, gh 2.108.0 (authentifié, token admin sur le repo — repo PUBLIC)
- **Rapport MAIN-04 :** /tmp/englobed-main-audit/MAIN-04-REPORT.md
- **SHA-256 MAIN-04 :** 961927d99d738e50399b653d5805c3232bc2c6dd27f454af108b83fd9aaff210
- **Décision utilisateur MAIN-05 :** aucun pipeline lancé par l'agent ; l'utilisateur exécutera lui-même le workflow GHA « Build IPA » (workflow_dispatch) sur main @ 4177bdd et transmettra les résultats expurgés.
- **Empreintes :** m05-phaseA-* (worktree 1069 fichiers SHA-256+stat, .git 34 fichiers, refs, HEAD, status) — identiques à m04-phaseN-* (MAIN-04 final).
