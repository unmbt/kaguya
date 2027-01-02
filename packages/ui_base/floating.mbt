///|
/// Phase 15A: Floating Anchor & Viewport Collision Engine (`flip` / `shift` /
/// scroll-follow) powered by Phase 13's `@ui_dsl.use_node_rect`.

///|
#derive(Eq, Debug)
pub(all) enum FloatingPlacement {
  Top
  TopStart
  TopEnd
  Bottom
  BottomStart
  BottomEnd
  Left
  LeftStart
  LeftEnd
  Right
  RightStart
  RightEnd
}

///|
#derive(Eq, Debug)
pub(all) struct FloatingPosition {
  x : Float
  y : Float
  placement : FloatingPlacement
  flipped : Bool
  shifted : Bool
}

///|
fn flip_placement(p : FloatingPlacement) -> FloatingPlacement {
  match p {
    Top => Bottom
    TopStart => BottomStart
    TopEnd => BottomEnd
    Bottom => Top
    BottomStart => TopStart
    BottomEnd => TopEnd
    Left => Right
    LeftStart => RightStart
    LeftEnd => RightEnd
    Right => Left
    RightStart => LeftStart
    RightEnd => LeftEnd
  }
}

///|
fn raw_coords_for(
  anchor : @ui_dsl.NodeRect,
  fw : Float,
  fh : Float,
  placement : FloatingPlacement,
  offset : Float,
  overlap~ : Bool = false,
) -> (Float, Float) {
  let center_x = anchor.x + (anchor.width - fw) * 0.5
  let center_y = anchor.y + (anchor.height - fh) * 0.5
  let end_x = anchor.x + anchor.width - fw
  let end_y = anchor.y + anchor.height - fh
  if overlap {
    match placement {
      Top => (center_x, anchor.y)
      TopStart => (anchor.x, anchor.y)
      TopEnd => (end_x, anchor.y)
      Bottom => (center_x, end_y)
      BottomStart => (anchor.x, end_y)
      BottomEnd => (end_x, end_y)
      Left => (anchor.x, center_y)
      LeftStart => (anchor.x, anchor.y)
      LeftEnd => (anchor.x, end_y)
      Right => (end_x, center_y)
      RightStart => (end_x, anchor.y)
      RightEnd => (end_x, end_y)
    }
  } else {
    match placement {
      Top => (center_x, anchor.y - fh - offset)
      TopStart => (anchor.x, anchor.y - fh - offset)
      TopEnd => (end_x, anchor.y - fh - offset)
      Bottom => (center_x, anchor.y + anchor.height + offset)
      BottomStart => (anchor.x, anchor.y + anchor.height + offset)
      BottomEnd => (end_x, anchor.y + anchor.height + offset)
      Left => (anchor.x - fw - offset, center_y)
      LeftStart => (anchor.x - fw - offset, anchor.y)
      LeftEnd => (anchor.x - fw - offset, end_y)
      Right => (anchor.x + anchor.width + offset, center_y)
      RightStart => (anchor.x + anchor.width + offset, anchor.y)
      RightEnd => (anchor.x + anchor.width + offset, end_y)
    }
  }
}

