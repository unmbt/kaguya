///|
/// Single navigation entry across Docs, Components, and Interactive Labs.
#derive(Eq, Debug)
pub(all) struct NavItem {
  slug : String
  title_zh : String
  title_en : String
  subtitle_zh : String
  subtitle_en : String
  route : StudioRoute
  badge : String
  keywords : String
}

///|
/// Sidebar navigation group containing related `NavItem` entries.
#derive(Eq, Debug)
pub(all) struct NavGroup {
  id : String
  title_zh : String
  title_en : String
  items : Array[NavItem]
}

///|
/// Localized display title for a `NavItem`.
pub fn NavItem::title(self : NavItem, is_zh : Bool) -> String {
  if is_zh {
    self.title_zh
  } else {
    self.title_en
  }
}

///|
/// Localized subtitle / short description for a `NavItem`.
pub fn NavItem::subtitle(self : NavItem, is_zh : Bool) -> String {
  if is_zh {
    self.subtitle_zh
  } else {
    self.subtitle_en
  }
}

///|
/// Localized display title for a `NavGroup`.
pub fn NavGroup::title(self : NavGroup, is_zh : Bool) -> String {
  if is_zh {
    self.title_zh
  } else {
    self.title_en
  }
}

///|
/// Official documentation catalog (12 pages across 4 groups).
pub fn doc_nav_groups() -> Array[NavGroup] {
  [
    {
      id: "intro",
      title_zh: "介绍",
      title_en: "Introduction",
      items: [
        {
          slug: "introduction",
          title_zh: "Kaguya 简介",
          title_en: "Kaguya",
          subtitle_zh: "架构定位、六大不变式与双轨 Dev/Release 模型",
          subtitle_en: "Architecture invariants, Dev V8 HMR and pure Native AOT Release",
          route: StudioRoute::Doc("introduction"),
          badge: "",
          keywords: "intro overview architecture hmr aot native moonbit gui",
        },
        {
          slug: "getting-started",
          title_zh: "快速上手",
          title_en: "Getting Started",
          subtitle_zh: "安装依赖、编写首个组件并运行 Headless 测试",
          subtitle_en: "Setup workspace, write your first component, and run HeadlessApp tests",
          route: StudioRoute::Doc("getting-started"),
          badge: "",
          keywords: "start install quickstart setup moon build test headless",
        },
      ],
    },
    {
      id: "core",
      title_zh: "核心机制",
      title_en: "Core Concepts",
      items: [
        {
          slug: "reactivity",
          title_zh: "响应式系统",
          title_en: "Reactivity",
          subtitle_zh: "Run-once 组件、Signal / Memo / Effect 与 HMR 状态槽位",
          subtitle_en: "Run-once components, Signal / Memo / Effect, and HMR state slots",
          route: StudioRoute::Doc("reactivity"),
          badge: "",
          keywords: "signal memo effect use_state reactive untracked selector for_each",
        },
        {
          slug: "router",
          title_zh: "路由与多标签",
          title_en: "Router & Workspace",
          subtitle_zh: "类型安全 ADT 路由、Deep Link 编解码与 TabWorkspace",
          subtitle_en: "Typed ADT router, URL codecs, guards, and keep-alive TabWorkspace",
          route: StudioRoute::Doc("router"),
          badge: "",
          keywords: "router route codec url deep link tab workspace navigation guard",
        },
        {
          slug: "store",
          title_zh: "全局 Store 与持久化",
          title_en: "Global Store & Persist",
          subtitle_zh: "独立作用域全局状态、插件管线与时间旅行撤销重做",
          subtitle_en: "Detached global stores, plugin pipeline, snapshot hydration, and time-travel",
          route: StudioRoute::Doc("store"),
          badge: "",
          keywords: "store pinia state persist time travel undo redo snapshot hydrate",
        },
        {
          slug: "layout-style",
          title_zh: "布局与样式系统",
          title_en: "Layout & Style",
          subtitle_zh: "Flexbox + 2D Grid 布局、Style::of 与动态样式绑定",
          subtitle_en: "Flexbox and 2D Grid engine, Style::of composition, and dynamic style bindings",
          route: StudioRoute::Doc("layout-style"),
          badge: "",
          keywords: "layout flex grid style padding margin gap bg_dyn responsive",
        },
      ],
    },
    {
      id: "visual",
      title_zh: "动效与图形",
      title_en: "Motion & Graphics",
      items: [
        {
          slug: "animation",
          title_zh: "120Hz 渲染线程动画",
          title_en: "120Hz Animations",
          subtitle_zh: "弹簧物理轨道、进出场过渡、共享元素与布局动画",
          subtitle_en: "Render-thread spring tracks, enter/exit transitions, and shared elements",
          route: StudioRoute::Doc("animation"),
          badge: "120Hz",
          keywords: "animation spring tween transition enter exit shared_id motion",
        },
        {
          slug: "shader-gpu",
          title_zh: "Shader DSL 与 GPU",
          title_en: "Shader DSL & GPU",
          subtitle_zh: "MoonBit 强类型着色器 DSL、StreamingSurface 与外部纹理",
          subtitle_en: "Typed MoonBit Shader DSL, StreamingSurface, and external GPU viewports",
          route: StudioRoute::Doc("shader-gpu"),
          badge: "GPU",
          keywords: "shader wgsl glsl gpu canvas streaming surface texture uniform",
        },
        {
          slug: "theme-fx",
          title_zh: "主题 Token 与毛玻璃",
          title_en: "Themes & Glass FX",
          subtitle_zh: "O(delta) 零重建主题切换、FrostGlass / JellyGlass 与画质分级",
          subtitle_en: "O(delta) zero-rebuild theme tokens, FrostGlass / JellyGlass, and quality tiers",
          route: StudioRoute::Doc("theme-fx"),
          badge: "",
          keywords: "theme token dark light glass blur frost jelly glow effect quality",
        },
        {
          slug: "vector-media",
          title_zh: "SVG / Lottie / 媒体",
          title_en: "SVG, Lottie & Media",
          subtitle_zh: "纯 MoonBit 矢量图形、Lottie 动效播放与图像管线",
          subtitle_en: "Pure MoonBit SVG rendering, Lottie playback, and image pipelines",
          route: StudioRoute::Doc("vector-media"),
          badge: "",
          keywords: "svg lottie vector image media icon canvas rgba",
        },
      ],
    },
    {
      id: "ecosystem",
      title_zh: "生态与 AI-Native",
      title_en: "Ecosystem & AI-Native",
      items: [
        {
          slug: "i18n-net-query",
          title_zh: "国际化 / 网络 / Query",
          title_en: "i18n, Net & Query",
          subtitle_zh: "零卸载细粒度 i18n、HTTP 异步请求与缓存失效 Query",
          subtitle_en: "Zero-remount reactive i18n, async HTTP client, and SWR data query",
          route: StudioRoute::Doc("i18n-net-query"),
          badge: "",
          keywords: "i18n locale translation net http query cache async resource boundary",
        },
        {
          slug: "platform-mcp",
          title_zh: "桌面壳层与 MCP 协议",
          title_en: "Platform Shell & MCP",
          subtitle_zh: "系统托盘、文件对话框、Tier-1 业务工具与 Agent 审计撤销",
          subtitle_en: "System tray, native dialogs, Tier-1 MCP tools, resources, and agent undo",
          route: StudioRoute::Doc("platform-mcp"),
          badge: "MCP",
          keywords: "mcp agent ai tool resource prompt undo shell tray dialog clipboard",
        },
      ],
    },
  ]
}

