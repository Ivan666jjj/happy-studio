import Foundation

// MARK: - Flexible decoding helpers

private func flexString<K: CodingKey>(_ c: KeyedDecodingContainer<K>, _ key: K, default def: String = "") -> String {
    if let v = try? c.decode(String.self, forKey: key) { return v }
    if let v = try? c.decode(Int.self, forKey: key) { return String(v) }
    if let v = try? c.decode(Double.self, forKey: key) { return String(v) }
    return def
}

private func flexDouble<K: CodingKey>(_ c: KeyedDecodingContainer<K>, _ key: K, default def: Double = 0) -> Double {
    if let v = try? c.decode(Double.self, forKey: key) { return v }
    if let v = try? c.decode(Int.self, forKey: key) { return Double(v) }
    if let v = try? c.decode(String.self, forKey: key), let d = Double(v) { return d }
    return def
}

private func flexInt<K: CodingKey>(_ c: KeyedDecodingContainer<K>, _ key: K, default def: Int = 0) -> Int {
    if let v = try? c.decode(Int.self, forKey: key) { return v }
    if let v = try? c.decode(Double.self, forKey: key) { return Int(v.rounded()) }
    if let v = try? c.decode(String.self, forKey: key), let i = Int(v) { return i }
    return def
}

// MARK: - Story plan (Qwen output)

public struct CharacterPlan: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var appearance: String
    public var personality: String
    public var voice: String
    public var wardrobe: String

    public init(id: String = UUID().uuidString,
                name: String = "主角",
                appearance: String = "",
                personality: String = "",
                voice: String = "",
                wardrobe: String = "") {
        self.id = id
        self.name = name
        self.appearance = appearance
        self.personality = personality
        self.voice = voice
        self.wardrobe = wardrobe
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)).flatMap { $0.isEmpty ? nil : $0 } ?? UUID().uuidString
        name = flexString(c, .name, default: "主角")
        appearance = flexString(c, .appearance)
        personality = flexString(c, .personality)
        voice = flexString(c, .voice)
        wardrobe = flexString(c, .wardrobe)
    }
}

public struct ScenePlan: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var description: String
    public var imagePrompt: String

    public init(id: String = UUID().uuidString,
                name: String = "主场景",
                description: String = "",
                imagePrompt: String = "") {
        self.id = id
        self.name = name
        self.description = description
        self.imagePrompt = imagePrompt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)).flatMap { $0.isEmpty ? nil : $0 } ?? UUID().uuidString
        name = flexString(c, .name, default: "主场景")
        description = flexString(c, .description)
        imagePrompt = flexString(c, .imagePrompt)
    }
}

public struct ShotPlan: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var index: Int
    public var title: String
    public var duration: Double
    public var scene: String
    public var action: String
    public var camera: String
    public var dialogue: String
    public var imagePrompt: String
    public var videoPrompt: String
    public var characters: [String]

    public init(id: String = UUID().uuidString,
                index: Int = 0,
                title: String = "",
                duration: Double = 5,
                scene: String = "",
                action: String = "",
                camera: String = "",
                dialogue: String = "",
                imagePrompt: String = "",
                videoPrompt: String = "",
                characters: [String] = []) {
        self.id = id
        self.index = index
        self.title = title
        self.duration = duration
        self.scene = scene
        self.action = action
        self.camera = camera
        self.dialogue = dialogue
        self.imagePrompt = imagePrompt
        self.videoPrompt = videoPrompt
        self.characters = characters
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)).flatMap { $0.isEmpty ? nil : $0 } ?? UUID().uuidString
        index = flexInt(c, .index, default: 0)
        title = flexString(c, .title)
        duration = flexDouble(c, .duration, default: 5)
        scene = flexString(c, .scene)
        action = flexString(c, .action)
        camera = flexString(c, .camera)
        dialogue = flexString(c, .dialogue)
        imagePrompt = flexString(c, .imagePrompt)
        videoPrompt = flexString(c, .videoPrompt)
        characters = (try? c.decode([String].self, forKey: .characters)) ?? []
    }
}

