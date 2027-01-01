///|
/// Protocol framing constants shared between Host and Guest.
pub const PROTOCOL_MAGIC : UInt16 = 0x4B47

///|
/// Current binary command wire protocol version.
pub const PROTOCOL_VERSION : Byte = b'\x01'

///|
/// Fixed header size in bytes: magic(2) + version(1) + flags(1) + cmd_count(4).
pub const BATCH_HEADER_SIZE : Int32 = 8

///|
/// Batch flag indicating commands belong to an HMR transaction.
pub const BATCH_FLAG_HMR_TRANSACTION : Byte = b'\x01'

///|
/// Batch flag indicating transaction commit.
pub const BATCH_FLAG_COMMIT_TX : Byte = b'\x02'

///|
/// Batch flag indicating transaction rollback.
pub const BATCH_FLAG_ROLLBACK_TX : Byte = b'\x04'

///|
/// Layout style bitmask flags for compact delta encoding.
pub const LAYOUT_MASK_DIRECTION : UInt32 = 1U << 0

///|
pub const LAYOUT_MASK_GAP : UInt32 = 1U << 1

///|
pub const LAYOUT_MASK_PADDING : UInt32 = 1U << 2

///|
pub const LAYOUT_MASK_ALIGN : UInt32 = 1U << 3

///|
pub const LAYOUT_MASK_JUSTIFY : UInt32 = 1U << 4

///|
pub const LAYOUT_MASK_WIDTH : UInt32 = 1U << 5

///|
pub const LAYOUT_MASK_HEIGHT : UInt32 = 1U << 6

///|
pub const LAYOUT_MASK_FLEX_GROW : UInt32 = 1U << 7

///|
pub const LAYOUT_MASK_DISPLAY : UInt32 = 1U << 8

///|
pub const LAYOUT_MASK_FLEX_WRAP : UInt32 = 1U << 9

///|
pub const LAYOUT_MASK_FLEX_SHRINK : UInt32 = 1U << 10

///|
pub const LAYOUT_MASK_CROSS_GAP : UInt32 = 1U << 11

///|
pub const LAYOUT_MASK_MARGIN : UInt32 = 1U << 12

///|
pub const LAYOUT_MASK_ALIGN_SELF : UInt32 = 1U << 13

///|
pub const LAYOUT_MASK_MIN_WIDTH : UInt32 = 1U << 14

///|
pub const LAYOUT_MASK_MAX_WIDTH : UInt32 = 1U << 15

///|
pub const LAYOUT_MASK_MIN_HEIGHT : UInt32 = 1U << 16

///|
pub const LAYOUT_MASK_MAX_HEIGHT : UInt32 = 1U << 17

///|
pub const LAYOUT_MASK_GRID_COLUMNS : UInt32 = 1U << 18

///|
pub const LAYOUT_MASK_GRID_ROWS : UInt32 = 1U << 19

///|
pub const LAYOUT_MASK_GRID_SPAN : UInt32 = 1U << 20

///|
pub const LAYOUT_MASK_POSITION : UInt32 = 1U << 21

///|
pub const LAYOUT_MASK_INSET : UInt32 = 1U << 22

///|
pub const LAYOUT_MASK_Z_INDEX : UInt32 = 1U << 23

///|
pub const LAYOUT_MASK_GRID_AUTO_FIT : UInt32 = 1U << 24

///|
pub const LAYOUT_MASK_SCROLLBAR_MODE : UInt32 = 1U << 25

///|
/// Visual style bitmask flags (paint-only, never triggers layout).
pub const VISUAL_MASK_BG_COLOR : UInt32 = 1U << 0

///|
pub const VISUAL_MASK_RADIUS : UInt32 = 1U << 1

///|
pub const VISUAL_MASK_OPACITY : UInt32 = 1U << 2

///|
pub const VISUAL_MASK_BORDER_WIDTH : UInt32 = 1U << 3

///|
pub const VISUAL_MASK_BORDER_COLOR : UInt32 = 1U << 4

///|
pub const VISUAL_MASK_SHADOW : UInt32 = 1U << 5

///|
pub const VISUAL_MASK_BG_GRADIENT : UInt32 = 1U << 6

///|
pub const VISUAL_MASK_BORDER_GRADIENT : UInt32 = 1U << 7

///|
pub const VISUAL_MASK_INSET_SHADOW : UInt32 = 1U << 8

///|
pub const VISUAL_MASK_BLEND_MODE : UInt32 = 1U << 9

///|
pub const VISUAL_MASK_CLIP_OVERFLOW : UInt32 = 1U << 10

///|
pub const VISUAL_MASK_EFFECT : UInt32 = 1U << 11

///|
pub const VISUAL_MASK_WINDOW_REGION : UInt32 = 1U << 12

///|
pub const VISUAL_MASK_WINDOW_CONTROL : UInt32 = 1U << 13

///|
pub const VISUAL_MASK_ANIMATE_LAYOUT : UInt32 = 1U << 14

///|
pub const VISUAL_MASK_SHARED_ID : UInt32 = 1U << 15

///|
pub const VISUAL_MASK_TRANSITION_DELAY : UInt32 = 1U << 16

///|
pub const VISUAL_MASK_CURSOR : UInt32 = 1U << 17

///|
pub const VISUAL_MASK_TEXT_OVERFLOW : UInt32 = 1U << 18

///|
pub const VISUAL_MASK_POINTER_EVENTS : UInt32 = 1U << 19

///|
pub const VISUAL_MASK_SHIMMER : UInt32 = 1U << 20

///|
/// Maximum float32 uniform parameter slots per custom shader effect (`32 * 4B = 128B`).
pub const EFFECT_PARAM_SLOTS : Int32 = 32

///|
/// Accessibility semantics delta bitmask flags.
pub const A11Y_MASK_ROLE : UInt32 = 1U << 0

///|
pub const A11Y_MASK_LABEL : UInt32 = 1U << 1

///|
pub const A11Y_MASK_VALUE : UInt32 = 1U << 2

///|
pub const A11Y_MASK_DESCRIPTION : UInt32 = 1U << 3

///|
pub const A11Y_MASK_STATE : UInt32 = 1U << 4

///|
/// Accessibility semantic state flags (`A11yProps.state_bits`).
pub const A11Y_STATE_NONE : UInt32 = 0U

///|
pub const A11Y_STATE_FOCUSABLE : UInt32 = 1U << 0

///|
pub const A11Y_STATE_DISABLED : UInt32 = 1U << 1

///|
pub const A11Y_STATE_CHECKED : UInt32 = 1U << 2

///|
pub const A11Y_STATE_EXPANDED : UInt32 = 1U << 3

///|
pub const A11Y_STATE_SELECTED : UInt32 = 1U << 4

