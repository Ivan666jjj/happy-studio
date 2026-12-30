import SwiftUI
import AppKit
import AVKit
import UniformTypeIdentifiers
import HappyStudioCore

enum WorkspaceTab: String, CaseIterable {
    case script = "剧本 · 分镜"
    case music = "音乐"
    case art = "美术 · 定妆"
    case video = "镜头 · 成片"
}

struct ProjectWorkspaceView: View {
    @EnvironmentObject var store: StudioStore
    let projectID: String
    @State private var tab: WorkspaceTab

    init(projectID: String) {
        self.projectID = projectID
        let initial = ProcessInfo.processInfo.environment["HAPPYSTUDIO_INITIAL_TAB"]?.lowercased() ?? "script"
        switch initial {
        case "music": _tab = State(initialValue: .music)
        case "art": _tab = State(initialValue: .art)
        case "video": _tab = State(initialValue: .video)
        default: _tab = State(initialValue: .script)
        }
    }

    private var project: StudioProject? { store.project(projectID) }

    var body: some View {
        Group {
            if let p = project {
                VStack(spacing: 0) {
                    header(p)
                        .background(Theme.card)
                    tabBar(p)
                        .background(Theme.card)
                    Rectangle().fill(Theme.line).frame(height: 1)
                    ScrollView {
                        tabContent
                            .padding(.horizontal, 24)
                            .padding(.top, 16)
                            .padding(.bottom, 44)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .background(Theme.bg)
                }
                .background(Theme.bg)
            } else {
                Text("项目不存在或已被删除")
                    .font(Theme.ui(13))
                    .foregroundColor(Theme.muted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.bg)
            }
        }
        .onAppear {
            switch (ProcessInfo.processInfo.environment["HAPPYSTUDIO_INITIAL_TAB"] ?? "").lowercased() {
            case "music": tab = .music
            case "art": tab = .art
            case "video": tab = .video
            case "script": tab = .script
            default: break
            }
        }
    }

    @ViewBuilder
    private var tabContent: some View {
        switch tab {
        case .script: ScriptTabView(projectID: projectID)
        case .music: MusicTabView(projectID: projectID)
        case .art: ArtTabView(projectID: projectID)
        case .video: VideoTabView(projectID: projectID)
        }
    }

    private func header(_ p: StudioProject) -> some View {
        let planDone = p.plan != nil
        let imgDone = p.images.filter { $0.status == "succeeded" }.count + p.scenes.filter { $0.status == "succeeded" }.count
        let imgTotal = p.images.count + p.scenes.count
        let vidDone = p.videos.filter { $0.status == "succeeded" }.count
        let songStatus = p.song?.status ?? "idle"
        let imgColor = imgDone > 0 ? Theme.success : Theme.muted
        let vidColor = vidDone > 0 ? Theme.success : Theme.muted
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                TextField("项目名称", text: store.projectBinding(projectID, \.title, default: "未命名项目"))
                    .textFieldStyle(.plain)
                    .font(Theme.ui(22, .bold))
                    .foregroundColor(Theme.ink)
                Spacer(minLength: 10)
                HStack(spacing: 8) {
                    Button("试跑首镜") {
                        Task { await store.runQuickPipeline(projectID) }
                    }
                    .secondaryButton(compact: true)
                    .disabled(store.isWorking(projectID))
                    Button {
                        Task { await store.runFullPipeline(projectID) }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "play.fill")
                                .font(.system(size: 10, weight: .bold))
                            Text("一键生成全部")
                        }
                    }
                    .primaryButton()
                    .disabled(store.isWorking(projectID))
                    .help("并发绘制全部角色定妆、场景与分镜关键帧，按顺序生成全部镜头，并自动合成成片")
                }
            }
            HStack(alignment: .center, spacing: 12) {
                StudioTextEditor(placeholder: "创作想法", text: store.projectBinding(projectID, \.idea, default: ""), minHeight: 44)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                StudioTextField(placeholder: "风格偏好", text: store.projectBinding(projectID, \.style, default: ""))
                    .frame(width: 240, height: 46)
            }
            if store.isBusy(projectID) {
                BusyBanner(text: store.busyText(projectID))
            }
            HStack(spacing: 7) {
                StatusChip(text: "剧本 \(planDone ? "已完成" : "未开始")", color: planDone ? Theme.success : Theme.muted)
                StatusChip(text: "歌曲 \(statusLabel(songStatus))", color: statusColor(songStatus))
                StatusChip(text: "定妆/场景/关键帧 \(imgDone)/\(imgTotal)", color: imgColor)
                StatusChip(text: "镜头 \(vidDone)/\(p.videos.count)", color: vidColor)
                Spacer()
                Text("一键全流程：图片按并发数同时绘制 → 逐镜生成 → 自动合成成片")
                    .font(Theme.ui(10.5))
                    .foregroundColor(Theme.muted)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 16)
        .padding(.bottom, 12)
    }

    private func tabBar(_ p: StudioProject) -> some View {
        HStack(spacing: 10) {
            HStack(spacing: 2) {
                ForEach(WorkspaceTab.allCases, id: \.self) { t in
                    let selected = tab == t
                    Button {
                        tab = t
                    } label: {
                        HStack(spacing: 5) {
                            Text(t.rawValue)
                            if t == .script, p.plan != nil {
                                tabBadge("\(p.plan?.shots.count ?? 0) 镜", selected: selected)
                            }
                            if t == .music, p.song?.status == "succeeded" {
                                tabBadge("✓", selected: selected)
                            }
                            if t == .art {
                                tabBadge("\(p.images.filter { $0.status == "succeeded" }.count + p.scenes.filter { $0.status == "succeeded" }.count)", selected: selected)
                            }
                            if t == .video {
                                tabBadge("\(p.videos.filter { $0.status == "succeeded" }.count)", selected: selected)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(selected ? Theme.segmentSelected : Color.clear)
                                .shadow(color: selected ? Color.black.opacity(0.08) : .clear, radius: 4, x: 0, y: 1)
                        )
                        .foregroundColor(selected ? Theme.ink : Theme.muted)
                        .font(Theme.ui(12.5, selected ? .semibold : .medium))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.input))
            Spacer()
            HStack(spacing: 5) {
                QwenMark(size: 11)
                Text("本地保存 · 自带 Key 按量计费")
                    .font(Theme.ui(10.5))
                    .foregroundColor(Theme.muted)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 9)
    }

    private func tabBadge(_ text: String, selected: Bool) -> some View {
        Text(text)
            .font(Theme.mono(9.5, .semibold))
            .foregroundColor(selected ? Theme.clayDeep : Theme.muted)
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(selected ? Theme.claySoft : Theme.card2))
    }
}

// MARK: - Script tab

struct ScriptTabView: View {
    @EnvironmentObject var store: StudioStore
    let projectID: String

    private var project: StudioProject? { store.project(projectID) }

    var body: some View {
        if let p = project {
            if let plan = p.plan {
                VStack(alignment: .leading, spacing: 12) {
                    storyCard(plan)
                    scenesCard(plan)
                    charactersCard(plan)
                    shotsCard(plan)
                    lyricsCard(plan)
                    HStack(spacing: 10) {
                        Button("重新生成剧本（重置分镜/图片/视频）") {
                            Task { await store.runScript(projectID) }
                        }
                        .secondaryButton(compact: true)
                        .disabled(store.isWorking(projectID))
                        Spacer()
                        InfoNote(text: "由 \(store.settings.textModel) 生成；所有文字可修改后再生成下游内容。")
                    }
                }
            } else {
                EmptyStateCard(
                    title: "先让 Qwen 写好故事与分镜",
                    message: "输入的想法会变成：故事梗概、1–2 个角色定妆设定、3–5 个镜头、完整歌词和歌曲提示词。",
                    buttonTitle: "AI 生成剧本 · 分镜 · 歌词"
                ) {
                    Task { await store.runScript(projectID) }
                }
                .disabled(store.isWorking(projectID))
            }
        }
    }

    private func storyCard(_ plan: StoryPlan) -> some View {
        let total = Int(plan.shots.reduce(0) { $0 + $1.duration })
        return VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: plan.title.isEmpty ? "故事" : plan.title, subtitle: plan.logline.isEmpty ? "故事梗概" : plan.logline)
            if !plan.synopsis.isEmpty {
                Text(plan.synopsis)
                    .font(Theme.ui(12.5))
                    .foregroundColor(Theme.ink2)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                if !plan.style.isEmpty { StatusChip(text: "风格：\(plan.style)", color: Theme.sage) }
                StatusChip(text: "\(plan.characters.count) 个角色", color: Theme.clayDeep)
                StatusChip(text: "\(plan.shots.count) 个镜头 · \(total) 秒", color: Theme.muted)
            }
        }
        .studioCard(padding: 16)
    }

    private func scenesCard(_ plan: StoryPlan) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "场景", subtitle: "\(plan.scenes.count) 个场景 · 用于场景概念图与关键帧 / 整片参考")
            if plan.scenes.isEmpty {
                InfoNote(text: "没有场景列表（旧剧本）；重新生成剧本后会自动生成 1–3 个场景。")
            }
            ForEach(plan.scenes) { sc in
                HStack(alignment: .top, spacing: 8) {
                    Text(sc.name)
                        .font(Theme.ui(12.5, .semibold))
                        .foregroundColor(Theme.ink)
                        .frame(width: 110, alignment: .leading)
                    Text(sc.description)
                        .font(Theme.ui(12))
                        .foregroundColor(Theme.ink2)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.card2))
            }
        }
        .studioCard(padding: 16)
    }

    private func charactersCard(_ plan: StoryPlan) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "角色小传", subtitle: "外观描述会用于 Qwen-Image 角色定妆")
            ForEach(plan.characters) { c in
                VStack(alignment: .leading, spacing: 5) {
                    Text(c.name).font(Theme.displayBold(16)).foregroundColor(Theme.ink)
                    charRow("外观", c.appearance)
                    charRow("性格", c.personality)
                    charRow("声音", c.voice)
                    charRow("服装", c.wardrobe)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.card2))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.line.opacity(0.9), lineWidth: 1))
            }
        }
        .studioCard(padding: 16)
    }

    @ViewBuilder
    private func charRow(_ k: String, _ v: String) -> some View {
        if !v.isEmpty {
            HStack(alignment: .top, spacing: 6) {
                Text(k)
                    .font(Theme.ui(11, .semibold))
                    .foregroundColor(Theme.muted)
                    .frame(width: 32, alignment: .leading)
                Text(v)
                    .font(Theme.ui(12))
                    .foregroundColor(Theme.ink2)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func shotsCard(_ plan: StoryPlan) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "分镜", subtitle: "每个镜头包含场景 / 动作 / 运镜 / 关键帧提示词 / 视频提示词")
            ForEach(plan.shots) { shot in
                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 8) {
                        Text("镜头 \(shot.index + 1)")
                            .font(Theme.mono(10.5, .bold))
                            .foregroundColor(Theme.clay)
                        Text(shot.title)
                            .font(Theme.displayBold(16))
                            .foregroundColor(Theme.ink)
                        Spacer()
                        Text("\(Int(shot.duration.rounded())) 秒")
                            .font(Theme.mono(10.5))
                            .foregroundColor(Theme.muted)
                    }
                    infoRow("场景", shot.scene)
                    HStack(spacing: 8) {
                        Text("出场角色")
                            .font(Theme.ui(11, .semibold))
                            .foregroundColor(Theme.muted)
                            .frame(width: 48, alignment: .leading)
                        StudioTextField(placeholder: "角色名用顿号分隔，如：林小满、陈默（留空＝全部角色）", text: store.shotCharactersBinding(projectID, shotIndex: shot.index))
                    }
                    infoRow("动作", shot.action)
                    infoRow("运镜", shot.camera)
                    infoRow("对白", shot.dialogue)
                    FieldLabel(text: "关键帧提示词（Qwen-Image）")
                    StudioTextEditor(placeholder: "关键帧提示词", text: store.shotBinding(projectID, shotIndex: shot.index, \.imagePrompt), minHeight: 58)
                    FieldLabel(text: "视频提示词（HappyWan）")
                    StudioTextEditor(placeholder: "视频提示词", text: store.shotBinding(projectID, shotIndex: shot.index, \.videoPrompt), minHeight: 58)
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.card2))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.line.opacity(0.9), lineWidth: 1))
            }
        }
        .studioCard(padding: 16)
    }

    @ViewBuilder
    private func infoRow(_ k: String, _ v: String) -> some View {
        if !v.isEmpty {
            HStack(alignment: .top, spacing: 6) {
                Text(k)
                    .font(Theme.ui(11, .semibold))
                    .foregroundColor(Theme.muted)
                    .frame(width: 32, alignment: .leading)
                Text(v)
                    .font(Theme.ui(12))
                    .foregroundColor(Theme.ink2)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func lyricsCard(_ plan: StoryPlan) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "主题曲", subtitle: "歌曲名、歌词与歌曲提示词（HappyShrimp 2.0）")
            FieldLabel(text: "歌曲名")
            StudioTextField(placeholder: "歌曲名", text: store.planBinding(projectID, \.songTitle, default: ""))
            FieldLabel(text: "歌词")
            StudioTextEditor(placeholder: "歌词", text: store.planBinding(projectID, \.lyrics, default: ""), minHeight: 170)
            FieldLabel(text: "歌曲提示词")
            StudioTextEditor(placeholder: "歌曲提示词", text: store.planBinding(projectID, \.songPrompt, default: ""), minHeight: 110)
        }
        .studioCard(padding: 16)
    }
}

