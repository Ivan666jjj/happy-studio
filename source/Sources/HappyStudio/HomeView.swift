import SwiftUI
import HappyStudioCore

struct HomeView: View {
    @EnvironmentObject var store: StudioStore

    @State private var title = ""
    @State private var idea = ""
    @State private var style = ""

    private let samples: [(String, String, String)] = [
        ("夏夜天台", "夏夜，校园天台，一个抱着木吉他的女孩对着城市霓虹唱歌；晚风、蝉鸣、暖色灯光，治愈系华语流行。", "暖色胶片 / 夜景霓虹 / 治愈系华语流行"),
        ("雨夜地铁", "末班地铁里，一个刚下班的年轻人戴着耳机，窗外雨痕与霓虹倒影掠过；城市孤独又温柔的瞬间。", "雨夜霓虹 / 城市写实 / 流行民谣"),
        ("海边日落", "傍晚的海边公路，四个朋友开着车追日落，海风、浪声、胶片颗粒；青春告别主题曲。", "海边公路 / 暖色胶片 / 青春流行"),
        ("国风庭院", "江南庭院，雨后青瓦与灯笼，一位女子执伞等故人归来；古筝、笛子与戏腔。", "国风 / 东方美学 / 戏腔流行"),
    ]

    private let styleSuggestions = ["治愈华语", "国风", "赛博霓虹", "暖色胶片", "青春校园", "电影感"]

    var body: some View {
        ScrollView {
            VStack(spacing: 26) {
                hero
                composer
                if !store.hasEffectiveKey { keyNotice }
                if !store.projects.isEmpty { recentProjects }
                featureCards
            }
            .padding(.horizontal, 30)
            .padding(.top, 44)
            .padding(.bottom, 48)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.bg)
    }

    // MARK: Hero

    private var hero: some View {
        VStack(spacing: 14) {
            HStack(spacing: 6) {
                QwenMark(size: 12)
                Text("Qwen × HappyShrimp × HappyWan · macOS 原生")
                    .font(Theme.ui(11, .medium))
                    .foregroundColor(Theme.ink2)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Capsule().fill(Theme.card))
            .overlay(Capsule().stroke(Theme.line, lineWidth: 1))

            Text("一句话，变成一首歌，\n再变成一部片。")
                .font(Theme.ui(36, .bold))
                .foregroundColor(Theme.ink)
                .multilineTextAlignment(.center)
                .lineSpacing(6)

            Text("写剧本与分镜、做主题曲、角色定妆、关键帧，再生成带原生声音的镜头。模型全部来自阿里云百炼，作品保存在本机。")
                .font(Theme.ui(14))
                .foregroundColor(Theme.muted)
                .multilineTextAlignment(.center)
                .lineSpacing(5)
                .frame(maxWidth: 600)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Composer (Qwen-style big input)

    private var composer: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                if idea.isEmpty {
                    Text("描述你的想法：夏夜，校园天台，一个抱着木吉他的女孩对着城市霓虹唱歌……")
                        .font(Theme.ui(15))
                        .foregroundColor(Theme.faint)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 10)
                        .allowsHitTesting(false)
                }
                TextEditor(text: $idea)
                    .font(Theme.ui(15))
                    .foregroundColor(Theme.ink)
                    .scrollContentBackground(.hidden)
                    .background(Color.clear)
                    .padding(.horizontal, 3)
                    .padding(.vertical, 4)
                    .frame(minHeight: 96, maxHeight: 150)
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)

            Rectangle().fill(Theme.line).frame(height: 1).padding(.horizontal, 16)

