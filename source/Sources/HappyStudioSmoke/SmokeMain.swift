import Foundation
import Darwin
import HappyStudioCore

@main
struct SmokeMain {
    static func main() async {
        setvbuf(stdout, nil, _IONBF, 0)
        let args = CommandLine.arguments

        func argValue(_ name: String) -> String? {
            guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
            return args[i + 1]
        }
        func hasFlag(_ name: String) -> Bool { args.contains(name) }

        let env = ProcessInfo.processInfo.environment
        let apiKey = (env["HAPPYSTUDIO_API_KEY"] ?? env["HAPPYSHRIMP_API_KEY"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !apiKey.isEmpty else {
            print("ERROR: 请设置环境变量 HAPPYSTUDIO_API_KEY（或 HAPPYSHRIMP_API_KEY）后再运行。")
            exit(2)
        }

        var settings = StudioSettings()
        if let v = argValue("--image-model") ?? env["HAPPYSTUDIO_IMAGE_MODEL"] { settings.imageModel = v }
        if let v = argValue("--video-model") ?? env["HAPPYSTUDIO_VIDEO_MODEL"] { settings.videoModel = v }
        if let v = argValue("--resolution") ?? env["HAPPYSTUDIO_VIDEO_RESOLUTION"] { settings.videoResolution = v }
        if let v = argValue("--duration") ?? env["HAPPYSTUDIO_VIDEO_DURATION"], let d = Int(v) { settings.videoDuration = d }
        if let v = argValue("--music-base") ?? env["HAPPYSTUDIO_MUSIC_BASE_URL"] { settings.musicBaseUrl = v }
        if let v = argValue("--video-base") ?? env["HAPPYSTUDIO_VIDEO_BASE_URL"] { settings.videoBaseUrl = v }
        if let v = argValue("--image-base") ?? env["HAPPYSTUDIO_IMAGE_BASE_URL"] { settings.imageBaseUrl = v }
        if let v = argValue("--text-model") ?? env["HAPPYSTUDIO_TEXT_MODEL"] { settings.textModel = v }
        if let v = argValue("--workspace-id") ?? env["HAPPYSTUDIO_WORKSPACE_ID"] { settings.workspaceId = v }
        settings.normalize()

        let title = argValue("--title") ?? "夏夜天台"
        let idea = argValue("--idea") ?? "夏夜，校园天台，一个抱着木吉他的女孩对着城市霓虹唱歌；晚风、蝉鸣、暖色灯光，治愈系华语流行。"
        let style = argValue("--style") ?? "暖色胶片 / 夜景霓虹 / 治愈系华语流行"
        let skipImages = hasFlag("--skip-images")
        let skipVideo = hasFlag("--skip-video") || skipImages
        let skipSong = hasFlag("--skip-song")
        let reusePath = argValue("--reuse")
        let wantEdit = hasFlag("--edit") || hasFlag("--wan-edit")
        let wantReference = hasFlag("--reference") || hasFlag("--wan-reference")
        let wantFirstLast = hasFlag("--first-last") || hasFlag("--wan-first-last")
        let planOnly = hasFlag("--plan-only")
        let wantMultiRef = hasFlag("--multi-ref-test")
        let wantTailChain = hasFlag("--tail-chain") || hasFlag("--wan-tail-chain")
        let wantFilm = hasFlag("--film") || hasFlag("--wan-film")
        let filmDuration = Int(argValue("--film-duration") ?? "12") ?? 12
        let wantAssemble = hasFlag("--assemble")
        let assembleFiles = (argValue("--assemble-files") ?? "mv.mp4,reference.mp4,firstlast.mp4").split(separator: ",").map(String.init)
        let assembleSong = argValue("--assemble-song") ?? "song.mp3"
        let assembleTransition = argValue("--assemble-transition") ?? "fade"
        let editPrompt = argValue("--edit-prompt") ?? "把人物的外套换成红色风衣，背景与镜头运动保持不变，整体保持电影质感，画面无文字、无水印。"

        let stamp = Self.timestamp()
        let outDir: URL
        if let reusePath {
            outDir = URL(fileURLWithPath: reusePath, isDirectory: true)
        } else {
            outDir = URL(fileURLWithPath: argValue("--out") ?? FileManager.default.currentDirectoryPath + "/smoke-output/smoke-\(stamp)", isDirectory: true)
        }
        do {
            try FileTools.ensureDirectory(outDir)
        } catch {
            print("ERROR: 无法创建输出目录：\(error.localizedDescription)")
            exit(1)
        }

        print("== Happy Studio Smoke \(stamp)\(reusePath == nil ? "" : "（复用 \(outDir.path)）") ==")
        print("输出目录：\(outDir.path)")
        print("模型：文本=\(settings.textModel) 音乐=happyshrimp-2.0 图像=\(settings.imageModel) 视频=\(settings.videoModel) \(settings.videoResolution) \(settings.videoDuration)s")
        print("音乐域名：\(settings.resolvedMusicBaseUrl)  视频域名：\(settings.resolvedVideoBaseUrl)")

        let client = BailianClient(apiKey: apiKey, settings: settings)
        let started = Date()
        var manifestPath = outDir.appendingPathComponent("manifest.json")
        var manifest: [String: Any] = [:]
        if reusePath != nil, let data = try? Data(contentsOf: manifestPath), let existing = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            manifest = existing
        } else {
            manifest = [
                "title": title,
                "idea": idea,
                "style": style,
                "startedAt": ISO8601DateFormatter().string(from: started),
                "models": [
                    "text": settings.textModel,
                    "music": "happyshrimp-2.0",
                    "image": settings.imageModel,
                    "video": settings.videoModel,
                    "resolution": settings.videoResolution,
                    "duration": settings.videoDuration
                ],
                "bases": [
                    "music": settings.resolvedMusicBaseUrl,
                    "video": settings.resolvedVideoBaseUrl,
                    "image": settings.resolvedImageBaseUrl,
                    "text": settings.textBaseUrl
                ]
            ]
        }

        // 1. Qwen: story plan
        var plan: StoryPlan
        let planURL = outDir.appendingPathComponent("plan.json")
        if reusePath != nil, FileManager.default.fileExists(atPath: planURL.path),
           let data = try? Data(contentsOf: planURL),
           let decoded = try? JSONStore.makeDecoder().decode(StoryPlan.self, from: data) {
            plan = decoded
            print("\n[1/5] 复用 plan.json：\(plan.title)｜角色 \(plan.characters.count)｜分镜 \(plan.shots.count)｜歌曲《\(plan.songTitle)》")
        } else {
            print("\n[1/5] Qwen 写剧本 / 分镜 / 歌词…")
            do {
                let t0 = Date()
                plan = try await client.generateStoryPlan(title: title, idea: idea, style: style)
                let planData = try JSONStore.makeEncoder().encode(plan)
                try FileTools.write(planData, to: planURL)
                manifest["plan"] = [
                    "seconds": Date().timeIntervalSince(t0),
                    "characters": plan.characters.count,
                    "shots": plan.shots.count,
                    "songTitle": plan.songTitle,
                    "lyricsChars": plan.lyrics.count,
                    "path": planURL.path
                ]
                manifest["plan"] = [
                    "seconds": Date().timeIntervalSince(t0),
                    "characters": plan.characters.count,
                    "scenes": plan.scenes.count,
                    "shots": plan.shots.count,
                    "songTitle": plan.songTitle,
                    "lyricsChars": plan.lyrics.count,
                    "path": planURL.path
                ]
                print("  ✓ 片名：\(plan.title)｜角色 \(plan.characters.count) 个（\(plan.characters.map { $0.name }.joined(separator: "、"))）｜场景 \(plan.scenes.count) 个（\(plan.scenes.map { $0.name }.joined(separator: "、"))）｜分镜 \(plan.shots.count) 个｜歌曲：\(plan.songTitle)")
            } catch {
                print("  ✗ 剧本生成失败：\(error.localizedDescription)")
                manifest["error"] = "story: \(error.localizedDescription)"
                try? Self.writeManifest(manifest, started: started, to: outDir)
                exit(1)
            }
        }

        if planOnly {
            let shotsDesc = plan.shots.map { "\($0.index + 1). \($0.title)｜\($0.scene)｜角色：\($0.characters.isEmpty ? "（空镜）" : $0.characters.joined(separator: "、"))｜\(Int($0.duration))s" }.joined(separator: "\n  ")
            print("  镜头表：\n  " + shotsDesc)
            manifest["elapsedSeconds"] = Date().timeIntervalSince(started)
            try? Self.writeManifest(manifest, started: started, to: outDir)
            print("\n== plan-only 完成，用时 \(String(format: "%.1f", Date().timeIntervalSince(started)))s ==")
            print("plan：\(planURL.path)")
            return
        }

        // 2. HappyShrimp: song
        let mp3URL = outDir.appendingPathComponent("song.mp3")
        let wavURL = outDir.appendingPathComponent("song.wav")
        if skipSong || (reusePath != nil && FileManager.default.fileExists(atPath: mp3URL.path)) {
            print("\n[2/5] 复用已有歌曲（或跳过）：\(mp3URL.lastPathComponent)")
        } else {
            print("\n[2/5] HappyShrimp 2.0 生成主题曲「\(plan.songTitle)」…")
            do {
                let t0 = Date()
                let result = try await client.generateSong(
                    title: plan.songTitle,
                    prompt: plan.songPrompt,
                    lyrics: plan.lyrics,
                    mp3Destination: mp3URL,
                    wavDestination: wavURL,
                    pollInterval: 4,
                    maxWait: 900
                )
                let size = (try? FileManager.default.attributesOfItem(atPath: mp3URL.path)[.size] as? NSNumber)?.int64Value ?? 0
                let wavSize = (try? FileManager.default.attributesOfItem(atPath: wavURL.path)[.size] as? NSNumber)?.int64Value ?? 0
                manifest["song"] = [
                    "seconds": Date().timeIntervalSince(t0),
                    "taskId": result.taskId,
                    "duration": result.duration ?? 0,
                    "mp3Path": mp3URL.path,
                    "mp3Bytes": size,
                    "wavPath": wavSize > 0 ? wavURL.path : "",
                    "wavBytes": wavSize
                ]
                print("  ✓ 歌曲已下载：MP3 \(FileTools.fileSizeString(size))，WAV \(FileTools.fileSizeString(wavSize))，时长 \(result.duration.map { String(format: "%.1f", $0) } ?? "?")s")
            } catch {
                print("  ✗ 歌曲生成失败：\(error.localizedDescription)")
                manifest["error"] = "song: \(error.localizedDescription)"
                try? Self.writeManifest(manifest, started: started, to: outDir)
                exit(1)
            }
        }

        // 3/4. Qwen-Image: character & keyframe
        let characterURL = outDir.appendingPathComponent("character.png")
        let keyframeURL = outDir.appendingPathComponent("keyframe.png")
        var characterData: Data?
        var keyframeData: Data?
        if skipImages || (reusePath != nil && FileManager.default.fileExists(atPath: characterURL.path) && FileManager.default.fileExists(atPath: keyframeURL.path)) {
            characterData = try? Data(contentsOf: characterURL)
            keyframeData = try? Data(contentsOf: keyframeURL)
            print("\n[3/5][4/5] 复用已有定妆与关键帧")
        } else {
            print("\n[3/5] Qwen-Image 角色定妆…")
            let character = plan.characters.first ?? CharacterPlan(name: "主角", appearance: idea)
            let characterPrompt = "\(character.name)，\(character.appearance)。\(character.wardrobe)。角色定妆照，正面半身，柔和棚拍光，纯净浅色背景，高细节写实电影质感，画面无文字、无水印。视觉风格：\(plan.style)"
            do {
                let t0 = Date()
                _ = try await client.generateImage(prompt: characterPrompt, size: "1024*1024", destination: characterURL)
                characterData = try? Data(contentsOf: characterURL)
                let size = (try? FileManager.default.attributesOfItem(atPath: characterURL.path)[.size] as? NSNumber)?.int64Value ?? 0
                manifest["characterImage"] = [
                    "seconds": Date().timeIntervalSince(t0),
                    "path": characterURL.path,
                    "bytes": size,
                    "prompt": characterPrompt
                ]
                print("  ✓ 定妆图已下载：\(FileTools.fileSizeString(size))")
            } catch {
                print("  ✗ 定妆图生成失败：\(error.localizedDescription)")
                manifest["error"] = "characterImage: \(error.localizedDescription)"
                try? Self.writeManifest(manifest, started: started, to: outDir)
                exit(1)
            }

            print("\n[4/5] Qwen-Image 关键帧（角色参考 → 图生图）…")
            let shot = plan.shots.first ?? ShotPlan(index: 0, title: "主镜头", duration: Double(settings.videoDuration), imagePrompt: idea, videoPrompt: idea)
            let keyframePrompt = "\(shot.imagePrompt.trimmingCharacters(in: .whitespacesAndNewlines))。保持参考图中角色的面部与服装一致，\(plan.style)。电影感构图，高清细节，画面无文字、无水印。"
            do {
                let t0 = Date()
                let refDataURL = characterData.map { FileTools.dataURL(for: $0, mime: "image/png") }
                _ = try await client.generateImage(prompt: keyframePrompt, referenceImageDataURL: refDataURL, size: "1024*1024", destination: keyframeURL)
                keyframeData = try? Data(contentsOf: keyframeURL)
                let size = (try? FileManager.default.attributesOfItem(atPath: keyframeURL.path)[.size] as? NSNumber)?.int64Value ?? 0
                manifest["keyframe"] = [
                    "seconds": Date().timeIntervalSince(t0),
                    "path": keyframeURL.path,
                    "bytes": size,
                    "prompt": keyframePrompt
                ]
                print("  ✓ 关键帧已下载：\(FileTools.fileSizeString(size))")
            } catch {
                print("  ✗ 关键帧生成失败：\(error.localizedDescription)")
                manifest["error"] = "keyframe: \(error.localizedDescription)"
                try? Self.writeManifest(manifest, started: started, to: outDir)
                exit(1)
            }
        }

        // 5. HappyWan: video (first frame from keyframe)
        let mvURL = outDir.appendingPathComponent("mv.mp4")
        if skipVideo || (reusePath != nil && FileManager.default.fileExists(atPath: mvURL.path)) {
            print("\n[5/5] 复用已有渐变视频（或跳过）：\(mvURL.lastPathComponent)")
        } else {
            print("\n[5/5] HappyWan 首帧生视频（\(settings.videoResolution) · \(settings.videoDuration)s · 原生音频）…")
            let shot = plan.shots.first ?? ShotPlan(index: 0, title: "主镜头", duration: Double(settings.videoDuration), videoPrompt: idea)
            let videoPrompt = "\(shot.videoPrompt.trimmingCharacters(in: .whitespacesAndNewlines))。以首帧为起点自然展开，镜头运动连贯，角色面部与服装保持一致，环境声与画面匹配，画面无文字、无水印。"
            do {
                let t0 = Date()
                let ffDataURL = keyframeData.map { FileTools.dataURL(for: $0, mime: "image/png") }
                let result = try await client.generateVideo(
                    prompt: videoPrompt,
                    firstFrameDataURL: ffDataURL,
                    duration: settings.videoDuration,
                    resolution: settings.videoResolution,
                    destination: mvURL,
                    pollInterval: 8,
                    maxWait: 1200
                )
                let size = (try? FileManager.default.attributesOfItem(atPath: mvURL.path)[.size] as? NSNumber)?.int64Value ?? 0
                manifest["video"] = [
                    "seconds": Date().timeIntervalSince(t0),
                    "taskId": result.taskId,
                    "duration": result.duration ?? Double(settings.videoDuration),
                    "resolution": result.resolution ?? settings.videoResolution,
                    "path": mvURL.path,
                    "bytes": size,
                    "prompt": videoPrompt,
                    "firstFrameFromKeyframe": ffDataURL != nil,
                    "remoteURL": result.remoteURL ?? ""
                ]
                print("  ✓ 视频已下载：\(FileTools.fileSizeString(size))，任务 \(result.taskId)")
            } catch {
                print("  ✗ 视频生成失败：\(error.localizedDescription)")
                manifest["error"] = "video: \(error.localizedDescription)"
                try? Self.writeManifest(manifest, started: started, to: outDir)
                exit(1)
            }
        }

        var extraErrors = 0

        // 6. HappyWan: video edit (upload local mp4 to temp storage, then reference_task_type=edit)
        if wantEdit {
            print("\n[Wan·编辑] 上传源视频到临时空间 → 视频编辑…")
            do {
                let sourceURL = URL(fileURLWithPath: argValue("--edit-source") ?? mvURL.path)
                guard let srcData = try? Data(contentsOf: sourceURL) else {
                    throw StudioError.validation("找不到源视频：\(sourceURL.path)")
                }
                let t0 = Date()
                let ossURL = try await client.uploadTemporaryFile(data: srcData, filename: "source_\(Int(Date().timeIntervalSince1970)).mp4", model: settings.videoModel)
                print("  · 已上传：\(ossURL)")
                let editURL = outDir.appendingPathComponent("edit.mp4")
                let result = try await client.generateVideo(
                    prompt: editPrompt,
                    media: [WanMediaItem(type: "reference_video", url: ossURL)],
                    taskType: "edit",
                    ratio: "adaptive",
                    duration: -1,
                    resolution: settings.videoResolution,
                    destination: editURL,
                    pollInterval: 8,
                    maxWait: 1200
                )
                let size = (try? FileManager.default.attributesOfItem(atPath: editURL.path)[.size] as? NSNumber)?.int64Value ?? 0
                manifest["edit"] = [
                    "seconds": Date().timeIntervalSince(t0),
                    "taskId": result.taskId,
                    "ossURL": ossURL,
                    "prompt": editPrompt,
                    "path": editURL.path,
                    "bytes": size,
                    "duration": result.duration ?? 0,
                    "resolution": result.resolution ?? settings.videoResolution
                ]
                print("  ✓ 视频编辑完成：\(FileTools.fileSizeString(size))，任务 \(result.taskId)")
            } catch {
                extraErrors += 1
                print("  ✗ 视频编辑失败：\(error.localizedDescription)")
                manifest["editError"] = error.localizedDescription
            }
            try? Self.writeManifest(manifest, started: started, to: outDir)
        }

        // 7. HappyWan: all-modal reference (images + theme song as reference audio)
        if wantReference {
            print("\n[Wan·参考] 参考生视频（@图1 定妆 + @图2 关键帧 + @音频1 主题曲）…")
            do {
                var media: [WanMediaItem] = []
                var legend: [String] = []
                if let d = characterData {
                    media.append(WanMediaItem(type: "reference_image", url: FileTools.dataURL(for: d, mime: "image/png")))
                    legend.append("@图1=角色定妆")
                }
                if let d = keyframeData {
                    media.append(WanMediaItem(type: "reference_image", url: FileTools.dataURL(for: d, mime: "image/png")))
                    legend.append("@图2=镜头关键帧")
                }
                if let songData = try? Data(contentsOf: mp3URL), songData.count <= 14_000_000 {
                    media.append(WanMediaItem(type: "reference_audio", url: FileTools.dataURL(for: songData, mime: "audio/mpeg")))
                    legend.append("@音频1=主题曲")
                }
                guard media.contains(where: { $0.type == "reference_image" }) else {
                    throw StudioError.validation("缺少参考图片")
                }
                let refPrompt = "参考素材：\(legend.joined(separator: "，"))。保持 @图1 的角色外观与服装、@图2 的夜景氛围，随 @音频1 的节奏自然互动，镜头缓慢推进，环境声细腻，画面无文字、无水印。"
                let t0 = Date()
                let refURL = outDir.appendingPathComponent("reference.mp4")
                let result = try await client.generateVideo(
                    prompt: refPrompt,
                    media: media,
                    taskType: "reference",
                    ratio: "16:9",
                    duration: settings.videoDuration,
                    resolution: settings.videoResolution,
                    destination: refURL,
                    pollInterval: 8,
                    maxWait: 1200
                )
                let size = (try? FileManager.default.attributesOfItem(atPath: refURL.path)[.size] as? NSNumber)?.int64Value ?? 0
                manifest["reference"] = [
                    "seconds": Date().timeIntervalSince(t0),
                    "taskId": result.taskId,
                    "prompt": refPrompt,
                    "mediaTypes": media.map { $0.type },
                    "path": refURL.path,
                    "bytes": size,
                    "duration": result.duration ?? 0,
                    "resolution": result.resolution ?? settings.videoResolution
                ]
                print("  ✓ 参考生视频完成：\(FileTools.fileSizeString(size))，任务 \(result.taskId)")
            } catch {
                extraErrors += 1
                print("  ✗ 参考生视频失败：\(error.localizedDescription)")
                manifest["referenceError"] = error.localizedDescription
            }
            try? Self.writeManifest(manifest, started: started, to: outDir)
        }

        // 8. HappyWan: first + last frame
        if wantFirstLast {
            print("\n[Wan·首尾帧] 首帧(关键帧) → 尾帧(定妆) 生视频…")
            do {
                guard let ff = keyframeData, let lf = characterData else {
                    throw StudioError.validation("缺少关键帧或定妆图")
                }
                let flPrompt = "从首帧的夜景场景自然过渡到尾帧的人物近景，角色面部与服装保持一致，镜头缓慢推近，光影由暖黄霓虹过渡到柔和棚拍光，画面无文字、无水印。"
                let t0 = Date()
                let flURL = outDir.appendingPathComponent("firstlast.mp4")
                let result = try await client.generateVideo(
                    prompt: flPrompt,
                    media: [
                        WanMediaItem(type: "first_frame", url: FileTools.dataURL(for: ff, mime: "image/png")),
                        WanMediaItem(type: "last_frame", url: FileTools.dataURL(for: lf, mime: "image/png"))
                    ],
                    taskType: "auto",
                    ratio: "adaptive",
                    duration: settings.videoDuration,
                    resolution: settings.videoResolution,
                    destination: flURL,
                    pollInterval: 8,
                    maxWait: 1200
                )
                let size = (try? FileManager.default.attributesOfItem(atPath: flURL.path)[.size] as? NSNumber)?.int64Value ?? 0
                manifest["firstLast"] = [
                    "seconds": Date().timeIntervalSince(t0),
                    "taskId": result.taskId,
                    "prompt": flPrompt,
                    "path": flURL.path,
                    "bytes": size,
                    "duration": result.duration ?? 0,
                    "resolution": result.resolution ?? settings.videoResolution
                ]
                print("  ✓ 首尾帧视频完成：\(FileTools.fileSizeString(size))，任务 \(result.taskId)")
            } catch {
                extraErrors += 1
                print("  ✗ 首尾帧视频失败：\(error.localizedDescription)")
                manifest["firstLastError"] = error.localizedDescription
            }
            try? Self.writeManifest(manifest, started: started, to: outDir)
        }

        // 8b. Qwen-Image multi-reference test
        if wantMultiRef {
            print("\n[Qwen-Image·多参考] 2 张参考图 → 关键帧图生图…")
            do {
                guard let cData = characterData, let kData = keyframeData else { throw StudioError.validation("缺少定妆或关键帧") }
                let out = outDir.appendingPathComponent("multi_ref.png")
                let t0 = Date()
                let p = "参考图1＝角色定妆（图1），参考图2＝镜头关键帧（图2）。让参考图1中的角色站在参考图2的夜景街道中，严格保持角色面部、发型与白色衬衫百褶裙不变，保留紫藤花与暖色霓虹，中景构图，画面无文字、无水印。"
                let r = try await client.generateImage(prompt: p, referenceImageDataURLs: [FileTools.dataURL(for: cData, mime: "image/png"), FileTools.dataURL(for: kData, mime: "image/png")], size: "1024*1024", destination: out)
                let size = (try? FileManager.default.attributesOfItem(atPath: out.path)[.size] as? NSNumber)?.int64Value ?? 0
                manifest["multiRef"] = ["seconds": Date().timeIntervalSince(t0), "model": r.model, "path": out.path, "bytes": size, "refCount": 2]
                print("  ✓ 多参考图关键帧完成：\(FileTools.fileSizeString(size))")
            } catch {
                extraErrors += 1
                print("  ✗ 多参考失败：\(error.localizedDescription)")
                manifest["multiRefError"] = error.localizedDescription
            }
            try? Self.writeManifest(manifest, started: started, to: outDir)
        }

        // 9. HappyWan: tail-frame relay (return_last_frame -> next shot first_frame)
        if wantTailChain {
            print("\n[Wan·尾帧接力] 镜1 → return_last_frame → 镜2 用尾帧作首帧…")
            do {
                guard let kf = keyframeData else { throw StudioError.validation("缺少关键帧") }
                let aURL = outDir.appendingPathComponent("tail_a.mp4")
                let aLast = outDir.appendingPathComponent("tail_a_last.jpg")
                let t0 = Date()
                let rA = try await client.generateVideo(
                    prompt: "夏夜晚风，女孩站在天台铁丝门前缓缓抬头，暖黄灯光与远处霓虹，镜头缓慢推近，环境声有风声与蝉鸣，画面无文字、无水印。",
                    firstFrameDataURL: FileTools.dataURL(for: kf, mime: "image/png"),
                    duration: settings.videoDuration,
                    resolution: settings.videoResolution,
                    returnLastFrame: true,
                    lastFrameDestination: aLast,
                    destination: aURL,
                    pollInterval: 8,
                    maxWait: 1200
                )
                let aSize = (try? FileManager.default.attributesOfItem(atPath: aURL.path)[.size] as? NSNumber)?.int64Value ?? 0
                let t1 = Date()
                guard let lastPath = rA.lastFramePath, let lastData = try? Data(contentsOf: URL(fileURLWithPath: lastPath)) else {
                    throw StudioError.validation("镜1 未返回 last_frame_url")
                }
                print("  ✓ 镜1：\(FileTools.fileSizeString(aSize))；尾帧：\(FileTools.fileSizeString(Int64(lastData.count)))")
                let bURL = outDir.appendingPathComponent("tail_b.mp4")
                let rB = try await client.generateVideo(
                    prompt: "延续上一镜结尾的人物位置、服装与光线，女孩轻轻抬手拨开垂落的紫藤枝条，镜头缓慢跟随，动作自然接续，环境声延续风声，画面无文字、无水印。",
                    firstFrameDataURL: FileTools.dataURL(for: lastData, mime: "image/jpeg"),
                    duration: settings.videoDuration,
                    resolution: settings.videoResolution,
                    destination: bURL,
                    pollInterval: 8,
                    maxWait: 1200
                )
                let bSize = (try? FileManager.default.attributesOfItem(atPath: bURL.path)[.size] as? NSNumber)?.int64Value ?? 0
                manifest["tailChain"] = [
                    "a": ["taskId": rA.taskId, "bytes": aSize, "seconds": t1.timeIntervalSince(t0), "lastFramePath": lastPath, "lastFrameBytes": lastData.count, "path": aURL.path],
                    "b": ["taskId": rB.taskId, "bytes": bSize, "seconds": Date().timeIntervalSince(t1), "path": bURL.path, "usedTailAsFirstFrame": true]
                ]
                print("  ✓ 镜2（用镜1尾帧作首帧）：\(FileTools.fileSizeString(bSize))，任务 \(rB.taskId)")
            } catch {
                extraErrors += 1
                print("  ✗ 尾帧接力失败：\(error.localizedDescription)")
                manifest["tailChainError"] = error.localizedDescription
            }
            try? Self.writeManifest(manifest, started: started, to: outDir)
        }

        // 10. HappyWan: whole film one-shot (multi-shot timestamped prompt + reference image + reference audio)
        if wantFilm {
            print("\n[Wan·整片直出] 多镜头一次生成（\(filmDuration)s，分时多镜头提示词 + 参考图 + 主题曲）…")
            do {
                var media: [WanMediaItem] = []
                var legend: [String] = []
                if let d = characterData {
                    media.append(WanMediaItem(type: "reference_image", url: FileTools.dataURL(for: d, mime: "image/png")))
                    legend.append("@图1=角色定妆")
                }
                if let d = keyframeData {
                    media.append(WanMediaItem(type: "reference_image", url: FileTools.dataURL(for: d, mime: "image/png")))
                    legend.append("@图2=镜头关键帧")
                }
                var audioUsed = false
                if let songData = try? Data(contentsOf: mp3URL), songData.count <= 14_000_000 {
                    media.append(WanMediaItem(type: "reference_audio", url: FileTools.dataURL(for: songData, mime: "audio/mpeg")))
                    legend.append("@音频1=主题曲")
                    audioUsed = true
                }
                let built = FilmPromptBuilder.build(shots: plan.shots, style: plan.style, maxDuration: filmDuration, songTitle: plan.songTitle, hasAudioReference: audioUsed, hasImageReference: true, referenceLegend: legend.joined(separator: "，"))
                let filmURL = outDir.appendingPathComponent("film.mp4")
                let t0 = Date()
                let r = try await client.generateVideo(prompt: built.prompt, media: media, taskType: "reference", ratio: "16:9", duration: built.duration, resolution: settings.videoResolution, destination: filmURL, pollInterval: 8, maxWait: 1800)
                let size = (try? FileManager.default.attributesOfItem(atPath: filmURL.path)[.size] as? NSNumber)?.int64Value ?? 0
                manifest["film"] = [
                    "seconds": Date().timeIntervalSince(t0),
                    "taskId": r.taskId,
                    "requestedDuration": built.duration,
                    "includedShots": built.includedShots,
                    "actualDuration": r.duration ?? 0,
                    "resolution": r.resolution ?? settings.videoResolution,
                    "path": filmURL.path,
                    "bytes": size,
                    "prompt": built.prompt
                ]
                print("  ✓ 整片完成：\(FileTools.fileSizeString(size))，请求 \(built.duration)s（\(built.includedShots) 个镜头），任务 \(r.taskId)")
            } catch {
                extraErrors += 1
                print("  ✗ 整片直出失败：\(error.localizedDescription)")
                manifest["filmError"] = error.localizedDescription
            }
            try? Self.writeManifest(manifest, started: started, to: outDir)
        }

        // 11. Local ffmpeg assembly
        if wantAssemble {
            print("\n[成片合成] 本地 ffmpeg 拼接 \(assembleFiles.joined(separator: " + "))…")
            do {
                var urls: [URL] = []
                for f in assembleFiles {
                    let u = f.hasPrefix("/") ? URL(fileURLWithPath: f) : outDir.appendingPathComponent(f)
                    if FileManager.default.fileExists(atPath: u.path) { urls.append(u) }
                }
                guard !urls.isEmpty else { throw StudioError.validation("没有可用的合成片段") }
                let clips = urls.map { AssemblyClip(url: $0) }
                let songU: URL? = assembleSong.isEmpty ? nil : (assembleSong.hasPrefix("/") ? URL(fileURLWithPath: assembleSong) : outDir.appendingPathComponent(assembleSong))
                let audioURL = (songU != nil && FileManager.default.fileExists(atPath: songU!.path)) ? songU : nil
                let outURL = outDir.appendingPathComponent("final_demo.mp4")
                let t0 = Date()
                let result = try MediaAssembler.assemble(AssemblyOptions(clips: clips, audioURL: audioURL, outputURL: outURL, width: 1280, height: 720, fps: 24, transition: assembleTransition, fadeDuration: 0.3))
                let size = (try? FileManager.default.attributesOfItem(atPath: result.path.path)[.size] as? NSNumber)?.int64Value ?? 0
                manifest["assemble"] = [
                    "seconds": Date().timeIntervalSince(t0),
                    "path": result.path.path,
                    "bytes": size,
                    "clipCount": result.clipCount,
                    "duration": result.duration,
                    "transition": assembleTransition,
                    "usedSong": audioURL != nil
                ]
                print("  ✓ 成片已合成：\(FileTools.fileSizeString(size))，\(String(format: "%.2f", result.duration))s，\(result.clipCount) 镜")
            } catch {
                extraErrors += 1
                print("  ✗ 成片合成失败：\(error.localizedDescription)")
                manifest["assembleError"] = error.localizedDescription
            }
            try? Self.writeManifest(manifest, started: started, to: outDir)
        }

        manifest["elapsedSeconds"] = Date().timeIntervalSince(started)
        manifest["finishedAt"] = ISO8601DateFormatter().string(from: Date())
        try? Self.writeManifest(manifest, started: started, to: outDir)
        print("\n== 全部完成，用时 \(String(format: "%.1f", Date().timeIntervalSince(started)))s\(extraErrors > 0 ? "（Wan 扩展有 \(extraErrors) 项失败）" : "") ==")
        print("Manifest：\(manifestPath.path)")
        print("产物：\(outDir.path)")
        if extraErrors > 0 { exit(1) }
    }

    static func writeManifest(_ manifest: [String: Any], started: Date, to dir: URL) throws {
        var copy = manifest
        copy["finishedAt"] = ISO8601DateFormatter().string(from: Date())
        copy["elapsedSeconds"] = Date().timeIntervalSince(started)
        let data = try JSONSerialization.data(withJSONObject: copy, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try FileTools.write(data, to: dir.appendingPathComponent("manifest.json"))
    }

    static func timestamp() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmmss"
        return f.string(from: Date())
    }
}
