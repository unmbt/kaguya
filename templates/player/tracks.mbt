///|
/// Track metadata and visual palette modeled on `skathi-player`.
#derive(Eq, Debug)
pub(all) struct TrackInfo {
  id : String
  title : String
  artist : String
  album : String
  duration_s : Float
  bpm : Int32
  palette_primary : @ui_protocol.Color
  palette_secondary : @ui_protocol.Color
  palette_accent : @ui_protocol.Color
  palette_heat : Float
}

///|
/// Built-in demo tracks matching `skathi-player`'s catalog and pastel-to-ember palettes.
pub fn demo_tracks() -> Array[TrackInfo] {
  [
    {
      id: "neon-petals",
      title: "Neon Petals!!",
      artist: "Neonbell feat. lunaecho",
      album: "Digital Flora EP",
      duration_s: 44.6,
      bpm: 128,
      palette_primary: @ui_protocol.Color::hex(0x4FC3F7U),
      palette_secondary: @ui_protocol.Color::hex(0x6F6CF0U),
      palette_accent: @ui_protocol.Color::hex(0xD8F55AU),
      palette_heat: 0.30,
    },
    {
      id: "sugar-halo",
      title: "Sugar Halo",
      artist: "Mochimochi feat. skathi",
      album: "Sugar Halo",
      duration_s: 44.25,
      bpm: 124,
      palette_primary: @ui_protocol.Color::hex(0xFF9EC4U),
      palette_secondary: @ui_protocol.Color::hex(0xC8B6FFU),
      palette_accent: @ui_protocol.Color::hex(0xFFB3D4U),
      palette_heat: 0.35,
    },
    {
      id: "oh-yes",
      title: "Oh yes",
      artist: "Static Lilac",
      album: "Channel Surf",
      duration_s: 43.98,
      bpm: 118,
      palette_primary: @ui_protocol.Color::hex(0xE7B7CCU),
      palette_secondary: @ui_protocol.Color::hex(0xB69BE0U),
      palette_accent: @ui_protocol.Color::hex(0xE9D9F5U),
      palette_heat: 0.30,
    },
    {
      id: "skathi",
      title: "Skathi",
      artist: "Lumi Wolf",
      album: "Aurora EP",
      duration_s: 46.2,
      bpm: 132,
      palette_primary: @ui_protocol.Color::hex(0x8FB0FFU),
      palette_secondary: @ui_protocol.Color::hex(0xC9A7F5U),
      palette_accent: @ui_protocol.Color::hex(0xF5E27AU),
      palette_heat: 0.30,
    },
    {
      id: "emberline",
      title: "Emberline",
      artist: "Cinder Hollow",
      album: "Emberline · MMXXVI",
      duration_s: 54.93,
      bpm: 140,
      palette_primary: @ui_protocol.Color::hex(0xFF9A4DU),
      palette_secondary: @ui_protocol.Color::hex(0xE0502AU),
      palette_accent: @ui_protocol.Color::hex(0xFFB36BU),
      palette_heat: 0.55,
    },
    {
      id: "demons",
      title: "Demons...",
      artist: "Hellforge Unit",
      album: "Demons...",
      duration_s: 45.0,
      bpm: 150,
      palette_primary: @ui_protocol.Color::hex(0xFF5526U),
      palette_secondary: @ui_protocol.Color::hex(0xB8201CU),
      palette_accent: @ui_protocol.Color::hex(0xFF6B35U),
      palette_heat: 0.90,
    },
  ]
}

///|
fn clamp_unit_d(v : Double) -> Double {
  if v < 0.0 {
    0.0
  } else if v > 1.0 {
    1.0
  } else {
    v
  }
}

///|
/// Synthesize 24 normalized FFT frequency bins (`0.0..1.0`) for `track_idx` at `elapsed_s`.
/// Sculpts expressive top bass peaks, wide sweeping mid-range wings, and tapering treble
/// matching `player.png`. Returns all zeros when `playing` is `false`.
pub fn compute_track_fft(
  track_idx : Int32,
  elapsed_s : Float,
  playing : Bool,
) -> Array[Float] {
  if !playing {
    return Array::make(24, (0.0 : Float))
  }
  let tracks = demo_tracks()
  let safe_idx = if tracks.length() == 0 {
    0
  } else {
    let m = track_idx % tracks.length()
    if m < 0 {
      m + tracks.length()
    } else {
      m
    }
  }
  let bpm = if tracks.length() > 0 {
    tracks[safe_idx].bpm.to_double()
  } else {
    128.0
  }
  let t = elapsed_s.to_double()
  let beat_hz = bpm / 60.0
  let seed = safe_idx.to_double() * 1.37 + 0.45
  let beat_wave = @math.sin(t * beat_hz * 6.28318530718) * 0.5 + 0.5
  let kick = beat_wave * beat_wave * beat_wave
  let bins : Array[Float] = Array(capacity=24)
  for i in 0..<24 {
    let fi = i.to_double()
    let norm = fi / 23.0
    let harmonic_a = @math.sin(fi * 0.58 + t * (2.8 + beat_hz * 0.72) + seed) *
      0.5 +
      0.5
    let harmonic_b = @math.cos(fi * 1.15 - t * (4.1 + seed * 0.4) + seed * 1.7) *
      0.5 +
      0.5
    let shimmer = @math.sin(fi * 2.25 + t * (7.5 + beat_hz) + seed * 2.3) * 0.5 +
      0.5
    // Expressive top bass lobe (bins 0..4)
    let bass_d = norm / 0.19
    let bass_lobe = if bass_d < 1.2 {
      let c = 1.0 - bass_d * 0.78
      if c > 0.0 {
        c
      } else {
        0.0
      }
    } else {
      0.0
    }
    // Dramatic mid-range wing lobe (centered near norm = 0.46, bins 8..15)
    let mid_diff = (norm - 0.46) / 0.24
    let mid_lobe = 1.0 - mid_diff * mid_diff
    let clamped_mid = if mid_lobe > 0.0 { mid_lobe } else { 0.0 }
    // Subtle lower-treble tail
    let treble_rolloff = 1.0 - norm * 0.55
    let mag = (
        0.12 +
        bass_lobe * (0.46 * kick + 0.26 * harmonic_a) +
        clamped_mid * (0.58 * harmonic_a + 0.26 * harmonic_b) +
        norm * 0.22 * shimmer
      ) *
      treble_rolloff
    bins.push(Float::from_double(clamp_unit_d(mag)))
  }
  bins
}

///|
/// Average low-frequency energy across the first 4 FFT bins (`0.0..1.0`).
pub fn bass_energy(bins : Array[Float]) -> Float {
  let n = if bins.length() < 4 { bins.length() } else { 4 }
  if n == 0 {
    return (0.0 : Float)
  }
  let mut sum : Float = 0.0
  for i in 0..<n {
    sum = sum + bins[i]
  }
  sum / Float::from_int(n)
}

///|
/// Format seconds as `M:SS` (e.g. `0:44`, `1:05`).
pub fn format_duration(seconds : Float) -> String {
  let clamped = if seconds < (0.0 : Float) { (0.0 : Float) } else { seconds }
  let total = clamped.to_int()
  let mins = total / 60
  let secs = total % 60
  if secs < 10 {
    "\{mins}:0\{secs}"
  } else {
    "\{mins}:\{secs}"
  }
}
