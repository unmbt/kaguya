///|
/// Fast deterministic 2D hash noise for rock strata, sand grains, caustics, and foam lace.
fn hash21(x : Float, z : Float) -> Float {
  let d = x * (127.1 : Float) + z * (311.7 : Float)
  let s = Float::from_double(@math.sin(d.to_double())) * (43758.5453 : Float)
  s - Float::from_double(@math.floor(s.to_double()))
}

///|
fn vnoise2(x : Float, z : Float) -> Float {
  let ix = Float::from_double(@math.floor(x.to_double()))
  let iz = Float::from_double(@math.floor(z.to_double()))
  let fx = x - ix
  let fz = z - iz
  let ux = fx * fx * ((3.0 : Float) - (2.0 : Float) * fx)
  let uz = fz * fz * ((3.0 : Float) - (2.0 : Float) * fz)
  let a = hash21(ix, iz)
  let b = hash21(ix + (1.0 : Float), iz)
  let c = hash21(ix, iz + (1.0 : Float))
  let d = hash21(ix + (1.0 : Float), iz + (1.0 : Float))
  lerp_f(lerp_f(a, b, ux), lerp_f(c, d, ux), uz)
}

///|
fn fbm3(x : Float, z : Float) -> Float {
  let mut sum : Float = 0.0
  let mut amp : Float = 0.52
  let mut px = x
  let mut pz = z
  for _ in 0..<3 {
    sum = sum + amp * vnoise2(px, pz)
    let nx = px * (1.68 : Float) - pz * (1.12 : Float) + (11.3 : Float)
    let nz = px * (1.12 : Float) + pz * (1.68 : Float) + (5.7 : Float)
    px = nx
    pz = nz
    amp = amp * (0.48 : Float)
  }
  sum
}

///|
/// Organic weathered coastal rock fracture crevices (broken up with FBM warp so they never look grid-like).
fn rock_cracks(x : Float, z : Float) -> Float {
  let w1 = fbm3(x * (1.7 : Float), z * (1.7 : Float)) * (3.6 : Float)
  let w2 = fbm3(
      x * (2.3 : Float) + (5.4 : Float),
      z * (2.3 : Float) - (2.8 : Float),
    ) *
    (3.1 : Float)
  let n1 = Float::from_double(
    @math.sin((x * (3.1 : Float) + z * (1.9 : Float) + w1).to_double()),
  )
  let n2 = Float::from_double(
    @math.sin((x * (-1.8 : Float) + z * (3.4 : Float) + w2).to_double()),
  )
  let a1 = if n1 < (0.0 : Float) { -n1 } else { n1 }
  let a2 = if n2 < (0.0 : Float) { -n2 } else { n2 }
  let crack1 = smoothstep_f((0.0 : Float), (0.10 : Float), a1)
  let crack2 = smoothstep_f((0.0 : Float), (0.09 : Float), a2)
  let mask = smoothstep_f(
    (0.28 : Float),
    (0.72 : Float),
    fbm3(x * (2.1 : Float) + (1.2 : Float), z * (2.1 : Float)),
  )
  lerp_f((1.0 : Float), crack1 * crack2, (0.55 : Float) + (0.45 : Float) * mask)
}

///|
/// Faceted coastal boulder mass with angular slabs, weathered top, and dark fracture grooves.
fn boulder_mass(
  wx : Float,
  wz : Float,
  cx : Float,
  cz : Float,
  rx : Float,
  rz : Float,
  rot_cos : Float,
  rot_sin : Float,
  height : Float,
  flatness : Float,
) -> Float {
  let dx = wx - cx
  let dz = wz - cz
  let lx = (dx * rot_cos + dz * rot_sin) / rx
  let lz = (-dx * rot_sin + dz * rot_cos) / rz
  let warp = (
      fbm3(wx * (2.3 : Float) + cx, wz * (2.3 : Float) + cz) - (0.5 : Float)
    ) *
    (0.30 : Float)
  let ax = if lx < (0.0 : Float) { -lx } else { lx }
  let az = if lz < (0.0 : Float) { -lz } else { lz }
  let radial = (lx * lx + lz * lz).sqrt()
  let blocky = if ax > az { ax } else { az }
  let d = lerp_f(radial, blocky, (0.36 : Float)) + warp
  if d >= (1.0 : Float) {
    return (-1.0 : Float)
  }
  let profile = clamp_f((1.0 : Float) - d * d, (0.0 : Float), (1.0 : Float))
  let shaped = Float::from_double(
    @math.pow(profile.to_double(), flatness.to_double()),
  )
  let crack = rock_cracks(wx * (1.25 : Float), wz * (1.25 : Float))
  let strata = Float::from_double(
      @math.floor((shaped * (6.0 : Float)).to_double()),
    ) /
    (6.0 : Float)
  let faceted = lerp_f(shaped, strata, (0.15 : Float))
  let micro = (fbm3(wx * (6.5 : Float), wz * (6.5 : Float)) - (0.5 : Float)) *
    (0.06 : Float)
  height * faceted * ((0.86 : Float) + (0.14 : Float) * crack) + micro * shaped
}

///|
/// High-resolution analytical fern frond rosette: returns `(alpha, canopy_h, green_shade)`.
fn eval_fern_cluster(
  wx : Float,
  wz : Float,
  cx : Float,
  cz : Float,
  scale : Float,
  fronds : Int32,
  phase : Float,
) -> (Float, Float, Float) {
  let dx = (wx - cx) / scale
  let dz = (wz - cz) / scale
  let r = (dx * dx + dz * dz).sqrt()
  if r > (1.15 : Float) || r < (0.02 : Float) {
    return ((0.0 : Float), (0.0 : Float), (0.0 : Float))
  }
  let ang = Float::from_double(@math.atan2(dz.to_double(), dx.to_double())) +
    phase
  let f_cnt = Float::from_int(fronds)
  let sector = ang * f_cnt / (6.2831853 : Float)
  let frac = sector - Float::from_double(@math.floor(sector.to_double()))
  let bend = r *
    (0.09 : Float) *
    Float::from_double(@math.sin((sector * (2.3 : Float)).to_double()))
  let side = frac - (0.5 : Float) + bend
  let abs_side = if side < (0.0 : Float) { -side } else { side }
  let frond_w = smoothstep_f((0.03 : Float), (0.28 : Float), r) *
    smoothstep_f((1.05 : Float), (0.20 : Float), r) *
    (0.35 : Float)
  if abs_side > frond_w {
    return ((0.0 : Float), (0.0 : Float), (0.0 : Float))
  }
  // Crisp serrated pinnate leaflets along each frond
  let leaflet = Float::from_double(
    @math.sin((r * (38.0 : Float) - abs_side * (22.0 : Float)).to_double()),
  )
  let pinna = smoothstep_f((-0.22 : Float), (0.30 : Float), leaflet) *
    smoothstep_f(frond_w, frond_w * (0.55 : Float), abs_side)
  let stem = smoothstep_f((0.036 : Float), (0.0 : Float), abs_side)
  let alpha = clamp_f(
    if pinna > stem {
      pinna
    } else {
      stem
    },
    (0.0 : Float),
    (1.0 : Float),
  )
  let arch_h = (
      (0.22 : Float) *
      Float::from_double(@math.sin((r * (2.8 : Float)).to_double())) +
      (0.06 : Float)
    ) *
    scale
  let shade = clamp_f(
    (0.35 : Float) + (0.65 : Float) * r - abs_side * (0.9 : Float),
    (0.15 : Float),
    (1.0 : Float),
  )
  (alpha, arch_h, shade)
}

///|
/// Upright spiky coastal grass blade cluster: returns `(alpha, height, shade)`.
fn eval_grass_tuft(
  wx : Float,
  wz : Float,
  cx : Float,
  cz : Float,
  scale : Float,
  blades : Int32,
) -> (Float, Float, Float) {
  let dx = (wx - cx) / scale
  let dz = (wz - cz) / scale
  let r = (dx * dx + dz * dz).sqrt()
  if r > (1.0 : Float) {
    return ((0.0 : Float), (0.0 : Float), (0.0 : Float))
  }
  let ang = Float::from_double(@math.atan2(dz.to_double(), dx.to_double()))
  let wave = Float::from_double(
    @math.sin((ang * Float::from_int(blades) + r * (3.2 : Float)).to_double()),
  )
  let alpha = smoothstep_f((0.30 : Float), (0.72 : Float), wave) *
    smoothstep_f((1.0 : Float), (0.12 : Float), r)
  let h = (0.28 : Float) * ((1.0 : Float) - r * (0.5 : Float)) * scale
  (alpha, h, (0.55 : Float) + (0.45 : Float) * r)
}