public struct StoryPlan: Codable, Equatable, Sendable {
    public var title: String
    public var logline: String
    public var synopsis: String
    public var style: String
    public var scenes: [ScenePlan]
    public var characters: [CharacterPlan]
    public var shots: [ShotPlan]
    public var songTitle: String
    public var lyrics: String
    public var songPrompt: String

    public init(title: String = "",
                logline: String = "",
                synopsis: String = "",
                style: String = "",
                scenes: [ScenePlan] = [],
                characters: [CharacterPlan] = [],
                shots: [ShotPlan] = [],
                songTitle: String = "",
                lyrics: String = "",
                songPrompt: String = "") {
        self.title = title
        self.logline = logline
        self.synopsis = synopsis
        self.style = style
        self.scenes = scenes
        self.characters = characters
        self.shots = shots
        self.songTitle = songTitle
        self.lyrics = lyrics
        self.songPrompt = songPrompt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = flexString(c, .title)
        logline = flexString(c, .logline)
        synopsis = flexString(c, .synopsis)
        style = flexString(c, .style)
        scenes = (try? c.decode([ScenePlan].self, forKey: .scenes)) ?? []
        characters = (try? c.decode([CharacterPlan].self, forKey: .characters)) ?? []
        shots = (try? c.decode([ShotPlan].self, forKey: .shots)) ?? []
        songTitle = flexString(c, .songTitle)
        lyrics = flexString(c, .lyrics)
        songPrompt = flexString(c, .songPrompt)
    }

    public mutating func normalize(fallbackTitle: String, fallbackIdea: String) {
        if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { title = fallbackTitle }
        if songTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { songTitle = title }
        if characters.isEmpty {
            characters = [CharacterPlan(name: "主角", appearance: fallbackIdea, wardrobe: "与故事气质相符的服装")]
        }
        if shots.isEmpty {
            shots = [ShotPlan(index: 0, title: "主镜头", duration: 5, scene: fallbackIdea, action: "主角在画面中演唱", camera: "中景缓慢推近", imagePrompt: "\(fallbackIdea)，电影感光线，高清画面，无文字无水印", videoPrompt: "\(fallbackIdea)，镜头缓慢推近，自然光影，环境声细腻")]
        }
        for i in shots.indices {
            shots[i].index = i
            if shots[i].title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { shots[i].title = "镜头 \(i + 1)" }
            if shots[i].scene.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                shots[i].scene = characters.count > 1 ? "场景 \(i + 1)" : "主场景"
            }
            shots[i].duration = min(45, max(2, shots[i].duration == 0 ? 5 : shots[i].duration))
            if shots[i].imagePrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let parts = [shots[i].scene, shots[i].action, shots[i].camera, style, fallbackIdea]
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                shots[i].imagePrompt = (parts.isEmpty ? "电影感画面" : parts.joined(separator: "，")) + "，电影感构图，高清细节，画面无文字、无水印"
            }
            if shots[i].videoPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let parts = [shots[i].action, shots[i].camera, fallbackIdea]
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                shots[i].videoPrompt = (parts.isEmpty ? "电影感画面" : parts.joined(separator: "，")) + "，镜头自然连贯，光影柔和，环境声细腻，画面无文字、无水印"
            }
        }
        if scenes.isEmpty {
            var mapping: [String: String] = [:]
            var nextIndex = 1
            for i in shots.indices {
                let text = shots[i].scene.trimmingCharacters(in: .whitespacesAndNewlines)
                if let existing = mapping[text] {
                    shots[i].scene = existing
                    continue
                }
                let shortName: String
                if text.count <= 16 && !text.contains("，") && !text.contains("。") {
                    shortName = text
                } else {
                    shortName = "场景 \(nextIndex)"
                }
                nextIndex += 1
                mapping[text] = shortName
                scenes.append(ScenePlan(
                    name: shortName,
                    description: text,
                    imagePrompt: "\(text)，\(style.isEmpty ? "电影感画面" : style)，场景概念图，广角环境展示，光影氛围统一，高清细节，画面无文字、无水印"
                ))
                shots[i].scene = shortName
            }
            if scenes.isEmpty {
                scenes = [ScenePlan(name: "主场景", description: fallbackIdea, imagePrompt: "\(fallbackIdea)，\(style.isEmpty ? "电影感画面" : style)，场景概念图，无文字无水印")]
            }
        }
        if songPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            songPrompt = "\(style.isEmpty ? "华语流行" : style)，围绕「\(fallbackIdea)」创作一首完整歌曲，旋律抓耳，编曲层次清晰，人声自然，结尾干净收束。"
        }
    }
}

