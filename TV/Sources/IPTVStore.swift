import EnglobeDCore
import Foundation
import IPTVKit
import Observation
import SwiftUI

/// Signal EPG isolé — les tuiles / rangées guide s’y abonnent sans rebuild catalogue.
@Observable
@MainActor
final class IPTVEPGSignal {
    static let shared = IPTVEPGSignal()
    var revision: UInt64 = 0

    func bump() {
        revision &+= 1
    }
}

/// Phase du zapping, isolée du catalogue : un changement ne reconstruit pas les vues qui observent `IPTVStore`.
@Observable
@MainActor
final class ZapPhaseModel {
    static let shared = ZapPhaseModel()

    var phase: ZapPhase = .idle

    private init() {}

    func set(_ phase: ZapPhase) {
        guard self.phase != phase else { return }
        self.phase = phase
    }
}

/// Catalogue IPTV multi-providers.
///
/// Stratégie d’index (mémoire Apple TV) :
/// - `channelsById` : O(1) id namespacé → `IPTVChannel` (seule copie des objets chaîne).
/// - `channelsByCategoryId` : O(1) catégorie → `[channelId]` (pas de `filter` O(n) ni copie géante au rendu).
/// - `orderedIds` : parcours « all » par ids uniquement.
/// L’UI observe `catalogRevision` / métadonnées légères — jamais les index chaînes ( `@ObservationIgnored` ).
/// Prefetch EPG bump `IPTVEPGSignal` (pas `catalogRevision`) pour éviter de reconstruire l’index ids.
///
/// Politique d’ID : voir `IPTVChannel` (Xtream `stream_id`, M3U `tvg-id` / hash, puis `providerId:`).
@Observable
@MainActor
final class IPTVStore {
    static let shared = IPTVStore()

    var categories: [IPTVCategory] = []
    var loading = false
    var loadProgress: IPTVLoadProgress?
    var error: String?
    /// Erreurs isolées par provider (les autres continuent).
    var providerErrors: [String: String] = [:]
    var configured = IPTVProviderStore.isConfigured
    /// Incrémente à chaque merge **catalogue** — pas à chaque prefetch EPG.
    var catalogRevision: UInt64 = 0
    /// Attente créneau (grâce anti-ban) — UI « Changement de chaîne… ».
    var isChangingChannel = false

    @ObservationIgnored var services: [String: IPTVCatalogService] = [:]
    /// Miroir MainActor des échéances backoff XMLTV (max des providers) — UI sync.
    @ObservationIgnored var xmltvRetryNotBefore: Date?
    /// `false` jusqu’au premier `syncXMLTVRetryMirror` après prefetch/refresh — évite flash « Pas de guide ».
    @ObservationIgnored var xmltvGuideBootstrapDone = false
    @ObservationIgnored var barriers: [String: IPTVConnectionBarrier] = [:]
    /// Coupe-circuit lecture / ban (429, 509, 403, max connections). Jamais alimenté par l’EPG.
    /// Confine au MainActor : aucun verrou synchrone, aucune Task interne, enregistrement synchrone.
    @ObservationIgnored var playbackBreakers: [String: IPTVPlaybackCircuitBreaker] = [:]
    /// Coupe-circuit catalogue + EPG. Un échec ici ne bloque pas le zapping.
    @ObservationIgnored var epgBreakers: [String: IPTVCircuitBreaker] = [:]
    /// Créneau tenu par la lecture courante. `beginPlayback` / `endPlayback` sont appariés.
    @ObservationIgnored var lease = IPTVPlaybackLease()
    @ObservationIgnored var playbackOwnerGenerator = IPTVPlaybackOwnerGenerator()
    @ObservationIgnored var latestPlaybackOwner: IPTVPlaybackLease.Owner?
    @ObservationIgnored var latestPlayRequestResolutionID = UUID()
    @ObservationIgnored var latestPlayRequestPrefetchResolutionID: UUID?
    @ObservationIgnored let breakerEventValidity = IPTVCircuitBreakerEventValidity()
    @ObservationIgnored var providerKinds: [String: IPTVSourceKind] = [:]
    @ObservationIgnored var maxConnectionsByProvider: [String: Int] = [:]
    /// Compte Xtream par provider (expiry / status) — pas de secrets.
    @ObservationIgnored var accountStatusByProvider: [String: IPTVAccountStatus] = [:]
    @ObservationIgnored var loadTask: Task<Void, Never>?
    /// Revalidations SWR : annulées au reload / teardown suivant.
    @ObservationIgnored var revalidateTasks: [Task<Void, Never>] = []
    /// Format concret du flux en cours (jamais `.auto` une fois résolu).
    @ObservationIgnored var liveFormat: IPTVStreamFormat = .ts
    /// Mode auto + Xtream : sonde TS 8 s puis un seul repli HLS sur le créneau tenu.
    @ObservationIgnored var liveAllowsHLSFallback = false
    @ObservationIgnored var liveDidFallback = false
    /// Repli HLS déjà réclamé (une seule construction d’URL, même si l’appelant ne l’utilise pas).
    @ObservationIgnored var liveFallbackClaimed = false
    /// Reprises « max connections » déjà consommées pour l’ouverture courante.
    @ObservationIgnored var maxConnectionRecoveries = 0
    /// Origine du zap en cours (durées AppLog). `nil` = pas de trace.
    @ObservationIgnored var zapEpoch: Date?
    @ObservationIgnored var zapStepAt: Date?
    /// Si un refresh forcé arrive pendant un load, enchaîner une seule passe `force` après.
    @ObservationIgnored var pendingForceReload = false
    @ObservationIgnored var activePlaybackProviderId: String?
    /// Plafond d’attente d’un créneau en grâce avant `lastPlayError`.
    static let barrierWaitLimit: TimeInterval = 8

