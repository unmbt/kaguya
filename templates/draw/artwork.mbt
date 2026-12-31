///|
fn eval_cubic_pt(
  p0 : (Double, Double),
  p1 : (Double, Double),
  p2 : (Double, Double),
  p3 : (Double, Double),
  t : Double,
) -> (Double, Double) {
  let s = 1.0 - t
  let s2 = s * s
  let t2 = t * t
  let x = s2 * s * p0.0 +
    3.0 * s2 * t * p1.0 +
    3.0 * s * t2 * p2.0 +
    t2 * t * p3.0
  let y = s2 * s * p0.1 +
    3.0 * s2 * t * p1.1 +
    3.0 * s * t2 * p2.1 +
    t2 * t * p3.1
  (x, y)
}

///|
fn append_cubic_pts(
  out : Array[(Double, Double)],
  p0 : (Double, Double),
  p1 : (Double, Double),
  p2 : (Double, Double),
  p3 : (Double, Double),
  steps : Int32,
) -> Unit {
  for i in 1..<=steps {
    let t = i.to_double() / steps.to_double()
    out.push(eval_cubic_pt(p0, p1, p2, p3, t))
  }
}

///|
/// Stroke a sampled path onto a specific layer (used for seeding artwork without mutating undo stack).
fn draw_path_on_layer(
  eng : DrawEngine,
  layer : PaintLayer,
  tool : DrawTool,
  pts : Array[(Double, Double)],
  hex : String,
  base_size : Double,
  opacity~ : Double = 1.0,
  taper~ : Bool = true,
) -> Unit {
  if pts.length() < 2 {
    return
  }
  let rgb = parse_hex_rgb(hex)
  let n = pts.length()
  let pi = 3.141592653589793
  for i in 1..<n {
    let p0 = pts[i - 1]
    let p1 = pts[i]
    let t_mid = i.to_double() / (n - 1).to_double()
    let sz = if taper {
      base_size * (0.32 + 0.68 * @math.sin(pi * t_mid))
    } else {
      base_size
    }
    let dx0 = p0.0 + DOC_W.to_double() * 0.5
    let dy0 = p0.1 + DOC_H.to_double() * 0.5
    let dx1 = p1.0 + DOC_W.to_double() * 0.5
    let dy1 = p1.1 + DOC_H.to_double() * 0.5
    let dist = ((dx1 - dx0) * (dx1 - dx0) + (dy1 - dy0) * (dy1 - dy0)).sqrt()
    let step = clamp_d(sz * 0.25, 0.9, 6.0)
    let count = clamp_i32((dist / step).ceil().to_int(), 1, 96)
    for s in 0..<=count {
      let u = s.to_double() / count.to_double()
      let _ = eng.stamp_dab_layer(
        layer,
        tool,
        dx0 + (dx1 - dx0) * u,
        dy0 + (dy1 - dy0) * u,
        rgb,
        sz,
        opacity,
        0.85,
        0.55,
        0.65,
      )
    }
  }
  layer.stroke_count = layer.stroke_count + 1
}

