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
/// Interactive component showcase catalog (20 pages across 5 groups).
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
          subtitle_zh: "支持自动请求 Iconify 接口加载缓存 SVG 图标，以及项目本地静态 SVG 文件渲染。",
          subtitle_en: "Iconify SVG icons via auto HTTP fetch + cache and static local SVG files.",
          route: StudioRoute::Component("icon"),
          badge: "SVG",
          keywords: "icon iconify svg vector lucide mdi local asset fetch cache",
        },
        {
          slug: "badge-avatar",
          title_zh: "徽标与头像 Avatar",
          title_en: "Badge & Avatar",
          subtitle_zh: "语义状态徽章、圆角/圆形头像与在线状态指示点",
          subtitle_en: "Semantic status badges, avatars, and presence indicators",
          route: StudioRoute::Component("badge-avatar"),
          badge: "",
          keywords: "badge tag avatar status online pill label",
        },
        {
          slug: "card-accordion",
          title_zh: "卡片与手风琴 Card",
          title_en: "Card & Accordion",
          subtitle_zh: "分层表面容器、悬浮阴影卡片与平滑折叠面板",
          subtitle_en: "Elevated surface cards and smooth collapsible accordion sections",
          route: StudioRoute::Component("card-accordion"),
          badge: "",
          keywords: "card container panel accordion collapse expand disclosure",
        },
        {
          slug: "kbd-divider",
          title_zh: "快捷键与分割线 Kbd",
          title_en: "Kbd & Divider",
          subtitle_zh: "组合键提示徽章与水平/垂直视觉分割线",
          subtitle_en: "Keyboard shortcut keycaps and horizontal/vertical dividers",
          route: StudioRoute::Component("kbd-divider"),
          badge: "",
          keywords: "kbd keyboard shortcut keycap divider separator hr",
        },
      ],
    },
    {
      id: "inputs",
      title_zh: "数据录入",
      title_en: "Data Input",
      items: [
        {
          slug: "text-inputs",
          title_zh: "文本输入 Input",
          title_en: "Text Inputs",
          subtitle_zh: "单行输入、密码框、自适应 textarea、Tab 焦点流与数字步进",
          subtitle_en: "TextInput, password mask, autosize textarea, Tab focus cycling, and NumberInput",
          route: StudioRoute::Component("text-inputs"),
          badge: "",
          keywords: "input text textarea autosize count focus tab keyboard password number edit",
        },
        {
          slug: "selection-controls",
          title_zh: "选择控件 Select",
          title_en: "Selection Controls",
          subtitle_zh: "复选框、开关、单选组、滑块、多选标签 multi_select 与级联 cascader",
          subtitle_en: "Checkbox, Switch, RadioGroup, Slider, Select, Combobox, MultiSelect, and Cascader",
          route: StudioRoute::Component("selection-controls"),
          badge: "",
          keywords: "checkbox switch toggle radio segmented select combobox multi_select cascader slider range",
        },
        {
          slug: "pickers-dropzone",
          title_zh: "选择器与上传 Pickers",
          title_en: "Pickers, Rate & Upload",
          subtitle_zh: "日期时间、HSV+Alpha 颜色选择器、星级评分 Rate 与上传队列",
          subtitle_en: "DatePicker, HSV+Alpha HexColorPicker, Rate, UploadDropzone, and InputOtp",
          route: StudioRoute::Component("pickers-dropzone"),
          badge: "",
          keywords: "color hex_color_picker hsv alpha rate star date calendar file dropzone upload_dropzone otp pin tag drag",
        },
        {
          slug: "form-validation",
          title_zh: "表单校验 Form",
          title_en: "Form Validation",
          subtitle_zh: "响应式字段校验、实时错误提示与提交状态流",
          subtitle_en: "Reactive form state, field validation rules, and submit workflow",
          route: StudioRoute::Component("form-validation"),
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
          slug: "stat-descriptions",
          title_zh: "指标、折叠与媒体 Display",
          title_en: "Stat, Collapse & Media",
          subtitle_zh: "KPI 指标卡、描述列表、折叠面板、图片灯箱预览与平铺水印",
          subtitle_en: "StatCard, Descriptions, Collapse, ImagePreview lightbox, and Watermark",
          route: StudioRoute::Component("stat-descriptions"),
          badge: "",
          keywords: "stat kpi metric card descriptions collapse accordion image_preview lightbox watermark",
        },
        {
          slug: "timeline-tree",
          title_zh: "时间轴与树 Timeline",
          title_en: "Timeline & Tree",
          subtitle_zh: "错峰入场时间轴与可搜索、三态级联勾选树形目录",
          subtitle_en: "Staggered timeline and filterable, tri-state checkable tree view",
          route: StudioRoute::Component("timeline-tree"),
          badge: "",
          keywords: "timeline history log tree filter_query checkable indeterminate expand hierarchy folder",
        },
        {
          slug: "virtual-list-table",
          title_zh: "虚拟列表与表 Virtual",
          title_en: "VirtualList & VirtualTable",
          subtitle_zh: "万级虚拟滚动窗口与多选、可调列宽、可展开行虚拟数据表",
          subtitle_en: "10k VirtualList and selectable, resizable, expandable VirtualTable",
          route: StudioRoute::Component("virtual-list-table"),
          badge: "10k+",
          keywords: "virtual list table selectable resize expand scroll pagination large dataset performance",
        },
        {
          slug: "markdown-editor",
          title_zh: "代码与文档 Markdown",
          title_en: "Markdown & Editor",
          subtitle_zh: "富文本/Markdown 实时预览与多行编辑撤销栈",
          subtitle_en: "Live Markdown preview and multiline editor with undo/redo history",
          route: StudioRoute::Component("markdown-editor"),
          badge: "",
          keywords: "markdown editor preview code syntax document textedit",
        },
        {
          slug: "feedback-states",
          title_zh: "加载与状态 Loading",
          title_en: "Loading & States",
          subtitle_zh: "进度条、加载指示、骨架屏、空状态与结果页",
          subtitle_en: "ProgressBar, Spinner, Skeleton, EmptyState, and ResultView",
          route: StudioRoute::Component("feedback-states"),
          badge: "",
          keywords: "progress spinner skeleton empty result loading state",
        },
      ],
    },
    {
      id: "navigation",
      title_zh: "导航与壳层",
      title_en: "Navigation & Shell",
      items: [
        {
          slug: "tabs-steps",
          title_zh: "标签与步骤 Tabs",
          title_en: "Tabs & Steps",
          subtitle_zh: "响应式标签切换、面包屑与流程步骤条",
          subtitle_en: "Reactive Tabs, Breadcrumb trails, and multi-step progress",
          route: StudioRoute::Component("tabs-steps"),
          badge: "",
          keywords: "tabs breadcrumb steps wizard progress navigation",
        },
        {
          slug: "app-shell",
          title_zh: "应用壳层 App Shell",
          title_en: "App Shell",
          subtitle_zh: "侧边栏、分栏拖拽 SplitPane、工具栏与状态栏",
          subtitle_en: "Sidebar, draggable SplitPane, Toolbar, and StatusBar",
          route: StudioRoute::Component("app-shell"),
          badge: "",
          keywords: "sidebar splitpane toolbar statusbar layout desktop shell",
        },
        {
          slug: "command-palette",
          title_zh: "命令面板 Palette",
          title_en: "Command Palette",
          subtitle_zh: "Ctrl+K 键盘优先全局搜索与分组快捷动作",
          subtitle_en: "Keyboard-first Ctrl+K launcher with grouped instant actions",
          route: StudioRoute::Component("command-palette"),
          badge: "Ctrl+K",
          keywords: "command palette spotlight search launcher shortcut ctrl+k",
        },
      ],
    },
    {
      id: "feedback",
      title_zh: "反馈与浮层",
      title_en: "Feedback & Overlays",
      items: [
        {
          slug: "modal-drawer",
          title_zh: "弹窗与抽屉 Modal",
          title_en: "Modal & Drawer",
          subtitle_zh: "中心/光标弹簧模态框、确认框与侧边滑出抽屉",
          subtitle_en: "Spring modals, AlertDialog confirmations, and slide-over Drawers",
          route: StudioRoute::Component("modal-drawer"),
          badge: "",
          keywords: "modal dialog alert_dialog drawer sheet overlay backdrop",
        },
        {
          slug: "toast-alert",
          title_zh: "通知与警告 Toast",
          title_en: "Toast & Alert",
          subtitle_zh: "全局 ToastStore 队列通知、内联 Alert 与气泡确认",
          subtitle_en: "Global ToastStore notifications, inline Alerts, and Popconfirm",
          route: StudioRoute::Component("toast-alert"),
          badge: "",
          keywords: "toast notification alert banner popconfirm message",
        },
        {
          slug: "menus-tooltip",
          title_zh: "菜单与提示 Menu",
          title_en: "Menus & Tooltip",
          subtitle_zh: "顶部菜单栏、下拉菜单、右键上下文菜单与悬浮提示",
          subtitle_en: "Menubar, DropdownMenu, ContextMenu, and Tooltip",
          route: StudioRoute::Component("menus-tooltip"),
          badge: "",
          keywords: "menu menubar dropdown context tooltip popover hover",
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
