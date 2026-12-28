# StarV Space — 魅族 StarV View 眼镜 iOS 3DoF AR 空间伴侣

绕开 iOS 对 USB 陀螺仪（HID/MFi）的系统封锁，通过 **iOS 外接扩展屏 (`UIWindowScene`) + AirPods 头部追踪 (`CMHeadphoneMotionManager`) + GPU 透视 3DoF 合成 (`CATransform3D`)**，让 USB-C 接口的 iPhone（15 及以上）搭配魅族 **StarV View** 眼镜实现真正的 **3DoF AR 空间悬停、多屏环绕与巨幕影院**。

---

## 核心功能

1. **真 3DoF 空间悬停 & 柔和防抖** ([`HeadTrackingManager.swift`](StarVSpace/Core/HeadTrackingManager.swift))
   - 利用 AirPods Pro / AirPods 3 / AirPods 4 内置 6 轴 IMU，实时驱动 60/120fps 空间透视渲染。
   - 支持 **3DoF 悬停**（画面锁定在空中，转头环视多屏）、**柔和防抖**（坐车/躺看滤除晃动）、**固定跟头** 三种模式。
   - 支持 **一键居中 (Recenter)**、**锁定水平歪头**、**FOV 视场角校准**（默认匹配 StarV View 43.5° 光学参数）。
   - 无耳机时可开启「iPhone 陀螺仪模拟 3DoF」+「本机 3DoF 预览」快速体验。

2. **独立扩展屏多窗口工作台** ([`SpatialStageViewController.swift`](StarVSpace/Spatial/SpatialStageViewController.swift))
   - 眼镜端背景为纯黑 `#000000`（在 StarV View 索尼 OLED BirdBath 光机上完全透明，无多余光晕）。
   - **单巨幕 / 三屏环绕**：原生 `WKWebView` GPU 硬件渲染（支持 B站、YouTube、爱奇艺、腾讯视频、文档网页等，文字清晰无抓图延迟）。
   - **影音影院**：支持相册本地视频、文件 App 导入及网络流（`.mp4` / `.m3u8` / NAS 直链），支持 **2D 巨幕** 与 **3D 左右 (SBS)** 切换。

3. **iPhone 暗黑触控板 & 射线遥控器** ([`PhoneControlView.swift`](StarVSpace/UI/PhoneControlView.swift))
   - 单指移动激光光标、单指轻点点击、双指滑动滚动网页、双指轻点一键居中。
   - 内置 **暗黑防漏光模式 (OLED 纯黑触控板)**，观影时避免手机屏幕漏光干扰。

---

## 使用步骤

1. 佩戴支持空间音频头部追踪的 **AirPods**（AirPods Pro 1/2/3、AirPods 3/4、AirPods Max 等）并连接 iPhone。
2. 用 USB-C 线将 **StarV View** 插入 iPhone（15 及以上）。
3. 打开 **StarV Space**，眼镜自动进入独立扩展屏 3DoF 空间模式，iPhone 自动切换为触控板遥控器。
4. 戴好眼镜正视前方，点击 **「居中」**（或双指轻点触控板）即可校准画面中心。

---

## 无 Mac 编译安装（GitHub Actions + 侧载）

仓库内置 `.github/workflows/build-ios.yml`，推送到 GitHub 后会自动用 `XcodeGen + Xcode` 编译并打包 `StarVSpace-unsigned.ipa`：

1. 在仓库 **Actions** → 打开最新的 **Build StarVSpace Unsigned IPA** → 下载 `StarVSpace-iOS-IPA`。
2. 使用 [Sideloadly](https://sideloadly.io/) 或 [SideStore](https://sidestore.io/) 用 Apple ID 签名安装到 iPhone。
3. 在 iPhone 开启 **设置 → 通用 → VPN 与设备管理** 信任开发者证书即可运行。