// MARK: - Music tab

struct MusicTabView: View {
    @EnvironmentObject var store: StudioStore
    let projectID: String
    @State private var showSongImporter = false

    private var project: StudioProject? { store.project(projectID) }

    var body: some View {
        if let p = project {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "主题曲", subtitle: "HappyShrimp 2.0 · ¥0.20/首（无参考）· 同次返回 MP3 + WAV · 最长 10 分钟", trailing: "happyshrimp-2.0")
                if p.plan != nil {
                    VStack(alignment: .leading, spacing: 8) {
                        FieldLabel(text: "歌曲名")
                        StudioTextField(placeholder: "歌曲名", text: store.planBinding(projectID, \.songTitle, default: ""))
                        FieldLabel(text: "歌词")
                        StudioTextEditor(placeholder: "歌词", text: store.planBinding(projectID, \.lyrics, default: ""), minHeight: 140)
                        FieldLabel(text: "歌曲提示词")
                        StudioTextEditor(placeholder: "歌曲提示词", text: store.planBinding(projectID, \.songPrompt, default: ""), minHeight: 96)
                    }
                    .studioCard(padding: 16)
                } else {
                    InfoNote(text: "还没有剧本与歌词：也可以直接点下面的按钮，用项目想法生成一首主题曲；建议先到「剧本 · 分镜」生成完整歌词。")
                }
                HStack(spacing: 10) {
                    Button(p.song?.status == "succeeded" ? "重新生成主题曲" : "生成主题曲（HappyShrimp 2.0）") {
                        Task { await store.runSong(projectID) }
                    }
                    .primaryButton()
                    .disabled(store.isWorking(projectID))
                    Button("导入歌曲文件") { showSongImporter = true }
                        .secondaryButton()
                        .disabled(store.isWorking(projectID))
                    if store.isBusy(projectID) { ProgressView().controlSize(.small) }
                    Spacer()
                    InfoNote(text: "通常 1–2 分钟完成；也可导入本地 MP3 / WAV / M4A 等音频作为主题曲。")
                }
                if let song = p.song, song.status != "idle" {
                    songCard(song)
                }
            }
            .fileImporter(isPresented: $showSongImporter, allowedContentTypes: [.audio], allowsMultipleSelection: false) { result in
                switch result {
                case .success(let urls):
                    if let url = urls.first { Task { await store.importSong(projectID, from: url) } }
                case .failure(let error):
                    store.toast("选择音频失败：\(error.localizedDescription)")
                }
            }
        }
    }

    private func songCard(_ song: SongAsset) -> some View {
        let title = (song.title?.isEmpty == false) ? song.title! : "主题曲"
        var showMP3 = false
        var showWAV = false
        if let p = song.audioPath, FileManager.default.fileExists(atPath: p) { showMP3 = true }
        if let p = song.rawPath, FileManager.default.fileExists(atPath: p) { showWAV = true }
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(title).font(Theme.displayBold(17)).foregroundColor(Theme.ink)
                StatusChip(text: statusLabel(song.status), color: statusColor(song.status))
                if let d = song.duration, d > 0 {
                    StatusChip(text: String(format: "%.1f 秒", d), color: Theme.muted)
                }
                Spacer()
            }
            if let err = song.error, !err.isEmpty {
                Text(err)
                    .font(Theme.ui(11.5))
                    .foregroundColor(Theme.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if song.status == "running" {
                BusyBanner(text: "HappyShrimp 正在生成并下载…")
            }
            if showMP3 || showWAV {
                HStack(spacing: 10) {
                    if showMP3 { FileActions(path: song.audioPath, openTitle: "播放 MP3") }
                    if showWAV { FileActions(path: song.rawPath, openTitle: "播放 WAV") }
                }
            }
        }
        .studioCard(padding: 16)
    }
}

