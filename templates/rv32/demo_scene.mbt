///|
/// Rich 320x200 Doom-inspired industrial corridor + classic 32px bottom HUD
/// framebuffer renderer driven directly by the live RV32IM guest RAM state.

///|
fn clamp_byte(v : Int32) -> Byte {
  if v < 0 {
    b'\x00'
  } else if v > 255 {
    b'\xff'
  } else {
    v.to_byte()
  }
}

///|
fn set_px(
  rgba : FixedArray[Byte],
  x : Int32,
  y : Int32,
  r : Int32,
  g : Int32,
  b : Int32,
) -> Unit {
  if x < 0 || x >= FB_WIDTH || y < 0 || y >= FB_HEIGHT {
    return
  }
  let idx = (y * FB_WIDTH + x) * 4
  rgba[idx] = clamp_byte(r)
  rgba[idx + 1] = clamp_byte(g)
  rgba[idx + 2] = clamp_byte(b)
  rgba[idx + 3] = b'\xff'
}

///|
fn blend_px(
  rgba : FixedArray[Byte],
  x : Int32,
  y : Int32,
  r : Int32,
  g : Int32,
  b : Int32,
  alpha_256 : Int32,
) -> Unit {
  if x < 0 || x >= FB_WIDTH || y < 0 || y >= FB_HEIGHT {
    return
  }
  let idx = (y * FB_WIDTH + x) * 4
  let inv = 256 - alpha_256
  let nr = (rgba[idx].to_int() * inv + r * alpha_256) >> 8
  let ng = (rgba[idx + 1].to_int() * inv + g * alpha_256) >> 8
  let nb = (rgba[idx + 2].to_int() * inv + b * alpha_256) >> 8
  rgba[idx] = clamp_byte(nr)
  rgba[idx + 1] = clamp_byte(ng)
  rgba[idx + 2] = clamp_byte(nb)
  rgba[idx + 3] = b'\xff'
}

///|
fn fill_rect(
  rgba : FixedArray[Byte],
  x0 : Int32,
  y0 : Int32,
  w : Int32,
  h : Int32,
  r : Int32,
  g : Int32,
  b : Int32,
) -> Unit {
  for y in y0..<(y0 + h) {
    for x in x0..<(x0 + w) {
      set_px(rgba, x, y, r, g, b)
    }
  }
}

///|
fn hash2(x : Int32, y : Int32) -> Int32 {
  let mut h = x * 374761393 + y * 668265263
  h = (h ^ (h >> 13)) * 1274126177
  (h ^ (h >> 16)) & 0xff
}

