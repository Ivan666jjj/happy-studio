import Foundation
import SwiftUI
import AppKit
import HappyStudioCore

@MainActor
final class StudioStore: ObservableObject {
    let paths: AppPaths

    @Published var projects: [StudioProject] = []
    @Published var settings: StudioSettings
    @Published var selectedProjectID: String?
    @Published var showSettings = false
    @Published var busy: [String: String] = [:]
    @Published var toast: String?
    @Published private(set) var keychainHasKey: Bool = false
    @Published private(set) var hasEnvKey: Bool = false
    @Published private(set) var keyRevision: Int = 0

    private var envKey: String?
    private var cachedKey: String?
    private var toastTask: Task<Void, Never>?
    private var fullPipelines: Set<String> = []

    init(paths: AppPaths = AppPaths()) {
        self.paths = paths
        try? paths.ensureDirectories()
        var loadedSettings = JSONStore.read(StudioSettings.self, from: paths.settingsFile, fallback: StudioSettings())
        loadedSettings.normalize()
        let migratedTextModel = loadedSettings.textModel == "qwen-plus"
        if migratedTextModel {
            loadedSettings.textModel = StudioSettings.defaultTextModel
        }
        self.settings = loadedSettings
        self.projects = JSONStore.read([StudioProject].self, from: paths.projectsFile, fallback: [])
        if migratedTextModel {
            try? JSONStore.write(loadedSettings, to: paths.settingsFile)
        }

        let env = ProcessInfo.processInfo.environment
        let rawKey = (env["HAPPYSTUDIO_API_KEY"] ?? env["HAPPYSHRIMP_API_KEY"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let key = rawKey.isEmpty ? nil : rawKey
        self.envKey = key
        self.hasEnvKey = key != nil
        self.keychainHasKey = KeychainService.hasKey()

        if self.projects.isEmpty {
            let starter = StudioProject(
                title: "夏夜天台",
                idea: "夏夜，校园天台，一个抱着木吉他的女孩对着城市霓虹唱歌；晚风、蝉鸣、暖色灯光，治愈系华语流行。",
                style: "暖色胶片 / 夜景霓虹 / 治愈系华语流行"
            )
            self.projects = [starter]
            self.selectedProjectID = starter.id
            saveProjects()
        } else {
            self.selectedProjectID = self.projects.first?.id
        }
        let initialPage = ProcessInfo.processInfo.environment["HAPPYSTUDIO_INITIAL_PAGE"]?.lowercased() ?? ""
        if initialPage == "home" { self.selectedProjectID = nil }
        if initialPage == "settings" { self.showSettings = true }
    }

    // MARK: - Key handling

    var effectiveKey: String? {
        if let envKey, !envKey.isEmpty { return envKey }
        if let cachedKey, !cachedKey.isEmpty { return cachedKey }
        if let stored = try? KeychainService.read(), !stored.isEmpty {
            cachedKey = stored
            return stored
        }
        return nil
    }

    var hasEffectiveKey: Bool { effectiveKey != nil }

    var keySourceLabel: String {
        if hasEnvKey { return "环境变量" }
        if keychainHasKey { return "系统钥匙串" }
        return "未连接"
    }

    func saveAPIKey(_ raw: String) throws {
        try KeychainService.save(raw)
        cachedKey = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        keychainHasKey = true
        keyRevision += 1
    }

    func clearAPIKey() throws {
        try KeychainService.delete()
        cachedKey = nil
        keychainHasKey = false
        keyRevision += 1
    }

    private func makeClient() throws -> BailianClient {
        guard let key = effectiveKey, !key.isEmpty else {
            throw StudioError.validation("还没有百炼 API Key。请点左下角「设置」粘贴并保存（或带 HAPPYSTUDIO_API_KEY 环境变量启动）。")
        }
        return BailianClient(apiKey: key, settings: settings)
    }

    // MARK: - Settings & projects

    func saveSettings(_ new: StudioSettings) {
        var s = new
        s.normalize()
        settings = s
        do {
            try JSONStore.write(s, to: paths.settingsFile)
            toast("设置已保存")
        } catch {
            toast("设置保存失败：\(error.localizedDescription)")
        }
    }

    func toast(_ text: String) {
        toast = text
        toastTask?.cancel()
        toastTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 3_800_000_000)
            if !Task.isCancelled { self.toast = nil }
        }
    }

    func project(_ id: String?) -> StudioProject? {
        guard let id else { return nil }
        return projects.first { $0.id == id }
    }

    func mutate(_ id: String, _ transform: (inout StudioProject) -> Void) {
        guard let idx = projects.firstIndex(where: { $0.id == id }) else { return }
        transform(&projects[idx])
        projects[idx].updatedAt = Date()
        saveProjects()
    }

    func saveProjects() {
        do {
            try JSONStore.write(projects, to: paths.projectsFile)
        } catch {
            NSLog("HappyStudio: save projects failed: \(error.localizedDescription)")
        }
    }

