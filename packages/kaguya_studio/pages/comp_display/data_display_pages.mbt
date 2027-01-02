///|
/// Data Display 1/14: Statistic / StatCard (`stat-card`)
fn page_stat_card(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let active_nodes : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(1420)
  let frame_hz : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(120)
  let heap_kb : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(648)
  let batch_ops : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(32)
  let error_rate : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(0)

  let basic_code =
    #|let active_nodes = @ui_reactive.use_signal(1420)
    #|@ui_dsl.grid(auto_fit_min=200.0, gap=12.0, width=@ui_protocol.Size::Fill, children=[
    #|  @ui_widgets.stat_card(
    #|    "Active Nodes",
    #|    fn() { "\{active_nodes.get()}" },
    #|    trend="+18.4%",
    #|    trend_positive=true,
    #|    subtitle="Live NodeArena slots",
    #|  ),
    #|])

  let telemetry_code =
    #|@ui_widgets.stat_card(
    #|  "Batch Ops / Frame",
    #|  fn() { "\{batch_ops.get()} ops" },
    #|  trend="Single Flush",
    #|  trend_positive=true,
    #|  subtitle="ui_protocol wire budget",
    #|)

  let kpi_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "响应式指标卡片 Live KPI Cards", "Live Reactive KPI Cards",
    ),
    description=zh_en(
      ctx, "通过闭包按需订阅 Signal 变化，配合正/负趋势标签与副标题说明，点击按钮实时更新仪表盘数值。",
      "Subscribes reactively via a value getter closure with positive/negative trend pills and subtitles.",
    ),
    code=basic_code,
    test_id="demo-stat-card",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.grid(
          auto_fit_min=260.0,
          gap=12.0,
          row_gap=12.0,
          width=@ui_protocol.Size::Fill,
          align=@ui_protocol.Align::Stretch,
          children=[
            @ui_widgets.stat_card(
              "Active Nodes",
              fn() { "\{active_nodes.get()}" },
              trend="+18.4%",
              trend_positive=true,
              subtitle="Live NodeArena slots",
              test_id="stat-card-nodes",
            ),
            @ui_widgets.stat_card(
              "Render Cadence",
              fn() { "\{frame_hz.get()} Hz" },
              trend="100%",
              trend_positive=true,
              subtitle="Render-thread spring tracks",
              test_id="stat-card-hz",
            ),
            @ui_widgets.stat_card(
              "Heap Footprint",
              fn() { "\{heap_kb.get()} KB" },
              trend="-4.2%",
              trend_positive=false,
              subtitle="Delta since last flush",
              test_id="stat-card-heap",
            ),
          ],
        ),
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          cross_gap=8.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.button(
              "+100 Nodes",
              variant=@ui_widgets.ButtonVariant::Primary,
              test_id="stat-inc-btn",
              on_click=fn() {
                active_nodes.update(fn(v) { v + 100 })
                heap_kb.update(fn(v) { v + 12 })
              },
            ),
            @ui_widgets.button(
              "Toggle 60/120Hz",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="stat-hz-btn",
              on_click=fn() {
                frame_hz.update(fn(hz) { if hz == 120 { 60 } else { 120 } })
              },
            ),
            @ui_widgets.button(
              "Reset",
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="stat-reset-btn",
              on_click=fn() {
                active_nodes.set(1420)
                frame_hz.set(120)
                heap_kb.set(648)
              },
            ),
          ],
        ),
      ])
    },
  )

  let trend_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "趋势语义与零冗余遥测 Telemetry Strip", "Trend Semantics & Telemetry Strip",
    ),
    description=zh_en(
      ctx, "展示无趋势徽标、正向趋势与负向告警三种组合，自适应多端视口网格折行。",
      "Demonstrates plain, positive-trend, and negative-trend stat cards in a responsive auto-fit grid.",
    ),
    code=telemetry_code,
    test_id="demo-stat-trends",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.grid(
          auto_fit_min=260.0,
          gap=12.0,
          row_gap=12.0,
          width=@ui_protocol.Size::Fill,
          align=@ui_protocol.Align::Stretch,
          children=[
            @ui_widgets.stat_card(
              "Batch Ops",
              fn() { "\{batch_ops.get()} ops" },
              trend="1 Flush",
              trend_positive=true,
              subtitle="Single-source binary protocol",
              test_id="stat-card-ops",
            ),
            @ui_widgets.stat_card(
              "Untracked",
              fn() { "\{error_rate.get()}" },
              trend="Strict",
              trend_positive=false,
              subtitle="Run-once reactive invariant",
              test_id="stat-card-errors",
            ),
            @ui_widgets.stat_card(
              "Release Delta",
              fn() { "0 B" },
              subtitle="Unused optional packages",
              test_id="stat-card-delta",
            ),
          ],
        ),
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          cross_gap=8.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.button(
              zh_en(ctx, "模拟帧批次 +8", "Simulate +8 Ops"),
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="stat-ops-btn",
              on_click=fn() { batch_ops.update(fn(v) { v + 8 }) },
            ),
            @ui_widgets.button(
              zh_en(ctx, "重置计数", "Reset"),
              variant=@ui_widgets.ButtonVariant::Ghost,
              on_click=fn() {
                batch_ops.set(32)
                error_rate.set(0)
              },
            ),
          ],
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="StatCard API", [
    (
      "label",
      "String",
      "—",
      zh_en(
        ctx, "指标卡片顶部标题文本", "Top metric label displayed above the value",
      ),
    ),
    (
      "value",
      "() -> String",
      "—",
      zh_en(
        ctx, "响应式数值闭包，仅更新文本节点不重建卡片", "Reactive value getter closure updating only the numeric display",
      ),
    ),
    (
      "trend",
      "String",
      "\"\"",
      zh_en(
        ctx, "可选右侧趋势变化徽标文本（如 +18.4%）", "Optional trend pill text (e.g. +18.4%)",
      ),
    ),
    (
      "trend_positive",
      "Bool",
      "true",
      zh_en(
        ctx, "控制趋势徽标使用正向成功色或负向告警色", "Selects positive success or negative danger styling for the trend pill",
      ),
    ),
    (
      "subtitle",
      "String",
      "\"\"",
      zh_en(
        ctx, "底部补充说明文字", "Optional explanatory caption beneath the metric",
      ),
    ),
  ])

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "指标卡 Statistic", "Statistic (StatCard)"),
        subtitle=zh_en(
          ctx, "面向仪表盘与遥测面板的响应式 KPI 数值展示卡，支持正负趋势徽标与零重建实时刷新。",
          "Reactive KPI metric cards for dashboards and telemetry strips with semantic trend pills and zero-rebuild updates.",
        ),
        badge="Data",
        test_id="page-header-stat-card",
      ),
      @chrome.demo_grid([kpi_demo, trend_demo], single_col=true),
      api,
    ],
    test_id="page-stat-card",
  )

  let toc = [
    (
      "kpi-cards",
      zh_en(ctx, "响应式指标卡片", "Live Reactive KPI Cards"),
    ),
    ("trend-strip", zh_en(ctx, "趋势语义与遥测", "Trend Semantics")),
    ("api", "API"),
  ]
  (node, toc)
}

///|
/// Data Display 2/14: Descriptions (`descriptions`)
fn page_descriptions(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let compact_desc = @ui_reactive.use_signal(false)
  let col_mode = @ui_reactive.use_signal("2col")

  let desc_code =
    #|@ui_widgets.descriptions(
    #|  [
    #|    @ui_widgets.DescriptionItem::new(label="Framework", value="Kaguya 0.1.0"),
    #|    @ui_widgets.DescriptionItem::new(label="Release Target", value="Native AOT"),
    #|    @ui_widgets.DescriptionItem::new(label="Protocol", value="Single-source binary"),
    #|    @ui_widgets.DescriptionItem::new(label="Frame Budget", value="8.33 ms (120Hz)"),
    #|    @ui_widgets.DescriptionItem::new(
    #|      label="Notes",
    #|      value="Zero C FFI in dual-target packages; O(delta) theme switching.",
    #|      span=2,
    #|    ),
    #|  ],
    #|  title="Runtime Telemetry Summary",
    #|  columns=2,
    #|  bordered=true,
    #|)

  let span_code =
    #|@ui_widgets.descriptions(
    #|  [
    #|    @ui_widgets.DescriptionItem::new(label="Build Mode", value="Release Static Link"),
    #|    @ui_widgets.DescriptionItem::new(label="Dev Engine", value="mbt-v8 Component HMR"),
    #|    @ui_widgets.DescriptionItem::new(
    #|      label="Verification Gate",
    #|      value="HeadlessApp + AutomationDispatcher deterministic audit",
    #|      span=2,
    #|    ),
    #|  ],
    #|  title="Pipeline Spec",
    #|  columns=2,
    #|  bordered=true,
    #|)

  let desc_items = [
    @ui_widgets.DescriptionItem::new(label="Framework", value="Kaguya 0.1.0"),
    @ui_widgets.DescriptionItem::new(
      label="Release Target",
      value="Native AOT Static Link",
    ),
    @ui_widgets.DescriptionItem::new(
      label="Wire Protocol",
      value="ui_protocol Binary Batch",
    ),
    @ui_widgets.DescriptionItem::new(
      label="Animation Engine",
      value="120Hz Spring + Tween",
    ),
    @ui_widgets.DescriptionItem::new(
      label="Theme Switching",
      value="O(delta) Zero-Rebuild",
    ),
    @ui_widgets.DescriptionItem::new(
      label="Verification",
      value="HeadlessApp + Automation",
    ),
    @ui_widgets.DescriptionItem::new(
      label="Architecture Note",
      value="100% valid MoonBit DSL with Run-Once components and zero release bloat.",
      span=2,
    ),
  ]

  let bordered_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "多列与边框切换 Bordered Descriptions", "Bordered & Multi-Column Descriptions",
    ),
    description=zh_en(
      ctx, "支持多列网格、跨列 `span` 以及带边框 / 紧凑无边框样式动态切换。",
      "Multi-column metadata grid supporting column spans and bordered / borderless layouts.",
    ),
    code=desc_code,
    test_id="demo-descriptions",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          cross_gap=6.0,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          align=@ui_protocol.Align::Center,
          children=[
            @ui_widgets.button(
              "Toggle Bordered / 3-Col",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="desc-toggle-layout",
              on_click=fn() { compact_desc.update(fn(v) { !v }) },
            ),
            themed_text_dyn(
              fn() {
                if compact_desc.get() {
                  "Mode: 3 columns, borderless"
                } else {
                  "Mode: 2 columns, bordered"
                }
              },
              size=12.5,
              muted=true,
            ),
          ],
        ),
        @ui_dsl.show(
          fn() { !compact_desc.get() },
          fallback=fn() {
            @ui_widgets.descriptions(
              desc_items,
              title="Runtime Telemetry Summary (3-Col)",
              columns=3,
              bordered=false,
              test_id="desc-compact",
            )
          },
          fn() {
            @ui_widgets.descriptions(
              desc_items,
              title="Runtime Telemetry Summary",
              columns=2,
              bordered=true,
              test_id="desc-bordered",
            )
          },
        ),
      ])
    },
  )

  let spec_items = [
    @ui_widgets.DescriptionItem::new(label="Package", value="unmbt/kaguya"),
    @ui_widgets.DescriptionItem::new(label="License", value="Apache-2.0"),
    @ui_widgets.DescriptionItem::new(
      label="Pure Packages",
      value="ui_reactive, ui_protocol, ui_dsl, ui_widgets, engine_core",
      span=2,
    ),
    @ui_widgets.DescriptionItem::new(
      label="Dev Host",
      value="mbt-v8 isolated V8 guest with component-level HMR",
      span=2,
    ),
  ]

  let columns_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "单列检查器与跨列布局 Column Density", "Single-Column Inspector & Spans",
    ),
    description=zh_en(
      ctx, "在 1 列详情检查器与 2 列紧凑表单网格之间切换，长文本描述项通过 `span=2` 自动横跨整行。",
      "Switch between a 1-column detail inspector and a 2-column grid where long notes span full width.",
    ),
    code=span_code,
    test_id="demo-descriptions-columns",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.segmented_control(
          col_mode,
          [
            ("1col", zh_en(ctx, "单列 (1 Col)", "1 Column")),
            ("2col", zh_en(ctx, "双列 (2 Col)", "2 Columns")),
          ],
          test_id="desc-col-mode-switch",
        ),
        @ui_dsl.show(
          fn() { col_mode.get() == "1col" },
          fallback=fn() {
            @ui_widgets.descriptions(
              spec_items,
              title="Workspace Manifest (2 Columns)",
              columns=2,
              bordered=true,
              test_id="desc-spec-2col",
            )
          },
          fn() {
            @ui_widgets.descriptions(
              spec_items,
              title="Workspace Manifest (1 Column)",
              columns=1,
              bordered=true,
              test_id="desc-spec-1col",
            )
          },
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="Descriptions API", [
    (
      "items",
      "Array[DescriptionItem]",
      "—",
      zh_en(
        ctx, "键值对描述项列表", "Ordered array of label-value description entries",
      ),
    ),
    (
      "title",
      "String",
      "\"\"",
      zh_en(
        ctx, "可选顶部标题栏文本", "Optional section heading rendered above the grid",
      ),
    ),
    (
      "columns",
      "Int32",
      "2",
      zh_en(ctx, "每行展示的列数", "Number of columns per row"),
    ),
    (
      "bordered",
      "Bool",
      "true",
      zh_en(
        ctx, "是否显示单元格网格边框与浅色标签底纹", "Renders bordered cells with tinted label columns",
      ),
    ),
    (
      "DescriptionItem::new(label~, value~, span?)",
      "(String, String, UInt16)",
      "span=1",
      zh_en(
        ctx, "构造描述项并可选指定跨列数 span", "Creates a key-value entry with optional column span",
      ),
    ),
  ])

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "描述列表 Descriptions", "Descriptions"),
        subtitle=zh_en(
          ctx, "以成对的标签与值成组展示只读结构化元数据，支持多列网格、跨列与边框样式。",
          "Structured read-only key-value grids for detail views, telemetry summaries, and metadata inspectors.",
        ),
        badge="Data",
        test_id="page-header-descriptions",
      ),
      @chrome.demo_grid([bordered_demo, columns_demo], single_col=true),
      api,
    ],
    test_id="page-descriptions",
  )

  let toc = [
    (
      "bordered-descriptions",
      zh_en(ctx, "多列与边框切换", "Bordered Descriptions"),
    ),
    ("column-density", zh_en(ctx, "单列检查器与跨列", "Column Density")),
    ("api", "API"),
  ]
  (node, toc)
}

