import XCTest
@testable import HappyStudioCore

final class HappyStudioCoreTests: XCTestCase {
    func testSettingsDefaultsAndNormalization() {
        var s = StudioSettings()
        s.musicBaseUrl = "https://example.com///"
        s.videoResolution = "720p"
        s.videoDuration = 99
        s.normalize()
        XCTAssertEqual(s.musicBaseUrl, "https://example.com")
        XCTAssertEqual(s.videoResolution, "720P")
        XCTAssertEqual(s.videoDuration, 45)
        XCTAssertEqual(s.resolvedMusicBaseUrl, "https://example.com")
        XCTAssertEqual(StudioSettings.defaultTextModel, "qwen3.8-flash")
        XCTAssertEqual(StudioSettings.defaultImageModel, "qwen-image-2.1-turbo")
        XCTAssertEqual(StudioSettings.defaultVideoModel, "happywan")
        XCTAssertEqual(StudioSettings.defaultImageConcurrency, 4)
        var c = StudioSettings()
        XCTAssertEqual(c.imageConcurrency, 4)
        c.imageConcurrency = 99
        c.normalize()
        XCTAssertEqual(c.imageConcurrency, 8)
        c.imageConcurrency = 0
        c.normalize()
        XCTAssertEqual(c.imageConcurrency, 1)
    }

    func testWorkspaceResolutionForVideo() {
        var s = StudioSettings()
        s.workspaceId = "llm-test123"
        s.normalize()
        XCTAssertEqual(s.resolvedVideoBaseUrl, "https://llm-test123.cn-beijing.maas.aliyuncs.com")

        var custom = StudioSettings()
        custom.workspaceId = "llm-test123"
        custom.videoBaseUrl = "https://custom.example.com/"
        custom.normalize()
        XCTAssertEqual(custom.resolvedVideoBaseUrl, "https://custom.example.com")
    }

    func testStoryPlanParserHandlesCodeFenceAndProse() throws {
        let raw = """
        好的，这是方案：
        ```json
        {
          "title": "测试短片",
          "logline": "一句话",
          "synopsis": "梗概",
          "style": "暖色胶片",
          "characters": [{"name": "小雨", "appearance": "短发女孩", "personality": "安静", "voice": "清澈", "wardrobe": "白衬衫"}],
          "shots": [
            {"index": 0, "title": "开场", "duration": 8, "scene": "天台", "action": "弹吉他", "camera": "推近", "dialogue": "", "imagePrompt": "女孩在天台弹吉他", "videoPrompt": "镜头缓慢推近"},
            {"index": 1, "title": "远景", "duration": "9", "scene": "城市", "action": "望向霓虹", "camera": "拉远", "dialogue": "", "imagePrompt": "城市霓虹", "videoPrompt": "镜头拉远"}
          ],
          "songTitle": "夏夜",
          "lyrics": "[Verse] 晚风轻轻吹",
          "songPrompt": "治愈系华语流行，木吉他"
        }
        ```
        希望有帮助。
        """
        let plan = try XCTUnwrap(StoryPlanParser.parse(raw, fallbackTitle: "备用名", fallbackIdea: "备用想法"))
        XCTAssertEqual(plan.title, "测试短片")
        XCTAssertEqual(plan.characters.count, 1)
        XCTAssertEqual(plan.characters.first?.name, "小雨")
        XCTAssertEqual(plan.shots.count, 2)
        XCTAssertEqual(plan.shots[1].duration, 9)
        XCTAssertEqual(plan.shots.map { $0.index }, [0, 1])
        XCTAssertEqual(plan.songTitle, "夏夜")
        XCTAssertEqual(plan.songPrompt, "治愈系华语流行，木吉他")
    }

    func testStoryPlanNormalizeFillsDefaults() {
        var plan = StoryPlan()
        plan.shots = [ShotPlan(index: 7, title: "", duration: 0, imagePrompt: "", videoPrompt: "")]
        plan.characters = []
        plan.normalize(fallbackTitle: "备用", fallbackIdea: "夏夜天台")
        XCTAssertEqual(plan.title, "备用")
        XCTAssertEqual(plan.songTitle, "备用")
        XCTAssertEqual(plan.characters.count, 1)
        XCTAssertEqual(plan.shots.count, 1)
        XCTAssertEqual(plan.shots[0].index, 0)
        XCTAssertEqual(plan.shots[0].duration, 5)
        XCTAssertFalse(plan.shots[0].imagePrompt.isEmpty)
        XCTAssertFalse(plan.shots[0].videoPrompt.isEmpty)
        XCTAssertFalse(plan.songPrompt.isEmpty)
    }