    @discardableResult
    func createProject(title: String, idea: String, style: String) -> StudioProject {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let p = StudioProject(
            title: cleanTitle.isEmpty ? "未命名项目" : cleanTitle,
            idea: idea.trimmingCharacters(in: .whitespacesAndNewlines),
            style: style.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        projects.insert(p, at: 0)
        selectedProjectID = p.id
        showSettings = false
        saveProjects()
        return p
    }

    func deleteProject(_ id: String) {
        projects.removeAll { $0.id == id }
        if selectedProjectID == id { selectedProjectID = projects.first?.id }
        saveProjects()
    }

    func selectProject(_ id: String) {
        selectedProjectID = id
        showSettings = false
    }

    func openSettings() { showSettings = true }
    func closeSettings() { showSettings = false }

    func isBusy(_ id: String) -> Bool { busy[id] != nil }
    func isWorking(_ id: String) -> Bool { busy[id] != nil || fullPipelines.contains(id) }
    func busyText(_ id: String) -> String { busy[id] ?? "" }

    // MARK: - Bindings

    func projectBinding<T>(_ id: String, _ keyPath: WritableKeyPath<StudioProject, T>, default def: T) -> Binding<T> {
        Binding(
            get: { [weak self] in self?.project(id)?[keyPath: keyPath] ?? def },
            set: { [weak self] newValue in self?.mutate(id) { $0[keyPath: keyPath] = newValue } }
        )
    }

    func planBinding<T>(_ projectID: String, _ keyPath: WritableKeyPath<StoryPlan, T>, default def: T) -> Binding<T> {
        Binding(
            get: { [weak self] in self?.project(projectID)?.plan?[keyPath: keyPath] ?? def },
            set: { [weak self] newValue in self?.mutate(projectID) { $0.plan?[keyPath: keyPath] = newValue } }
        )
    }

    func shotBinding(_ projectID: String, shotIndex: Int, _ keyPath: WritableKeyPath<ShotPlan, String>) -> Binding<String> {
        Binding(
            get: { [weak self] in
                self?.project(projectID)?.plan?.shots.first(where: { $0.index == shotIndex })?[keyPath: keyPath] ?? ""
            },
            set: { [weak self] newValue in
                self?.mutate(projectID) { p in
                    guard let idx = p.plan?.shots.firstIndex(where: { $0.index == shotIndex }) else { return }
                    p.plan?.shots[idx][keyPath: keyPath] = newValue
                    if keyPath == \ShotPlan.videoPrompt, let vi = p.videos.firstIndex(where: { $0.shotIndex == shotIndex }) {
                        p.videos[vi].prompt = newValue
                    }
                    if keyPath == \ShotPlan.imagePrompt, let ii = p.images.firstIndex(where: { $0.kind == "keyframe" && $0.shotIndex == shotIndex }) {
                        p.images[ii].prompt = newValue
                    }
                }
            }
        )
    }

    func imageBinding(_ projectID: String, imageID: String, _ keyPath: WritableKeyPath<ImageAsset, String>) -> Binding<String> {
        Binding(
            get: { [weak self] in self?.project(projectID)?.images.first(where: { $0.id == imageID })?[keyPath: keyPath] ?? "" },
            set: { [weak self] newValue in
                self?.mutate(projectID) { p in
                    if let i = p.images.firstIndex(where: { $0.id == imageID }) {
                        p.images[i][keyPath: keyPath] = newValue
                    }
                }
            }
        )
    }

    func videoBinding(_ projectID: String, videoID: String, _ keyPath: WritableKeyPath<VideoAsset, String>) -> Binding<String> {
        Binding(
            get: { [weak self] in self?.project(projectID)?.videos.first(where: { $0.id == videoID })?[keyPath: keyPath] ?? "" },
            set: { [weak self] newValue in
                self?.mutate(projectID) { p in
                    if let i = p.videos.firstIndex(where: { $0.id == videoID }) {
                        p.videos[i][keyPath: keyPath] = newValue
                    }
                }
            }
        )
    }

    // MARK: - Prompt helpers

    nonisolated func characterPrompt(_ c: CharacterPlan, style: String) -> String {
        "\(c.name)，\(c.appearance)。\(c.wardrobe)。角色定妆照，正面半身，柔和棚拍光，纯净浅色背景，高细节写实电影质感，画面无文字、无水印。视觉风格：\(style)"
    }

    nonisolated func keyframePrompt(_ shot: ShotPlan, style: String) -> String {
        "\(shot.imagePrompt.trimmingCharacters(in: .whitespacesAndNewlines))。保持参考图中角色的面部与服装一致，\(style)。电影感构图，高清细节，画面无文字、无水印。"
    }

    nonisolated func videoPrompt(_ shot: ShotPlan) -> String {
        "\(shot.videoPrompt.trimmingCharacters(in: .whitespacesAndNewlines))。以首帧为起点自然展开，镜头运动连贯，角色面部与服装保持一致，环境声与画面匹配，画面无文字、无水印。"
    }

    // MARK: - Stage 1: script / storyboard / lyrics (Qwen)

    func runScript(_ projectID: String) async {
        guard let project = project(projectID), !isBusy(projectID) else { return }
        busy[projectID] = "Qwen 正在写剧本、分镜与歌词…"
        defer { busy[projectID] = nil }
        do {
            let client = try makeClient()
            let plan = try await client.generateStoryPlan(title: project.title, idea: project.idea, style: project.style)
            mutate(projectID) { p in
                p.plan = plan
                let chars: [ImageAsset] = plan.characters.map { c in
                    ImageAsset(kind: "character", name: c.name, prompt: self.characterPrompt(c, style: plan.style))
                }
                let firstCharID = chars.first?.id
                let keyframes: [ImageAsset] = plan.shots.map { shot in
                    ImageAsset(
                        kind: "keyframe",
                        name: "镜头 \(shot.index + 1) · \(shot.title)",
                        prompt: self.keyframePrompt(shot, style: plan.style),
                        referenceImageId: firstCharID,
                        shotIndex: shot.index
                    )
                }
                p.images = chars + keyframes
                p.scenes = plan.scenes.map { sc in
                    SceneAsset(name: sc.name, prompt: self.scenePrompt(sc, style: plan.style))
                }
                p.videos = plan.shots.map { shot in
                    VideoAsset(shotIndex: shot.index, title: "镜头 \(shot.index + 1) · \(shot.title)", prompt: self.videoPrompt(shot))
                }
                let filmBuilt = FilmPromptBuilder.build(
                    shots: plan.shots,
                    style: plan.style,
                    maxDuration: 45,
                    songTitle: plan.songTitle,
                    hasAudioReference: true,
                    hasImageReference: true
                )
                var film = FilmAsset()
                film.prompt = filmBuilt.prompt
                film.duration = filmBuilt.duration
                film.ratio = "16:9"
                film.status = "idle"
                p.film = film
                p.finalCut = p.finalCut ?? FinalCutAsset()
                var song = p.song ?? SongAsset()
                song.status = "idle"
                song.title = plan.songTitle
                song.prompt = plan.songPrompt
                song.lyrics = plan.lyrics
                song.error = nil
                p.song = song
            }
            toast("剧本、分镜与歌词已生成")
        } catch {
            toast("剧本生成失败：\(error.localizedDescription)")
        }
    }

    // MARK: - Stage 2: song (HappyShrimp)

    func runSong(_ projectID: String) async {
        guard let project = project(projectID), !isBusy(projectID) else { return }
        let plan = project.plan
        let title = (plan?.songTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? plan!.songTitle : project.title)
        let prompt: String
        if let p = plan?.songPrompt, !p.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            prompt = p
        } else {
            prompt = "\(project.style.isEmpty ? "华语流行" : project.style)，围绕「\(project.idea)」创作一首完整歌曲，旋律抓耳，编曲层次清晰，人声自然，结尾干净收束。"
        }
        let lyrics = plan?.lyrics ?? ""
        busy[projectID] = "HappyShrimp 正在写歌…"
        defer { busy[projectID] = nil }
        do {
            let client = try makeClient()
            let dir = paths.projectDir(projectID)
            try FileTools.ensureDirectory(dir)
            let mp3 = dir.appendingPathComponent("song.mp3")
            let wav = dir.appendingPathComponent("song.wav")
            mutate(projectID) { p in
                var s = p.song ?? SongAsset()
                s.status = "running"
                s.title = title
                s.prompt = prompt
                s.lyrics = lyrics
                s.error = nil
                s.model = "happyshrimp-2.0"
                s.updatedAt = Date()
                p.song = s
            }
            let result = try await client.generateSong(
                title: title,
                prompt: prompt,
                lyrics: lyrics,
                mp3Destination: mp3,
                wavDestination: wav
            )
            let wavExists = FileManager.default.fileExists(atPath: wav.path)
            mutate(projectID) { p in
                var s = p.song ?? SongAsset()
                s.status = "succeeded"
                s.taskId = result.taskId
                s.audioPath = mp3.path
                s.rawPath = wavExists ? wav.path : nil
                s.duration = result.duration
                s.title = result.title ?? title
                s.lyrics = result.lyrics ?? lyrics
                s.error = nil
                s.updatedAt = Date()
                p.song = s
            }
            toast("主题曲已生成并下载")
        } catch {
            mutate(projectID) { p in
                var s = p.song ?? SongAsset()
                s.status = "failed"
                s.error = error.localizedDescription
                s.updatedAt = Date()
                p.song = s
            }
            toast("写歌失败：\(error.localizedDescription)")
        }
    }

