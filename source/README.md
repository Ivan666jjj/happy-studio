# Happy Studio — Swift 源码

macOS 原生 SwiftUI 应用：**Qwen 文本 + HappyShrimp 2.0 + Qwen-Image + HappyWan** 一站式 AI 音乐影像工作室。

## 目录

```
source/
├── Package.swift                 SwiftPM 工程（macOS 13+，Swift 5.9）
├── Sources/
│   ├── HappyStudioCore/          模型、API 客户端、ffmpeg 合成、设置
│   ├── HappyStudio/              SwiftUI App（首页 / 工作区 / 设置 / 主题）
│   └── HappyStudioSmoke/         命令行冒烟测试
├── Tests/HappyStudioCoreTests/   单元测试
├── Resources/Info.plist          App Bundle 配置
└── scripts/
    ├── build-app.sh              打包 build/Happy Studio.app（ad-hoc 签名）
    ├── open-app.sh               启动已构建的 App
    ├── run-smoke.sh              真实 API 冒烟测试
    └── seed_demo.py              把冒烟产物写入本地演示项目库
```

## 构建

要求：macOS 13+、Xcode Command Line Tools（Swift 5.9+）。

```bash
cd source
swift build            # 或 swift build -c release
swift test             # 10 项单元测试
bash scripts/build-app.sh
# 生成 build/Happy Studio.app
```

### 内置 ffmpeg（可选）

App 的成片合成、歌曲导入转码依赖 ffmpeg。`FfmpegLocator` 会按以下顺序查找：

1. 环境变量 `HAPPYSTUDIO_FFMPEG`
2. App 包 `Contents/Resources/bin/ffmpeg`
3. 可执行文件同目录、`/opt/homebrew/bin`、`/usr/local/bin`、`~/.local/bin`、`/usr/bin`

打包时若要把它塞进 App：

```bash
mkdir -p vendor/ffmpeg
cp "$(which ffmpeg)" vendor/ffmpeg/ffmpeg
# 或：HAPPYSTUDIO_FFMPEG_SRC=/path/to/ffmpeg bash scripts/build-app.sh
```

没有内置 ffmpeg 时，只要本机有 `ffmpeg` 也能正常合成与导入歌曲。

### 图标（可选）

`build-app.sh` 会找 `build/studio-icon.icns`（或 `ICON_PATH`）；找不到就用系统默认图标。

## 运行配置

App 首次打开后到左下角「设置」粘贴自己的阿里云百炼 API Key（保存在 macOS 钥匙串 `com.happy.studio` / `bailian`）。也可以用环境变量：

```bash
HAPPYSTUDIO_API_KEY=sk-... bash scripts/open-app.sh
```

主要环境变量：

- `HAPPYSTUDIO_API_KEY`：百炼 API Key（不写入磁盘）
- `HAPPYSTUDIO_DATA_ROOT`：覆盖本地数据目录（默认 `~/Library/Application Support/HappyStudio`）
- `HAPPYSTUDIO_FFMPEG`：指定 ffmpeg 路径
- `HAPPYSTUDIO_INITIAL_PAGE` / `HAPPYSTUDIO_INITIAL_TAB`：启动时打开指定页面 / 工作区页签

## 数据与隐私

- API Key 只保存在本机 macOS 钥匙串；不内置、不上传到第三方服务器。
- 项目 JSON 与图片 / 音频 / 视频保存在本机 `~/Library/Application Support/HappyStudio/studio-data/`。
- 所有模型请求直接发往阿里云百炼（`dashscope.aliyuncs.com` / `cn-beijing.maas.qianwenaiapi.com`）。

## 说明

- 版本 0.2.2：一键生成全部（剧本 → 主题曲 → 全部定妆/场景/关键帧并发 → 全部镜头 → 合成成片）、Qwen-Image 并发（默认 4 路，可调 1–8 路）、角色/场景/关键帧自定义图片导入、歌曲导入。
- 本项目为个人创作工具，非阿里云官方产品；模型调用按阿里云百炼官方价格计费。参考音频、翻唱与声音模仿请确保已取得相应授权；AI 生成内容请遵守发布平台的标识要求。
- 许可证：MIT（见仓库根目录 `LICENSE`）。