// MARK: - Project assets

public struct SongAsset: Codable, Equatable, Sendable {
    public var status: String = "idle" // idle / running / succeeded / failed
    public var taskId: String?
    public var audioPath: String?
    public var rawPath: String?
    public var title: String?
    public var prompt: String?
    public var lyrics: String?
    public var duration: Double?
    public var error: String?
    public var model: String?
    public var updatedAt: Date = Date()

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        status = flexString(c, .status, default: "idle")
        taskId = try? c.decodeIfPresent(String.self, forKey: .taskId)
        audioPath = try? c.decodeIfPresent(String.self, forKey: .audioPath)
        rawPath = try? c.decodeIfPresent(String.self, forKey: .rawPath)
        title = try? c.decodeIfPresent(String.self, forKey: .title)
        prompt = try? c.decodeIfPresent(String.self, forKey: .prompt)
        lyrics = try? c.decodeIfPresent(String.self, forKey: .lyrics)
        duration = try? c.decodeIfPresent(Double.self, forKey: .duration)
        error = try? c.decodeIfPresent(String.self, forKey: .error)
        model = try? c.decodeIfPresent(String.self, forKey: .model)
        updatedAt = (try? c.decode(Date.self, forKey: .updatedAt)) ?? Date()
    }
}

public struct ImageAsset: Codable, Identifiable, Equatable, Sendable {
    public var id: String = UUID().uuidString
    public var kind: String = "character" // character / keyframe
    public var name: String = ""
    public var prompt: String = ""
    public var referenceImageId: String?
    public var shotIndex: Int?
    public var path: String?
    public var status: String = "idle"
    public var model: String?
    public var error: String?
    public var updatedAt: Date = Date()

    public init(id: String = UUID().uuidString,
                kind: String = "character",
                name: String = "",
                prompt: String = "",
                referenceImageId: String? = nil,
                shotIndex: Int? = nil,
                path: String? = nil,
                status: String = "idle",
                model: String? = nil,
                error: String? = nil,
                updatedAt: Date = Date()) {
        self.id = id
        self.kind = kind
        self.name = name
        self.prompt = prompt
        self.referenceImageId = referenceImageId
        self.shotIndex = shotIndex
        self.path = path
        self.status = status
        self.model = model
        self.error = error
        self.updatedAt = updatedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)).flatMap { $0.isEmpty ? nil : $0 } ?? UUID().uuidString
        kind = flexString(c, .kind, default: "character")
        name = flexString(c, .name)
        prompt = flexString(c, .prompt)
        referenceImageId = try? c.decodeIfPresent(String.self, forKey: .referenceImageId)
        shotIndex = try? c.decodeIfPresent(Int.self, forKey: .shotIndex)
        path = try? c.decodeIfPresent(String.self, forKey: .path)
        status = flexString(c, .status, default: "idle")
        model = try? c.decodeIfPresent(String.self, forKey: .model)
        error = try? c.decodeIfPresent(String.self, forKey: .error)
        updatedAt = (try? c.decode(Date.self, forKey: .updatedAt)) ?? Date()
    }
}

public struct VideoAsset: Codable, Identifiable, Equatable, Sendable {
    public var id: String = UUID().uuidString
    public var shotIndex: Int = 0
    public var title: String = ""
    public var prompt: String = ""
    public var firstFrameImageId: String?
    public var mode: String = "firstFrame"   // firstFrame / firstLast / reference / edit / extend
    public var lastFrameImageId: String?
    public var sourceVideoURL: String?       // http(s) URL, oss:// URL, or "local:<videoID>"
    public var remoteURL: String?
    public var lastFramePath: String?        // tail frame returned by HappyWan (return_last_frame)
    public var useInFinal: Bool = true       // include in auto-assembled final cut
    public var firstFrameSource: String = "auto" // auto / keyframe / prevTail
    public var path: String?
    public var status: String = "idle"
    public var taskId: String?
    public var resolution: String?
    public var duration: Int?
    public var model: String?
    public var error: String?
    public var updatedAt: Date = Date()