    // MARK: - Stage 3: character & keyframe images (Qwen-Image)

    func runImage(_ projectID: String, imageID: String) async {
        guard let project = project(projectID), !isBusy(projectID),
              let image = project.images.first(where: { $0.id == imageID }) else { return }
        busy[projectID] = image.kind == "character" ? "Qwen-Image 正在绘制角色定妆…" : "Qwen-Image 正在绘制关键帧…"
        defer { busy[projectID] = nil }
        do {
            try await generateImageAsset(projectID, imageID: imageID)
            toast(image.kind == "character" ? "角色定妆已生成" : "关键帧已生成")
        } catch {
            toast("图像生成失败：\(error.localizedDescription)")
        }
    }

    /// Core single-image generation without touching `busy`; reused by single runs and concurrent batches.
    private func generateImageAsset(_ projectID: String, imageID: String) async throws {
        guard let project = project(projectID),
              let image = project.images.first(where: { $0.id == imageID }) else { return }
        let client = try makeClient()
        let dir = paths.projectDir(projectID)
        try FileTools.ensureDirectory(dir)
        let dest = dir.appendingPathComponent("\(image.kind)_\(String(image.id.prefix(8))).png")
        mutate(projectID) { p in
            if let i = p.images.firstIndex(where: { $0.id == imageID }) {
                p.images[i].status = "running"
                p.images[i].error = nil
                p.images[i].model = self.settings.imageModel
                p.images[i].updatedAt = Date()
            }
        }
        do {
            var refURLs: [String] = []
            var finalPrompt = image.prompt
            if image.kind == "keyframe" {
                var refs: [(name: String, url: String)] = []
                let shot = project.plan?.shots.first(where: { $0.index == (image.shotIndex ?? -1) })
                let charNames: [String] = {
                    if let shot, !shot.characters.isEmpty { return shot.characters }
                    return (project.plan?.characters ?? []).map { $0.name }
                }()
                for name in charNames {
                    if let cimg = project.characterImages.first(where: { $0.name == name && $0.path != nil }), let pth = cimg.path {
                        let u = URL(fileURLWithPath: pth)
                        if let d = FileTools.data(at: u) {
                            refs.append((name: "角色「\(name)」定妆", url: FileTools.dataURL(for: d, mime: FileTools.mimeType(for: u))))
                        }
                    }
                }
                if refs.isEmpty, let refID = image.referenceImageId, let ref = project.images.first(where: { $0.id == refID }), let rp = ref.path {
                    let u = URL(fileURLWithPath: rp)
                    if let d = FileTools.data(at: u) {
                        refs.append((name: "角色「\(ref.name)」定妆", url: FileTools.dataURL(for: d, mime: FileTools.mimeType(for: u))))
                    }
                }
                if let shot, let scene = project.sceneAsset(named: shot.scene), let sp = scene.path {
                    let u = URL(fileURLWithPath: sp)
                    if let d = FileTools.data(at: u) {
                        refs.append((name: "场景「\(scene.name)」概念图", url: FileTools.dataURL(for: d, mime: FileTools.mimeType(for: u))))
                    }
                }
                let maxRefs = settings.imageModel.contains("3.0") ? 3 : 10
                let chosen = Array(refs.prefix(maxRefs))
                refURLs = chosen.map { $0.url }
                if !chosen.isEmpty && !finalPrompt.contains("参考图") {
                    let mapping = chosen.enumerated().map { "参考图\($0.offset + 1)＝\($0.element.name)" }.joined(separator: "，")
                    finalPrompt = "\(mapping)。严格保持每个角色的面部、发型与服装与各自参考图一致，场景光线与氛围与场景概念图一致。\n" + finalPrompt
                }
            }
            let result = try await client.generateImage(
                prompt: finalPrompt,
                referenceImageDataURLs: refURLs,
                size: "1024*1024",
                destination: dest
            )
            mutate(projectID) { p in
                if let i = p.images.firstIndex(where: { $0.id == imageID }) {
                    p.images[i].path = dest.path
                    p.images[i].status = "succeeded"
                    p.images[i].model = result.model
                    p.images[i].error = nil
                    p.images[i].updatedAt = Date()
                }
            }
        } catch {
            mutate(projectID) { p in
                if let i = p.images.firstIndex(where: { $0.id == imageID }) {
                    p.images[i].status = "failed"
                    p.images[i].error = error.localizedDescription
                    p.images[i].updatedAt = Date()
                }
            }
            throw error
        }
    }

    // MARK: - Stage 4: shot video (HappyWan: first frame / first-last / reference / edit / extend)