///|
fn fit_stage_height(
  w : Int32,
  h : Int32,
  stage_w : Float,
  default_h : Float,
) -> Float {
  if w <= 0 || h <= 0 {
    return default_h
  }
  let aspect = Float::from_int(w) / Float::from_int(h)
  if aspect <= (0.1 : Float) {
    return default_h
  }
  let computed = stage_w / aspect
  if computed > (360.0 : Float) {
    (360.0 : Float)
  } else if computed < (180.0 : Float) {
    (180.0 : Float)
  } else {
    computed
  }
}

///|
/// Load a README cover JPEG asset via `@ui_image` into an `ImagePreviewItem` with
/// crisp decoded RGBA pixels, falling back cleanly to procedural RGBA artwork in
/// headless environments or when CWD lacks `docs/assets/`.
fn load_cover_preview_item(
  asset_path : String,
  title : String,
  src_label : String,
  fallback_preset : Int32,
  stage_w~ : Float = 560.0,
  stage_h~ : Float = 315.0,
) -> @ui_widgets.ImagePreviewItem {
  let status = @ui_image.use_image(
    @ui_image.ImageSource::Asset(asset_path),
    max_decode_width=960,
    max_decode_height=600,
  )
  match status.peek() {
    @ui_image.ImageStatus::Ready(decoded) =>
      @ui_widgets.ImagePreviewItem::new(
        title~,
        src_label="\{decoded.width} × \{decoded.height} · \{src_label}",
        width=stage_w,
        height=fit_stage_height(decoded.width, decoded.height, stage_w, stage_h),
        rgba=decoded.rgba,
        img_w=decoded.width,
        img_h=decoded.height,
      )
    _ =>
      match @platform_shell.read_file_bytes(asset_path) {
        Some(raw) =>
          match
            @ui_image.decode_image_bytes(raw, max_width=960, max_height=600) {
            Ok(decoded) =>
              @ui_widgets.ImagePreviewItem::new(
                title~,
                src_label="\{decoded.width} × \{decoded.height} · \{src_label}",
                width=stage_w,
                height=fit_stage_height(
                  decoded.width,
                  decoded.height,
                  stage_w,
                  stage_h,
                ),
                rgba=decoded.rgba,
                img_w=decoded.width,
                img_h=decoded.height,
              )
            Err(_) => {
              let fb = @ui_widgets.demo_image_rgba(
                fallback_preset,
                width=360,
                height=220,
              )
              @ui_widgets.ImagePreviewItem::new(
                title~,
                src_label~,
                width=stage_w,
                height=stage_h,
                rgba=fb,
                img_w=360,
                img_h=220,
              )
            }
          }
        None => {
          let fb = @ui_widgets.demo_image_rgba(
            fallback_preset,
            width=360,
            height=220,
          )
          @ui_widgets.ImagePreviewItem::new(
            title~,
            src_label~,
            width=stage_w,
            height=stage_h,
            rgba=fb,
            img_w=360,
            img_h=220,
          )
        }
      }
  }
}

///|
/// Render a real README cover image via `@ui_image.image` with `fallback` to
/// procedural RGBA artwork so thumbnails never appear blank in headless mode.
fn render_readme_cover_node(
  asset_path : String,
  fallback_preset : Int32,
  width : @ui_protocol.Size,
  height : @ui_protocol.Size,
  fit : @ui_image.ImageFit,
  radius~ : Float = 8.0,
) -> @ui_dsl.Node {
  let fallback_rgba = @ui_widgets.demo_image_rgba(
    fallback_preset,
    width=320,
    height=200,
  )
  @ui_image.image(
    @ui_image.ImageSource::Asset(asset_path),
    width~,
    height~,
    max_decode_width=960,
    max_decode_height=600,
    fit~,
    radius~,
    fallback=fn(_) {
      @ui_dsl.image_rgba(
        fallback_rgba,
        img_width=320,
        img_height=200,
        width~,
        height~,
        radius~,
      )
    },
  )
}

///|
fn download_preview_item_file(
  ctx : @core.StudioContext,
  asset_path : String?,
  default_name : String,
  item : @ui_widgets.ImagePreviewItem,
  last_download : @ui_reactive.Signal[String],
) -> Unit {
  let payload_opt : Bytes? = match asset_path {
    Some(path) =>
      match @platform_shell.read_file_bytes(path) {
        Some(raw) => Some(raw)
        None =>
          match @ui_image.get_embedded_asset(path) {
            Some(emb) => Some(emb)
            None =>
              match item.rgba {
                Some(rgba) if item.img_w > 0 && item.img_h > 0 =>
                  Some(
                    @ui_image.encode_krga(
                      rgba,
                      width=item.img_w,
                      height=item.img_h,
                    ),
                  )
                _ => None
              }
          }
      }
    None =>
      match item.rgba {
        Some(rgba) if item.img_w > 0 && item.img_h > 0 =>
          Some(@ui_image.encode_krga(rgba, width=item.img_w, height=item.img_h))
        _ => None
      }
  }
  match payload_opt {
    Some(payload) => {
      let opts = @platform_shell.FileDialogOptions::default(
        title=zh_en(ctx, "保存预览图片", "Save Preview Image"),
        default_name~,
        filters=[
          @platform_shell.FileFilter::new("Images", [
            "jpeg", "jpg", "png", "krga",
          ]),
        ],
      )
      match @platform_shell.save_file_dialog(options=opts) {
        @platform_shell.FileDialogResult::Selected(paths) if paths.length() > 0 => {
          let dest = paths[0]
          if @platform_shell.write_file_bytes(dest, payload) {
            last_download.set(
              zh_en(
                ctx,
                "已保存 \{item.title} -> \{dest} (\{payload.length()} B)",
                "Saved \{item.title} -> \{dest} (\{payload.length()} B)",
              ),
            )
            ctx.message(
              zh_en(ctx, "图片已保存到 \{dest}", "Saved image to \{dest}"),
              variant=@ui_widgets.ToastVariant::Success,
            )
          } else {
            last_download.set(
              zh_en(
                ctx,
                "保存失败：无法写入 \{dest}",
                "Save failed: \{dest}",
              ),
            )
            ctx.message(
              zh_en(
                ctx,
                "写入文件失败：\{dest}",
                "Failed to write file: \{dest}",
              ),
              variant=@ui_widgets.ToastVariant::Danger,
            )
          }
        }
        _ => {
          last_download.set(
            zh_en(
              ctx,
              "已取消保存 \{item.title} (\{default_name})",
              "Save cancelled: \{item.title} (\{default_name})",
            ),
          )
          ctx.message(
            zh_en(
              ctx,
              "已取消下载 \{default_name}",
              "Cancelled saving \{default_name}",
            ),
            variant=@ui_widgets.ToastVariant::Info,
          )
        }
      }
    }
    None => {
      last_download.set(
        zh_en(
          ctx,
          "已触发下载：\{item.title}（无可用字节源）",
          "Download triggered: \{item.title}",
        ),
      )
      ctx.message(
        zh_en(
          ctx,
          "已触发下载：\{item.title}",
          "Download triggered: \{item.title}",
        ),
        variant=@ui_widgets.ToastVariant::Info,
      )
    }
  }
}