    public init(id: String = UUID().uuidString,
                shotIndex: Int = 0,
                title: String = "",
                prompt: String = "",
                firstFrameImageId: String? = nil,
                mode: String = "firstFrame",
                lastFrameImageId: String? = nil,
                sourceVideoURL: String? = nil,
                remoteURL: String? = nil,
                lastFramePath: String? = nil,
                useInFinal: Bool = true,
                firstFrameSource: String = "auto",
                path: String? = nil,
                status: String = "idle",
                taskId: String? = nil,
                resolution: String? = nil,
                duration: Int? = nil,
                model: String? = nil,
                error: String? = nil,
                updatedAt: Date = Date()) {
        self.id = id
        self.shotIndex = shotIndex
        self.title = title
        self.prompt = prompt
        self.firstFrameImageId = firstFrameImageId
        self.mode = mode
        self.lastFrameImageId = lastFrameImageId
        self.sourceVideoURL = sourceVideoURL
        self.remoteURL = remoteURL
        self.lastFramePath = lastFramePath
        self.useInFinal = useInFinal
        self.firstFrameSource = firstFrameSource
        self.path = path
        self.status = status
        self.taskId = taskId
        self.resolution = resolution
        self.duration = duration
        self.model = model
        self.error = error
        self.updatedAt = updatedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)).flatMap { $0.isEmpty ? nil : $0 } ?? UUID().uuidString
        shotIndex = flexInt(c, .shotIndex, default: 0)
        title = flexString(c, .title)
        prompt = flexString(c, .prompt)
        firstFrameImageId = try? c.decodeIfPresent(String.self, forKey: .firstFrameImageId)
        mode = (try? c.decodeIfPresent(String.self, forKey: .mode)) ?? "firstFrame"
        lastFrameImageId = try? c.decodeIfPresent(String.self, forKey: .lastFrameImageId)
        sourceVideoURL = try? c.decodeIfPresent(String.self, forKey: .sourceVideoURL)
        remoteURL = try? c.decodeIfPresent(String.self, forKey: .remoteURL)
        lastFramePath = try? c.decodeIfPresent(String.self, forKey: .lastFramePath)
        useInFinal = (try? c.decodeIfPresent(Bool.self, forKey: .useInFinal)) ?? true
        firstFrameSource = (try? c.decodeIfPresent(String.self, forKey: .firstFrameSource)) ?? "auto"
        path = try? c.decodeIfPresent(String.self, forKey: .path)
        status = flexString(c, .status, default: "idle")
        taskId = try? c.decodeIfPresent(String.self, forKey: .taskId)
        resolution = try? c.decodeIfPresent(String.self, forKey: .resolution)
        duration = try? c.decodeIfPresent(Int.self, forKey: .duration)
        model = try? c.decodeIfPresent(String.self, forKey: .model)
        error = try? c.decodeIfPresent(String.self, forKey: .error)
        updatedAt = (try? c.decode(Date.self, forKey: .updatedAt)) ?? Date()
    }
}


public struct SceneAsset: Codable, Identifiable, Equatable, Sendable {
    public var id: String = UUID().uuidString
    public var name: String = ""
    public var prompt: String = ""
    public var path: String?
    public var status: String = "idle"
    public var model: String?
    public var error: String?
    public var updatedAt: Date = Date()

