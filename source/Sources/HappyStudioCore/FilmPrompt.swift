import Foundation

public struct FilmPromptResult: Sendable {
    public var prompt: String
    public var duration: Int
    public var includedShots: Int
}

/// Builds a timestamped multi-shot HappyWan prompt (e.g. 0–8s 镜头1… 8–17s 镜头2…) for one-shot MV generation.
public enum FilmPromptBuilder {
    public static func build(shots: [ShotPlan],
                             style: String = "",
                             maxDuration: Int = 45,
                             songTitle: String = "",
                             hasAudioReference: Bool = false,
                             hasImageReference: Bool = false,
                             referenceLegend: String = "") -> FilmPromptResult {
        let sorted = shots.sorted { $0.index < $1.index }
        let cap = min(45, max(2, maxDuration))
        var lines: [String] = []
        var cursor = 0
        var used = 0

        for (i, shot) in sorted.enumerated() {
            let remaining = cap - cursor
            if remaining < 2 { break }
            var d = Int(shot.duration.rounded())
            if d < 2 { d = 5 }
            d = min(d, remaining)
            if remaining - d == 1 { d = remaining }
            let start = cursor
            let end = cursor + d
            let sceneName = shot.scene.trimmingCharacters(in: .whitespacesAndNewlines)
            let cast = shot.characters.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            var meta: [String] = []
            if !sceneName.isEmpty { meta.append("场景：\(sceneName)") }
            if !cast.isEmpty { meta.append("角色：\(cast.joined(separator: "、"))") }
            let metaText = meta.isEmpty ? "" : "（\(meta.joined(separator: "；"))）"
            var line = "\(start)–\(end)s｜镜头\(i + 1) \(shot.title)\(metaText)：\(shot.videoPrompt.trimmingCharacters(in: .whitespacesAndNewlines))"
            let dialogue = shot.dialogue.trimmingCharacters(in: .whitespacesAndNewlines)
            if !dialogue.isEmpty {
                line += "；对白：“\(dialogue)”"
            }
            lines.append(line)
            cursor = end
            used += 1
            if cursor >= cap { break }
        }

        let total = max(2, cursor)
        var parts: [String] = []
        parts.append("生成一条 \(total) 秒的电影感音乐短片（MV），多镜头叙事、连续剪辑，角色与画面风格统一。")
        parts.append("镜头安排（按时间顺序连贯推进，镜头之间自然衔接）：")
        parts.append(contentsOf: lines.map { "· " + $0 })

        var notes: [String] = []
        if !referenceLegend.isEmpty {
            notes.append("参考素材：\(referenceLegend)。角色外观、服装与场景风格在各镜头保持一致。")
        } else if hasImageReference {
            notes.append("角色外观与场景风格参考所给图片，各镜头保持同一人物面部、发型与服装。")
        }
        if !style.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            notes.append("视觉风格：\(style)。")
        }
        notes.append(hasAudioReference
                     ? "声音：原生音画，使用参考音频（主题曲《\(songTitle)》）作为配乐，音乐节奏与镜头切换对齐，环境声与对白按镜头描述同步。"
                     : "声音：原生音画，配乐为原创背景音乐，环境声与对白按镜头描述同步。")
        notes.append("画面无文字、无水印、无 logo；结尾干净收束。")
        parts.append(notes.joined(separator: "\n"))

        return FilmPromptResult(prompt: parts.joined(separator: "\n\n"), duration: total, includedShots: used)
    }
}