            HStack(spacing: 10) {
                TextField("项目名（可选）", text: $title)
                    .textFieldStyle(.plain)
                    .font(Theme.ui(12.5, .medium))
                    .foregroundColor(Theme.ink)
                    .frame(width: 150)
                TextField("风格（可选）", text: $style)
                    .textFieldStyle(.plain)
                    .font(Theme.ui(12.5))
                    .foregroundColor(Theme.ink2)
                Spacer(minLength: 8)
                Button {
                    createProject()
                } label: {
                    HStack(spacing: 5) {
                        Text("开始创作")
                        Image(systemName: "arrow.up")
                            .font(.system(size: 11, weight: .bold))
                    }
                }
                .primaryButton(compact: true)
                .disabled(idea.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)

            // suggestions
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 7) {
                    Text("试试")
                        .font(Theme.ui(11, .medium))
                        .foregroundColor(Theme.faint)
                    ForEach(samples, id: \.0) { s in
                        Button(s.0) {
                            title = s.0
                            idea = s.1
                            style = s.2
                        }
                        .buttonStyle(.plain)
                        .font(Theme.ui(11.5, .medium))
                        .foregroundColor(Theme.ink2)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Theme.card))
                        .overlay(Capsule().stroke(Theme.line, lineWidth: 1))
                    }
                    Spacer(minLength: 0)
                }
                HStack(spacing: 7) {
                    Text("风格")
                        .font(Theme.ui(11, .medium))
                        .foregroundColor(Theme.faint)
                    ForEach(styleSuggestions, id: \.self) { s in
                        Button(s) {
                            if style.trimmingCharacters(in: .whitespaces).isEmpty {
                                style = s
                            } else if !style.contains(s) {
                                style += " / " + s
                            }
                        }
                        .buttonStyle(.plain)
                        .font(Theme.ui(11, .medium))
                        .foregroundColor(style.contains(s) ? Theme.clayDeep : Theme.muted)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(style.contains(s) ? Theme.claySoft : Theme.card2))
                    }
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 14)
        }
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Theme.card)
                .shadow(color: Theme.qwenBlue.opacity(0.06), radius: 26, x: 0, y: 10)
        )
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Theme.line, lineWidth: 1))
    }

    private var modelPills: some View {
        HStack(spacing: 7) {
            modelPill("Qwen 剧本 · 分镜 · 歌词")
            modelPill("HappyShrimp 主题曲")
            modelPill("Qwen-Image 定妆 · 关键帧")
            modelPill("HappyWan 镜头 · 编辑")
        }
    }

    private func modelPill(_ text: String) -> some View {
        Text(text)
            .font(Theme.ui(11, .medium))
            .foregroundColor(Theme.ink2)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(Capsule().fill(Theme.card))
            .overlay(Capsule().stroke(Theme.line, lineWidth: 1))
    }

    private var keyNotice: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.claySoft).frame(width: 34, height: 34)
                Image(systemName: "key.horizontal.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Theme.clayDeep)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("还没有连接百炼 API Key")
                    .font(Theme.ui(13, .semibold))
                    .foregroundColor(Theme.ink)
                Text("到「设置」粘贴 API Key（只存本机钥匙串），或用带 HAPPYSTUDIO_API_KEY 环境变量的方式启动。")
                    .font(Theme.ui(11.5))
                    .foregroundColor(Theme.muted)
            }
            Spacer()
            Button("去设置") { store.openSettings() }.primaryButton(compact: true)
        }
        .studioCard(padding: 14)
    }

    // MARK: Recent projects

    private var recentProjects: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("最近项目")
                    .font(Theme.ui(15, .semibold))
                    .foregroundColor(Theme.ink)
                Spacer()
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: 12)], spacing: 12) {
                ForEach(store.projects.prefix(6)) { p in
                    Button {
                        store.selectProject(p.id)
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(p.title)
                                    .font(Theme.ui(13.5, .semibold))
                                    .foregroundColor(Theme.ink)
                                    .lineLimit(1)
                                Spacer()
                                Image(systemName: "arrow.up.right")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundColor(Theme.faint)
                            }
                            Text(p.idea)
                                .font(Theme.ui(11.5))
                                .foregroundColor(Theme.muted)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                            HStack(spacing: 6) {
                                miniBadge(p.plan != nil ? "剧本 ✓" : "未写剧本", on: p.plan != nil)
                                miniBadge((p.song?.status == "succeeded") ? "歌曲 ✓" : "歌曲", on: p.song?.status == "succeeded")
                                miniBadge("\(p.images.filter { $0.status == "succeeded" }.count) 图", on: !p.images.filter { $0.status == "succeeded" }.isEmpty)
                                miniBadge("\(p.videos.filter { $0.status == "succeeded" }.count) 片", on: !p.videos.filter { $0.status == "succeeded" }.isEmpty)
                            }
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.line, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func miniBadge(_ text: String, on: Bool) -> some View {
        Text(text)
            .font(Theme.ui(10, .medium))
            .foregroundColor(on ? Theme.clayDeep : Theme.muted)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(on ? Theme.claySoft : Theme.card2))
    }

    // MARK: Feature cards (Qwen-style three cards)

    private var featureCards: some View {
        VStack(spacing: 12) {
            modelPills
            HStack(alignment: .top, spacing: 12) {
                featureCard(num: "01", title: "剧本 · 分镜 · 歌词", desc: "Qwen 把一句想法扩写成故事梗概、角色小传、镜头分镜、歌词与歌曲提示词，全部可改。", tag: "qwen3.8-flash")
                featureCard(num: "02", title: "主题曲 · 定妆 · 关键帧", desc: "HappyShrimp 写歌并同次返回 MP3 + WAV；Qwen-Image 做角色定妆，再用参考图生图保持角色一致。", tag: "¥0.20/首 · ¥0.10/张起")
                featureCard(num: "03", title: "镜头 · 编辑 · 成片", desc: "HappyWan 支持首帧/首尾帧、全模态参考（图+音频）、视频编辑与延长；默认 480P 试水，可切 720P/1080P。", tag: "¥0.3/秒起")
            }
        }
    }

    private func featureCard(num: String, title: String, desc: String, tag: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(num)
                .font(Theme.mono(10.5, .bold))
                .foregroundColor(Theme.qwenBlue)
            Text(title)
                .font(Theme.ui(14.5, .semibold))
                .foregroundColor(Theme.ink)
            Text(desc)
                .font(Theme.ui(12))
                .foregroundColor(Theme.muted)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Text(tag)
                .font(Theme.mono(10))
                .foregroundColor(Theme.muted)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Capsule().fill(Theme.card2))
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 172, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.line, lineWidth: 1))
    }

    private func createProject() {
        let cleanIdea = idea.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanIdea.isEmpty else {
            store.toast("请先写一句创作想法")
            return
        }
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let p = store.createProject(title: cleanTitle.isEmpty ? "未命名项目" : cleanTitle, idea: cleanIdea, style: style)
        title = ""
        idea = ""
        style = ""
        store.toast("项目「\(p.title)」已创建，去「剧本 · 分镜」开始生成")
    }
}
