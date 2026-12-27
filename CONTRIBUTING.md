# 参与 CubeCoach

感谢关注本项目！欢迎通过 Issue 反馈问题或通过 Pull Request 提交改进。

## 提交 PR 前

1. 先开 Issue 描述问题或方案，避免重复工作；较大的改动请先确认设计方向。
2. 保持纯逻辑分层：`entry/src/main/ets/cube/` 与 `entry/src/main/ets/scan/FaceColorAnalyzer.ts` 不得引入 `@kit.*` 或页面/组件依赖。
3. 遵循 ArkTS 严格模式：不使用 `any`，不使用 `as` 做业务转型，不使用动态属性访问，对象字面量需显式类型。
4. 状态管理统一使用 V1（`@State` / `@Prop` / `@StorageLink` 等），不要在同一 struct 内混用 V1/V2 装饰器。
5. 改动后请确认工程可正常构建；涉及求解算法或 3D 几何的改动，请自行验证既有行为不回归。

## 提交流程

- 从 `main` 创建分支，提交信息保持简洁明确（说明动机与改动点）。
- 一个 PR 聚焦一个主题，附带必要的说明与验证方式。
- 请勿在 PR 中提交个人身份信息、签名文件、keystore、`.sign/`、`local.properties`、构建产物或上架素材。

## 关于本仓库与商业版本

本仓库为社区开源版，与同名的商业上架版本相互独立。维护者会审阅社区 PR，并将合适的改动同步回内部主仓后重新生成开源版本；部分涉及商业运营或身份配置的改动不会进入本仓库。

请遵守 [Contributor Covenant](https://www.contributor-covenant.org/) 行为准则：尊重、友善、对事不对人。
