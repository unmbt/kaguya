# ADR-005：SoA 保留式引擎 + 位掩码脏更新 + 渲染线程动画 + Headless 优先

- **状态**：`Accepted`
- **日期**：2026-12-28
- **关联需求**：`REQ-KGY-REACT-01`, `REQ-KGY-ENGINE-01`, `REQ-KGY-ENGINE-04`, `REQ-KGY-TEST-01`, `REQ-KGY-TEST-02`

## 背景

在桌面 GUI 应用中，影响流畅度与可测试性的四大根因分别是：
1. 每帧全树重建与 Diff 造成的 CPU 与 GC 抖动；
2. 动画回调运行在应用逻辑/JS 线程导致的跨边界延迟与掉帧；
3. 指针分散的对象图树导致的缓存未命中与堆碎片；
4. 引擎紧耦合操作系统窗口事件循环，导致自动化单测与 AI Agent 难以无头验证界面行为。

## 决策

融合 MyGo（`ui` 1.0）与 Rune（`anomalyco/rune`）的架构精髓，在 `engine_core` 冻结四项核心机制：

1. **Run-once 视图 + 位掩码脏标记（Dirty Bitmask）**：
   - 视图函数只在挂载或该组件 HMR 时执行一次；
   - 每个保留节点维护 `dirty_self` 与 `dirty_subtree`（`PAINT` / `TRANSFORM` / `TEXT` / `LAYOUT` / `ANIMATION` / `HIT_TEST`），单帧遍历跳过所有干净子树，开销严格收敛到 $O(\Delta)$。
2. **SoA 扁平 Arena 布局**：
   - 节点属性、父子/兄弟侵入式索引、目标样式、插值样式、布局盒与文本槽位以代际 `NodeId` 索引的并行数组存放，配合 `free_list` 复用槽位，实现稳态帧零堆分配。
3. **渲染线程独立 120Hz 物理动画轨道**：
   - 视图层仅声明目标样式与 `Transition::Spring` / `Tween` 配置；
   - 物理积分与速度保留（可打断）完全在 `engine_core` Retained Track 内步进，静止后自动休眠，帧间绝不回调 JS/V8。
4. **Headless + 虚拟时钟作为一等公民**：
   - 所有布局、响应式、动画积分、命中测试与 HMR 事务逻辑必须可在无窗口的 `HeadlessApp` 中以确定性虚拟时钟 `advance(ms)` 驱动，并原生支持节点树 Dump、脚本化点击/输入以及离屏软件光栅 PNG 导出与像素比对。

## 后果与权衡

- **正面收益**：
  - 120Hz 交互与弹簧动画丝滑稳定，在 Dev 模式下也完全不受 V8 边界延迟影响；
  - 静止界面 0% CPU 占用；
  - CI 与 AI Agent 无需图形界面即可完成端到端交互测试、动画中间帧断言与视觉截图回归。
- **工程代价与约束**：
  - 初期需建立干净的 `DisplayList` 抽象，让软件光栅器（Headless）与原生 GPU 后端共享同一套绘制原语。