///|
pub const A11Y_STATE_READ_ONLY : UInt32 = 1U << 5

///|
pub const A11Y_STATE_HIDDEN : UInt32 = 1U << 6

///|
pub const A11Y_STATE_LIVE_POLITE : UInt32 = 1U << 7

///|
pub const A11Y_STATE_LIVE_ASSERTIVE : UInt32 = 1U << 8

///|
pub const A11Y_STATE_INVALID : UInt32 = 1U << 9

///|
/// Marks sensitive text fields (passwords, API keys) whose value must be masked as `[redacted]`
/// across accessibility snapshots, compact agent trees, and diagnostic logs.
pub const A11Y_STATE_SECRET : UInt32 = 1U << 10

///|
/// Marks high-risk destructive controls (e.g. Delete Account, Wipe Data) requiring
/// two-phase confirmation (`CONFIRM_REQUIRED` + one-time `confirm_token`) during agent automation.
pub const A11Y_STATE_DESTRUCTIVE : UInt32 = 1U << 11

///|
/// Marks vertically scrollable containers and virtual lists with offscreen content.
pub const A11Y_STATE_CAN_SCROLL_Y : UInt32 = 1U << 12

///|
/// Unique node identifier across Host and Guest.
#derive(Eq, Hash, Debug)
pub(all) struct NodeId {
  value : UInt32
}

///|
/// Create a node identifier from a raw unsigned index.
pub fn NodeId::new(value : UInt32) -> NodeId {
  { value, }
}

///|
/// Sentinel invalid node identifier.
pub fn NodeId::invalid() -> NodeId {
  { value: 0U, }
}

///|
/// Unique event callback handler identifier.
#derive(Eq, Hash, Debug)
pub(all) struct HandlerId {
  value : UInt32
}

///|
/// Create a handler identifier.
pub fn HandlerId::new(value : UInt32) -> HandlerId {
  { value, }
}

///|
/// Retained engine node categories.
#derive(Eq, Debug)
pub(all) enum NodeKind {
  Box
  Text
  Image
  Scroll
  Custom
  Group
}

///|
/// Convert node kind to wire byte.
pub fn NodeKind::to_byte(self : NodeKind) -> Byte {
  match self {
    Box => b'\x00'
    Text => b'\x01'
    Image => b'\x02'
    Scroll => b'\x03'
    Custom => b'\x04'
    Group => b'\x05'
  }
}

///|
/// Decode node kind from wire byte.
pub fn NodeKind::from_byte(tag : Byte) -> NodeKind raise ProtocolError {
  match tag {
    b'\x00' => Box
    b'\x01' => Text
    b'\x02' => Image
    b'\x03' => Scroll
    b'\x04' => Custom
    b'\x05' => Group
    _ => raise ProtocolError::InvalidEnumTag(kind="NodeKind", tag=tag.to_int())
  }
}

///|
/// Keyboard modifier bitmask constants shared across OS windows, protocol events, and widgets.
pub const KEY_MOD_SHIFT : Byte = b'\x01'

///|
pub const KEY_MOD_CTRL : Byte = b'\x02'

///|
pub const KEY_MOD_ALT : Byte = b'\x04'

///|
pub const KEY_MOD_META : Byte = b'\x08'

///|
/// Cross-platform virtual key code constants aligned with Win32 VK and Linux X11 mapping.
pub const KEY_BACKSPACE : UInt32 = 8U

///|
pub const KEY_TAB : UInt32 = 9U

///|
pub const KEY_ENTER : UInt32 = 13U

///|
pub const KEY_ESCAPE : UInt32 = 27U

///|
pub const KEY_SPACE : UInt32 = 32U

///|
pub const KEY_END : UInt32 = 35U

///|
pub const KEY_HOME : UInt32 = 36U

///|
pub const KEY_LEFT : UInt32 = 37U

///|
pub const KEY_UP : UInt32 = 38U

///|
pub const KEY_RIGHT : UInt32 = 39U

///|
pub const KEY_DOWN : UInt32 = 40U

///|
pub const KEY_DELETE : UInt32 = 46U

///|
pub const KEY_A : UInt32 = 65U

///|
pub const KEY_C : UInt32 = 67U

///|
pub const KEY_V : UInt32 = 86U

///|
pub const KEY_X : UInt32 = 88U

///|
pub const KEY_Y : UInt32 = 89U

///|
pub const KEY_Z : UInt32 = 90U

///|
pub const KEY_F12 : UInt32 = 123U

///|
/// Binary command opcodes.
#derive(Eq, Debug)
pub(all) enum Opcode {
  CreateNode
  RemoveNode
  InsertChild
  ReplaceSubtree
  SetLayoutStyle
  SetVisualStyle
  SetTransform
  SetTransition
  SetTransformWithVelocity
  SetText
  SetTextStyle
  SetImage
  SetTextSelection
  SetSemantics
  SetEffectParams
  SetStreamingSurface
  SetExternalTexture
  BindEvent
  MarkComponentBoundary
  SetTestId
  BeginTx
  CommitTx
}

///|
/// Encode opcode into a single wire byte.
pub fn Opcode::to_byte(self : Opcode) -> Byte {
  match self {
    CreateNode => b'\x01'
    RemoveNode => b'\x02'
    InsertChild => b'\x03'
    ReplaceSubtree => b'\x04'
    SetLayoutStyle => b'\x10'
    SetVisualStyle => b'\x11'
    SetTransform => b'\x12'
    SetTransition => b'\x13'
    SetTransformWithVelocity => b'\x14'
    SetText => b'\x20'
    SetTextStyle => b'\x21'
    SetImage => b'\x22'
    SetTextSelection => b'\x23'
    SetSemantics => b'\x24'
    SetEffectParams => b'\x25'
    SetStreamingSurface => b'\x26'
    SetExternalTexture => b'\x27'
    BindEvent => b'\x30'
    MarkComponentBoundary => b'\x40'
    SetTestId => b'\x41'
    BeginTx => b'\x50'
    CommitTx => b'\x51'
  }
}

///|
/// Decode opcode from a single wire byte.
pub fn Opcode::from_byte(byte : Byte) -> Opcode raise ProtocolError {
  match byte {
    b'\x01' => CreateNode
    b'\x02' => RemoveNode
    b'\x03' => InsertChild
    b'\x04' => ReplaceSubtree
    b'\x10' => SetLayoutStyle
    b'\x11' => SetVisualStyle
    b'\x12' => SetTransform
    b'\x13' => SetTransition
    b'\x14' => SetTransformWithVelocity
    b'\x20' => SetText
    b'\x21' => SetTextStyle
    b'\x22' => SetImage
    b'\x23' => SetTextSelection
    b'\x24' => SetSemantics
    b'\x25' => SetEffectParams
    b'\x26' => SetStreamingSurface
    b'\x27' => SetExternalTexture
    b'\x30' => BindEvent
    b'\x40' => MarkComponentBoundary
    b'\x41' => SetTestId
    b'\x50' => BeginTx
    b'\x51' => CommitTx
    _ => raise ProtocolError::UnknownOpcode(opcode=byte.to_int())
  }
}