    func runVideo(_ projectID: String, videoID: String) async {
        guard let project = project(projectID), !isBusy(projectID),
              let video = project.videos.first(where: { $0.id == videoID }) else { return }
        let mode = video.mode.isEmpty ? "firstFrame" : video.mode
        let modeLabel: String
        switch mode {
        case "firstLast": modeLabel = "首尾帧"
        case "reference": modeLabel = "全模态参考"
        case "edit": modeLabel = "视频编辑"
        case "extend": modeLabel = "视频延长"
        default: modeLabel = "首帧"
        }
        busy[projectID] = "HappyWan 正在处理（\(modeLabel) · \(settings.videoResolution)）…"
        defer { busy[projectID] = nil }
        do {
            let client = try makeClient()
            let dir = paths.projectDir(projectID)
            try FileTools.ensureDirectory(dir)
            let dest = dir.appendingPathComponent("shot\(video.shotIndex + 1)_\(mode)_\(String(video.id.prefix(8))).mp4")
            mutate(projectID) { p in
                if let i = p.videos.firstIndex(where: { $0.id == videoID }) {
                    p.videos[i].status = "running"
                    p.videos[i].error = nil
                    p.videos[i].resolution = self.settings.videoResolution
                    p.videos[i].model = self.settings.videoModel
                    p.videos[i].updatedAt = Date()
                }
            }

            func dataURL(for image: ImageAsset) -> String? {
                guard let path = image.path, let data = FileTools.data(at: URL(fileURLWithPath: path)) else { return nil }
                let url = URL(fileURLWithPath: path)
                return FileTools.dataURL(for: data, mime: FileTools.mimeType(for: url))
            }

            var media: [WanMediaItem] = []
            var taskType = "auto"
            var ratio = "16:9"
            var prompt = video.prompt
            var duration: Int? = settings.videoDuration
            var ffImageID: String?
            var lastImageID: String? = video.lastFrameImageId
            var usedPrevTail = false

            switch mode {
            case "firstLast":
                guard let first = project.keyframe(forShot: video.shotIndex), let fURL = dataURL(for: first) else {
                    throw StudioError.validation("首尾帧模式需要先生成该镜头的关键帧（作为首帧）。")
                }
                guard let lastID = video.lastFrameImageId,
                      let last = project.images.first(where: { $0.id == lastID }),
                      let lURL = dataURL(for: last) else {
                    throw StudioError.validation("请先选择尾帧图片（关键帧或角色定妆均可）。")
                }
                media = [WanMediaItem(type: "first_frame", url: fURL), WanMediaItem(type: "last_frame", url: lURL)]
                ffImageID = first.id
                lastImageID = last.id
                ratio = "adaptive"
                if !prompt.contains("首帧") && !prompt.contains("尾帧") {
                    prompt += " 画面从首帧自然过渡到尾帧，动作与运镜连贯。"
                }

            case "reference":
                taskType = "reference"
                let shot = project.plan?.shots.first(where: { $0.index == video.shotIndex })
                var refItems: [(name: String, path: String)] = []
                let castNames: [String] = {
                    if let shot, !shot.characters.isEmpty { return shot.characters }
                    return (project.plan?.characters ?? []).map { $0.name }
                }()
                for name in castNames where refItems.count < 6 {
                    if let cimg = project.characterImages.first(where: { $0.name == name && $0.path != nil }), let pth = cimg.path {
                        refItems.append((name: "\(name)（角色定妆）", path: pth))
                    }
                }
                if let shot, let scene = project.sceneAsset(named: shot.scene), let sp = scene.path, refItems.count < 6 {
                    refItems.append((name: "\(scene.name)（场景概念图）", path: sp))
                }
                if let kf = project.keyframe(forShot: video.shotIndex), let kp = kf.path, refItems.count < 6 {
                    refItems.append((name: "\(kf.name)（关键帧）", path: kp))
                }
                for img in project.keyframeImages where img.shotIndex != video.shotIndex && refItems.count < 6 && img.path != nil {
                    refItems.append((name: "\(img.name)（关键帧）", path: img.path!))
                }
                var legend: [String] = []
                for item in refItems {
                    let u = URL(fileURLWithPath: item.path)
                    if let data = FileTools.data(at: u) {
                        media.append(WanMediaItem(type: "reference_image", url: FileTools.dataURL(for: data, mime: FileTools.mimeType(for: u))))
                        legend.append("@图\(media.filter { $0.type == "reference_image" }.count)=\(item.name)")
                    }
                }
                if let song = project.song, let audioPath = song.audioPath ?? song.rawPath, FileManager.default.fileExists(atPath: audioPath) {
                    let aURL = URL(fileURLWithPath: audioPath)
                    if let data = FileTools.data(at: aURL), data.count <= 14_000_000 {
                        media.append(WanMediaItem(type: "reference_audio", url: FileTools.dataURL(for: data, mime: FileTools.mimeType(for: aURL))))
                        legend.append("@音频1=主题曲《\(song.title ?? "主题曲")》")
                    }
                }
                guard !media.isEmpty else {
                    throw StudioError.validation("参考模式需要至少一张已生成的图片（定妆或关键帧）或一首主题曲。")
                }
                ratio = "16:9"
                if !prompt.contains("@图") && !prompt.contains("@音频") {
                    prompt = "参考素材：" + legend.joined(separator: "，") + "。请保持参考图中的角色外观、服装与画面风格一致。\n" + prompt
                }

            case "edit", "extend":
                taskType = mode
                var source = (video.sourceVideoURL ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if source.isEmpty, let fallback = project.videos.first(where: { $0.id != video.id && $0.remoteURL != nil }), let r = fallback.remoteURL {
                    source = r
                }
                guard !source.isEmpty else {
                    throw StudioError.validation("\(mode == "edit" ? "视频编辑" : "视频延长")需要源视频：请选择本项目已生成的镜头（自动上传临时空间），或粘贴公网视频 URL。")
                }
                if source.hasPrefix("local:") {
                    let srcID = String(source.dropFirst("local:".count))
                    guard let srcVideo = project.videos.first(where: { $0.id == srcID }),
                          let p = srcVideo.path, FileManager.default.fileExists(atPath: p) else {
                        throw StudioError.validation("找不到本地源视频文件，请先生成该镜头。")
                    }
                    let srcURL = URL(fileURLWithPath: p)
                    guard let data = FileTools.data(at: srcURL) else { throw StudioError.validation("无法读取本地源视频。") }
                    busy[projectID] = "正在上传源视频到临时空间（48 小时有效）…"
                    source = try await client.uploadTemporaryFile(data: data, filename: srcURL.lastPathComponent, model: settings.videoModel)
                    busy[projectID] = "HappyWan 正在处理（\(modeLabel) · \(settings.videoResolution)）…"
                }
                media = [WanMediaItem(type: "reference_video", url: source)]
                if mode == "edit" {
                    let shot = project.plan?.shots.first(where: { $0.index == video.shotIndex })
                    var castNames: [String] = []
                    if let shot, !shot.characters.isEmpty { castNames = shot.characters } else { castNames = (project.plan?.characters ?? []).map { $0.name } }
                    var legend: [String] = []
                    for name in castNames.prefix(3) {
                        if let cimg = project.characterImages.first(where: { $0.name == name && $0.path != nil }), let cp = cimg.path {
                            let u = URL(fileURLWithPath: cp)
                            if let data = FileTools.data(at: u) {
                                media.append(WanMediaItem(type: "reference_image", url: FileTools.dataURL(for: data, mime: FileTools.mimeType(for: u))))
                                legend.append("@图\(media.filter { $0.type == "reference_image" }.count)=\(name)（角色定妆）")
                            }
                        }
                    }
                    if !legend.isEmpty && !prompt.contains("@图") {
                        prompt = "角色参考：" + legend.joined(separator: "，") + "。修改时保持这些角色的面部与身份一致。\n" + prompt
                    }
                }
                ratio = "adaptive"
                duration = -1
                if mode == "edit" && prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    throw StudioError.validation("请填写编辑意图，例如：把人物服装换成红色外套。")
                }
                if mode == "extend" && !prompt.contains("延长") {
                    prompt = "将视频1向后延长：" + prompt
                }

            default:
                let sourcePref = video.firstFrameSource.isEmpty ? "auto" : video.firstFrameSource
                var prevTailPath: String? = nil
                if video.shotIndex > 0 {
                    let prevs = project.videos.filter { $0.shotIndex == video.shotIndex - 1 && $0.lastFramePath != nil }
                    let cand = prevs.first(where: { $0.mode == "firstFrame" && FileManager.default.fileExists(atPath: $0.lastFramePath ?? "") })
                        ?? prevs.first(where: { FileManager.default.fileExists(atPath: $0.lastFramePath ?? "") })
                    if let pth = cand?.lastFramePath, FileManager.default.fileExists(atPath: pth) { prevTailPath = pth }
                }
                if sourcePref == "prevTail" && prevTailPath == nil {
                    throw StudioError.validation("首帧来源选了「上一镜尾帧」，但上一镜还没有尾帧。请先生成上一镜（默认会返回尾帧）。")
                }
                let keyframe = project.keyframe(forShot: video.shotIndex)
                var usedTail = false
                if (sourcePref == "auto" || sourcePref == "prevTail"), let pt = prevTailPath {
                    let ptURL = URL(fileURLWithPath: pt)
                    if let data = FileTools.data(at: ptURL) {
                        media = [WanMediaItem(type: "first_frame", url: FileTools.dataURL(for: data, mime: "image/jpeg"))]
                        usedPrevTail = true
                        usedTail = true
                        ratio = "adaptive"
                    }
                }
                if !usedTail, (sourcePref == "auto" || sourcePref == "keyframe"), let keyframe, let url = dataURL(for: keyframe) {
                    media = [WanMediaItem(type: "first_frame", url: url)]
                    ffImageID = keyframe.id
                    ratio = "adaptive"
                } else if !usedTail {
                    ratio = "16:9"
                }
                if usedPrevTail && !prompt.contains("延续上一镜") {
                    prompt += " 延续上一镜结尾的人物位置、服装与光线，动作自然接续。"
                }
            }

            let finalPrompt = prompt
            let wantLastFrame = (taskType == "auto" || taskType == "reference")
            let lastDest: URL? = wantLastFrame ? dir.appendingPathComponent("shot\(video.shotIndex + 1)_last_\(String(video.id.prefix(8))).jpg") : nil
            let result = try await client.generateVideo(
                prompt: finalPrompt,
                media: media,
                taskType: taskType,
                ratio: ratio,
                duration: duration,
                resolution: settings.videoResolution,
                returnLastFrame: wantLastFrame,
                lastFrameDestination: lastDest,
                destination: dest
            )
            mutate(projectID) { p in
                if let i = p.videos.firstIndex(where: { $0.id == videoID }) {
                    p.videos[i].path = dest.path
                    p.videos[i].status = "succeeded"
                    p.videos[i].taskId = result.taskId
                    p.videos[i].error = nil
                    p.videos[i].resolution = result.resolution
                    if let d = result.duration { p.videos[i].duration = Int(d.rounded()) }
                    p.videos[i].firstFrameImageId = ffImageID
                    p.videos[i].lastFrameImageId = lastImageID
                    p.videos[i].remoteURL = result.remoteURL
                    p.videos[i].lastFramePath = result.lastFramePath
                    p.videos[i].prompt = finalPrompt
                    p.videos[i].updatedAt = Date()
                }
            }
            toast("\(modeLabel)已完成并下载")
        } catch {
            mutate(projectID) { p in
                if let i = p.videos.firstIndex(where: { $0.id == videoID }) {
                    p.videos[i].status = "failed"
                    p.videos[i].error = error.localizedDescription
                    p.videos[i].updatedAt = Date()
                }
            }
            toast("视频生成失败：\(error.localizedDescription)")
        }
    }

