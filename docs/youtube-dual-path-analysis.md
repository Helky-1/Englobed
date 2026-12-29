# YouTube Dual-Path Analysis — YouTubePresentationMode (.legacy / .roadmap)

- **Date** : 29 décembre 2026
- **Commit analysé** : `d674f34` (main)
- **Méthode** : analyse statique (grep, lecture de code). Aucune compilation, aucune recette device.
- **Statut** : document d'analyse et plan de convergence. Aucune modification de code incluse.

---

## 1. Constat

Le code YouTube contient un double chemin de présentation (`YouTubePresentationMode`) avec deux valeurs :

```swift
enum YouTubePresentationMode: Equatable {
    case legacy
    case roadmap
}
```

**22 fichiers** référencent ce mode. La dette se manifeste sous trois formes :

### 1.1 Valeur par défaut `.legacy` (22 fichiers)

La plupart des composants YouTube déclarent `presentation: YouTubePresentationMode = .legacy` comme valeur par défaut de paramètre :

| Fichier | Ligne |
|---|---|
| `YouTubeCard.swift` | 151, 207 |
| `YouTubeHeroView.swift` | 7 |
| `YouTubePageContentView.swift` | 18 |
| `YouTubeBrowserContentView.swift` | 10 |
| `YouTubeLocalHomeView.swift` | 20 |
| `YouTubeInlineErrorView.swift` | 7 |
| `YouTubeSubscriptionsPageView.swift` | 8 |
| `YouTubeSubscriptionsSectionView.swift` | 10 |
| `YouTubeSubscriptionsRemoteView.swift` | 7 |
| `YouTubeItemMenuView.swift` | 11 |
| `YouTubeDiscoveryGrid.swift` | 29 |
| `YouTubeResumeSectionView.swift` | 22 |
| `YouTubeLocalSubscriptionCardView.swift` | 6 |
| `YouTubeExplorePicker.swift` | 8, 14 |
| `YouTubeEmptyState.swift` | 7 |
| `YouTubeSearchFiltersView.swift` | 7 |
| `YouTubeSearchAuxiliaryView.swift` | 9 |
| `YouTubeShelfRow.swift` | 19 |
| `YouTubeWatchLaterSectionView.swift` | 12 |

**Conséquence** : tout appelant qui ne passe pas explicitement `presentation:` obtient le comportement `.legacy`.

### 1.2 Défaut d'environnement `.legacy`

`YouTubeItemMenuModifier.swift:10` :
```swift
@Entry var youTubePresentationMode: YouTubePresentationMode = .legacy
```

Le mode est propagé par environnement. **Seulement 2 fichiers** le surchargent à `.roadmap` :

| Fichier | Ligne | Contexte |
|---|---|---|
| `YouTubeBrowserView.swift` | 109 | Navigateur YouTube principal |
| `PlayerScreen+YouTubeInfo.swift` | 67 | Panneau d infos du lecteur |

**7 fichiers lisent l environnement** : `YouTubeCollectionView`, `YouTubeDescriptionView`, `YouTubeDetailView`, `YouTubeFollowButtonView`, `YouTubeHistoryView`, `YouTubeRoadmapItemMenuModifier`, `YouTubeRow`.

**Risque** : tout composant lu hors de ces 2 contextes (hors navigateur principal et hors panneau info lecteur) hérite du défault `.legacy`.

### 1.3 Branches conditionnelles explicites

Seulement **3 branches `.legacy` explicites** subsistent (contre **50 branches `.roadmap`**) :

| Fichier | Ligne | Comportement `.legacy` |
|---|---|---|
| `YouTubeCard.swift` | 67 | Affiche `kindLabel` (badge de type de contenu) |
| `YouTubeCard.swift` | 108 | Affiche le bouton `onRemove` (retirer de la liste) |
| `YouTubeCollectionView.swift` | 60 | Layout conditionnel (`presentation != .roadmap`) |

### 1.4 Deux vues d accueil concurrentes

| Vue | Utilisée dans | Mode par défaut |
|---|---|---|
| `YouTubeLocalHomeView` | `YouTubeBrowserContentView.swift:26,58` | `.legacy` (paramètre par défaut) |
| `YouTubeRoadmapHomeView` | `YouTubeBrowserView.swift:47` | N/A (vue dédiée roadmap) |

Les deux sont activement instanciées. `YouTubeBrowserView` utilise `YouTubeRoadmapHomeView` pour la section `.home`, tandis que `YouTubeBrowserContentView` utilise `YouTubeLocalHomeView` pour d autres sections.

---

## 2. Analyse des risques

### 2.1 Pourquoi on ne peut pas supprimer `.legacy` aveuglément

1. **Défaut silencieux** : les 22 valeurs par défaut `.legacy` s appliquents à tout appelant qui omet le paramètre. Une suppression changerait le rendu de ces appelants sans qu aucun fichier ne soit modifié.