// MARK: - Art tab

struct ArtTabView: View {
    @EnvironmentObject var store: StudioStore
    let projectID: String

    private var project: StudioProject? { store.project(projectID) }

    var body: some View {
        if let p = project {
            if p.plan == nil {
                EmptyStateCard(
                    title: "还没有角色与分镜",
                    message: "先用 Qwen 生成剧本、角色设定与分镜，再回来做定妆和关键帧。",
                    buttonTitle: "先生成剧本 · 分镜"
                ) {
                    Task { await store.runScript(projectID) }
                }
                .disabled(store.isWorking(projectID))
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        Button("并发生成全部图片（只补未完成）") {
                            Task { await store.runAllImages(projectID) }
                        }
                        .primaryButton(compact: true)
                        .disabled(store.isWorking(projectID))
                        InfoNote(text: "角色定妆、场景概念图与分镜关键帧按「设置 → 图片并发数」并行请求 Qwen-Image，当前 \(store.settings.imageConcurrency) 路。")
                        Spacer()
                    }
                    SectionHeader(title: "角色定妆", subtitle: "Qwen-Image · \(store.settings.imageModel) · 并发 \(store.settings.imageConcurrency) 路 · 1024×1024 · 每张也可导入自定义图片")
                    if p.characterImages.isEmpty {
                        InfoNote(text: "没有角色图像资产，请重新生成剧本。")
                    }
                    ForEach(p.characterImages) { img in
                        ImageAssetCard(projectID: projectID, imageID: img.id)
                    }
                    SectionHeader(title: "场景", subtitle: "Qwen-Image 场景概念图（按剧本 1–3 个场景生成；用于关键帧与整片参考，也可导入自定义图片）")
                    if p.scenes.isEmpty {
                        InfoNote(text: "没有场景资产：重新生成剧本后会自动创建 1–3 个场景。")
                    }
                    ForEach(p.scenes) { sc in
                        SceneAssetCard(projectID: projectID, sceneID: sc.id)
                    }
                    SectionHeader(title: "分镜关键帧", subtitle: "参考该镜出场角色的定妆图 + 场景概念图（Qwen-Image 多参考图生图），保持角色与场景一致，也可导入自定义图片")
                    ForEach(p.keyframeImages) { img in
                        ImageAssetCard(projectID: projectID, imageID: img.id)
                    }
                }
            }
        }
    }
}

