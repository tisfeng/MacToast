# AGENTS.md

MacToast 是一款面向 macOS 13+ 的轻量级、零依赖 SwiftUI + 非激活 `NSPanel` 悬浮提示（Toast / HUD）组件库。`AGENTS.md` 是 Agent 的唯一任务入口；专题规则只在对应文档维护。

## 任务模式

### 计划模式

- 用户要求方案、分析、解释或评估时，只读取和检查现状并给出答复，不修改文件、Git 或外部服务。

### 执行模式

用户要求修改、修复、更新、实现或执行时，按以下顺序完成任务：

1. **执行前**：读取任务路由要求的专题规则；涉及重大架构/工程决策、复杂排障根因、跨模块大改动，或用户明确要求记录 history 时，读取 [`docs/histories/README.md`](docs/histories/README.md) 并按其规则执行。
2. **实现与验证**：完成范围内修改并按[构建与测试](docs/agents/build-and-test.md#测试与验证原则)验证；涉及用户可见界面或交互时，按[界面验证与截图](docs/agents/build-and-test.md#界面验证与截图)实测 `MacToastDemo`。
3. **Review**：生产代码、复杂逻辑或高风险变更验证通过后使用 `review` 审查最终 diff（纯文档及简单低风险变更除外）；修复有效 finding 后重新验证和审查。
4. **交付**：满足记录条件时更新 history；必要验证和 Review 通过后创建本地提交（用户明确要求不提交或无差异时除外）。

### 通用规则

- 发现用户指令有明显错误或决策冲突时明确指出原因；无法确认修改授权时保持只读。
- 用户的禁止、范围和顺序要求优先；`push`、创建 Pull Request、打 Tag、发布及其他外部写入仅在用户明确要求时执行。
- 回复使用用户当前请求的语言；已有文档保持原语言；代码标识、API 名称、命令、路径、品牌名称和固定输出契约保留原文。
- 文档使用相对仓库路径，不提交机器本地绝对路径。
- 需要拟定任务分支时沿用 `<type>/<english-kebab-case-summary>` 命名。
- 历史记录仅在被当前任务明确采用时构成约束。

## 任务路由

- 构建、测试、工程文件与界面验证：[`build-and-test.md`](docs/agents/build-and-test.md)
- 代码质量、Swift 6、平台边界与公开 API：[`coding-guidelines.md`](docs/agents/coding-guidelines.md)
- 重要任务 history 记录：[`histories/README.md`](docs/histories/README.md)
- 公共使用与迁移文档：[`README.md`](README.md)、[`README.zh-CN.md`](README.zh-CN.md)、[`MacToast.md`](Sources/MacToast/MacToast.docc/MacToast.md)
