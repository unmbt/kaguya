# Kaguya 渲染与动画性能基准（`cmd/bench`）

本文档说明内置基准套件 [`cmd/bench`](../cmd/bench/main.mbt) 的测试场景、CLI 参数、运行环境变量，以及 Windows（1080p / 4K）与 Linux（2K）在 GPU 与多线程 CPU 后端下的实测参考基线。

---

## 1. 测试场景

| 场景名 | 节点数 | 活跃动画轨道 | 每帧 `GpuQuad` | 构成 |
| :--- | :---: | :---: | :---: | :--- |
| `simple` | 33 | 39 | 288 | 轻量卡片布局 + 弹性位移/颜色/透明度动画 + 动态文本 |
| `complex` | 499 | 818 | 1,475 | 14 项侧边栏、顶栏、4 列 KPI 卡片、2 张动态 `ui_svg.canvas` 矢量图表、`ui_lottie.lottie_view`、4 个 `svg_animated`、6 列 36 张带阴影弹簧动画卡片、Z=500 浮层 Toast |

默认每 `650ms`（`--flip-ms`）切换一次动画目标相位，驱动所有弹簧轨道持续中断并重定位，避免动画收敛休眠导致帧率虚高。

---

## 2. 运行方式与参数

```bash
# Release 模式运行全部场景（GPU + CPU，默认 VSync OFF，测量 8s，预热 1.5s）
moon run --target native --release cmd/bench

# 指定场景、后端、时长，并导出 JSON 报告与离屏 PNG 视觉验收图
moon run --target native --release cmd/bench -- \
  --scene all --renderer both --vsync off \
  --duration 10 --warmup 2 \
  --json bench_out.json --snapshot-dir snapshots/

# 纯 Headless CPU 基准（无需显示器，适合 CI）
moon run --target native --release cmd/bench -- --headless --scene all --duration 5
```

### CLI 参数清单

| 参数 | 默认值 | 说明 |
| :--- | :--- | :--- |
| `--scene <all\|simple\|complex>` | `all` | 选择运行的测试场景 |
| `--renderer <both\|gpu\|cpu\|d3d11\|opengl>` | `both` | 选择对比的渲染后端 |
| `--vsync <off\|on\|both>` | `off` | 垂直同步开关（通过 `NativeWindow::set_vsync(Bool)` 控制） |
| `--duration <sec>` | `8.0` | 正式采样时长（秒） |
| `--warmup <sec>` | `1.5` | 采样前预热时长（秒，剔除冷启动与首次图集上传） |
| `--width <px>` / `--height <px>` | `1280` / `720` | 逻辑视口宽高（DIP；物理像素 = 逻辑尺寸 × OS 缩放比） |
| `--cards <n>` | `36` | `complex` 场景网格卡片数量 |
| `--flip-ms <ms>` | `650` | 动画目标相位切换周期（毫秒） |
| `--headless` | `false` | 使用无头模式（仅 CPU 软件光栅） |
| `--json <path>` | 无 | 将完整统计结果写入结构化 JSON 文件 |
| `--snapshot-dir <dir>` | 无 | 采样结束后调用 `capture_png_bytes()` 导出 GPU/CPU PNG 截图用于视觉核验 |

### 常用运行时环境变量（`packages/platform_window`）

| 环境变量 | 说明 |
| :--- | :--- |
| `KAGUYA_RENDERER` | 覆盖默认渲染后端（如 `d3d11`、`opengl`、`cpu`） |
| `KAGUYA_CPU_THREADS` | 指定 `cpu_raster.c` 工作线程池线程数（默认按逻辑核心数自适应） |
| `KAGUYA_WIN_X` / `KAGUYA_WIN_Y` | 指定窗口初始桌面坐标（便于在多显示器环境下定点落到副屏，例如 4K 屏） |
| `KAGUYA_WIN_BORDERLESS` | 设为 `1` 时创建无边框窗口，配合逻辑尺寸可精确铺满目标显示器物理分辨率 |

> **新增平台窗口 API（`packages/platform_window`）**：`monotonic_ms() -> Double`（高精度单调时钟，供帧耗时统计）与 `NativeWindow::set_vsync(Self, Bool) -> Unit`（动态控制交换链垂直同步与 D3D11 `ALLOW_TEARING`）。