    // MARK: - Scene concept image (Qwen-Image)

    nonisolated func scenePrompt(_ scene: ScenePlan, style: String) -> String {
        let base = scene.imagePrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        let desc = scene.description.trimmingCharacters(in: .whitespacesAndNewlines)
        if base.isEmpty {
            return "\(desc.isEmpty ? scene.name : desc)，\(style)，场景概念图，广角环境展示，光影氛围统一，高清细节，画面无文字、无水印"
        }
        return base.contains("无水印") ? base : base + "，画面无文字、无水印"
    }

    func runScene(_ projectID: String, sceneID: String) async {
        guard let project = project(projectID), !isBusy(projectID),
              project.scenes.contains(where: { $0.id == sceneID }) else { return }
        busy[projectID] = "Qwen-Image 正在绘制场景概念图…"
        defer { busy[projectID] = nil }
        do {
            try await generateSceneAsset(projectID, sceneID: sceneID)
            toast("场景概念图已生成")
        } catch {
            toast("场景图生成失败：\(error.localizedDescription)")
        }
    }

    private func generateSceneAsset(_ projectID: String, sceneID: String) async throws {
        guard let project = project(projectID),
              let scene = project.scenes.first(where: { $0.id == sceneID }) else { return }
        let client = try makeClient()
        let dir = paths.projectDir(projectID)
        try FileTools.ensureDirectory(dir)
        let dest = dir.appendingPathComponent("scene_\(String(scene.id.prefix(8))).png")
        mutate(projectID) { p in
            if let i = p.scenes.firstIndex(where: { $0.id == sceneID }) {
                p.scenes[i].status = "running"
                p.scenes[i].error = nil
                p.scenes[i].model = self.settings.imageModel
                p.scenes[i].updatedAt = Date()
            }
        }
        do {
            let result = try await client.generateImage(prompt: scene.prompt, size: "1024*1024", destination: dest)
            mutate(projectID) { p in
                if let i = p.scenes.firstIndex(where: { $0.id == sceneID }) {
                    p.scenes[i].path = dest.path
                    p.scenes[i].status = "succeeded"
                    p.scenes[i].model = result.model
                    p.scenes[i].error = nil
                    p.scenes[i].updatedAt = Date()
                }
            }
        } catch {
            mutate(projectID) { p in
                if let i = p.scenes.firstIndex(where: { $0.id == sceneID }) {
                    p.scenes[i].status = "failed"
                    p.scenes[i].error = error.localizedDescription
                    p.scenes[i].updatedAt = Date()
                }
            }
            throw error
        }
    }

    private enum ImageJob {
        case image(String)
        case scene(String)
    }

    private func isAssetDone(_ status: String, path: String?) -> Bool {
        guard status == "succeeded", let path, !path.isEmpty else { return false }
        return FileManager.default.fileExists(atPath: path)
    }

    /// Generate all missing character art, scene concept images and keyframes.
    /// Wave 1 (characters + scenes) runs concurrently, then wave 2 (keyframes, which reference them) runs concurrently.
    @discardableResult
    func runAllImages(_ projectID: String) async -> Bool {
        guard let p = project(projectID), !isBusy(projectID) else { return false }
        busy[projectID] = "Qwen-Image 准备并发生成全部图片…"
        defer { busy[projectID] = nil }

        let wave1: [ImageJob] = p.characterImages
            .filter { !isAssetDone($0.status, path: $0.path) }
            .map { ImageJob.image($0.id) }
            + p.scenes
            .filter { !isAssetDone($0.status, path: $0.path) }
            .map { ImageJob.scene($0.id) }
        await runImageJobs(projectID, jobs: wave1, label: "角色定妆 / 场景")

        guard let afterWave1 = project(projectID) else { return false }
        let wave1OK = afterWave1.characterImages.allSatisfy { isAssetDone($0.status, path: $0.path) }
            && afterWave1.scenes.allSatisfy { isAssetDone($0.status, path: $0.path) }
        guard wave1OK else {
            toast("部分角色定妆 / 场景图生成失败，请到「美术」页重试")
            return false
        }

        let wave2: [ImageJob] = (project(projectID)?.keyframeImages ?? [])
            .filter { !isAssetDone($0.status, path: $0.path) }
            .map { ImageJob.image($0.id) }
        await runImageJobs(projectID, jobs: wave2, label: "分镜关键帧")

        guard let after = project(projectID) else { return false }
        let allImagesDone = (after.characterImages + after.keyframeImages).allSatisfy { isAssetDone($0.status, path: $0.path) }
        let allScenesDone = after.scenes.allSatisfy { isAssetDone($0.status, path: $0.path) }
        let ok = allImagesDone && allScenesDone
        toast(ok
              ? "全部图片已生成（定妆 \(after.characterImages.count) · 场景 \(after.scenes.count) · 关键帧 \(after.keyframeImages.count)）"
              : "部分图片生成失败，请到「美术」页查看并重试")
        return ok
    }