struct ImageAssetCard: View {
    @EnvironmentObject var store: StudioStore
    let projectID: String
    let imageID: String
    @State private var showImporter = false

    private var image: ImageAsset? {
        store.project(projectID)?.images.first(where: { $0.id == imageID })
    }

    var body: some View {
        if let img = image {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    StatusChip(text: img.kind == "character" ? "定妆" : "关键帧", color: img.kind == "character" ? Theme.clayDeep : Theme.teal)
                    Text(img.name).font(Theme.displayBold(16)).foregroundColor(Theme.ink)
                    Spacer()
                    if let model = img.model, !model.isEmpty {
                        Text(model).font(Theme.mono(10)).foregroundColor(Theme.muted)
                    }
                    StatusChip(text: statusLabel(img.status), color: statusColor(img.status))
                }
                HStack(alignment: .top, spacing: 14) {
                    thumbnail(for: img)
                    VStack(alignment: .leading, spacing: 6) {
                        FieldLabel(text: img.kind == "character" ? "定妆提示词（文生图）" : "关键帧提示词（多参考图生图：出场角色定妆 + 场景概念图）")
                        if let ref = referenceSummary(for: img) {
                            InfoNote(text: ref)
                        }
                        StudioTextEditor(placeholder: "提示词", text: store.imageBinding(projectID, imageID: imageID, \.prompt), minHeight: 92)
                        if let err = img.error, !err.isEmpty {
                            Text(err)
                                .font(Theme.ui(11))
                                .foregroundColor(Theme.danger)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        HStack(spacing: 8) {
                            Button(img.status == "succeeded" ? "重新生成" : (img.kind == "character" ? "生成定妆" : "生成关键帧")) {
                                Task { await store.runImage(projectID, imageID: imageID) }
                            }
                            .primaryButton(compact: true)
                            .disabled(store.isWorking(projectID))
                            Button("导入自定义图片") { showImporter = true }
                                .secondaryButton(compact: true)
                                .disabled(store.isWorking(projectID))
                            FileActions(path: img.path, openTitle: "打开图片")
                            Spacer()
                        }
                    }
                }
            }
            .studioCard(padding: 16)
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.image], allowsMultipleSelection: false) { result in
                switch result {
                case .success(let urls):
                    if let url = urls.first { Task { await store.importImage(projectID, imageID: imageID, from: url) } }
                case .failure(let error):
                    store.toast("选择图片失败：\(error.localizedDescription)")
                }
            }
        }
    }

    private func referenceSummary(for img: ImageAsset) -> String? {
        guard img.kind == "keyframe", let p = store.project(projectID) else { return nil }
        let shot = p.plan?.shots.first(where: { $0.index == (img.shotIndex ?? -1) })
        let names: [String] = {
            if let shot, !shot.characters.isEmpty { return shot.characters }
            return (p.plan?.characters ?? []).map { $0.name }
        }()
        let existing = names.filter { name in p.characterImages.contains(where: { $0.name == name && $0.path != nil }) }
        var parts: [String] = []
        if !existing.isEmpty { parts.append("角色定妆：" + existing.joined(separator: "、")) }
        if let shot, let sc = p.sceneAsset(named: shot.scene), sc.path != nil { parts.append("场景概念图：" + sc.name) }
        return parts.isEmpty ? nil : "参考图：" + parts.joined(separator: " + ")
    }

    @ViewBuilder
    private func thumbnail(for img: ImageAsset) -> some View {
        if let path = img.path, let ns = NSImage(contentsOfFile: path) {
            Image(nsImage: ns)
                .resizable()
                .scaledToFit()
                .frame(width: 230, height: 230)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.card2))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.line, lineWidth: 1))
        } else {
            VStack(spacing: 6) {
                Image(systemName: img.status == "running" ? "sparkles" : "photo")
                    .font(.system(size: 22, weight: .light))
                    .foregroundColor(Theme.faint)
                Text(img.status == "running" ? "Qwen-Image 生成中…" : "尚无图片")
                    .font(Theme.ui(11))
                    .foregroundColor(Theme.faint)
            }
            .frame(width: 230, height: 230)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.card2))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.line, lineWidth: 1))
        }
    }
}

struct SceneAssetCard: View {
    @EnvironmentObject var store: StudioStore
    let projectID: String
    let sceneID: String
    @State private var showImporter = false