    public init(id: String = UUID().uuidString,
                name: String = "",
                prompt: String = "",
                path: String? = nil,
                status: String = "idle",
                model: String? = nil,
                error: String? = nil,
                updatedAt: Date = Date()) {
        self.id = id
        self.name = name
        self.prompt = prompt
        self.path = path
        self.status = status
        self.model = model
        self.error = error
        self.updatedAt = updatedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)).flatMap { $0.isEmpty ? nil : $0 } ?? UUID().uuidString
        name = flexString(c, .name)
        prompt = flexString(c, .prompt)
        path = try? c.decodeIfPresent(String.self, forKey: .path)
        status = flexString(c, .status, default: "idle")
        model = try? c.decodeIfPresent(String.self, forKey: .model)
        error = try? c.decodeIfPresent(String.self, forKey: .error)
        updatedAt = (try? c.decode(Date.self, forKey: .updatedAt)) ?? Date()
    }
}

public struct FilmAsset: Codable, Equatable, Sendable {
    public var status: String = "idle" // idle / running / succeeded / failed
    public var prompt: String = ""
    public var ratio: String = "16:9"
    public var duration: Int = 30
    public var resolution: String?
    public var path: String?
    public var lastFramePath: String?
    public var remoteURL: String?
    public var taskId: String?
    public var error: String?
    public var model: String?
    public var updatedAt: Date = Date()

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        status = flexString(c, .status, default: "idle")
        prompt = flexString(c, .prompt)
        ratio = flexString(c, .ratio, default: "16:9")
        duration = flexInt(c, .duration, default: 30)
        resolution = try? c.decodeIfPresent(String.self, forKey: .resolution)
        path = try? c.decodeIfPresent(String.self, forKey: .path)
        lastFramePath = try? c.decodeIfPresent(String.self, forKey: .lastFramePath)
        remoteURL = try? c.decodeIfPresent(String.self, forKey: .remoteURL)
        taskId = try? c.decodeIfPresent(String.self, forKey: .taskId)
        error = try? c.decodeIfPresent(String.self, forKey: .error)
        model = try? c.decodeIfPresent(String.self, forKey: .model)
        updatedAt = (try? c.decode(Date.self, forKey: .updatedAt)) ?? Date()
    }
}

public struct FinalCutAsset: Codable, Equatable, Sendable {
    public var status: String = "idle"
    public var path: String?
    public var error: String?
    public var clipCount: Int = 0
    public var duration: Double?
    public var usedSong: Bool = false
    public var transition: String = "fade"
    public var updatedAt: Date = Date()

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        status = flexString(c, .status, default: "idle")
        path = try? c.decodeIfPresent(String.self, forKey: .path)
        error = try? c.decodeIfPresent(String.self, forKey: .error)
        clipCount = flexInt(c, .clipCount, default: 0)
        duration = try? c.decodeIfPresent(Double.self, forKey: .duration)
        usedSong = (try? c.decodeIfPresent(Bool.self, forKey: .usedSong)) ?? false
        transition = flexString(c, .transition, default: "fade")
        updatedAt = (try? c.decode(Date.self, forKey: .updatedAt)) ?? Date()
    }
}

public struct StudioProject: Codable, Identifiable, Equatable, Sendable {
    public var id: String = UUID().uuidString
    public var title: String = "未命名项目"
    public var idea: String = ""
    public var style: String = ""
    public var createdAt: Date = Date()
    public var updatedAt: Date = Date()
    public var plan: StoryPlan?
    public var song: SongAsset?
    public var images: [ImageAsset] = []
    public var scenes: [SceneAsset] = []
    public var videos: [VideoAsset] = []
    public var film: FilmAsset?
    public var finalCut: FinalCutAsset?