2. **Environnement hors navigateur** : les 7 lecteurs d environnement hors `YouTubeBrowserView` et `PlayerScreen+YouTubeInfo` (ex. `YouTubeHistoryView`, `YouTubeDetailView` ouverts depuis un deep link ou une recherche) hériteraient de `.legacy` si le défaut n est pas changé.

3. **Double vue d accueil** : `YouTubeLocalHomeView` et `YouTubeRoadmapHomeView` coexistent. Supprimer l une sans migrer les appelants casserait des écrans.

4. **Absence de toggle de réglage** : aucun `PrefKey` ne contrôle ce mode. Ce n est pas une fonctionnalité utilisateur documentée — c est une dette technique interne.

### 2.2 Ce qui plaide pour `.roadmap` comme cible

- **50 branches `.roadmap`** vs **3 branches `.legacy`** — le code a largement migré.
- Le navigateur principal (`YouTubeBrowserView`) force déjà `.roadmap`.
- Le README présente le parcours roadmap comme le parcours courant, le legacy comme « ancien écran derrière un réglage » (réglage non trouvé dans le code — voir §4).
- Les composants partagés (`MediaCard`, `SectionHeader`, `ListRow`) sont utilisés par le chemin `.roadmap`.

---

## 3. Plan de convergence proposé

### Étape 1 — Inverser les défauts (changement mécanique, à recetter)

Changer **22 valeurs par défaut** de `.legacy` vers `.roadmap` et le défaut d environnement dans `YouTubeItemMenuModifier.swift:10`.

**Fichiers à modifier** : les 22 fichiers listés en §1.1 + `YouTubeItemMenuModifier.swift`.

**Risque** : tout écran qui dépendait silencieusement du comportement `.legacy` changera de rendu. **Recette device obligatoire** sur chaque écran YouTube.

### Étape 2 — Traiter les 3 branches `.legacy` résiduelles

| Fichier | Ligne | Action proposée |
|---|---|---|
| `YouTubeCard.swift` | 67 | Supprimer la branche — le `kindLabel` ne s affiche plus (comportement `.roadmap`) |
| `YouTubeCard.swift` | 108 | Supprimer la branche — le bouton `onRemove` ne s affiche plus |
| `YouTubeCollectionView.swift` | 60 | Supprimer le conditionnel — conserver uniquement le layout `.roadmap` |

**Risque** : perte du badge de type et du bouton de retrait sur les cartes en contexte legacy. À valider fonctionnellement : ces éléments sont-ils encore attendus quelque part ?

### Étape 3 — Converger les vues d accueil

Décider du sort de `YouTubeLocalHomeView` vs `YouTubeRoadmapHomeView` :

- **Option A** : migrer les appelants de `YouTubeLocalHomeView` (`YouTubeBrowserContentView.swift:26,58`) vers `YouTubeRoadmapHomeView`, puis supprimer `YouTubeLocalHomeView`.
- **Option B** : conserver les deux vues si elles servent des sections fonctionnellement distinctes.

**Décision produit requise** avant implémentation.

### Étape 4 — Supprimer `YouTubePresentationMode`

Après les étapes 1–3, l enum ne devrait plus avoir de branches actives. Supprimer :
- `YouTubePresentationMode.swift`
- Le paramètre `presentation:` de tous les composants
- L entrée d environnement `youTubePresentationMode`
- Les conditionnels `YouTubeLayout` liés au mode

---

## 4. Questions ouvertes pour validation produit

1. **Le « réglage » legacy du README existe-t-il ?** Le README mentionne « ancien écran derrière un réglage » mais aucun `PrefKey` correspondant n a été trouvé. Soit le réglage a été supprimé, soit il porte un autre nom. À clarifier.

2. **Le badge `kindLabel` et le bouton `onRemove` (YouTubeCard legacy) sont-ils encore fonctionnellement attendus ?** Leur suppression (étape 2) retire des informations/actions utilisateur.

3. **`YouTubeLocalHomeView` vs `YouTubeRoadmapHomeView`** : servent-ils des sections différentes ou sont-ils redondants ?

4. **Des deep links ou parcours hors navigateur principal** ouvrent-ils des composants YouTube qui hériteraient du défaut ? (ex. opening a `YouTubeDetailView` from Stremio `ytId` stream)

---

## 5. Recommandation

Ne pas implémenter sans recette device. L ordre proposé :

1. **Valider d abord sur Apple TV** les écrans YouTube actuels (qui utilisent déjà `.roadmap` dans le navigateur principal) pour établir une référence visuelle.
2. **Répondre aux 4 questions** de la section 4.
3. **Implémenter l étape 1** (inversion des défauts) comme lot isolé, avec recette complète de tous les écrans YouTube.
4. **Implémenter les étapes 2–4** après validation de l étape 1.

Le changement est mécaniquement simple mais son impact visuel est impossible à évaluer statiquement. La recette device n est pas optionnelle.
