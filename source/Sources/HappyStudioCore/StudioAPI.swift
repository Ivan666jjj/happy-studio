import Foundation

public struct SongResult: Sendable {
    public var taskId: String
    public var title: String?
    public var lyrics: String?
    public var duration: Double?
    public var audioURL: String?
    public var rawAudioURL: String?
}

public struct ImageResult: Sendable {
    public var path: URL
    public var model: String
}

public struct VideoResult: Sendable {
    public var taskId: String
    public var path: URL
    public var duration: Double?
    public var resolution: String?
    public var remoteURL: String?
    public var lastFrameURL: String?
    public var lastFramePath: String?
}

public struct WanMediaItem: Sendable {
    public var type: String
    public var url: String
    public init(type: String, url: String) {
        self.type = type
        self.url = url
    }
}

public enum StoryPlanParser {
    /// Extracts the first balanced JSON object from model text (handles code fences and surrounding prose).
    public static func extractJSONObject(from text: String) -> String? {
        var s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let fenceStart = s.range(of: "```json") {
            if let fenceEnd = s.range(of: "```", options: [], range: fenceStart.upperBound..<s.endIndex) {
                s = String(s[fenceStart.upperBound..<fenceEnd.lowerBound])
            }
        } else if let fenceStart = s.range(of: "```") {
            if let fenceEnd = s.range(of: "```", options: [], range: fenceStart.upperBound..<s.endIndex) {
                s = String(s[fenceStart.upperBound..<fenceEnd.lowerBound])
            }
        }
        guard let start = s.firstIndex(of: "{") else { return nil }
        var depth = 0
        var inString = false
        var escaped = false
        var endIndex: String.Index?
        var idx = start
        while idx < s.endIndex {
            let ch = s[idx]
            if inString {
                if escaped {
                    escaped = false
                } else if ch == "\\" {
                    escaped = true
                } else if ch == "\"" {
                    inString = false
                }
            } else {
                if ch == "\"" {
                    inString = true
                } else if ch == "{" {
                    depth += 1
                } else if ch == "}" {
                    depth -= 1
                    if depth == 0 {
                        endIndex = idx
                        break
                    }
                }
            }
            idx = s.index(after: idx)
        }
        guard let end = endIndex else { return nil }
        return String(s[start...end])
    }

    public static func parse(_ text: String, fallbackTitle: String = "未命名短片", fallbackIdea: String = "") -> StoryPlan? {
        guard let json = extractJSONObject(from: text), let data = json.data(using: .utf8) else { return nil }
        guard var plan = try? JSONDecoder().decode(StoryPlan.self, from: data) else { return nil }
        plan.normalize(fallbackTitle: fallbackTitle, fallbackIdea: fallbackIdea)
        return plan
    }
}

/// All calls to Bailian (Qwen text, HappyShrimp, Qwen-Image, HappyWan) live here.
public struct BailianClient: Sendable {
    public let apiKey: String
    public let settings: StudioSettings

    public init(apiKey: String, settings: StudioSettings) {
        self.apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        var normalized = settings
        normalized.normalize()
        self.settings = normalized
    }

    // MARK: - Sessions & helpers

    private func makeSession(timeout: TimeInterval, resourceTimeout: TimeInterval) -> URLSession {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = timeout
        cfg.timeoutIntervalForResource = resourceTimeout
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        cfg.httpCookieStorage = nil
        cfg.urlCache = nil
        return URLSession(configuration: cfg)
    }

