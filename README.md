# CubeCoach（魔方教练 · 开源版）

面向 3×3×3 魔方的 HarmonyOS NEXT 原生应用：**拍照/相册取色识别 → 求解 → 分步 3D 引导 → 入门课程 → 计时训练**，全端侧离线运行。

> 本仓库是社区开源版，与同名的商业上架版本相互独立：包名为占位值、开发者与联系方式为占位信息、不包含任何签名材料或运营素材、也不提供在线隐私政策入口。你可以自由修改 `AppScope/app.json5` 的 `bundleName` 与 `entry/src/main/resources/base/element/string.json` 中的应用名称，用于自己的学习或二次开发。

## 功能

- **六面取色识别**：调用系统相机/相册选择器，按面拍摄后采样 3×3 色块，支持手动点格改色兜底。
- **双求解引擎**：层先法（LBL，分 7 个教学阶段）与 Kociemba 两阶段（≤22 步），后者在常驻 Worker 中建表与求解，避免阻塞主线程。
- **分步 3D 引导**：Canvas 伪 3D 渲染 26 个小块，逐步转动动画、语音播报、回退/重播与 0.5/1/2x 速度。
- **图案魔方**：支持中心块朝向录入、颜色解 + 中心归正段求解。
- **入门课程**：七课静态教学内容，与层先法阶段一一对应。
- **计时训练**：打乱公式、计时与最近成绩记录（当前为内存存储）。

## 工程结构

```
entry/src/main/ets/
├── pages/          # 首页 / 扫描 / 求解 / 课程 / 计时 / 关于等页面
├── components/     # Cube3DView（Canvas 3D 渲染与手势）等
├── cube/           # 纯逻辑：状态模型、层先/Kociemba 求解、图案魔方、3D 场景与几何
├── scan/           # 取色分析（纯逻辑）与照片读取服务
├── workers/        # 常驻求解 ThreadWorker
├── common/         # 设计令牌、AppStorage 状态、TTS 封装
└── data/           # 课程数据
```

`cube/` 与 `scan/FaceColorAnalyzer.ts` 不依赖任何 `@kit.*` 或 UI 代码，可以直接用 Node 运行做离线算法验证。

## 环境与构建

- DevEco Studio 26+ / HarmonyOS SDK，`compatibleSdkVersion` 5.0.0(12)，`targetSdkVersion` 26.0.0。
- 无第三方运行时依赖，`devDependencies` 仅包含官方 `@ohos/hypium`、`@ohos/hamock`。
- 仓库不包含签名配置（`build-profile.json5` 中 `signingConfigs` 为空）。首次在 DevEco Studio 中打开工程后，使用「自动签名」生成本机调试签名即可构建运行；真机运行需要自行在 AppGallery Connect 创建调试证书与 Profile。

```powershell
# 在 DevEco Studio 中自动签名后，也可以用命令行构建
hvigorw assembleHap --mode module -p product=default
```

## 开源许可

本项目基于 [Apache License 2.0](LICENSE) 开源。`Copyright 2026 CubeCoach Contributors`。

## 参与贡献

欢迎提交 Issue 与 PR，请先阅读 [CONTRIBUTING.md](CONTRIBUTING.md)。
