# 净洗（U净 Lite）

基于 Flutter 重写的 U净 洗衣机精简版 Android 客户端：去掉广告、其他业务入口和冗余功能，只保留「登录 → 扫码 → 缓存洗衣机 → 选程序下单 → 支付宝支付 → 开机 → 历史订单」这一条完整链路。

- 应用名称：净洗
- 包名：`app.ujing.lite`（可与官方 U净 共存）
- 当前版本：`1.0.2+3`
- 最低/目标 SDK：跟随 Flutter 默认（Android）

## 功能

- **登录**：手机号 + 验证码，登录态（JWT）与用户信息本地持久化。
- **扫码**：内置扫码页，支持相机扫码、从相册选择图片识别二维码，也支持手动粘贴二维码；没有相机权限时可直接在普通文本框中粘贴。支持 U净 二维码格式 `http://app.littleswan.com/u_download.html?type=Ujing& uuid=...`，整串原文提交给服务端解析。
- **洗衣机缓存**：扫码或定位扫描后的设备保存在本地，可重命名、移除；**历史订单「再来一单」**&#x4F1A;先把对应设备写入缓存，再进入选程序下单页。
- **附近扫描**：获取定位后分页调用 `stores/near` 自动扫描范围内的全部洗衣房（2 公里，可扩大到 10/50 公里）；点击洗衣房会把该店机型保存到设备列表，再依次选择「机型 → 机器列表」下单。预约门店的机型来自 `app/washer/store/info`，非预约门店按 `storeInfo`（洗/烘/鞋 台数）推算机型；机器列表页会先按门店汇总显示该机型设备总览（空闲/使用中数量），不用扫码也能看到设备规模。由于服务端没有「按门店列出全部机器编号」的接口，具体机器编号只包含扫码/选图添加过或历史订单里出现过的机器（按 `deviceId` 指定下单，不会随机分配）；找不到具体编号时可在机器列表页扫码或从相册选图添加。
- **机型支持**：在线下单与在线启动，蓝牙 / NB+BLE 双模机型（`moduleType` 1/4/5）同样走在线流程。
- **支付**：仅保留支付宝（官方 `alipaysdk-android` 的 `PayTask`），通过原生 MethodChannel 拉起支付宝 App。支付渠道由服务端 `payment/methods` 下发。
- **订单**：下单、支付倒计时、启动、停止、取消、运行进度与剩余时间、历史订单分页与下拉刷新。

## 技术栈

| 类别      | 选型                                                 |
| ------- | -------------------------------------------------- |
| 框架      | Flutter 3.50.3 / Dart 3.14                         |
| Android | Kotlin、Gradle 9.5、JDK 17、compileSdk 36             |
| 网络      | `http`                                             |
| 存储      | `shared_preferences`                               |
| 扫码      | `mobile_scanner`（相机 + 相册图片识别）                |
| 选图      | `image_picker`                                     |
| 定位      | `geolocator`（Android 强制使用系统 LocationManager，不依赖 Google 服务） |
| 图标      | `lucide_icons_flutter`                             |
| 圆角      | `figma_squircle`                                   |
| 支付      | 支付宝 SDK `com.alipay.sdk:alipaysdk-android:15.8.43` |

## 目录结构

```
.
├── lib/
│   ├── main.dart                 # 入口：edge-to-edge、启动 AppState
│   ├── app.dart                  # App 根组件：调色板、路由、亮暗主题、启动门禁
│   ├── app_scope.dart            # AppState 的 InheritedNotifier
│   ├── core/                     # 调色板、squircle 形状、路由、格式化、Toast
│   ├── models/models.dart        # 设备 / 程序 / 加液 / 订单 / 支付模型与解析
│   ├── data/
│   │   ├── api_client.dart       # HTTP 客户端、鉴权与异常
│   │   ├── backend.dart          # U净 接口封装（登录、扫码、下单、支付、控制、历史）
│   │   └── cache_store.dart      # 本地缓存（登录态、洗衣机列表）
│   ├── services/
│   │   └── payment_service.dart  # 支付宝拉起（MethodChannel ujing/pay）
│   ├── state/app_state.dart      # 全局状态与业务动作
│   └── ui/                       # 登录、壳层、首页、洗衣机、附近扫描、门店机型、机器列表、历史、我的、选程序、收银台、订单等页面
├── android/
│   ├── app/src/main/kotlin/app/ujing/lite/MainActivity.kt   # 支付宝 SDK 桥接
│   ├── app/src/main/res/         # 启动主题、图标、亮/暗启动背景
│   ├── app/build.gradle.kts      # 包名、依赖、签名配置
│   └── app/proguard-rules.pro    # 支付宝 keep 规则
├── test/widget_test.dart         # 订单解析与设备缓存单元测试
└── .github/workflows/android.yml # GitHub Actions 自动打包 APK
```

## 本地构建

环境要求：Flutter 3.50.3（Dart 3.14+）、JDK 17、Android SDK 36。

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

产物位于 `build/app/outputs/flutter-apk/app-release.apk`。

> **签名说明**：`release` 构建默认复用 debug 密钥签名（`signingConfigs.getByName("debug")`），本地与 GitHub Actions 均无需配置 keystore 即可直接打包安装。如需正式分发，可在 `android/app/build.gradle.kts` 中替换为自有发布签名。

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。

## 说明

本项目为个人自用/学习用途的第三方精简客户端，接口与支付均调用 U净 官方线上服务。请遵守相关服务条款，因使用产生的任何问题由使用者自行承担。
