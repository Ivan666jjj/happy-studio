import Foundation

public enum FfmpegLocator {
    public static func find() -> String? {
        var candidates: [String] = []
        if let env = ProcessInfo.processInfo.environment["HAPPYSTUDIO_FFMPEG"]?.trimmingCharacters(in: .whitespacesAndNewlines), !env.isEmpty {
            candidates.append(env)
        }
        if let res = Bundle.main.resourceURL {
            candidates.append(res.appendingPathComponent("bin/ffmpeg").path)
        }
        if let exe = Bundle.main.executableURL {
            let dir = exe.deletingLastPathComponent()
            candidates.append(dir.appendingPathComponent("ffmpeg").path)
            candidates.append(dir.appendingPathComponent("../Resources/bin/ffmpeg").standardizedFileURL.path)
        }
        candidates.append(contentsOf: [
            "/opt/homebrew/bin/ffmpeg",
            "/usr/local/bin/ffmpeg",
            NSHomeDirectory() + "/.local/bin/ffmpeg",
            "/usr/bin/ffmpeg"
        ])
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }
}

public struct AssemblyClip: Sendable {
    public var url: URL
    public var duration: Double?

    public init(url: URL, duration: Double? = nil) {
        self.url = url
        self.duration = duration
    }
}

public struct AssemblyOptions: Sendable {
    public var clips: [AssemblyClip]
    public var audioURL: URL?
    public var outputURL: URL
    public var width: Int
    public var height: Int
    public var fps: Int
    public var transition: String   // "fade" or "none"
    public var fadeDuration: Double
    public var loopAudio: Bool

    public init(clips: [AssemblyClip],
                audioURL: URL? = nil,
                outputURL: URL,
                width: Int = 1280,
                height: Int = 720,
                fps: Int = 24,
                transition: String = "fade",
                fadeDuration: Double = 0.3,
                loopAudio: Bool = true) {
        self.clips = clips
        self.audioURL = audioURL
        self.outputURL = outputURL
        self.width = width
        self.height = height
        self.fps = fps
        self.transition = transition
        self.fadeDuration = fadeDuration
        self.loopAudio = loopAudio
    }
}

public struct AssemblyResult: Sendable {
    public var path: URL
    public var duration: Double
    public var clipCount: Int
}

