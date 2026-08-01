import Foundation

enum CaptionLoader {
    static func load(videoId: String, api: any InvidiousAPIProtocol, captions: [Caption]) async -> [VTTCue] {
        guard !captions.isEmpty else { return [] }
        let preferredLang = AppSettings.shared.captionLanguage
        let target = captions.first(where: { $0.languageCode == preferredLang }) ?? captions.first
        guard let t = target else { return [] }
        if let vtt = await fetchVTT(videoId: videoId, api: api, caption: t) {
            return VTTParser.parse(vtt)
        }
        return []
    }

    private static func fetchVTT(videoId: String, api: any InvidiousAPIProtocol, caption: Caption) async -> String? {
        if !caption.url.isEmpty, let url = URL(string: caption.url) {
            if let (data, _) = try? await URLSession.shared.data(from: url) {
                return String(data: data, encoding: .utf8)
            }
        }
        return try? await api.captionWebVTT(id: videoId, label: caption.label)
    }
}