///|
/// Flex container main-axis direction.
#derive(Eq, Debug)
pub(all) enum Direction {
  Column
  Row
}

///|
/// Encode direction to wire byte.
pub fn Direction::to_byte(self : Direction) -> Byte {
  match self {
    Column => b'\x00'
    Row => b'\x01'
  }
}

///|
/// Decode direction from wire byte.
pub fn Direction::from_byte(tag : Byte) -> Direction raise ProtocolError {
  match tag {
    b'\x00' => Column
    b'\x01' => Row
    _ => raise ProtocolError::InvalidEnumTag(kind="Direction", tag=tag.to_int())
  }
}

///|
/// Cross-axis alignment.
#derive(Eq, Debug)
pub(all) enum Align {
  Start
  Center
  End
  Stretch
}

///|
/// Encode cross-axis alignment to wire byte.
pub fn Align::to_byte(self : Align) -> Byte {
  match self {
    Start => b'\x00'
    Center => b'\x01'
    End => b'\x02'
    Stretch => b'\x03'
  }
}

///|
/// Decode cross-axis alignment from wire byte.
pub fn Align::from_byte(tag : Byte) -> Align raise ProtocolError {
  match tag {
    b'\x00' => Start
    b'\x01' => Center
    b'\x02' => End
    b'\x03' => Stretch
    _ => raise ProtocolError::InvalidEnumTag(kind="Align", tag=tag.to_int())
  }
}

///|
/// Main-axis justification.
#derive(Eq, Debug)
pub(all) enum Justify {
  Start
  Center
  End
  SpaceBetween
  SpaceAround
  SpaceEvenly
}

///|
/// Encode main-axis justification to wire byte.
pub fn Justify::to_byte(self : Justify) -> Byte {
  match self {
    Start => b'\x00'
    Center => b'\x01'
    End => b'\x02'
    SpaceBetween => b'\x03'
    SpaceAround => b'\x04'
    SpaceEvenly => b'\x05'
  }
}

///|
/// Decode main-axis justification from wire byte.
pub fn Justify::from_byte(tag : Byte) -> Justify raise ProtocolError {
  match tag {
    b'\x00' => Start
    b'\x01' => Center
    b'\x02' => End
    b'\x03' => SpaceBetween
    b'\x04' => SpaceAround
    b'\x05' => SpaceEvenly
    _ => raise ProtocolError::InvalidEnumTag(kind="Justify", tag=tag.to_int())
  }
}

///|
/// Container layout algorithm mode (`Flex`, 2D `Grid`, or `None` to hide while preserving state).
#derive(Eq, Debug)
pub(all) enum DisplayMode {
  Flex
  Grid
  None
}

///|
/// Encode display mode to wire byte.
pub fn DisplayMode::to_byte(self : DisplayMode) -> Byte {
  match self {
    Flex => b'\x00'
    Grid => b'\x01'
    None => b'\x02'
  }
}

///|
/// Decode display mode from wire byte.
pub fn DisplayMode::from_byte(tag : Byte) -> DisplayMode raise ProtocolError {
  match tag {
    b'\x00' => Flex
    b'\x01' => Grid
    b'\x02' => None
    _ =>
      raise ProtocolError::InvalidEnumTag(kind="DisplayMode", tag=tag.to_int())
  }
}

///|
/// Flex container line-wrapping behavior.
#derive(Eq, Debug)
pub(all) enum FlexWrap {
  NoWrap
  Wrap
}

///|
/// Encode flex wrap mode to wire byte.
pub fn FlexWrap::to_byte(self : FlexWrap) -> Byte {
  match self {
    NoWrap => b'\x00'
    Wrap => b'\x01'
  }
}

///|
/// Decode flex wrap mode from wire byte.
pub fn FlexWrap::from_byte(tag : Byte) -> FlexWrap raise ProtocolError {
  match tag {
    b'\x00' => NoWrap
    b'\x01' => Wrap
    _ => raise ProtocolError::InvalidEnumTag(kind="FlexWrap", tag=tag.to_int())
  }
}

///|
/// Layout positioning mode (`Relative` in-flow, `Absolute` relative to parent box,
/// or `Fixed` relative to root viewport).
#derive(Eq, Debug)
pub(all) enum PositionMode {
  Relative
  Absolute
  Fixed
}

///|
/// Encode positioning mode to wire byte.
pub fn PositionMode::to_byte(self : PositionMode) -> Byte {
  match self {
    Relative => b'\x00'
    Absolute => b'\x01'
    Fixed => b'\x02'
  }
}

///|
/// Decode positioning mode from wire byte.
pub fn PositionMode::from_byte(tag : Byte) -> PositionMode raise ProtocolError {
  match tag {
    b'\x00' => Relative
    b'\x01' => Absolute
    b'\x02' => Fixed
    _ =>
      raise ProtocolError::InvalidEnumTag(kind="PositionMode", tag=tag.to_int())
  }
}

///|
/// Track sizing definition for 2D CSS Grid rows and columns.
#derive(Eq, Debug)
pub(all) enum GridTrack {
  Auto
  Px(Float)
  Fr(Float)
}

///|
/// Sizing constraint along a layout axis.
#derive(Eq, Debug)
pub(all) enum Size {
  Auto
  Fill
  Px(Float)
}

///|
/// Edge inset values for padding or margins.
#derive(Eq, Debug)
pub(all) struct Edge {
  top : Float
  right : Float
  bottom : Float
  left : Float
}

///|
/// Create uniform edge insets.
pub fn Edge::all(value : Float) -> Edge {
  { top: value, right: value, bottom: value, left: value, }
}

///|
/// Create symmetric vertical/horizontal edge insets.
pub fn Edge::symmetric(
  vertical~ : Float = 0.0,
  horizontal~ : Float = 0.0,
) -> Edge {
  { top: vertical, right: horizontal, bottom: vertical, left: horizontal, }
}

///|
/// Create per-side edge insets.
pub fn Edge::only(
  top~ : Float = 0.0,
  right~ : Float = 0.0,
  bottom~ : Float = 0.0,
  left~ : Float = 0.0,
) -> Edge {
  { top, right, bottom, left, }
}

///|
/// RGBA 8-bit color value.
#derive(Eq, Debug)
pub(all) struct Color {
  r : Byte
  g : Byte
  b : Byte
  a : Byte
}