///|
/// Draw a 3D perspective industrial hangar corridor matching `rv32.png`
/// driven by live guest RAM (`px`, `py`, `yaw`, `bob`, `muzzle`, `door_open`).
fn render_corridor_3d(
  rgba : FixedArray[Byte],
  px_fp : Int32,
  py_fp : Int32,
  yaw_fp : Int32,
  bob_fp : Int32,
  muzzle : Int32,
  door_open : Int32,
) -> Unit {
  let view_h = 168
  let half_w = 160.0
  let yaw = yaw_fp.to_double() / 65536.0
  let cam_x = px_fp.to_double() / 65536.0
  let cam_z = py_fp.to_double() / 65536.0
  let bob_y = @math.sin(bob_fp.to_double() * 0.12) * 2.4
  let horizon = 84.0 + bob_y
  let flash_boost = if muzzle > 0 { muzzle * 11 } else { 0 }

  // Vanishing point shifts horizontally with yaw and lateral camera position
  let vp_x = half_w - yaw * 240.0 - cam_x * 65.0
  let depth_shift = cam_z * 3.2 % 4.0

  // Step 1: Sky / overhanging concrete slab / perspective grated floor + side walls
  for y in 0..<view_h {
    let dy = y.to_double() - horizon
    for x in 0..<FB_WIDTH {
      let dx = x.to_double() - vp_x
      let mut r = 8
      let mut g = 14
      let mut b = 46

      // Determine whether pixel hits left wall, right wall, floor, overhang slab, or sky
      let wall_left_slope = -1.75
      let wall_right_slope = 1.75
      let rx = if dy.abs() < 0.5 { dx * 2.0 } else { dx / dy.abs() }

      if dy >= 0.0 {
        // Below horizon: floor or lower side walls
        let floor_z = 38.0 / (dy + 1.4)
        let wx = dx * floor_z / 115.0 + cam_x * 0.8
        let wz = floor_z + cam_z * 1.4

        if wx < -1.45 {
          // Left corridor wall (darker shadowed industrial tech crates & recessed bay)
          let raw_d = (1.45 + cam_x * 0.8) *
            115.0 /
            (if dx < -1.0 { -dx } else { 1.0 })
          let wall_d = if raw_d < 0.0 { 0.0 } else { raw_d }
          let fog = 1.0 / (1.0 + wall_d * 0.24)
          let u = ((wall_d + cam_z * 1.4) * 24.0).to_int()
          let v = (dy / (1.0 + wall_d * 0.04) * 2.0).to_int()
          let seam = if (u & 15) == 0 || (v & 11) == 0 { -12 } else { 0 }
          let crate = if (u & 31) < 12 && y > 62 && y < 128 { 14 } else { 0 }
          let grain = (hash2(u >> 1, v >> 1) & 11) - 5
          r = ((54 + crate + seam + grain).to_double() * fog).to_int()
          g = ((48 + crate + seam + grain).to_double() * fog).to_int()
          b = ((40 + crate / 2 + seam + grain).to_double() * fog).to_int()
        } else if wx > 1.45 {
          // Right corridor wall (dark metal + sleek vertical mullion glass bay!)
          let wall_d = (1.45 - cam_x * 0.8) *
            115.0 /
            (if dx > 1.0 { dx } else { 1.0 })
          let fog = 1.0 / (1.0 + wall_d * 0.24)
          let u = ((wall_d + cam_z * 1.4) * 38.0).to_int()
          let v = (dy * 1.9).to_int()
          let in_window = wall_d > 1.0 && wall_d < 5.5 && y > 64 && y < 102
          if in_window {
            let mullion = u % 7 < 2 || v % 14 < 2
            if mullion {
              r = (114.0 * fog).to_int()
              g = (118.0 * fog).to_int()
              b = (124.0 * fog).to_int()
            } else {
              r = (12.0 * fog).to_int()
              g = (15.0 * fog).to_int()
              b = (24.0 * fog).to_int()
            }
          } else {
            let rib = if (u & 7) == 0 { -9 } else { 0 }
            let grain = (hash2(u >> 1, v >> 1) & 11) - 5
            r = ((46 + rib + grain).to_double() * fog).to_int()
            g = ((47 + rib + grain).to_double() * fog).to_int()
            b = ((50 + rib + grain).to_double() * fog).to_int()
          }
        } else {
          // Fine dark grated industrial metal floor with atmospheric perspective
          let fog = 1.0 / (1.0 + floor_z * 0.30)
          let gx = ((wx + 8.0) * 30.0).to_int()
          let gz = ((wz + depth_shift + 8.0) * 30.0).to_int()
          let rib = if ((gx + gz) & 3) == 0 {
            9
          } else if ((gx - gz) & 3) == 0 {
            5
          } else {
            -5
          }
          let tile_seam = if (gx & 31) == 0 || (gz & 31) == 0 { -7 } else { 0 }
          let noise = (hash2(gx, gz) & 7) - 3
          let base = 44 + rib + tile_seam + noise
          r = (base.to_double() * fog).to_int()
          g = ((base + 1).to_double() * fog).to_int()
          b = ((base + 2).to_double() * fog).to_int()
        }
      } else {
        // Above horizon: nocturnal navy sky + overhanging left-to-center concrete roof slab + upper walls
        let ceil_z = 38.0 / (-dy + 1.4)
        let wx = dx * ceil_z / 115.0 + cam_x * 0.8
        let wz = ceil_z + cam_z * 1.4

        if rx < wall_left_slope && dy > -68.0 {
          // Upper left wall (dark shadowed ribbed industrial cladding)
          let raw_d = (1.45 + cam_x * 0.8) *
            115.0 /
            (if dx < -1.0 { -dx } else { 1.0 })
          let wall_d = if raw_d < 0.0 { 0.0 } else { raw_d }
          let fog = 1.0 / (1.0 + wall_d * 0.24)
          let u = ((wall_d + cam_z * 1.4) * 24.0).to_int()
          let v = (-dy * 1.8).to_int()
          let rib = if (u & 15) < 3 { -12 } else { 0 }
          let grain = (hash2(u >> 1, v >> 1) & 11) - 5
          r = ((52 + rib + grain).to_double() * fog).to_int()
          g = ((46 + rib + grain).to_double() * fog).to_int()
          b = ((39 + rib + grain).to_double() * fog).to_int()
        } else if rx > wall_right_slope && dy > -56.0 {
          // Upper right wall with slanted roofline and fine vertical window mullions
          let wall_d = (1.45 - cam_x * 0.8) *
            115.0 /
            (if dx > 1.0 { dx } else { 1.0 })
          let fog = 1.0 / (1.0 + wall_d * 0.24)
          let u = ((wall_d + cam_z * 1.4) * 38.0).to_int()
          let v = (-dy * 1.9).to_int()
          let in_window = wall_d > 1.0 && wall_d < 5.2 && y > 58
          if in_window {
            let mullion = u % 7 < 2 || v % 14 < 2
            if mullion {
              r = (112.0 * fog).to_int()
              g = (116.0 * fog).to_int()
              b = (122.0 * fog).to_int()
            } else {
              r = (10.0 * fog).to_int()
              g = (14.0 * fog).to_int()
              b = (22.0 * fog).to_int()
            }
          } else {
            let rib = if (u & 7) == 0 { -9 } else { 0 }
            let grain = (hash2(u >> 1, v >> 1) & 11) - 5
            r = ((44 + rib + grain).to_double() * fog).to_int()
            g = ((45 + rib + grain).to_double() * fog).to_int()
            b = ((48 + rib + grain).to_double() * fog).to_int()
          }
        } else if wx < 0.35 && ceil_z > 0.65 && ceil_z < 3.6 {
          // Iconic overhanging concrete ceiling slab from left to center
          let fog = 1.0 / (1.0 + ceil_z * 0.24)
          let gx = ((wx + 6.0) * 16.0).to_int()
          let gz = ((wz + 6.0) * 16.0).to_int()
          let edge = if wx > 0.28 || ceil_z > 3.35 { -16 } else { 0 }
          let seam = if (gx & 15) == 0 || (gz & 15) == 0 { -7 } else { 0 }
          let grain = (hash2(gx, gz) & 7) - 3
          let c = ((62 + edge + seam + grain).to_double() * fog).to_int()
          r = c
          g = c + 2
          b = c + 4
        } else {
          // Deep nocturnal navy sky gradient with subtle horizon mist
          let t = y.to_double() / 84.0
          r = 5 + (t * 6.0).to_int()
          g = 10 + (t * 12.0).to_int()
          b = 38 + (t * 32.0).to_int()
        }
      }

      if flash_boost > 0 {
        r = r + flash_boost
        g = g + flash_boost * 3 / 4
        b = b + flash_boost / 3
      }
      set_px(rgba, x, y, r, g, b)
    }
  }

  // Step 2: Central distant alcove, lit industrial panels & yellow-black hazard step
  let center_x = vp_x.to_int()
  let step_y = horizon.to_int() + 4
  let plat_w = 104
  let plat_x0 = center_x - plat_w / 2

  // Distant grey industrial bulkhead & recessed doorway (responds to Space `door_open`!)
  let door_lift = door_open / 3
  for y in (step_y - 26)..<step_y {
    for x in (plat_x0 - 8)..<(plat_x0 + plat_w + 8) {
      if x >= 0 && x < FB_WIDTH && y >= 0 && y < view_h {
        let local_x = x - (plat_x0 - 8)
        let is_door = local_x > 34 &&
          local_x < 86 &&
          y > step_y - 20 - door_lift
        let is_pillar = local_x % 18 < 3
        let n = (hash2(x, y) & 11) - 5
        if is_door {
          let dr = 18 + n / 2 + flash_boost / 2
          set_px(rgba, x, y, dr, dr + 2, dr + 5)
        } else if is_pillar {
          set_px(rgba, x, y, 76 + n, 78 + n, 82 + n)
        } else {
          let panel = if y < step_y - 16 { 64 } else { 52 }
          set_px(rgba, x, y, panel + n, panel + 1 + n, panel + 4 + n)
        }
      }
    }
  }
  // Horizontal bright concrete deck lip above hazard stripe
  fill_rect(rgba, plat_x0 - 4, step_y - 2, plat_w + 8, 3, 98, 100, 104)
  // Iconic diagonal yellow-and-black hazard stripe curb!
  for y in (step_y + 1)..<(step_y + 8) {
    for x in plat_x0..<(plat_x0 + plat_w) {
      if x >= 0 && x < FB_WIDTH && y >= 0 && y < view_h {
        let diag = (x + y * 2) % 10
        if diag < 5 {
          set_px(rgba, x, y, 182 + flash_boost / 2, 148 + flash_boost / 2, 34)
        } else {
          set_px(rgba, x, y, 22, 22, 24)
        }
      }
    }
  }
  // Small red tech crate on the far-right floor (just like rv32.png!)
  let crate_x = center_x + 76
  let crate_y = step_y + 4
  fill_rect(rgba, crate_x, crate_y, 20, 9, 104, 24, 22)
  fill_rect(rgba, crate_x + 1, crate_y + 1, 18, 2, 136, 36, 32)
  fill_rect(rgba, crate_x + 4, crate_y + 4, 12, 3, 72, 16, 16)

  // Step 3: Left & Right Tall Foreground Bronze Industrial Pillars (with parallax!)
  let parallax = (-yaw * 130.0 - cam_x * 95.0).to_int()
  let pillar_w = 27
  let left_px = 13 + parallax
  let right_px = 270 + parallax

  let draw_pillar = fn(x0 : Int32) -> Unit {
    for y in 0..<view_h {
      // Subtle top/bottom capital bevels
      let band = if y < 12 || y > view_h - 14 { -14 } else { 0 }
      let rivet_row = y % 28 == 0 || y % 28 == 1
      for i in 0..<pillar_w {
        let x = x0 + i
        if x < 0 || x >= FB_WIDTH {
          continue
        }
        // Cylindrical metallic shading profile across pillar width
        let norm = (i.to_double() - pillar_w.to_double() * 0.42) /
          (pillar_w.to_double() * 0.5)
        let shade = 1.0 - norm * norm * 0.68
        let spec = if i >= 8 && i <= 12 { 22 } else { 0 }
        let flute = if i == 3 || i == 6 || i == 20 || i == 23 { -16 } else { 0 }
        let rivet = if rivet_row { -18 } else { 0 }
        let grain = (hash2(i * 3, y) & 11) - 5
        let r = (126.0 * shade).to_int() +
          spec +
          flute +
          band +
          rivet +
          grain +
          flash_boost / 2
        let g = (94.0 * shade).to_int() +
          spec * 3 / 4 +
          flute +
          band +
          rivet +
          grain +
          flash_boost / 3
        let b = (48.0 * shade).to_int() +
          spec / 2 +
          flute / 2 +
          band / 2 +
          rivet / 2 +
          grain / 2
        set_px(rgba, x, y, r, g, b)
      }
      // Subtle contact shadow beside pillar edges
      blend_px(rgba, x0 - 1, y, 0, 0, 0, 140)
      blend_px(rgba, x0 - 2, y, 0, 0, 0, 80)
      blend_px(rgba, x0 + pillar_w, y, 0, 0, 0, 140)
      blend_px(rgba, x0 + pillar_w + 1, y, 0, 0, 0, 80)
    }
  }
  draw_pillar(left_px)
  draw_pillar(right_px)
}