    private func runImageJobs(_ projectID: String, jobs: [ImageJob], label: String) async {
        guard !jobs.isEmpty else { return }
        let limit = max(1, min(8, settings.imageConcurrency))
        let total = jobs.count
        var completed = 0
        var failed = 0
        busy[projectID] = "\(label) 并发绘制 0/\(total)（\(limit) 路）…"
        await withTaskGroup(of: Bool.self) { group in
            var next = 0
            var active = 0
            while next < total || active > 0 {
                while active < limit && next < total {
                    let job = jobs[next]
                    next += 1
                    active += 1
                    group.addTask { [weak self] in
                        guard let self else { return false }
                        do {
                            switch job {
                            case .image(let id):
                                try await self.generateImageAsset(projectID, imageID: id)
                            case .scene(let id):
                                try await self.generateSceneAsset(projectID, sceneID: id)
                            }
                            return true
                        } catch {
                            return false
                        }
                    }
                }
                if let ok = await group.next() {
                    active -= 1
                    completed += 1
                    if !ok { failed += 1 }
                    busy[projectID] = "\(label) 并发绘制 \(completed)/\(total)（成功 \(completed - failed)）…"
                }
            }
        }
    }

    func sceneBinding(_ projectID: String, sceneID: String, _ keyPath: WritableKeyPath<SceneAsset, String>) -> Binding<String> {
        Binding(
            get: { [weak self] in self?.project(projectID)?.scenes.first(where: { $0.id == sceneID })?[keyPath: keyPath] ?? "" },
            set: { [weak self] v in
                self?.mutate(projectID) { p in
                    if let i = p.scenes.firstIndex(where: { $0.id == sceneID }) { p.scenes[i][keyPath: keyPath] = v }
                }
            }
        )
    }

    func shotCharactersBinding(_ projectID: String, shotIndex: Int) -> Binding<String> {
        Binding(
            get: { [weak self] in
                self?.project(projectID)?.plan?.shots.first(where: { $0.index == shotIndex })?.characters.joined(separator: "、") ?? ""
            },
            set: { [weak self] val in
                let names = val.split(whereSeparator: { $0 == "、" || $0 == "," || $0 == "，" || $0 == " " || $0 == "/" })
                    .map { String($0).trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty }
                self?.mutate(projectID) { p in
                    if let idx = p.plan?.shots.firstIndex(where: { $0.index == shotIndex }) {
                        p.plan?.shots[idx].characters = names
                    }
                }
            }
        )
    }

    // MARK: - Sequential tail-frame relay (all shots in order)

    func runSequentialShots(_ projectID: String, regenerate: Bool = false) async {
        guard let p0 = project(projectID), p0.plan != nil, !isBusy(projectID) else { return }
        let shotIndices = (p0.plan?.shots ?? []).map { $0.index }.sorted()
        for idx in shotIndices {
            guard let p = project(projectID) else { return }
            guard let video = p.videos.first(where: { $0.shotIndex == idx && $0.mode == "firstFrame" })
                ?? p.videos.first(where: { $0.shotIndex == idx && $0.mode != "edit" && $0.mode != "extend" }) else { continue }
            if !regenerate, video.status == "succeeded", let path = video.path, FileManager.default.fileExists(atPath: path) { continue }
            await runVideo(projectID, videoID: video.id)
            guard let after = project(projectID), let updated = after.videos.first(where: { $0.id == video.id }), updated.status == "succeeded" else { return }
        }
        toast("全部镜头已按顺序生成完成（尾帧自动接力到下一镜）")
    }

    // MARK: - Whole film (HappyWan multi-shot one-shot, up to 45s)