///|
/// Construct opaque RGB color.
pub fn Color::rgb(r : Int32, g : Int32, b : Int32) -> Color {
  { r: r.to_byte(), g: g.to_byte(), b: b.to_byte(), a: b'\xFF', }
}

///|
/// Construct RGBA color with alpha in `[0.0, 1.0]`.
pub fn Color::rgba(r : Int32, g : Int32, b : Int32, a : Double) -> Color {
  let clamped = if a < 0.0 { 0.0 } else if a > 1.0 { 1.0 } else { a }
  let alpha = (clamped * 255.0 + 0.5).to_int().to_byte()
  { r: r.to_byte(), g: g.to_byte(), b: b.to_byte(), a: alpha, }
}

///|
/// Construct opaque color from 24-bit `0xRRGGBB` hex literal.
pub fn Color::hex(code : UInt32) -> Color {
  let r = ((code >> 16) & 0xFFU).reinterpret_as_int().to_byte()
  let g = ((code >> 8) & 0xFFU).reinterpret_as_int().to_byte()
  let b = (code & 0xFFU).reinterpret_as_int().to_byte()
  { r, g, b, a: b'\xFF', }
}

///|
/// Pack color into big-endian `0xRRGGBBAA` unsigned 32-bit word.
pub fn Color::to_rgba_u32(self : Color) -> UInt32 {
  (self.r.to_uint() << 24) |
  (self.g.to_uint() << 16) |
  (self.b.to_uint() << 8) |
  self.a.to_uint()
}

///|
/// Unpack `0xRRGGBBAA` unsigned 32-bit word into `Color`.
pub fn Color::from_rgba_u32(packed : UInt32) -> Color {
  {
    r: ((packed >> 24) & 0xFFU).reinterpret_as_int().to_byte(),
    g: ((packed >> 16) & 0xFFU).reinterpret_as_int().to_byte(),
    b: ((packed >> 8) & 0xFFU).reinterpret_as_int().to_byte(),
    a: (packed & 0xFFU).reinterpret_as_int().to_byte(),
  }
}

///|
/// Typography weight levels.
#derive(Eq, Debug)
pub(all) enum FontWeight {
  Regular
  Medium
  SemiBold
  Bold
}

///|
/// Encode font weight to numeric CSS weight (`400`..`700`).
pub fn FontWeight::to_u16(self : FontWeight) -> UInt16 {
  match self {
    Regular => 400
    Medium => 500
    SemiBold => 600
    Bold => 700
  }
}

///|
/// Decode numeric font weight.
pub fn FontWeight::from_u16(raw : UInt16) -> FontWeight raise ProtocolError {
  match raw {
    400 => Regular
    500 => Medium
    600 => SemiBold
    700 => Bold
    _ =>
      raise ProtocolError::InvalidEnumTag(kind="FontWeight", tag=raw.to_int())
  }
}

///|
/// Horizontal text alignment.
#derive(Eq, Debug)
pub(all) enum TextAlign {
  Left
  Center
  Right
}

///|
/// Encode text alignment to wire byte.
pub fn TextAlign::to_byte(self : TextAlign) -> Byte {
  match self {
    Left => b'\x00'
    Center => b'\x01'
    Right => b'\x02'
  }
}

///|
/// Decode text alignment from wire byte.
pub fn TextAlign::from_byte(tag : Byte) -> TextAlign raise ProtocolError {
  match tag {
    b'\x00' => Left
    b'\x01' => Center
    b'\x02' => Right
    _ => raise ProtocolError::InvalidEnumTag(kind="TextAlign", tag=tag.to_int())
  }
}

///|
/// Standard tween easing curves (including arbitrary CSS `cubic-bezier(x1, y1, x2, y2)`).
#derive(Eq, Debug)
pub(all) enum Easing {
  Linear
  EaseIn
  EaseOut
  EaseInOut
  CubicBezier(Float, Float, Float, Float)
}

///|
/// Encode easing tag.
pub fn Easing::to_byte(self : Easing) -> Byte {
  match self {
    Linear => b'\x00'
    EaseIn => b'\x01'
    EaseOut => b'\x02'
    EaseInOut => b'\x03'
    CubicBezier(_, _, _, _) => b'\x04'
  }
}

///|
/// Decode easing tag.
pub fn Easing::from_byte(tag : Byte) -> Easing raise ProtocolError {
  match tag {
    b'\x00' => Linear
    b'\x01' => EaseIn
    b'\x02' => EaseOut
    b'\x03' => EaseInOut
    b'\x04' => CubicBezier(0.4, 0.0, 0.2, 1.0)
    _ => raise ProtocolError::InvalidEnumTag(kind="Easing", tag=tag.to_int())
  }
}

///|
/// Render-thread animation transition specification.
#derive(Eq, Debug)
pub(all) enum Transition {
  Instant
  Spring(stiffness~ : Float, damping~ : Float, mass~ : Float)
  Tween(duration_ms~ : Float, easing~ : Easing)
}

///|
/// Construct a spring transition with balanced defaults.
pub fn Transition::spring(
  stiffness~ : Float = 280.0,
  damping~ : Float = 24.0,
  mass~ : Float = 1.0,
) -> Transition {
  Spring(stiffness~, damping~, mass~)
}

///|
/// Construct a SwiftUI / Rune-style semantic spring transition from perceptual `duration_s`
/// and `bounce` (`-1.0` overdamped .. `0.0` critically damped .. `+1.0` underdamped).
pub fn Transition::spring_duration(
  duration_s~ : Float = 0.25,
  bounce~ : Float = 0.0,
) -> Transition {
  let d = if duration_s.to_double() < 0.01 {
    0.01
  } else {
    duration_s.to_double()
  }
  let b = if bounce.to_double() < -0.95 {
    -0.95
  } else if bounce.to_double() > 0.95 {
    0.95
  } else {
    bounce.to_double()
  }
  let two_pi = 6.283185307179586
  let omega = two_pi / d
  let stiffness = omega * omega
  let zeta = if b >= 0.0 { 1.0 - b } else { 1.0 / (1.0 + b) }
  let damping = 2.0 * zeta * omega
  Spring(
    stiffness=Float::from_double(stiffness),
    damping=Float::from_double(damping),
    mass=(1.0 : Float),
  )
}

///|
/// Crisp, responsive spring preset (`duration_s=0.18`, `bounce=0.12`) for button presses,
/// switches, and interactive popovers.
pub fn Transition::snappy() -> Transition {
  Transition::spring_duration(duration_s=0.18, bounce=0.12)
}

///|
/// Critically-damped smooth spring preset (`duration_s=0.28`, `bounce=0.0`) for panels,
/// drawers, modals, and layout transitions.
pub fn Transition::smooth() -> Transition {
  Transition::spring_duration(duration_s=0.28, bounce=0.0)
}