    func testProjectRoundTripAndKeyframeLookup() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("happy-studio-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileTools.ensureDirectory(dir)

        let char = ImageAsset(kind: "character", name: "主角", prompt: "定妆")
        let kf = ImageAsset(kind: "keyframe", name: "镜头 1 · 开场", prompt: "关键帧", referenceImageId: char.id, shotIndex: 0)
        let project = StudioProject(
            title: "测试项目",
            idea: "夏夜天台",
            style: "暖色胶片",
            plan: StoryPlan(title: "测试", songTitle: "夏夜", lyrics: "歌词", songPrompt: "提示词"),
            song: SongAsset(),
            images: [char, kf],
            videos: [VideoAsset(shotIndex: 0, title: "镜头 1", prompt: "视频")]
        )
        let file = dir.appendingPathComponent("projects.json")
        try JSONStore.write([project], to: file)
        let loaded = JSONStore.read([StudioProject].self, from: file, fallback: [])
        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded[0].title, "测试项目")
        XCTAssertEqual(loaded[0].plan?.songTitle, "夏夜")
        XCTAssertEqual(loaded[0].keyframe(forShot: 0)?.id, kf.id)
        XCTAssertNil(loaded[0].keyframe(forShot: 1))
        XCTAssertEqual(loaded[0].videos.first?.shotIndex, 0)
    }

    func testDataURLFormat() {
        let url = FileTools.dataURL(for: Data([0x89, 0x50]), mime: "image/png")
        XCTAssertTrue(url.hasPrefix("data:image/png;base64,"))
    }

    func testFilmPromptBuilderTimestampsAndClamp() {
        let shots = [
            ShotPlan(index: 0, title: "天台入口", duration: 8, videoPrompt: "推门而入"),
            ShotPlan(index: 1, title: "霓虹剪影", duration: 9, videoPrompt: "城市霓虹"),
            ShotPlan(index: 2, title: "特写", duration: 9, videoPrompt: "近景演唱"),
            ShotPlan(index: 3, title: "风与歌", duration: 9, videoPrompt: "风吹发丝")
        ]
        let full = FilmPromptBuilder.build(shots: shots, style: "暖色胶片", maxDuration: 45, songTitle: "未寄出的夏夜", hasAudioReference: true, hasImageReference: true, referenceLegend: "@图1=林小满")
        XCTAssertEqual(full.duration, 35)
        XCTAssertEqual(full.includedShots, 4)
        XCTAssertTrue(full.prompt.contains("0–8s"))
        XCTAssertTrue(full.prompt.contains("8–17s"))
        XCTAssertTrue(full.prompt.contains("@图1=林小满"))
        XCTAssertTrue(full.prompt.contains("主题曲《未寄出的夏夜》"))

        let clamped = FilmPromptBuilder.build(shots: shots, style: "", maxDuration: 12, hasAudioReference: false, hasImageReference: false)
        XCTAssertEqual(clamped.duration, 12)
        XCTAssertEqual(clamped.includedShots, 2)
        XCTAssertTrue(clamped.prompt.contains("0–8s"))
        XCTAssertTrue(clamped.prompt.contains("8–12s"))
    }

    func testFfmpegLocatorFindsBinary() {
        // The repo vendors ffmpeg; in CI without it this check is skipped.
        if let path = FfmpegLocator.find() {
            XCTAssertTrue(FileManager.default.isExecutableFile(atPath: path))
        }
    }

    func testStoryPlanScenesAndCastDecoding() throws {
        let raw = """
        {
          "title": "双人天台",
          "style": "暖色胶片",
          "scenes": [
            {"name": "夜晚天台", "description": "傍晚校园天台，霓虹远处", "imagePrompt": "夜晚天台场景概念图"},
            {"name": "街角便利店", "description": "深夜便利店暖光", "imagePrompt": "便利店场景概念图"}
          ],
          "characters": [
            {"name": "林小满", "appearance": "齐耳短发，白衬衫", "wardrobe": "白衬衫"},
            {"name": "陈默", "appearance": "高个男生，黑色夹克", "wardrobe": "黑色夹克"}
          ],
          "shots": [
            {"index": 0, "title": "开场", "duration": 8, "scene": "夜晚天台", "characters": ["林小满", "陈默"], "videoPrompt": "两人并肩站在天台"},
            {"index": 1, "title": "空镜", "duration": 5, "scene": "街角便利店", "characters": [], "videoPrompt": "便利店门口空镜"}
          ],
          "songTitle": "晚风",
          "lyrics": "[Verse] 晚风",
          "songPrompt": "民谣"
        }
        """
        let plan = try XCTUnwrap(StoryPlanParser.parse(raw, fallbackTitle: "备用", fallbackIdea: "备用想法"))
        XCTAssertEqual(plan.scenes.count, 2)
        XCTAssertEqual(plan.scenes.first?.name, "夜晚天台")
        XCTAssertEqual(plan.characters.count, 2)
        XCTAssertEqual(plan.shots.count, 2)
        XCTAssertEqual(plan.shots[0].characters, ["林小满", "陈默"])
        XCTAssertTrue(plan.shots[1].characters.isEmpty)
        XCTAssertEqual(plan.shots[0].scene, "夜晚天台")
    }

    func testLegacyPlanDerivesScenes() throws {
        let raw = """
        {"title":"旧片","characters":[{"name":"甲","appearance":"短发"}],"shots":[{"index":0,"title":"一","duration":6,"scene":"黄昏的海边公路，远处有车","videoPrompt":"海风"},{"index":1,"title":"二","duration":6,"scene":"黄昏的海边公路，远处有车","videoPrompt":"浪花"}],"songTitle":"海","lyrics":"","songPrompt":""}
        """
        let plan = try XCTUnwrap(StoryPlanParser.parse(raw, fallbackTitle: "旧片", fallbackIdea: "海边"))
        XCTAssertEqual(plan.scenes.count, 1)
        XCTAssertEqual(plan.shots[0].scene, plan.shots[1].scene)
        XCTAssertEqual(plan.shots[0].scene, plan.scenes[0].name)
        XCTAssertFalse(plan.scenes[0].imagePrompt.isEmpty)
    }
}