///|
/// Interactive component showcase catalog (51 single-component pages across 5 groups).
pub fn component_nav_groups() -> Array[NavGroup] {
  [
    {
      id: "general",
      title_zh: "通用组件",
      title_en: "General",
      items: [
        {
          slug: "button",
          title_zh: "按钮 Button",
          title_en: "Button",
          subtitle_zh: "主按钮、次按钮、幽灵、危险态与禁用交互",
          subtitle_en: "Primary, secondary, ghost, danger, and disabled button variants",
          route: StudioRoute::Component("button"),
          badge: "",
          keywords: "button click primary secondary ghost danger action",
        },
        {
          slug: "icon",
          title_zh: "图标 Icon",
          title_en: "Icon",
          subtitle_zh: "支持自动请求 Iconify 接口加载缓存 SVG 图标，以及项目本地静态 SVG 文件渲染",
          subtitle_en: "Iconify SVG icons via auto HTTP fetch + cache and static local SVG files",
          route: StudioRoute::Component("icon"),
          badge: "SVG",
          keywords: "icon iconify svg vector lucide mdi local asset fetch cache",
        },
        {
          slug: "badge",
          title_zh: "徽标 Badge",
          title_en: "Badge",
          subtitle_zh: "语义状态徽章、数字计数、圆点指示与自定义标签",
          subtitle_en: "Semantic status badges, numeric counters, dot indicators, and labels",
          route: StudioRoute::Component("badge"),
          badge: "",
          keywords: "badge tag pill status label count dot indicator",
        },
        {
          slug: "avatar",
          title_zh: "头像 Avatar",
          title_en: "Avatar",
          subtitle_zh: "圆形与圆角头像、首字母占位、尺寸梯度与在线状态指示",
          subtitle_en: "Circular and rounded avatars, initials fallback, sizes, and presence",
          route: StudioRoute::Component("avatar"),
          badge: "",
          keywords: "avatar user profile photo initials online presence",
        },
        {
          slug: "card",
          title_zh: "卡片 Card",
          title_en: "Card",
          subtitle_zh: "分层表面容器、悬浮阴影卡片、标题栏与操作区组合",
          subtitle_en: "Elevated surface containers, bordered cards, headers, and action footers",
          route: StudioRoute::Component("card"),
          badge: "",
          keywords: "card container panel surface elevated border box",
        },
        {
          slug: "collapse",
          title_zh: "折叠面板 Collapse",
          title_en: "Collapse",
          subtitle_zh: "可展开与收起的内容区域，支持单开与多开平滑过渡",
          subtitle_en: "Expandable content panels supporting single and multiple open sections",
          route: StudioRoute::Component("collapse"),
          badge: "",
          keywords: "collapse expand panel disclosure accordion toggle",
        },
        {
          slug: "kbd",
          title_zh: "快捷键 Kbd",
          title_en: "Kbd",
          subtitle_zh: "键盘快捷键帽提示，支持组合键与快捷键指南排版",
          subtitle_en: "Keyboard shortcut keycaps for single keys and multi-key combos",
          route: StudioRoute::Component("kbd"),
          badge: "",
          keywords: "kbd keyboard shortcut keycap hotkey combo",
        },
        {
          slug: "divider",
          title_zh: "分割线 Divider",
          title_en: "Divider",
          subtitle_zh: "水平与垂直内容分割线，支持内嵌标题与多种视觉分隔样式",
          subtitle_en: "Horizontal and vertical content dividers with optional labels",
          route: StudioRoute::Component("divider"),
          badge: "",
          keywords: "divider separator hr line horizontal vertical split",
        },
      ],
    },
    {
      id: "inputs",
      title_zh: "数据录入",
      title_en: "Data Input",
      items: [
        {
          slug: "input",
          title_zh: "文本输入 Input",
          title_en: "Input",
          subtitle_zh: "单行文本输入、密码掩码、前后缀与键盘 Tab 焦点流",
          subtitle_en: "Single-line text input, password mask, adornments, and Tab focus cycling",
          route: StudioRoute::Component("input"),
          badge: "",
          keywords: "input text field password placeholder clearable focus tab edit",
        },
        {
          slug: "textarea",
          title_zh: "文本域 Textarea",
          title_en: "Textarea",
          subtitle_zh: "多行文本编辑、自适应高度伸缩、字数统计与长度限制",
          subtitle_en: "Multiline text editor with autosize growth, character count, and length limit",
          route: StudioRoute::Component("textarea"),
          badge: "",
          keywords: "textarea multiline autosize count text area edit",
        },
        {
          slug: "input-number",
          title_zh: "数字输入 InputNumber",
          title_en: "InputNumber",
          subtitle_zh: "带步进增减按钮、边界裁剪与精度控制的数字输入框",
          subtitle_en: "Numeric input with stepper buttons, min/max clamping, and step precision",
          route: StudioRoute::Component("input-number"),
          badge: "",
          keywords: "input-number number stepper counter numeric min max step",
        },
        {
          slug: "checkbox",
          title_zh: "复选框 Checkbox",
          title_en: "Checkbox",
          subtitle_zh: "独立勾选、半选态 indeterminate 与多选复选框组",
          subtitle_en: "Standalone checkboxes, indeterminate tri-state, and checkbox groups",
          route: StudioRoute::Component("checkbox"),
          badge: "",
          keywords: "checkbox check indeterminate group multi selection",
        },
        {
          slug: "switch",
          title_zh: "开关 Switch",
          title_en: "Switch",
          subtitle_zh: "即时切换二元状态的滑动开关，支持弹簧动效与禁用态",
          subtitle_en: "Immediate binary toggle switch with spring thumb motion and disabled state",
          route: StudioRoute::Component("switch"),
          badge: "",
          keywords: "switch toggle boolean on off binary",
        },
        {
          slug: "radio",
          title_zh: "单选框 Radio",
          title_en: "Radio",
          subtitle_zh: "互斥选项单选组与分段按钮式单选切换控件",
          subtitle_en: "Mutually exclusive radio groups and segmented selection controls",
          route: StudioRoute::Component("radio"),
          badge: "",
          keywords: "radio radiogroup segmented choice option single",
        },
        {
          slug: "slider",
          title_zh: "滑块 Slider",
          title_en: "Slider",
          subtitle_zh: "连续与步进数值滑动调节，支持实时数值与区间反馈",
          subtitle_en: "Continuous and stepped range slider with live value feedback",
          route: StudioRoute::Component("slider"),
          badge: "",
          keywords: "slider range track thumb step value volume",
        },
        {
          slug: "select",
          title_zh: "选择器 Select",
          title_en: "Select",
          subtitle_zh: "下拉单选选择器与支持搜索过滤的 Combobox 组合框",
          subtitle_en: "Dropdown single-select menu and searchable filterable Combobox",
          route: StudioRoute::Component("select"),
          badge: "",
          keywords: "select dropdown combobox option search filter picker",
        },
        {
          slug: "multi-select",
          title_zh: "多选标签 MultiSelect",
          title_en: "MultiSelect",
          subtitle_zh: "多选下拉与可移除已选标签，支持过滤搜索与选择上限",
          subtitle_en: "Multi-value tag selector with removable chips, search filter, and selection limit",
          route: StudioRoute::Component("multi-select"),
          badge: "",
          keywords: "multi-select multi_select tags chips multiple select filter",
        },
        {
          slug: "cascader",
          title_zh: "级联选择 Cascader",
          title_en: "Cascader",
          subtitle_zh: "多级联动层级选择器，适用于地区与树形分类路径选择",
          subtitle_en: "Multi-level hierarchical option picker for nested categories and regions",
          route: StudioRoute::Component("cascader"),
          badge: "",
          keywords: "cascader hierarchy nested tree path level select",
        },
        {
          slug: "tree-select",
          title_zh: "树型选择 TreeSelect",
          title_en: "TreeSelect",
          subtitle_zh: "结合下拉选择器与树形结构的多级节点选择，支持多选、勾选、搜索与异步加载",
          subtitle_en: "Dropdown tree selector with multiple tags, cascade checkboxes, filtering, and async lazy loading",
          route: StudioRoute::Component("tree-select"),
          badge: "",
          keywords: "tree-select tree_select hierarchy dropdown checkable filterable async file picker",
        },
        {
          slug: "date-picker",
          title_zh: "日期选择 DatePicker",
          title_en: "DatePicker",
          subtitle_zh: "日历面板日期与时间选择，支持快捷预设与范围约束",
          subtitle_en: "Calendar panel date and time selection with presets and range bounds",
          route: StudioRoute::Component("date-picker"),
          badge: "",
          keywords: "date-picker date calendar time schedule day month year",
        },
        {
          slug: "color-picker",
          title_zh: "颜色选择器 ColorPicker",
          title_en: "ColorPicker",
          subtitle_zh: "HSV 色相饱和度面板、Alpha 透明度滑块与 Hex 色值输入",
          subtitle_en: "HSV color panel, Alpha opacity slider, swatches, and Hex input",
          route: StudioRoute::Component("color-picker"),
          badge: "",
          keywords: "color-picker hex_color_picker color hsv rgb alpha swatch palette",
        },
        {
          slug: "rate",
          title_zh: "评分 Rate",
          title_en: "Rate",
          subtitle_zh: "交互式星级评分组件，支持半星、只读展示与自定义上限",
          subtitle_en: "Interactive star rating control with half-stars, read-only display, and tooltips",
          route: StudioRoute::Component("rate"),
          badge: "",
          keywords: "rate rating star score review feedback half",
        },
        {
          slug: "upload",
          title_zh: "上传 Upload",
          title_en: "Upload",
          subtitle_zh: "拖拽区域与原生文件选择对话框集成，支持文件队列与状态管理",
          subtitle_en: "Drag-and-drop and native file dialog upload queue with status feedback",
          route: StudioRoute::Component("upload"),
          badge: "FS",
          keywords: "upload dropzone upload_dropzone file fs dialog drag drop queue",
        },
        {
          slug: "input-otp",
          title_zh: "验证码输入 InputOtp",
          title_en: "InputOtp",
          subtitle_zh: "分段式一次性验证码与 PIN 输入框，支持自动前进与粘贴填充",
          subtitle_en: "Segmented one-time passcode and PIN input with auto-advance and paste",
          route: StudioRoute::Component("input-otp"),
          badge: "",
          keywords: "input-otp otp pin verification code passcode digits",
        },
        {
          slug: "form",
          title_zh: "表单校验 Form",
          title_en: "Form",
          subtitle_zh: "响应式字段校验、实时错误提示与表单提交流程",
          subtitle_en: "Reactive form state, field validation rules, and submit workflow",
          route: StudioRoute::Component("form"),
          badge: "",
          keywords: "form validation submit field error required rules",
        },
      ],
    },
    {
      id: "data",
      title_zh: "数据展示",
      title_en: "Data Display",
      items: [
        {
          slug: "stat-card",
          title_zh: "指标卡 Statistic",
          title_en: "Statistic",
          subtitle_zh: "核心 KPI 数值指标卡、趋势涨跌徽标与单位排版",
          subtitle_en: "KPI metric cards with trend badges, prefixes, suffixes, and formatting",
          route: StudioRoute::Component("stat-card"),
          badge: "",
          keywords: "stat-card stat statistic kpi metric number dashboard trend",
        },
        {
          slug: "descriptions",
          title_zh: "描述列表 Descriptions",
          title_en: "Descriptions",
          subtitle_zh: "成组展示只读键值对详情信息，支持边框与多列网格排版",
          subtitle_en: "Structured key-value metadata lists with bordered and multi-column grids",
          route: StudioRoute::Component("descriptions"),
          badge: "",
          keywords: "descriptions detail metadata key value list info table",
        },
        {
          slug: "image-preview",
          title_zh: "图片预览 ImagePreview",
          title_en: "ImagePreview",
          subtitle_zh: "缩略图展示与点击全屏灯箱预览、缩放及关闭交互",
          subtitle_en: "Thumbnail display with click-to-open lightbox preview and zoom controls",
          route: StudioRoute::Component("image-preview"),
          badge: "",
          keywords: "image-preview image_preview lightbox photo gallery zoom preview",
        },
        {
          slug: "watermark",
          title_zh: "水印 Watermark",
          title_en: "Watermark",
          subtitle_zh: "防篡改平铺文字水印层，支持旋转角度、透明度与事件穿透",
          subtitle_en: "Tiled overlay text watermark with angle, opacity, and pointer passthrough",
          route: StudioRoute::Component("watermark"),
          badge: "",
          keywords: "watermark overlay stamp security copyright passthrough",
        },
        {
          slug: "timeline",
          title_zh: "时间线 Timeline",
          title_en: "Timeline",
          subtitle_zh: "垂直时间流节点列表，支持语义状态点与错峰入场动效",
          subtitle_en: "Vertical chronological event timeline with status nodes and staggered enter",
          route: StudioRoute::Component("timeline"),
          badge: "",
          keywords: "timeline history log activity schedule events",
        },
        {
          slug: "tree",
          title_zh: "树形控件 Tree",
          title_en: "Tree",
          subtitle_zh: "可搜索过滤、展开折叠与三态级联勾选的层级树形目录",
          subtitle_en: "Filterable hierarchical tree with expand/collapse and tri-state checkboxes",
          route: StudioRoute::Component("tree"),
          badge: "",
          keywords: "tree hierarchy folder filter_query checkable indeterminate expand",
        },
        {
          slug: "virtual-list",
          title_zh: "虚拟列表 VirtualList",
          title_en: "VirtualList",
          subtitle_zh: "万级数据恒定视口虚拟滚动窗口与平滑滚动定位",
          subtitle_en: "10k+ row virtualized scrolling list with constant viewport cost",
          route: StudioRoute::Component("virtual-list"),
          badge: "10k+",
          keywords: "virtual-list virtual list scroll windowing large dataset performance 10k",
        },
        {
          slug: "virtual-table",
          title_zh: "虚拟数据表 VirtualTable",
          title_en: "VirtualTable",
          subtitle_zh: "高性能虚拟数据表，支持多选、排序、可调列宽与行展开详情",
          subtitle_en: "High-performance virtual data table with selection, sorting, resizable columns, and expandable rows",
          route: StudioRoute::Component("virtual-table"),
          badge: "10k+",
          keywords: "virtual-table virtual table grid data sort selectable resize expand 10k",
        },
        {
          slug: "markdown",
          title_zh: "Markdown 渲染",
          title_en: "Markdown",
          subtitle_zh: "纯 MoonBit Markdown 实时解析、标题列表排版与代码块渲染",
          subtitle_en: "Pure MoonBit Markdown renderer with themed headings, lists, and code blocks",
          route: StudioRoute::Component("markdown"),
          badge: "",
          keywords: "markdown md richtext document preview syntax heading code",
        },
        {
          slug: "code-editor",
          title_zh: "代码编辑器 CodeEditor",
          title_en: "CodeEditor",
          subtitle_zh: "等宽多行代码编辑、行号显示与内置撤销/重做历史栈",
          subtitle_en: "Monospace multiline code editor with line numbers and undo/redo history",
          route: StudioRoute::Component("code-editor"),
          badge: "",
          keywords: "code-editor editor code monospace syntax undo redo textedit",
        },
        {
          slug: "progress",
          title_zh: "进度条 Progress",
          title_en: "Progress",
          subtitle_zh: "线性进度条、语义状态配色与加载指示器 Spinner",
          subtitle_en: "Linear progress bars, semantic status colors, and loading spinners",
          route: StudioRoute::Component("progress"),
          badge: "",
          keywords: "progress bar spinner loading percent status indicator",
        },
        {
          slug: "skeleton",
          title_zh: "骨架屏 Skeleton",
          title_en: "Skeleton",
          subtitle_zh: "异步加载占位骨架图形，平滑过渡减少布局跳动",
          subtitle_en: "Placeholder loading skeletons to reduce layout shift during async fetch",
          route: StudioRoute::Component("skeleton"),
          badge: "",
          keywords: "skeleton placeholder shimmer loading layout",
        },
        {
          slug: "empty",
          title_zh: "空状态 Empty",
          title_en: "Empty",
          subtitle_zh: "无数据、搜索无结果等空态引导说明与快捷操作入口",
          subtitle_en: "Empty state placeholders with guidance copy and call-to-action buttons",
          route: StudioRoute::Component("empty"),
          badge: "",
          keywords: "empty nodata blank placeholder state",
        },
        {
          slug: "result",
          title_zh: "结果页 Result",
          title_en: "Result",
          subtitle_zh: "成功、警告、错误与信息反馈结果页模板与操作按钮区",
          subtitle_en: "Success, warning, error, and info outcome views with follow-up actions",
          route: StudioRoute::Component("result"),
          badge: "",
          keywords: "result status success error warning info feedback page",
        },
      ],
    },
    {
      id: "navigation",
      title_zh: "导航与壳层",
      title_en: "Navigation & Shell",
      items: [
        {
          slug: "tabs",
          title_zh: "标签页 Tabs",
          title_en: "Tabs",
          subtitle_zh: "响应式水平标签切换与受控面板激活状态",
          subtitle_en: "Reactive horizontal tab navigation with active indicators and panels",
          route: StudioRoute::Component("tabs"),
          badge: "",
          keywords: "tabs tabbar panel switch navigation view",
        },
        {
          slug: "breadcrumb",
          title_zh: "面包屑 Breadcrumb",
          title_en: "Breadcrumb",
          subtitle_zh: "显示当前页面层级路径，支持下拉菜单与自定义每项分隔符",
          subtitle_en: "Hierarchical path trail with dropdown menus and global/per-item custom separators",
          route: StudioRoute::Component("breadcrumb"),
          badge: "",
          keywords: "breadcrumb path trail hierarchy navigation separator dropdown",
        },
        {
          slug: "pagination",
          title_zh: "分页 Pagination",
          title_en: "Pagination",
          subtitle_zh: "长数据分页导航，支持简单模式、快速跳转、每页条数与自定义插槽",
          subtitle_en: "Page navigator with simple mode, quick jumper, size picker, display order, and custom slots",
          route: StudioRoute::Component("pagination"),
          badge: "",
          keywords: "pagination page pager quick jumper size picker item count simple",
        },
        {
          slug: "steps",
          title_zh: "步骤条 Steps",
          title_en: "Steps",
          subtitle_zh: "多阶段向导与任务流程步骤进度指示器",
          subtitle_en: "Multi-stage workflow wizard and progress step indicators",
          route: StudioRoute::Component("steps"),
          badge: "",
          keywords: "steps wizard workflow stepper progress stage",
        },
        {
          slug: "app-shell",
          title_zh: "应用壳层 App Shell",
          title_en: "App Shell",
          subtitle_zh: "侧边栏、可拖拽分栏 SplitPane、工具栏与底部状态栏",
          subtitle_en: "Sidebar, draggable SplitPane, Toolbar, and StatusBar desktop shell",
          route: StudioRoute::Component("app-shell"),
          badge: "",
          keywords: "app-shell sidebar splitpane toolbar statusbar layout desktop shell",
        },
        {
          slug: "command-palette",
          title_zh: "命令面板 Palette",
          title_en: "Command Palette",
          subtitle_zh: "Ctrl+K 键盘优先全局搜索与分组快捷动作启动器",
          subtitle_en: "Keyboard-first Ctrl+K launcher with grouped instant actions",
          route: StudioRoute::Component("command-palette"),
          badge: "Ctrl+K",
          keywords: "command-palette command palette spotlight search launcher shortcut ctrl+k",
        },
      ],
    },
    {
      id: "feedback",
      title_zh: "反馈与浮层",
      title_en: "Feedback & Overlays",
      items: [
        {
          slug: "modal",
          title_zh: "模态框 Modal",
          title_en: "Modal",
          subtitle_zh: "中心/光标弹簧模态弹窗、确认对话框 AlertDialog 与遮罩交互",
          subtitle_en: "Spring modals, AlertDialog confirmations, and interactive backdrops",
          route: StudioRoute::Component("modal"),
          badge: "",
          keywords: "modal dialog alert_dialog popup overlay backdrop confirm",
        },
        {
          slug: "drawer",
          title_zh: "抽屉 Drawer",
          title_en: "Drawer",
          subtitle_zh: "从边缘滑出的侧边抽屉面板，适用于表单与详情编辑",
          subtitle_en: "Slide-over edge drawer sheets for forms and detail panels",
          route: StudioRoute::Component("drawer"),
          badge: "",
          keywords: "drawer sheet slideout panel overlay sidebar",
        },
        {
          slug: "toast",
          title_zh: "通知与消息 Toast",
          title_en: "Toast",
          subtitle_zh: "全局 ToastStore 队列通知、自动消失计时与多语义变体",
          subtitle_en: "Global ToastStore notification queue with auto-dismiss and semantic variants",
          route: StudioRoute::Component("toast"),
          badge: "",
          keywords: "toast notification message snackbar store queue",
        },
        {
          slug: "loading-bar",
          title_zh: "加载条 LoadingBar",
          title_en: "LoadingBar",
          subtitle_zh: "Naive UI 风格顶部 120Hz 加载进度条，支持全局与局部容器 start / finish / error",
          subtitle_en: "Naive UI-style 120Hz top loading bar with global and scoped start / finish / error",
          route: StudioRoute::Component("loading-bar"),
          badge: "120Hz",
          keywords: "loading-bar loading_bar loading bar progress n-loading-progress top bar start finish error router guard",
        },
        {
          slug: "alert",
          title_zh: "警告信息 Alert",
          title_en: "Alert",
          subtitle_zh: "页面内联语义提示横幅，支持信息、成功、警告与错误态",
          subtitle_en: "Inline semantic alert banners for info, success, warning, and error notices",
          route: StudioRoute::Component("alert"),
          badge: "",
          keywords: "alert banner notice info warning error callout",
        },
        {
          slug: "popconfirm",
          title_zh: "气泡确认框 Popconfirm",
          title_en: "Popconfirm",
          subtitle_zh: "锚定触发元素的轻量级二次确认气泡，避免打断当前上下文",
          subtitle_en: "Lightweight anchored confirmation popover for destructive inline actions",
          route: StudioRoute::Component("popconfirm"),
          badge: "",
          keywords: "popconfirm confirm popover delete prompt inline",
        },
        {
          slug: "tooltip",
          title_zh: "弹出信息 Tooltip",
          title_en: "Tooltip",
          subtitle_zh: "悬停与焦点触发的轻量文字气泡提示，支持方位展示",
          subtitle_en: "Hover and focus text tooltips with directional placement",
          route: StudioRoute::Component("tooltip"),
          badge: "",
          keywords: "tooltip hover hint popover info tip",
        },
        {
          slug: "menu",
          title_zh: "菜单 Menu",
          title_en: "Menu",
          subtitle_zh: "顶部菜单栏 Menubar、下拉菜单 DropdownMenu 与右键上下文菜单",
          subtitle_en: "Menubar, DropdownMenu, and right-click ContextMenu overlays",
          route: StudioRoute::Component("menu"),
          badge: "",
          keywords: "menu menubar dropdown contextmenu action list",
        },
      ],
    },
  ]
}

