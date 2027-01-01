# Happy Studio

**从写一首歌，到拍一部小电影。**  
基于阿里云百炼 **Qwen 文本 + HappyShrimp 2.0 + Qwen-Image + HappyWan** 的 macOS 原生 AI 音乐影像工作室。

- **在线页面 / 下载（Cloudflare，推荐）**：https://happy-studio.pages.dev/
- **在线页面（GitHub Pages 回退）**：https://ivan666jjj.github.io/happy-studio/
- **40 秒宣传片《去海边》**：https://happy-studio.pages.dev/#promo （由 Qwen 剧本 + HappyShrimp 2.0 主题曲 + Qwen-Image 定妆/场景 + HappyWan 镜头生成）
- **源码**：`source/`（MIT）
- **GitHub Releases（macOS + Windows）**：https://github.com/Ivan666jjj/happy-studio/releases/tag/v0.2.2
- **安装包（v0.2.2，macOS arm64，约 24 MB）**：https://ivan666jjj.github.io/happy-studio/downloads/HappyStudio-0.2.2-macOS-arm64.dmg
- **安装包（v0.2.2，Windows x64，约 132 MB）**：https://github.com/Ivan666jjj/happy-studio/releases/download/v0.2.2/HappyStudio-Setup-0.2.2-Windows-x64.exe
- **Cloudflare 加速站（Windows 分块下载）**：https://xiaohuan-song-studio.pages.dev/#happy-studio
- **主站（小焕的写歌台）**：https://xiaohuan-song-studio.pages.dev/

## 功能

- **一键生成全部**：剧本（缺少时才生成）→ 主题曲（已有则复用）→ 全部角色定妆、场景、分镜关键帧并发绘制 → 按顺序尾帧接力生成全部镜头 → 本地 ffmpeg 自动合成成片。
- **多角色与多场景**：2–4 个角色、1–3 个场景、4–6 个镜头；每个镜头绑定出场角色，关键帧使用出场角色定妆 + 场景概念图作为多参考图。
- **Qwen-Image 并发**：默认 4 路（可调 1–8 路）；先并发生成角色 / 场景，再并发生成关键帧。
- **自定义导入**：角色定妆、场景、关键帧均可导入自己的图片（PNG / JPG / HEIC 自动转 PNG）；主题曲可导入本地 MP3 / WAV / M4A 等音频（自动转 192k MP3）。
- **HappyWan 五种模式**：首帧、首尾帧、全模态参考、视频编辑（人编辑）、视频延长；支持尾帧接力与 ≤45 秒整片直出。
- **本地保存**：项目 JSON 与图片 / 音频 / 视频保存在本机；API Key 存 macOS 钥匙串，不内置 Key。
- **Qwen 风格界面**：深浅色主题、Qwen 蓝星标与黑色胶囊按钮。

## 源码

Swift 源码已放在 [`source/`](source/) 目录，构建方法见 [`source/README.md`](source/README.md)。  
许可证：MIT。

```bash
cd source
swift build
swift test
bash scripts/build-app.sh
```

## 安装

1. 打开 `HappyStudio-0.2.2-macOS-arm64.dmg`，把 `Happy Studio.app` 拖入 Applications 文件夹。
2. 首次打开若提示未验证开发者：在「应用程序」右键 App →「打开」→ 再点「打开」；或到「系统设置 → 隐私与安全性」点「仍要打开」。
3. 打开 App 左下角「设置」，填入自己的阿里云百炼 API Key（需先在百炼控制台开通 Qwen、HappyShrimp 2.0、Qwen-Image、HappyWan）。

运行要求：macOS 13 Ventura+ / Apple Silicon，或 Windows 10/11 x64。  
版本 0.2.2 的 macOS 包为 ad-hoc 签名（build 4），未做 Apple Developer 公证；Windows 包未签名，首次运行可能有 SmartScreen 提示。

## 免责声明

Happy Studio 是个人创作工具，非阿里云官方产品。模型调用按阿里云百炼官方价格从你的账户计费；参考音频、翻唱与声音模仿请确保已取得相应授权；AI 生成内容请遵守发布平台的标识要求。
