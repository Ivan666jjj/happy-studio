import Foundation

public struct StudioSettings: Codable, Equatable, Sendable {
    public var workspaceId: String
    public var musicBaseUrl: String
    public var videoBaseUrl: String
    public var textBaseUrl: String
    public var textModel: String
    public var imageBaseUrl: String
    public var imageModel: String
    public var videoModel: String
    public var videoResolution: String
    public var videoDuration: Int
    public var imageConcurrency: Int
    public var watermark: Bool

    public static let defaultMusicBaseUrl = "https://cn-beijing.maas.qianwenaiapi.com"
    public static let defaultVideoBaseUrl = "https://cn-beijing.maas.qianwenaiapi.com"
    public static let defaultTextBaseUrl = "https://dashscope.aliyuncs.com/compatible-mode/v1"
    public static let defaultTextModel = "qwen3.8-flash"
    public static let defaultImageBaseUrl = "https://dashscope.aliyuncs.com/api/v1"
    public static let defaultImageModel = "qwen-image-2.1-turbo"
    public static let defaultVideoModel = "happywan"
    public static let defaultVideoResolution = "480P"
    public static let defaultVideoDuration = 5
    public static let defaultImageConcurrency = 4

    public init(workspaceId: String = "",
                musicBaseUrl: String = StudioSettings.defaultMusicBaseUrl,
                videoBaseUrl: String = StudioSettings.defaultVideoBaseUrl,
                textBaseUrl: String = StudioSettings.defaultTextBaseUrl,
                textModel: String = StudioSettings.defaultTextModel,
                imageBaseUrl: String = StudioSettings.defaultImageBaseUrl,
                imageModel: String = StudioSettings.defaultImageModel,
                videoModel: String = StudioSettings.defaultVideoModel,
                videoResolution: String = StudioSettings.defaultVideoResolution,
                videoDuration: Int = StudioSettings.defaultVideoDuration,
                imageConcurrency: Int = StudioSettings.defaultImageConcurrency,
                watermark: Bool = true) {
        self.workspaceId = workspaceId
        self.musicBaseUrl = musicBaseUrl
        self.videoBaseUrl = videoBaseUrl
        self.textBaseUrl = textBaseUrl
        self.textModel = textModel
        self.imageBaseUrl = imageBaseUrl
        self.imageModel = imageModel
        self.videoModel = videoModel
        self.videoResolution = videoResolution
        self.videoDuration = videoDuration
        self.imageConcurrency = imageConcurrency
        self.watermark = watermark
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        workspaceId = (try? c.decode(String.self, forKey: .workspaceId)) ?? ""
        musicBaseUrl = (try? c.decode(String.self, forKey: .musicBaseUrl)) ?? StudioSettings.defaultMusicBaseUrl
        videoBaseUrl = (try? c.decode(String.self, forKey: .videoBaseUrl)) ?? StudioSettings.defaultVideoBaseUrl
        textBaseUrl = (try? c.decode(String.self, forKey: .textBaseUrl)) ?? StudioSettings.defaultTextBaseUrl
        textModel = (try? c.decode(String.self, forKey: .textModel)) ?? StudioSettings.defaultTextModel
        imageBaseUrl = (try? c.decode(String.self, forKey: .imageBaseUrl)) ?? StudioSettings.defaultImageBaseUrl
        imageModel = (try? c.decode(String.self, forKey: .imageModel)) ?? StudioSettings.defaultImageModel
        videoModel = (try? c.decode(String.self, forKey: .videoModel)) ?? StudioSettings.defaultVideoModel
        videoResolution = (try? c.decode(String.self, forKey: .videoResolution)) ?? StudioSettings.defaultVideoResolution
        videoDuration = (try? c.decode(Int.self, forKey: .videoDuration)) ?? StudioSettings.defaultVideoDuration
        imageConcurrency = (try? c.decode(Int.self, forKey: .imageConcurrency)) ?? StudioSettings.defaultImageConcurrency
        watermark = (try? c.decode(Bool.self, forKey: .watermark)) ?? true
        normalize()
    }

    public mutating func normalize() {
        workspaceId = workspaceId.trimmingCharacters(in: .whitespacesAndNewlines)
        musicBaseUrl = StudioSettings.clean(musicBaseUrl, fallback: StudioSettings.defaultMusicBaseUrl)
        videoBaseUrl = StudioSettings.clean(videoBaseUrl, fallback: StudioSettings.defaultVideoBaseUrl)
        textBaseUrl = StudioSettings.clean(textBaseUrl, fallback: StudioSettings.defaultTextBaseUrl)
        imageBaseUrl = StudioSettings.clean(imageBaseUrl, fallback: StudioSettings.defaultImageBaseUrl)
        textModel = textModel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? StudioSettings.defaultTextModel : textModel.trimmingCharacters(in: .whitespacesAndNewlines)
        imageModel = imageModel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? StudioSettings.defaultImageModel : imageModel.trimmingCharacters(in: .whitespacesAndNewlines)
        videoModel = videoModel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? StudioSettings.defaultVideoModel : videoModel.trimmingCharacters(in: .whitespacesAndNewlines)
        let allowedResolution = ["480P", "720P", "1080P", "4K"]
        let upper = videoResolution.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        videoResolution = allowedResolution.contains(upper) ? upper : StudioSettings.defaultVideoResolution
        videoDuration = min(45, max(2, videoDuration))
        imageConcurrency = min(8, max(1, imageConcurrency))
    }

    private static func clean(_ raw: String, fallback: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { return fallback }
        while s.hasSuffix("/") { s.removeLast() }
        return s
    }

    public var resolvedMusicBaseUrl: String {
        let s = musicBaseUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        if !s.isEmpty { return StudioSettings.clean(s, fallback: StudioSettings.defaultMusicBaseUrl) }
        if let ws = workspaceHost, !ws.isEmpty { return "https://\(ws)" }
        return StudioSettings.defaultMusicBaseUrl
    }

    /// HappyWan only accepts the workspace domain in some regions; the qianwenaiapi.com domain is verified to work for Beijing as well.
    public var resolvedVideoBaseUrl: String {
        let s = videoBaseUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        if !s.isEmpty && s != StudioSettings.defaultVideoBaseUrl {
            return StudioSettings.clean(s, fallback: StudioSettings.defaultVideoBaseUrl)
        }
        if let ws = workspaceHost, !ws.isEmpty { return "https://\(ws)" }
        return StudioSettings.defaultVideoBaseUrl
    }

    public var resolvedImageBaseUrl: String {
        StudioSettings.clean(imageBaseUrl, fallback: StudioSettings.defaultImageBaseUrl)
    }

    private var workspaceHost: String? {
        let ws = workspaceId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !ws.isEmpty else { return nil }
        return "\(ws).cn-beijing.maas.aliyuncs.com"
    }
}