    func runFilm(_ projectID: String) async {
        guard let project = project(projectID), let plan = project.plan, !isBusy(projectID) else { return }
        busy[projectID] = "HappyWan 正在一次生成整片（\(settings.videoResolution) · \(project.film?.duration ?? 30)s 多镜头）…"
        defer { busy[projectID] = nil }
        do {
            let client = try makeClient()
            let dir = paths.projectDir(projectID)
            try FileTools.ensureDirectory(dir)
            var film = project.film ?? FilmAsset()
            if film.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let built = FilmPromptBuilder.build(shots: plan.shots, style: plan.style, maxDuration: 45, songTitle: plan.songTitle, hasAudioReference: true, hasImageReference: true)
                film.prompt = built.prompt
                film.duration = built.duration
            }
            film.ratio = ["16:9", "9:16", "1:1", "4:3", "3:4"].contains(film.ratio) ? film.ratio : "16:9"
            film.duration = min(45, max(2, film.duration))
            film.status = "running"
            film.error = nil
            film.model = settings.videoModel
            film.resolution = settings.videoResolution
            film.updatedAt = Date()
            mutate(projectID) { p in p.film = film }

            var media: [WanMediaItem] = []
            var legend: [String] = []
            var imgIndex = 0
            for img in project.characterImages where img.path != nil && imgIndex < 3 {
                let url = URL(fileURLWithPath: img.path!)
                if let data = FileTools.data(at: url) {
                    media.append(WanMediaItem(type: "reference_image", url: FileTools.dataURL(for: data, mime: FileTools.mimeType(for: url))))
                    imgIndex += 1
                    legend.append("@图\(imgIndex)=\(img.name)（角色定妆）")
                }
            }
            for scene in project.scenes where scene.path != nil && imgIndex < 5 {
                let url = URL(fileURLWithPath: scene.path!)
                if let data = FileTools.data(at: url) {
                    media.append(WanMediaItem(type: "reference_image", url: FileTools.dataURL(for: data, mime: FileTools.mimeType(for: url))))
                    imgIndex += 1
                    legend.append("@图\(imgIndex)=\(scene.name)（场景概念图）")
                }
            }
            for img in project.keyframeImages where img.path != nil && imgIndex < 6 {
                let url = URL(fileURLWithPath: img.path!)
                if let data = FileTools.data(at: url) {
                    media.append(WanMediaItem(type: "reference_image", url: FileTools.dataURL(for: data, mime: FileTools.mimeType(for: url))))
                    imgIndex += 1
                    legend.append("@图\(imgIndex)=\(img.name)（关键帧）")
                }
            }
            if let song = project.song, let aPath = song.audioPath ?? song.rawPath, FileManager.default.fileExists(atPath: aPath),
               let dur = song.duration, dur > 0, dur <= 45 {
                let aURL = URL(fileURLWithPath: aPath)
                if let data = FileTools.data(at: aURL), data.count <= 14_000_000 {
                    media.append(WanMediaItem(type: "reference_audio", url: FileTools.dataURL(for: data, mime: FileTools.mimeType(for: aURL))))
                    legend.append("@音频1=主题曲《\(song.title ?? plan.songTitle)》")
                }
            }
            var prompt = film.prompt
            if !legend.isEmpty && !prompt.contains("@图") && !prompt.contains("@音频") {
                prompt = "参考素材：" + legend.joined(separator: "，") + "。\n\n" + prompt
            }
            film.prompt = prompt
            mutate(projectID) { p in p.film = film }

            let dest = dir.appendingPathComponent("film_\(String(UUID().uuidString.prefix(8))).mp4")
            let result = try await client.generateVideo(
                prompt: prompt,
                media: media,
                taskType: "reference",
                ratio: film.ratio,
                duration: film.duration,
                resolution: settings.videoResolution,
                destination: dest,
                pollInterval: 8,
                maxWait: 1800
            )
            mutate(projectID) { p in
                var f = p.film ?? film
                f.status = "succeeded"
                f.path = dest.path
                f.taskId = result.taskId
                f.remoteURL = result.remoteURL
                f.error = nil
                f.lastFramePath = result.lastFramePath
                f.resolution = result.resolution ?? self.settings.videoResolution
                f.updatedAt = Date()
                p.film = f
            }
            toast("整片已生成（\(film.duration)s 多镜头）")
        } catch {
            mutate(projectID) { p in
                var f = p.film ?? FilmAsset()
                f.status = "failed"
                f.error = error.localizedDescription
                f.updatedAt = Date()
                p.film = f
            }
            toast("整片生成失败：\(error.localizedDescription)")
        }
    }

    // MARK: - Local final cut assembly (ffmpeg)

    func assembleFinal(_ projectID: String, useSong: Bool, transition: String) async {
        guard let project = project(projectID), !isBusy(projectID) else { return }
        busy[projectID] = "正在本地合成成片（ffmpeg）…"
        defer { busy[projectID] = nil }
        do {
            let selected: [VideoAsset] = project.videos.enumerated().filter { _, v in
                v.status == "succeeded" && v.useInFinal && v.path != nil && FileManager.default.fileExists(atPath: v.path ?? "") && v.mode != "edit" && v.mode != "extend"
            }
            .sorted { a, b in
                if a.element.shotIndex != b.element.shotIndex { return a.element.shotIndex < b.element.shotIndex }
                return a.offset < b.offset
            }
            .map { $0.element }
            guard !selected.isEmpty else {
                throw StudioError.validation("没有纳入成片的镜头。请先生成镜头视频，并确认镜头卡片右上角「纳入成片」已勾选（视频编辑/延长默认不计入）。")
            }
            let clips = selected.map { v -> AssemblyClip in
                AssemblyClip(url: URL(fileURLWithPath: v.path!), duration: v.duration.map { Double($0) })
            }
            var audioURL: URL? = nil
            if useSong, let song = project.song, let aPath = song.audioPath ?? song.rawPath, FileManager.default.fileExists(atPath: aPath) {
                audioURL = URL(fileURLWithPath: aPath)
            }
            let dir = paths.projectDir(projectID)
            try FileTools.ensureDirectory(dir)
            let out = dir.appendingPathComponent("final.mp4")
            let opts = AssemblyOptions(
                clips: clips,
                audioURL: audioURL,
                outputURL: out,
                width: 1280,
                height: 720,
                fps: 24,
                transition: transition,
                fadeDuration: 0.3,
                loopAudio: true
            )
            mutate(projectID) { p in
                var fc = p.finalCut ?? FinalCutAsset()
                fc.status = "running"
                fc.error = nil
                fc.usedSong = audioURL != nil
                fc.transition = transition
                fc.clipCount = clips.count
                fc.updatedAt = Date()
                p.finalCut = fc
            }
            let result = try await Task.detached(priority: .userInitiated) {
                try MediaAssembler.assemble(opts)
            }.value
            mutate(projectID) { p in
                var fc = p.finalCut ?? FinalCutAsset()
                fc.status = "succeeded"
                fc.path = result.path.path
                fc.duration = result.duration
                fc.clipCount = result.clipCount
                fc.error = nil
                fc.updatedAt = Date()
                p.finalCut = fc
            }
            toast("成片合成完成：\(String(format: "%.1f", result.duration)) 秒 · \(result.clipCount) 镜")
        } catch {
            mutate(projectID) { p in
                var fc = p.finalCut ?? FinalCutAsset()
                fc.status = "failed"
                fc.error = error.localizedDescription
                fc.updatedAt = Date()
                p.finalCut = fc
            }
            toast("成片合成失败：\(error.localizedDescription)")
        }
    }

    // MARK: - Extra bindings / helpers

    func filmBinding<T>(_ projectID: String, _ keyPath: WritableKeyPath<FilmAsset, T>, default def: T) -> Binding<T> {
        Binding(
            get: { [weak self] in
                guard let self, let f = self.project(projectID)?.film else { return def }
                return f[keyPath: keyPath]
            },
            set: { [weak self] v in
                self?.mutate(projectID) { p in
                    var f = p.film ?? FilmAsset()
                    f[keyPath: keyPath] = v
                    p.film = f
                }
            }
        )
    }

    func videoBoolBinding(_ projectID: String, videoID: String, _ keyPath: WritableKeyPath<VideoAsset, Bool>) -> Binding<Bool> {
        Binding(
            get: { [weak self] in self?.project(projectID)?.videos.first(where: { $0.id == videoID })?[keyPath: keyPath] ?? true },
            set: { [weak self] v in
                self?.mutate(projectID) { p in
                    if let i = p.videos.firstIndex(where: { $0.id == videoID }) { p.videos[i][keyPath: keyPath] = v }
                }
            }
        )
    }

    func previousTailPath(_ projectID: String, shotIndex: Int) -> String? {
        guard let p = project(projectID), shotIndex > 0 else { return nil }
        let prevs = p.videos.filter { $0.shotIndex == shotIndex - 1 && $0.lastFramePath != nil }
        let cand = prevs.first(where: { $0.mode == "firstFrame" }) ?? prevs.first
        if let path = cand?.lastFramePath, FileManager.default.fileExists(atPath: path) { return path }
        return nil
    }

    // MARK: - Custom local imports (character/scene/keyframe images & song audio)

    private static func writePNG(from url: URL, to dest: URL) throws {
        guard let nsImage = NSImage(contentsOf: url),
              let cg = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            throw StudioError.validation("无法读取图片：\(url.lastPathComponent)（支持 PNG / JPG / HEIC 等常见格式）")
        }
        let rep = NSBitmapImageRep(cgImage: cg)
        guard let data = rep.representation(using: .png, properties: [:]) else {
            throw StudioError.io("图片转换 PNG 失败")
        }
        try FileManager.default.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: dest, options: .atomic)
    }

    func importImage(_ projectID: String, imageID: String, from url: URL) async {
        guard let project = project(projectID), !isBusy(projectID),
              let image = project.images.first(where: { $0.id == imageID }) else { return }
        let didStart = url.startAccessingSecurityScopedResource()
        defer { if didStart { url.stopAccessingSecurityScopedResource() } }
        busy[projectID] = "正在导入自定义图片…"
        defer { busy[projectID] = nil }
        do {
            let dir = paths.projectDir(projectID)
            try FileTools.ensureDirectory(dir)
            let dest = dir.appendingPathComponent("\(image.kind)_\(String(image.id.prefix(8)))_import.png")
            try Self.writePNG(from: url, to: dest)
            mutate(projectID) { p in
                if let i = p.images.firstIndex(where: { $0.id == imageID }) {
                    p.images[i].path = dest.path
                    p.images[i].status = "succeeded"
                    p.images[i].model = "本地导入"
                    p.images[i].error = nil
                    p.images[i].updatedAt = Date()
                }
            }
            toast(image.kind == "character" ? "已导入自定义角色定妆图" : "已导入自定义关键帧")
        } catch {
            toast("导入图片失败：\(error.localizedDescription)")
        }
    }

    func importSceneImage(_ projectID: String, sceneID: String, from url: URL) async {
        guard let project = project(projectID), !isBusy(projectID),
              let scene = project.scenes.first(where: { $0.id == sceneID }) else { return }
        let didStart = url.startAccessingSecurityScopedResource()
        defer { if didStart { url.stopAccessingSecurityScopedResource() } }
        busy[projectID] = "正在导入自定义场景图…"
        defer { busy[projectID] = nil }
        do {
            let dir = paths.projectDir(projectID)
            try FileTools.ensureDirectory(dir)
            let dest = dir.appendingPathComponent("scene_\(String(scene.id.prefix(8)))_import.png")
            try Self.writePNG(from: url, to: dest)
            mutate(projectID) { p in
                if let i = p.scenes.firstIndex(where: { $0.id == sceneID }) {
                    p.scenes[i].path = dest.path
                    p.scenes[i].status = "succeeded"
                    p.scenes[i].model = "本地导入"
                    p.scenes[i].error = nil
                    p.scenes[i].updatedAt = Date()
                }
            }
            toast("已导入自定义场景图")
        } catch {
            toast("导入场景图失败：\(error.localizedDescription)")
        }
    }

    func importSong(_ projectID: String, from url: URL) async {
        guard project(projectID) != nil, !isBusy(projectID) else { return }
        let didStart = url.startAccessingSecurityScopedResource()
        defer { if didStart { url.stopAccessingSecurityScopedResource() } }
        busy[projectID] = "正在导入歌曲（转码为 MP3）…"
        defer { busy[projectID] = nil }
        do {
            let dir = paths.projectDir(projectID)
            try FileTools.ensureDirectory(dir)
            let mp3 = dir.appendingPathComponent("song.mp3")
            let src = url
            try await Task.detached(priority: .userInitiated) {
                try MediaAssembler.transcodeAudioToMP3(source: src, destination: mp3)
            }.value
            let duration = MediaAssembler.probeDuration(path: mp3.path) ?? 0
            let title = url.deletingPathExtension().lastPathComponent
            mutate(projectID) { p in
                var s = p.song ?? SongAsset()
                s.status = "succeeded"
                s.taskId = nil
                s.audioPath = mp3.path
                s.rawPath = nil
                s.title = title
                s.duration = duration
                s.model = "本地导入"
                s.error = nil
                s.updatedAt = Date()
                if s.prompt == nil || s.prompt?.isEmpty == true {
                    s.prompt = "本地导入歌曲《\(title)》"
                }
                if s.lyrics == nil { s.lyrics = p.plan?.lyrics }
                p.song = s
                if p.plan != nil { p.plan?.songTitle = title }
            }
            toast("已导入歌曲《\(title)》")
        } catch {
            toast("导入歌曲失败：\(error.localizedDescription)")
        }
    }

    // MARK: - Full one-click pipeline (all assets, all shots, final cut)

    func runFullPipeline(_ projectID: String) async {
        guard let p = project(projectID), !isBusy(projectID), !fullPipelines.contains(projectID) else { return }
        fullPipelines.insert(projectID)
        defer { fullPipelines.remove(projectID) }

        if p.plan == nil {
            await runScript(projectID)
            guard project(projectID)?.plan != nil else {
                toast("全流程中止：剧本生成失败")
                return
            }
        }

        let existingSong = project(projectID)?.song
        if let song = existingSong, song.status == "succeeded",
           let ap = song.audioPath, !ap.isEmpty, FileManager.default.fileExists(atPath: ap) {
            // Reuse an already generated theme song.
        } else {
            await runSong(projectID)
            guard let song = project(projectID)?.song, song.status == "succeeded" else {
                toast("全流程中止：主题曲生成失败")
                return
            }
        }

        let imagesOK = await runAllImages(projectID)
        guard imagesOK else {
            toast("全流程中止：部分图片生成失败，请到「美术」页重试")
            return
        }

        await runSequentialShots(projectID, regenerate: false)
        guard let afterShots = project(projectID) else { return }
        let shotVideos = (afterShots.plan?.shots ?? []).compactMap { shot in
            afterShots.videos.first(where: { $0.shotIndex == shot.index && $0.mode == "firstFrame" })
                ?? afterShots.videos.first(where: { $0.shotIndex == shot.index && $0.mode != "edit" && $0.mode != "extend" })
        }
        let allShotsOK = !shotVideos.isEmpty && shotVideos.allSatisfy { isAssetDone($0.status, path: $0.path) }
        guard allShotsOK else {
            toast("全流程中止：部分镜头生成失败，可到「镜头」页重试")
            return
        }

        await assembleFinal(projectID, useSong: true, transition: "fade")
        if project(projectID)?.finalCut?.status == "succeeded" {
            toast("全流程完成：全部图片、全部镜头与成片已生成")
        }
    }

    // MARK: - Quick pipeline (first character + first shot)

    func runQuickPipeline(_ projectID: String) async {
        guard let p = project(projectID), !isBusy(projectID) else { return }
        if p.plan == nil {
            await runScript(projectID)
            guard project(projectID)?.plan != nil else { return }
        }
        await runSong(projectID)
        guard let afterSong = project(projectID), afterSong.song?.status == "succeeded" else { return }
        if let char = afterSong.characterImages.first, char.status != "succeeded" {
            await runImage(projectID, imageID: char.id)
        }
        if let afterScene = project(projectID), let scene = afterScene.scenes.first, scene.status != "succeeded" {
            await runScene(projectID, sceneID: scene.id)
        }
        guard let afterChar = project(projectID), let kf = afterChar.keyframeImages.first, kf.status != "succeeded" else { return }
        await runImage(projectID, imageID: kf.id)
        guard let afterKf = project(projectID), let v = afterKf.videos.first, v.status != "succeeded" else { return }
        await runVideo(projectID, videoID: v.id)
    }
}