///|
/// Analytical coastal ferns & grass tufts evaluated at exact pixel world coordinates (zero texel aliasing!).
fn eval_water_foliage_analytic(wx : Float, wz : Float) -> (Float, Float, Float) {
  // Fast spatial reject outside upper-right + top-center grass regions
  if wz > (0.05 : Float) {
    return ((0.0 : Float), (0.0 : Float), (0.0 : Float))
  }
  let mut best_a : Float = 0.0
  let mut best_h : Float = 0.0
  let mut best_t : Float = 0.5
  if wx > (0.25 : Float) {
    let clusters : Array[(Float, Float, Float, Int32, Float)] = [
      ((0.88 : Float), (-0.74 : Float), (0.52 : Float), 9, (0.35 : Float)),
      ((1.38 : Float), (-1.02 : Float), (0.62 : Float), 10, (1.15 : Float)),
      ((1.72 : Float), (-0.68 : Float), (0.50 : Float), 8, (2.20 : Float)),
      ((0.66 : Float), (-1.08 : Float), (0.42 : Float), 7, (0.90 : Float)),
    ]
    for c in clusters {
      let (a, h, t) = eval_fern_cluster(wx, wz, c.0, c.1, c.2, c.3, c.4)
      if a > best_a {
        best_a = a
        best_h = h
        best_t = t
      }
    }
    let tufts : Array[(Float, Float, Float, Int32)] = [
      ((1.12 : Float), (-0.36 : Float), (0.24 : Float), 12),
      ((1.52 : Float), (-0.28 : Float), (0.23 : Float), 11),
    ]
    for g in tufts {
      let (a, h, t) = eval_grass_tuft(wx, wz, g.0, g.1, g.2, g.3)
      if a > best_a {
        best_a = a
        best_h = h
        best_t = t + (0.14 : Float)
      }
    }
  } else if wx > (-1.0 : Float) && wx < (-0.35 : Float) && wz < (-0.85 : Float) {
    let (a, h, t) = eval_grass_tuft(
      wx,
      wz,
      (-0.68 : Float),
      (-1.16 : Float),
      (0.24 : Float),
      10,
    )
    if a > best_a {
      best_a = a
      best_h = h
      best_t = t
    }
  }
  (best_a, best_h, best_t)
}

///|
/// Curved sandy beach shoreline X coordinate as a function of world Z (echoing `fluidsim.png`).
fn water_shore_x(wz : Float) -> Float {
  (0.36 : Float) -
  wz * (0.44 : Float) -
  wz * wz * (0.16 : Float) +
  Float::from_double(
    @math.sin((wz * (2.5 : Float) + (0.35 : Float)).to_double()),
  ) *
  (0.11 : Float)
}

///|
/// Evaluate terrain elevation, material kind, albedo RGB, roughness, and wetness for a scene.
fn eval_scene_terrain_point(
  scene : SceneId,
  wx : Float,
  wz : Float,
) -> (Float, Byte, Float, Float, Float, Float, Float) {
  match scene {
    Water => {
      let shore = water_shore_x(wz)
      let dist_from_shore = wx - shore
      let sand_dune_ripple = Float::from_double(
          @math.sin((wx * (4.0 : Float) + wz * (2.6 : Float)).to_double()),
        ) *
        (0.010 : Float) +
        (fbm3(wx * (1.7 : Float), wz * (1.7 : Float)) - (0.5 : Float)) *
        (0.08 : Float)
      let mut h : Float = if dist_from_shore >= (0.0 : Float) {
        let rise = (0.06 : Float) +
          dist_from_shore * (0.34 : Float) +
          Float::from_double(
            @math.sin(
              (dist_from_shore * (1.8 : Float) - wz * (0.9 : Float)).to_double(),
            ),
          ) *
          (0.055 : Float)
        rise + sand_dune_ripple
      } else {
        let depth_t = -dist_from_shore
        let seabed_bumps = (
            fbm3(wx * (2.8 : Float) + (3.1 : Float), wz * (2.8 : Float)) -
            (0.45 : Float)
          ) *
          (0.24 : Float)
        let sub_rock1 = boulder_mass(
          wx,
          wz,
          (-0.78 : Float),
          (0.46 : Float),
          (0.46 : Float),
          (0.38 : Float),
          (0.86 : Float),
          (0.50 : Float),
          (0.36 : Float),
          (0.65 : Float),
        )
        let sub_rock2 = boulder_mass(
          wx,
          wz,
          (-1.18 : Float),
          (0.18 : Float),
          (0.42 : Float),
          (0.35 : Float),
          (0.70 : Float),
          (-0.71 : Float),
          (0.32 : Float),
          (0.65 : Float),
        )
        let base_bed = (0.06 : Float) -
          depth_t * (0.54 : Float) -
          depth_t * depth_t * (0.12 : Float) +
          seabed_bumps
        let mut bed_h = clamp_f(base_bed, (-0.88 : Float), (0.05 : Float))
        if sub_rock1 > (0.0 : Float) {
          let sr = (-0.50 : Float) + sub_rock1
          if sr > bed_h {
            bed_h = sr
          }
        }
        if sub_rock2 > (0.0 : Float) {
          let sr = (-0.56 : Float) + sub_rock2
          if sr > bed_h {
            bed_h = sr
          }
        }
        bed_h
      }

      let mut kind : Byte = if dist_from_shore >= (-0.06 : Float) {
        b'\x01'
      } else {
        b'\x00'
      }
      let sand_var = (
          fbm3(wx * (4.8 : Float), wz * (4.8 : Float)) - (0.5 : Float)
        ) *
        (0.08 : Float)
      let wetness_shore = smoothstep_f(
          (0.44 : Float),
          (0.02 : Float),
          dist_from_shore,
        ) *
        smoothstep_f((-0.25 : Float), (0.04 : Float), dist_from_shore)
      let mut wet = clamp_f(wetness_shore, (0.0 : Float), (1.0 : Float))
      let mut rough : Float = lerp_f((0.90 : Float), (0.28 : Float), wet)
      let mut r : Float = (0.0 : Float)
      let mut g : Float = (0.0 : Float)
      let mut b : Float = (0.0 : Float)
      if kind == b'\x01' {
        // Rich warm golden-ochre coastal beach sand (matching `fluidsim.png`)
        let dry_r = (0.48 : Float) + sand_var
        let dry_g = (0.37 : Float) + sand_var * (0.85 : Float)
        let dry_b = (0.22 : Float) + sand_var * (0.65 : Float)
        let wet_r = (0.22 : Float) + sand_var * (0.45 : Float)
        let wet_g = (0.16 : Float) + sand_var * (0.40 : Float)
        let wet_b = (0.09 : Float) + sand_var * (0.30 : Float)
        r = lerp_f(dry_r, wet_r, wet)
        g = lerp_f(dry_g, wet_g, wet)
        b = lerp_f(dry_b, wet_b, wet)
      } else {
        // Dark algae-stained submerged rocky seabed
        let bed_var = fbm3(wx * (4.0 : Float), wz * (4.0 : Float))
        r = (0.04 : Float) + bed_var * (0.06 : Float)
        g = (0.09 : Float) + bed_var * (0.09 : Float)
        b = (0.07 : Float) + bed_var * (0.06 : Float)
        wet = (1.0 : Float)
      }

      // Sculpted Coastal Boulders & Craggy Layered Cliffs (matching `fluidsim.png`)
      let cliff_tl = boulder_mass(
        wx,
        wz,
        (-1.42 : Float),
        (-0.96 : Float),
        (1.22 : Float),
        (0.76 : Float),
        (0.95 : Float),
        (0.30 : Float),
        (1.12 : Float),
        (0.42 : Float),
      )
      let cliff_uc = boulder_mass(
        wx,
        wz,
        (-0.38 : Float),
        (-1.12 : Float),
        (0.68 : Float),
        (0.64 : Float),
        (0.88 : Float),
        (-0.46 : Float),
        (1.02 : Float),
        (0.46 : Float),
      )
      let rock_headland = boulder_mass(
        wx,
        wz,
        (0.05 : Float),
        (-0.46 : Float),
        (0.48 : Float),
        (0.50 : Float),
        (0.78 : Float),
        (0.62 : Float),
        (0.86 : Float),
        (0.54 : Float),
      )
      let cliff_ur = boulder_mass(
        wx,
        wz,
        (0.82 : Float),
        (-1.02 : Float),
        (0.85 : Float),
        (0.62 : Float),
        (0.84 : Float),
        (-0.54 : Float),
        (0.80 : Float),
        (0.48 : Float),
      )
      let slab_lr = boulder_mass(
        wx,
        wz,
        (0.62 : Float),
        (0.62 : Float),
        (0.31 : Float),
        (0.70 : Float),
        (0.80 : Float),
        (0.60 : Float),
        (0.44 : Float),
        (0.52 : Float),
      )
      let pebble_lr = boulder_mass(
        wx,
        wz,
        (0.96 : Float),
        (0.62 : Float),
        (0.14 : Float),
        (0.18 : Float),
        (0.92 : Float),
        (-0.38 : Float),
        (0.34 : Float),
        (0.62 : Float),
      )
      let wet_hero = boulder_mass(
        wx,
        wz,
        (-0.02 : Float),
        (0.24 : Float),
        (0.25 : Float),
        (0.31 : Float),
        (0.90 : Float),
        (-0.42 : Float),
        (0.40 : Float),
        (0.58 : Float),
      )
      let wet_low = boulder_mass(
        wx,
        wz,
        (-0.24 : Float),
        (0.68 : Float),
        (0.15 : Float),
        (0.17 : Float),
        (0.85 : Float),
        (0.52 : Float),
        (0.24 : Float),
        (0.62 : Float),
      )

      let mut rock_h = (-1.0 : Float)
      let mut is_wet_rock = false
      let dry_rocks = [
        cliff_tl, cliff_uc, rock_headland, cliff_ur, slab_lr, pebble_lr,
      ]
      for rh in dry_rocks {
        if rh > rock_h {
          rock_h = rh
        }
      }
      if wet_hero > rock_h && wet_hero > h {
        rock_h = wet_hero
        is_wet_rock = true
      }
      if wet_low > rock_h && wet_low > h {
        rock_h = wet_low
        is_wet_rock = true
      }

      if rock_h > h {
        h = rock_h
        let tex = fbm3(wx * (6.5 : Float), wz * (6.5 : Float))
        let strata_band = Float::from_double(
            @math.sin((h * (24.0 : Float) + tex * (3.2 : Float)).to_double()),
          ) *
          (0.04 : Float)
        let rock_wet = if is_wet_rock {
          (0.94 : Float)
        } else {
          smoothstep_f((0.24 : Float), (0.04 : Float), h)
        }
        kind = if is_wet_rock { b'\x03' } else { b'\x02' }
        wet = rock_wet
        rough = lerp_f((0.86 : Float), (0.12 : Float), rock_wet)
        // Rich dark earthy bronze-taupe coastal rock -> slick dark obsidian-umber when wet!
        let base_r = (0.28 : Float) + tex * (0.13 : Float) + strata_band
        let base_g = (0.22 : Float) +
          tex * (0.10 : Float) +
          strata_band * (0.85 : Float)
        let base_b = (0.16 : Float) +
          tex * (0.07 : Float) +
          strata_band * (0.70 : Float)
        let dark_mul = lerp_f((1.0 : Float), (0.24 : Float), rock_wet)
        r = base_r * dark_mul
        g = base_g * dark_mul
        b = base_b * dark_mul
      }

      (h, kind, r, g, b, rough, wet)
    }
    Slime => {
      let rad = (wx * wx * (0.52 : Float) + wz * wz * (0.86 : Float)).sqrt()
      let wall = smoothstep_f((0.55 : Float), (1.42 : Float), rad) *
        (0.94 : Float)
      let bed = (-0.52 : Float) +
        wall +
        (fbm3(wx * (2.6 : Float), wz * (2.6 : Float)) - (0.5 : Float)) *
        (0.18 : Float)
      let mut h = bed
      let b1 = boulder_mass(
        wx,
        wz,
        (-0.85 : Float),
        (-0.62 : Float),
        (0.65 : Float),
        (0.55 : Float),
        (0.90 : Float),
        (0.42 : Float),
        (0.88 : Float),
        (0.48 : Float),
      )
      let b2 = boulder_mass(
        wx,
        wz,
        (0.95 : Float),
        (-0.55 : Float),
        (0.68 : Float),
        (0.58 : Float),
        (0.82 : Float),
        (-0.56 : Float),
        (0.84 : Float),
        (0.50 : Float),
      )
      let b3 = boulder_mass(
        wx,
        wz,
        (0.28 : Float),
        (0.22 : Float),
        (0.24 : Float),
        (0.26 : Float),
        (0.95 : Float),
        (0.30 : Float),
        (0.35 : Float),
        (0.60 : Float),
      )
      if b1 > h {
        h = b1
      }
      if b2 > h {
        h = b2
      }
      if b3 > h {
        h = b3
      }
      let moss_mask = smoothstep_f((0.18 : Float), (0.52 : Float), h) *
        smoothstep_f(
          (0.40 : Float),
          (0.72 : Float),
          fbm3(wx * (3.6 : Float), wz * (3.6 : Float)),
        )
      let tex = fbm3(wx * (6.4 : Float), wz * (6.4 : Float))
      let wet = smoothstep_f((0.26 : Float), (0.04 : Float), h)
      let stone_r = (0.12 : Float) + tex * (0.07 : Float)
      let stone_g = (0.14 : Float) + tex * (0.08 : Float)
      let stone_b = (0.13 : Float) + tex * (0.07 : Float)
      let r = lerp_f(stone_r, (0.07 : Float) + tex * (0.06 : Float), moss_mask)
      let g = lerp_f(stone_g, (0.21 : Float) + tex * (0.13 : Float), moss_mask)
      let b = lerp_f(stone_b, (0.05 : Float) + tex * (0.04 : Float), moss_mask)
      let kind : Byte = if h < (0.06 : Float) { b'\x00' } else { b'\x02' }
      (h, kind, r, g, b, lerp_f((0.78 : Float), (0.16 : Float), wet), wet)
    }
    Lava => {
      let channel_center = Float::from_double(
          @math.sin((wz * (1.5 : Float) + (0.3 : Float)).to_double()),
        ) *
        (0.45 : Float) -
        wz * (0.22 : Float)
      let dist_ch = if wx - channel_center < (0.0 : Float) {
        -(wx - channel_center)
      } else {
        wx - channel_center
      }
      let canyon = smoothstep_f((0.46 : Float), (1.35 : Float), dist_ch) *
        (1.08 : Float)
      let ridge = (1.0 : Float) -
        rock_cracks(wx * (1.9 : Float), wz * (1.9 : Float))
      let mut h = (-0.42 : Float) +
        canyon +
        (fbm3(wx * (3.2 : Float), wz * (3.2 : Float)) - (0.5 : Float)) *
        (0.24 : Float) -
        ridge * (0.08 : Float)
      let spire1 = boulder_mass(
        wx,
        wz,
        (-1.12 : Float),
        (-0.55 : Float),
        (0.66 : Float),
        (0.58 : Float),
        (0.86 : Float),
        (0.50 : Float),
        (0.98 : Float),
        (0.44 : Float),
      )
      let spire2 = boulder_mass(
        wx,
        wz,
        (1.08 : Float),
        (0.28 : Float),
        (0.68 : Float),
        (0.64 : Float),
        (0.80 : Float),
        (-0.60 : Float),
        (0.94 : Float),
        (0.46 : Float),
      )
      let islet = boulder_mass(
        wx,
        wz,
        (-0.10 : Float),
        (0.18 : Float),
        (0.22 : Float),
        (0.24 : Float),
        (0.92 : Float),
        (0.38 : Float),
        (0.30 : Float),
        (0.56 : Float),
      )
      if spire1 > h {
        h = spire1
      }
      if spire2 > h {
        h = spire2
      }
      if islet > h {
        h = islet
      }
      let tex = fbm3(wx * (8.0 : Float), wz * (8.0 : Float))
      let base = (0.08 : Float) + tex * (0.07 : Float)
      let kind : Byte = if h < (0.05 : Float) { b'\x00' } else { b'\x02' }
      (
        h,
        kind,
        base * (1.12 : Float),
        base * (0.94 : Float),
        base * (0.96 : Float),
        (0.76 : Float),
        (0.10 : Float),
      )
    }
  }
}