///|
/// Layout properties affecting geometry and hit-testing (Flexbox + 2D Grid).
#derive(Eq, Debug)
pub(all) struct LayoutStyle {
  direction : Direction?
  gap : Float?
  padding : Edge?
  align : Align?
  justify : Justify?
  width : Size?
  height : Size?
  flex_grow : Float?
  display : DisplayMode?
  flex_wrap : FlexWrap?
  flex_shrink : Float?
  cross_gap : Float?
  margin : Edge?
  align_self : Align?
  min_width : Size?
  max_width : Size?
  min_height : Size?
  max_height : Size?
  grid_columns : Array[GridTrack]?
  grid_rows : Array[GridTrack]?
  grid_column_span : UInt16?
  grid_row_span : UInt16?
  position : PositionMode?
  top : Float?
  right : Float?
  bottom : Float?
  left : Float?
  z_index : Int32?
  grid_auto_fit_min : Float?
  scrollbar_mode : ScrollbarMode?
}

///|
/// Scrollbar presentation and layout mode for `NodeKind::Scroll` containers.
#derive(Eq, Debug)
pub(all) enum ScrollbarMode {
  /// Floating overlay scrollbar that auto-hides when idle, reveals on hover/scroll, and is draggable.
  Overlay
  /// Reserves a fixed gutter width (12px) on the right edge; always visible when scrollable and draggable.
  Fixed
  /// Hides the visual scrollbar while still permitting wheel/programmatic scrolling.
  Hidden
}

///|
/// Encode scrollbar mode to wire byte (`0x00`..`0x02`).
pub fn ScrollbarMode::to_byte(self : ScrollbarMode) -> Byte {
  match self {
    Overlay => b'\x00'
    Fixed => b'\x01'
    Hidden => b'\x02'
  }
}

///|
/// Decode scrollbar mode from wire byte.
pub fn ScrollbarMode::from_byte(
  tag : Byte,
) -> ScrollbarMode raise ProtocolError {
  match tag {
    b'\x00' => Overlay
    b'\x01' => Fixed
    b'\x02' => Hidden
    _ =>
      raise ProtocolError::InvalidEnumTag(
        kind="ScrollbarMode",
        tag=tag.to_int(),
      )
  }
}

///|
/// Construct an empty layout delta (all fields unset).
pub fn LayoutStyle::empty() -> LayoutStyle {
  {
    direction: None,
    gap: None,
    padding: None,
    align: None,
    justify: None,
    width: None,
    height: None,
    flex_grow: None,
    display: None,
    flex_wrap: None,
    flex_shrink: None,
    cross_gap: None,
    margin: None,
    align_self: None,
    min_width: None,
    max_width: None,
    min_height: None,
    max_height: None,
    grid_columns: None,
    grid_rows: None,
    grid_column_span: None,
    grid_row_span: None,
    position: None,
    top: None,
    right: None,
    bottom: None,
    left: None,
    z_index: None,
    grid_auto_fit_min: None,
    scrollbar_mode: None,
  }
}

///|
/// Outer drop shadow rendered analytically via Gaussian `erf` in a single pass.
#derive(Eq, Debug)
pub(all) struct BoxShadow {
  offset_x : Float
  offset_y : Float
  blur : Float
  spread : Float
  color : Color
}

///|
/// Construct a drop shadow specification.
pub fn BoxShadow::new(
  offset_x~ : Float = 0.0,
  offset_y~ : Float = 4.0,
  blur~ : Float = 12.0,
  spread~ : Float = 0.0,
  color~ : Color = Color::rgba(15, 23, 42, 0.25),
) -> BoxShadow {
  { offset_x, offset_y, blur, spread, color, }
}

///|
/// Compute a deterministic FNV-1a 32-bit cache key for an RGBA8 image buffer.
pub fn hash_rgba_image(width : Int32, height : Int32, rgba : Bytes) -> UInt32 {
  let mut h : UInt32 = 2166136261U
  h = (h ^ width.reinterpret_as_uint()) * 16777619U
  h = (h ^ height.reinterpret_as_uint()) * 16777619U
  h = (h ^ rgba.length().reinterpret_as_uint()) * 16777619U
  let len = rgba.length()
  let step = if len > 4096 { len / 1024 } else { 1 }
  let mut i = 0
  while i < len {
    h = (h ^ rgba[i].to_uint()) * 16777619U
    i = i + step
  }
  if h == 0U {
    1U
  } else {
    h
  }
}

///|
/// Gradient geometry specification for 2-stop GPU linear/radial fills and strokes.
#derive(Eq, Debug)
pub(all) enum GradientKind {
  Linear(angle_deg~ : Float)
  Radial
}

///|
/// 2-stop GPU-native gradient fill or stroke material.
#derive(Eq, Debug)
pub(all) struct Gradient {
  kind : GradientKind
  start_color : Color
  end_color : Color
}

///|
/// Construct a 2-stop linear gradient (`angle_deg = 0.0` left-to-right, `90.0` top-to-bottom).
pub fn Gradient::linear(
  start_color : Color,
  end_color : Color,
  angle_deg~ : Float = 90.0,
) -> Gradient {
  { kind: Linear(angle_deg~), start_color, end_color, }
}

///|
/// Construct a 2-stop center-to-edge radial gradient.
pub fn Gradient::radial(start_color : Color, end_color : Color) -> Gradient {
  { kind: Radial, start_color, end_color, }
}

///|
/// Compositing blend mode for quads and glow accents.
#derive(Eq, Debug)
pub(all) enum BlendMode {
  Normal
  Additive
}

///|
/// Encode blend mode to wire byte.
pub fn BlendMode::to_byte(self : BlendMode) -> Byte {
  match self {
    Normal => b'\x00'
    Additive => b'\x01'
  }
}

///|
/// Decode blend mode from wire byte.
pub fn BlendMode::from_byte(tag : Byte) -> BlendMode raise ProtocolError {
  match tag {
    b'\x00' => Normal
    b'\x01' => Additive
    _ => raise ProtocolError::InvalidEnumTag(kind="BlendMode", tag=tag.to_int())
  }
}

///|
/// Texture magnification/minification filter mode for `StreamingSurface` and `ExternalGpuTexture`.
#derive(Eq, Debug)
pub(all) enum FilterMode {
  /// Smooth bilinear filtering (ideal for video, 3D viewports, and soft canvases).
  Linear
  /// Crisp nearest-neighbor sampling (ideal for retro pixel-art / emulator framebuffers such as 320x200 Doom).
  Nearest
}

///|
/// Encode filter mode to wire byte.
pub fn FilterMode::to_byte(self : FilterMode) -> Byte {
  match self {
    Linear => b'\x00'
    Nearest => b'\x01'
  }
}

