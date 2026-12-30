import SwiftUI
import AppKit
import HappyStudioCore

struct SettingsView: View {
    @EnvironmentObject var store: StudioStore
    @State private var apiKeyInput = ""
    @State private var draft = StudioSettings()
    @State private var loaded = false
    @State private var savedNote = ""
    @State private var showAdvanced = false
    @AppStorage("happy.appearance") private var appearanceRaw = AppearanceMode.system.rawValue

    private let bailianURL = URL(string: "https://bailian.console.aliyun.com/")!
    private let keyDocURL = URL(string: "https://help.aliyun.com/zh/model-studio/get-api-key")!
    private let happyWanDocURL = URL(string: "https://help.aliyun.com/zh/model-studio/happywan-guide")!

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("设置")
                        .font(Theme.displayBold(26))
                        .foregroundColor(Theme.ink)
                    Spacer()
                    Button("返回项目") { store.closeSettings() }
                        .secondaryButton(compact: true)
                }
                appearanceCard
                apiCard
                modelCard
                advancedCard
                infoCard
            }
            .padding(.horizontal, 26)
            .padding(.top, 20)
            .padding(.bottom, 40)
            .frame(maxWidth: 920, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.bg)
        .onAppear {
            if !loaded {
                draft = store.settings
                loaded = true
            }
        }
    }

    private var appearanceCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("外观")
                .font(Theme.displayBold(18))
                .foregroundColor(Theme.ink)
            HStack(spacing: 10) {
                ForEach(AppearanceMode.allCases) { mode in
                    let selected = appearanceRaw == mode.rawValue
                    Button {
                        appearanceRaw = mode.rawValue
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: mode.icon)
                                .font(.system(size: 17, weight: .medium))
                            Text(mode.label)
                                .font(Theme.ui(12, .semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(selected ? Theme.claySoft : Theme.card2)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(selected ? Theme.clay.opacity(0.55) : Theme.line, lineWidth: 1)
                        )
                        .foregroundColor(selected ? Theme.clayDeep : Theme.ink2)
                    }
                    .buttonStyle(.plain)
                }
            }
            InfoNote(text: "默认跟随系统外观，也可以固定浅色或深色；侧栏底部有快捷切换按钮。")
        }
        .studioCard(padding: 16)
    }

    private var apiCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("API 连接")
                    .font(Theme.displayBold(18))
                    .foregroundColor(Theme.ink)
                Spacer()
                StatusChip(
                    text: store.hasEffectiveKey ? "已连接 · \(store.keySourceLabel)" : "未连接",
                    color: store.hasEffectiveKey ? Theme.success : Theme.muted
                )
            }
            InfoNote(text: "API Key 只保存在本机 macOS 钥匙串（service: com.happy.studio），或由环境变量 HAPPYSTUDIO_API_KEY 提供；不会写进项目文件，也不会打印到日志。")
            FieldLabel(text: "百炼 API Key")
            StudioTextField(placeholder: store.hasEffectiveKey ? "已连接（留空表示不修改）" : "粘贴百炼 API Key（sk- 开头）", text: $apiKeyInput, secure: true)
            HStack(spacing: 8) {
                Button("保存 Key") {
                    do {
                        try store.saveAPIKey(apiKeyInput)
                        apiKeyInput = ""
                        savedNote = "已保存"
                        store.toast("API Key 已保存到钥匙串")
                    } catch {
                        store.toast(error.localizedDescription)
                    }
                }
                .secondaryButton(compact: true)
                Button("清除已保存 Key") {
                    do {
                        try store.clearAPIKey()
                        store.toast("已清除钥匙串中的 Key")
                    } catch {
                        store.toast(error.localizedDescription)
                    }
                }
                .ghostButton()
                if !savedNote.isEmpty {
                    Text(savedNote).font(Theme.ui(11)).foregroundColor(Theme.muted)
                }
                Spacer()
            }
            Rectangle().fill(Theme.line).frame(height: 1)
            HStack(spacing: 8) {
                Button("打开阿里云百炼控制台") { NSWorkspace.shared.open(bailianURL) }.ghostButton()
                Button("如何获取 API Key") { NSWorkspace.shared.open(keyDocURL) }.ghostButton()
                Button("HappyWan 文档") { NSWorkspace.shared.open(happyWanDocURL) }.ghostButton()
                Spacer()
            }
            InfoNote(text: "同一把百炼 Key 同时用于：Qwen 文本（qwen3.8-flash）、HappyShrimp 2.0、Qwen-Image、HappyWan。若控制台分配了业务空间，可在下方「高级」填 Workspace ID。")
        }
        .studioCard(padding: 18)
    }

    private var modelCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("模型与生成参数")
                .font(Theme.displayBold(18))
                .foregroundColor(Theme.ink)
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    FieldLabel(text: "文本模型（剧本 / 分镜 / 歌词）")
                    StudioTextField(placeholder: "qwen3.8-flash", text: $draft.textModel)
                    InfoNote(text: "定义剧本、分镜、歌词与提示词，默认 qwen3.8-flash（也可填 qwen3.7-plus / qwen-plus 等）。")
                }
                .frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 5) {
                    FieldLabel(text: "图像模型（定妆 / 关键帧）")
                    StudioTextField(placeholder: "qwen-image-2.1-turbo", text: $draft.imageModel)
                    InfoNote(text: "qwen-image-2.1-turbo（¥0.10/张，快）/ qwen-image-3.0（¥0.18/张）/ qwen-image-3.0-pro（¥0.25/张起）")
                }
                .frame(maxWidth: .infinity)
            }
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    FieldLabel(text: "视频模型（镜头 / 成片）")
                    StudioTextField(placeholder: "happywan", text: $draft.videoModel)
                    InfoNote(text: "happywan（标准，2–45 秒）/ happywan-prime（更快，支持 4K）")
                }
                .frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 5) {
                    FieldLabel(text: "生成分辨率")
                    Picker("", selection: $draft.videoResolution) {
                        Text("480P · ¥0.3/秒").tag("480P")
                        Text("720P · ¥0.6/秒").tag("720P")
                        Text("1080P · ¥1.2/秒").tag("1080P")
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    InfoNote(text: "先用 480P 试水，满意后再切 720P/1080P 出终版。4K 需 happywan-prime。")
                }
                .frame(maxWidth: .infinity)
            }
            HStack(spacing: 12) {
                FieldLabel(text: "镜头时长")
                Stepper(value: $draft.videoDuration, in: 2...45) {
                    Text("\(draft.videoDuration) 秒")
                        .font(Theme.mono(12, .semibold))
                        .foregroundColor(Theme.ink)
                }
                Text(estimatedVideoCost)
                    .font(Theme.ui(11.5))
                    .foregroundColor(Theme.muted)
                Spacer()
            }
            HStack(spacing: 12) {
                FieldLabel(text: "图片并发数")
                Stepper(value: $draft.imageConcurrency, in: 1...8) {
                    Text("\(draft.imageConcurrency) 路")
                        .font(Theme.mono(12, .semibold))
                        .foregroundColor(Theme.ink)
                }
                InfoNote(text: "角色定妆 / 场景 / 关键帧并为一路并发生成；Qwen-Image 支持多路并发，建议 3–6 路。")
                Spacer()
            }
            Toggle(isOn: $draft.watermark) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("保留 AI 生成标识 / 水印")
                        .font(Theme.ui(12.5, .semibold))
                        .foregroundColor(Theme.ink)
                    Text("HappyShrimp 与 HappyWan 默认带 AI 标识；关闭前请确认发布平台要求并自行留痕。")
                        .font(Theme.ui(11))
                        .foregroundColor(Theme.muted)
                }
            }
            .tint(Theme.clay)
            HStack {
                Button("保存设置") {
                    var s = draft
                    s.normalize()
                    store.saveSettings(s)
                    draft = s
                    savedNote = "已保存"
                }
                .primaryButton(compact: true)
                if !savedNote.isEmpty {
                    Text(savedNote).font(Theme.ui(11)).foregroundColor(Theme.muted)
                }
                Spacer()
                InfoNote(text: "视频按秒计费，失败任务不产生费用（以百炼账单为准）。")
            }
        }
        .studioCard(padding: 18)
    }

    private var estimatedVideoCost: String {
        let per: Double
        switch draft.videoResolution {
        case "1080P": per = 1.2
        case "720P": per = 0.6
        default: per = 0.3
        }
        return String(format: "本镜头约 ¥%.1f", per * Double(draft.videoDuration))
    }

    private var advancedCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            DisclosureGroup(isExpanded: $showAdvanced) {
                VStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 5) {
                        FieldLabel(text: "Workspace ID / 业务空间 ID（可选，llm- 开头）")
                        StudioTextField(placeholder: "留空则使用 qianwenaiapi.com 默认域名", text: $draft.workspaceId)
                        InfoNote(text: "填写后，视频接口会自动改用 https://{WorkspaceId}.cn-beijing.maas.aliyuncs.com；也可在下面手动指定 Base URL。")
                    }
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 5) {
                            FieldLabel(text: "音乐 API Base URL")
                            StudioTextField(placeholder: StudioSettings.defaultMusicBaseUrl, text: $draft.musicBaseUrl)
                        }
                        .frame(maxWidth: .infinity)
                        VStack(alignment: .leading, spacing: 5) {
                            FieldLabel(text: "视频 API Base URL")
                            StudioTextField(placeholder: StudioSettings.defaultVideoBaseUrl, text: $draft.videoBaseUrl)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 5) {
                            FieldLabel(text: "文本 API Base URL")
                            StudioTextField(placeholder: StudioSettings.defaultTextBaseUrl, text: $draft.textBaseUrl)
                        }
                        .frame(maxWidth: .infinity)
                        VStack(alignment: .leading, spacing: 5) {
                            FieldLabel(text: "图像 API Base URL（DashScope）")
                            StudioTextField(placeholder: StudioSettings.defaultImageBaseUrl, text: $draft.imageBaseUrl)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(.top, 8)
            } label: {
                Text("高级：Base URL 与业务空间")
                    .font(Theme.ui(13, .semibold))
                    .foregroundColor(Theme.ink)
            }
            .tint(Theme.clay)
        }
        .studioCard(padding: 16, fill: Theme.card2)
    }

    private var infoCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("本机信息与合规")
                .font(Theme.displayBold(17))
                .foregroundColor(Theme.ink)
            infoRow("数据目录", store.paths.dataDir.path)
            infoRow("项目目录", store.paths.projectsDir.path)
            infoRow("版本", "Happy Studio 0.1.0 · macOS 原生个人测试版")
            InfoNote(text: "合规提醒：参考音频、声音克隆、真人肖像与小说改编需取得授权；默认保留 AI 生成标识；生成内容请按发布平台要求如实声明。")
        }
        .studioCard(padding: 16)
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(Theme.ui(11, .medium)).foregroundColor(Theme.muted)
            Text(value)
                .font(Theme.mono(10.5))
                .foregroundColor(Theme.ink2)
                .textSelection(.enabled)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.card2))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.line, lineWidth: 1))
        }
    }
}