///|
/// Draw centered pixel-art handgun/pistol & marine fist with live walk bob,
/// recoil kick, and fiery muzzle flash.
fn render_pistol_sprite(
  rgba : FixedArray[Byte],
  bob_fp : Int32,
  recoil : Int32,
  muzzle : Int32,
) -> Unit {
  let bob_x = (@math.cos(bob_fp.to_double() * 0.08) * 3.0).to_int()
  let bob_y = (@math.sin(bob_fp.to_double() * 0.16).abs() * 3.0).to_int()
  let cx = 158 + bob_x
  let base_y = 168 + bob_y + recoil / 2

  // Muzzle flash behind barrel when firing
  if muzzle > 0 {
    let fy = base_y - 62
    for dy in -14..<=10 {
      for dx in -18..<=18 {
        let dist2 = dx * dx + dy * dy * 2
        if dist2 < 240 + (hash2(dx + 30, dy + muzzle * 7) & 63) {
          let hot = dist2 < 75
          let r = 255
          let g = if hot { 248 } else { 188 }
          let b = if hot { 190 } else { 42 }
          blend_px(rgba, cx + dx, fy + dy, r, g, b, if hot { 240 } else { 185 })
        }
      }
    }
  }

  // Marine fist cradling the pistol grip (rounded compact knuckles & thumb)
  for y in (base_y - 24)..<168 {
    let dy = y - (base_y - 24)
    let hw = if dy < 5 {
      11 + dy * 2
    } else if dy < 16 {
      20 + (dy - 5) / 3
    } else {
      23 - (dy - 16) / 3
    }
    for dx in -hw..<=hw {
      let x = cx + dx
      if x < 0 || x >= FB_WIDTH || y < 0 || y >= 168 {
        continue
      }
      let norm = dx.to_double() / (hw.to_double() + 0.5)
      let shade = 1.0 - norm * norm * 0.55
      let knuckle = if dy < 12 && (dx.abs() == 6 || dx.abs() == 12) {
        -18
      } else {
        0
      }
      let grain = (hash2(x, y) & 9) - 4
      let r = (156.0 * shade).to_int() + knuckle + grain
      let g = (104.0 * shade).to_int() + knuckle + grain
      let b = (60.0 * shade).to_int() + knuckle / 2 + grain / 2
      set_px(rgba, x, y, r, g, b)
    }
  }

  // Metallic handgun slide & barrel (tapers cleanly toward front sight)
  for row in 0..<42 {
    let y = base_y - 58 + row
    if y < 0 || y >= 168 {
      continue
    }
    let hw = if row < 4 {
      2 + row / 2 // front sight blade
    } else if row < 12 {
      5 + (row - 4) / 2 // narrow barrel snout
    } else if row < 28 {
      10 + (row - 12) / 3 // upper beveled slide
    } else {
      14 - (row - 28) / 5 // lower receiver tapering into grip
    }
    for dx in -hw..<=hw {
      let x = cx + dx
      if x < 0 || x >= FB_WIDTH {
        continue
      }
      // Classic metallic Doom gunmetal shading: dark matte flanks, crisp bright top ridge
      let abs_d = dx.abs()
      let edge = abs_d >= hw - 1
      let top_ridge = abs_d <= hw / 2 && row >= 6 && row <= 24
      let rear_sight = row >= 22 && row <= 27 && abs_d <= 6
      let serration = row >= 14 &&
        row <= 26 &&
        abs_d >= hw - 4 &&
        (row & 1) == 0
      let mut lum = if edge {
        28
      } else if rear_sight {
        40
      } else if top_ridge {
        118 - (row - 6) * 2
      } else {
        72 - abs_d * 2
      }
      if serration {
        lum = lum - 16
      }
      if row == 10 || row == 11 {
        lum = lum + 24 // specular muzzle highlight
      }
      if muzzle > 0 {
        lum = lum + 28
      }
      let grain = (hash2(x, y) & 7) - 3
      set_px(rgba, x, y, lum + grain, lum + grain + 2, lum + grain + 5)
    }
  }
}