    private var scene: SceneAsset? {
        store.project(projectID)?.scenes.first(where: { $0.id == sceneID })
    }

    var body: some View {
        if let sc = scene {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    StatusChip(text: "场景", color: Theme.sage)
                    Text(sc.name).font(Theme.displayBold(16)).foregroundColor(Theme.ink)
                    Spacer()
                    if let model = sc.model, !model.isEmpty {
                        Text(model).font(Theme.mono(10)).foregroundColor(Theme.muted)
                    }
                    StatusChip(text: statusLabel(sc.status), color: statusColor(sc.status))
                }
                HStack(alignment: .top, spacing: 14) {
                    thumbnail
                    VStack(alignment: .leading, spacing: 6) {
                        FieldLabel(text: "场景概念图提示词（文生图，不含主要人物近景）")
                        StudioTextEditor(placeholder: "场景提示词", text: store.sceneBinding(projectID, sceneID: sceneID, \.prompt), minHeight: 92)
                        if let err = sc.error, !err.isEmpty {
                            Text(err)
                                .font(Theme.ui(11))
                                .foregroundColor(Theme.danger)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        HStack(spacing: 8) {
                            Button(sc.status == "succeeded" ? "重新生成" : "生成场景图") {
                                Task { await store.runScene(projectID, sceneID: sceneID) }
                            }
                            .primaryButton(compact: true)
                            .disabled(store.isWorking(projectID))
                            Button("导入自定义图片") { showImporter = true }
                                .secondaryButton(compact: true)
                                .disabled(store.isWorking(projectID))
                            FileActions(path: sc.path, openTitle: "打开图片")
                            Spacer()
                        }
                    }
                }
            }
            .studioCard(padding: 16)
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.image], allowsMultipleSelection: false) { result in
                switch result {
                case .success(let urls):
                    if let url = urls.first { Task { await store.importSceneImage(projectID, sceneID: sceneID, from: url) } }
                case .failure(let error):
                    store.toast("选择图片失败：\(error.localizedDescription)")
                }
            }
        }
    }

    @ViewBuilder
    private var thumbnail: some View {
        if let path = scene?.path, let ns = NSImage(contentsOfFile: path) {
            Image(nsImage: ns)
                .resizable()
                .scaledToFit()
                .frame(width: 230, height: 230)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.card2))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.line, lineWidth: 1))
        } else {
            VStack(spacing: 6) {
                Image(systemName: scene?.status == "running" ? "sparkles" : "photo")
                    .font(.system(size: 22, weight: .light))
                    .foregroundColor(Theme.faint)
                Text(scene?.status == "running" ? "Qwen-Image 生成中…" : "尚无图片")
                    .font(Theme.ui(11))
                    .foregroundColor(Theme.faint)
            }
            .frame(width: 230, height: 230)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.card2))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.line, lineWidth: 1))
        }
    }
}

// MARK: - Video tab

struct VideoTabView: View {
    @EnvironmentObject var store: StudioStore
    let projectID: String
    @State private var useSong = true
    @State private var transition = "fade"

    private var project: StudioProject? { store.project(projectID) }

    private let modes: [(String, String)] = [
        ("firstFrame", "首帧"),
        ("firstLast", "首尾帧"),
        ("reference", "参考"),
        ("edit", "视频编辑"),
        ("extend", "延长")
    ]