///|
/// Decode filter mode from wire byte.
pub fn FilterMode::from_byte(tag : Byte) -> FilterMode raise ProtocolError {
  match tag {
    b'\x00' => Linear
    b'\x01' => Nearest
    _ =>
      raise ProtocolError::InvalidEnumTag(kind="FilterMode", tag=tag.to_int())
  }
}

///|
/// Three-tier adaptive visual effect quality level (aligned with battery/thermal pressure).
#derive(Eq, Debug)
pub(all) enum EffectQuality {
  Auto
  Full
  Reduced
  Minimal
}

///|
/// Encode effect quality tier to wire byte.
pub fn EffectQuality::to_byte(self : EffectQuality) -> Byte {
  match self {
    Auto => b'\x00'
    Full => b'\x01'
    Reduced => b'\x02'
    Minimal => b'\x03'
  }
}

///|
/// Decode effect quality tier from wire byte.
pub fn EffectQuality::from_byte(
  tag : Byte,
) -> EffectQuality raise ProtocolError {
  match tag {
    b'\x00' => Auto
    b'\x01' => Full
    b'\x02' => Reduced
    b'\x03' => Minimal
    _ =>
      raise ProtocolError::InvalidEnumTag(
        kind="EffectQuality",
        tag=tag.to_int(),
      )
  }
}

///|
/// Built-in parameterized GPU visual effects (`BackdropBlur`, `FrostGlass`, `JellyGlass`,
/// `OuterGlow`, `CrtGlass`). Zero offscreen cost when unset or `None`.
#derive(Eq, Debug)
pub(all) enum VisualEffect {
  None
  BackdropBlur(radius~ : Float, saturation~ : Float, tint~ : Color)
  FrostGlass(
    strength~ : Float,
    blur~ : Float,
    rim_intensity~ : Float,
    tint~ : Color,
  )
  JellyGlass(blur~ : Float, bevel~ : Float, depth~ : Float, tint~ : Color)
  OuterGlow(color~ : Color, radius~ : Float, strength~ : Float)
  CrtGlass(scanlines~ : Float, curvature~ : Float, vignette~ : Float)
}

///|
/// Inheritable native frameless window hit-test region (controls OS titlebar drag vs interactive widgets).
#derive(Eq, Debug)
pub(all) enum WindowRegion {
  Inherit
  Drag
  NoDrag
}

///|
/// Encode window hit-test region to wire byte.
pub fn WindowRegion::to_byte(self : WindowRegion) -> Byte {
  match self {
    Inherit => b'\x00'
    Drag => b'\x01'
    NoDrag => b'\x02'
  }
}

///|
/// Decode window hit-test region from wire byte.
pub fn WindowRegion::from_byte(tag : Byte) -> WindowRegion raise ProtocolError {
  match tag {
    b'\x00' => Inherit
    b'\x01' => Drag
    b'\x02' => NoDrag
    _ =>
      raise ProtocolError::InvalidEnumTag(kind="WindowRegion", tag=tag.to_int())
  }
}

///|
/// Native window caption control role (enables Windows 11 Snap Layout `HTMAXBUTTON` and automatic actions).
#derive(Eq, Debug)
pub(all) enum WindowControl {
  None
  Minimize
  Maximize
  Close
}

///|
/// Encode window caption control role to wire byte.
pub fn WindowControl::to_byte(self : WindowControl) -> Byte {
  match self {
    None => b'\x00'
    Minimize => b'\x01'
    Maximize => b'\x02'
    Close => b'\x03'
  }
}

///|
/// Decode window caption control role from wire byte.
pub fn WindowControl::from_byte(
  tag : Byte,
) -> WindowControl raise ProtocolError {
  match tag {
    b'\x00' => None
    b'\x01' => Minimize
    b'\x02' => Maximize
    b'\x03' => Close
    _ =>
      raise ProtocolError::InvalidEnumTag(
        kind="WindowControl",
        tag=tag.to_int(),
      )
  }
}

///|
/// Reactive OS window chrome metrics (titlebar safe area insets and state).
#derive(Eq, Debug)
pub(all) struct WindowMetrics {
  titlebar_inset_left : Float
  titlebar_height : Float
  is_maximized : Bool
  is_fullscreen : Bool
}

///|
/// Default window metrics for a standard non-maximized window.
pub fn WindowMetrics::default(
  titlebar_inset_left~ : Float = 0.0,
  titlebar_height~ : Float = 36.0,
  is_maximized~ : Bool = false,
  is_fullscreen~ : Bool = false,
) -> WindowMetrics {
  { titlebar_inset_left, titlebar_height, is_maximized, is_fullscreen, }
}

///|
/// Native OS pointer cursor shape for interactive widgets and resize handles.
#derive(Eq, Debug)
pub(all) enum CursorIcon {
  Auto
  Default
  Pointer
  Text
  Grab
  Grabbing
  NotAllowed
  Move
  Crosshair
  EwResize
  NsResize
  Wait
}

///|
/// Encode cursor icon to wire byte (`0x00`..`0x0B`).
pub fn CursorIcon::to_byte(self : CursorIcon) -> Byte {
  match self {
    Auto => b'\x00'
    Default => b'\x01'
    Pointer => b'\x02'
    Text => b'\x03'
    Grab => b'\x04'
    Grabbing => b'\x05'
    NotAllowed => b'\x06'
    Move => b'\x07'
    Crosshair => b'\x08'
    EwResize => b'\x09'
    NsResize => b'\x0A'
    Wait => b'\x0B'
  }
}

///|
/// Decode cursor icon from wire byte.
pub fn CursorIcon::from_byte(tag : Byte) -> CursorIcon raise ProtocolError {
  match tag {
    b'\x00' => Auto
    b'\x01' => Default
    b'\x02' => Pointer
    b'\x03' => Text
    b'\x04' => Grab
    b'\x05' => Grabbing
    b'\x06' => NotAllowed
    b'\x07' => Move
    b'\x08' => Crosshair
    b'\x09' => EwResize
    b'\x0A' => NsResize
    b'\x0B' => Wait
    _ =>
      raise ProtocolError::InvalidEnumTag(kind="CursorIcon", tag=tag.to_int())
  }
}

///|
/// Convert cursor icon to numeric integer code (`0`..`11`).
pub fn CursorIcon::to_int(self : CursorIcon) -> Int32 {
  match self {
    Auto => 0
    Default => 1
    Pointer => 2
    Text => 3
    Grab => 4
    Grabbing => 5
    NotAllowed => 6
    Move => 7
    Crosshair => 8
    EwResize => 9
    NsResize => 10
    Wait => 11
  }
}

///|
/// Text line-wrapping and overflow truncation mode.
#derive(Eq, Debug)
pub(all) enum TextOverflow {
  Wrap
  Clip
  Ellipsis
}

