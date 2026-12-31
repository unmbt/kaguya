///|
/// Reactive playback, library, and pre-decoded cover art state for Kaguya Player.
pub struct PlayerState {
  tracks : Array[TrackInfo]
  covers : Map[String, (Bytes, Int32, Int32)]
  current_index : @ui_reactive.Signal[Int32]
  playing : @ui_reactive.Signal[Bool]
  elapsed_s : @ui_reactive.Signal[Float]
  progress_ratio : @ui_reactive.Signal[Float]
  volume : @ui_reactive.Signal[Float]
  muted : @ui_reactive.Signal[Bool]
  shuffle : @ui_reactive.Signal[Bool]
  repeat_one : @ui_reactive.Signal[Bool]
  nav_filter : @ui_reactive.Signal[String]
  favorites : @ui_reactive.Signal[Array[String]]
  recent_ids : @ui_reactive.Signal[Array[String]]
  beat_time : @ui_reactive.Signal[Float]
  kick_time : @ui_reactive.Signal[Float]
  hearts_born : @ui_reactive.Signal[Float]
  hearts_origin_x : @ui_reactive.Signal[Float]
  hearts_origin_bottom : @ui_reactive.Signal[Float]
  mut bass_avg : Float
  fft_bins : @ui_reactive.Signal[Array[Float]]
}