///|
/// Interactive full-stack labs catalog (2 labs).
pub fn lab_nav_groups() -> Array[NavGroup] {
  [
    {
      id: "labs",
      title_zh: "实战实验室",
      title_en: "Interactive Labs",
      items: [
        {
          slug: "mcp-todo",
          title_zh: "MCP Todo 演练场",
          title_en: "MCP Agent Todo Lab",
          subtitle_zh: "内建 MCP Server、可撤销 Agent 动作日志与破坏性操作二次确认",
          subtitle_en: "Live Tier-1 MCP Server, undoable agent journal, and confirmation guard",
          route: StudioRoute::Lab("mcp-todo"),
          badge: "MCP",
          keywords: "mcp agent todo ai jsonrpc undo confirm tool resource prompt lab",
        },
        {
          slug: "creative-gpu",
          title_zh: "创意 GPU / Shader",
          title_en: "Creative GPU & Audio Lab",
          subtitle_zh: "实时着色器视觉、毛玻璃材质参数调节与 120Hz 动效实验",
          subtitle_en: "Realtime shader visuals, glass material tuning, and 120Hz motion lab",
          route: StudioRoute::Lab("creative-gpu"),
          badge: "GPU",
          keywords: "gpu shader audio player visualizer creative glass blur 120hz lab",
        },
      ],
    },
  ]
}