///|
/// Data Display 3/14: Image & ImagePreview (`image-preview`)
fn page_image_preview(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let dark_cover_path = "docs/assets/kaguya-dark-bg.jpeg"
  let light_cover_path = "docs/assets/kaguya-light-bg.jpeg"

  let dark_cover_item = load_cover_preview_item(
    dark_cover_path, "Kaguya Dark Cover", "docs/assets/kaguya-dark-bg.jpeg", 0,
  )
  let light_cover_item = load_cover_preview_item(
    light_cover_path, "Kaguya Light Cover", "docs/assets/kaguya-light-bg.jpeg", 2,
  )
  let emerald_rgba = @ui_widgets.demo_image_rgba(0, width=360, height=220)
  let cyber_rgba = @ui_widgets.demo_image_rgba(1, width=360, height=220)
  let emerald_item = @ui_widgets.ImagePreviewItem::new(
    title="Emerald Mountain Sunset",
    src_label="360 × 220 · Procedural RGBA",
    width=540.0,
    height=330.0,
    rgba=emerald_rgba,
    img_w=360,
    img_h=220,
  )
  let cyber_item = @ui_widgets.ImagePreviewItem::new(
    title="Cyberpunk Neon Grid",
    src_label="360 × 220 · Procedural RGBA",
    width=540.0,
    height=330.0,
    rgba=cyber_rgba,
    img_w=360,
    img_h=220,
  )
  let gallery_items = [
    dark_cover_item, light_cover_item, emerald_item, cyber_item,
  ]

  let last_download = @ui_reactive.use_signal(
    zh_en(
      ctx, "点击缩略图打开灯箱；底部工具栏支持 ↺ / ↻ / 1:1 / − / + / ↓ 下载 / × 关闭",
      "Click any thumbnail to open the Lightbox with bottom pill toolbar (↺ / ↻ / 1:1 / − / + / ↓ / ×)",
    ),
  )
  let controlled_open = @ui_reactive.use_signal(false)
  let controlled_idx : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(0)

  let handle_gallery_download = fn(
    idx : Int32,
    item : @ui_widgets.ImagePreviewItem,
  ) -> Unit {
    match idx {
      0 =>
        download_preview_item_file(
          ctx,
          Some(dark_cover_path),
          "kaguya-dark-bg.jpeg",
          item,
          last_download,
        )
      1 =>
        download_preview_item_file(
          ctx,
          Some(light_cover_path),
          "kaguya-light-bg.jpeg",
          item,
          last_download,
        )
      2 =>
        download_preview_item_file(
          ctx,
          None,
          "emerald-mountain-sunset.krga",
          item,
          last_download,
        )
      _ =>
        download_preview_item_file(
          ctx,
          None,
          "cyberpunk-neon-grid.krga",
          item,
          last_download,
        )
    }
  }

  let single_code =
    #|let cover = @ui_widgets.ImagePreviewItem::new(
    #|  title="Kaguya Dark Cover",
    #|  src_label="docs/assets/kaguya-dark-bg.jpeg",
    #|  width=560.0,
    #|  height=315.0,
    #|  rgba=decoded.rgba,
    #|  img_w=decoded.width,
    #|  img_h=decoded.height,
    #|)
    #|@ui_widgets.previewable_image(
    #|  cover,
    #|  thumb_width=240.0,
    #|  thumb_height=140.0,
    #|  radius=8.0,
    #|  on_download=fn(item) {
    #|    // Save docs/assets/kaguya-dark-bg.jpeg via @platform_shell.save_file_dialog
    #|  },
    #|)

  let group_code =
    #|@ui_widgets.image_group(
    #|  [dark_cover, light_cover, emerald_sunset, cyberpunk_grid],
    #|  thumb_width=148.0,
    #|  thumb_height=96.0,
    #|  gap=12.0,
    #|  radius=8.0,
    #|  on_download=fn(idx, item) { ... },
    #|)

  let controlled_code =
    #|// Non-previewable thumbnail + programmatic gallery launch at any index
    #|@ui_widgets.previewable_image(light_cover, preview_disabled=true)
    #|let open = @ui_reactive.use_signal(false)
    #|let active_idx = @ui_reactive.use_signal(0)
    #|@ui_widgets.button("Open #2 Light Cover", on_click=fn() {
    #|  active_idx.set(1)
    #|  open.set(true)
    #|})
    #|@ui_widgets.image_preview_gallery(
    #|  open,
    #|  items,
    #|  current_index=active_idx,
    #|  on_download=fn(idx, item) { ... },
    #|  on_close=fn() { open.set(false) },
    #|)

  let single_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "基础单图预览 previewable_image（README 深色封面图）", "Single Image Preview (`previewable_image` · README Dark Cover)",
    ),
    description=zh_en(
      ctx, "直接加载并展示 README 封面图 `docs/assets/kaguya-dark-bg.jpeg`（无原生解码器时自动回退至真实 RGBA 示例图）。点击缩略图呼出 Naive UI 风格居中底部药丸工具栏（`↺` 左旋 / `↻` 右旋 / `1:1` 原始大小 / `−` 缩小 / `+` 放大 / `↓` 真实另存为下载 / `×` 关闭），支持滚轮缩放与拖拽平移。",
      "Loads the real README cover `docs/assets/kaguya-dark-bg.jpeg` (with automatic RGBA fallback in headless mode). Click the rounded thumbnail to open the Naive UI Lightbox with centered bottom pill toolbar (`↺` / `↻` / `1:1` / `−` / `+` / `↓` Save-As / `×`), wheel zoom, and drag-to-pan.",
    ),
    code=single_code,
    test_id="demo-image-preview",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=16.0,
          cross_gap=12.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.previewable_image(
              dark_cover_item,
              thumb_width=240.0,
              thumb_height=140.0,
              radius=8.0,
              on_download=fn(item) {
                download_preview_item_file(
                  ctx,
                  Some(dark_cover_path),
                  "kaguya-dark-bg.jpeg",
                  item,
                  last_download,
                )
              },
              test_id="image-preview-thumb",
            ),
            @ui_dsl.column(
              style=@ui_dsl.Style::of([
                @ui_dsl.flex_grow(1.0),
                @ui_dsl.shrinkable(),
                @ui_dsl.gap(6.0),
              ]),
              children=[
                themed_text(
                  "Kaguya Dark Cover · docs/assets/kaguya-dark-bg.jpeg",
                  size=13.5,
                  weight=@ui_protocol.FontWeight::SemiBold,
                ),
                themed_text(
                  zh_en(
                    ctx, "悬停放大并显示“预览”蒙层，点击即可进入全视口灯箱；支持左/右旋转 90°、1:1 复原、滚轮/按钮缩放、按住拖拽平移以及点击 ↓ 保存到本地磁盘。",
                    "Hover for zoom + scrim, click to launch the full-viewport Lightbox with 90° L/R rotation, 1:1 reset, wheel/button zoom, drag-to-pan, and real ↓ disk download.",
                  ),
                  size=12.5,
                  muted=true,
                ),
                @ui_dsl.row(
                  width=@ui_protocol.Size::Fill,
                  gap=6.0,
                  cross_gap=6.0,
                  flex_wrap=@ui_protocol.FlexWrap::Wrap,
                  children=[
                    @ui_widgets.badge(
                      "↺ / ↻ 90°",
                      variant=@ui_widgets.BadgeVariant::Neutral,
                    ),
                    @ui_widgets.badge(
                      "1:1 Reset",
                      variant=@ui_widgets.BadgeVariant::Neutral,
                    ),
                    @ui_widgets.badge(
                      "Wheel Zoom & Pan",
                      variant=@ui_widgets.BadgeVariant::Accent,
                    ),
                    @ui_widgets.badge(
                      "↓ Save As",
                      variant=@ui_widgets.BadgeVariant::Success,
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
        readout_pill(
          fn() { last_download.get() },
          test_id="image-preview-readout",
        ),
      ])
    },
  )

  let gallery_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "多图相册预览 image_group（左右切换 + 页码计数）", "Multi-Image Gallery (`image_group` + `image_preview_gallery`)",
    ),
    description=zh_en(
      ctx, "展示 4 张可点击缩略图（README 深/浅双主题封面 + 2 张程序化 RGBA 作品）。点击任意缩略图即定位至对应索引，底部药丸工具栏自动显示 `←` / `→` 切换按钮与 `1 / 4` 实时计数，同样支持键盘 `←` / `→` / `↑` / `↓` / `Esc`。",
      "Four wrapped clickable thumbnails (Dark & Light README covers + 2 procedural RGBA artworks). Clicking any tile opens the shared gallery at that index with `←` / `→` navigation, `1 / 4` counter, rotation, 1:1 reset, zoom, drag-pan, download, and close.",
    ),
    code=group_code,
    test_id="demo-image-preview-group",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.image_group(
          gallery_items,
          thumb_width=148.0,
          thumb_height=96.0,
          gap=12.0,
          radius=8.0,
          on_download=handle_gallery_download,
          test_id="demo-image-group",
        ),
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          cross_gap=6.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.kbd(["←", "→"]),
            @ui_widgets.kbd(["↑", "↓"]),
            @ui_widgets.kbd(["Esc"]),
            themed_text(
              zh_en(
                ctx, "1. Kaguya Dark Cover · 2. Kaguya Light Cover · 3. Emerald Sunset · 4. Cyberpunk Grid",
                "1. Kaguya Dark Cover · 2. Kaguya Light Cover · 3. Emerald Sunset · 4. Cyberpunk Grid",
              ),
              size=12.0,
              muted=true,
            ),
          ],
        ),
      ])
    },
  )

  let controlled_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "禁用预览与编程式受控模式 Disabled & Controlled Gallery",
      "Disabled Preview & Programmatic Controlled Mode",
    ),
    description=zh_en(
      ctx, "左侧卡片演示 `preview_disabled=true`（仅作为静态图片展示，无预览蒙层且点击不弹窗），右侧按钮可直接以编程方式打开受控 `image_preview_gallery` 并定位到指定图片索引。",
      "Demonstrates `preview_disabled=true` alongside buttons that programmatically open a controlled `image_preview_gallery` at any specific index.",
    ),
    code=controlled_code,
    test_id="demo-image-preview-diagram",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=16.0,
          cross_gap=12.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_dsl.column(gap=6.0, children=[
              @ui_widgets.previewable_image(
                light_cover_item,
                thumb_width=180.0,
                thumb_height=108.0,
                radius=8.0,
                preview_disabled=true,
                test_id="image-preview-disabled-thumb",
              ),
              themed_text(
                zh_en(
                  ctx, "preview_disabled=true（禁用点击预览）", "preview_disabled=true (static thumbnail)",
                ),
                size=11.5,
                muted=true,
              ),
            ]),
            @ui_dsl.column(gap=6.0, children=[
              render_readme_cover_node(
                dark_cover_path,
                0,
                @ui_protocol.Size::Px(180.0),
                @ui_protocol.Size::Px(108.0),
                @ui_image.ImageFit::Cover,
                radius=8.0,
              ),
              themed_text(
                zh_en(
                  ctx, "@ui_image.image 直接展示 README 封面", "Direct @ui_image.image Cover Render",
                ),
                size=11.5,
                muted=true,
              ),
            ]),
          ],
        ),
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          cross_gap=8.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.button(
              zh_en(ctx, "打开 #1 深色封面", "Open #1 Dark Cover"),
              variant=@ui_widgets.ButtonVariant::Primary,
              test_id="image-preview-open-btn",
              on_click=fn() {
                controlled_idx.set(0)
                controlled_open.set(true)
              },
            ),
            @ui_widgets.button(
              zh_en(ctx, "打开 #2 浅色封面", "Open #2 Light Cover"),
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="image-preview-open-light-btn",
              on_click=fn() {
                controlled_idx.set(1)
                controlled_open.set(true)
              },
            ),
            @ui_widgets.button(
              zh_en(ctx, "打开 #3 翡翠山峦", "Open #3 Emerald"),
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="image-preview-diagram-btn",
              on_click=fn() {
                controlled_idx.set(2)
                controlled_open.set(true)
              },
            ),
            @ui_widgets.button(
              zh_en(ctx, "打开 #4 赛博霓虹", "Open #4 Cyberpunk"),
              variant=@ui_widgets.ButtonVariant::Ghost,
              test_id="image-preview-open-cyber-btn",
              on_click=fn() {
                controlled_idx.set(3)
                controlled_open.set(true)
              },
            ),
          ],
        ),
        @ui_widgets.image_preview_gallery(
          controlled_open,
          gallery_items,
          current_index=controlled_idx,
          zoom_step=0.25,
          test_id="demo-image-preview-lightbox",
          on_download=handle_gallery_download,
          on_close=fn() { controlled_open.set(false) },
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="Image & ImagePreview API", [
    (
      "previewable_image(item, thumb_width?, thumb_height?, radius?, preview_disabled?, on_download?)",
      "(ImagePreviewItem, Float, Float, Float, Bool, (ImagePreviewItem) -> Unit)",
      "140×100 / false",
      zh_en(
        ctx, "Naive UI n-image 风格缩略图组件，内置悬停放大、蒙层提示与点击单图灯箱预览",
        "Naive UI n-image thumbnail tile with hover zoom, scrim, and single-image lightbox preview",
      ),
    ),
    (
      "image_group(items, thumb_width?, thumb_height?, gap?, radius?, on_download?)",
      "(Array[ImagePreviewItem], Float, Float, Float, Float, (Int32, ImagePreviewItem) -> Unit)",
      "gap=12.0",
      zh_en(
        ctx, "Naive UI n-image-group 多图相册组件，点击任意缩略图进入共享多图灯箱（支持 ←/→ 切换与计数）",
        "Naive UI n-image-group multi-image gallery opening a shared lightbox with ←/→ switching and counter",
      ),
    ),
    (
      "image_preview_gallery(open, items, current_index?, zoom_step?, on_download?, on_close?)",
      "(Signal[Bool], Array[ImagePreviewItem], Signal[Int32]?, Float, ...)",
      "zoom_step=0.25",
      zh_en(
        ctx, "受控多图灯箱：居中底部药丸工具栏（←/→、↺/↻、1:1、−/+、↓、×）、滚轮缩放与拖拽平移",
        "Controlled multi-image lightbox with centered bottom pill toolbar, wheel zoom, and drag-to-pan",
      ),
    ),
    (
      "ImagePreviewItem::new(title?, src_label?, width?, height?, rgba?, img_w?, img_h?, content?)",
      "ImagePreviewItem",
      "—",
      zh_en(
        ctx, "描述预览图片项：支持解码 RGBA 像素缓冲（自动适配缩略图与灯箱尺寸）或自定义渲染闭包",
        "Image descriptor supporting decoded RGBA buffers (scaled for both thumb & stage) or custom node builders",
      ),
    ),
    (
      "image_preview(open, title?, src_label?, width?, height?, zoom_step?, counter_label?, on_prev?, on_next?, on_download?, on_close?, content?)",
      "(Signal[Bool], ...)",
      "520×360 / 0.25",
      zh_en(
        ctx, "低层单图/自定义舞台灯箱组件，支持完整底部药丸操作栏与快捷键（←/→/↑/↓/Esc）",
        "Low-level customizable lightbox stage with full bottom pill toolbar and keyboard shortcuts",
      ),
    ),
  ])

  let fit_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "四种 ImageFit 适配模式与破损回退", "4 ImageFit Modes & Broken Fallback",
    ),
    description=zh_en(
      ctx, "对比 Contain / Cover / Fill / ScaleDown 四种图片填充策略，并演示资源缺失时的 fallback 兜底渲染。",
      "Compare Contain, Cover, Fill, and ScaleDown scaling modes alongside broken-source fallback rendering.",
    ),
    code=(
      #|@ui_image.image(src, width=Px(120.0), height=Px(84.0), fit=@ui_image.ImageFit::Cover)
      #|@ui_image.image(bad_src, fallback=fn(err) { ... })
    ),
    test_id="demo-image-fit-modes",
    fn() {
      let rgba_buf : Array[Byte] = []
      for y in 0..<24 {
        for x in 0..<48 {
          rgba_buf.push((30 + x * 4).to_byte())
          rgba_buf.push((120 + y * 5).to_byte())
          rgba_buf.push((200 - x * 2).to_byte())
          rgba_buf.push(b'\xFF')
        }
      }
      let wide_src = @ui_image.ImageSource::Rgba(
        Bytes::from_array(rgba_buf),
        width=48,
        height=24,
      )
      let make_fit_tile = fn(
        label : String,
        fit_mode : @ui_image.ImageFit,
      ) -> @ui_dsl.Node {
        @ui_dsl.column(gap=6.0, align=@ui_protocol.Align::Center, children=[
          @ui_dsl.row(
            style=@ui_dsl.Style::of([
              @ui_dsl.w(116.0),
              @ui_dsl.h(84.0),
              @ui_dsl.clip_overflow(),
              @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
              @ui_dsl.bg_dyn(fn() { @ui_dsl.use_theme().bg_surface_secondary }),
              @ui_dsl.border_dyn(fn() {
                ((1.0 : Float), @ui_dsl.use_theme().border_subtle)
              }),
            ]),
            children=[
              @ui_image.image(
                wide_src,
                width=@ui_protocol.Size::Px(116.0),
                height=@ui_protocol.Size::Px(84.0),
                fit=fit_mode,
              ),
            ],
          ),
          themed_text(label, size=12.0, muted=true),
        ])
      }
      @ui_dsl.row(
        width=@ui_protocol.Size::Fill,
        gap=12.0,
        cross_gap=12.0,
        flex_wrap=@ui_protocol.FlexWrap::Wrap,
        children=[
          make_fit_tile("Contain", @ui_image.ImageFit::Contain),
          make_fit_tile("Cover", @ui_image.ImageFit::Cover),
          make_fit_tile("Fill", @ui_image.ImageFit::Fill),
          make_fit_tile("ScaleDown", @ui_image.ImageFit::ScaleDown),
          @ui_dsl.column(gap=6.0, align=@ui_protocol.Align::Center, children=[
            @ui_image.image(
              @ui_image.ImageSource::Asset("__nonexistent_asset__.png"),
              width=@ui_protocol.Size::Px(116.0),
              height=@ui_protocol.Size::Px(84.0),
              fallback=fn(_) {
                @ui_dsl.row(
                  style=@ui_dsl.Style::of([
                    @ui_dsl.w(116.0),
                    @ui_dsl.h(84.0),
                    @ui_dsl.align(@ui_protocol.Align::Center),
                    @ui_dsl.justify(@ui_protocol.Justify::Center),
                    @ui_dsl.radius_dyn(fn() { @ui_dsl.use_theme().radius_sm }),
                    @ui_dsl.bg_dyn(fn() {
                      @ui_dsl.use_theme().bg_surface_secondary
                    }),
                  ]),
                  children=[
                    themed_text(
                      zh_en(ctx, "加载失败兜底", "Fallback"),
                      size=11.5,
                      muted=true,
                    ),
                  ],
                )
              },
            ),
            themed_text("Fallback", size=12.0, muted=true),
          ]),
        ],
      )
    },
  )

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(
          ctx, "图片与预览 Image / ImagePreview", "Image & ImagePreview",
        ),
        subtitle=zh_en(
          ctx, "Naive UI 风格图片展示、四种 ImageFit 适配模式与全视口灯箱预览（z_index=750）。",
          "Naive UI-style image tiles, 4 ImageFit scaling modes, broken fallback, and full-viewport Lightbox.",
        ),
        badge="Media",
        test_id="page-header-image-preview",
      ),
      @chrome.demo_grid(
        [single_demo, fit_demo, gallery_demo, controlled_demo],
        single_col=true,
      ),
      api,
    ],
    test_id="page-image-preview",
  )

  let toc = [
    ("single-preview", zh_en(ctx, "基础单图预览", "Single Image Preview")),
    (
      "image-fit",
      zh_en(
        ctx, "四种 ImageFit 适配模式与破损回退", "4 ImageFit Modes & Broken Fallback",
      ),
    ),
    ("image-group", zh_en(ctx, "多图相册预览", "Multi-Image Gallery")),
    (
      "controlled-mode",
      zh_en(ctx, "禁用预览与受控模式", "Disabled & Controlled"),
    ),
    ("api", "API"),
  ]
  (node, toc)
}

