extension PlayerChrome {
    func toggleAnimeUpscaling() {
        let value = !model.animeUpscalingRequested
        guard prefs.setAnimeUpscalingOverride(value, for: model.request.item) else { return }
        model.setAnimeUpscalingOverride(value)
        wake()
    }
}