///|
fn scene_sun_dir(scene : SceneId) -> (Float, Float, Float) {
  match scene {
    // Low golden-hour sun from upper-right casting deep dramatic shadows toward lower-left!
    Water => ((0.58 : Float), (0.56 : Float), (-0.59 : Float))
    Slime => ((0.38 : Float), (0.82 : Float), (-0.42 : Float))
    Lava => ((-0.38 : Float), (0.76 : Float), (-0.52 : Float))
  }
}

///|
/// Prebake terrain elevation, smooth normals, albedo, ray-marched sun shadows, and soft AO.
pub fn bake_scene_terrain(
  scene : SceneId,
  width : Int32,
  height : Int32,
) -> BakedTerrain {
  let n = width * height
  let h_arr = FixedArray::make(n, (0.0 : Float))
  let nx_arr = FixedArray::make(n, (0.0 : Float))
  let ny_arr = FixedArray::make(n, (1.0 : Float))
  let nz_arr = FixedArray::make(n, (0.0 : Float))
  let ar = FixedArray::make(n, (0.0 : Float))
  let ag = FixedArray::make(n, (0.0 : Float))
  let ab = FixedArray::make(n, (0.0 : Float))
  let sh = FixedArray::make(n, (1.0 : Float))
  let ao = FixedArray::make(n, (1.0 : Float))
  let kind_arr = FixedArray::make(n, b'\x00')
  let wet_arr = FixedArray::make(n, (0.0 : Float))
  let rough_arr = FixedArray::make(n, (0.7 : Float))

  let inv_w = (1.0 : Float) / Float::from_int(width - 1)
  let inv_h = (1.0 : Float) / Float::from_int(height - 1)

  for py in 0..<height {
    let wz = (Float::from_int(py) * inv_h * (2.0 : Float) - (1.0 : Float)) *
      WORLD_HALF_Z
    let row = py * width
    for px in 0..<width {
      let wx = (Float::from_int(px) * inv_w * (2.0 : Float) - (1.0 : Float)) *
        WORLD_HALF_X
      let (th, tk, tr, tg, tb, trou, twet) = eval_scene_terrain_point(
        scene, wx, wz,
      )
      let idx = row + px
      h_arr[idx] = th
      kind_arr[idx] = tk
      ar[idx] = tr
      ag[idx] = tg
      ab[idx] = tb
      rough_arr[idx] = trou
      wet_arr[idx] = twet
    }
  }

  let cell_dx = WORLD_HALF_X * (2.0 : Float) * inv_w
  let cell_dz = WORLD_HALF_Z * (2.0 : Float) * inv_h
  let (sun_x, sun_y, sun_z) = scene_sun_dir(scene)

  for py in 0..<height {
    let py0 = if py > 0 { py - 1 } else { 0 }
    let py1 = if py + 1 < height { py + 1 } else { height - 1 }
    let row = py * width
    for px in 0..<width {
      let px0 = if px > 0 { px - 1 } else { 0 }
      let px1 = if px + 1 < width { px + 1 } else { width - 1 }
      let idx = row + px
      let hl = h_arr[row + px0]
      let hr = h_arr[row + px1]
      let hu = h_arr[py0 * width + px]
      let hd = h_arr[py1 * width + px]
      let gx = (hr - hl) / ((2.0 : Float) * cell_dx)
      let gz = (hd - hu) / ((2.0 : Float) * cell_dz)
      let inv_len = (1.0 : Float) / (gx * gx + (1.0 : Float) + gz * gz).sqrt()
      nx_arr[idx] = -gx * inv_len
      ny_arr[idx] = inv_len
      nz_arr[idx] = -gz * inv_len

      let h0 = h_arr[idx]
      let px_a = if px >= 3 { px - 3 } else { 0 }
      let px_b = if px + 3 < width { px + 3 } else { width - 1 }
      let py_a = if py >= 3 { py - 3 } else { 0 }
      let py_b = if py + 3 < height { py + 3 } else { height - 1 }
      let avg_nb = (
          h_arr[row + px_a] +
          h_arr[row + px_b] +
          h_arr[py_a * width + px] +
          h_arr[py_b * width + px]
        ) *
        (0.25 : Float)
      let occ = clamp_f(
        (avg_nb - h0) * (2.8 : Float),
        (0.0 : Float),
        (0.78 : Float),
      )
      ao[idx] = (1.0 : Float) - occ

      // Ray-marched directional sun shadow across cliffs and boulders!
      let mut vis : Float = 1.0
      let fx0 = Float::from_int(px)
      let fy0 = Float::from_int(py)
      let step_x = sun_x / cell_dx
      let step_z = sun_z / cell_dz
      for s in 1..<=28 {
        let dist = Float::from_int(s) * (0.052 : Float)
        let spx = (fx0 + step_x * dist).to_int()
        let spy = (fy0 + step_z * dist).to_int()
        if spx < 0 || spx >= width || spy < 0 || spy >= height {
          break
        }
        let ray_y = h0 + sun_y * dist + (0.010 : Float)
        let occ_h = h_arr[spy * width + spx]
        if occ_h > ray_y {
          let pen = clamp_f(
            (occ_h - ray_y) * (7.0 : Float) / ((0.28 : Float) + dist),
            (0.0 : Float),
            (1.0 : Float),
          )
          let next_vis = (1.0 : Float) - pen * (0.93 : Float)
          if next_vis < vis {
            vis = next_vis
          }
          if vis <= (0.07 : Float) {
            vis = (0.07 : Float)
            break
          }
        }
      }
      sh[idx] = vis
    }
  }

  {
    width,
    height,
    h: h_arr,
    nx: nx_arr,
    ny: ny_arr,
    nz: nz_arr,
    albedo_r: ar,
    albedo_g: ag,
    albedo_b: ab,
    shadow: sh,
    ao,
    kind: kind_arr,
    wetness: wet_arr,
    roughness: rough_arr,
  }
}