///|
/// Encode text overflow mode to wire byte (`0x00`..`0x02`).
pub fn TextOverflow::to_byte(self : TextOverflow) -> Byte {
  match self {
    Wrap => b'\x00'
    Clip => b'\x01'
    Ellipsis => b'\x02'
  }
}

///|
/// Decode text overflow mode from wire byte.
pub fn TextOverflow::from_byte(tag : Byte) -> TextOverflow raise ProtocolError {
  match tag {
    b'\x00' => Wrap
    b'\x01' => Clip
    b'\x02' => Ellipsis
    _ =>
      raise ProtocolError::InvalidEnumTag(kind="TextOverflow", tag=tag.to_int())
  }
}

///|
/// Paint-only visual properties (never trigger layout).
#derive(Eq, Debug)
pub(all) struct VisualStyle {
  bg_color : Color?
  radius : Float?
  opacity : Float?
  border_width : Float?
  border_color : Color?
  shadow : BoxShadow?
  bg_gradient : Gradient?
  border_gradient : Gradient?
  inset_shadow : BoxShadow?
  blend_mode : BlendMode?
  clip_overflow : Bool?
  effect : VisualEffect?
  window_region : WindowRegion?
  window_control : WindowControl?
  animate_layout : Bool?
  shared_id : String?
  transition_delay_ms : Float?
  cursor : CursorIcon?
  text_overflow : TextOverflow?
  pointer_events_none : Bool?
  shimmer : Bool?
}

///|
/// Construct an empty visual delta.
pub fn VisualStyle::empty() -> VisualStyle {
  {
    bg_color: None,
    radius: None,
    opacity: None,
    border_width: None,
    border_color: None,
    shadow: None,
    bg_gradient: None,
    border_gradient: None,
    inset_shadow: None,
    blend_mode: None,
    clip_overflow: None,
    effect: None,
    window_region: None,
    window_control: None,
    animate_layout: None,
    shared_id: None,
    transition_delay_ms: None,
    cursor: None,
    text_overflow: None,
    pointer_events_none: None,
    shimmer: None,
  }
}

///|
/// 2D affine transform parameters.
#derive(Eq, Debug)
pub(all) struct Transform2D {
  tx : Float
  ty : Float
  sx : Float
  sy : Float
  rotation : Float
}

///|
/// Identity 2D transform.
pub fn Transform2D::identity() -> Transform2D {
  { tx: 0.0, ty: 0.0, sx: 1.0, sy: 1.0, rotation: 0.0, }
}

///|
/// Pure 2D translation transform `(tx, ty)`.
pub fn Transform2D::translate(tx : Float, ty : Float) -> Transform2D {
  { tx, ty, sx: 1.0, sy: 1.0, rotation: 0.0, }
}

///|
/// Pure 2D scale transform `(sx, sy)` anchored around the node center.
pub fn Transform2D::scale(sx : Float, sy : Float) -> Transform2D {
  { tx: 0.0, ty: 0.0, sx, sy, rotation: 0.0, }
}

///|
/// Combined 2D translation and center-anchored scale transform `(tx, ty, sx, sy)`.
pub fn Transform2D::translate_scale(
  tx : Float,
  ty : Float,
  sx : Float,
  sy : Float,
) -> Transform2D {
  { tx, ty, sx, sy, rotation: 0.0, }
}

///|
/// Typography styling payload.
#derive(Eq, Debug)
pub(all) struct TextStyle {
  font_size : Float
  weight : FontWeight
  color : Color
  align : TextAlign
  monospace : Bool
}

///|
/// Default text styling.
pub fn TextStyle::default() -> TextStyle {
  {
    font_size: 14.0,
    weight: Regular,
    color: Color::hex(0x0F172AU),
    align: Left,
    monospace: false,
  }
}

///|
/// Semantic accessibility role aligned with AccessKit, Windows UI Automation, and Linux AT-SPI.
#derive(Eq, Debug)
pub(all) enum A11yRole {
  Window
  GenericContainer
  Group
  Button
  Text
  TextInput
  MultilineTextInput
  ScrollView
  List
  ListItem
  Image
  Heading
  CheckBox
  Switch
  Link
  Dialog
  Alert
  RadioButton
  RadioGroup
  Slider
  ProgressBar
  Tab
  TabList
  ComboBox
  Menu
  MenuItem
}

///|
/// Encode semantic accessibility role to a single wire byte.
pub fn A11yRole::to_byte(self : A11yRole) -> Byte {
  match self {
    Window => b'\x00'
    GenericContainer => b'\x01'
    Group => b'\x02'
    Button => b'\x03'
    Text => b'\x04'
    TextInput => b'\x05'
    MultilineTextInput => b'\x06'
    ScrollView => b'\x07'
    List => b'\x08'
    ListItem => b'\x09'
    Image => b'\x0A'
    Heading => b'\x0B'
    CheckBox => b'\x0C'
    Switch => b'\x0D'
    Link => b'\x0E'
    Dialog => b'\x0F'
    Alert => b'\x10'
    RadioButton => b'\x11'
    RadioGroup => b'\x12'
    Slider => b'\x13'
    ProgressBar => b'\x14'
    Tab => b'\x15'
    TabList => b'\x16'
    ComboBox => b'\x17'
    Menu => b'\x18'
    MenuItem => b'\x19'
  }
}

///|
/// Decode semantic accessibility role from a single wire byte.
pub fn A11yRole::from_byte(tag : Byte) -> A11yRole raise ProtocolError {
  match tag {
    b'\x00' => Window
    b'\x01' => GenericContainer
    b'\x02' => Group
    b'\x03' => Button
    b'\x04' => Text
    b'\x05' => TextInput
    b'\x06' => MultilineTextInput
    b'\x07' => ScrollView
    b'\x08' => List
    b'\x09' => ListItem
    b'\x0A' => Image
    b'\x0B' => Heading
    b'\x0C' => CheckBox
    b'\x0D' => Switch
    b'\x0E' => Link
    b'\x0F' => Dialog
    b'\x10' => Alert
    b'\x11' => RadioButton
    b'\x12' => RadioGroup
    b'\x13' => Slider
    b'\x14' => ProgressBar
    b'\x15' => Tab
    b'\x16' => TabList
    b'\x17' => ComboBox
    b'\x18' => Menu
    b'\x19' => MenuItem
    _ => raise ProtocolError::InvalidEnumTag(kind="A11yRole", tag=tag.to_int())
  }
}

///|
/// Accessibility semantics delta payload attached to retained nodes.
#derive(Eq, Debug)
pub(all) struct A11yProps {
  role : A11yRole?
  label : String?
  value : String?
  description : String?
  state_bits : UInt32?
}

///|
/// Construct an empty accessibility semantics delta.
pub fn A11yProps::empty() -> A11yProps {
  { role: None, label: None, value: None, description: None, state_bits: None, }
}