    public init(id: String = UUID().uuidString,
                title: String = "未命名项目",
                idea: String = "",
                style: String = "",
                createdAt: Date = Date(),
                updatedAt: Date = Date(),
                plan: StoryPlan? = nil,
                song: SongAsset? = nil,
                images: [ImageAsset] = [],
                scenes: [SceneAsset] = [],
                videos: [VideoAsset] = [],
                film: FilmAsset? = nil,
                finalCut: FinalCutAsset? = nil) {
        self.id = id
        self.title = title
        self.idea = idea
        self.style = style
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.plan = plan
        self.song = song
        self.images = images
        self.scenes = scenes
        self.videos = videos
        self.film = film
        self.finalCut = finalCut
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)).flatMap { $0.isEmpty ? nil : $0 } ?? UUID().uuidString
        title = flexString(c, .title, default: "未命名项目")
        idea = flexString(c, .idea)
        style = flexString(c, .style)
        createdAt = (try? c.decode(Date.self, forKey: .createdAt)) ?? Date()
        updatedAt = (try? c.decode(Date.self, forKey: .updatedAt)) ?? Date()
        plan = try? c.decodeIfPresent(StoryPlan.self, forKey: .plan)
        song = try? c.decodeIfPresent(SongAsset.self, forKey: .song)
        images = (try? c.decode([ImageAsset].self, forKey: .images)) ?? []
        scenes = (try? c.decode([SceneAsset].self, forKey: .scenes)) ?? []
        videos = (try? c.decode([VideoAsset].self, forKey: .videos)) ?? []
        film = try? c.decodeIfPresent(FilmAsset.self, forKey: .film)
        finalCut = try? c.decodeIfPresent(FinalCutAsset.self, forKey: .finalCut)
    }

    public var characterImages: [ImageAsset] { images.filter { $0.kind == "character" } }
    public var keyframeImages: [ImageAsset] { images.filter { $0.kind == "keyframe" } }

    public func image(id: String?) -> ImageAsset? {
        guard let id else { return nil }
        return images.first { $0.id == id }
    }

    public func keyframe(forShot index: Int) -> ImageAsset? {
        images.first { $0.kind == "keyframe" && $0.shotIndex == index }
    }

    public func sceneAsset(named name: String) -> SceneAsset? {
        let target = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return scenes.first { $0.name == target } ?? scenes.first { !target.isEmpty && ($0.name.contains(target) || target.contains($0.name)) }
    }
}

// MARK: - App paths and JSON store

public struct AppPaths: Sendable {
    public let root: URL
    public let dataDir: URL
    public let projectsDir: URL
    public let projectsFile: URL
    public let settingsFile: URL

    public static func defaultRoot() -> URL {
        let env = ProcessInfo.processInfo.environment
        for key in ["HAPPYSTUDIO_DATA_ROOT", "XIAOHUAN_STUDIO_DATA_ROOT"] {
            if let custom = env[key]?.trimmingCharacters(in: .whitespacesAndNewlines), !custom.isEmpty {
                return URL(fileURLWithPath: custom, isDirectory: true)
            }
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
        return base.appendingPathComponent("HappyStudio", isDirectory: true)
    }

    public init(root: URL = AppPaths.defaultRoot()) {
        self.root = root
        self.dataDir = root.appendingPathComponent("studio-data", isDirectory: true)
        self.projectsDir = dataDir.appendingPathComponent("projects", isDirectory: true)
        self.projectsFile = dataDir.appendingPathComponent("projects.json", isDirectory: false)
        self.settingsFile = dataDir.appendingPathComponent("settings.json", isDirectory: false)
    }

    public func projectDir(_ id: String) -> URL {
        projectsDir.appendingPathComponent(id, isDirectory: true)
    }

    public func ensureDirectories() throws {
        try FileTools.ensureDirectory(root)
        try FileTools.ensureDirectory(dataDir)
        try FileTools.ensureDirectory(projectsDir)
    }
}

public enum JSONStore {
    public static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .millisecondsSince1970
        return encoder
    }

    public static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        return decoder
    }

    public static func read<T: Decodable>(_ type: T.Type, from url: URL, fallback: T) -> T {
        guard FileManager.default.fileExists(atPath: url.path) else { return fallback }
        do {
            let data = try Data(contentsOf: url)
            if data.isEmpty { return fallback }
            return try makeDecoder().decode(type, from: data)
        } catch {
            NSLog("HappyStudio: failed to read \(url.lastPathComponent): \(error.localizedDescription)")
            return fallback
        }
    }

    public static func write<T: Encodable>(_ value: T, to url: URL) throws {
        do {
            let data = try makeEncoder().encode(value)
            try FileTools.write(data, to: url)
        } catch let error as StudioError {
            throw error
        } catch {
            throw StudioError.io("无法写入 \(url.lastPathComponent)：\(error.localizedDescription)")
        }
    }
}
