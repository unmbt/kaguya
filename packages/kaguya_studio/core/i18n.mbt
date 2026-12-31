///|
/// Build the bilingual (`zh-CN` default, `en-US` fallback) message catalog for Kaguya Studio.
pub fn create_studio_i18n() -> @ui_i18n.I18nCatalog {
  let catalog = @ui_i18n.I18nCatalog::new(
    locale="zh-CN",
    fallback_locale="en-US",
  )
  let zh : Map[String, String] = Map([
    // Header & Navigation
    ("nav.home", "首页"),
    ("nav.docs", "文档"),
    ("nav.components", "组件"),
    ("nav.labs", "实验室"),
    ("header.search", "搜索文档、组件与实验室… (Ctrl+K)"),
    ("header.github", "GitHub"),
    ("header.lang_switch", "English"),
    ("theme.system", "跟随系统"),
    ("theme.light", "浅色"),
    ("theme.dark", "深色"),
    ("header.already_home", "已经在首页啦"),
    ("header.theme_editor", "主题定制"),
    // Splash
    (
      "splash.tagline", "MoonBit 原生声明式 GUI 框架 · 120Hz 动画 · AI-Native MCP",
    ),
    ("splash.skip", "跳过开场"),
    // Home
    ("home.title", "Kaguya"),
    ("home.subtitle1", "一个 MoonBit 声明式跨平台原生 GUI 框架"),
    (
      "home.subtitle2", "开发期毫秒级 HMR，发布期零冗余纯原生 AOT 静态链接",
    ),
    (
      "home.subtitle3", "120Hz 渲染线程动效 · 50+ 主题响应组件 · 内建 AI-Native MCP 协议",
    ),
    ("home.change_theme", "切换主题"),
    ("home.get_started", "开始使用"),
    ("home.explore_components", "浏览组件库"),
    ("home.agent_hint", "体验 AI Agent 直接操控本地桌面应用？"),
    ("home.agent_link", "前往 MCP Agent Todo 实验室 →"),
    ("home.highlights_title", "核心架构特性"),
    ("home.footer_copy", "Kaguya Studio · Built 100% in MoonBit"),
    // DemoCard & Docs
    ("demo.copy", "复制代码"),
    ("demo.copied", "已复制"),
    ("demo.show_code", "展开代码"),
    ("demo.hide_code", "收起代码"),
    ("demo.live_preview", "实时预览"),
    ("demo.api_title", "API 属性参考"),
    ("toc.title", "本页目录"),
    ("sidebar.collapse", "收起侧边栏"),
    ("sidebar.expand", "展开侧边栏"),
    // Search & Theme Editor
    (
      "search.placeholder", "输入关键词搜索文档、组件或实验室…",
    ),
    (
      "search.empty", "未找到匹配的页面，试试搜索 button、router 或 mcp",
    ),
    ("theme_editor.title", "主题与视觉编辑器"),
    ("theme_editor.mode", "外观模式"),
    ("theme_editor.preset", "主题强调色"),
    ("theme_editor.radius", "圆角比例"),
    ("theme_editor.quality", "特效画质"),
    ("theme_editor.reset", "恢复默认主题"),
  ])
  let en : Map[String, String] = Map([
    // Header & Navigation
    ("nav.home", "Home"),
    ("nav.docs", "Docs"),
    ("nav.components", "Components"),
    ("nav.labs", "Labs"),
    ("header.search", "Search docs, components & labs... (Ctrl+K)"),
    ("header.github", "GitHub"),
    ("header.lang_switch", "中文"),
    ("theme.system", "System"),
    ("theme.light", "Light"),
    ("theme.dark", "Dark"),
    ("header.already_home", "Already on Home"),
    ("header.theme_editor", "Theme Editor"),
    // Splash
    (
      "splash.tagline", "MoonBit Native Declarative GUI · 120Hz Motion · AI-Native MCP",
    ),
    ("splash.skip", "Skip Intro"),
    // Home
    ("home.title", "Kaguya"),
    (
      "home.subtitle1", "A MoonBit Declarative Cross-Platform Native GUI Framework",
    ),
    (
      "home.subtitle2", "Millisecond Dev HMR + Zero-Bloat Pure Native AOT Static Linking",
    ),
    (
      "home.subtitle3", "120Hz Render-Thread Motion · 50+ Themeable Widgets · Built-in AI-Native MCP",
    ),
    ("home.change_theme", "Switch Theme"),
    ("home.get_started", "Get Started"),
    ("home.explore_components", "Browse Components"),
    (
      "home.agent_hint", "Want to see an AI Agent drive a live native app via MCP?",
    ),
    ("home.agent_link", "Open MCP Agent Todo Lab →"),
    ("home.highlights_title", "Architecture Highlights"),
    ("home.footer_copy", "Kaguya Studio · Built 100% in MoonBit"),
    // DemoCard & Docs
    ("demo.copy", "Copy Code"),
    ("demo.copied", "Copied"),
    ("demo.show_code", "Show Code"),
    ("demo.hide_code", "Hide Code"),
    ("demo.live_preview", "Live Preview"),
    ("demo.api_title", "API Reference"),
    ("toc.title", "On This Page"),
    ("sidebar.collapse", "Collapse Sidebar"),
    ("sidebar.expand", "Expand Sidebar"),
    // Search & Theme Editor
    ("search.placeholder", "Search docs, components, or interactive labs..."),
    ("search.empty", "No matching pages. Try searching button, router, or mcp."),
    ("theme_editor.title", "Theme & Visual Editor"),
    ("theme_editor.mode", "Color Mode"),
    ("theme_editor.preset", "Accent Preset"),
    ("theme_editor.radius", "Corner Radius"),
    ("theme_editor.quality", "Effect Quality"),
    ("theme_editor.reset", "Reset Theme"),
  ])
  catalog.add_messages("zh-CN", zh)
  catalog.add_messages("en-US", en)
  catalog
}
