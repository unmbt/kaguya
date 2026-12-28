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
/// Aggregate mask covering all invalidation bits.
pub const DIRTY_ALL : UInt32 = DIRTY_PAINT |
  DIRTY_TRANSFORM |
  DIRTY_TEXT |
  DIRTY_LAYOUT |
  DIRTY_ANIMATION |
  DIRTY_HIT_TEST