///|
/// Big bold Doom-style red 7x11 bitmap digit glyphs (`0`..`9` and `%`).
fn big_glyph_row(ch : Char, row : Int32) -> Int32 {
  match ch {
    '0' =>
      match row {
        0 => 0x3e
        1 => 0x7f
        2 | 3 | 4 | 5 | 6 | 7 | 8 => 0x63
        9 => 0x7f
        10 => 0x3e
        _ => 0
      }
    '1' =>
      match row {
        0 => 0x18
        1 => 0x38
        2 => 0x78
        3 | 4 | 5 | 6 | 7 | 8 => 0x18
        9 | 10 => 0x7e
        _ => 0
      }
    '2' =>
      match row {
        0 => 0x3e
        1 => 0x7f
        2 | 3 => 0x63
        4 => 0x06
        5 => 0x0c
        6 => 0x18
        7 => 0x30
        8 => 0x60
        9 | 10 => 0x7f
        _ => 0
      }
    '3' =>
      match row {
        0 => 0x3e
        1 => 0x7f
        2 | 3 => 0x63
        4 => 0x06
        5 => 0x1e
        6 => 0x06
        7 | 8 => 0x63
        9 => 0x7f
        10 => 0x3e
        _ => 0
      }
    '4' =>
      match row {
        0 | 1 => 0x0c
        2 => 0x1c
        3 => 0x3c
        4 => 0x6c
        5 | 6 => 0x7f
        7 | 8 | 9 | 10 => 0x0c
        _ => 0
      }
    '5' =>
      match row {
        0 | 1 => 0x7f
        2 | 3 => 0x60
        4 => 0x7e
        5 => 0x7f
        6 | 7 | 8 => 0x03
        9 => 0x7f
        10 => 0x3e
        _ => 0
      }
    '6' =>
      match row {
        0 => 0x3e
        1 => 0x7f
        2 | 3 => 0x60
        4 => 0x7e
        5 => 0x7f
        6 | 7 | 8 => 0x63
        9 => 0x7f
        10 => 0x3e
        _ => 0
      }
    '7' =>
      match row {
        0 | 1 => 0x7f
        2 => 0x03
        3 => 0x06
        4 => 0x0c
        5 | 6 => 0x18
        7 | 8 | 9 | 10 => 0x18
        _ => 0
      }
    '8' =>
      match row {
        0 => 0x3e
        1 => 0x7f
        2 | 3 => 0x63
        4 => 0x3e
        5 => 0x3e
        6 | 7 | 8 => 0x63
        9 => 0x7f
        10 => 0x3e
        _ => 0
      }
    '9' =>
      match row {
        0 => 0x3e
        1 => 0x7f
        2 | 3 | 4 => 0x63
        5 => 0x7f
        6 => 0x3f
        7 | 8 => 0x03
        9 => 0x7f
        10 => 0x3e
        _ => 0
      }
    '%' =>
      match row {
        0 | 1 => 0x62
        2 => 0x64
        3 => 0x08
        4 => 0x08
        5 => 0x10
        6 => 0x10
        7 => 0x20
        8 => 0x26
        9 | 10 => 0x46
        _ => 0
      }
    _ => 0
  }
}

