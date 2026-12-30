///|
/// Clean node bitmask (no pending work).
pub const DIRTY_NONE : UInt32 = 0U

///|
/// Visual paint-only invalidation (background, opacity, border, radius).
pub const DIRTY_PAINT : UInt32 = 1U << 0

///|
/// 2D affine transform or scroll offset invalidation (skips layout).
pub const DIRTY_TRANSFORM : UInt32 = 1U << 1

///|
/// Text content or typography change (requires text shaping / measurement).
pub const DIRTY_TEXT : UInt32 = 1U << 2

///|
/// Geometry / box-model invalidation (requires layout pass).
pub const DIRTY_LAYOUT : UInt32 = 1U << 3

///|
/// Active render-thread animation track requiring per-frame integration.
pub const DIRTY_ANIMATION : UInt32 = 1U << 4

///|
/// Spatial hit-test index invalidation.
pub const DIRTY_HIT_TEST : UInt32 = 1U << 5

///|
/// Width-only text line-break invalidation (skips Tier-1 shaping).
pub const DIRTY_TEXT_WRAP : UInt32 = 1U << 6

///|
/// Scroll offset invalidation (translates child quads and updates clip without layout).
pub const DIRTY_SCROLL : UInt32 = 1U << 7

///|
/// Aggregate mask covering all invalidation bits.
pub const DIRTY_ALL : UInt32 = DIRTY_PAINT |
  DIRTY_TRANSFORM |
  DIRTY_TEXT |
  DIRTY_LAYOUT |
  DIRTY_ANIMATION |
  DIRTY_HIT_TEST |
  DIRTY_TEXT_WRAP |
  DIRTY_SCROLL

///|
/// Node flag indicating an externally size-constrained relayout boundary (`Px` width & height).
pub const NODE_FLAG_TIGHT : UInt32 = 1U << 0

///|
/// Node flag marking a slot queued for deferred end-of-frame retirement.
pub const NODE_FLAG_REMOVED : UInt32 = 1U << 1

///|
/// Internal flag indicating this tight boundary slot is already enqueued in `tight_dirty`.
const NODE_FLAG_IN_TIGHT_QUEUE : UInt32 = 1U << 2

///|
/// Node flag marking an editable text node with active caret/selection rendering.
pub const NODE_FLAG_EDITABLE_TEXT : UInt32 = 1U << 3

///|
/// Marks a fixed-size child inside a `Scroll` container whose inner layout/text measurement
/// was deferred while outside the visible viewport + overscan band.
pub const NODE_FLAG_OFFSCREEN_DEFERRED : UInt32 = 1U << 4

///|
/// Marks a node participating in automatic 120Hz FLIP layout-change animations (`animate_layout`).
pub const NODE_FLAG_ANIMATE_LAYOUT : UInt32 = 1U << 5

///|
/// Native engine-managed interaction state bits (updated in-engine without JS/V8 round-trips).
pub const INTER_NONE : Byte = b'\x00'

///|
pub const INTER_HOVER : Byte = b'\x01'

///|
pub const INTER_PRESSED : Byte = b'\x02'

///|
pub const INTER_FOCUSED : Byte = b'\x04'

///|
pub const INTER_DISABLED : Byte = b'\x08'