    var body: some View {
        if let p = project {
            if p.plan == nil {
                EmptyStateCard(
                    title: "还没有分镜镜头",
                    message: "先用 Qwen 生成剧本与分镜，再为每个镜头生成关键帧与视频。",
                    buttonTitle: "先生成剧本 · 分镜"
                ) {
                    Task { await store.runScript(projectID) }
                }
                .disabled(store.isWorking(projectID))
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    SectionHeader(
                        title: "镜头 · 成片",
                        subtitle: "HappyWan · \(store.settings.videoResolution) · \(store.settings.videoDuration)s · 首帧 / 首尾帧 / 全模态参考 / 视频编辑 / 视频延长",
                        trailing: estimatedCost
                    )
                    HStack(spacing: 8) {
                        HStack(spacing: 6) {
                            ForEach(modes, id: \.0) { m in
                                Text(m.1)
                                    .font(Theme.ui(10.5, .medium))
                                    .foregroundColor(Theme.ink2)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(Capsule().fill(Theme.card))
                                    .overlay(Capsule().stroke(Theme.line, lineWidth: 1))
                            }
                        }
                        Spacer()
                        Button("按顺序接力生成全部镜头") {
                            Task { await store.runSequentialShots(projectID) }
                        }
                        .secondaryButton(compact: true)
                        .disabled(store.isWorking(projectID))
                    }
                    InfoNote(text: "推荐流程：① 用「整片直出」一次生成多镜头 MV（≤45s，无需拼接）；或 ② 用「按顺序接力生成全部镜头」逐镜生成——每镜自动返回尾帧，下一镜自动用上一镜尾帧作为首帧；最后用「成片合成」在本地拼接、加转场并铺主题曲。")

                    finalCutCard(p)
                    filmCard(p)

                    SectionHeader(title: "逐镜生成（可单独重跑）", subtitle: "默认首帧来源为「自动（优先上一镜尾帧）」；视频编辑/延长默认不计入成片。")
                    ForEach(p.videos) { v in
                        VideoAssetCard(projectID: projectID, videoID: v.id)
                    }
                    InfoNote(text: "提示：先用 480P（¥0.3/秒）试水，满意后到「设置」切 720P/1080P 再重新生成。HappyWan 单次最长 45 秒，支持 70 路参考素材、原生音画与时间戳编辑；视频编辑/延长需要源视频，本地视频会自动上传到百炼临时空间（48 小时有效）。")
                }
            }
        }
    }

    // MARK: 整片直出（HappyWan multi-shot one-shot）

    private func filmEstimate(duration: Int) -> Double {
        let perSecond: Double
        switch store.settings.videoResolution {
        case "1080P": perSecond = 1.2
        case "720P": perSecond = 0.6
        default: perSecond = 0.3
        }
        return perSecond * Double(max(2, duration))
    }

    @ViewBuilder
    private func filmCard(_ p: StudioProject) -> some View {
        let film = p.film ?? FilmAsset()
        let cost = filmEstimate(duration: film.duration)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                StatusChip(text: "整片直出", color: Theme.clayDeep)
                Text("HappyWan 一次生成多镜头 MV（≤45s）")
                    .font(Theme.ui(15.5, .semibold))
                    .foregroundColor(Theme.ink)
                if let res = film.resolution, film.status == "succeeded" {
                    StatusChip(text: "\(res) · \(film.duration)s", color: Theme.muted)
                }
                Spacer()
                if film.status != "idle" {
                    StatusChip(text: statusLabel(film.status), color: statusColor(film.status))
                }
            }
            InfoNote(text: "把分镜写成 0–8s、8–17s… 的分时提示词，参考角色定妆/关键帧（@图1…）与主题曲（@音频1），一次直出带原生音画的多镜头整片，不需要逐镜拼接。当前 \(store.settings.videoResolution) 约 ¥\(String(format: "%.1f", cost))（按 \(film.duration)s 估算）。")
            FieldLabel(text: "分时多镜头提示词（可编辑）")
            StudioTextEditor(placeholder: "整片提示词（先在「剧本 · 分镜」生成分镜，或直接手写时间轴）", text: store.filmBinding(projectID, \.prompt, default: ""), minHeight: 150)
            HStack(spacing: 10) {
                Text("画幅")
                    .font(Theme.ui(11.5, .semibold))
                    .foregroundColor(Theme.ink2)
                Picker("", selection: store.filmBinding(projectID, \.ratio, default: "16:9")) {
                    Text("16:9").tag("16:9")
                    Text("9:16").tag("9:16")
                    Text("1:1").tag("1:1")
                }
                .labelsHidden()
                .frame(width: 110)
                Text("时长 \(film.duration)s（≤45s）")
                    .font(Theme.ui(11.5))
                    .foregroundColor(Theme.muted)
                Spacer()
                Button(film.status == "succeeded" ? "重新生成整片" : "生成整片（约 ¥\(String(format: "%.1f", cost))）") {
                    Task { await store.runFilm(projectID) }
                }
                .primaryButton(compact: true)
                .disabled(store.isWorking(projectID))
            }
            if let err = film.error, !err.isEmpty {
                Text(err)
                    .font(Theme.ui(11.5))
                    .foregroundColor(Theme.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if film.status == "running" {
                BusyBanner(text: "HappyWan 正在一次生成整片（通常 2–6 分钟，请稍候）…")
            }
            if film.status == "succeeded", let path = film.path, FileManager.default.fileExists(atPath: path) {
                VideoPreview(url: URL(fileURLWithPath: path))
                    .frame(height: 300)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.black.opacity(0.92)))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.line, lineWidth: 1))
                HStack(spacing: 8) {
                    FileActions(path: film.path, openTitle: "打开整片")
                    Spacer()
                }
            }
        }
        .studioCard(padding: 16)
    }

    // MARK: 成片合成（ffmpeg）

    @ViewBuilder
    private func finalCutCard(_ p: StudioProject) -> some View {
        let selected = p.videos.filter { v in
            v.status == "succeeded" && v.useInFinal && v.mode != "edit" && v.mode != "extend" && v.path != nil && FileManager.default.fileExists(atPath: v.path ?? "")
        }
        let songPath = p.song?.audioPath ?? p.song?.rawPath
        let songAvailable = (songPath != nil) && FileManager.default.fileExists(atPath: songPath ?? "")
        let effectiveUseSong = useSong && songAvailable
        let fc = p.finalCut
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                StatusChip(text: "成片合成", color: Theme.clayDeep)
                Text("自动拼接镜头 + 转场 + 主题曲")
                    .font(Theme.ui(15.5, .semibold))
                    .foregroundColor(Theme.ink)
                Spacer()
                if let fc, fc.status != "idle" {
                    StatusChip(text: statusLabel(fc.status), color: statusColor(fc.status))
                }
            }
            InfoNote(text: "按镜号顺序拼接已勾选「纳入成片」的镜头（统一 16:9 / 24fps，\(transition == "fade" ? "0.3 秒叠化转场" : "硬切")），可选把主题曲铺作音轨（自动循环或截断到画面时长）。本地 ffmpeg 合成，不额外计费。")
            HStack(spacing: 12) {
                StatusChip(text: "已选 \(selected.count) 镜", color: selected.count > 0 ? Theme.success : Theme.muted)
                Toggle("铺主题曲", isOn: $useSong)
                    .toggleStyle(.checkbox)
                    .font(Theme.ui(11.5))
                    .disabled(!songAvailable)
                if let title = p.song?.title, !title.isEmpty {
                    Text("《\(title)》").font(Theme.ui(11)).foregroundColor(Theme.muted)
                }
                Picker("", selection: $transition) {
                    Text("叠化 0.3s").tag("fade")
                    Text("硬切").tag("none")
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 170)
                Spacer()
                Button(fc?.status == "succeeded" ? "重新合成成片" : "合成成片") {
                    Task { await store.assembleFinal(projectID, useSong: effectiveUseSong, transition: transition) }
                }
                .primaryButton(compact: true)
                .disabled(store.isBusy(projectID) || selected.isEmpty)
            }
            if let err = fc?.error, !err.isEmpty {
                Text(err)
                    .font(Theme.ui(11.5))
                    .foregroundColor(Theme.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if fc?.status == "running" {
                BusyBanner(text: "正在本地合成成片（ffmpeg）…")
            }
            if let fc, fc.status == "succeeded", let path = fc.path, FileManager.default.fileExists(atPath: path) {
                VideoPreview(url: URL(fileURLWithPath: path))
                    .frame(height: 300)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.black.opacity(0.92)))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.line, lineWidth: 1))
                HStack(spacing: 8) {
                    FileActions(path: fc.path, openTitle: "打开成片")
                    if let d = fc.duration {
                        StatusChip(text: String(format: "%.1f 秒 · %d 镜", d, fc.clipCount), color: Theme.muted)
                    }
                    Spacer()
                }
            }
        }
        .studioCard(padding: 16)
    }

    private var estimatedCost: String {
        let perSecond: Double
        switch store.settings.videoResolution {
        case "480P": perSecond = 0.3
        case "720P": perSecond = 0.6
        case "1080P": perSecond = 1.2
        default: perSecond = 0.3
        }
        return String(format: "约 ¥%.1f–%.1f/镜", perSecond * Double(store.settings.videoDuration), perSecond * Double(store.settings.videoDuration) * 2)
    }
}