///|
fn draw_big_red_text(
  rgba : FixedArray[Byte],
  right_x : Int32,
  y0 : Int32,
  text : String,
) -> Unit {
  let len = text.length()
  let mut cx = right_x - len * 11
  for ch in text {
    for row in 0..<11 {
      let bits = big_glyph_row(ch, row)
      for col in 0..<7 {
        if ((bits >> (6 - col)) & 1) != 0 {
          let px = cx + col
          let py = y0 + row
          // 1px dark drop shadow
          set_px(rgba, px + 1, py + 1, 24, 6, 6)
          // Beveled crimson-red gradient (brighter top, darker bottom)
          let r = 215 - row * 7
          let g = 28 - row
          let b = 20 - row
          set_px(rgba, px, py, r, g, b)
          // Extra width stroke for chunky Doom digit silhouette
          set_px(rgba, px + 1, py, r - 28, g, b)
        }
      }
    }
    cx = cx + 11
  }
}

///|
/// Crisp 5x5 bitmap font for HUD labels (`AMMO`, `HEALTH`, `ARMS`, `ARMOR`)
/// and 3x5 digits for right-side gold ammo counters (`50 / 200`, etc.).
fn mini_glyph5(ch : Char, row : Int32) -> (Int32, Int32) {
  // Returns (width, bitmask with MSB at col 0)
  match ch {
    '0' =>
      (
        3,
        match row {
          0 | 4 => 7
          _ => 5
        },
      )
    '1' =>
      (
        3,
        match row {
          0 => 2
          1 => 6
          4 => 7
          _ => 2
        },
      )
    '2' =>
      (
        3,
        match row {
          0 | 2 | 4 => 7
          1 => 1
          _ => 4
        },
      )
    '3' =>
      (
        3,
        match row {
          0 | 2 | 4 => 7
          _ => 1
        },
      )
    '4' =>
      (
        3,
        match row {
          0 | 1 => 5
          2 => 7
          _ => 1
        },
      )
    '5' =>
      (
        3,
        match row {
          0 | 2 | 4 => 7
          1 => 4
          _ => 1
        },
      )
    '6' =>
      (
        3,
        match row {
          0 | 2 | 4 => 7
          1 => 4
          _ => 5
        },
      )
    '7' =>
      (
        3,
        match row {
          0 => 7
          _ => 1
        },
      )
    '8' =>
      (
        3,
        match row {
          0 | 2 | 4 => 7
          _ => 5
        },
      )
    '9' =>
      (
        3,
        match row {
          0 | 2 | 4 => 7
          1 => 5
          _ => 1
        },
      )
    'A' =>
      (
        4,
        match row {
          0 => 0x6
          1 => 0x9
          2 => 0xf
          _ => 0x9
        },
      )
    'E' =>
      (
        4,
        match row {
          0 | 4 => 0xf
          2 => 0xe
          _ => 0x8
        },
      )
    'H' =>
      (
        4,
        match row {
          2 => 0xf
          _ => 0x9
        },
      )
    'L' =>
      (
        4,
        match row {
          4 => 0xf
          _ => 0x8
        },
      )
    'M' =>
      (
        5,
        match row {
          0 => 0x11
          1 => 0x1b
          2 => 0x15
          _ => 0x11
        },
      )
    'O' =>
      (
        4,
        match row {
          0 | 4 => 0x6
          _ => 0x9
        },
      )
    'P' =>
      (
        4,
        match row {
          0 | 2 => 0xe
          1 => 0x9
          _ => 0x8
        },
      )
    'R' =>
      (
        4,
        match row {
          0 | 2 => 0xe
          1 => 0x9
          3 => 0xa
          _ => 0x9
        },
      )
    'S' =>
      (
        4,
        match row {
          0 => 0x7
          1 => 0x8
          2 => 0x6
          3 => 0x1
          _ => 0xe
        },
      )
    'T' =>
      (
        5,
        match row {
          0 => 0x1f
          _ => 0x04
        },
      )
    'U' =>
      (
        4,
        match row {
          4 => 0x6
          _ => 0x9
        },
      )
    '/' =>
      (
        3,
        match row {
          0 | 1 => 1
          2 => 2
          _ => 4
        },
      )
    _ => (3, 0)
  }
}