///|
/// Data Display 4/14: Watermark (`watermark`)
fn page_watermark(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let wm_clicks : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(0)
  let wm_dense = @ui_reactive.use_signal(false)
  let wm_preset = @ui_reactive.use_signal("studio")

  let watermark_code =
    #|@ui_widgets.watermark(
    #|  "Kaguya Studio",
    #|  [
    #|    @ui_widgets.card(children=[
    #|      @ui_dsl.text("Protected Enterprise Telemetry"),
    #|      @ui_widgets.button("Clicks pass right through watermark!"),
    #|    ]),
    #|  ],
    #|  font_size=13.0,
    #|  opacity=0.14,
    #|  rows=3,
    #|  columns=2,
    #|)

  let custom_code =
    #|@ui_widgets.watermark(
    #|  "CONFIDENTIAL · 2026",
    #|  [surface_node],
    #|  font_size=14.0,
    #|  opacity=0.18,
    #|  rows=4,
    #|  columns=3,
    #|  gap_x=28.0,
    #|  gap_y=20.0,
    #|)

  let passthrough_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "防泄密水印与穿透点击 Pointer Pass-Through", "Tiled Watermark (Pointer Pass-Through)",
    ),
    description=zh_en(
      ctx, "在任意内容表面平铺半透明错行水印层，且设置 `pointer_events_none=true` 确保底层按钮与表单交互完全不受遮挡。",
      "Renders a staggered translucent watermark overlay with pointer_events_none so underlying buttons and inputs remain fully interactive.",
    ),
    code=watermark_code,
    test_id="demo-watermark",
    fn() {
      let render_wm_body = fn() -> @ui_dsl.Node {
        @ui_widgets.card(
          padding=@ui_protocol.Edge::all(16.0),
          gap=10.0,
          width=@ui_protocol.Size::Fill,
          children=[
            themed_text(
              zh_en(
                ctx, "受保护的内部架构文档", "Confidential Architecture Brief",
              ),
              size=14.5,
              weight=@ui_protocol.FontWeight::SemiBold,
            ),
            themed_text(
              zh_en(
                ctx, "水印层自动裁切在容器范围内（clip_overflow），点击下方按钮验证事件零拦截穿透。",
                "The watermark layer clips cleanly to its container while allowing clicks to pass straight through to the button below.",
              ),
              size=13.0,
              muted=true,
            ),
            @ui_dsl.row(
              width=@ui_protocol.Size::Fill,
              gap=8.0,
              cross_gap=6.0,
              align=@ui_protocol.Align::Center,
              flex_wrap=@ui_protocol.FlexWrap::Wrap,
              children=[
                @ui_widgets.button(
                  zh_en(ctx, "穿透点击测试", "Test Click Pass-Through"),
                  variant=@ui_widgets.ButtonVariant::Secondary,
                  test_id="watermark-passthrough-btn",
                  on_click=fn() { wm_clicks.update(fn(c) { c + 1 }) },
                ),
                themed_text_dyn(
                  fn() {
                    if ctx.is_zh() {
                      "底层按钮点击：\{wm_clicks.get()} 次"
                    } else {
                      "Underlying clicks: \{wm_clicks.get()}"
                    }
                  },
                  size=12.5,
                  accent=true,
                  test_id="watermark-click-readout",
                ),
              ],
            ),
          ],
        )
      }
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_widgets.switch_toggle(
          wm_dense,
          label=zh_en(
            ctx, "高可见度水印 (opacity=0.22)", "High Visibility (opacity=0.22)",
          ),
          test_id="watermark-density-toggle",
        ),
        @ui_dsl.show(
          fn() { wm_dense.get() },
          fallback=fn() {
            @ui_widgets.watermark(
              "Kaguya Studio",
              [render_wm_body()],
              font_size=13.0,
              opacity=0.12,
              rows=3,
              columns=2,
              gap_x=36.0,
              gap_y=28.0,
              test_id="demo-watermark-subtle",
            )
          },
          fn() {
            @ui_widgets.watermark(
              "KAGUYA INTERNAL",
              [render_wm_body()],
              font_size=13.0,
              opacity=0.22,
              rows=4,
              columns=2,
              gap_x=32.0,
              gap_y=22.0,
              test_id="demo-watermark-dense",
            )
          },
        ),
      ])
    },
  )

  let preset_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "多套水印文案与密度预设 Presets", "Text & Grid Density Presets",
    ),
    description=zh_en(
      ctx, "灵活配置水印文案、字号、透明度以及行列间距（`rows` / `columns` / `gap_x` / `gap_y`）。",
      "Customize watermark copy, font size, opacity, and staggered grid spacing via rows, columns, gap_x, and gap_y.",
    ),
    code=custom_code,
    test_id="demo-watermark-presets",
    fn() {
      let render_surface = fn(subtitle : String) -> @ui_dsl.Node {
        @ui_widgets.card(
          padding=@ui_protocol.Edge::all(16.0),
          gap=8.0,
          width=@ui_protocol.Size::Fill,
          children=[
            themed_text(
              zh_en(ctx, "发布审核报告快照", "Release Sign-Off Report"),
              size=14.0,
              weight=@ui_protocol.FontWeight::SemiBold,
            ),
            themed_text(subtitle, size=12.5, muted=true),
          ],
        )
      }
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_widgets.segmented_control(
          wm_preset,
          [
            ("studio", "Studio"),
            ("confidential", "Confidential"),
            ("draft", "Draft"),
          ],
          test_id="watermark-preset-switch",
        ),
        @ui_dsl.show(fn() { wm_preset.get() == "studio" }, fn() {
          @ui_widgets.watermark(
            "Kaguya Studio",
            [render_surface("Subtle 3×2 grid · opacity=0.10 · gap=(40, 30)")],
            font_size=12.5,
            opacity=0.10,
            rows=3,
            columns=2,
            gap_x=40.0,
            gap_y=30.0,
            test_id="demo-watermark-preset-studio",
          )
        }),
        @ui_dsl.show(fn() { wm_preset.get() == "confidential" }, fn() {
          @ui_widgets.watermark(
            "CONFIDENTIAL",
            [render_surface("Dense 4×3 grid · opacity=0.20 · gap=(24, 18)")],
            font_size=13.0,
            opacity=0.20,
            rows=4,
            columns=3,
            gap_x=24.0,
            gap_y=18.0,
            test_id="demo-watermark-preset-confidential",
          )
        }),
        @ui_dsl.show(fn() { wm_preset.get() == "draft" }, fn() {
          @ui_widgets.watermark(
            "PREVIEW DRAFT",
            [
              render_surface(
                "Large 2×2 grid · font_size=16.0 · opacity=0.15",
              ),
            ],
            font_size=16.0,
            opacity=0.15,
            rows=2,
            columns=2,
            gap_x=48.0,
            gap_y=32.0,
            test_id="demo-watermark-preset-draft",
          )
        }),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="Watermark API", [
    (
      "content",
      "String",
      "—",
      zh_en(
        ctx, "平铺渲染的水印文本内容", "Text label repeated across the staggered watermark grid",
      ),
    ),
    (
      "children",
      "Array[@ui_dsl.Node]",
      "—",
      zh_en(
        ctx, "被水印层覆盖保护的底层内容节点", "Underlying content nodes protected by the watermark overlay",
      ),
    ),
    (
      "font_size / opacity",
      "Float / Float",
      "13.0 / 0.10",
      zh_en(
        ctx, "水印文字大小与整体不透明度（0.0..1.0）", "Watermark typography size and overall overlay opacity",
      ),
    ),
    (
      "rows / columns",
      "Int32 / Int32",
      "4 / 3",
      zh_en(
        ctx, "错行平铺网格的行数与列数", "Row and column counts for the staggered grid",
      ),
    ),
    (
      "gap_x / gap_y",
      "Float / Float",
      "—",
      zh_en(
        ctx, "水印单元格之间的水平与垂直间距", "Horizontal and vertical spacing between repeated watermark cells",
      ),
    ),
  ])

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "水印 Watermark", "Watermark"),
        subtitle=zh_en(
          ctx, "在页面或容器区域叠加防泄密错行平铺水印，原生支持 pointer_events_none 交互零拦截穿透。",
          "Container-clipped staggered watermark overlays with pointer_events_none click pass-through.",
        ),
        badge="Security",
        test_id="page-header-watermark",
      ),
      @chrome.demo_grid([passthrough_demo, preset_demo], single_col=true),
      api,
    ],
    test_id="page-watermark",
  )

  let toc = [
    (
      "passthrough",
      zh_en(ctx, "防泄密水印与穿透点击", "Pointer Pass-Through"),
    ),
    (
      "presets",
      zh_en(ctx, "文案与密度预设", "Text & Grid Density Presets"),
    ),
    ("api", "API"),
  ]
  (node, toc)
}