///|
fn clamp_f(v : Float, lo : Float, hi : Float) -> Float {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn wrap_index(idx : Int32, len : Int32) -> Int32 {
  if len <= 0 {
    0
  } else {
    let m = idx % len
    if m < 0 {
      m + len
    } else {
      m
    }
  }
}

///|
fn push_recent_id(existing : Array[String], id : String) -> Array[String] {
  let next : Array[String] = [id]
  for item in existing {
    if item != id && next.length() < 4 {
      next.push(item)
    }
  }
  next
}

///|
/// Create a new `PlayerState` pre-populated with demo tracks, favorites, and initial FFT spectrum.
/// Defaults to track `5` (`"Demons..."` by `"Hellforge Unit"`, warm ember-orange palette) matching `player.png`.
/// Pass pre-decoded RGBA cover artwork in `covers` (defaults to empty map for pure/Headless fallback).
pub fn PlayerState::new(
  initial_track~ : Int32 = 5,
  initial_playing~ : Bool = true,
  covers~ : Map[String, (Bytes, Int32, Int32)] = Map([]),
) -> PlayerState {
  let tracks = demo_tracks()
  let idx = wrap_index(initial_track, tracks.length())
  let initial_id = if tracks.length() > 0 { tracks[idx].id } else { "" }
  let init_recent : Array[String] = if initial_id == "demons" {
    ["demons", "sugar-halo"]
  } else if initial_id.length() > 0 {
    [initial_id]
  } else {
    []
  }
  let init_elapsed : Float = if initial_playing { 3.0 } else { 0.0 }
  let init_ratio : Float = if tracks.length() > 0 &&
    tracks[idx].duration_s > (0.0 : Float) {
    clamp_f(init_elapsed / tracks[idx].duration_s, 0.0, 1.0)
  } else {
    0.0
  }
  let init_bins = compute_track_fft(idx, init_elapsed, initial_playing)
  {
    tracks,
    covers,
    current_index: @ui_reactive.use_signal(idx),
    playing: @ui_reactive.use_signal(initial_playing),
    elapsed_s: @ui_reactive.use_signal(init_elapsed),
    progress_ratio: @ui_reactive.use_signal(init_ratio),
    volume: @ui_reactive.use_signal((0.78 : Float)),
    muted: @ui_reactive.use_signal(false),
    shuffle: @ui_reactive.use_signal(false),
    repeat_one: @ui_reactive.use_signal(true),
    nav_filter: @ui_reactive.use_signal("all"),
    favorites: @ui_reactive.use_signal(["neon-petals"]),
    recent_ids: @ui_reactive.use_signal(init_recent),
    beat_time: @ui_reactive.use_signal((0.0 : Float)),
    kick_time: @ui_reactive.use_signal((-1000.0 : Float)),
    hearts_born: @ui_reactive.use_signal((-10000.0 : Float)),
    hearts_origin_x: @ui_reactive.use_signal((263.0 : Float)),
    hearts_origin_bottom: @ui_reactive.use_signal((38.0 : Float)),
    bass_avg: bass_energy(init_bins),
    fft_bins: @ui_reactive.use_signal(init_bins),
  }
}

///|
/// Look up pre-decoded RGBA cover artwork for `track_id`, if loaded by the native host.
pub fn PlayerState::cover_for(
  self : PlayerState,
  track_id : String,
) -> (Bytes, Int32, Int32)? {
  self.covers.get(track_id)
}

///|
/// Read the active `TrackInfo` with reactive dependency tracking.
pub fn PlayerState::current_track(self : PlayerState) -> TrackInfo {
  let idx = wrap_index(self.current_index.get(), self.tracks.length())
  self.tracks[idx]
}

///|
/// Read the active `TrackInfo` without reactive dependency tracking.
pub fn PlayerState::current_track_peek(self : PlayerState) -> TrackInfo {
  let idx = wrap_index(self.current_index.peek(), self.tracks.length())
  self.tracks[idx]
}

///|
/// Return whether `track_id` is in `favorites` (tracked).
pub fn PlayerState::is_favorite(self : PlayerState, track_id : String) -> Bool {
  self.favorites.get().contains(track_id)
}

///|
/// Return whether `track_id` is in `favorites` (untracked).
pub fn PlayerState::is_favorite_peek(
  self : PlayerState,
  track_id : String,
) -> Bool {
  self.favorites.peek().contains(track_id)
}

///|
/// Return recently played `(original_index, TrackInfo)` pairs (up to 4 items, tracked).
pub fn PlayerState::recent_tracks(
  self : PlayerState,
) -> Array[(Int32, TrackInfo)] {
  let recents = self.recent_ids.get()
  let out : Array[(Int32, TrackInfo)] = []
  for rid in recents {
    if out.length() >= 4 {
      break
    }
    for i in 0..<self.tracks.length() {
      let t = self.tracks[i]
      if t.id == rid {
        out.push((i, t))
        break
      }
    }
  }
  out
}

///|
/// Return filtered `(original_index, TrackInfo)` pairs for the active sidebar library view.
pub fn PlayerState::filtered_tracks(
  self : PlayerState,
) -> Array[(Int32, TrackInfo)] {
  let filter = self.nav_filter.get()
  let out : Array[(Int32, TrackInfo)] = []
  if filter == "liked" || filter == "favorites" {
    let favs = self.favorites.get()
    for i in 0..<self.tracks.length() {
      let t = self.tracks[i]
      if favs.contains(t.id) {
        out.push((i, t))
      }
    }
  } else if filter == "files" {
    // Local user-added files (empty by default until user imports files)
    ()
  } else if filter == "recent" {
    let recents = self.recent_ids.get()
    for rid in recents {
      for i in 0..<self.tracks.length() {
        let t = self.tracks[i]
        if t.id == rid {
          out.push((i, t))
          break
        }
      }
    }
  } else {
    for i in 0..<self.tracks.length() {
      out.push((i, self.tracks[i]))
    }
  }
  out
}

///|
/// Select a track by index, reset playback position, start playing, and record it in recent history.
pub fn PlayerState::select_track(self : PlayerState, index : Int32) -> Unit {
  let n = self.tracks.length()
  if n == 0 {
    return
  }
  let idx = wrap_index(index, n)
  let track = self.tracks[idx]
  @ui_reactive.batch(fn() {
    self.current_index.set(idx)
    self.elapsed_s.set((0.0 : Float))
    self.progress_ratio.set((0.0 : Float))
    self.playing.set(true)
    self.recent_ids.set(push_recent_id(self.recent_ids.peek(), track.id))
    self.fft_bins.set(compute_track_fft(idx, (0.0 : Float), true))
  })
}

///|
/// Toggle play/pause state and update the live spectrum immediately.
pub fn PlayerState::toggle_play(self : PlayerState) -> Unit {
  let next_playing = !self.playing.peek()
  let idx = self.current_index.peek()
  let elapsed = self.elapsed_s.peek()
  @ui_reactive.batch(fn() {
    self.playing.set(next_playing)
    self.fft_bins.set(compute_track_fft(idx, elapsed, next_playing))
  })
}

///|
/// Advance to the next track (respecting shuffle mode).
pub fn PlayerState::next_track(self : PlayerState) -> Unit {
  let n = self.tracks.length()
  if n == 0 {
    return
  }
  let cur = self.current_index.peek()
  let next_idx = if self.shuffle.peek() && n > 1 {
    let raw_ticks = (self.beat_time.peek() * (10.0 : Float)).to_int()
    let abs_ticks = if raw_ticks < 0 { -raw_ticks } else { raw_ticks }
    let step = 1 + (abs_ticks + 1) % (n - 1)
    wrap_index(cur + step, n)
  } else {
    wrap_index(cur + 1, n)
  }
  self.select_track(next_idx)
}

///|
/// Jump to the previous track (or restart the current track if elapsed > 3s).
pub fn PlayerState::prev_track(self : PlayerState) -> Unit {
  let n = self.tracks.length()
  if n == 0 {
    return
  }
  if self.elapsed_s.peek() > (3.5 : Float) {
    self.seek_ratio((0.0 : Float))
    return
  }
  let cur = self.current_index.peek()
  self.select_track(wrap_index(cur - 1, n))
}

///|
/// Trigger a 2.6-second candy hearts particle burst rising from `(origin_x, height - origin_from_bottom)`.
pub fn PlayerState::trigger_heart_burst(
  self : PlayerState,
  origin_x~ : Float = 263.0,
  origin_from_bottom~ : Float = 38.0,
) -> Unit {
  let prev = self.hearts_born.peek()
  let next : Float = if prev < (0.0 : Float) {
    (10.0 : Float)
  } else {
    prev + (10.0 : Float)
  }
  @ui_reactive.batch(fn() {
    self.hearts_origin_x.set(origin_x)
    self.hearts_origin_bottom.set(origin_from_bottom)
    self.hearts_born.set(next)
  })
}

///|
/// Toggle favorite status for `track_id` (defaults to the active track).
/// Fires a candy hearts burst whenever a track transitions to liked.
pub fn PlayerState::toggle_favorite(
  self : PlayerState,
  track_id? : String,
) -> Unit {
  let id = match track_id {
    Some(tid) => tid
    None => self.current_track_peek().id
  }
  let cur = self.favorites.peek()
  let next : Array[String] = []
  let mut found = false
  for item in cur {
    if item == id {
      found = true
    } else {
      next.push(item)
    }
  }
  if !found {
    next.push(id)
  }
  self.favorites.set(next)
  if !found {
    self.trigger_heart_burst()
  }
}

///|
/// Seek playback to a normalized progress ratio (`0.0..1.0`).
pub fn PlayerState::seek_ratio(self : PlayerState, ratio : Float) -> Unit {
  let r = clamp_f(ratio, (0.0 : Float), (1.0 : Float))
  let idx = self.current_index.peek()
  let track = self.current_track_peek()
  let next_elapsed = r * track.duration_s
  let is_playing = self.playing.peek()
  @ui_reactive.batch(fn() {
    self.elapsed_s.set(next_elapsed)
    self.progress_ratio.set(r)
    self.fft_bins.set(compute_track_fft(idx, next_elapsed, is_playing))
  })
}

///|
/// Set normalized output volume (`0.0..1.0`) and unmute when positive.
pub fn PlayerState::set_volume(self : PlayerState, vol : Float) -> Unit {
  let clamped = clamp_f(vol, (0.0 : Float), (1.0 : Float))
  @ui_reactive.batch(fn() {
    self.volume.set(clamped)
    if clamped > (0.0 : Float) {
      self.muted.set(false)
    }
  })
}

///|
/// Toggle muted output state.
pub fn PlayerState::toggle_mute(self : PlayerState) -> Unit {
  self.muted.set(!self.muted.peek())
}

///|
/// Toggle shuffle mode.
pub fn PlayerState::toggle_shuffle(self : PlayerState) -> Unit {
  self.shuffle.set(!self.shuffle.peek())
}

///|
/// Toggle repeat-one mode.
pub fn PlayerState::toggle_repeat(self : PlayerState) -> Unit {
  self.repeat_one.set(!self.repeat_one.peek())
}

///|
/// Set the active library navigation filter (`"all" | "liked" | "files" | "recent"`).
pub fn PlayerState::set_filter(self : PlayerState, filter : String) -> Unit {
  match filter {
    "liked" | "favorites" => self.nav_filter.set("liked")
    "files" => self.nav_filter.set("files")
    "recent" => self.nav_filter.set("recent")
    _ => self.nav_filter.set("all")
  }
}

///|
/// Advance playback clock, track progress, kick detection, and procedural 24-bin FFT
/// spectrum by `dt_s` seconds. Does nothing when paused or when `dt_s <= 0.0`.
pub fn PlayerState::tick(self : PlayerState, dt_s : Float) -> Unit {
  if dt_s <= (0.0 : Float) || !self.playing.peek() || self.tracks.length() == 0 {
    return
  }
  let n = self.tracks.length()
  let mut idx = wrap_index(self.current_index.peek(), n)
  let mut track = self.tracks[idx]
  let mut next_elapsed = self.elapsed_s.peek() + dt_s
  let next_beat = self.beat_time.peek() + dt_s
  let mut track_changed = false
  if track.duration_s > (0.0 : Float) && next_elapsed >= track.duration_s {
    if self.repeat_one.peek() {
      next_elapsed = next_elapsed - track.duration_s
      if next_elapsed >= track.duration_s {
        next_elapsed = (0.0 : Float)
      }
    } else {
      idx = if self.shuffle.peek() && n > 1 {
        let raw_ticks = (next_beat * (10.0 : Float)).to_int()
        let abs_ticks = if raw_ticks < 0 { -raw_ticks } else { raw_ticks }
        let step = 1 + (abs_ticks + 1) % (n - 1)
        wrap_index(idx + step, n)
      } else {
        wrap_index(idx + 1, n)
      }
      track = self.tracks[idx]
      next_elapsed = (0.0 : Float)
      track_changed = true
    }
  }
  let ratio = if track.duration_s > (0.0 : Float) {
    clamp_f(next_elapsed / track.duration_s, (0.0 : Float), (1.0 : Float))
  } else {
    (0.0 : Float)
  }
  let bins = compute_track_fft(idx, next_elapsed, true)
  let bass = bass_energy(bins)
  let prev_kick = self.kick_time.peek()
  let triggered_kick = bass > self.bass_avg * (1.22 : Float) + (0.08 : Float) &&
    next_beat - prev_kick > (0.28 : Float)
  self.bass_avg = self.bass_avg + (bass - self.bass_avg) * (0.08 : Float)
  @ui_reactive.batch(fn() {
    if track_changed {
      self.current_index.set(idx)
      self.recent_ids.set(push_recent_id(self.recent_ids.peek(), track.id))
    }
    if triggered_kick {
      self.kick_time.set(next_beat)
    }
    self.elapsed_s.set(next_elapsed)
    self.progress_ratio.set(ratio)
    self.beat_time.set(next_beat)
    self.fft_bins.set(bins)
  })
}