struct VideoAssetCard: View {
    @EnvironmentObject var store: StudioStore
    let projectID: String
    let videoID: String

    private var project: StudioProject? { store.project(projectID) }
    private var video: VideoAsset? { project?.videos.first(where: { $0.id == videoID }) }

    private let modes: [(String, String)] = [
        ("firstFrame", "首帧"),
        ("firstLast", "首尾帧"),
        ("reference", "参考"),
        ("edit", "视频编辑"),
        ("extend", "延长")
    ]

    private var modeBinding: Binding<String> {
        Binding(
            get: { video?.mode ?? "firstFrame" },
            set: { val in
                store.mutate(projectID) { p in
                    if let i = p.videos.firstIndex(where: { $0.id == videoID }) { p.videos[i].mode = val }
                }
            }
        )
    }

    private var lastFrameBinding: Binding<String> {
        Binding(
            get: { video?.lastFrameImageId ?? "" },
            set: { val in
                store.mutate(projectID) { p in
                    if let i = p.videos.firstIndex(where: { $0.id == videoID }) { p.videos[i].lastFrameImageId = val.isEmpty ? nil : val }
                }
            }
        )
    }

    private var sourceBinding: Binding<String> {
        Binding(
            get: { video?.sourceVideoURL ?? "" },
            set: { val in
                store.mutate(projectID) { p in
                    if let i = p.videos.firstIndex(where: { $0.id == videoID }) { p.videos[i].sourceVideoURL = val }
                }
            }
        )
    }

    private var promptBinding: Binding<String> {
        store.videoBinding(projectID, videoID: videoID, \.prompt)
    }

    var body: some View {
        if let v = video {
            let mode = v.mode.isEmpty ? "firstFrame" : v.mode
            let isBusy = store.isBusy(projectID)
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text(v.title).font(Theme.ui(15.5, .semibold)).foregroundColor(Theme.ink)
                    if let res = v.resolution, let dur = v.duration {
                        StatusChip(text: "\(res) · \(dur)s", color: Theme.muted)
                    }
                    StatusChip(text: modeLabel(mode), color: Theme.clayDeep)
                    Spacer()
                    if mode != "edit" && mode != "extend" {
                        Toggle("纳入成片", isOn: store.videoBoolBinding(projectID, videoID: videoID, \.useInFinal))
                            .toggleStyle(.checkbox)
                            .font(Theme.ui(11))
                            .foregroundColor(Theme.muted)
                    }
                    if let model = v.model, !model.isEmpty {
                        Text(model).font(Theme.mono(10)).foregroundColor(Theme.muted)
                    }
                    StatusChip(text: statusLabel(v.status), color: statusColor(v.status))
                }

                // Wan mode selector
                HStack(spacing: 6) {
                    Text("Wan 模式")
                        .font(Theme.ui(11, .medium))
                        .foregroundColor(Theme.muted)
                    ForEach(modes, id: \.0) { item in
                        Button(item.1) {
                            modeBinding.wrappedValue = item.0
                        }
                        .buttonStyle(.plain)
                        .font(Theme.ui(11.5, mode == item.0 ? .semibold : .medium))
                        .foregroundColor(mode == item.0 ? Theme.inverseText : Theme.ink2)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule(style: .continuous).fill(mode == item.0 ? Theme.inverseSurface : Theme.card2))
                    }
                    Spacer()
                }

                FieldLabel(text: fieldTitle(mode))
                StudioTextEditor(placeholder: fieldPlaceholder(mode), text: promptBinding, minHeight: 66)

                modeControls(v, mode: mode)