///|
/// Data Display 5/14: Timeline (`timeline`)
fn page_timeline(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let replay_rev : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(0)
  let log_count : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(2)

  let milestones = [
    @ui_widgets.TimelineItem::new(
      title="v0.1.0 Protocol Freeze",
      description="Single-source binary batch opcodes locked in ui_protocol.",
      timestamp="09:00",
      tone=@ui_widgets.TimelineTone::Default,
    ),
    @ui_widgets.TimelineItem::new(
      title="Dev V8 HMR Connected",
      description="Component-level hot swap with retained Signal state slots.",
      timestamp="10:15",
      tone=@ui_widgets.TimelineTone::Info,
    ),
    @ui_widgets.TimelineItem::new(
      title="120Hz Spring Verification Passed",
      description="HeadlessApp multi-viewport audit passed with 0 layout issues.",
      timestamp="11:40",
      tone=@ui_widgets.TimelineTone::Success,
    ),
    @ui_widgets.TimelineItem::new(
      title="Shader Fallback Activated",
      description="EffectQuality stepped down to Reduced on integrated GPU.",
      timestamp="13:05",
      tone=@ui_widgets.TimelineTone::Warning,
    ),
    @ui_widgets.TimelineItem::new(
      title="Unsafe GenUI Node Blocked",
      description="DynamicActionRegistry rejected unregistered script payload.",
      timestamp="14:20",
      tone=@ui_widgets.TimelineTone::Danger,
    ),
  ]

  let timeline_code =
    #|@ui_widgets.timeline(
    #|  [
    #|    @ui_widgets.TimelineItem::new(
    #|      title="Protocol Freeze",
    #|      description="Binary opcodes locked in ui_protocol.",
    #|      timestamp="09:00",
    #|      tone=@ui_widgets.TimelineTone::Default,
    #|    ),
    #|    @ui_widgets.TimelineItem::new(
    #|      title="120Hz Verification Passed",
    #|      timestamp="11:40",
    #|      tone=@ui_widgets.TimelineTone::Success,
    #|    ),
    #|  ],
    #|  stagger_ms=45.0,
    #|)

  let compact_code =
    #|@ui_widgets.timeline(
    #|  [
    #|    @ui_widgets.TimelineItem::new(title="Build Started", timestamp="15:01", tone=@ui_widgets.TimelineTone::Info),
    #|    @ui_widgets.TimelineItem::new(title="Static Binary Ready", timestamp="15:03", tone=@ui_widgets.TimelineTone::Success),
    #|  ],
    #|  stagger_ms=25.0,
    #|)

  let milestones_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "五种语义色调与错峰动画 Timeline", "Release Milestones (5 Semantic Tones)",
    ),
    description=zh_en(
      ctx, "涵盖 `Default / Info / Success / Warning / Danger` 五种 `TimelineTone` 语义色调与 120Hz 错峰入场动画。",
      "Showcases all 5 TimelineTone semantic colors with 120Hz staggered entrance animation and replay control.",
    ),
    code=timeline_code,
    test_id="demo-timeline",
    fn() {
      let render_tl = fn() -> @ui_dsl.Node {
        @ui_widgets.timeline(
          milestones,
          stagger_ms=45.0,
          test_id="demo-timeline-list",
        )
      }
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          cross_gap=6.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.button(
              "Replay Stagger",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="timeline-replay-btn",
              on_click=fn() { replay_rev.update(fn(r) { r + 1 }) },
            ),
            themed_text_dyn(
              fn() { "Stagger: 45ms · Runs: \{replay_rev.get() + 1}" },
              size=12.5,
              muted=true,
            ),
          ],
        ),
        @ui_dsl.show(
          fn() { replay_rev.get() % 2 == 0 },
          fallback=render_tl,
          render_tl,
        ),
      ])
    },
  )

  let build_steps = [
    @ui_widgets.TimelineItem::new(
      title="moon check --deny-warn --target all",
      description="Verified pure MoonBit dual-target packages.",
      timestamp="T+0.4s",
      tone=@ui_widgets.TimelineTone::Info,
    ),
    @ui_widgets.TimelineItem::new(
      title="moon test --target all",
      description="All headless layout & signal suites green.",
      timestamp="T+1.8s",
      tone=@ui_widgets.TimelineTone::Success,
    ),
    @ui_widgets.TimelineItem::new(
      title="Visual Diff Audit (1280×820 & 640×760)",
      description="Zero container overflow or clipping detected.",
      timestamp="T+3.1s",
      tone=@ui_widgets.TimelineTone::Success,
    ),
    @ui_widgets.TimelineItem::new(
      title="Native AOT Static Artifact Packaged",
      description="0B dev bloat confirmed in release binary.",
      timestamp="T+4.6s",
      tone=@ui_widgets.TimelineTone::Default,
    ),
  ]

  let live_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "渐进式构建日志时间线 Incremental Pipeline Log", "Incremental Pipeline Log",
    ),
    description=zh_en(
      ctx, "采用 keyed `timeline_reactive` 增量挂载：点击追加阶段时仅新阶段平滑入场，已有阶段绝不闪烁重绘。",
      "Backed by keyed `timeline_reactive`: appending stages animates only newly added items with zero flicker on earlier entries.",
    ),
    code=compact_code,
    test_id="demo-timeline-live",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=12.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          cross_gap=6.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.button(
              zh_en(ctx, "追加阶段", "Advance Stage"),
              variant=@ui_widgets.ButtonVariant::Primary,
              test_id="timeline-advance-btn",
              on_click=fn() {
                log_count.update(fn(c) { if c < 4 { c + 1 } else { 1 } })
              },
            ),
            themed_text_dyn(
              fn() { "Visible stages: \{log_count.get()} / 4" },
              size=12.5,
              muted=true,
            ),
          ],
        ),
        @ui_widgets.timeline_reactive(
          fn() {
            let n = log_count.get()
            let out : Array[@ui_widgets.TimelineItem] = []
            for i in 0..<n {
              if i < build_steps.length() {
                out.push(build_steps[i])
              }
            }
            out
          },
          test_id="demo-timeline-steps",
        ),
      ])
    },
  )

  let custom_icon_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "自定义图标与方向 Custom Icon & Placement", "Custom Icon & Placement",
    ),
    description=zh_en(
      ctx, "对齐 Naive UI `customize-icon` 与 `item-placement=\"right\"`：支持自定义节点图标与左右方向切换。",
      "Naive UI `customize-icon` and `item-placement=\"right\"` parity with custom marker icons and right-aligned placement.",
    ),
    code="#|@ui_widgets.timeline(items, item_placement=@ui_widgets.TimelineItemPlacement::Right, icon_size=18.0, render_icon=fn(_, it) { ... })",
    test_id="demo-timeline-custom",
    fn() {
      @ui_widgets.timeline(
        [
          @ui_widgets.TimelineItem::new(
            title=zh_en(ctx, "提交构建任务", "Build Submitted"),
            description=zh_en(
              ctx, "触发 CI 流水线", "CI workflow triggered",
            ),
            timestamp="09:00",
            tone=@ui_widgets.TimelineTone::Info,
          ),
          @ui_widgets.TimelineItem::new(
            title=zh_en(ctx, "双目标检查通过", "Dual-Target Verified"),
            description="wasm / wasm-gc / js / native",
            timestamp="09:02",
            tone=@ui_widgets.TimelineTone::Success,
          ),
          @ui_widgets.TimelineItem::new(
            title=zh_en(ctx, "发布预览包", "Release Packaged"),
            timestamp="09:05",
            tone=@ui_widgets.TimelineTone::Warning,
          ),
        ],
        item_placement=@ui_widgets.TimelineItemPlacement::Right,
        icon_size=18.0,
        render_icon=fn(_idx, it) {
          let glyph = match it.tone {
            Success => "✓"
            Warning => "★"
            Danger => "!"
            _ => "●"
          }
          @ui_dsl.text(
            glyph,
            size=13.0,
            weight=@ui_protocol.FontWeight::Bold,
            color=@ui_dsl.use_theme_peek().accent_primary,
          )
        },
        test_id="demo-timeline-right",
      )
    },
  )

  let horizontal_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "水平时间线 Horizontal Timeline", "Horizontal Timeline",
    ),
    description=zh_en(
      ctx, "开启 `horizontal=true` 呈现水平时间线，支持虚线轨道 `dashed=true`。",
      "Set `horizontal=true` for a horizontal timeline with optional `dashed=true` connector rail.",
    ),
    code="#|@ui_widgets.timeline(items, horizontal=true, dashed=true)",
    test_id="demo-timeline-horizontal",
    fn() {
      @ui_widgets.timeline(
        [
          @ui_widgets.TimelineItem::new(
            title=zh_en(ctx, "需求冻结", "Spec Freeze"),
            timestamp="Day 1",
            tone=@ui_widgets.TimelineTone::Success,
          ),
          @ui_widgets.TimelineItem::new(
            title=zh_en(ctx, "核心实现", "Core Impl"),
            timestamp="Day 3",
            tone=@ui_widgets.TimelineTone::Info,
          ),
          @ui_widgets.TimelineItem::new(
            title=zh_en(ctx, "视觉验收", "Visual Audit"),
            timestamp="Day 5",
            tone=@ui_widgets.TimelineTone::Warning,
          ),
        ],
        horizontal=true,
        dashed=true,
        test_id="demo-timeline-h-list",
      )
    },
  )

  let api = @chrome.api_table(ctx, title="Timeline API", [
    (
      "items",
      "Array[TimelineItem]",
      "—",
      zh_en(
        ctx, "按时间顺序排列的事件节点数组", "Chronological array of timeline event items",
      ),
    ),
    (
      "stagger_ms",
      "Float",
      "40.0",
      zh_en(
        ctx, "每个时间线节点依次入场的错峰延迟毫秒数", "Per-item entrance stagger delay in milliseconds",
      ),
    ),
    (
      "TimelineItem::new(title~, description?, timestamp?, tone?)",
      "(String, String, String, TimelineTone)",
      "Default",
      zh_en(
        ctx, "声明单条时间线节点，支持语义色调与时间戳", "Constructs a timeline node with optional description, timestamp, and tone",
      ),
    ),
    (
      "TimelineTone",
      "Default | Info | Success | Warning | Danger",
      "Default",
      zh_en(
        ctx, "节点圆点与连线的语义色枚举", "Semantic tone enum controlling marker accent color",
      ),
    ),
  ])

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "时间线 Timeline", "Timeline"),
        subtitle=zh_en(
          ctx, "垂直展示按时间顺序发生的里程碑、构建日志与审计事件，内置 120Hz 错峰入场过渡。",
          "Vertical chronological event lists for release milestones, pipeline logs, and audit trails with 120Hz staggered motion.",
        ),
        badge="Data",
        test_id="page-header-timeline",
      ),
      @chrome.demo_grid([
        milestones_demo, live_demo, custom_icon_demo, horizontal_demo,
      ]),
      api,
    ],
    test_id="page-timeline",
  )

  let toc = [
    (
      "milestones",
      zh_en(ctx, "五种语义色调与错峰动画", "Release Milestones"),
    ),
    (
      "pipeline-log",
      zh_en(ctx, "渐进式构建日志时间线", "Incremental Pipeline Log"),
    ),
    ("api", "API"),
  ]
  (node, toc)
}