///|
/// Bilinearly sample a baked terrain float channel at world `(wx, wz)`.
fn sample_baked_f(
  arr : FixedArray[Float],
  width : Int32,
  height : Int32,
  wx : Float,
  wz : Float,
) -> Float {
  let u = clamp_f(
    (wx + WORLD_HALF_X) / (WORLD_HALF_X * (2.0 : Float)),
    (0.0 : Float),
    (0.999 : Float),
  )
  let v = clamp_f(
    (wz + WORLD_HALF_Z) / (WORLD_HALF_Z * (2.0 : Float)),
    (0.0 : Float),
    (0.999 : Float),
  )
  let fx = u * Float::from_int(width - 1)
  let fz = v * Float::from_int(height - 1)
  let x0 = fx.to_int()
  let z0 = fz.to_int()
  let x1 = if x0 + 1 < width { x0 + 1 } else { width - 1 }
  let z1 = if z0 + 1 < height { z0 + 1 } else { height - 1 }
  let tx = fx - Float::from_int(x0)
  let tz = fz - Float::from_int(z0)
  let r0 = z0 * width
  let r1 = z1 * width
  let a = arr[r0 + x0] + (arr[r0 + x1] - arr[r0 + x0]) * tx
  let b = arr[r1 + x0] + (arr[r1 + x1] - arr[r1 + x0]) * tx
  a + (b - a) * tz
}

///|
/// Bilinearly sample baked terrain elevation at world `(wx, wz)`.
pub fn sample_terrain_height(
  terrain : BakedTerrain,
  wx : Float,
  wz : Float,
) -> Float {
  sample_baked_f(terrain.h, terrain.width, terrain.height, wx, wz)
}

///|
fn terrain_index(terrain : BakedTerrain, wx : Float, wz : Float) -> Int32 {
  let u = clamp_f(
    (wx + WORLD_HALF_X) / (WORLD_HALF_X * (2.0 : Float)),
    (0.0 : Float),
    (0.999 : Float),
  )
  let v = clamp_f(
    (wz + WORLD_HALF_Z) / (WORLD_HALF_Z * (2.0 : Float)),
    (0.0 : Float),
    (0.999 : Float),
  )
  let px = (u * Float::from_int(terrain.width - 1) + (0.5 : Float)).to_int()
  let py = (v * Float::from_int(terrain.height - 1) + (0.5 : Float)).to_int()
  let cx = if px < 0 {
    0
  } else if px >= terrain.width {
    terrain.width - 1
  } else {
    px
  }
  let cy = if py < 0 {
    0
  } else if py >= terrain.height {
    terrain.height - 1
  } else {
    py
  }
  cy * terrain.width + cx
}

///|
/// Compute 3D camera basis `(eye, forward, right, up)`.
fn camera_basis(
  cam : CameraState,
) -> (
  (Float, Float, Float),
  (Float, Float, Float),
  (Float, Float, Float),
  (Float, Float, Float),
) {
  let cy = Float::from_double(@math.cos(cam.yaw.to_double()))
  let sy = Float::from_double(@math.sin(cam.yaw.to_double()))
  let cp = Float::from_double(@math.cos(cam.pitch.to_double()))
  let sp = Float::from_double(@math.sin(cam.pitch.to_double()))
  let ex = cam.target_x + cam.dist * sy * cp
  let ey = cam.target_y + cam.dist * sp
  let ez = cam.target_z + cam.dist * cy * cp

  let fx0 = cam.target_x - ex
  let fy0 = cam.target_y - ey
  let fz0 = cam.target_z - ez
  let flen = (fx0 * fx0 + fy0 * fy0 + fz0 * fz0).sqrt()
  let fx = fx0 / flen
  let fy = fy0 / flen
  let fz = fz0 / flen

  let rx0 = -fz
  let rz0 = fx
  let rlen = (rx0 * rx0 + rz0 * rz0).sqrt()
  let rx = if rlen > (0.0001 : Float) { rx0 / rlen } else { (1.0 : Float) }
  let rz = if rlen > (0.0001 : Float) { rz0 / rlen } else { (0.0 : Float) }

  let ux = -rz * fy
  let uy = rz * fx - rx * fz
  let uz = rx * fy
  ((ex, ey, ez), (fx, fy, fz), (rx, (0.0 : Float), rz), (ux, uy, uz))
}

///|
/// Cast a camera ray for normalized viewport coordinates `(u, v)` onto the cove surface `(wx, wz)`.
pub fn FluidSimState::raycast_world(
  self : FluidSimState,
  u : Float,
  v : Float,
) -> (Float, Float)? {
  let ((ex, ey, ez), (fx, fy, fz), (rx, ry, rz), (ux, uy, uz)) = camera_basis(
    self.camera,
  )
  let sea = scene_water_level(self.scene.peek())
  let aspect = if self.viewport_h > (1.0 : Float) {
    self.viewport_w / self.viewport_h
  } else {
    (1.6 : Float)
  }
  let tan_half_fov : Float = 0.365
  let ndc_x = (u * (2.0 : Float) - (1.0 : Float)) * aspect * tan_half_fov
  let ndc_y = ((1.0 : Float) - v * (2.0 : Float)) * tan_half_fov
  let rdx0 = fx + rx * ndc_x + ux * ndc_y
  let rdy0 = fy + ry * ndc_x + uy * ndc_y
  let rdz0 = fz + rz * ndc_x + uz * ndc_y
  let rlen = (rdx0 * rdx0 + rdy0 * rdy0 + rdz0 * rdz0).sqrt()
  let rdx = rdx0 / rlen
  let rdy = rdy0 / rlen
  let rdz = rdz0 / rlen
  if rdy >= (-0.02 : Float) {
    return None
  }
  let t_start = clamp_f(
    ((1.18 : Float) - ey) / rdy,
    (0.2 : Float),
    (12.0 : Float),
  )
  let t_end = clamp_f(
    ((-0.92 : Float) - ey) / rdy,
    t_start + (0.2 : Float),
    (14.0 : Float),
  )
  let steps = 40
  let dt = (t_end - t_start) / Float::from_int(steps)
  let mut t = t_start
  for _ in 0..<steps {
    let px = ex + rdx * t
    let py = ey + rdy * t
    let pz = ez + rdz * t
    let th = sample_terrain_height(self.terrain, px, pz)
    let wy_f = self.sample_water_surface_y(px, pz, sea)
    let surf_h = if wy_f > th { wy_f } else { th }
    if py <= surf_h {
      return Some(
        (
          clamp_f(px, -WORLD_HALF_X, WORLD_HALF_X),
          clamp_f(pz, -WORLD_HALF_Z, WORLD_HALF_Z),
        ),
      )
    }
    t = t + dt
  }
  let t_plane = (sea - ey) / rdy
  let px = clamp_f(ex + rdx * t_plane, -WORLD_HALF_X, WORLD_HALF_X)
  let pz = clamp_f(ez + rdz * t_plane, -WORLD_HALF_Z, WORLD_HALF_Z)
  Some((px, pz))
}