///|
/// Seed the flagship opening artwork matching `draw.png`:
/// - Layer 1 ("Silhouette"): expressive pastel-lavender (`#E8DCF0`) organic hair/cloud silhouette
///   centered in the viewport at 61% zoom, complete with left hair-tuft wisps, rounded crown,
///   right ear bump, and flowing underside strands.
/// - Layer 2 ("Palette"): 5 stacked color test swatch dabs along the lower-left
///   (`#EAE6F2`, `#A06BFF`, `#7C6BA0`, `#2B2B30`, `#F2C6B0`) plus the subtle accent dot.
pub fn seed_reference_artwork(eng : DrawEngine) -> Unit {
  eng.layers.clear()
  let sil = PaintLayer::new("layer-1", "Silhouette")
  let pal = PaintLayer::new("layer-2", "Palette")
  eng.layers.push(sil)
  eng.layers.push(pal)
  eng.active_layer_id = "layer-2"
  eng.next_layer_seq = 3
  eng.camera.pan_x = 0.0
  eng.camera.pan_y = 0.0
  eng.camera.zoom = 0.61
  eng.bg_dirty = true

  // Build exact organic silhouette contour in world coords (DOC_W=1600, DOC_H=1200 -> y in [-600..600])
  // At 61% zoom on 1280x800, world y=-545 maps to screen y=67px (unclipped dome matching draw.png!)
  let pts : Array[(Double, Double)] = [(-410.0, -490.0)]
  // Top-left subtle tuft spike -> broad smooth domed crown
  append_cubic_pts(
    pts,
    (-410.0, -490.0),
    (-372.0, -522.0),
    (-368.0, -502.0),
    (-345.0, -498.0),
    8,
  )
  append_cubic_pts(
    pts,
    (-345.0, -498.0),
    (-175.0, -552.0),
    (75.0, -562.0),
    (272.0, -482.0),
    26,
  )
  // Upper-right descending curve toward ear/bump
  append_cubic_pts(
    pts,
    (265.0, -490.0),
    (440.0, -420.0),
    (548.0, -290.0),
    (546.0, -205.0),
    16,
  )
  // Right ear-like lobe bump
  append_cubic_pts(
    pts,
    (546.0, -205.0),
    (642.0, -228.0),
    (668.0, -175.0),
    (618.0, -45.0),
    14,
  )
  // Right cheek bulge curving down to lower-right chin/base
  append_cubic_pts(
    pts,
    (618.0, -45.0),
    (658.0, 68.0),
    (605.0, 215.0),
    (465.0, 255.0),
    18,
  )
  // Bottom right rounded sweep & slight notch
  append_cubic_pts(
    pts,
    (465.0, 255.0),
    (385.0, 272.0),
    (335.0, 222.0),
    (295.0, 220.0),
    12,
  )
  // Mid-bottom gentle tail dip
  append_cubic_pts(
    pts,
    (295.0, 220.0),
    (215.0, 272.0),
    (115.0, 295.0),
    (55.0, 305.0),
    14,
  )
  append_cubic_pts(
    pts,
    (55.0, 305.0),
    (35.0, 305.0),
    (55.0, 265.0),
    (80.0, 240.0),
    8,
  )
  // Flat-soft center bottom
  append_cubic_pts(
    pts,
    (80.0, 240.0),
    (-25.0, 265.0),
    (-145.0, 255.0),
    (-215.0, 218.0),
    14,
  )
  // Lower-left long wisp strand #3 (inner)
  append_cubic_pts(
    pts,
    (-215.0, 218.0),
    (-270.0, 270.0),
    (-355.0, 285.0),
    (-400.0, 315.0),
    12,
  )
  append_cubic_pts(
    pts,
    (-400.0, 315.0),
    (-345.0, 260.0),
    (-292.0, 220.0),
    (-245.0, 145.0),
    12,
  )
  // Lower-left prominent wisp strand #2 (longest!)
  append_cubic_pts(
    pts,
    (-245.0, 145.0),
    (-355.0, 215.0),
    (-465.0, 280.0),
    (-535.0, 295.0),
    14,
  )
  append_cubic_pts(
    pts,
    (-535.0, 295.0),
    (-495.0, 225.0),
    (-430.0, 155.0),
    (-365.0, 105.0),
    12,
  )
  // Notch then wisp strand #1 (upper lower-left)
  append_cubic_pts(
    pts,
    (-365.0, 105.0),
    (-405.0, 88.0),
    (-440.0, 95.0),
    (-485.0, 125.0),
    10,
  )
  append_cubic_pts(
    pts,
    (-485.0, 125.0),
    (-545.0, 175.0),
    (-575.0, 170.0),
    (-555.0, 130.0),
    10,
  )
  append_cubic_pts(
    pts,
    (-555.0, 130.0),
    (-530.0, 88.0),
    (-510.0, 72.0),
    (-490.0, 58.0),
    8,
  )
  // Left lower cheek rounding up to mid-left
  append_cubic_pts(
    pts,
    (-490.0, 58.0),
    (-590.0, 35.0),
    (-642.0, -5.0),
    (-645.0, -88.0),
    14,
  )
  // Left outer bulge up toward the side-tuft notch
  append_cubic_pts(
    pts,
    (-645.0, -88.0),
    (-670.0, -155.0),
    (-625.0, -245.0),
    (-558.0, -325.0),
    14,
  )
  // Side hair tuft spike on upper-left
  append_cubic_pts(
    pts,
    (-558.0, -325.0),
    (-592.0, -305.0),
    (-630.0, -278.0),
    (-638.0, -275.0),
    8,
  )
  append_cubic_pts(
    pts,
    (-638.0, -275.0),
    (-570.0, -370.0),
    (-495.0, -455.0),
    (-420.0, -490.0),
    14,
  )

  let lavender = parse_hex_rgb("#E8DCF0")
  let _ = eng.fill_polygon_layer(sil, pts, lavender, 1.0)
  // Soft anti-aliased edge pass around contour so edges look silky smooth
  draw_path_on_layer(
    eng,
    sil,
    DrawTool::Brush,
    pts,
    "#E8DCF0",
    6.5,
    opacity=1.0,
    taper=false,
  )
  sil.stroke_count = 1

  // Layer 2: 5 color test swatch dots along the lower-left (matching draw.png!)
  let swatches : Array[(Double, Double, String, Double)] = [
    (-635.0, 42.0, "#EAE6F2", 34.0),
    (-632.0, 86.0, "#A06BFF", 44.0),
    (-630.0, 128.0, "#7C6BA0", 42.0),
    (-626.0, 174.0, "#2B2B30", 50.0),
    (-632.0, 268.0, "#F2C6B0", 44.0),
  ]
  for sw in swatches {
    let rgb = parse_hex_rgb(sw.2)
    let _ = eng.stamp_dab_layer(
      pal,
      DrawTool::Pen,
      sw.0 + DOC_W.to_double() * 0.5,
      sw.1 + DOC_H.to_double() * 0.5,
      rgb,
      sw.3,
      1.0,
      0.92,
      0.55,
      0.65,
    )
  }
  // Tiny subtle reference dot near lower-right bottom
  let _ = eng.stamp_dab_layer(
    pal,
    DrawTool::Pen,
    252.0 + DOC_W.to_double() * 0.5,
    285.0 + DOC_H.to_double() * 0.5,
    parse_hex_rgb("#8C8B94"),
    9.0,
    0.85,
    0.9,
    0.55,
    0.65,
  )
  pal.stroke_count = 6

  eng.undo_stack.clear()
  eng.redo_stack.clear()
  eng.rebuild_bg_cache()
  eng.composite_full()
}