///|
/// Data Display 6/14: Tree (`tree`, all 17 Naive UI Tree demos)
fn page_tree(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let tree_items : Array[@ui_base.HeadlessTreeItem] = [
    { id: "kaguya", label: "kaguya", depth: 0, has_children: true, },
    { id: "packages", label: "packages", depth: 1, has_children: true, },
    { id: "ui_dsl", label: "ui_dsl", depth: 2, has_children: false, },
    { id: "ui_reactive", label: "ui_reactive", depth: 2, has_children: false, },
    { id: "ui_widgets", label: "ui_widgets", depth: 2, has_children: false, },
    { id: "ui_table", label: "ui_table", depth: 2, has_children: false, },
    { id: "engine_core", label: "engine_core", depth: 2, has_children: false, },
    { id: "cmd", label: "cmd", depth: 1, has_children: true, },
    { id: "main_mbt", label: "main.mbt", depth: 2, has_children: false, },
  ]
  let small_items : Array[@ui_base.HeadlessTreeItem] = [
    { id: "0", label: "0", depth: 0, has_children: true, },
    { id: "0-0", label: "0-0", depth: 1, has_children: true, },
    { id: "0-0-0", label: "0-0-0", depth: 2, has_children: false, },
    { id: "0-0-1", label: "0-0-1", depth: 2, has_children: false, },
    { id: "0-1", label: "0-1", depth: 1, has_children: false, },
    { id: "1", label: "1", depth: 0, has_children: true, },
    { id: "1-0", label: "1-0", depth: 1, has_children: false, },
  ]

  // 1. Basic
  let s1 = @ui_reactive.use_signal("0-0-0")
  let e1 = @ui_reactive.use_signal(["0", "0-0"])
  let d1 = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "基础用法", "Basic"),
    description=zh_en(
      ctx, "基础层级目录树，支持展开收起与节点选中。", "Standard collapsible tree with selection.",
    ),
    code="#|@ui_widgets.tree_view(items, selected=sel, expanded=exp)",
    test_id="demo-tree-basic",
    fn() { @ui_widgets.tree_view(small_items, selected=s1, expanded=e1) },
  )

  // 2. Custom Field / Block Line & Indent
  let s2 = @ui_reactive.use_signal("0-0-1")
  let d2 = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "自定义缩进与整行高亮", "Block Line & Custom Indent",
    ),
    description=zh_en(
      ctx, "开启 block_line=true 与自定义缩进 indent_px=24。", "Full-width row hit highlight (`block_line=true`) and custom `indent_px`.",
    ),
    code="#|@ui_widgets.tree_view(items, block_line=true, indent_px=24.0, default_expand_all=true)",
    test_id="demo-tree-custom-field",
    fn() {
      @ui_widgets.tree_view(
        small_items,
        selected=s2,
        block_line=true,
        indent_px=24.0,
        default_expand_all=true,
      )
    },
  )

  // 3. Multiple Select
  let m3 = @ui_reactive.use_signal(["0-0-0", "1-0"])
  let d3 = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "多选节点 (Multiple)", "Multiple Selection"),
    description=zh_en(
      ctx, "开启 multiple=true 支持点击多选任意节点。", "Select multiple nodes concurrently via `multiple=true`.",
    ),
    code="#|@ui_widgets.tree_view(items, multiple=true, selected_keys=keys, default_expand_all=true)",
    test_id="demo-tree-multiple",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=8.0, children=[
        @ui_widgets.tree_view(
          small_items,
          multiple=true,
          selected_keys=m3,
          default_expand_all=true,
        ),
        readout_pill(fn() { "Selected count: \{m3.get().length()}" }),
      ])
    },
  )

  // 4. Cascade Checkable + Strategy
  let c4_chk = @ui_reactive.use_signal(["ui_dsl", "ui_widgets"])
  let c4_exp = @ui_reactive.use_signal(["kaguya", "packages"])
  let c4_cas = @ui_reactive.use_signal(true)
  let c4_strat_k = @ui_reactive.use_signal("child")
  let c4_strat = @ui_reactive.use_signal(@ui_widgets.TreeCheckStrategy::Child)
  let _ = @ui_reactive.use_effect(fn() {
    c4_strat.set(
      match c4_strat_k.get() {
        "all" => @ui_widgets.TreeCheckStrategy::All
        "parent" => @ui_widgets.TreeCheckStrategy::Parent
        _ => @ui_widgets.TreeCheckStrategy::Child
      },
    )
  })
  let d4 = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "级联选择与勾选策略 (Cascade)", "Cascade & Check Strategy",
    ),
    description=zh_en(
      ctx, "实时切换 cascade 与 Child / Parent / All 勾选策略，父节点自动展示半选态 (−)。",
      "Toggle `cascade` and `Child`/`Parent`/`All` check strategies with tri-state indeterminate parents.",
    ),
    code="#|@ui_widgets.tree_view(items, checkable=true, cascade_signal=cas, check_strategy_signal=strat, checked=chk)",
    test_id="demo-tree-view",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=8.0, children=[
        @ui_dsl.row(
          gap=10.0,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          align=@ui_protocol.Align::Center,
          children=[
            @ui_widgets.switch_toggle(c4_cas, label="Cascade"),
            @ui_widgets.segmented_control(c4_strat_k, [
              ("child", "Child"),
              ("parent", "Parent"),
              ("all", "All"),
            ]),
          ],
        ),
        @ui_widgets.tree_view(
          tree_items,
          expanded=c4_exp,
          checkable=true,
          cascade_signal=c4_cas,
          check_strategy_signal=c4_strat,
          checked=c4_chk,
          test_id="demo-pkg-tree",
        ),
        readout_pill(
          fn() { "Checked (\{c4_chk.get().length()})" },
          test_id="tree-selected-readout",
        ),
      ])
    },
  )

  // 5. Filter / Search
  let f5_q = @ui_reactive.use_signal("")
  let f5_irr = @ui_reactive.use_signal(false)
  let d5 = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "搜索过滤 (Filter)", "Search Filter"),
    description=zh_en(
      ctx, "输入关键词实时过滤并自动展开匹配祖先，支持切换是否显示无关节点。",
      "Live keyword filtering with ancestor auto-expansion and `show_irrelevant_nodes`.",
    ),
    code="#|@ui_widgets.tree_view(items, filter_query=q, show_irrelevant_nodes=false)",
    test_id="demo-tree-filter",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=8.0, children=[
        @ui_dsl.row(
          gap=8.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.text_input(
              f5_q,
              placeholder=zh_en(ctx, "输入 widget / main...", "Filter..."),
              size=@ui_widgets.InputSize::Small,
              width=@ui_protocol.Size::Px(180.0),
              test_id="tree-filter-input",
            ),
            @ui_widgets.switch_toggle(
              f5_irr,
              label=zh_en(ctx, "显示无关节点", "Show irrelevant"),
            ),
          ],
        ),
        @ui_dsl.show(
          fn() { f5_irr.get() },
          fallback=fn() {
            @ui_widgets.tree_view(
              tree_items,
              filter_query=f5_q,
              default_expand_all=true,
            )
          },
          fn() {
            @ui_widgets.tree_view(
              tree_items,
              filter_query=f5_q,
              show_irrelevant_nodes=true,
              default_expand_all=true,
            )
          },
        ),
      ])
    },
  )

  // 6. Drag & Drop
  let drag_log = @ui_reactive.use_signal(
    zh_en(
      ctx, "拖拽任意节点到另一节点释放", "Drag any node onto another node",
    ),
  )
  let d6 = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "拖拽节点 (Drag & Drop)", "Drag & Drop"),
    description=zh_en(
      ctx, "开启 draggable=true 并监听 on_drop(src, dst, pos)。", "Enable node drag-and-drop with `draggable=true` and `on_drop`.",
    ),
    code="#|@ui_widgets.tree_view(items, draggable=true, on_drop=fn(s, d, pos) { ... })",
    test_id="demo-tree-drag",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=8.0, children=[
        @ui_widgets.tree_view(
          small_items,
          draggable=true,
          default_expand_all=true,
          on_drop=fn(src, dst, _pos) {
            drag_log.set("Dropped \{src} -> \{dst}")
          },
        ),
        readout_pill(fn() { drag_log.get() }),
      ])
    },
  )

  // 7. Virtual / Large Scrollable Tree
  let big_tree : Array[@ui_base.HeadlessTreeItem] = []
  for i in 1..<=12 {
    big_tree.push({
      id: "g-\{i}",
      label: "Section \{i}",
      depth: 0,
      has_children: true,
    })
    for j in 1..<=4 {
      big_tree.push({
        id: "g-\{i}-\{j}",
        label: "Node \{i}.\{j}",
        depth: 1,
        has_children: false,
      })
    }
  }
  let d7 = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "大量数据滚动", "Large Scrollable Tree"),
    description=zh_en(
      ctx, "60 节点多级目录在定高滚动容器内流畅浏览。", "Scrollable container hosting a 60-node multi-level hierarchy.",
    ),
    code="#|@ui_dsl.scroll_container(height=Px(180.0), children=[@ui_widgets.tree_view(big_tree)])",
    test_id="demo-tree-virtual",
    fn() {
      @ui_dsl.scroll_container(
        width=@ui_protocol.Size::Fill,
        height=@ui_protocol.Size::Px(170.0),
        children=[@ui_widgets.tree_view(big_tree, default_expand_all=true)],
      )
    },
  )

  // 8. Async Lazy Load
  let async_items : @ui_reactive.Signal[Array[@ui_base.HeadlessTreeItem]] = @ui_reactive.use_signal([
      { id: "tao-1", label: "道生一", depth: 0, has_children: true, },
      { id: "tao-2", label: "一生二", depth: 0, has_children: true, },
    ],
  )
  let async_exp : @ui_reactive.Signal[Array[String]] = @ui_reactive.use_signal([])
  let async_loaded : Ref[Map[String, Bool]] = Ref(Map([]))
  let d8 = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "异步加载 (Async)", "Async Lazy Load"),
    description=zh_en(
      ctx, "点击展开节点时通过 on_load 动态追加子节点。", "Dynamically load child branches on expand via `items_signal` + `on_load`.",
    ),
    code="#|@ui_widgets.tree_view([], items_signal=nodes, on_load=fn(id) { ... })",
    test_id="demo-tree-async",
    fn() {
      @ui_widgets.tree_view(
        [],
        items_signal=async_items,
        expanded=async_exp,
        on_load=fn(pid) {
          if !async_loaded.val.contains(pid) {
            async_loaded.val[pid] = true
            async_items.update(fn(arr) {
              let out : Array[@ui_base.HeadlessTreeItem] = []
              for it in arr {
                out.push(it)
                if it.id == pid {
                  out.push({
                    id: "\{pid}-a",
                    label: "二生三",
                    depth: it.depth + 1,
                    has_children: false,
                  })
                  out.push({
                    id: "\{pid}-b",
                    label: "三生万物",
                    depth: it.depth + 1,
                    has_children: false,
                  })
                }
              }
              out
            })
          }
        },
        test_id="demo-async-tree",
      )
    },
  )

  // 9. Disabled Nodes & Checkboxes
  let d9_chk = @ui_reactive.use_signal(["0-0-0"])
  let d9 = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "禁用节点 (Disabled)", "Disabled Nodes"),
    description=zh_en(
      ctx, "支持 disabled_ids 禁用整行节点及 checkbox_disabled_ids 单独禁用复选框。",
      "Disable whole rows (`disabled_ids`) or checkboxes independently (`checkbox_disabled_ids`).",
    ),
    code="#|@ui_widgets.tree_view(items, checkable=true, disabled_ids=[\"0-1\"], checkbox_disabled_ids=[\"1-0\"])",
    test_id="demo-tree-disabled",
    fn() {
      @ui_widgets.tree_view(
        small_items,
        checkable=true,
        checked=d9_chk,
        disabled_ids=["0-1"],
        checkbox_disabled_ids=["1-0"],
        default_expand_all=true,
      )
    },
  )

  // 10. Prefix & Suffix
  let d10 = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "前缀与后缀 (Prefix & Suffix)", "Prefix & Suffix"),
    description=zh_en(
      ctx, "通过 render_prefix / render_suffix 按展开态自定义节点前后缀。",
      "Render dynamic prefix/suffix slots per node receiving `is_expanded`.",
    ),
    code="#|@ui_widgets.tree_view(items, render_prefix=..., render_suffix=...)",
    test_id="demo-tree-prefix-suffix",
    fn() {
      @ui_widgets.tree_view(
        small_items,
        default_expand_all=true,
        render_prefix=fn(it, exp) {
          themed_text_dyn(
            fn() {
              if it.has_children {
                if exp {
                  "▾"
                } else {
                  "▸"
                }
              } else {
                "•"
              }
            },
            size=12.0,
            accent=true,
          )
        },
        render_suffix=fn(it, _exp) {
          @ui_widgets.badge(
            if it.has_children {
              "Dir"
            } else {
              "Leaf"
            },
            variant=@ui_widgets.BadgeVariant::Neutral,
          )
        },
      )
    },
  )

  // 11. Batch Render / Ellipsis
  let long_items : Array[@ui_base.HeadlessTreeItem] = [
    {
      id: "l1",
      label: "packages/kaguya_studio/pages/comp_display/data_display_pages.mbt",
      depth: 0,
      has_children: true,
    },
    {
      id: "l2",
      label: "very_long_monorepo_module_identifier_that_truncates_cleanly_with_ellipsis.mbt",
      depth: 1,
      has_children: false,
    },
  ]
  let d11 = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "超长文本省略 (Ellipsis)", "Ellipsis Truncation"),
    description=zh_en(
      ctx, "开启 ellipsis=true 防止超长路径撑破树容器宽度。", "Truncate overflowing labels cleanly via `ellipsis=true`.",
    ),
    code="#|@ui_widgets.tree_view(long_items, ellipsis=true, default_expand_all=true)",
    test_id="demo-tree-ellipsis",
    fn() {
      @ui_widgets.tree_view(long_items, ellipsis=true, default_expand_all=true)
    },
  )

  // 12. Custom Switcher Icon
  let d12 = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "自定义展开图标 (Switcher Icon)", "Custom Switcher Icon",
    ),
    description=zh_en(
      ctx, "通过 render_switcher_icon 替换默认的展开/收起箭头。", "Replace the default expand chevron via `render_switcher_icon`.",
    ),
    code="#|@ui_widgets.tree_view(items, render_switcher_icon=fn(exp) { ... })",
    test_id="demo-tree-switcher",
    fn() {
      @ui_widgets.tree_view(small_items, default_expand_all=true, render_switcher_icon=fn(
        exp,
      ) {
        themed_text_dyn(
          fn() { if exp { "−" } else { "+" } },
          size=13.0,
          weight=@ui_protocol.FontWeight::Bold,
          accent=true,
        )
      })
    },
  )

  // 13. File Tree
  let nav_sel = @ui_reactive.use_signal("docs-getting-started")
  let nav_exp = @ui_reactive.use_signal(["docs"])
  let nav_items : Array[@ui_base.HeadlessTreeItem] = [
    { id: "docs", label: "Documentation", depth: 0, has_children: true, },
    {
      id: "docs-getting-started",
      label: "getting-started.md",
      depth: 1,
      has_children: false,
    },
    {
      id: "docs-reactive",
      label: "reactivity.md",
      depth: 1,
      has_children: false,
    },
    { id: "examples", label: "Examples", depth: 0, has_children: true, },
    { id: "ex-studio", label: "studio.mbt", depth: 1, has_children: false, },
  ]
  let d13 = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "文件树 (File Tree)", "File Tree"),
    description=zh_en(
      ctx, "开启 file_tree=true 自动切换 📁/📂 与 📄 图标，点击目录整行展开。",
      "Built-in `file_tree=true` with dynamic open/closed folder & file icons.",
    ),
    code="#|@ui_widgets.tree_view(items, file_tree=true, show_line=true)",
    test_id="demo-tree-compact",
    fn() {
      @ui_widgets.tree_view(
        nav_items,
        selected=nav_sel,
        expanded=nav_exp,
        file_tree=true,
        show_line=true,
        test_id="demo-compact-tree",
      )
    },
  )

  // 14. Node Context Menu Events
  let ctx_msg = @ui_reactive.use_signal(
    zh_en(
      ctx, "右键任意节点触发 on_context_menu", "Right-click any node to trigger on_context_menu",
    ),
  )
  let d14 = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "节点事件与右键菜单", "Node Events & Context Menu",
    ),
    description=zh_en(
      ctx, "监听 on_select 与 on_context_menu 联动右键操作。", "Handle `on_select` and right-click `on_context_menu` per node.",
    ),
    code="#|@ui_widgets.tree_view(items, on_context_menu=fn(id) { ... })",
    test_id="demo-tree-events",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=8.0, children=[
        @ui_widgets.tree_view(small_items, default_expand_all=true, on_context_menu=fn(
          id,
        ) {
          ctx_msg.set("Right-clicked node: \{id}")
        }),
        readout_pill(fn() { ctx_msg.get() }),
      ])
    },
  )

  // 15. Show Line
  let d15 = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "显示连接线 (Show Line)", "Show Line"),
    description=zh_en(
      ctx, "开启 show_line=true 渲染层级缩进辅助线。", "Render vertical indent guide lines with `show_line=true`.",
    ),
    code="#|@ui_widgets.tree_view(items, show_line=true, default_expand_all=true)",
    test_id="demo-tree-show-line",
    fn() {
      @ui_widgets.tree_view(tree_items, show_line=true, default_expand_all=true)
    },
  )

  // 16. Checkbox Placement (Left / Right)
  let p16_pos = @ui_reactive.use_signal("right")
  let p16_chk = @ui_reactive.use_signal(["0-0-0"])
  let d16 = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "勾选框位置 (Checkbox Placement)", "Checkbox Placement",
    ),
    description=zh_en(
      ctx, "支持将复选框置于左侧或行尾右侧。", "Place checkboxes on the Left or Right edge of tree rows.",
    ),
    code="#|@ui_widgets.tree_view(items, checkable=true, checkbox_placement=Right)",
    test_id="demo-tree-chk-place",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=8.0, children=[
        @ui_widgets.segmented_control(p16_pos, [
          ("left", "Left"),
          ("right", "Right"),
        ]),
        @ui_dsl.show(
          fn() { p16_pos.get() == "right" },
          fallback=fn() {
            @ui_widgets.tree_view(
              small_items,
              checkable=true,
              checked=p16_chk,
              checkbox_placement=@ui_widgets.TreeCheckboxPlacement::Left,
              default_expand_all=true,
            )
          },
          fn() {
            @ui_widgets.tree_view(
              small_items,
              checkable=true,
              checked=p16_chk,
              checkbox_placement=@ui_widgets.TreeCheckboxPlacement::Right,
              default_expand_all=true,
            )
          },
        ),
      ])
    },
  )

  // 17. Override Default Node Click Behavior
  let d17_exp = @ui_reactive.use_signal(["0"])
  let d17_sel = @ui_reactive.use_signal("0-0-0")
  let d17 = @chrome.demo_card(
    ctx,
    title=zh_en(ctx, "覆盖默认点击行为", "Override Click Behavior"),
    description=zh_en(
      ctx, "点击父节点仅展开/收起（ToggleExpand），点击叶节点选中（ToggleSelect）。",
      "Override click: parent nodes toggle expand only while leaves toggle selection.",
    ),
    code="#|@ui_widgets.tree_view(items, override_default_node_click_behavior=fn(it) { ... })",
    test_id="demo-tree-override",
    fn() {
      @ui_widgets.tree_view(small_items, selected=d17_sel, expanded=d17_exp, override_default_node_click_behavior=fn(
        it,
      ) {
        if it.has_children {
          @ui_widgets.TreeClickBehavior::ToggleExpand
        } else {
          @ui_widgets.TreeClickBehavior::ToggleSelect
        }
      })
    },
  )

  let api = @chrome.api_table(ctx, title="Tree API", [
    (
      "items / items_signal / loading_ids",
      "Array / Signal?",
      "-",
      zh_en(
        ctx, "静态或响应式树节点数据源与异步加载态", "Static/reactive tree items and loading node IDs",
      ),
    ),
    (
      "multiple / selected / selected_keys",
      "Bool / Signal?",
      "false",
      zh_en(
        ctx, "单选与多选节点状态", "Single and multi-node selection",
      ),
    ),
    (
      "checkable / cascade / check_strategy / checkbox_placement",
      "Bool / Enum",
      "false / true / Child / Left",
      zh_en(
        ctx, "复选框级联、策略与左右布局", "Tri-state checkboxes, cascade, strategy, and placement",
      ),
    ),
    (
      "filter_query / show_irrelevant_nodes / show_line / file_tree / ellipsis",
      "Signal? / Bool",
      "false",
      zh_en(
        ctx, "搜索过滤、连接线、文件树模式与文本省略", "Search filter, guide lines, file tree, and ellipsis",
      ),
    ),
    (
      "disabled_ids / checkbox_disabled_ids / draggable / on_drop / on_load",
      "Array / Bool / Fn?",
      "[] / false",
      zh_en(
        ctx, "禁用控制、拖拽重排与异步懒加载", "Disabled lists, drag-drop, and lazy load",
      ),
    ),
    (
      "render_prefix / render_suffix / render_switcher_icon / override_default_node_click_behavior",
      "Fn?",
      "None",
      zh_en(
        ctx, "前后缀、展开图标与点击行为定制", "Custom prefix/suffix, switcher icon, and click override",
      ),
    ),
  ])

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "树形控件 Tree", "Tree (TreeView)"),
        subtitle=zh_en(
          ctx, "完整对标 Naive UI 的 17 组树形控件演示：基础、多选、级联策略、过滤、拖拽、异步加载、禁用、前后缀、自定义展开图标、文件树、连接线与点击覆盖。",
          "Full 17-demo Naive UI Tree showcase covering basic, multiple, cascade, filter, drag-drop, async load, disabled, prefix/suffix, switcher icon, file tree, show-line, checkbox placement, and click override.",
        ),
        badge="Data",
        test_id="page-header-tree",
      ),
      @chrome.demo_grid([
        d1, d2, d3, d4, d5, d6, d7, d8, d9, d10, d11, d12, d13, d14, d15, d16, d17,
      ]),
      api,
    ],
    test_id="page-tree",
  )

  let toc = [
    (
      "basic",
      zh_en(ctx, "基础、多选与级联", "Basic, Multiple & Cascade"),
    ),
    ("filter", zh_en(ctx, "过滤、拖拽与异步", "Filter, Drag & Async")),
    (
      "custom",
      zh_en(
        ctx, "文件树、自定义与覆盖", "File Tree, Custom & Override",
      ),
    ),
    ("api", "API"),
  ]
  (node, toc)
}