    private func requestJSON(_ request: URLRequest, session: URLSession, timeoutMessage: String) async throws -> Data {
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw StudioError.network("服务器返回了无法识别的响应。")
            }
            guard (200..<300).contains(http.statusCode) else {
                throw StudioError.server(http.statusCode, APIErrorParser.message(from: data, status: http.statusCode))
            }
            return data
        } catch let error as StudioError {
            throw error
        } catch let error as URLError where error.code == .timedOut {
            throw StudioError.timeout(timeoutMessage)
        } catch is CancellationError {
            throw StudioError.cancelled
        } catch {
            throw StudioError.network("网络请求失败：\(error.localizedDescription)")
        }
    }

    private func download(_ urlString: String, to destination: URL, session: URLSession? = nil) async throws {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            throw StudioError.validation("下载地址无效。")
        }
        let s = session ?? makeSession(timeout: 120, resourceTimeout: 900)
        do {
            let (tempURL, response) = try await s.download(from: url)
            guard let http = response as? HTTPURLResponse else {
                throw StudioError.network("下载响应无效。")
            }
            guard (200..<300).contains(http.statusCode) else {
                throw StudioError.network("下载失败（HTTP \(http.statusCode)）。")
            }
            try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.removeItem(at: destination)
            }
            try FileManager.default.moveItem(at: tempURL, to: destination)
        } catch let error as StudioError {
            throw error
        } catch is CancellationError {
            throw StudioError.cancelled
        } catch {
            throw StudioError.network("下载失败：\(error.localizedDescription)")
        }
    }

    private func sleep(_ seconds: TimeInterval) async throws {
        try await Task.sleep(nanoseconds: UInt64(max(0.05, seconds) * 1_000_000_000))
    }

    // MARK: - Qwen text (OpenAI-compatible chat completions)

    private struct ChatMessage: Encodable {
        var role: String
        var content: String
    }

    private struct ChatRequest: Encodable {
        var model: String
        var messages: [ChatMessage]
        var temperature: Double
        var max_tokens: Int
    }

    public func chat(system: String, user: String, maxTokens: Int = 3200, temperature: Double = 0.8) async throws -> String {
        let endpoint = settings.textBaseUrl + "/chat/completions"
        guard let url = URL(string: endpoint) else {
            throw StudioError.validation("文本 API Base URL 格式不正确：\(settings.textBaseUrl)")
        }
        let payload = ChatRequest(
            model: settings.textModel.isEmpty ? StudioSettings.defaultTextModel : settings.textModel,
            messages: [
                ChatMessage(role: "system", content: system),
                ChatMessage(role: "user", content: user)
            ],
            temperature: temperature,
            max_tokens: maxTokens
        )
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(payload)

        let session = makeSession(timeout: 120, resourceTimeout: 240)
        let data = try await requestJSON(request, session: session, timeoutMessage: "文本模型响应超时，请稍后重试。")
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = root["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any] else {
            throw StudioError.parse("文本模型响应格式异常。")
        }
        var content = ""
        if let text = message["content"] as? String {
            content = text
        } else if let parts = message["content"] as? [[String: Any]] {
            content = parts.compactMap { $0["text"] as? String }.joined()
        }
        let cleaned = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { throw StudioError.parse("文本模型没有返回内容。") }
        return cleaned
    }

    public static let storySystemPrompt = """
    你是「Happy Studio」的编剧、分镜师与作词人。根据用户的创意，输出一个可制作的 30–45 秒音乐短片（MV）方案，供后续模型直接使用。
    只输出一个合法 JSON 对象，不要 Markdown 代码块、不要解释、不要多余文字。JSON 结构必须为：
    {
      "title": "片名",
      "logline": "一句话梗概",
      "synopsis": "150 字内故事梗概",
      "style": "整体视觉风格（如：暖色胶片、赛博霓虹、国风）",
      "scenes": [
        {"name": "场景短名（2-8 字，如：夜晚天台）", "description": "场景细节（环境、光线、氛围、关键道具，40-80字）", "imagePrompt": "用于 Qwen-Image 的场景概念图中文提示词（不含主要人物近景，广角环境展示，含光线、氛围、构图、风格，60-100字）"}
      ],
      "characters": [
        {"name": "角色名（全片唯一）", "appearance": "年龄、发型、服装、配饰、气质等可用于文生图定妆的详细外观描述（60-100字）", "personality": "性格", "voice": "声音气质", "wardrobe": "服装"}
      ],
      "shots": [
        {"index": 0, "title": "镜头小标题", "duration": 8, "scene": "场景名（必须与 scenes 中某项的 name 完全一致）", "characters": ["该镜头出场的角色名（必须来自 characters 的 name；空镜可为空数组）"], "action": "画面主体动作", "camera": "景别与运镜", "dialogue": "对白或旁白（格式：角色名：台词；无则空字符串）", "imagePrompt": "用于 Qwen-Image 的关键帧中文提示词（写明该镜出场的所有角色名、各自外观要点、场景名、光线、构图，80-130字）", "videoPrompt": "用于 HappyWan 的视频中文提示词（包含镜头运动、出场角色名与动作、光线、环境声，60-120字）"}
      ],
      "songTitle": "歌曲名",
      "lyrics": "完整歌词，带 [Verse]/[Chorus] 段落标签",
      "songPrompt": "提交给 HappyShrimp 2.0 的歌曲提示词（曲风、BPM、乐器、人声、情绪、结构与时长，200-400字）"
    }
    要求：
    - characters 2–4 个（故事只需要 1 个时可 1 个），每个角色外观特征鲜明、彼此可区分；所有镜头里同一角色的外观、服装与发型保持一致；
    - scenes 1–3 个，覆盖不同场景（如室内/室外、日/夜），每个场景给出名称、描述与场景概念图提示词；shots 的 scene 必须等于某个 scenes 的 name；
    - shots 4–6 个，每镜头 5–10 秒，总时长 30–45 秒；多场景切换自然、镜头之间画面连贯；每 3–4 镜可安排一个空镜/氛围镜（characters 为空数组）；
    - 每个 shot 的 characters 只填该镜真实出场的角色名，例如 ["林小满", "陈默"]；对话/动作/画面提示词要与出场角色对应；
    - 歌词与歌曲贴合创意，中文为主；
    - 画面提示词不出现真实明星、品牌商标、水印或文字要求；
    - 所有字段必须存在且为非 null。
    """

    public func generateStoryPlan(title: String, idea: String, style: String) async throws -> StoryPlan {
        let cleanIdea = idea.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanIdea.isEmpty else { throw StudioError.validation("请先填写创作想法。") }
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let user = "片名（可调整）：\(cleanTitle.isEmpty ? "未命名短片" : cleanTitle)\n创作想法：\(cleanIdea)\n风格偏好：\(style.isEmpty ? "由你决定，适合音乐短片" : style)"
        var lastError: Error?
        for attempt in 0..<2 {
            let extra = attempt == 1 ? "\n\n上一次输出不是合法 JSON。请严格只输出一个合法 JSON 对象，不要任何解释或代码块。" : ""
            do {
                let raw = try await chat(system: Self.storySystemPrompt + extra, user: user, maxTokens: 8192, temperature: 0.8)
                guard let json = StoryPlanParser.extractJSONObject(from: raw),
                      let data = json.data(using: .utf8) else {
                    throw StudioError.parse("模型没有返回合法 JSON。")
                }
                var plan = try JSONDecoder().decode(StoryPlan.self, from: data)
                plan.normalize(fallbackTitle: cleanTitle.isEmpty ? "未命名短片" : cleanTitle, fallbackIdea: cleanIdea)
                return plan
            } catch {
                lastError = error
            }
        }
        throw StudioError.parse("剧本生成失败：\(lastError?.localizedDescription ?? "未知错误")")
    }

    // MARK: - HappyShrimp 2.0 (music)

    public func generateSong(title: String,
                             prompt: String,
                             lyrics: String,
                             watermark: Bool? = nil,
                             mp3Destination: URL,
                             wavDestination: URL? = nil,
                             pollInterval: TimeInterval = 4,
                             maxWait: TimeInterval = 900) async throws -> SongResult {
        let base = settings.resolvedMusicBaseUrl
        guard let url = URL(string: base + "/api/v1/services/aigc/music-generation/music-synthesis") else {
            throw StudioError.validation("音乐 API Base URL 格式不正确：\(base)")
        }
        var input: [String: Any] = ["prompt": prompt, "title": title]
        let lyricTrim = lyrics.trimmingCharacters(in: .whitespacesAndNewlines)
        if !lyricTrim.isEmpty { input["lyrics"] = lyricTrim }
        let body: [String: Any] = [
            "model": "happyshrimp-2.0",
            "input": input,
            "parameters": ["enable_aigc_watermark": watermark ?? settings.watermark]
        ]
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("enable", forHTTPHeaderField: "X-DashScope-Async")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let submitSession = makeSession(timeout: 60, resourceTimeout: 180)
        let submitData = try await requestJSON(request, session: submitSession, timeoutMessage: "提交音乐任务超时，请检查网络后重试。")
        guard let submitRoot = try? JSONSerialization.jsonObject(with: submitData) as? [String: Any],
              let output = submitRoot["output"] as? [String: Any],
              let taskId = output["task_id"] as? String, !taskId.isEmpty else {
            throw StudioError.parse("提交音乐任务成功但未返回 task_id：\(APIErrorParser.message(from: submitData, status: 200))")
        }

        let started = Date()
        let statusSession = makeSession(timeout: 45, resourceTimeout: 90)
        while true {
            if Date().timeIntervalSince(started) > maxWait {
                throw StudioError.timeout("音乐任务等待超时（task_id: \(taskId)）。")
            }
            try await sleep(pollInterval)
            let encoded = taskId.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-_"))) ?? taskId
            guard let statusURL = URL(string: base + "/api/v1/tasks/" + encoded) else {
                throw StudioError.validation("音乐任务查询地址无效。")
            }
            var statusReq = URLRequest(url: statusURL)
            statusReq.httpMethod = "GET"
            statusReq.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
            statusReq.setValue("application/json", forHTTPHeaderField: "Accept")
            let data = try await requestJSON(statusReq, session: statusSession, timeoutMessage: "查询音乐任务超时。")
            guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let out = root["output"] as? [String: Any],
                  let rawStatus = out["task_status"] as? String else {
                throw StudioError.parse("音乐任务状态响应格式异常。")
            }
            let status = rawStatus.uppercased()
            if status == "FAILED" || status == "CANCELED" || status == "CANCELLED" || status == "UNKNOWN" {
                let msg = (out["message"] as? String) ?? (out["msg"] as? String) ?? "音乐任务失败（\(status)）"
                let code = (out["code"] as? String) ?? ""
                throw StudioError.server(-1, code.isEmpty ? msg : "\(code): \(msg)")
            }
            if status == "SUCCEEDED" {
                let audioURL = out["audio_url"] as? String
                let rawURL = out["raw_audio_url"] as? String
                var duration: Double?
                if let usage = root["usage"] as? [String: Any] {
                    if let d = usage["output_audio_duration"] as? Double { duration = d }
                    else if let i = usage["output_audio_duration"] as? Int { duration = Double(i) }
                    else if let s = usage["output_audio_duration"] as? String { duration = Double(s) }
                }
                guard let audioURL, !audioURL.isEmpty else {
                    throw StudioError.parse("音乐任务成功但没有返回 audio_url。")
                }
                try await download(audioURL, to: mp3Destination)
                if let rawURL, !rawURL.isEmpty, let wavDestination {
                    try? await download(rawURL, to: wavDestination)
                }
                return SongResult(
                    taskId: taskId,
                    title: out["title"] as? String,
                    lyrics: out["lyrics"] as? String,
                    duration: duration,
                    audioURL: audioURL,
                    rawAudioURL: rawURL
                )
            }
        }
    }

    // MARK: - Qwen-Image (image generation & editing, DashScope sync)

    public func generateImage(prompt: String,
                              referenceImageDataURLs: [String] = [],
                              referenceImageDataURL: String? = nil,
                              model: String? = nil,
                              size: String = "1024*1024",
                              destination: URL) async throws -> ImageResult {
        let endpoint = settings.resolvedImageBaseUrl + "/services/aigc/multimodal-generation/generation"
        guard let url = URL(string: endpoint) else {
            throw StudioError.validation("图像 API Base URL 格式不正确：\(settings.resolvedImageBaseUrl)")
        }
        let usedModel = model ?? settings.imageModel
        var refs: [String] = []
        for r in referenceImageDataURLs where !r.isEmpty { refs.append(r) }
        if let single = referenceImageDataURL, !single.isEmpty { refs.append(single) }
        // qwen-image-3.0 系列最多 3 张参考图；2.1 系列最多 10 张
        let maxRefs = usedModel.contains("3.0") ? 3 : 10
        if refs.count > maxRefs { refs = Array(refs.prefix(maxRefs)) }
        var content: [[String: Any]] = []
        for ref in refs {
            content.append(["image": ref])
        }
        content.append(["text": prompt])
        let body: [String: Any] = [
            "model": usedModel,
            "input": ["messages": [["role": "user", "content": content]]],
            "parameters": [
                "prompt_extend": true,
                "n": 1,
                "size": size
            ]
        ]
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let session = makeSession(timeout: 300, resourceTimeout: 600)
        let data = try await requestJSON(request, session: session, timeoutMessage: "图像生成超时（模型：\(usedModel)），请稍后重试。")
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let output = root["output"] as? [String: Any],
              let choices = output["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let parts = message["content"] as? [[String: Any]],
              let imageValue = parts.compactMap({ $0["image"] as? String }).first,
              !imageValue.isEmpty else {
            throw StudioError.parse("图像生成响应缺少图片地址：\(APIErrorParser.message(from: data, status: 200))")
        }
        if imageValue.hasPrefix("data:") {
            let base64 = imageValue.split(separator: ",", maxSplits: 1).last.map(String.init) ?? ""
            guard let decoded = Data(base64Encoded: base64) else { throw StudioError.parse("图像 base64 解码失败。") }
            try FileTools.write(decoded, to: destination)
        } else {
            try await download(imageValue, to: destination, session: session)
        }
        return ImageResult(path: destination, model: usedModel)
    }

    // MARK: - HappyWan (video)

    /// Convenience wrapper: first-frame image-to-video (reference_task_type=auto).
    public func generateVideo(prompt: String,
                              firstFrameDataURL: String? = nil,
                              duration: Int? = nil,
                              resolution: String? = nil,
                              model: String? = nil,
                              ratio: String = "16:9",
                              watermark: Bool? = nil,
                              returnLastFrame: Bool = false,
                              lastFrameDestination: URL? = nil,
                              destination: URL,
                              pollInterval: TimeInterval = 8,
                              maxWait: TimeInterval = 1200) async throws -> VideoResult {
        var media: [WanMediaItem] = []
        if let ff = firstFrameDataURL, !ff.isEmpty {
            media.append(WanMediaItem(type: "first_frame", url: ff))
        }
        return try await generateVideo(
            prompt: prompt,
            media: media,
            taskType: "auto",
            ratio: firstFrameDataURL == nil ? ratio : "adaptive",
            duration: duration,
            resolution: resolution,
            model: model,
            watermark: watermark,
            returnLastFrame: returnLastFrame,
            lastFrameDestination: lastFrameDestination,
            destination: destination,
            pollInterval: pollInterval,
            maxWait: maxWait
        )
    }

    /// General HappyWan call: supports first/last frame, all-modal reference, video edit and extend.
    /// taskType: "auto" (text/i2v/first-last), "reference", "edit", "extend".
    public func generateVideo(prompt: String,
                              media: [WanMediaItem],
                              taskType: String = "auto",
                              ratio: String = "16:9",
                              duration: Int? = nil,
                              resolution: String? = nil,
                              model: String? = nil,
                              watermark: Bool? = nil,
                              returnLastFrame: Bool = false,
                              lastFrameDestination: URL? = nil,
                              destination: URL,
                              pollInterval: TimeInterval = 8,
                              maxWait: TimeInterval = 1200) async throws -> VideoResult {
        let base = settings.resolvedVideoBaseUrl
        guard let url = URL(string: base + "/api/v1/services/aigc/video-generation/video-synthesis") else {
            throw StudioError.validation("视频 API Base URL 格式不正确：\(base)")
        }
        let usedModel = model ?? settings.videoModel
        let usedResolution = resolution ?? settings.videoResolution
        let usedDuration: Int
        if taskType == "edit" {
            usedDuration = -1
        } else if let duration {
            usedDuration = duration == -1 ? -1 : min(45, max(2, duration))
        } else {
            usedDuration = min(45, max(2, settings.videoDuration))
        }
        let usedRatio = (taskType == "edit" || taskType == "extend") ? "adaptive" : ratio
        var input: [String: Any] = ["prompt": prompt]
        if !media.isEmpty {
            input["media"] = media.map { ["type": $0.type, "url": $0.url] }
        }
        let parameters: [String: Any] = [
            "reference_task_type": taskType,
            "resolution": usedResolution,
            "ratio": usedRatio,
            "duration": usedDuration,
            "audio": true,
            "watermark": watermark ?? settings.watermark,
            "return_last_frame": returnLastFrame
        ]
        let body: [String: Any] = ["model": usedModel, "input": input, "parameters": parameters]
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("enable", forHTTPHeaderField: "X-DashScope-Async")
        if media.contains(where: { $0.url.hasPrefix("oss://") }) {
            request.setValue("enable", forHTTPHeaderField: "X-DashScope-OssResourceResolve")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let submitSession = makeSession(timeout: 60, resourceTimeout: 180)
        let submitData = try await requestJSON(request, session: submitSession, timeoutMessage: "提交视频任务超时，请检查网络后重试。")
        guard let submitRoot = try? JSONSerialization.jsonObject(with: submitData) as? [String: Any],
              let output = submitRoot["output"] as? [String: Any],
              let taskId = output["task_id"] as? String, !taskId.isEmpty else {
            throw StudioError.parse("提交视频任务成功但未返回 task_id：\(APIErrorParser.message(from: submitData, status: 200))")
        }

        let started = Date()
        let statusSession = makeSession(timeout: 45, resourceTimeout: 90)
        while true {
            if Date().timeIntervalSince(started) > maxWait {
                throw StudioError.timeout("视频任务等待超时（task_id: \(taskId)）。")
            }
            try await sleep(pollInterval)
            let encoded = taskId.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-_"))) ?? taskId
            guard let statusURL = URL(string: base + "/api/v1/tasks/" + encoded) else {
                throw StudioError.validation("视频任务查询地址无效。")
            }
            var statusReq = URLRequest(url: statusURL)
            statusReq.httpMethod = "GET"
            statusReq.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
            statusReq.setValue("application/json", forHTTPHeaderField: "Accept")
            let data = try await requestJSON(statusReq, session: statusSession, timeoutMessage: "查询视频任务超时。")
            guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let out = root["output"] as? [String: Any],
                  let rawStatus = out["task_status"] as? String else {
                throw StudioError.parse("视频任务状态响应格式异常。")
            }
            let status = rawStatus.uppercased()
            if status == "FAILED" || status == "CANCELED" || status == "CANCELLED" || status == "UNKNOWN" {
                let msg = (out["message"] as? String) ?? (out["msg"] as? String) ?? "视频任务失败（\(status)）"
                let code = (out["code"] as? String) ?? ""
                throw StudioError.server(-1, code.isEmpty ? msg : "\(code): \(msg)")
            }
            if status == "SUCCEEDED" {
                guard let videoURL = out["video_url"] as? String, !videoURL.isEmpty else {
                    throw StudioError.parse("视频任务成功但没有返回 video_url。")
                }
                try await download(videoURL, to: destination)
                var outDuration: Double?
                if let usage = root["usage"] as? [String: Any] {
                    if let d = usage["output_video_duration"] as? Double { outDuration = d }
                    else if let i = usage["output_video_duration"] as? Int { outDuration = Double(i) }
                }
                let lastURL = out["last_frame_url"] as? String
                var lastPath: String? = nil
                if let lastURL, !lastURL.isEmpty, let lastFrameDestination {
                    try? await download(lastURL, to: lastFrameDestination)
                    if FileManager.default.fileExists(atPath: lastFrameDestination.path) {
                        lastPath = lastFrameDestination.path
                    }
                }
                return VideoResult(taskId: taskId, path: destination, duration: outDuration, resolution: usedResolution, remoteURL: videoURL, lastFrameURL: lastURL, lastFramePath: lastPath)
            }
        }
    }

    // MARK: - DashScope temporary file upload (for HappyWan video edit / extend)

    /// Uploads local bytes to DashScope temporary storage (Beijing) and returns an oss:// URL valid for 48h.
    /// The model name must match the model used later (e.g. happywan / happywan-prime).
    public func uploadTemporaryFile(data: Data, filename: String, model: String? = nil) async throws -> String {
        let usedModel = model ?? settings.videoModel
        let encodedModel = usedModel.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? usedModel
        guard let policyURL = URL(string: "https://dashscope.aliyuncs.com/api/v1/uploads?action=getPolicy&model=\(encodedModel)") else {
            throw StudioError.validation("上传凭证地址无效。")
        }
        var policyReq = URLRequest(url: policyURL)
        policyReq.httpMethod = "GET"
        policyReq.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        policyReq.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let session = makeSession(timeout: 60, resourceTimeout: 300)
        let policyData = try await requestJSON(policyReq, session: session, timeoutMessage: "获取上传凭证超时。")
        guard let root = try? JSONSerialization.jsonObject(with: policyData) as? [String: Any],
              let info = root["data"] as? [String: Any],
              let host = info["upload_host"] as? String,
              let uploadDir = info["upload_dir"] as? String,
              let ossKeyId = info["oss_access_key_id"] as? String,
              let policy = info["policy"] as? String,
              let signature = info["signature"] as? String else {
            throw StudioError.parse("上传凭证响应异常：\(APIErrorParser.message(from: policyData, status: 200))")
        }
        let acl = (info["x_oss_object_acl"] as? String) ?? "private"
        let forbid = (info["x_oss_forbid_overwrite"] as? String) ?? "true"
        let safeName = filename.replacingOccurrences(of: "/", with: "_")
        let key = "\(uploadDir)/\(safeName)"
        guard let uploadURL = URL(string: host) else { throw StudioError.validation("上传地址无效。") }

        let boundary = "HappyStudioBoundary-\(UUID().uuidString)"
        var body = Data()
        func appendField(_ name: String, _ value: String) {
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n".data(using: .utf8)!)
            body.append(value.data(using: .utf8)!)
            body.append("\r\n".data(using: .utf8)!)
        }
        appendField("OSSAccessKeyId", ossKeyId)
        appendField("policy", policy)
        appendField("Signature", signature)
        appendField("key", key)
        appendField("x-oss-object-acl", acl)
        appendField("x-oss-forbid-overwrite", forbid)
        appendField("success_action_status", "200")
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"\(safeName)\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: application/octet-stream\r\n\r\n".data(using: .utf8)!)
        body.append(data)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)

        var req = URLRequest(url: uploadURL)
        req.httpMethod = "POST"
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        req.httpBody = body
        _ = try await requestJSON(req, session: makeSession(timeout: 300, resourceTimeout: 900), timeoutMessage: "上传视频到临时存储超时。")
        return "oss://\(key)"
    }

}