///|
fn draw_mini_text(
  rgba : FixedArray[Byte],
  x0 : Int32,
  y0 : Int32,
  text : String,
  r : Int32,
  g : Int32,
  b : Int32,
) -> Unit {
  let mut cx = x0
  for ch in text {
    let (w, _) = mini_glyph5(ch, 0)
    for row in 0..<5 {
      let (_, bits) = mini_glyph5(ch, row)
      for col in 0..<w {
        if ((bits >> (w - 1 - col)) & 1) != 0 {
          set_px(rgba, cx + col + 1, y0 + row + 1, 18, 18, 20)
          set_px(rgba, cx + col, y0 + row, r, g, b)
        }
      }
    }
    cx = cx + w + 1
  }
}

///|
fn draw_bevel_panel(
  rgba : FixedArray[Byte],
  x0 : Int32,
  y0 : Int32,
  w : Int32,
  h : Int32,
) -> Unit {
  for y in y0..<(y0 + h) {
    for x in x0..<(x0 + w) {
      let noise = (hash2(x, y) & 15) - 7
      let base = 78 + noise
      set_px(rgba, x, y, base, base + 1, base + 2)
    }
  }
  // Top & left bright bevel highlight
  for x in x0..<(x0 + w) {
    set_px(rgba, x, y0, 126, 128, 130)
    set_px(rgba, x, y0 + h - 1, 34, 35, 37)
  }
  for y in y0..<(y0 + h) {
    set_px(rgba, x0, y, 118, 120, 122)
    set_px(rgba, x0 + w - 1, y, 30, 31, 33)
  }
}