///|
/// Data Display 7/14: VirtualList (`virtual-list`)
fn page_virtual_list(
  ctx : @core.StudioContext,
) -> (@ui_dsl.Node, Array[(String, String)]) {
  let clicked_vlist_row : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(
    -1,
  )
  let vlist_sb_key = @ui_reactive.use_signal("overlay")
  let fixed_sb = @ui_reactive.use_signal(false)

  let dyn_total = 1000
  let dyn_state = @ui_widgets.VirtualListState::new(default_height=48.0)
  for i in 0..<dyn_total {
    if i % 3 == 0 {
      dyn_state.set_item_height(i, 72.0)
    } else if i % 5 == 0 {
      dyn_state.set_item_height(i, 92.0)
    }
  }
  let dyn_jump_target : @ui_reactive.Signal[Int32] = @ui_reactive.use_signal(0)

  let vlist_code =
    #|let selected = @ui_reactive.use_signal(-1)
    #|@ui_widgets.virtual_list(
    #|  fn() { 10000 },
    #|  item_height=36.0,
    #|  viewport_height=240.0,
    #|  width=@ui_protocol.Size::Fill,
    #|  overscan=4,
    #|  // Overlay (auto-hide, hover stays visible) | Fixed (12px gutter) | Hidden
    #|  scrollbar_mode=@ui_protocol.ScrollbarMode::Overlay,
    #|  fn(idx) {
    #|    @ui_base.headless_button(
    #|      @ui_dsl.row(children=[@ui_dsl.text("Row #\{idx + 1}")]),
    #|      "Select row #\{idx + 1}",
    #|      on_press=fn() { selected.set(idx) },
    #|    )
    #|  },
    #|)

  let dyn_code =
    #|let state = @ui_widgets.VirtualListState::new(default_height=48.0)
    #|state.set_item_height(0, 72.0)
    #|state.scroll_to_index(499)
    #|@ui_widgets.virtual_list_dynamic(
    #|  fn() { 1000 },
    #|  state~,
    #|  viewport_height=220.0,
    #|  width=@ui_protocol.Size::Fill,
    #|  overscan=3,
    #|  fn(idx) { render_variable_card(idx) },
    #|)

  let fixed_height_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "10,000 行定高虚拟列表 VirtualList（双模式可拖拽滚动条）",
      "10,000-Row Fixed-Height VirtualList (Dual-Mode Scrollbar)",
    ),
    description=zh_en(
      ctx, "仅挂载可见窗口与 overscan 缓冲区；支持「浮动自动隐藏 (Overlay)」与「固定占位宽度 (Fixed · 12px)」两种滚动条模式，均可直接拖拽滑块或点击轨道跳转。",
      "Mounts only visible viewport rows + overscan; switch between Overlay (auto-hide, stays visible on hover) and Fixed (12px reserved gutter) draggable scrollbars.",
    ),
    code=vlist_code,
    test_id="demo-virtual-list",
    fn() {
      let render_vlist = fn(mode : @ui_protocol.ScrollbarMode) -> @ui_dsl.Node {
        @ui_widgets.virtual_list(
          fn() { 10000 },
          item_height=36.0,
          viewport_height=240.0,
          width=@ui_protocol.Size::Fill,
          overscan=4,
          scrollbar_mode=mode,
          label="10000 Virtual Rows",
          test_id="demo-vlist-10k",
          fn(idx) {
            let row_lbl = @ui_dsl.text(
              "Row #\{idx + 1} — Telemetry Event",
              size=13.0,
              weight=@ui_protocol.FontWeight::Medium,
              color=@ui_dsl.use_theme_peek().text_primary,
              animate=@ui_dsl.theme_transition(),
            )
            @ui_dsl.bind_text_style(row_lbl, fn() {
              let t = @ui_dsl.use_theme()
              let is_sel = clicked_vlist_row.get() == idx
              {
                font_size: 13.0,
                weight: if is_sel {
                  @ui_protocol.FontWeight::SemiBold
                } else {
                  @ui_protocol.FontWeight::Medium
                },
                color: if is_sel {
                  t.text_on_accent
                } else {
                  t.text_primary
                },
                align: @ui_protocol.TextAlign::Left,
                monospace: false,
              }
            })
            let row_node = @ui_dsl.row(
              style=@ui_dsl.Style::of([
                @ui_dsl.w_fill(),
                @ui_dsl.h(34.0),
                @ui_dsl.pad_xy(12.0, 6.0),
                @ui_dsl.align(@ui_protocol.Align::Center),
                @ui_dsl.justify(@ui_protocol.Justify::SpaceBetween),
                @ui_dsl.radius(4.0),
                @ui_dsl.bg_dyn(fn() {
                  let t = @ui_dsl.use_theme()
                  if clicked_vlist_row.get() == idx {
                    t.accent_primary
                  } else if idx % 2 == 0 {
                    t.bg_surface
                  } else {
                    t.bg_surface_secondary
                  }
                }),
                @ui_dsl.animate(@ui_dsl.theme_transition()),
              ]),
              test_id="vlist-row-\{idx}",
              children=[
                row_lbl,
                @ui_widgets.badge(
                  if idx % 3 == 0 {
                    "OK"
                  } else {
                    "SYNC"
                  },
                  variant=if idx % 3 == 0 {
                    @ui_widgets.BadgeVariant::Success
                  } else {
                    @ui_widgets.BadgeVariant::Neutral
                  },
                ),
              ],
            )
            @ui_base.headless_button(row_node, "Select row \{idx + 1}", on_press=fn() {
              clicked_vlist_row.set(idx)
            })
          },
        )
      }
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=10.0,
          cross_gap=6.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            themed_text(
              zh_en(ctx, "滚动条模式：", "Scrollbar Mode:"),
              size=12.5,
              muted=true,
            ),
            @ui_widgets.segmented_control(
              vlist_sb_key,
              [
                (
                  "overlay",
                  zh_en(
                    ctx, "浮动自动隐藏 (Overlay)", "Overlay Auto-Hide",
                  ),
                ),
                (
                  "fixed",
                  zh_en(
                    ctx, "固定占位宽度 (Fixed)", "Fixed Gutter (12px)",
                  ),
                ),
              ],
              test_id="vlist-scrollbar-mode-switch",
              on_change=fn(mode) { fixed_sb.set(mode == "fixed") },
            ),
          ],
        ),
        themed_text_dyn(
          fn() {
            if fixed_sb.get() {
              zh_en(
                ctx, "固定占位宽度 (ScrollbarMode::Fixed)：右侧固定占用 12px 宽度，常驻显示且可拖拽",
                "Fixed (ScrollbarMode::Fixed): reserves 12px width on the right, always visible and draggable",
              )
            } else {
              zh_en(
                ctx, "浮动自动隐藏 (ScrollbarMode::Overlay)：浮动在内容上方，悬停显示不消失，可直接拖拽",
                "Overlay (ScrollbarMode::Overlay): floats over content, stays visible on hover, directly draggable",
              )
            }
          },
          size=12.5,
          muted=true,
          test_id="vlist-scrollbar-mode-desc",
        ),
        readout_pill(
          fn() {
            let idx = clicked_vlist_row.get()
            let mode_lbl = if fixed_sb.get() {
              "Fixed (12px)"
            } else {
              "Overlay"
            }
            if idx < 0 {
              "Mode: \{mode_lbl} · Total rows: 10,000 · Drag scrollbar or click any row below"
            } else {
              "Mode: \{mode_lbl} · Selected virtual row #\{idx + 1} / 10,000 — Stream event payload #\{idx + 1}"
            }
          },
          test_id="vlist-selected-readout",
        ),
        @ui_dsl.show(
          fn() { fixed_sb.get() },
          fallback=fn() { render_vlist(@ui_protocol.ScrollbarMode::Overlay) },
          fn() { render_vlist(@ui_protocol.ScrollbarMode::Fixed) },
        ),
      ])
    },
  )

  let dynamic_height_demo = @chrome.demo_card(
    ctx,
    title=zh_en(
      ctx, "不定高虚拟列表 VirtualListDynamic & 编程跳转", "Variable-Height VirtualListDynamic & Programmatic Jump",
    ),
    description=zh_en(
      ctx, "使用 `VirtualListState` 管理不同行高（48px / 72px / 92px）并支持 `scroll_to_index` 精准定位跳转。",
      "Uses `VirtualListState` to handle heterogeneous row heights (48px / 72px / 92px) with `scroll_to_index` jumping.",
    ),
    code=dyn_code,
    test_id="demo-virtual-list-dynamic",
    fn() {
      @ui_dsl.column(width=@ui_protocol.Size::Fill, gap=10.0, children=[
        @ui_dsl.row(
          width=@ui_protocol.Size::Fill,
          gap=8.0,
          cross_gap=6.0,
          align=@ui_protocol.Align::Center,
          flex_wrap=@ui_protocol.FlexWrap::Wrap,
          children=[
            @ui_widgets.button(
              "Jump #1",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="vlist-dyn-jump-0",
              on_click=fn() {
                dyn_state.scroll_to_index(0)
                dyn_jump_target.set(0)
              },
            ),
            @ui_widgets.button(
              "Jump #120",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="vlist-dyn-jump-120",
              on_click=fn() {
                dyn_state.scroll_to_index(120)
                dyn_jump_target.set(120)
              },
            ),
            @ui_widgets.button(
              "Jump #500",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="vlist-dyn-jump-500",
              on_click=fn() {
                dyn_state.scroll_to_index(499)
                dyn_jump_target.set(499)
              },
            ),
            @ui_widgets.button(
              "Jump #1000",
              variant=@ui_widgets.ButtonVariant::Secondary,
              test_id="vlist-dyn-jump-999",
              on_click=fn() {
                dyn_state.scroll_to_index(999)
                dyn_jump_target.set(999)
              },
            ),
          ],
        ),
        @ui_widgets.virtual_list_dynamic(
          fn() { dyn_total },
          state=dyn_state,
          viewport_height=220.0,
          width=@ui_protocol.Size::Fill,
          overscan=3,
          label="1000 Variable-Height Cards",
          test_id="demo-vlist-dynamic-400",
          fn(idx) {
            let h_px : Float = if idx % 3 == 0 {
              66.0
            } else if idx % 5 == 0 {
              86.0
            } else {
              42.0
            }
            let tier = if idx % 3 == 0 {
              "Medium · 72px"
            } else if idx % 5 == 0 {
              "Tall · 92px"
            } else {
              "Compact · 48px"
            }
            @ui_dsl.column(
              style=@ui_dsl.Style::of([
                @ui_dsl.w_fill(),
                @ui_dsl.h(h_px),
                @ui_dsl.shrinkable(),
                @ui_dsl.clip_overflow(),
                @ui_dsl.pad_xy(12.0, 8.0),
                @ui_dsl.gap(4.0),
                @ui_dsl.justify(@ui_protocol.Justify::Center),
                @ui_dsl.radius(6.0),
                @ui_dsl.bg_dyn(fn() {
                  let t = @ui_dsl.use_theme()
                  if idx % 2 == 0 {
                    t.bg_surface
                  } else {
                    t.bg_surface_secondary
                  }
                }),
                @ui_dsl.border_dyn(fn() {
                  (1.0, @ui_dsl.use_theme().border_subtle)
                }),
              ]),
              children=[
                @ui_dsl.row(
                  width=@ui_protocol.Size::Fill,
                  justify=@ui_protocol.Justify::SpaceBetween,
                  align=@ui_protocol.Align::Center,
                  children=[
                    themed_text(
                      "Entry #\{idx + 1}",
                      size=13.0,
                      weight=@ui_protocol.FontWeight::SemiBold,
                    ),
                    @ui_widgets.badge(
                      tier,
                      variant=@ui_widgets.BadgeVariant::Neutral,
                    ),
                  ],
                ),
                if idx % 3 == 0 || idx % 5 == 0 {
                  themed_text(
                    "Variable-height virtual slot with exact prefix-offset scroll anchor.",
                    size=12.0,
                    muted=true,
                  )
                } else {
                  @ui_dsl.row()
                },
              ],
            )
          },
        ),
        readout_pill(
          fn() {
            let sy = dyn_state.scroll_y.get().to_int()
            let (vis_start, vis_end, _, _) = dyn_state.visible_window(
              dyn_total,
              220.0,
              overscan=0,
            )
            let range_end = if vis_end > vis_start {
              vis_end
            } else {
              vis_start + 1
            }
            "Visible: #\{vis_start + 1}–#\{range_end} · scroll_y: \{sy}px · Last jump: #\{dyn_jump_target.get() + 1} / \{dyn_total}"
          },
          test_id="vlist-dyn-readout",
        ),
      ])
    },
  )

  let api = @chrome.api_table(ctx, title="VirtualList API", [
    (
      "virtual_list(count, item_height~, viewport_height~)",
      "(() -> Int32, Float, Float)",
      "—",
      zh_en(
        ctx, "定高虚拟滚动容器，按需挂载可见窗口", "Fixed-height virtualized scroller mounting only visible rows",
      ),
    ),
    (
      "virtual_list_dynamic(count, state~, viewport_height~)",
      "(() -> Int32, VirtualListState, Float)",
      "—",
      zh_en(
        ctx, "支持逐行高度覆写与索引跳转的不定高虚拟列表", "Variable-height virtualized list backed by VirtualListState",
      ),
    ),
    (
      "scrollbar_mode",
      "@ui_protocol.ScrollbarMode (Overlay | Fixed | Hidden)",
      "Overlay",
      zh_en(
        ctx, "滚动条模式：Overlay（浮动自动隐藏）、Fixed（固定 12px 占位）或 Hidden",
        "Scrollbar presentation: Overlay (floats over content), Fixed (12px reserved gutter), or Hidden",
      ),
    ),
    (
      "overscan",
      "Int32",
      "3",
      zh_en(
        ctx, "视口上下预渲染缓冲行数，减少高速滚动闪烁", "Extra rows mounted above and below the viewport to keep fast scrolling smooth",
      ),
    ),
    (
      "VirtualListState::scroll_to_index(idx)",
      "(Int32) -> Unit",
      "—",
      zh_en(
        ctx, "编程式精确滚动至指定数据行索引", "Programmatically jumps scroll offset to the target row index",
      ),
    ),
  ])

  let node = @chrome.page_animated_shell(
    [
      @chrome.page_header(
        title=zh_en(ctx, "虚拟列表 VirtualList", "VirtualList"),
        subtitle=zh_en(
          ctx, "面向万级长列表的窗口化虚拟滚动容器，提供定高与不定高双引擎及 Overlay / Fixed 双模式可拖拽滚动条。",
          "Windowed virtualization for 10k+ row lists with fixed and dynamic-height engines plus Overlay/Fixed draggable scrollbars.",
        ),
        badge="10k+",
        test_id="page-header-virtual-list",
      ),
      @chrome.demo_grid(
        [fixed_height_demo, dynamic_height_demo],
        single_col=true,
      ),
      api,
    ],
    test_id="page-virtual-list",
  )

  let toc = [
    (
      "fixed-height",
      zh_en(ctx, "10,000 行定高虚拟列表", "10,000-Row Fixed-Height"),
    ),
    (
      "dynamic-height",
      zh_en(ctx, "不定高虚拟列表", "Variable-Height Dynamic"),
    ),
    ("api", "API"),
  ]
  (node, toc)
}