///|
/// Flatten every catalog entry (Docs + Components + Labs) into a single array.
pub fn all_nav_items() -> Array[NavItem] {
  let out : Array[NavItem] = []
  for g in doc_nav_groups() {
    for item in g.items {
      out.push(item)
    }
  }
  for g in component_nav_groups() {
    for item in g.items {
      out.push(item)
    }
  }
  for g in lab_nav_groups() {
    for item in g.items {
      out.push(item)
    }
  }
  out
}

///|
/// Locate the catalog `NavItem` matching `route`, if any.
pub fn find_nav_item(route : StudioRoute) -> NavItem? {
  for item in all_nav_items() {
    if item.route == route {
      return Some(item)
    }
  }
  None
}

///|
fn ascii_lower(s : String) -> String {
  let buf = StringBuilder()
  for c in s.to_array() {
    if c >= 'A' && c <= 'Z' {
      let code = c.to_int() + 32
      buf.write_char(Int32::unsafe_to_char(code))
    } else {
      buf.write_char(c)
    }
  }
  buf.to_string()
}

///|
/// Case-insensitive substring search across slugs, bilingual titles, subtitles, and keywords.
pub fn search_nav_items(query : String) -> Array[NavItem] {
  let needle = ascii_lower(query.trim().to_owned())
  let all = all_nav_items()
  if needle.is_empty() {
    return all
  }
  let out : Array[NavItem] = []
  for item in all {
    let hay_slug = ascii_lower(item.slug)
    let hay_zh = ascii_lower(item.title_zh)
    let hay_en = ascii_lower(item.title_en)
    let hay_sub_zh = ascii_lower(item.subtitle_zh)
    let hay_sub_en = ascii_lower(item.subtitle_en)
    let hay_kw = ascii_lower(item.keywords)
    if hay_slug.contains(needle) ||
      hay_zh.contains(needle) ||
      hay_en.contains(needle) ||
      hay_sub_zh.contains(needle) ||
      hay_sub_en.contains(needle) ||
      hay_kw.contains(needle) {
      out.push(item)
    }
  }
  out
}