///|
/// ACES filmic tone mapping + sRGB gamma encode to byte `0..255`.
fn tonemap_to_byte(c : Float, exposure : Float, hdr : Bool) -> Byte {
  let gain = if hdr { exposure * (1.28 : Float) } else { exposure }
  let x0 = clamp_f(c * gain, (0.0 : Float), (12.0 : Float))
  let x = if hdr { x0 * ((1.0 : Float) + x0 * (0.16 : Float)) } else { x0 }
  let mapped = x *
    ((2.51 : Float) * x + (0.03 : Float)) /
    (x * ((2.43 : Float) * x + (0.59 : Float)) + (0.14 : Float))
  let gamma = Float::from_double(
    @math.pow(
      clamp_f(mapped, (0.0 : Float), (1.0 : Float)).to_double(),
      0.454545,
    ),
  )
  let b = (gamma * (255.0 : Float) + (0.5 : Float)).to_int()
  let clamped = if b < 0 { 0 } else if b > 255 { 255 } else { b }
  clamped.to_byte()
}

///|
/// Animated refracted underwater caustics web.
fn sample_caustics(wx : Float, wz : Float, t : Float) -> Float {
  let u = wx * (5.2 : Float) + t * (0.42 : Float)
  let v = wz * (5.2 : Float) - t * (0.34 : Float)
  let w1 = Float::from_double(
    @math.sin(
      (u + Float::from_double(@math.sin((v * (1.5 : Float) + t).to_double()))).to_double(),
    ),
  )
  let w2 = Float::from_double(
    @math.sin(
      (v * (1.3 : Float) -
      u * (0.9 : Float) +
      Float::from_double(
        @math.cos((u * (1.4 : Float) - t * (0.7 : Float)).to_double()),
      )).to_double(),
    ),
  )
  let a1 = if w1 < (0.0 : Float) { -w1 } else { w1 }
  let a2 = if w2 < (0.0 : Float) { -w2 } else { w2 }
  let ridge = (1.0 : Float) - a1 * a2
  let sharp = clamp_f(
    (ridge - (0.56 : Float)) * (2.4 : Float),
    (0.0 : Float),
    (1.0 : Float),
  )
  sharp * sharp
}

///|
/// Swirling multi-scale frothy whitewater foam & lacy bubble tendrils (echoing `fluidsim.png`).
fn sample_foam_lace(
  wx : Float,
  wz : Float,
  vx : Float,
  vz : Float,
  t : Float,
  base_foam : Float,
) -> (Float, Float) {
  if base_foam <= (0.015 : Float) {
    return ((0.0 : Float), (0.0 : Float))
  }
  let adv_x = wx - vx * t * (0.20 : Float)
  let adv_z = wz - vz * t * (0.20 : Float)
  // Domain-warped turbulent eddies
  let swirl1 = fbm3(
    adv_x * (4.2 : Float) + t * (0.16 : Float),
    adv_z * (4.2 : Float),
  )
  let swirl2 = fbm3(
    adv_x * (4.2 : Float) + (9.1 : Float),
    adv_z * (4.2 : Float) - t * (0.14 : Float),
  )
  let px = adv_x * (8.5 : Float) + (swirl1 - (0.5 : Float)) * (3.4 : Float)
  let pz = adv_z * (8.5 : Float) + (swirl2 - (0.5 : Float)) * (3.4 : Float)
  let body = fbm3(px, pz)
  let fine_cell = vnoise2(
    px * (3.2 : Float) + (2.4 : Float),
    pz * (3.2 : Float) - (4.1 : Float),
  )
  // Carve delicate dark lacy web holes inside outer foam tendrils
  let ridge_raw = (
      vnoise2(
        px * (1.8 : Float) - (1.7 : Float),
        pz * (1.8 : Float) + (3.3 : Float),
      ) -
      (0.5 : Float)
    ) *
    (2.0 : Float)
  let ridge_abs = if ridge_raw < (0.0 : Float) { -ridge_raw } else { ridge_raw }
  let web_filaments = (1.0 : Float) -
    smoothstep_f((0.0 : Float), (0.36 : Float), ridge_abs)
  let combined = body * (0.55 : Float) +
    fine_cell * (0.25 : Float) +
    web_filaments * (0.32 : Float)
  let thresh = (0.82 : Float) - base_foam * (0.64 : Float)
  let lacy = smoothstep_f(thresh, thresh + (0.22 : Float), combined)
  let thick_crest = smoothstep_f(
    (0.62 : Float),
    (0.98 : Float),
    base_foam * body + (0.22 : Float) * base_foam,
  )
  let alpha = clamp_f(
    lacy * ((0.45 : Float) + (0.65 : Float) * base_foam) +
    thick_crest * (0.55 : Float),
    (0.0 : Float),
    (1.0 : Float),
  )
  let crest_bright = clamp_f(
    body * (0.65 : Float) + fine_cell * (0.35 : Float),
    (0.0 : Float),
    (1.0 : Float),
  )
  (alpha, crest_bright)
}

