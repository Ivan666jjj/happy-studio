import SwiftUI
import HappyStudioCore

struct RootView: View {
    @EnvironmentObject var store: StudioStore

    var body: some View {
        ZStack(alignment: .bottom) {
            HStack(spacing: 0) {
                SidebarView()
                    .frame(width: 256)
                Rectangle().fill(Theme.line).frame(width: 1)
                detail
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if let toast = store.toast {
                Text(toast)
                    .font(Theme.ui(12.5, .semibold))
                    .foregroundColor(Theme.inverseText)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(Theme.inverseSurface.opacity(0.94)))
                    .shadow(color: .black.opacity(0.18), radius: 14, y: 5)
                    .padding(.bottom, 26)
                    .transition(.opacity)
            }
        }
        .background(Theme.bg)
    }

    @ViewBuilder
    private var detail: some View {
        if store.showSettings {
            SettingsView()
        } else if let id = store.selectedProjectID, store.project(id) != nil {
            ProjectWorkspaceView(projectID: id)
        } else {
            HomeView()
        }
    }
}

struct SidebarView: View {
    @EnvironmentObject var store: StudioStore
    @AppStorage("happy.appearance") private var appearanceRaw = AppearanceMode.system.rawValue

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Brand
            HStack(spacing: 9) {
                QwenMark(size: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Happy Studio")
                        .font(Theme.ui(15.5, .semibold))
                        .foregroundColor(Theme.ink)
                    Text("AI Music & Film Studio")
                        .font(Theme.ui(10.5))
                        .foregroundColor(Theme.muted)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 18)
            .padding(.top, 20)
            .padding(.bottom, 10)

            HStack(spacing: 5) {
                Circle().fill(Theme.qwenBlue).frame(width: 5, height: 5)
                Text("Qwen · HappyShrimp · HappyWan")
                    .font(Theme.mono(9))
                    .foregroundColor(Theme.muted)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(Capsule().fill(Theme.card2))
            .padding(.horizontal, 18)
            .padding(.bottom, 14)

            Button {
                store.selectedProjectID = nil
                store.closeSettings()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "plus")
                        .font(.system(size: 11.5, weight: .semibold))
                    Text("新建项目")
                }
                .frame(maxWidth: .infinity)
            }
            .primaryButton()
            .padding(.horizontal, 14)
            .padding(.bottom, 16)

            if !store.projects.isEmpty {
                Text("项目")
                    .font(Theme.ui(10.5, .semibold))
                    .foregroundColor(Theme.faint)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 5)
            }

            ScrollView {
                VStack(spacing: 3) {
                    ForEach(store.projects) { project in
                        ProjectRow(project: project)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 10)
            }

            Spacer(minLength: 0)
            Rectangle().fill(Theme.line).frame(height: 1)
            HStack(spacing: 4) {
                ForEach(AppearanceMode.allCases) { mode in
                    Button {
                        appearanceRaw = mode.rawValue
                    } label: {
                        Image(systemName: mode.icon)
                            .font(.system(size: 11.5, weight: .medium))
                            .frame(width: 27, height: 24)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(appearanceRaw == mode.rawValue ? Theme.card2 : Color.clear)
                            )
                            .foregroundColor(appearanceRaw == mode.rawValue ? Theme.ink : Theme.muted)
                    }
                    .buttonStyle(.plain)
                    .help(mode.label)
                }
                Spacer()
                Text((AppearanceMode(rawValue: appearanceRaw) ?? .system).label)
                    .font(Theme.ui(10.5))
                    .foregroundColor(Theme.muted)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 4)
            Button {
                store.openSettings()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Theme.ink2)
                    Text("设置")
                        .font(Theme.ui(13, .semibold))
                        .foregroundColor(Theme.ink)
                    Spacer()
                    Circle()
                        .fill(store.hasEffectiveKey ? Theme.success : Theme.faint)
                        .frame(width: 7, height: 7)
                    Text(store.keySourceLabel)
                        .font(Theme.ui(10.5))
                        .foregroundColor(Theme.muted)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 13)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .background(Theme.bgDeep)
    }
}

struct ProjectRow: View {
    @EnvironmentObject var store: StudioStore
    let project: StudioProject

    private var selected: Bool {
        store.selectedProjectID == project.id && !store.showSettings
    }

    var body: some View {
        Button {
            store.selectProject(project.id)
        } label: {
            HStack(spacing: 8) {
                Circle()
                    .fill(selected ? Theme.qwenBlue : Color.clear)
                    .frame(width: 6, height: 6)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(project.title)
                            .font(Theme.ui(13, selected ? .semibold : .medium))
                            .foregroundColor(Theme.ink)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        if store.isBusy(project.id) {
                            ProgressView().controlSize(.mini)
                        }
                    }
                    Text(summary)
                        .font(Theme.ui(10.5))
                        .foregroundColor(Theme.muted)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(selected ? Theme.card2 : Color.clear)
            )
        }
        .buttonStyle(.plain)
    }

    private var summary: String {
        var parts: [String] = []
        if let plan = project.plan {
            parts.append("\(plan.shots.count) 镜")
        } else {
            parts.append("未写剧本")
        }
        if let song = project.song, song.status == "succeeded" { parts.append("有歌") }
        let imgs = project.images.filter { $0.status == "succeeded" }.count + project.scenes.filter { $0.status == "succeeded" }.count
        if imgs > 0 { parts.append("\(imgs) 图") }
        let vids = project.videos.filter { $0.status == "succeeded" }.count
        if vids > 0 { parts.append("\(vids) 成片") }
        return parts.joined(separator: " · ")
    }
}