---

## 3. 实测参考基线（Release, Warmup 2.0s, Duration 10.0s, VSync OFF）

### 3.1 Windows 4K（`3840×2160`，逻辑 `2560×1440 @ 1.50x`，AMD Radeon 780M）

| 场景 | 后端 | Round 1 Avg / 1% Low | 优化后 Avg FPS | P50 FPS | 1% Low | 0.1% Low | Adv / Ren (ms) | ≤60Hz 帧占比 | RSS (MB) |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| `simple` | `win32-d3d11` | 286.8 / 83.7 | **392.4** | 411.3 | **165.4** | 83.2 | 0.27 / 2.22 | 99.97% | 89.8 |
| `simple` | `cpu-software` | 416.4 / 116.8 | **644.7** | 878.7 | **203.1** | 164.2 | 0.20 / 1.32 | 100.00% | 61.5 |
| `complex` | `win32-d3d11` | 77.6 / 34.1 | **198.7** | 203.2 | **119.2** | 100.1 | 2.46 / 2.52 | 100.00% | 99.1 |
| `complex` | `cpu-software` | 54.3 / 23.2 | **102.4** | 107.9 | **62.4** | 55.5 | 2.43 / 7.26 | 99.80% | 66.5 |

### 3.2 Windows 1080p（`1920×1080`，逻辑 `1280×720 @ 1.50x`，AMD Radeon 780M）

| 场景 | 后端 | 优化前基线 Avg | 优化后 Avg FPS | P50 FPS | 1% Low | 0.1% Low | Adv / Ren (ms) | RSS (MB) |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| `simple` | `win32-d3d11` | 1003.2 | **832.5** | 1025.2 | 106.2 | 84.0 | 0.24 / 0.93 | 56.6 |
| `simple` | `cpu-software` | 14.9 | **780.6**（52×） | 837.8 | **253.0** | 117.2 | 0.22 / 1.03 | 35.9 |
| `complex` | `win32-d3d11` | 178.5 | **150.2** | 153.4 | 75.9 | 53.8 | 3.27 / 3.31 | 67.6 |
| `complex` | `cpu-software` | 5.4 | **115.9**（21×） | 123.4 | **53.0** | 42.5 | 3.01 / 5.54 | 41.0 |

### 3.3 Linux VM 2K（`2560×1440`，逻辑 `1280×720 @ 2.00x`，Fedora 44 / Xwayland + SVGA3D）

| 场景 | 后端 | 优化前基线 Avg | 优化后 Avg FPS | P50 FPS | 1% Low | 0.1% Low | Adv / Ren (ms) |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| `simple` | `linux-glx-opengl3` | — | **326.4–365.2** | 444.3–499.9 | 87.1 | 52.8 | 0.25 / 2.48 |
| `simple` | `cpu-software` | 3.8 | **153.6–217.6**（40–57×） | 174.6–238.3 | 72.6 | 60.3 | 0.29 / 4.30 |
| `complex` | `linux-glx-opengl3` | 125.6 | **178.6** | 195.9 | **64.0** | — | 2.30 / — |
| `complex` | `cpu-software` | 1.8 | **68.0**（38×） | 72.5 | **31.1** | 27.0 | 2.27 / 12.36 |

---

## 4. 视觉正确性保障

性能基准与渲染优化必须通过两道质量门禁：

1. **像素一致性单元测试**：`packages/platform_window/window_test.mbt` 验证 `cpu_raster.c` 对全部 5 类 `GpuQuad`（圆角矩形、描边、解析外阴影、R8 字形、预乘 RGBA 图片）以及局部脏矩形增量刷新与纯 MoonBit `engine_core/raster.mbt` 逐像素一致；
2. **实机离屏 PNG 核验**：通过 `--snapshot-dir` 在同一时刻抓取 GPU 与 CPU 的 PNG 帧缓冲，人工或视觉校验确认无 Tile 接缝、阴影/透明边缘发黑、双线性缩放糊边或 D3D11 后缓冲残留瑕疵。
