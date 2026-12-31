# LOT 4.8 — Corrections sémantiques SwiftUI / tvOS

> **Date :** 31 décembre 2026<br>
> **Base :** `main` @ `027b985ad7096572a2523c84b128313d53c8e7a0`<br>
> **Branche :** `vibe/lot-4-8-accessibility-35bf2b`<br>
> **Statut :** `IMPLEMENTATION_PARTIAL` — corrections F1 à F4 écrites et relues statiquement ; tests Swift, build tvOS et recette VoiceOver `NOT_RUN`.<br>
> **Intégration :** branche de lot créée depuis la base ci-dessus ; les validations d’exécution restent à associer au SHA intégré.

## 1. Périmètre confirmé

Les constats ont été revérifiés dans le code à la base de référence, sans reprendre le seul rapport d’audit. Les décisions A11/A13 sont conservées : aucune fusion d’états vides ou de barres de progression, aucune modification d’échelle, de couleur, de dimension, d’espacement, d’animation, de layout, de transition, de navigation ou de focus.

Des skeletons silencieux non listés dans la mission ont été repérés pendant la revue des consommateurs, notamment dans `YouTubePageContentView.swift` et dans la grille Direct au chargement. Ils n’ont pas été modifiés : leur prise en charge élargit le périmètre initial et nécessite un arbitrage séparé.

## 2. Corrections implémentées

### F1 — Annonces de chargement YouTube

- Constat confirmé : cinq consommateurs appliquaient un `accessibilityLabel` à `EnglobedSkeletonView` ou `SkeletonRow` alors que ces vues sont déjà `.accessibilityHidden(true)`.
- Ajout du modificateur partagé `englobedLoadingAccessibility(_:)` dans `TV/Sources/DesignSystem/EnglobedLoadingAccessibility.swift`.
- Le contenu décoratif est masqué dans un `Group` ; un parent accessible explicite porte le label avec `.accessibilityElement(children: .ignore)` et `.accessibilityLabel`.
- Les cinq appels utilisent ce modificateur avec leurs chaînes existantes. Aucune dimension ni animation n’est modifiée.
- `EnglobedSkeletonView.swift` et `ContentState.swift` ont été inspectés mais ne nécessitent pas de changement : leur masquage décoratif existant est conservé.

### F2 — Chargements Direct / Guide

- `EPGRowStatusView` et `BrowserChannelEPG` utilisent le même parent accessible explicite pour « Chargement du guide » ; leurs formes décoratives restent masquées.
- Revue des consommateurs : le label explicite de `LiveTVChannelCard` écrasait celui de l’EPG enfant. `channelAccessibilityLabel` accepte donc `isGuideLoading` et la carte y ajoute l’état de chargement une seule fois dans son label parent.
- Le `.combine` du browser de chaînes et les règles de focus Siri Remote sont conservés.

### F3 — Progression de `PrimaryPlayButton`

- La valeur accessible du bouton est désormais le pourcentage borné et arrondi, au lieu du temps restant.
- `PlayButtonInfoBuilder.accessibilityLabel` complète le label avec le temps restant uniquement lorsqu’il est absent, ce qui préserve aussi les appels DEBUG sans dupliquer l’information chez les consommateurs qui la portent déjà.
- `PlayButtonInfoBuilder.accessibilityPercentText` centralise ce formatage pur : valeurs finies bornées à 0…1, arrondi à l’entier le plus proche, `nil` pour une valeur absente ou non finie.
- `YouTubeRoadmapDetailContent` expose le temps restant une fois dans le label et le pourcentage dans la valeur.
- `YouTubeResumeHeroView` ne répète plus le pourcentage dans le label ; le temps restant y reste une fois et le pourcentage est porté par la valeur du bouton.
- L’override `.accessibilityValue` Stremio de `DetailView+Header.swift` est conservé et utilise le même formateur. Les labels descriptifs et le comportement de lecture sont inchangés.

### F4 — Temps restant dans `LivePlaybackBar`

- Constat confirmé : la barre et le `Text` adjacent exposaient tous deux « Reste … min » dans une hiérarchie `.combine`.
- Les modificateurs `.accessibilityHidden(false)` et `.accessibilityLabel` ont été retirés de la barre. Elle retrouve le masquage décoratif de `RefonteProgressBar`.
- Le `Text` adjacent est l’unique propriétaire du temps restant ; les autres informations de la hiérarchie sont conservées.

## 3. Fichiers de code modifiés