///|
/// Assistive technology action dispatched from OS accessibility bridges or tests into the engine.
#derive(Eq, Debug)
pub(all) enum A11yAction {
  Click
  Focus
  Blur
  SetValue(value~ : String)
  InsertText(text~ : String)
  SetTextSelection(anchor~ : Int32, focus~ : Int32)
  ScrollIntoView
  ScrollUp
  ScrollDown
  ScrollToIndex(index~ : Int32)
  ScrollPage(down~ : Bool)
  Expand
  Collapse
}

///|
/// Host-to-Guest event kinds.
#derive(Eq, Debug)
pub(all) enum EventKind {
  PointerDown
  PointerUp
  PointerMove
  Click
  Scroll
  KeyDown
  KeyUp
  TextInput
  ImeCommit
  FocusChange
  WindowResize
  LayoutChanged
  FileDrop
  PointerEnter
  PointerLeave
}

///|
/// Encode event kind to wire byte.
pub fn EventKind::to_byte(self : EventKind) -> Byte {
  match self {
    PointerDown => b'\x01'
    PointerUp => b'\x02'
    PointerMove => b'\x03'
    Click => b'\x04'
    Scroll => b'\x05'
    KeyDown => b'\x06'
    KeyUp => b'\x07'
    TextInput => b'\x08'
    ImeCommit => b'\x09'
    FocusChange => b'\x0A'
    WindowResize => b'\x0B'
    LayoutChanged => b'\x0C'
    FileDrop => b'\x0D'
    PointerEnter => b'\x0E'
    PointerLeave => b'\x0F'
  }
}

///|
/// Decode event kind from wire byte.
pub fn EventKind::from_byte(tag : Byte) -> EventKind raise ProtocolError {
  match tag {
    b'\x01' => PointerDown
    b'\x02' => PointerUp
    b'\x03' => PointerMove
    b'\x04' => Click
    b'\x05' => Scroll
    b'\x06' => KeyDown
    b'\x07' => KeyUp
    b'\x08' => TextInput
    b'\x09' => ImeCommit
    b'\x0A' => FocusChange
    b'\x0B' => WindowResize
    b'\x0C' => LayoutChanged
    b'\x0D' => FileDrop
    b'\x0E' => PointerEnter
    b'\x0F' => PointerLeave
    _ => raise ProtocolError::InvalidEnumTag(kind="EventKind", tag=tag.to_int())
  }
}

///|
/// RGBA8 clipboard image payload for rich paste / screenshot workflows.
#derive(Eq, Debug)
pub(all) struct ClipboardImage {
  width : Int32
  height : Int32
  rgba : Bytes
}

///|
/// Structured Host-to-Guest input/window event payload.
#derive(Eq, Debug)
pub(all) enum EventFrame {
  Pointer(
    kind~ : EventKind,
    x~ : Float,
    y~ : Float,
    local_x~ : Float,
    local_y~ : Float,
    button~ : Byte,
    modifiers~ : Byte,
  )
  Scroll(dx~ : Float, dy~ : Float, scroll_x~ : Float, scroll_y~ : Float)
  Key(kind~ : EventKind, key_code~ : UInt32, modifiers~ : Byte, repeat~ : Bool)
  Text(kind~ : EventKind, content~ : String)
  Focus(focused~ : Bool)
  WindowResize(width~ : Float, height~ : Float, scale_factor~ : Float)
  LayoutChanged(x~ : Float, y~ : Float, width~ : Float, height~ : Float)
  FileDrop(paths~ : Array[String], x~ : Float, y~ : Float)
}

///|
/// Wire batch header metadata.
#derive(Eq, Debug)
pub(all) struct BatchHeader {
  magic : UInt16
  version : Byte
  flags : Byte
  cmd_count : UInt32
}

///|
/// Decoded binary protocol command.
#derive(Eq, Debug)
pub(all) enum Command {
  CreateNode(
    id~ : NodeId,
    kind~ : NodeKind,
    flags~ : Byte,
    component_slot_id~ : UInt32,
  )
  RemoveNode(id~ : NodeId)
  InsertChild(parent~ : NodeId, child~ : NodeId, index~ : Int32)
  ReplaceSubtree(parent~ : NodeId, old_root~ : NodeId, new_root~ : NodeId)
  SetLayoutStyle(id~ : NodeId, style~ : LayoutStyle)
  SetVisualStyle(id~ : NodeId, style~ : VisualStyle)
  SetTransform(id~ : NodeId, transform~ : Transform2D)
  SetTransition(id~ : NodeId, prop_bits~ : UInt32, transition~ : Transition)
  SetTransformWithVelocity(
    id~ : NodeId,
    transform~ : Transform2D,
    vx~ : Float,
    vy~ : Float,
    delay_ms~ : Float,
  )
  SetText(id~ : NodeId, content~ : String)
  SetTextStyle(id~ : NodeId, style~ : TextStyle)
  SetImage(
    id~ : NodeId,
    image_id~ : UInt32,
    width~ : Int32,
    height~ : Int32,
    rgba~ : Bytes,
  )
  SetTextSelection(
    id~ : NodeId,
    caret~ : Int32,
    sel_start~ : Int32,
    sel_end~ : Int32,
  )
  SetSemantics(id~ : NodeId, props~ : A11yProps)
  SetEffectParams(
    id~ : NodeId,
    effect_id~ : UInt32,
    slot_offset~ : UInt16,
    values~ : Array[Float],
  )
  SetStreamingSurface(
    id~ : NodeId,
    surface_id~ : UInt32,
    width~ : Int32,
    height~ : Int32,
    filter~ : FilterMode,
  )
  SetExternalTexture(
    id~ : NodeId,
    handle~ : UInt64,
    generation~ : UInt64,
    width~ : Int32,
    height~ : Int32,
    opacity~ : Float,
  )
  BindEvent(id~ : NodeId, kind~ : EventKind, handler_id~ : HandlerId)
  MarkComponentBoundary(
    id~ : NodeId,
    component_id~ : String,
    instance_path~ : String,
  )
  SetTestId(id~ : NodeId, test_id~ : String)
  BeginTx(tx_id~ : UInt32)
  CommitTx(tx_id~ : UInt32)
}

///|
/// Typed protocol decoding / framing errors (never panic on malformed bytes).
#derive(Eq, Debug)
pub(all) suberror ProtocolError {
  InvalidMagic(actual~ : UInt16)
  UnsupportedVersion(version~ : Int32)
  UnknownOpcode(opcode~ : Int32)
  InvalidEnumTag(kind~ : String, tag~ : Int32)
  UnexpectedEof(needed~ : Int32, remaining~ : Int32)
  InvalidUtf8
  CountMismatch(expected~ : UInt32, actual~ : UInt32)
}