///|
/// Seed the 3-layer California Poppy botanical study ported from `skathi-draw/src/sample.ts`.
pub fn seed_poppy_study(eng : DrawEngine) -> Unit {
  let before_layers = eng.clone_all_layers()
  let before_active = eng.active_layer_id
  eng.layers.clear()
  let stems = PaintLayer::new("stems", "Stems & foliage")
  let petals = PaintLayer::new("pigment", "Petal washes")
  let ink = PaintLayer::new("ink", "Fine details")
  eng.layers.push(stems)
  eng.layers.push(petals)
  eng.layers.push(ink)
  eng.active_layer_id = "ink"
  eng.next_layer_seq = 4
  eng.camera.pan_x = 0.0
  eng.camera.pan_y = 0.0
  eng.camera.zoom = 0.72
  eng.bg_dirty = true

  let cx = 720.0
  let cy = 500.0
  let pi = 3.141592653589793
  let green = "#50745E"
  let jade = "#89A17B"
  let deep = "#456453"

  let stroke_curve = fn(
    layer : PaintLayer,
    p0 : (Double, Double),
    p1 : (Double, Double),
    p2 : (Double, Double),
    p3 : (Double, Double),
    color : String,
    width : Double,
  ) -> Unit {
    let pts : Array[(Double, Double)] = []
    for i in 0..<=20 {
      let t = i.to_double() / 20.0
      let (x, y) = eval_cubic_pt(p0, p1, p2, p3, t)
      pts.push((x - cx, y - cy))
    }
    draw_path_on_layer(eng, layer, DrawTool::Pen, pts, color, width)
  }

  let draw_stem = fn(
    p0 : (Double, Double),
    p1 : (Double, Double),
    p2 : (Double, Double),
    p3 : (Double, Double),
    width : Double,
  ) -> Unit {
    stroke_curve(stems, p0, p1, p2, p3, green, width)
    let hi : Array[(Double, Double)] = []
    for i in 0..<=16 {
      let t = i.to_double() / 16.0
      let (x, y) = eval_cubic_pt(p0, p1, p2, p3, t)
      hi.push((x - width * 0.22 - cx, y - cy))
    }
    draw_path_on_layer(eng, stems, DrawTool::Pen, hi, jade, width * 0.28)
  }

  draw_stem(
    (641.0, 864.0),
    (707.0, 676.0),
    (704.0, 482.0),
    (650.0, 312.0),
    11.0,
  )
  draw_stem((646.0, 861.0), (704.0, 708.0), (862.0, 637.0), (929.0, 484.0), 8.0)
  draw_stem((661.0, 804.0), (658.0, 722.0), (503.0, 657.0), (462.0, 536.0), 7.0)
  draw_stem((650.0, 834.0), (710.0, 680.0), (764.0, 452.0), (861.0, 293.0), 5.0)

  let draw_frond = fn(
    p0 : (Double, Double),
    p1 : (Double, Double),
    p2 : (Double, Double),
    p3 : (Double, Double),
    size : Double,
    flip : Double,
  ) -> Unit {
    stroke_curve(stems, p0, p1, p2, p3, green, 3.8)
    for i in 1..<=6 {
      let t = i.to_double() / 7.0
      let (x, y) = eval_cubic_pt(p0, p1, p2, p3, t)
      let len = (1.0 - t * 0.62) * size
      for side in [-1.0, 1.0] {
        let dx = (flip * 0.4 + side * 0.78) * len
        let ey = y - len * (if side == flip { 0.47 } else { 0.94 })
        let col = if side == flip { green } else { jade }
        stroke_curve(
          stems,
          (x, y),
          (x + dx * 0.34, y - 3.0),
          (x + dx * 0.78, ey + 9.0),
          (x + dx, ey),
          col,
          5.0,
        )
      }
    }
  }
  draw_frond(
    (671.0, 769.0),
    (632.0, 726.0),
    (539.0, 726.0),
    (493.0, 674.0),
    61.0,
    -1.0,
  )
  draw_frond(
    (686.0, 695.0),
    (724.0, 664.0),
    (738.0, 627.0),
    (785.0, 594.0),
    52.0,
    1.0,
  )
  draw_frond(
    (691.0, 597.0),
    (633.0, 574.0),
    (629.0, 526.0),
    (589.0, 489.0),
    44.0,
    -1.0,
  )
  draw_frond(
    (811.0, 636.0),
    (853.0, 626.0),
    (897.0, 643.0),
    (944.0, 596.0),
    47.0,
    1.0,
  )

  // Buds
  let draw_bud = fn(
    bx : Double,
    by : Double,
    angle : Double,
    s : Double,
  ) -> Unit {
    let pts : Array[(Double, Double)] = []
    for i in 0..<=16 {
      let t = i.to_double() / 16.0
      let x = bx + @math.sin(angle) * t * 67.0 * s + @math.sin(t * pi) * 4.0
      let y = by - @math.cos(angle) * t * 67.0 * s
      pts.push((x - cx, y - cy))
    }
    draw_path_on_layer(eng, stems, DrawTool::Brush, pts, deep, s * 18.0)
  }
  draw_bud(861.0, 293.0, 0.58, 1.0)
  draw_bud(913.0, 304.0, 2.65, 0.55)

  // Three California poppy blooms
  let draw_flower = fn(
    fx : Double,
    fy : Double,
    scale : Double,
    tilt : Double,
    open : Double,
  ) -> Unit {
    let ct = @math.cos(tilt)
    let st = @math.sin(tilt)
    let xform = fn(u : Double, v : Double) -> (Double, Double) {
      (fx + scale * (u * ct - v * st) - cx, fy + scale * (u * st + v * ct) - cy)
    }
    let palettes : Array[Array[String]] = [
      ["#C25239", "#DA6743", "#E98551", "#F0A763"],
      ["#D96740", "#F18B48", "#F4A552", "#F6BC74"],
      ["#BB4837", "#DB6040", "#EC7A48", "#F49A5C"],
      ["#D85C38", "#ED8043", "#F2A253", "#F7B969"],
    ]
    let draw_petal = fn(
      a : Double,
      length : Double,
      breadth : Double,
      bend : Double,
      ox : Double,
      oy : Double,
      hues : Array[String],
    ) -> Unit {
      let ca = @math.cos(a)
      let sa = @math.sin(a)
      let contour = fn(t : Double, lane : Double) -> (Double, Double) {
        let wave = @math.sin(pi * t)
        let fan = @math.pow(if wave > 0.0 { wave } else { 0.0 }, 0.52) *
          (0.5 + 0.72 * t)
        let along = length * t + 4.0 * wave * @math.sin(lane * 4.0 + t * 2.0)
        let across = bend * @math.sin(t * pi * 0.87) + breadth * lane * fan
        xform(ox + ca * along - sa * across, oy + sa * along + ca * across)
      }
      for i in 0..<=8 {
        let lane = (i - 4).to_double() / 4.0
        let shade = if i < 2 {
          0
        } else if i < 4 {
          1
        } else if i < 7 {
          2
        } else {
          3
        }
        let pts : Array[(Double, Double)] = []
        for k in 0..<=14 {
          pts.push(contour(k.to_double() / 14.0, lane))
        }
        draw_path_on_layer(
          eng,
          petals,
          DrawTool::Brush,
          pts,
          hues[shade],
          scale * breadth * 0.52,
          opacity=0.92,
        )
      }
    }
    draw_petal(-2.18, 143.0, 58.0, -23.0, -7.0, 3.0, palettes[0])
    draw_petal(-1.47, 164.0, 63.0, -7.0, -1.0, -7.0, palettes[1])
    draw_petal(-0.61, 151.0, 63.0, 10.0, 7.0, -4.0, palettes[2])
    draw_petal(-2.75, 142.0, 56.0, -13.0, -9.0, 4.0, palettes[1])
    // Stamens
    for i in 0..<22 {
      let a = -pi * 0.95 + pi * 0.9 * (i.to_double() / 21.0)
      let r = 18.0 + 13.0 * (0.5 + @math.sin(i.to_double() * 19.2) * 0.5)
      let o = xform(-3.0 + i.to_double() * 0.45, 0.0)
      let p = xform(@math.cos(a) * r, @math.sin(a) * r * open - 6.0)
      draw_path_on_layer(
        eng,
        ink,
        DrawTool::Pen,
        [o, p],
        "#9F6030",
        scale * 2.2,
        taper=false,
      )
      let tip_col = if i % 4 != 0 { "#D59B38" } else { "#ECB94D" }
      let _ = eng.stamp_dab_layer(
        ink,
        DrawTool::Pen,
        p.0 + DOC_W.to_double() * 0.5,
        p.1 + DOC_H.to_double() * 0.5,
        parse_hex_rgb(tip_col),
        scale * 5.0,
        1.0,
        0.9,
        0.55,
        0.65,
      )
    }
    draw_petal(0.07 + open * 0.12, 116.0, 35.0, -19.0, 0.0, 9.0, palettes[3])
    draw_petal(-2.92, 97.0, 29.0, -15.0, -4.0, 12.0, palettes[2])
  }

  draw_flower(650.0, 312.0, 1.24, -0.1, 1.0)
  draw_flower(929.0, 484.0, 0.82, 0.54, 0.78)
  draw_flower(462.0, 536.0, 0.64, -0.59, 0.66)

  eng.push_undo(
    UndoEntry::FullLayers(
      before_layers~,
      before_active~,
      after_layers=eng.clone_all_layers(),
      after_active="ink",
    ),
  )
  eng.rebuild_bg_cache()
  eng.composite_full()
}