///|
/// Pixel-art marine portrait in the center HUD box (`x=147..177`, `y=170..198`).
fn draw_marine_face(
  rgba : FixedArray[Byte],
  x0 : Int32,
  y0 : Int32,
  frame_count : Int32,
  muzzle : Int32,
) -> Unit {
  fill_rect(rgba, x0, y0, 31, 28, 26, 26, 28)
  let cx = x0 + 15
  // Subtle eye glance every ~90 frames
  let glance = match frame_count / 70 % 4 {
    1 => -1
    3 => 1
    _ => 0
  }
  // Neck & armor collar
  fill_rect(rgba, cx - 7, y0 + 23, 15, 5, 118, 82, 54)
  fill_rect(rgba, cx - 10, y0 + 25, 21, 3, 62, 68, 56)

  // Head silhouette (jaw + cheekbones + forehead)
  for dy in 3..<24 {
    let hw = if dy < 6 { 7 } else if dy < 18 { 8 } else { 8 - (dy - 17) / 2 }
    for dx in -hw..<=hw {
      let shade = 1.0 - dx.to_double() / 9.5 * (dx.to_double() / 9.5) * 0.42
      let grain = (hash2(cx + dx, y0 + dy) & 7) - 3
      let r = (196.0 * shade).to_int() + grain
      let g = (142.0 * shade).to_int() + grain
      let b = (98.0 * shade).to_int() + grain / 2
      set_px(rgba, cx + dx, y0 + dy, r, g, b)
    }
  }
  // Hair cap (textured dark chestnut brown)
  for dy in 2..<9 {
    let hw = if dy == 2 { 6 } else if dy == 3 { 8 } else { 9 }
    for dx in -hw..<=hw {
      if dy >= 6 && dx.abs() < 6 {
        continue
      }
      let n = (hash2(dx + 20, dy) & 15) - 7
      set_px(rgba, cx + dx, y0 + dy, 74 + n, 48 + n / 2, 28 + n / 2)
    }
  }
  // Furrowed eyebrows
  fill_rect(rgba, cx - 6, y0 + 10, 5, 1, 56, 36, 22)
  fill_rect(rgba, cx + 2, y0 + 10, 5, 1, 56, 36, 22)
  // Eyes (whites + glancing pupils)
  fill_rect(rgba, cx - 5, y0 + 12, 4, 2, 225, 225, 225)
  fill_rect(rgba, cx + 2, y0 + 12, 4, 2, 225, 225, 225)
  set_px(rgba, cx - 4 + glance, y0 + 12, 24, 34, 48)
  set_px(rgba, cx - 4 + glance, y0 + 13, 24, 34, 48)
  set_px(rgba, cx + 3 + glance, y0 + 12, 24, 34, 48)
  set_px(rgba, cx + 3 + glance, y0 + 13, 24, 34, 48)
  // Nose ridge & nostrils
  fill_rect(rgba, cx - 1, y0 + 13, 2, 4, 168, 114, 76)
  set_px(rgba, cx - 2, y0 + 16, 126, 82, 52)
  set_px(rgba, cx + 1, y0 + 16, 126, 82, 52)
  // Determined mouth (grits teeth when firing!)
  if muzzle > 0 {
    fill_rect(rgba, cx - 4, y0 + 19, 9, 2, 232, 224, 212)
  } else {
    fill_rect(rgba, cx - 4, y0 + 19, 9, 1, 108, 62, 44)
    fill_rect(rgba, cx - 3, y0 + 20, 7, 1, 154, 100, 68)
  }
}

///|
/// Classic 32px bottom Doom HUD status bar (`y = 168..199`).
fn render_doom_hud(
  rgba : FixedArray[Byte],
  ammo : Int32,
  health : Int32,
  armor : Int32,
  weapon : Int32,
  frame_count : Int32,
  muzzle : Int32,
) -> Unit {
  let y0 = 168
  // Top hazard seam strip separating 3D view & HUD
  for x in 0..<FB_WIDTH {
    let stripe = (x / 10) & 1
    if stripe == 0 {
      set_px(rgba, x, y0, 152, 124, 34)
    } else {
      set_px(rgba, x, y0, 26, 26, 28)
    }
    set_px(rgba, x, y0 + 1, 20, 20, 22)
  }

  // 6 beveled stone/metal HUD panels
  draw_bevel_panel(rgba, 0, y0 + 2, 44, 30) // AMMO
  draw_bevel_panel(rgba, 44, y0 + 2, 60, 30) // HEALTH
  draw_bevel_panel(rgba, 104, y0 + 2, 41, 30) // ARMS
  draw_bevel_panel(rgba, 145, y0 + 2, 35, 30) // FACE
  draw_bevel_panel(rgba, 180, y0 + 2, 56, 30) // ARMOR
  draw_bevel_panel(rgba, 236, y0 + 2, 15, 30) // KEYS
  draw_bevel_panel(rgba, 251, y0 + 2, 69, 30) // AMMO TABLE

  // 1. AMMO
  draw_big_red_text(rgba, 40, y0 + 6, "\{ammo}")
  draw_mini_text(rgba, 11, y0 + 23, "AMMO", 184, 186, 190)

  // 2. HEALTH
  draw_big_red_text(rgba, 101, y0 + 6, "\{health}%")
  draw_mini_text(rgba, 58, y0 + 23, "HEALTH", 184, 186, 190)

  // 3. ARMS (2 3 4 / 5 6 7)
  let weapons = ['2', '3', '4', '5', '6', '7']
  for i in 0..<6 {
    let col = i % 3
    let row = i / 3
    let wx = 109 + col * 11
    let wy = y0 + 6 + row * 8
    let active = i + 2 == weapon
    if active {
      draw_mini_text(rgba, wx, wy, weapons[i].to_string(), 242, 196, 56)
    } else {
      draw_mini_text(rgba, wx, wy, weapons[i].to_string(), 140, 142, 146)
    }
  }
  draw_mini_text(rgba, 114, y0 + 23, "ARMS", 184, 186, 190)

  // 4. MARINE PORTRAIT
  draw_marine_face(rgba, 147, y0 + 3, frame_count, muzzle)

  // 5. ARMOR
  draw_big_red_text(rgba, 231, y0 + 6, "\{armor}%")
  draw_mini_text(rgba, 195, y0 + 23, "ARMOR", 184, 186, 190)

  // 6. Keycard slots
  fill_rect(rgba, 239, y0 + 6, 9, 5, 34, 36, 40)
  fill_rect(rgba, 239, y0 + 14, 9, 5, 34, 36, 40)
  fill_rect(rgba, 239, y0 + 22, 9, 5, 34, 36, 40)

  // 7. Recessed right ammo telemetry panel (`50 / 200`, `0 / 50`, `0 / 50`, `0 / 300`)
  fill_rect(rgba, 254, y0 + 5, 63, 24, 24, 26, 30)
  // Tiny colored indicator dots along left edge (matching rv32.png!)
  fill_rect(rgba, 256, y0 + 7, 5, 3, 224, 174, 42)
  fill_rect(rgba, 256, y0 + 13, 5, 3, 146, 148, 154)
  fill_rect(rgba, 256, y0 + 19, 5, 3, 130, 132, 138)
  fill_rect(rgba, 256, y0 + 24, 5, 3, 66, 132, 230)

  let pad3 = fn(v : Int32) -> String {
    if v < 10 {
      "  \{v}"
    } else if v < 100 {
      " \{v}"
    } else {
      "\{v}"
    }
  }
  let rows = ["\{pad3(ammo)} / 200", "  0 /  50", "  0 /  50", "  0 / 300"]
  for i in 0..<4 {
    draw_mini_text(rgba, 264, y0 + 6 + i * 6, rows[i], 236, 206, 86)
  }
}