///|
fn clamp_arrow_coord(v : Float, lo : Float, hi : Float) -> Float {
  if hi < lo {
    lo
  } else if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
/// Computes the local `(arrow_x, arrow_y)` coordinate (top-left of the rotated
/// arrow square inside the popover's `[0..pop_w, 0..pop_h]` coordinate space)
/// so the arrow points cleanly at the anchor trigger even when viewport-shifted.
pub fn compute_floating_arrow(
  placement : FloatingPlacement,
  anchor : @ui_dsl.NodeRect,
  pop_x : Float,
  pop_y : Float,
  pop_w : Float,
  pop_h : Float,
  arrow_size~ : Float = 10.0,
  edge_padding~ : Float = 10.0,
) -> (Float, Float) {
  let half = arrow_size * (0.5 : Float)
  let max_x = pop_w - edge_padding - arrow_size
  let max_y = pop_h - edge_padding - arrow_size
  let anchor_cx = anchor.x + anchor.width * (0.5 : Float)
  let anchor_cy = anchor.y + anchor.height * (0.5 : Float)
  let start_inset_x : Float = {
    let half_a = anchor.width * (0.5 : Float)
    if anchor.width > (0.0 : Float) && half_a < (18.0 : Float) {
      half_a
    } else {
      (16.0 : Float)
    }
  }
  let start_inset_y : Float = {
    let half_a = anchor.height * (0.5 : Float)
    if anchor.height > (0.0 : Float) && half_a < (18.0 : Float) {
      half_a
    } else {
      (14.0 : Float)
    }
  }
  match placement {
    Top | Bottom => {
      let target = if anchor.width > (0.0 : Float) {
        anchor_cx - pop_x - half
      } else {
        pop_w * (0.5 : Float) - half
      }
      (clamp_arrow_coord(target, edge_padding, max_x), (0.0 : Float))
    }
    TopStart | BottomStart => {
      let target = if anchor.width > (0.0 : Float) {
        anchor.x + start_inset_x - pop_x - half
      } else {
        edge_padding
      }
      (clamp_arrow_coord(target, edge_padding, max_x), (0.0 : Float))
    }
    TopEnd | BottomEnd => {
      let target = if anchor.width > (0.0 : Float) {
        anchor.x + anchor.width - start_inset_x - pop_x - half
      } else {
        max_x
      }
      (clamp_arrow_coord(target, edge_padding, max_x), (0.0 : Float))
    }
    Left | Right => {
      let target = if anchor.height > (0.0 : Float) {
        anchor_cy - pop_y - half
      } else {
        pop_h * (0.5 : Float) - half
      }
      ((0.0 : Float), clamp_arrow_coord(target, edge_padding, max_y))
    }
    LeftStart | RightStart => {
      let target = if anchor.height > (0.0 : Float) {
        anchor.y + start_inset_y - pop_y - half
      } else {
        edge_padding
      }
      ((0.0 : Float), clamp_arrow_coord(target, edge_padding, max_y))
    }
    LeftEnd | RightEnd => {
      let target = if anchor.height > (0.0 : Float) {
        anchor.y + anchor.height - start_inset_y - pop_y - half
      } else {
        max_y
      }
      ((0.0 : Float), clamp_arrow_coord(target, edge_padding, max_y))
    }
  }
}

///|
fn overflows_primary(
  x : Float,
  y : Float,
  fw : Float,
  fh : Float,
  vw : Float,
  vh : Float,
  padding : Float,
  placement : FloatingPlacement,
) -> Bool {
  match placement {
    Top | TopStart | TopEnd => y < padding
    Bottom | BottomStart | BottomEnd => y + fh > vh - padding
    Left | LeftStart | LeftEnd => x < padding
    Right | RightStart | RightEnd => x + fw > vw - padding
  }
}

///|
/// Computes collision-aware floating coordinates relative to `anchor` within
/// `[padding, viewport - padding]`, applying `flip` and `shift` middleware.
pub fn compute_floating_position(
  anchor~ : @ui_dsl.NodeRect,
  floating_width~ : Float,
  floating_height~ : Float,
  viewport_width~ : Float,
  viewport_height~ : Float,
  placement~ : FloatingPlacement = FloatingPlacement::BottomStart,
  offset~ : Float = 6.0,
  padding~ : Float = 8.0,
  flip~ : Bool = true,
  shift~ : Bool = true,
  overlap~ : Bool = false,
) -> FloatingPosition {
  let mut active_placement = placement
  let (rx, ry) = raw_coords_for(
    anchor,
    floating_width,
    floating_height,
    active_placement,
    offset,
    overlap~,
  )
  let mut x = rx
  let mut y = ry
  let mut did_flip = false
  if !overlap &&
    flip &&
    overflows_primary(
      x, y, floating_width, floating_height, viewport_width, viewport_height, padding,
      active_placement,
    ) {
    let opposite = flip_placement(active_placement)
    let (fx, fy) = raw_coords_for(
      anchor,
      floating_width,
      floating_height,
      opposite,
      offset,
      overlap~,
    )
    if !overflows_primary(
        fx, fy, floating_width, floating_height, viewport_width, viewport_height,
        padding, opposite,
      ) {
      x = fx
      y = fy
      active_placement = opposite
      did_flip = true
    }
  }
  let mut did_shift = false
  if shift {
    let max_x = viewport_width - padding - floating_width
    let max_y = viewport_height - padding - floating_height
    let clamped_x = if max_x < padding {
      padding
    } else if x < padding {
      padding
    } else if x > max_x {
      max_x
    } else {
      x
    }
    let clamped_y = if max_y < padding {
      padding
    } else if y < padding {
      padding
    } else if y > max_y {
      max_y
    } else {
      y
    }
    if clamped_x != x || clamped_y != y {
      x = clamped_x
      y = clamped_y
      did_shift = true
    }
  }
  { x, y, placement: active_placement, flipped: did_flip, shifted: did_shift, }
}

///|
/// Reactively tracks an anchor node's live `NodeRect` (via `use_node_rect`) and
/// computes its collision-adjusted floating position whenever layout or scroll
/// changes.
pub fn use_floating_anchor(
  anchor : @ui_dsl.Node,
  floating_width~ : Float,
  floating_height~ : Float,
  viewport_width~ : Float = 1280.0,
  viewport_height~ : Float = 720.0,
  placement~ : FloatingPlacement = FloatingPlacement::BottomStart,
  offset~ : Float = 6.0,
  padding~ : Float = 8.0,
  flip~ : Bool = true,
  shift~ : Bool = true,
) -> @ui_reactive.Memo[FloatingPosition] {
  let rect_sig = @ui_dsl.use_node_rect(anchor)
  @ui_reactive.use_memo(fn() {
    compute_floating_position(
      anchor=rect_sig.get(),
      floating_width~,
      floating_height~,
      viewport_width~,
      viewport_height~,
      placement~,
      offset~,
      padding~,
      flip~,
      shift~,
    )
  })
}