///|
/// Render the current 3D fluid scene into `self.pixel_buf` and upload to Kaguya's `StreamingSurface` pool.
pub fn FluidSimState::render_frame(self : FluidSimState) -> Unit {
  let rw = self.render_w
  let rh = self.render_h
  let needed = rw * rh * 4
  if self.pixel_buf.length() != needed {
    self.pixel_buf = FixedArray::make(needed, b'\x00')
  }
  let buf = self.pixel_buf
  let scene = self.scene.peek()
  let sea = scene_water_level(scene)
  let debug_view = self.debug_view.peek()
  let hdr = self.hdr.peek()
  let foam_mult = self.foam_amount.peek()
  let caustics_mult = self.caustics_amount.peek()
  let refract_mult = self.refraction_amount.peek()
  let exposure = self.exposure.peek()
  let bloom_mult = self.bloom_amount.peek()
  let shadows_on = self.sun_shadows.peek()
  let t = self.sim_time
  let terrain = self.terrain
  let tw = terrain.width
  let th_grid = terrain.height
  let sim_w = self.sim_w
  let sim_h = self.sim_h
  let obs_arr = self.obstacles
  let obs_cnt = obs_arr.length()

  let ((ex, ey, ez), (fx, fy, fz), (rx, ry, rz), (ux, uy, uz)) = camera_basis(
    self.camera,
  )
  let (sun_x, sun_y, sun_z) = scene_sun_dir(scene)
  let aspect = Float::from_int(rw) / Float::from_int(rh)
  let tan_half_fov : Float = 0.365
  let inv_rw = (1.0 : Float) / Float::from_int(rw)
  let inv_rh = (1.0 : Float) / Float::from_int(rh)

  // Rich golden-hour directional sunlight & deep moody shadow ambient fill (matching `fluidsim.png`)
  let (sun_r, sun_g, sun_b, amb_r, amb_g, amb_b) : (
    Float,
    Float,
    Float,
    Float,
    Float,
    Float,
  ) = match scene {
    Water =>
      (
        (1.65 : Float),
        (1.36 : Float),
        (0.98 : Float),
        (0.055 : Float),
        (0.075 : Float),
        (0.095 : Float),
      )
    Slime =>
      (
        (1.25 : Float),
        (1.48 : Float),
        (1.08 : Float),
        (0.05 : Float),
        (0.11 : Float),
        (0.07 : Float),
      )
    Lava =>
      (
        (0.55 : Float),
        (0.45 : Float),
        (0.48 : Float),
        (0.08 : Float),
        (0.045 : Float),
        (0.045 : Float),
      )
  }

  for py in 0..<rh {
    let v = (Float::from_int(py) + (0.5 : Float)) * inv_rh
    let ndc_y = ((1.0 : Float) - v * (2.0 : Float)) * tan_half_fov
    let row_off = py * rw * 4
    for px in 0..<rw {
      let u = (Float::from_int(px) + (0.5 : Float)) * inv_rw
      let ndc_x = (u * (2.0 : Float) - (1.0 : Float)) * aspect * tan_half_fov
      let rdx0 = fx + rx * ndc_x + ux * ndc_y
      let rdy0 = fy + ry * ndc_x + uy * ndc_y
      let rdz0 = fz + rz * ndc_x + uz * ndc_y
      let inv_rl = (1.0 : Float) /
        (rdx0 * rdx0 + rdy0 * rdy0 + rdz0 * rdz0).sqrt()
      let rdx = rdx0 * inv_rl
      let rdy = rdy0 * inv_rl
      let rdz = rdz0 * inv_rl

      // 1. Test ray against user-dropped spherical obstacles
      let mut hit_obs_t : Float = 999.0
      let mut hit_obs_idx : Int32 = -1
      for oi in 0..<obs_cnt {
        let obs = obs_arr[oi]
        let ocx = ex - obs.x
        let ocy = ey - obs.y
        let ocz = ez - obs.z
        let b = ocx * rdx + ocy * rdy + ocz * rdz
        let c = ocx * ocx + ocy * ocy + ocz * ocz - obs.radius * obs.radius
        let disc = b * b - c
        if disc > (0.0 : Float) {
          let t_hit = -b - disc.sqrt()
          if t_hit > (0.05 : Float) && t_hit < hit_obs_t {
            hit_obs_t = t_hit
            hit_obs_idx = oi
          }
        }
      }

      // 2. Raymarch heightfield cleanly using physical water surface elevation `water_y` vs `terrain_h`!
      let mut out_r : Float = 0.02
      let mut out_g : Float = 0.025
      let mut out_b : Float = 0.03

      if rdy < (-0.01 : Float) {
        let t_min = clamp_f(
          ((1.18 : Float) - ey) / rdy,
          (0.15 : Float),
          (11.0 : Float),
        )
        let t_max = clamp_f(
          ((-0.92 : Float) - ey) / rdy,
          t_min + (0.25 : Float),
          (13.0 : Float),
        )
        let steps = 44
        let dt = (t_max - t_min) / Float::from_int(steps)
        let mut t_cur = t_min
        let mut t_prev = t_min
        let mut hit_t : Float = t_max
        let mut hit_is_fluid = false
        let mut found = false

        for _ in 0..<steps {
          let wx = ex + rdx * t_cur
          let wy = ey + rdy * t_cur
          let wz = ez + rdz * t_cur
          let th = sample_terrain_height(terrain, wx, wz)
          let wy_f = self.sample_water_surface_y(wx, wz, sea)
          let surf_y = if wy_f > th { wy_f } else { th }
          if wy <= surf_y {
            let mut lo = t_prev
            let mut hi = t_cur
            for _ in 0..<5 {
              let mid = (lo + hi) * (0.5 : Float)
              let mx = ex + rdx * mid
              let my = ey + rdy * mid
              let mz = ez + rdz * mid
              let mth = sample_terrain_height(terrain, mx, mz)
              let mwy = self.sample_water_surface_y(mx, mz, sea)
              let msy = if mwy > mth { mwy } else { mth }
              if my <= msy {
                hi = mid
              } else {
                lo = mid
              }
            }
            hit_t = hi
            let hx = ex + rdx * hit_t
            let hz = ez + rdz * hit_t
            let hth = sample_terrain_height(terrain, hx, hz)
            let hwy = self.sample_water_surface_y(hx, hz, sea)
            hit_is_fluid = hwy - hth > (0.008 : Float)
            found = true
            break
          }
          t_prev = t_cur
          t_cur = t_cur + dt
        }

        if hit_obs_idx >= 0 && hit_obs_t < hit_t {
          let obs = obs_arr[hit_obs_idx]
          let hx = ex + rdx * hit_obs_t
          let hy = ey + rdy * hit_obs_t
          let hz = ez + rdz * hit_obs_t
          let nx = (hx - obs.x) / obs.radius
          let ny = (hy - obs.y) / obs.radius
          let nz = (hz - obs.z) / obs.radius
          let crack = rock_cracks(hx * (4.5 : Float), hz * (4.5 : Float))
          let alb_r = (0.11 : Float) * ((0.45 : Float) + (0.55 : Float) * crack)
          let alb_g = (0.095 : Float) *
            ((0.45 : Float) + (0.55 : Float) * crack)
          let alb_b = (0.08 : Float) * ((0.45 : Float) + (0.55 : Float) * crack)
          let ndl = clamp_f(
            nx * sun_x + ny * sun_y + nz * sun_z,
            (0.0 : Float),
            (1.0 : Float),
          )
          let hx_v = sun_x - rdx
          let hy_v = sun_y - rdy
          let hz_v = sun_z - rdz
          let hlen = (hx_v * hx_v + hy_v * hy_v + hz_v * hz_v).sqrt()
          let ndh = clamp_f(
            (nx * hx_v + ny * hy_v + nz * hz_v) / hlen,
            (0.0 : Float),
            (1.0 : Float),
          )
          let spec = Float::from_double(@math.pow(ndh.to_double(), 72.0)) *
            (0.95 : Float)
          match debug_view {
            SurfaceNormals => {
              out_r = nx * (0.5 : Float) + (0.5 : Float)
              out_g = ny * (0.5 : Float) + (0.5 : Float)
              out_b = nz * (0.5 : Float) + (0.5 : Float)
            }
            TerrainAlbedo => {
              out_r = alb_r
              out_g = alb_g
              out_b = alb_b
            }
            FluidDepth => {
              out_r = (0.03 : Float)
              out_g = (0.04 : Float)
              out_b = (0.06 : Float)
            }
            FoamMask => {
              out_r = (0.0 : Float)
              out_g = (0.0 : Float)
              out_b = (0.0 : Float)
            }
            ShadowsAO => {
              out_r = ndl
              out_g = ndl
              out_b = ndl
            }
            Final => {
              out_r = alb_r * (amb_r + sun_r * ndl) + spec * sun_r
              out_g = alb_g * (amb_g + sun_g * ndl) + spec * sun_g
              out_b = alb_b * (amb_b + sun_b * ndl) + spec * sun_b
            }
          }
        } else if found {
          let hx = ex + rdx * hit_t
          let hz = ez + rdz * hit_t
          let tidx = terrain_index(terrain, hx, hz)
          // Smooth bilinear shadow & AO lookups (zero blocky texels!)
          let mut sh_val = if shadows_on {
            sample_baked_f(terrain.shadow, tw, th_grid, hx, hz)
          } else {
            (1.0 : Float)
          }
          let ao_val = sample_baked_f(terrain.ao, tw, th_grid, hx, hz)

          if !hit_is_fluid {
            // Smooth bilinearly interpolated normals + crisp high-frequency analytical micro-detail!
            let nx0 = sample_baked_f(terrain.nx, tw, th_grid, hx, hz)
            let ny0 = sample_baked_f(terrain.ny, tw, th_grid, hx, hz)
            let nz0 = sample_baked_f(terrain.nz, tw, th_grid, hx, hz)
            let nlen0 = (nx0 * nx0 + ny0 * ny0 + nz0 * nz0).sqrt()
            let mut nx = nx0 / nlen0
            let mut ny = ny0 / nlen0
            let mut nz = nz0 / nlen0

            let mut ar = sample_baked_f(terrain.albedo_r, tw, th_grid, hx, hz)
            let mut ag = sample_baked_f(terrain.albedo_g, tw, th_grid, hx, hz)
            let mut ab = sample_baked_f(terrain.albedo_b, tw, th_grid, hx, hz)
            let mut rough = sample_baked_f(
              terrain.roughness,
              tw,
              th_grid,
              hx,
              hz,
            )
            let mut wet = sample_baked_f(terrain.wetness, tw, th_grid, hx, hz)
            let kind = terrain.kind[tidx]

            // Analytical high-res rock cracks (zero pixelation!) & fine dry sand grain glints
            if kind == b'\x02' || kind == b'\x03' {
              let crack = rock_cracks(hx * (1.35 : Float), hz * (1.35 : Float))
              let crevice = (0.34 : Float) + (0.66 : Float) * crack
              let micro = (
                  fbm3(hx * (18.0 : Float), hz * (18.0 : Float)) - (0.5 : Float)
                ) *
                (0.18 : Float)
              ar = clamp_f(
                ar * crevice + micro * (0.10 : Float),
                (0.01 : Float),
                (0.9 : Float),
              )
              ag = clamp_f(
                ag * crevice + micro * (0.08 : Float),
                (0.01 : Float),
                (0.9 : Float),
              )
              ab = clamp_f(
                ab * crevice + micro * (0.06 : Float),
                (0.01 : Float),
                (0.9 : Float),
              )
              nx = nx + micro * (0.28 : Float)
              nz = nz - micro * (0.24 : Float)
              let nl = (nx * nx + ny * ny + nz * nz).sqrt()
              nx = nx / nl
              ny = ny / nl
              nz = nz / nl
            } else if kind == b'\x01' && scene == SceneId::Water {
              // Subtle crisp sparkling sand grains & delicate scattered shore pebbles
              let gx_i = Float::from_double(
                @math.floor((hx * (120.0 : Float)).to_double()),
              )
              let gz_i = Float::from_double(
                @math.floor((hz * (120.0 : Float)).to_double()),
              )
              let gr = hash21(gx_i, gz_i)
              if gr > (0.986 : Float) && wet < (0.35 : Float) {
                ar = ar + (0.26 : Float)
                ag = ag + (0.24 : Float)
                ab = ab + (0.18 : Float)
              }
              let grain_n = (
                  vnoise2(hx * (42.0 : Float), hz * (42.0 : Float)) -
                  (0.5 : Float)
                ) *
                (0.08 : Float)
              nx = nx + grain_n
              nz = nz - grain_n * (0.7 : Float)
              let nl = (nx * nx + ny * ny + nz * nz).sqrt()
              nx = nx / nl
              ny = ny / nl
              nz = nz / nl
            }

            // Analytical crisp fern frond shadows cast down-left onto the golden sand!
            if scene == SceneId::Water &&
              shadows_on &&
              hz < (0.22 : Float) &&
              hx > (-0.10 : Float) {
              let sx = hx + sun_x * (0.22 : Float)
              let sz = hz + sun_z * (0.22 : Float)
              let (fs_a, _, _) = eval_water_foliage_analytic(sx, sz)
              if fs_a > (0.12 : Float) {
                sh_val = sh_val * ((1.0 : Float) - fs_a * (0.76 : Float))
              }
            }

            // Crisp analytical lush fern fronds & grass tufts overlaid cleanly above the sand/rock!
            if scene == SceneId::Water {
              let (fa, _, ft) = eval_water_foliage_analytic(hx, hz)
              if fa > (0.18 : Float) {
                let fern_r = lerp_f((0.035 : Float), (0.14 : Float), ft)
                let fern_g = lerp_f((0.12 : Float), (0.34 : Float), ft)
                let fern_b = lerp_f((0.02 : Float), (0.065 : Float), ft)
                ar = lerp_f(ar, fern_r, fa)
                ag = lerp_f(ag, fern_g, fa)
                ab = lerp_f(ab, fern_b, fa)
                rough = lerp_f(rough, (0.58 : Float), fa)
                wet = lerp_f(wet, (0.12 : Float), fa)
                nx = lerp_f(nx, (0.15 : Float), fa * (0.5 : Float))
                ny = lerp_f(ny, (0.95 : Float), fa * (0.5 : Float))
                nz = lerp_f(nz, (-0.18 : Float), fa * (0.5 : Float))
              }
            }

            let ndl = clamp_f(
              nx * sun_x + ny * sun_y + nz * sun_z,
              (0.0 : Float),
              (1.0 : Float),
            )
            let hx_v = sun_x - rdx
            let hy_v = sun_y - rdy
            let hz_v = sun_z - rdz
            let inv_h = (1.0 : Float) /
              (hx_v * hx_v + hy_v * hy_v + hz_v * hz_v).sqrt()
            let ndh = clamp_f(
              (nx * hx_v + ny * hy_v + nz * hz_v) * inv_h,
              (0.0 : Float),
              (1.0 : Float),
            )
            let shininess = lerp_f((96.0 : Float), (12.0 : Float), rough)
            let spec_pow = Float::from_double(
              @math.pow(ndh.to_double(), shininess.to_double()),
            )
            let spec_k = lerp_f((0.04 : Float), (0.95 : Float), wet) * sh_val

            match debug_view {
              TerrainAlbedo => {
                out_r = ar
                out_g = ag
                out_b = ab
              }
              SurfaceNormals => {
                out_r = nx * (0.5 : Float) + (0.5 : Float)
                out_g = ny * (0.5 : Float) + (0.5 : Float)
                out_b = nz * (0.5 : Float) + (0.5 : Float)
              }
              FluidDepth => {
                out_r = (0.03 : Float)
                out_g = (0.04 : Float)
                out_b = (0.06 : Float)
              }
              FoamMask => {
                out_r = (0.0 : Float)
                out_g = (0.0 : Float)
                out_b = (0.0 : Float)
              }
              ShadowsAO => {
                let s = sh_val * ao_val
                out_r = s
                out_g = s
                out_b = s
              }
              Final => {
                let mut bounce_r : Float = 0.0
                let mut bounce_g : Float = 0.0
                let mut bounce_b : Float = 0.0
                if scene == SceneId::Lava {
                  let h_cur = sample_terrain_height(terrain, hx, hz)
                  let near_lava = smoothstep_f(
                    (0.58 : Float),
                    (0.04 : Float),
                    h_cur,
                  )
                  bounce_r = near_lava * (0.85 : Float)
                  bounce_g = near_lava * (0.22 : Float)
                  bounce_b = near_lava * (0.04 : Float)
                }
                let lit = ndl * sh_val
                out_r = ar * (amb_r * ao_val + sun_r * lit + bounce_r) +
                  spec_pow * spec_k * sun_r
                out_g = ag * (amb_g * ao_val + sun_g * lit + bounce_g) +
                  spec_pow * spec_k * sun_g
                out_b = ab * (amb_b * ao_val + sun_b * lit + bounce_b) +
                  spec_pow * spec_k * sun_b
              }
            }
          } else {
            // LIVE FLUID SURFACE SHADING (Water / Slime / Lava)
            let h_bed = sample_terrain_height(terrain, hx, hz)
            let h_surf = self.sample_water_surface_y(hx, hz, sea)
            let depth = clamp_f(h_surf - h_bed, (0.008 : Float), (1.45 : Float))
            let vx = sample_sim_field(self.fluid_vel_x, sim_w, sim_h, hx, hz)
            let vz = sample_sim_field(self.fluid_vel_z, sim_w, sim_h, hx, hz)
            let raw_foam = sample_sim_field(
              self.fluid_foam,
              sim_w,
              sim_h,
              hx,
              hz,
            )
            let temp = sample_sim_field(self.fluid_temp, sim_w, sim_h, hx, hz)

            // Smooth physical water surface normal from eta gradient + fine capillary waves
            let eps : Float = 0.045
            let e_l = self.sample_water_surface_y(hx - eps, hz, sea)
            let e_r = self.sample_water_surface_y(hx + eps, hz, sea)
            let e_u = self.sample_water_surface_y(hx, hz - eps, sea)
            let e_d = self.sample_water_surface_y(hx, hz + eps, sea)
            let rip_amp : Float = match scene {
              Water => (0.12 : Float)
              Slime => (0.05 : Float)
              Lava => (0.08 : Float)
            }
            let r1 = Float::from_double(
              @math.cos(
                (hx * (13.0 : Float) - hz * (9.5 : Float) + t * (3.2 : Float)).to_double(),
              ),
            )
            let r2 = Float::from_double(
              @math.sin(
                (hx * (8.5 : Float) + hz * (14.5 : Float) - t * (2.6 : Float)).to_double(),
              ),
            )
            let gx = (e_r - e_l) / ((2.0 : Float) * eps) + r1 * rip_amp
            let gz = (e_d - e_u) / ((2.0 : Float) * eps) + r2 * rip_amp
            let inv_n = (1.0 : Float) /
              (gx * gx + (1.0 : Float) + gz * gz).sqrt()
            let nx = -gx * inv_n
            let ny = inv_n
            let nz = -gz * inv_n

            // Feather shoreline foam organically into the curved beach edge (zero hard straight cut!)
            let edge_feather = smoothstep_f(
              (0.008 : Float),
              (0.055 : Float),
              depth,
            )
            let shore_edge = smoothstep_f(
                (0.14 : Float),
                (0.015 : Float),
                depth,
              ) *
              edge_feather *
              (0.52 : Float)
            let eff_foam = clamp_f(
              (
                raw_foam * ((0.35 : Float) + (0.65 : Float) * edge_feather) +
                shore_edge
              ) *
              foam_mult,
              (0.0 : Float),
              (1.0 : Float),
            )
            let (foam_alpha, foam_crest) = sample_foam_lace(
              hx, hz, vx, vz, t, eff_foam,
            )

            match debug_view {
              FluidDepth => {
                let d_norm = clamp_f(
                  depth * (1.25 : Float),
                  (0.0 : Float),
                  (1.0 : Float),
                )
                out_r = smoothstep_f((0.45 : Float), (1.0 : Float), d_norm) *
                  (1.1 : Float)
                out_g = Float::from_double(
                    @math.sin((d_norm * (3.14159 : Float)).to_double()),
                  ) *
                  (0.95 : Float)
                out_b = ((1.0 : Float) - d_norm * (0.45 : Float)) *
                  (0.95 : Float)
              }
              SurfaceNormals => {
                out_r = nx * (0.5 : Float) + (0.5 : Float)
                out_g = ny * (0.5 : Float) + (0.5 : Float)
                out_b = nz * (0.5 : Float) + (0.5 : Float)
              }
              FoamMask => {
                out_r = foam_alpha * (0.92 : Float)
                out_g = foam_alpha * (0.98 : Float)
                out_b = foam_alpha
              }
              TerrainAlbedo => {
                out_r = sample_baked_f(terrain.albedo_r, tw, th_grid, hx, hz)
                out_g = sample_baked_f(terrain.albedo_g, tw, th_grid, hx, hz)
                out_b = sample_baked_f(terrain.albedo_b, tw, th_grid, hx, hz)
              }
              ShadowsAO => {
                let s = sh_val * ao_val
                out_r = s
                out_g = s
                out_b = s
              }
              Final => {
                let ndv = clamp_f(
                  -(nx * rdx + ny * rdy + nz * rdz),
                  (0.02 : Float),
                  (1.0 : Float),
                )
                let ndl = clamp_f(
                  nx * sun_x + ny * sun_y + nz * sun_z,
                  (0.0 : Float),
                  (1.0 : Float),
                )
                let hx_v = sun_x - rdx
                let hy_v = sun_y - rdy
                let hz_v = sun_z - rdz
                let inv_h = (1.0 : Float) /
                  (hx_v * hx_v + hy_v * hy_v + hz_v * hz_v).sqrt()
                let ndh = clamp_f(
                  (nx * hx_v + ny * hy_v + nz * hz_v) * inv_h,
                  (0.0 : Float),
                  (1.0 : Float),
                )

                match scene {
                  Water => {
                    // Refracted seabed lookup (bilinear, zero texel blockiness!)
                    let refr_off = depth * (0.16 : Float) * refract_mult
                    let bx = hx + (rdx + nx * (0.35 : Float)) * refr_off
                    let bz = hz + (rdz + nz * (0.35 : Float)) * refr_off
                    let b_sh = if shadows_on {
                      sample_baked_f(terrain.shadow, tw, th_grid, bx, bz)
                    } else {
                      (1.0 : Float)
                    }
                    let b_ar = sample_baked_f(
                      terrain.albedo_r,
                      tw,
                      th_grid,
                      bx,
                      bz,
                    )
                    let b_ag = sample_baked_f(
                      terrain.albedo_g,
                      tw,
                      th_grid,
                      bx,
                      bz,
                    )
                    let b_ab = sample_baked_f(
                      terrain.albedo_b,
                      tw,
                      th_grid,
                      bx,
                      bz,
                    )
                    let caust = sample_caustics(bx, bz, t) *
                      caustics_mult *
                      b_sh *
                      smoothstep_f((0.92 : Float), (0.04 : Float), depth)
                    let bed_r = b_ar * (amb_r + sun_r * b_sh * (0.70 : Float)) +
                      caust * (0.06 : Float)
                    let bed_g = b_ag * (amb_g + sun_g * b_sh * (0.85 : Float)) +
                      caust * (0.34 : Float)
                    let bed_b = b_ab * (amb_b + sun_b * b_sh * (0.80 : Float)) +
                      caust * (0.28 : Float)

                    // Deep jewel emerald-teal Beer-Lambert optical absorption!
                    let opt_d = depth * (3.1 : Float)
                    let tr_r = Float::from_double(
                      @math.exp((-opt_d * (2.8 : Float)).to_double()),
                    )
                    let tr_g = Float::from_double(
                      @math.exp((-opt_d * (0.62 : Float)).to_double()),
                    )
                    let tr_b = Float::from_double(
                      @math.exp((-opt_d * (0.82 : Float)).to_double()),
                    )

                    // Deep cliff shadow creates moody dark pocket on mid-left, glowing emerald on sunlit lower-left!
                    let cliff_pocket = smoothstep_f(
                      (-0.45 : Float),
                      (0.42 : Float),
                      hz,
                    )
                    let scatter_lit = ((0.06 : Float) + (0.94 : Float) * sh_val) *
                      ((0.22 : Float) + (0.78 : Float) * cliff_pocket)
                    let scat_r = (0.008 : Float) * scatter_lit
                    let scat_g = (0.24 : Float) * scatter_lit
                    let scat_b = (0.18 : Float) * scatter_lit

                    let water_r = bed_r * tr_r + scat_r * ((1.0 : Float) - tr_r)
                    let water_g = bed_g * tr_g + scat_g * ((1.0 : Float) - tr_g)
                    let water_b = bed_b * tr_b + scat_b * ((1.0 : Float) - tr_b)

                    let fres = (0.025 : Float) +
                      (0.975 : Float) *
                      Float::from_double(
                        @math.pow(((1.0 : Float) - ndv).to_double(), 5.0),
                      )
                    let spec = Float::from_double(
                        @math.pow(ndh.to_double(), 120.0),
                      ) *
                      ((0.85 : Float) + bloom_mult * (0.55 : Float)) *
                      sh_val
                    let env_r = (0.06 : Float) * sh_val + (0.012 : Float)
                    let env_g = (0.10 : Float) * sh_val + (0.022 : Float)
                    let env_b = (0.12 : Float) * sh_val + (0.032 : Float)
                    let mut col_r = lerp_f(
                        water_r,
                        env_r,
                        fres * (0.58 : Float),
                      ) +
                      spec * sun_r
                    let mut col_g = lerp_f(
                        water_g,
                        env_g,
                        fres * (0.58 : Float),
                      ) +
                      spec * sun_g
                    let mut col_b = lerp_f(
                        water_b,
                        env_b,
                        fres * (0.58 : Float),
                      ) +
                      spec * sun_b

                    // Swirling frosted whitewater foam with sunlit bright crests & cool teal-slate shadows!
                    if foam_alpha > (0.01 : Float) {
                      let foam_sun = (0.24 : Float) +
                        (0.76 : Float) *
                        sh_val *
                        ((0.50 : Float) + (0.50 : Float) * ndl)
                      let fm_r = lerp_f(
                          (0.46 : Float),
                          (0.98 : Float),
                          foam_crest,
                        ) *
                        foam_sun
                      let fm_g = lerp_f(
                          (0.56 : Float),
                          (1.00 : Float),
                          foam_crest,
                        ) *
                        foam_sun
                      let fm_b = lerp_f(
                          (0.58 : Float),
                          (0.99 : Float),
                          foam_crest,
                        ) *
                        foam_sun
                      col_r = lerp_f(col_r, fm_r, foam_alpha)
                      col_g = lerp_f(col_g, fm_g, foam_alpha)
                      col_b = lerp_f(col_b, fm_b, foam_alpha)
                    }
                    out_r = col_r
                    out_g = col_g
                    out_b = col_b
                  }
                  Slime => {
                    let opt_d = depth * (2.6 : Float)
                    let tr = Float::from_double(
                      @math.exp((-opt_d * (0.9 : Float)).to_double()),
                    )
                    let sss = smoothstep_f(
                        (0.65 : Float),
                        (0.05 : Float),
                        depth,
                      ) *
                      ((0.45 : Float) + (0.55 : Float) * sh_val)
                    let fres = (0.06 : Float) +
                      (0.94 : Float) *
                      Float::from_double(
                        @math.pow(((1.0 : Float) - ndv).to_double(), 4.0),
                      )
                    let clearcoat = Float::from_double(
                        @math.pow(ndh.to_double(), 140.0),
                      ) *
                      ((1.35 : Float) + bloom_mult * (0.8 : Float))
                    let base_r = lerp_f((0.05 : Float), (0.32 : Float), sss) *
                      ((0.4 : Float) + (0.6 : Float) * ndl)
                    let base_g = lerp_f((0.34 : Float), (0.96 : Float), sss) *
                      ((0.45 : Float) + (0.55 : Float) * ndl)
                    let base_b = lerp_f((0.04 : Float), (0.12 : Float), sss) *
                      ((0.4 : Float) + (0.6 : Float) * ndl)
                    let mut col_r = lerp_f(
                        base_r,
                        sample_baked_f(terrain.albedo_r, tw, th_grid, hx, hz) *
                        (0.6 : Float),
                        tr * (0.35 : Float),
                      ) +
                      fres * (0.28 : Float) +
                      clearcoat
                    let mut col_g = lerp_f(
                        base_g,
                        sample_baked_f(terrain.albedo_g, tw, th_grid, hx, hz) *
                        (0.8 : Float),
                        tr * (0.35 : Float),
                      ) +
                      fres * (0.65 : Float) +
                      clearcoat
                    let mut col_b = lerp_f(
                        base_b,
                        sample_baked_f(terrain.albedo_b, tw, th_grid, hx, hz) *
                        (0.6 : Float),
                        tr * (0.35 : Float),
                      ) +
                      fres * (0.22 : Float) +
                      clearcoat
                    if foam_alpha > (0.01 : Float) {
                      col_r = lerp_f(
                        col_r,
                        (0.72 : Float),
                        foam_alpha * (0.72 : Float),
                      )
                      col_g = lerp_f(
                        col_g,
                        (1.14 : Float),
                        foam_alpha * (0.72 : Float),
                      )
                      col_b = lerp_f(
                        col_b,
                        (0.45 : Float),
                        foam_alpha * (0.72 : Float),
                      )
                    }
                    out_r = col_r
                    out_g = col_g
                    out_b = col_b
                  }
                  Lava => {
                    let flow_x = hx - vx * t * (0.35 : Float)
                    let flow_z = hz - vz * t * (0.35 : Float)
                    let crust_crack = rock_cracks(
                      flow_x * (2.4 : Float),
                      flow_z * (2.4 : Float),
                    )
                    let crust_noise = fbm3(
                      flow_x * (3.2 : Float),
                      flow_z * (3.2 : Float),
                    )
                    let heat = clamp_f(
                      temp *
                      (
                        (0.42 : Float) +
                        (0.85 : Float) * ((1.0 : Float) - crust_crack)
                      ) +
                      ((0.46 : Float) - crust_noise) * (0.34 : Float),
                      (0.0 : Float),
                      (1.35 : Float),
                    )
                    let crust_mask = smoothstep_f(
                      (0.64 : Float),
                      (0.34 : Float),
                      heat,
                    )
                    let glow = ((1.22 : Float) + bloom_mult * (1.25 : Float)) *
                      (if hdr { (1.45 : Float) } else { (1.0 : Float) })
                    let lava_r = smoothstep_f(
                        (0.06 : Float),
                        (0.58 : Float),
                        heat,
                      ) *
                      (2.3 : Float) *
                      glow
                    let lava_g = smoothstep_f(
                        (0.38 : Float),
                        (0.96 : Float),
                        heat,
                      ) *
                      (1.48 : Float) *
                      glow
                    let lava_b = smoothstep_f(
                        (0.78 : Float),
                        (1.24 : Float),
                        heat,
                      ) *
                      (0.85 : Float) *
                      glow
                    let crust_lit = (0.025 : Float) + (0.08 : Float) * ndl
                    out_r = lerp_f(
                      lava_r,
                      crust_lit * (1.2 : Float),
                      crust_mask,
                    )
                    out_g = lerp_f(
                      lava_g,
                      crust_lit * (0.85 : Float),
                      crust_mask,
                    )
                    out_b = lerp_f(
                      lava_b,
                      crust_lit * (0.85 : Float),
                      crust_mask,
                    )
                  }
                }
              }
            }
          }
        }
      }

      if debug_view == DebugView::Final {
        let vx_n = u - (0.5 : Float)
        let vy_n = v - (0.5 : Float)
        let vig = (1.0 : Float) -
          clamp_f(
            (vx_n * vx_n + vy_n * vy_n) * (0.55 : Float),
            (0.0 : Float),
            (0.30 : Float),
          )
        out_r = out_r * vig
        out_g = out_g * vig
        out_b = out_b * vig
      }

      let dst = row_off + px * 4
      if debug_view == DebugView::Final {
        buf[dst] = tonemap_to_byte(out_r, exposure, hdr)
        buf[dst + 1] = tonemap_to_byte(out_g, exposure, hdr)
        buf[dst + 2] = tonemap_to_byte(out_b, exposure, hdr)
        buf[dst + 3] = b'\xFF'
      } else {
        let br = clamp_f(out_r, (0.0 : Float), (1.0 : Float)) * (255.0 : Float)
        let bg = clamp_f(out_g, (0.0 : Float), (1.0 : Float)) * (255.0 : Float)
        let bb = clamp_f(out_b, (0.0 : Float), (1.0 : Float)) * (255.0 : Float)
        buf[dst] = br.to_int().to_byte()
        buf[dst + 1] = bg.to_int().to_byte()
        buf[dst + 2] = bb.to_int().to_byte()
        buf[dst + 3] = b'\xFF'
      }
    }
  }

  let rgba = Bytes::from_array(buf)
  let _ = @engine_core.update_streaming_surface(self.surface_id, rw, rh, rgba)
  self.frame_rev.update(fn(rev) { rev + 1 })
}