                if let err = v.error, !err.isEmpty {
                    Text(err)
                        .font(Theme.ui(11.5))
                        .foregroundColor(Theme.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if v.status == "running" {
                    BusyBanner(text: "HappyWan 正在处理（\(modeLabel(mode))，通常 1–5 分钟）…")
                }
                if let path = v.path, FileManager.default.fileExists(atPath: path) {
                    VideoPreview(url: URL(fileURLWithPath: path))
                        .frame(height: 280)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.black.opacity(0.92)))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.line, lineWidth: 1))
                }
                HStack(spacing: 8) {
                    Button(v.status == "succeeded" ? "重新\(actionLabel(mode))" : actionLabel(mode)) {
                        Task { await store.runVideo(projectID, videoID: videoID) }
                    }
                    .primaryButton(compact: true)
                    .disabled(isBusy)
                    FileActions(path: v.path, openTitle: "打开视频")
                    if v.remoteURL != nil {
                        Text("远端链接 24h 内有效")
                            .font(Theme.ui(10.5))
                            .foregroundColor(Theme.muted)
                    }
                    Spacer()
                }
            }
            .studioCard(padding: 16)
        }
    }

    @ViewBuilder
    private func modeControls(_ v: VideoAsset, mode: String) -> some View {
        if mode == "firstLast" {
            HStack(spacing: 8) {
                FieldLabel(text: "尾帧")
                Picker("", selection: lastFrameBinding) {
                    Text("请选择尾帧图片").tag("")
                    ForEach(project?.images ?? []) { img in
                        Text(img.name).tag(img.id)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 360)
                if let lastImg = project?.images.first(where: { $0.id == v.lastFrameImageId }),
                   let p = lastImg.path, let ns = NSImage(contentsOfFile: p) {
                    Image(nsImage: ns)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 54, height: 54)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.line, lineWidth: 1))
                }
                Spacer()
                InfoNote(text: "首帧自动取该镜头关键帧")
            }
        } else if mode == "reference" {
            InfoNote(text: "全模态参考（reference_task_type=reference）：自动引用该镜头关键帧 + 角色定妆 + 其他关键帧（最多 6 张，作为 @图1…），以及已生成的主题曲（作为 @音频1）。提示词里可用 @图1、@音频1 指代。参考视频/音频合计不超过 45 秒。")
        } else if mode == "edit" || mode == "extend" {
            if mode == "edit" {
                HStack(spacing: 6) {
                    Text("人编辑快捷")
                        .font(Theme.ui(11, .medium))
                        .foregroundColor(Theme.muted)
                    presetButton("把人物服装换成红色风衣")
                    presetButton("把人物换成短发、白色衬衫")
                    presetButton("把场景换成雨夜霓虹街道")
                    presetButton("整体转成黏土动画风格")
                    Spacer()
                }
            }
            FieldLabel(text: "源视频：选择本项目已生成的镜头（自动上传临时空间），或粘贴公网视频 URL")
            HStack(spacing: 8) {
                Picker("", selection: Binding(
                    get: { (video?.sourceVideoURL?.hasPrefix("local:") == true) ? (video?.sourceVideoURL ?? "") : "" },
                    set: { val in if !val.isEmpty { sourceBinding.wrappedValue = val } }
                )) {
                    Text("从本项目已生成镜头选择").tag("")
                    ForEach((project?.videos ?? []).filter { $0.status == "succeeded" && $0.path != nil }) { vv in
                        Text(vv.title + (vv.resolution.map { " · \($0)" } ?? "")).tag("local:" + vv.id)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 310)
                StudioTextField(
                    placeholder: "或粘贴 https:// 视频 URL",
                    text: Binding(
                        get: { (video?.sourceVideoURL?.hasPrefix("local:") == true) ? "" : (video?.sourceVideoURL ?? "") },
                        set: { val in sourceBinding.wrappedValue = val }
                    )
                )
                Spacer()
            }
            InfoNote(text: mode == "edit"
                     ? "视频编辑（reference_task_type=edit）：可修改主体（人物/服装）、场景、风格或声音；输出时长跟随输入视频。本地视频首次使用会自动上传到百炼临时空间（48 小时有效，需与模型同账号）。"
                     : "视频延长（reference_task_type=extend）：支持向前/向后/双向延长，时长由模型智能决定（duration=-1）。本地源视频同样自动上传临时空间。")
        } else {
            HStack(spacing: 8) {
                FieldLabel(text: "首帧来源")
                Picker("", selection: store.videoBinding(projectID, videoID: videoID, \.firstFrameSource)) {
                    Text("自动（优先上一镜尾帧）").tag("auto")
                    Text("本镜关键帧").tag("keyframe")
                    Text("上一镜尾帧（接力）").tag("prevTail")
                }
                .labelsHidden()
                .frame(width: 230)
                if v.shotIndex > 0 {
                    if store.previousTailPath(projectID, shotIndex: v.shotIndex) != nil {
                        Text("上一镜尾帧已就绪").font(Theme.ui(10.5, .medium)).foregroundColor(Theme.success)
                    } else {
                        Text("上一镜暂无尾帧，将回退本镜关键帧").font(Theme.ui(10.5)).foregroundColor(Theme.muted)
                    }
                }
                Spacer()
            }
            if let kf = project?.keyframe(forShot: v.shotIndex), let kpath = kf.path {
                InfoNote(text: "本镜关键帧：\(kf.name)（\(URL(fileURLWithPath: kpath).lastPathComponent)）")
            } else {
                InfoNote(text: "尚未生成该镜头的关键帧：将直接使用文生视频（建议先到「美术 · 定妆」生成关键帧，再回来生成视频，角色更稳）。")
            }
            if let lf = v.lastFramePath, FileManager.default.fileExists(atPath: lf) {
                HStack(spacing: 6) {
                    Text("尾帧已保存（供下一镜接力）")
                        .font(Theme.ui(10.5, .medium))
                        .foregroundColor(Theme.muted)
                    FileActions(path: lf, openTitle: "查看尾帧")
                    Spacer()
                }
            }
        }
    }

    private func presetButton(_ text: String) -> some View {
        Button(text) {
            promptBinding.wrappedValue = text
        }
        .buttonStyle(.plain)
        .font(Theme.ui(11, .medium))
        .foregroundColor(Theme.clayDeep)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(Capsule().fill(Theme.claySoft))
    }

    private func modeLabel(_ mode: String) -> String {
        switch mode {
        case "firstLast": return "首尾帧"
        case "reference": return "全模态参考"
        case "edit": return "视频编辑"
        case "extend": return "视频延长"
        default: return "首帧"
        }
    }

    private func actionLabel(_ mode: String) -> String {
        switch mode {
        case "firstLast": return "生成首尾帧视频"
        case "reference": return "生成参考视频"
        case "edit": return "开始视频编辑"
        case "extend": return "延长视频"
        default: return "生成镜头视频"
        }
    }

    private func fieldTitle(_ mode: String) -> String {
        switch mode {
        case "edit": return "编辑意图（人物 / 服装 / 场景 / 风格 / 声音）"
        case "extend": return "延长方向提示词"
        default: return "视频提示词（HappyWan）"
        }
    }

    private func fieldPlaceholder(_ mode: String) -> String {
        switch mode {
        case "edit": return "例如：把人物的外套换成红色风衣，背景与镜头运动保持不变"
        case "extend": return "例如：继续向后，人物回头微笑，镜头缓缓推近"
        default: return "视频提示词"
        }
    }
}

struct VideoPreview: View {
    let url: URL
    @State private var player: AVPlayer?

    var body: some View {
        VideoPlayer(player: player)
            .onAppear {
                if player == nil {
                    player = AVPlayer(url: url)
                }
            }
            .onChange(of: url) { newURL in
                player = AVPlayer(url: newURL)
            }
    }
}
