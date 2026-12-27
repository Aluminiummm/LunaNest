# 月栖 · LunaNest

一款为 Apple 芯片 Mac 制作的动态壁纸播放器。月球从画面右侧探入，月面缓慢自转。左侧留给桌面图标，细小的尘粒随气流飘动，偶尔反射出一点微光。画面里只有月球和星空。

![月球与浮尘的 4K 实机渲染画面](Resources/Luna.jpg)

[下载安装包和壁纸](https://github.com/Aluminiummm/LunaNest/releases/tag/v1.4.0) · [下载 12 秒 4K 动态预览](https://github.com/Aluminiummm/LunaNest/releases/download/v1.4.0/LunaNest-4K-preview.mp4)

## 从这里开始

| 想要的效果 | 下载与使用 |
| --- | --- |
| 在 Mac 桌面运行原生壁纸 | 下载 [月栖 1.4](https://github.com/Aluminiummm/LunaNest/releases/download/v1.4.0/LunaNest-1.4-arm64.zip)，解压后把 `月栖.app` 拖进「应用程序」并打开。点菜单栏的月亮图标，选择「打开壁纸库」。 |
| 空闲时显示月球 | 下载[月栖屏保](https://github.com/Aluminiummm/LunaNest/releases/download/v1.4.0/LunaNest-Saver-1.0-arm64.zip)，解压后双击 `月栖.saver` 安装。在「系统设置 → 墙纸 → 屏幕保护程序 → 自定义 → 其他」中选择「月栖」。让启动时间早于显示器休眠时间。 |
| 在兼容的网页壁纸播放器中使用 | 下载 [WebGL 版](https://github.com/Aluminiummm/LunaNest/releases/download/v1.4.0/LunaNest-WebGL.zip)，解压后导入整个 `Realtime` 文件夹。支持 WebGL 2 的浏览器也可直接打开其中的 `index.html`。 |
| 使用预渲染的月球循环视频 | 下载 [Orbit.mp4](https://github.com/Aluminiummm/LunaNest/releases/download/v1.4.0/Orbit.mp4)，可单独播放。要叠加动态星点，把视频放入源码的 [Wallpapers/Video](Wallpapers/Video) 目录，与 `index.html` 放在一起，再导入整个目录。 |

原生应用和屏保以 **macOS 14 及以上、Apple 芯片** 为目标，使用本地临时签名，未经 Apple 公证。若系统阻止打开下载的程序，可以按下文从源码构建。压缩包和视频可用发布页的 `SHA256SUMS.txt` 校验。

## 调整画面

在壁纸库选择「月球 · 星尘」，右侧面板可拖动滑块，也可以直接输入数值。回车保存，Esc 取消。按「恢复默认」可回到下列推荐值。

| 设置 | 默认值 |
| --- | --- |
| 月面亮度 | 78% |
| 自转周期 | 每圈 20 分钟，输入 0 停止自转 |
| 目标帧率 | 30 FPS |
| 星点密度 / 飘散速度 / 星点亮度 | 58% / 12% / 48% |
| 浮尘感 / 尘粒大小 | 100% / 68% |
| 闪烁强度 / 光晕强度 | 65% / 65% |

- 月面、光照和星尘由 Metal 实时绘制。降低「尘粒大小」会让浮尘更细，降低「闪烁强度」能减弱反光。原生版不使用音频输入。
- 主屏幕上显示动态桌面。关闭壁纸库后，月栖在菜单栏继续运行。可开启登录时启动、桌面被完全遮挡时暂停、收藏和定时轮换。
- 支持拖入 MP4、MOV、M4V、本地 HTML 和兼容的项目目录。月栖也会扫描本机 Mirage 的壁纸目录。网页仅应使用可信来源，部分联网或依赖特定播放器接口的效果可能不可用。不支持 `scene.pkg`。
- 点击垃圾桶并确认后，壁纸会从月栖的列表、收藏和轮换中移除。原文件保留，可在「已删除」中恢复。恢复网页壁纸后需要重新授权播放。
- 屏保独立运行，使用构建时的参数。后续在应用中调整画面不会自动同步到屏保。

## 从源码构建

在装有 Xcode 命令行工具的 Apple 芯片 Mac 上运行以下命令。仓库已经包含处理好的月面纹理，原生应用、屏保和 WebGL 壁纸均可独立使用，无需下载视频。

```bash
git clone https://github.com/Aluminiummm/LunaNest.git
cd LunaNest
./build.sh
open "build/月栖.app"
./build-saver.sh
```

屏保输出至 `build/月栖.saver`。如需沿用本机月栖已保存的月球参数，运行 `./build-saver.sh --current` 后重新安装生成的插件。该选项需要 Python 3。

## 项目结构

| 路径 | 内容 |
| --- | --- |
| [Sources](Sources) 和 [Resources](Resources) | Swift 播放器、壁纸库、Metal 着色器、纹理与图标 |
| [Saver](Saver) | 复用桌面渲染器的 macOS 屏保插件 |
| [Wallpapers/Realtime](Wallpapers/Realtime) | 独立 WebGL 2 版，包含月面与地形数据 |
| [Wallpapers/Video](Wallpapers/Video) | 4 分钟 3840 × 2160 HEVC 月球循环视频的网页播放器和星点叠加层。视频文件单独发布 |
| [Tests](Tests) | 数值输入、尘粒分布、播放、删除恢复和屏保的测试 |
| [Tools](Tools) | 生成网页贴图和视频的辅助程序 |

两个网页版本均默认关闭音乐响应。原生版拥有独立的浮尘模拟，12 秒预览展示的是原生版的推荐设置。

### 开发与素材生成

运行 `./test.sh` 测试视频、网页和原生月球的播放与暂停。需要图形会话和上述 `Wallpapers/Video/Orbit.mp4`，也可使用 Mirage 库中已有的兼容视频。

若要从原始数据重新生成素材，在 `Originals/` 中放入 `lroc_color_poles_8k.tif` 和 `ldem_16_uint.tif`。运行 `./Tools/build.sh` 后，`build/pack` 可生成网页贴图，`build/render movie` 可生成视频。生成视频前请确保目标位置没有同名文件。原生纹理的预处理代码在 [prepare.m](prepare.m)。

## 月面数据与致谢

月面颜色和高程数据来自 [NASA Scientific Visualization Studio · CGI Moon Kit](https://svs.gsfc.nasa.gov/4720/)，由 Ernie Wright 制作。感谢 NASA、LRO、LROC 与 LOLA 团队。项目只附带月栖制作的壁纸与相应素材，没有打包 Mirage 应用、第三方创意工坊作品或个人壁纸库。