| Fichier | Justification |
|---|---|
| `TV/Sources/DesignSystem/EnglobedLoadingAccessibility.swift` | Nouveau modificateur partagé F1/F2 |
| `TV/Sources/YouTubeRoadmapHomeView.swift` | Parent accessible pour le chargement local |
| `TV/Sources/YouTubeLocalHomeView.swift` | Parent accessible pour le chargement local |
| `TV/Sources/YouTubeSubscriptionsPageView.swift` | Parent accessible pour le chargement local |
| `TV/Sources/YouTubeRelatedHistorySectionView.swift` | Parent accessible pour le chargement des vidéos |
| `TV/Sources/YouTubeSubscriptionsRemoteView.swift` | Parent accessible pour le chargement des vidéos |
| `TV/Sources/LiveTV+Grid.swift` | Annonce EPG et état de chargement dans le label de chaîne |
| `TV/Sources/LiveTV+Card.swift` | Conservation de l’annonce EPG malgré le label parent explicite |
| `TV/Sources/PlayerChannelBrowser+Row.swift` | Parent accessible pour le skeleton EPG du browser |
| `TV/Sources/DesignSystem/PrimaryPlayButton.swift` | Label complété sans duplication et valeur accessible = pourcentage |
| `TV/Sources/YouTubeRoadmapDetailContent.swift` | Temps restant dans le label, une seule fois |
| `TV/Sources/YouTubeResumeHeroView.swift` | Suppression du pourcentage redondant dans le label |
| `TV/Sources/DetailView+Header.swift` | Override Stremio conservé avec le formateur commun |
| `TV/Sources/LivePlaybackBar.swift` | Suppression de la seconde annonce du temps restant |
| `Packages/EnglobeDCore/Sources/EnglobeDCore/PlayButtonInfo.swift` | Formatage pur et testable du pourcentage et du label |
| `Packages/EnglobeDCore/Tests/EnglobeDCoreTests/PlayButtonInfoTests.swift` | Quatre tests Swift Testing des contrats de pourcentage et de label |

## 4. Tests ajoutés et limites

Quatre tests sont ajoutés dans `PlayButtonInfoTests.swift` :

- `playButtonAccessibilityPercentIsRoundedAndClamped` ;
- `playButtonAccessibilityPercentRejectsInvalidValues` ;
- `playButtonAccessibilityPercentIsIndependentFromRemainingTime` ;
- `playButtonAccessibilityLabelIncludesRemainingTimeOnce`.

Ils vérifient le comportement réel des formateurs utilisés par le bouton et par l’override Stremio. Ils sont **`NOT_RUN`** : `swift` est absent du sandbox.

L’arbre d’accessibilité SwiftUI ne peut pas être inspecté par les suites SPM actuelles et le projet n’a pas de target de tests applicatif. Aucun test artificiel basé sur la présence de chaînes dans le source n’a été ajouté. La présence effective des labels, le masquage VoiceOver des skeletons, l’absence de doubles annonces, la conservation des labels de contrôles et le focus Siri Remote doivent être recettés sur Apple TV.

## 5. Validations réellement exécutées

| Contrôle | Résultat |
|---|---|
| `python3 scripts/localization/build.py --check-youtube` | Exécuté : parité OK, 364 clés, 15 catalogues |
| `python3 -m json.tool scripts/localization/tv-strings.json >/dev/null` | Exécuté : JSON valide |
| `git diff --check` | Exécuté : aucun défaut d’espacement |
| `git diff --cached --check` | Exécuté : aucun défaut d’espacement ; aucun fichier stagé |
| Contrôle lexical ciblé des sept appels du modificateur, de l’override Stremio et de l’unique `Text` de temps restant | Exécuté : OK ; ce contrôle n’est pas un test Swift ni une inspection de l’arbre SwiftUI |
| Tests ciblés Swift Testing | `NOT_RUN` — `swift` absent |
| Six suites SPM | `NOT_RUN` — `swift` absent |
| Génération Xcode et build tvOS | `NOT_RUN` — `xcodegen` et `xcodebuild` absents |
| VoiceOver / focus Siri Remote sur Apple TV | `NOT_RUN` — VD-08 reste bloquée |

Commandes à exécuter sur macOS avec la toolchain du projet :

```bash
swift test --package-path Packages/EnglobeDCore --filter playButtonAccessibility
swift test --package-path Packages/EnglobeDCore
swift test --package-path Packages/YouTubeKit
swift test --package-path Packages/YouTubeMusicKit
swift test --package-path Packages/StremioKit
swift test --package-path Packages/IPTVKit
swift test --package-path Packages/TwitchKit
python3 scripts/localization/build.py --check-youtube
python3 -m json.tool scripts/localization/tv-strings.json >/dev/null
git -c core.whitespace=cr-at-eol diff --check
xcodegen generate
bash scripts/make-ipa.sh
```

## 6. Risques résiduels et recette requise

- **RS-02 / RS-04** : compilation et tests ajoutés non exécutés ; les erreurs de type ou de concurrence restent possibles jusqu’au build.
- **RS-06 / VD-08** : rendu, arbre VoiceOver, ordre de traversal et focus Siri Remote non observables dans ce sandbox.
- Recetter les chargements YouTube listés, les états EPG des cartes Direct / Guide / browser, les trois consommateurs de `PrimaryPlayButton` et `LivePlaybackBar` avec VoiceOver.
- Vérifier notamment une seule annonce par élément, l’absence des skeletons décoratifs, le pourcentage sans répétition du temps restant et l’override Stremio.
- Les skeletons silencieux hors liste initiale restent à arbitrer séparément ; ils ne sont pas déclarés corrigés.
