# 构建与验证

使用 Godot 4.8 stable 标准版和同版本导出模板。示例命令均从仓库根目录执行。`godot` 指向 Godot 控制台程序，可换成实际路径。

## 导入和检查

```sh
godot --headless --editor --import --path .
godot --headless --path . --script res://tools/check_resources.gd
godot --headless --path . --script res://tools/check_system.gd
godot --headless --path . --script res://tools/check_special_gear.gd
godot --headless --path . --script res://tools/check_chapter_two.gd
godot --headless --path . --script res://tools/check_march_assist.gd
godot --headless --path . --script res://tools/check_battle_drops.gd
godot --headless --path . --script res://tools/check_time_rift.gd
godot --headless --path . --script res://tools/check_wu_campaign.gd
```

建议使用独立测试用户目录运行检查，避免测试写入日常使用的设置和进度。章节脚本从 `check_chapter_one.gd` 到 `check_chapter_six.gd`，会设置剧情起点或队伍状态，适合回归验证。各检查包含交叉场景，不能将断言数视为独立的通关次数。

其余检查按用途放在 `tools/battle/`、`tools/world/`、`tools/story/`、`tools/audio/`、`tools/ui/` 和 `tools/rendering/`。例如，修改敌方决策后可以用日版的指令样本复测。

```sh
godot --headless --path . --script res://tools/battle/check_jp_orders.gd -- --jp-rev1
godot --headless --path . --script res://tools/battle/check_damage_chain.gd
godot --headless --path . --script res://tools/battle/check_battle_modifiers.gd
```

`tools/fixtures/` 里有战斗、阵法、行军和训练的输入与预期结果，打包时不带进游戏。部分逐帧对照脚本还会读本地的 `build/fc2-run/` 记录。仓库不附这些外部记录，运行游戏和上面的检查都用不到它们。

## 修改资源

把源文件和同名的 `.import` 一起提交。脚本与着色器的 `.uid` 也要保留。`.godot/` 是本地导入缓存，在新机器上由编辑器生成。

- 在 `data/maps/index.json` 里按地图编号找图。一张图集可能供几座城使用。地形、遮挡和动画图按 `Image` 导入，部分通道存放格子编号，修改时保留透明像素的颜色值。
- 人物头像和行走图在 `assets/characters/`。战斗背景在 `assets/battle/`，沿用原文件的无损压缩和多级渐远纹理设置。
- 音乐按 `data/audio/bgm.json` 中的采样位置循环。替换 Ogg 后，在导入面板同步调整循环开关和起点。音效保留 WAV 原始采样。

运行 `check_resources.gd` 可以检查地图引用、图像像素、音频循环点和数据表。需要观察地图动画时运行带窗口的检查，例如 `godot --path . --script res://tools/world/check_map_motion.gd`。

## Windows x64

在 Godot 的“项目 → 导出”中选择 `Windows 1.0.1` 即可生成程序和同名 PCK。从命令行导出前，请先创建 `build/` 目录。

```sh
godot --headless --path . --export-release "Windows 1.0.1" build/game.exe
```

要生成附带说明和许可文件的压缩包，使用 Python 3.11 或更高版本运行打包脚本。

```powershell
python tools/build_windows.py --godot godot
```

脚本按 `project.godot` 中的版本选择预设。导出后，它从独立目录挂载 PCK，对照工程源文件检查资源，最后校验 ZIP 中的每个文件。正式输出在 `build/发布/`，加 `--candidate` 可单独生成到 `build/candidate/`。分发时将 EXE 和同名 PCK 放在一起。

## 安卓 ARM64

使用 Windows、PowerShell、OpenJDK、Android SDK 和 Build Tools 36.1.0。在 Godot 编辑器设置里配置 Android SDK 和 Java SDK 路径，并安装相同版本的安卓导出模板。

```powershell
# 仅在首次构建自己的应用且还没有签名密钥时使用
./tools/build_android.ps1 -Godot godot -Sdk $env:ANDROID_HOME -Jdk $env:JAVA_HOME -CreateSigningKey

# 后续版本复用原密钥
./tools/build_android.ps1 -Godot godot -Sdk $env:ANDROID_HOME -Jdk $env:JAVA_HOME
```

脚本先导出未签名 APK，再用本地证书签名，验证 APK 签名、16 KB 对齐、包名、版本及 ARM64 架构。输出位于 `build/android/`。直接从编辑器导出的未签名文件不能安装。

签名材料保存在当前用户的 `.android/TunShiTianDi2/` 中，口令由 Windows DPAPI 保护。请单独安全备份密钥，确保有可恢复的口令。不要将密钥或解密后的口令提交到仓库。自行构建的 APK 使用自己的签名，不能直接覆盖安装其他签名的同包名应用。

## iOS（GitHub Actions）

iOS 导出必须在 macOS + Xcode 上完成。仓库提供 `.github/workflows/ios.yml`，在 `macos-15` 上自动安装 Godot 4.8 stable 和导出模板，导入签名证书与描述文件，调用 `godot --headless --export-release "iOS 1.0.1"` 生成并校验 IPA，最后上传为 Actions Artifact；推送 `v*` 标签时还会附加到对应 Release。

在工程 **Settings → Secrets and variables → Actions** 中配置以下 Secret（均在仓库级别，值不要提交到代码）：

| Secret | 必填 | 说明 |
| --- | --- | --- |
| `IOS_P12_BASE64` | 是 | Apple 开发者证书 `.p12` 的 Base64 文本（可用 `base64 -i certificate.p12 \| tr -d '\n'` 生成） |
| `IOS_P12_PASSWORD` | 是 | `.p12` 导出密码 |
| `IOS_MOBILEPROVISION_BASE64` | 是 | 对应 Bundle ID 的 `.mobileprovision` Base64 文本 |
| `IOS_TEAM_ID` | 是 | 10 位 Apple Team ID，例如 `ABCDE12XYZ`，不是团队显示名 |
| `IOS_SIGNING_IDENTITY` | 否 | 手动签名身份，如 `Apple Distribution: Your Name (ABCDE12XYZ)`；留空则按导出方式使用默认身份 |
| `IOS_EXPORT_METHOD` | 否 | `0` App Store（默认）、`1` Development、`2` Ad-Hoc、`3` Enterprise |
| `IOS_BUNDLE_ID` | 否 | 默认 `com.quantumlinks.tunshitiandi2`，需与描述文件一致 |
| `IOS_KEYCHAIN_PASSWORD` | 否 | 临时钥匙串口令，不设置时使用默认值 |

证书、描述文件与 Bundle ID 必须匹配（Ad-Hoc 分发还需描述文件包含目标设备 UDID）。如需切换导出方式，可在 **Actions → Build iOS IPA → Run workflow** 中选择。若要发布到 App Store，描述文件请使用 App Store 类型并设置 `IOS_EXPORT_METHOD=0`。

## 文件校验

发布页为每个安装包附有同名 `.sha256` 文件。Windows 可用 `Get-FileHash -Algorithm SHA256 文件名`，Linux 可在下载目录使用 `sha256sum -c 文件名.sha256`。核对结果与对应文件第一列的 64 位十六进制值。