/// Local ffmpeg-based final cut assembly: normalize/resize clips, concat with optional crossfade, lay the theme song on top.
public enum MediaAssembler {
    public static func assemble(_ options: AssemblyOptions, ffmpegPath: String? = nil) throws -> AssemblyResult {
        guard let ff = ffmpegPath ?? FfmpegLocator.find() else {
            throw StudioError.validation("找不到 ffmpeg。请把 ffmpeg 放到 App 的 Resources/bin/ffmpeg，或设置 HAPPYSTUDIO_FFMPEG。")
        }
        guard !options.clips.isEmpty else {
            throw StudioError.validation("没有可合成的镜头。")
        }
        for c in options.clips where !FileManager.default.fileExists(atPath: c.url.path) {
            throw StudioError.validation("镜头文件不存在：\(c.url.lastPathComponent)")
        }

        let durations: [Double] = options.clips.map { clip in
            if let d = clip.duration, d > 0.1 { return d }
            return probeDuration(path: clip.url.path, ffmpegPath: ff) ?? 5.0
        }
        let n = options.clips.count
        let fade = max(0.0, min(options.fadeDuration, 1.0))
        let useFade = options.transition == "fade" && n > 1 && fade > 0.01

        var args: [String] = ["-y", "-nostdin", "-hide_banner", "-loglevel", "error"]
        for c in options.clips {
            args += ["-i", c.url.path]
        }
        var songInputIndex: Int? = nil
        if let audio = options.audioURL, FileManager.default.fileExists(atPath: audio.path) {
            songInputIndex = n
            if options.loopAudio { args += ["-stream_loop", "-1"] }
            args += ["-i", audio.path]
        }

        var filters: [String] = []
        let W = options.width
        let H = options.height
        let FPS = options.fps
        for i in 0..<n {
            let d = String(format: "%.3f", durations[i])
            filters.append("[\(i):v]scale=\(W):\(H):force_original_aspect_ratio=increase,crop=\(W):\(H),setsar=1,fps=\(FPS),format=yuv420p,trim=duration=\(d),setpts=PTS-STARTPTS,fps=\(FPS),settb=AVTB[v\(i)]")
            if songInputIndex == nil {
                filters.append("[\(i):a]aresample=48000,aformat=sample_fmts=fltp:channel_layouts=stereo,atrim=duration=\(d),asetpts=PTS-STARTPTS[a\(i)]")
            }
        }

        var videoOut = "v0"
        var audioOut: String? = nil

        if useFade {
            var prev = "v0"
            var cumulative = durations[0]
            for i in 1..<n {
                let offset = max(0.0, cumulative - fade)
                let label = "vx\(i)"
                filters.append("[\(prev)][v\(i)]xfade=transition=fade:duration=\(String(format: "%.3f", fade)):offset=\(String(format: "%.3f", offset))[\(label)]")
                prev = label
                cumulative = cumulative + durations[i] - fade
            }
            videoOut = prev
            if songInputIndex == nil {
                var aprev = "a0"
                for i in 1..<n {
                    let alabel = "ax\(i)"
                    filters.append("[\(aprev)][a\(i)]acrossfade=d=\(String(format: "%.3f", fade)):c1=tri:c2=tri[\(alabel)]")
                    aprev = alabel
                }
                audioOut = aprev
            }
        } else if n == 1 {
            videoOut = "v0"
            if songInputIndex == nil { audioOut = "a0" }
        } else {
            var inputs = ""
            for i in 0..<n {
                inputs += "[v\(i)]"
                if songInputIndex == nil { inputs += "[a\(i)]" }
            }
            if songInputIndex == nil {
                filters.append("\(inputs)concat=n=\(n):v=1:a=1[vout][aout]")
                audioOut = "aout"
            } else {
                filters.append("\(inputs)concat=n=\(n):v=1:a=0[vout]")
            }
            videoOut = "vout"
        }

        args += ["-filter_complex", filters.joined(separator: ";"), "-map", "[\(videoOut)]"]
        if let idx = songInputIndex {
            args += ["-map", "\(idx):a", "-shortest"]
        } else if let a = audioOut {
            args += ["-map", "[\(a)]"]
        }
        if songInputIndex != nil || audioOut != nil {
            args += ["-c:a", "aac", "-b:a", "192k"]
        }
        args += [
            "-c:v", "libx264", "-preset", "veryfast", "-crf", "20", "-pix_fmt", "yuv420p",
            "-movflags", "+faststart", "-r", "\(FPS)", options.outputURL.path
        ]

        try FileManager.default.createDirectory(at: options.outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let (status, stderr) = try runProcess(ff, args)
        guard status == 0, FileManager.default.fileExists(atPath: options.outputURL.path) else {
            throw StudioError.io("ffmpeg 合成失败：\(stderr.suffix(600))")
        }
        let fallback = durations.reduce(0, +) - (useFade ? fade * Double(n - 1) : 0)
        let outDur = probeDuration(path: options.outputURL.path, ffmpegPath: ff) ?? fallback
        return AssemblyResult(path: options.outputURL, duration: outDur, clipCount: n)
    }

    /// Decode any local audio file (MP3 / WAV / M4A / FLAC …) to a 192k MP3 for local song import.
    public static func transcodeAudioToMP3(source: URL, destination: URL, bitrate: String = "192k", ffmpegPath: String? = nil) throws {
        guard let ff = ffmpegPath ?? FfmpegLocator.find() else {
            throw StudioError.validation("找不到 ffmpeg。请把 ffmpeg 放到 App 的 Resources/bin/ffmpeg，或设置 HAPPYSTUDIO_FFMPEG。")
        }
        guard FileManager.default.fileExists(atPath: source.path) else {
            throw StudioError.validation("找不到音频文件：\(source.lastPathComponent)")
        }
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        let args = [
            "-y", "-nostdin", "-hide_banner", "-loglevel", "error",
            "-i", source.path, "-vn", "-map", "0:a:0",
            "-c:a", "libmp3lame", "-b:a", bitrate, destination.path
        ]
        let (status, stderr) = try runProcess(ff, args)
        guard status == 0, FileManager.default.fileExists(atPath: destination.path) else {
            throw StudioError.io("音频导入失败（可能是受保护或不支持的格式）：\(stderr.suffix(300))")
        }
    }

    public static func probeDuration(path: String, ffmpegPath: String? = nil) -> Double? {
        guard let ff = ffmpegPath ?? FfmpegLocator.find() else { return nil }
        guard let (_, stderr) = try? runProcess(ff, ["-hide_banner", "-i", path]) else { return nil }
        let pattern = "Duration: (\\d+):(\\d+):([0-9.]+)"
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let m = regex.firstMatch(in: stderr, range: NSRange(stderr.startIndex..., in: stderr)),
              let h = Range(m.range(at: 1), in: stderr),
              let mi = Range(m.range(at: 2), in: stderr),
              let s = Range(m.range(at: 3), in: stderr) else { return nil }
        let hh = Double(stderr[h]) ?? 0
        let mm = Double(stderr[mi]) ?? 0
        let ss = Double(stderr[s]) ?? 0
        return hh * 3600 + mm * 60 + ss
    }

    private static func runProcess(_ exec: String, _ args: [String]) throws -> (Int32, String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: exec)
        p.arguments = args
        let errPipe = Pipe()
        p.standardError = errPipe
        p.standardOutput = FileHandle.nullDevice
        do {
            try p.run()
        } catch {
            throw StudioError.io("无法启动 ffmpeg：\(error.localizedDescription)")
        }
        let data = errPipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, String(data: data, encoding: .utf8) ?? "")
    }
}