    /// Index O(1) par id namespacé — unique copie des objets chaîne.
    @ObservationIgnored var channelsById: [String: IPTVChannel] = [:]
    @ObservationIgnored var orderedIds: [String] = []
    /// Position dans `orderedIds` — voisinage O(1) sans scan du catalogue mondial.
    @ObservationIgnored var orderedIndexById: [String: Int] = [:]
    /// Index O(1) catégorie → ids (alias demandé : channelsByCategoryId).
    @ObservationIgnored var channelsByCategoryId: [String: [String]] = [:]
    /// Cache lazy id → index absolu pour une catégorie (repli multi-provider / hors SQL).
    @ObservationIgnored var absoluteIndexCache: (categoryId: String, map: [String: Int])?
    @ObservationIgnored var epgByChannel: [String: [IPTVEPGEntry]] = [:]
    /// Catégories / canaux groupés par provider (pour unload ciblé).
    @ObservationIgnored var idsByProvider: [String: [String]] = [:]
    @ObservationIgnored var categoriesByProvider: [String: [IPTVCategory]] = [:]
    /// Empreinte contenu déjà appliquée par provider — skip apply + bump si identique.
    @ObservationIgnored var providerContentFingerprints: [String: IPTVCatalogContentFingerprint] = [:]

    /// Liste de zapping bornée + index O(1) (catégorie / récents / fenêtre — jamais tout le provider).
    @ObservationIgnored var zapWorkspace: ZapWorkspace?
    /// Dernière erreur de lecture IPTV (URL / barrière), pour l’UI — pas de fatalError.
    @ObservationIgnored var lastPlayError: String?

    /// Tranche EPG disque (now/next cold start) — TTL aligné XMLTV.
    @ObservationIgnored let epgSliceCache = IPTVEPGSliceDiskCache()
    @ObservationIgnored var epgSliceDirty = false
    @ObservationIgnored var lastEPGSliceSave: Date?
    @ObservationIgnored var lastHydratedSliceFingerprint: String?
    static let epgSliceSaveMinInterval: TimeInterval = 15

    /// Plafond liste de travail zapping.
    static let maxZapWorkingSet = 400
    /// Demi-fenêtre autour de la chaîne courante si la catégorie / « all » est énorme.
    static let zapWindowRadius = 80

    var isReady: Bool { configured && !channelsById.isEmpty }

    /// Nombre total de chaînes en mémoire (pas observé directement — lire `catalogRevision`).
    var channelCount: Int { channelsById.count }

    /// Compat anciens call sites (Home / LiveTV) — vue légère, sans republier le tableau géant.
    var snapshot: IPTVCatalogSnapshot? {
        guard !channelsById.isEmpty else { return nil }
        let activeId = activePlaybackProviderId
            ?? IPTVProviderStore.enabledProviders.first?.id
        let kind: IPTVSourceKind = {
            if let activeId, let k = providerKinds[activeId] { return k }
            return providerKinds.values.contains(.xtream) ? .xtream : .m3u
        }()
        let maxConn = activeId.flatMap { maxConnectionsByProvider[$0] }
            ?? activeId.flatMap { barriers[$0]?.maxConnections }
            ?? 1
        return IPTVCatalogSnapshot(
            categories: categories,
            channels: [],
            channelIdsByCategory: channelsByCategoryId,
            epgByChannel: epgByChannel,
            kind: kind,
            maxConnections: maxConn,
            providerId: activeId ?? ""
        )
    }
}

struct ZapWorkspace {
    var categoryId: String
    var ids: [String]
    var indexById: [String: Int]
}

/// Historique simple des chaînes zappées / jouées (sous-ensemble borné pour le workspace).
enum ZapHistory {
    private static let limit = 40

    static var ids: [String] {
        Preferences.stringArray(.liveZapHistory) ?? []
    }

    /// Dernière chaîne autre que `current`. Pas de nouvelle persistance.
    static func previousId(excluding current: String) -> String? {
        ids.first { $0 != current }
    }

    static func note(_ id: String) {
        Preferences.set(
            Array(([id] + ids.filter { $0 != id }).prefix(limit)),
            for: .liveZapHistory
        )
    }
}

extension Sequence where Element: Hashable {
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        var out: [Element] = []
        for element in self {
            if seen.insert(element).inserted {
                out.append(element)
            }
        }
        return out
    }
}

extension IPTVChannel {
    func asMediaItem(now: IPTVEPGEntry? = nil) -> MediaItem {
        var item = MediaItem(id: id, name: name, type: MediaKind.channel.rawValue)
        if let logoURL {
            item.imageTags = ["primary": logoURL.absoluteString]
        }
        if let now {
            item.currentProgram = Programme(
                id: now.id,
                name: now.title,
                episodeTitle: nil,
                startDate: ISO8601DateFormatter().string(from: now.start),
                endDate: ISO8601DateFormatter().string(from: now.end)
            )
            item.overview = now.summary
        }
        item.locationType = "File"
        return item
    }

    /// Compat anciens call sites.
    func asItem(now: IPTVEPGEntry? = nil) -> MediaItem { asMediaItem(now: now) }
}