///|
/// Optional wireframe automap overlay toggled via `Tab` (bit 8 of `keys_mask`).
fn render_automap_overlay(
  rgba : FixedArray[Byte],
  px_fp : Int32,
  py_fp : Int32,
  yaw_fp : Int32,
) -> Unit {
  fill_rect(rgba, 0, 0, FB_WIDTH, 168, 10, 12, 14)
  // Draw corridor wireframe walls
  let wall = fn(x0 : Int32, y0 : Int32, x1 : Int32, y1 : Int32) {
    let steps = 80
    for i in 0..<=steps {
      let x = x0 + (x1 - x0) * i / steps
      let y = y0 + (y1 - y0) * i / steps
      set_px(rgba, x, y, 198, 72, 54)
    }
  }
  wall(80, 20, 80, 148)
  wall(240, 20, 240, 148)
  wall(80, 20, 240, 20)
  wall(80, 148, 240, 148)
  // Pillars
  fill_rect(rgba, 94, 106, 12, 12, 224, 174, 52)
  fill_rect(rgba, 214, 106, 12, 12, 224, 174, 52)
  // Player arrow
  let mx = 160 + px_fp / 1024
  let my = 128 - py_fp / 2048
  let yaw = yaw_fp.to_double() / 65536.0
  let tip_x = mx + (@math.sin(yaw) * 10.0).to_int()
  let tip_y = my - (@math.cos(yaw) * 10.0).to_int()
  for i in 0..<=16 {
    let x = mx + (tip_x - mx) * i / 16
    let y = my + (tip_y - my) * i / 16
    set_px(rgba, x, y, 242, 246, 250)
  }
  draw_mini_text(rgba, 12, 10, "AUTOMAP", 242, 179, 61)
}

///|
/// Host frame hook for built-in demo mode: reads live RV32IM guest state from
/// `DEMO_STATE_ADDR` in guest RAM and rasterizes the 320x200 RGBA8 framebuffer.
pub fn render_demo_frame_from_guest(
  cpu : Rv32,
  rgba : FixedArray[Byte],
) -> Unit {
  let base = DEMO_STATE_ADDR
  let px = cpu.read_i32(base + DEMO_OFF_PX)
  let py = cpu.read_i32(base + DEMO_OFF_PY)
  let yaw = cpu.read_i32(base + DEMO_OFF_YAW)
  let bob = cpu.read_i32(base + DEMO_OFF_BOB)
  let ammo = cpu.read_i32(base + DEMO_OFF_AMMO)
  let health = cpu.read_i32(base + DEMO_OFF_HEALTH)
  let armor = cpu.read_i32(base + DEMO_OFF_ARMOR)
  let weapon = cpu.read_i32(base + DEMO_OFF_WEAPON)
  let recoil = cpu.read_i32(base + DEMO_OFF_RECOIL)
  let muzzle = cpu.read_i32(base + DEMO_OFF_MUZZLE)
  let keys_mask = cpu.read_i32(base + DEMO_OFF_KEYS)
  let frame_count = cpu.read_i32(base + DEMO_OFF_FRAMES)
  let door_open = cpu.read_i32(base + DEMO_OFF_DOOR)

  if (keys_mask & 256) != 0 {
    render_automap_overlay(rgba, px, py, yaw)
  } else {
    render_corridor_3d(rgba, px, py, yaw, bob, muzzle, door_open)
    render_pistol_sprite(rgba, bob, recoil, muzzle)
  }
  render_doom_hud(rgba, ammo, health, armor, weapon, frame_count, muzzle)
}
