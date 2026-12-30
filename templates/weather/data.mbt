///|
/// Weather condition categories driving sky/precipitation/glass shaders and UI icons.
#derive(Eq, Debug)
pub(all) enum WeatherCondition {
  Clear
  Cloudy
  Rain
  Snow
  Storm
}

///|
/// Time-of-day atmospheric lighting phase.
#derive(Eq, Debug)
pub(all) enum DayPhase {
  Dawn
  Day
  Dusk
  Night
}

///|
/// Active primary navigation view in the left floating icon rail.
#derive(Eq, Debug)
pub(all) enum WeatherView {
  Now
  Radar
  Calendar
  Charts
  Settings
}

///|
/// Single hourly forecast slot displayed in the Now hourly strip.
#derive(Eq, Debug)
pub(all) struct HourlySlot {
  label : String
  temp_c : Int32
  condition : WeatherCondition
  precip_pct : Int32
  is_day : Bool
}

///|
/// Single daily forecast row displayed in the 5-day card and 14-day calendar grid.
#derive(Eq, Debug)
pub(all) struct DailySlot {
  day : String
  date : String
  condition : WeatherCondition
  low_c : Int32
  high_c : Int32
  precip_pct : Int32
}

///|
/// Complete city weather dataset for offline-first deterministic previews and demos.
#derive(Eq, Debug)
pub(all) struct CityWeather {
  id : String
  name : String
  short_name : String
  region : String
  country : String
  lat_lon : String
  temp_c : Int32
  feels_like_c : Int32
  high_c : Int32
  low_c : Int32
  condition : WeatherCondition
  phase : DayPhase
  humidity : Int32
  wind_kmh : Int32
  wind_dir : String
  uv_index : Int32
  pressure_hpa : Int32
  visibility_km : Int32
  dew_point_c : Int32
  aqi : Int32
  sunrise : String
  sunset : String
  daylight_label : String
  sun_progress : Float
  radar_seed : Float
  nowcast_mm : Array[Float]
  hourly : Array[HourlySlot]
  hourly_24 : Array[Int32]
  precip_24 : Array[Int32]
  daily : Array[DailySlot]
}

///|
/// Atmospheric sky palette & precipitation shader parameters derived from `(condition, phase)`.
#derive(Eq, Debug)
pub(all) struct SkyPalette {
  top : (Float, Float, Float)
  mid : (Float, Float, Float)
  horizon : (Float, Float, Float)
  accent : (Float, Float, Float)
  precip_kind : Float
  precip_intensity : Float
  cloud_cover : Float
  sun_y : Float
  daylight : Float
  bg_fallback : @ui_protocol.Color
}

///|
/// Human-readable display label for a `WeatherCondition`.
pub fn condition_label(c : WeatherCondition) -> String {
  match c {
    Clear => "Sunny"
    Cloudy => "Partly Cloudy"
    Rain => "Light Rain"
    Snow => "Snow"
    Storm => "Thunderstorm"
  }
}

///|
/// Compact chip label for a `WeatherCondition`.
pub fn condition_short(c : WeatherCondition) -> String {
  match c {
    Clear => "Clear"
    Cloudy => "Cloudy"
    Rain => "Rain"
    Snow => "Snow"
    Storm => "Storm"
  }
}

///|
/// Parse a CLI or query string into a `WeatherCondition`.
pub fn condition_from_str(s : String) -> WeatherCondition? {
  match s {
    "clear" | "sunny" => Some(WeatherCondition::Clear)
    "cloudy" | "partly" | "fog" => Some(WeatherCondition::Cloudy)
    "rain" | "drizzle" => Some(WeatherCondition::Rain)
    "snow" => Some(WeatherCondition::Snow)
    "storm" | "thunderstorm" => Some(WeatherCondition::Storm)
    _ => None
  }
}

///|
/// Human-readable label for a `DayPhase`.
pub fn phase_label(p : DayPhase) -> String {
  match p {
    Dawn => "Dawn"
    Day => "Day"
    Dusk => "Dusk"
    Night => "Night"
  }
}

///|
/// Map a `DayPhase` to Skathi's normalized sun height (`-1.0` deep night .. `1.0` high noon).
pub fn phase_daylight(p : DayPhase) -> Float {
  match p {
    Dawn => 0.08
    Day => 0.78
    Dusk => -0.04
    Night => -0.82
  }
}

///|
/// Advance to the next `DayPhase` in chronological order.
pub fn phase_next(p : DayPhase) -> DayPhase {
  match p {
    Dawn => DayPhase::Day
    Day => DayPhase::Dusk
    Dusk => DayPhase::Night
    Night => DayPhase::Dawn
  }
}

///|
/// Parse a CLI or query string into a `DayPhase`.
pub fn phase_from_str(s : String) -> DayPhase? {
  match s {
    "dawn" | "sunrise" => Some(DayPhase::Dawn)
    "day" | "noon" => Some(DayPhase::Day)
    "dusk" | "sunset" => Some(DayPhase::Dusk)
    "night" => Some(DayPhase::Night)
    _ => None
  }
}

///|
/// Parse a CLI or query string into a `WeatherView`.
pub fn view_from_str(s : String) -> WeatherView? {
  match s {
    "now" | "home" => Some(WeatherView::Now)
    "radar" | "map" => Some(WeatherView::Radar)
    "calendar" | "cal" => Some(WeatherView::Calendar)
    "charts" | "chart" => Some(WeatherView::Charts)
    "settings" | "cfg" => Some(WeatherView::Settings)
    _ => None
  }
}

///|
fn clamp01_f(v : Float) -> Float {
  if v < (0.0 : Float) {
    (0.0 : Float)
  } else if v > (1.0 : Float) {
    (1.0 : Float)
  } else {
    v
  }
}

///|
fn lerp_f(a : Float, b : Float, t : Float) -> Float {
  a + (b - a) * t
}

///|
fn lerp_rgb(
  a : (Float, Float, Float),
  b : (Float, Float, Float),
  t : Float,
) -> (Float, Float, Float) {
  (lerp_f(a.0, b.0, t), lerp_f(a.1, b.1, t), lerp_f(a.2, b.2, t))
}

///|
fn scale_rgb(a : (Float, Float, Float), k : Float) -> (Float, Float, Float) {
  (clamp01_f(a.0 * k), clamp01_f(a.1 * k), clamp01_f(a.2 * k))
}

///|
fn rgb_to_color(c : (Float, Float, Float)) -> @ui_protocol.Color {
  let r = (clamp01_f(c.0) * (255.0 : Float) + (0.5 : Float)).to_int()
  let g = (clamp01_f(c.1) * (255.0 : Float) + (0.5 : Float)).to_int()
  let b = (clamp01_f(c.2) * (255.0 : Float) + (0.5 : Float)).to_int()
  @ui_protocol.Color::rgb(r, g, b)
}

///|
/// Return the atmospheric sky top/mid/horizon/accent RGB colors and precipitation uniforms
/// for any `(WeatherCondition, DayPhase)` combination (matching Skathi's sky grading).
pub fn sky_palette(
  condition : WeatherCondition,
  phase : DayPhase,
) -> SkyPalette {
  let (base_top, base_mid, base_hor, base_acc, sun_y) : (
    (Float, Float, Float),
    (Float, Float, Float),
    (Float, Float, Float),
    (Float, Float, Float),
    Float,
  ) = match phase {
    Dawn =>
      (
        (0.18, 0.16, 0.44),
        (0.48, 0.36, 0.68),
        (0.96, 0.64, 0.56),
        (1.00, 0.72, 0.48),
        0.38,
      )
    Day =>
      (
        (0.30, 0.36, 0.78),
        (0.53, 0.56, 0.90),
        (0.84, 0.80, 0.96),
        (1.00, 0.95, 0.85),
        0.18,
      )
    Dusk =>
      (
        (0.15, 0.13, 0.40),
        (0.45, 0.33, 0.70),
        (1.00, 0.62, 0.56),
        (1.00, 0.62, 0.46),
        0.40,
      )
    Night =>
      (
        (0.03, 0.03, 0.10),
        (0.08, 0.07, 0.21),
        (0.18, 0.13, 0.33),
        (0.72, 0.70, 0.98),
        0.20,
      )
  }

  let (precip_kind, precip_intensity, cloud_cover) : (Float, Float, Float) = match
    condition {
    Clear => (0.0, 0.0, 0.18)
    Cloudy => (0.0, 0.0, 0.72)
    Rain => (1.0, 0.84, 0.88)
    Snow => (2.0, 0.88, 0.72)
    Storm => (3.0, 0.96, 0.96)
  }

  let (top, mid, horizon, accent) = match condition {
    Clear => (base_top, base_mid, base_hor, base_acc)
    Cloudy => {
      let slate : (Float, Float, Float) = match phase {
        Night => (0.10, 0.10, 0.22)
        _ => (0.42, 0.44, 0.64)
      }
      (
        lerp_rgb(base_top, slate, 0.38),
        lerp_rgb(base_mid, slate, 0.42),
        lerp_rgb(base_hor, slate, 0.32),
        lerp_rgb(base_acc, (0.86, 0.88, 0.98), 0.35),
      )
    }
    Rain => {
      let cool : (Float, Float, Float) = match phase {
        Night => (0.06, 0.07, 0.18)
        _ => (0.24, 0.25, 0.44)
      }
      (
        scale_rgb(lerp_rgb(base_top, cool, 0.55), 0.84),
        scale_rgb(lerp_rgb(base_mid, cool, 0.52), 0.84),
        scale_rgb(lerp_rgb(base_hor, (0.38, 0.39, 0.58), 0.56), 0.88),
        (0.68, 0.78, 0.98),
      )
    }
    Snow => {
      let frost : (Float, Float, Float) = match phase {
        Night => (0.16, 0.17, 0.32)
        _ => (0.64, 0.68, 0.86)
      }
      (
        lerp_rgb(base_top, frost, 0.52),
        lerp_rgb(base_mid, (0.72, 0.75, 0.90), 0.55),
        lerp_rgb(base_hor, (0.84, 0.85, 0.95), 0.58),
        (0.92, 0.95, 1.00),
      )
    }
    Storm =>
      (
        scale_rgb(lerp_rgb(base_top, (0.14, 0.11, 0.26), 0.74), 0.82),
        scale_rgb(lerp_rgb(base_mid, (0.22, 0.18, 0.36), 0.72), 0.82),
        scale_rgb(lerp_rgb(base_hor, (0.32, 0.26, 0.44), 0.68), 0.85),
        (0.84, 0.78, 1.00),
      )
  }

  {
    top,
    mid,
    horizon,
    accent,
    precip_kind,
    precip_intensity,
    cloud_cover,
    sun_y,
    daylight: phase_daylight(phase),
    bg_fallback: rgb_to_color(top),
  }
}

///|
/// Convert Celsius to Fahrenheit (rounded integer) when `use_fahrenheit` is true.
pub fn convert_temp(temp_c : Int32, use_fahrenheit : Bool) -> Int32 {
  if use_fahrenheit {
    let f = temp_c.to_double() * 1.8 + 32.0
    if f >= 0.0 {
      (f + 0.5).to_int()
    } else {
      (f - 0.5).to_int()
    }
  } else {
    temp_c
  }
}

///|
/// Format temperature with degree symbol (e.g. `"8°"` or `"46°"`).
pub fn format_temp(temp_c : Int32, use_fahrenheit : Bool) -> String {
  "\{convert_temp(temp_c, use_fahrenheit)}°"
}

///|
/// Format wind speed in km/h or mph.
pub fn format_speed(kmh : Int32, use_fahrenheit : Bool) -> String {
  if use_fahrenheit {
    let mph = (kmh.to_double() * 0.621371 + 0.5).to_int()
    "\{mph} mph"
  } else {
    "\{kmh} km/h"
  }
}

///|
/// Format visibility in km or mi (`> 10 km` when `km >= 10` for clean Skathi display).
pub fn format_visibility(km : Int32, use_fahrenheit : Bool) -> String {
  if use_fahrenheit {
    if km >= 10 {
      "> 6 mi"
    } else {
      let mi = (km.to_double() * 0.621371 + 0.5).to_int()
      "\{mi} mi"
    }
  } else if km >= 10 {
    "> 10 km"
  } else {
    "\{km} km"
  }
}

///|
/// Format barometric pressure in hPa or inHg.
pub fn format_pressure(hpa : Int32, use_fahrenheit : Bool) -> String {
  if use_fahrenheit {
    let scaled = (hpa.to_double() * 0.02953 * 100.0 + 0.5).to_int()
    let whole = scaled / 100
    let frac = scaled % 100
    let frac_s = if frac < 10 { "0\{frac}" } else { "\{frac}" }
    "\{whole}.\{frac_s} inHg"
  } else {
    "\{hpa} hPa"
  }
}

///|
/// Return UV severity label and soft pill background color.
pub fn uv_category(uv : Int32) -> (String, @ui_protocol.Color) {
  if uv <= 2 {
    ("Low", @ui_protocol.Color::rgba(95, 211, 154, 0.24))
  } else if uv <= 5 {
    ("Moderate", @ui_protocol.Color::rgba(255, 210, 94, 0.24))
  } else if uv <= 7 {
    ("High", @ui_protocol.Color::rgba(255, 122, 107, 0.24))
  } else {
    ("Very High", @ui_protocol.Color::rgba(248, 113, 113, 0.30))
  }
}

///|
/// Expand a city's 7-day forecast into a deterministic 14-day calendar outlook.
pub fn calendar_14_days(city : CityWeather) -> Array[DailySlot] {
  let out : Array[DailySlot] = []
  for d in city.daily {
    out.push(d)
  }
  let week2_days = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
  let week2_dates = [
    "Jan 6", "Jan 7", "Jan 8", "Jan 9", "Jan 10", "Jan 11", "Jan 12",
  ]
  for i in 0..<7 {
    let src = city.daily[i % city.daily.length()]
    let shift = if i % 3 == 0 { 1 } else if i % 3 == 1 { -1 } else { 0 }
    out.push({
      day: week2_days[i],
      date: week2_dates[i],
      condition: src.condition,
      low_c: src.low_c + shift,
      high_c: src.high_c + shift,
      precip_pct: if src.precip_pct > 15 {
        src.precip_pct - 10
      } else {
        src.precip_pct + 10
      },
    })
  }
  out
}

///|
/// Five curated global cities headed by Amsterdam, NL (matching the Skathi reference targets),
/// followed by Tokyo, Reykjavik, Zurich, and San Francisco.
pub fn sample_cities() -> Array[CityWeather] {
  [
    {
      id: "amsterdam",
      name: "Amsterdam",
      short_name: "Amsterdam",
      region: "North Holland",
      country: "NL",
      lat_lon: "52.37°N · 4.90°E",
      temp_c: 8,
      feels_like_c: 7,
      high_c: 15,
      low_c: 7,
      condition: WeatherCondition::Snow,
      phase: DayPhase::Day,
      humidity: 68,
      wind_kmh: 14,
      wind_dir: "NW",
      uv_index: 0,
      pressure_hpa: 1018,
      visibility_km: 12,
      dew_point_c: 3,
      aqi: 24,
      sunrise: "07:56",
      sunset: "16:42",
      daylight_label: "8 h 46 m",
      sun_progress: 0.14,
      radar_seed: 1.8,
      nowcast_mm: [
        0.10, 0.14, 0.18, 0.22, 0.24, 0.26, 0.28, 0.30, 0.34, 0.38, 0.42, 0.46, 0.52,
        0.56, 0.60, 0.66, 0.72, 0.76, 0.80, 0.84, 0.88, 0.90,
      ],
      hourly: [
        {
          label: "Now",
          temp_c: 8,
          condition: Snow,
          precip_pct: 65,
          is_day: true,
        },
        {
          label: "06:00",
          temp_c: 9,
          condition: Cloudy,
          precip_pct: 20,
          is_day: true,
        },
        {
          label: "07:00",
          temp_c: 9,
          condition: Cloudy,
          precip_pct: 20,
          is_day: true,
        },
        {
          label: "08:00",
          temp_c: 10,
          condition: Clear,
          precip_pct: 5,
          is_day: true,
        },
        {
          label: "09:00",
          temp_c: 12,
          condition: Cloudy,
          precip_pct: 15,
          is_day: true,
        },
        {
          label: "10:00",
          temp_c: 13,
          condition: Cloudy,
          precip_pct: 15,
          is_day: true,
        },
        {
          label: "11:00",
          temp_c: 13,
          condition: Cloudy,
          precip_pct: 15,
          is_day: true,
        },
        {
          label: "12:00",
          temp_c: 14,
          condition: Cloudy,
          precip_pct: 10,
          is_day: true,
        },
      ],
      hourly_24: [
        8, 9, 9, 10, 12, 13, 13, 14, 15, 15, 14, 13, 12, 11, 10, 9, 8, 8, 7, 7, 7,
        8, 8, 9,
      ],
      precip_24: [
        65, 20, 20, 5, 15, 15, 15, 10, 15, 25, 40, 55, 60, 45, 30, 20, 15, 10, 15,
        25, 35, 45, 40, 30,
      ],
      daily: [
        {
          day: "Today",
          date: "Dec 30",
          condition: Cloudy,
          low_c: 7,
          high_c: 15,
          precip_pct: 25,
        },
        {
          day: "Tue",
          date: "Dec 31",
          condition: Rain,
          low_c: 8,
          high_c: 14,
          precip_pct: 70,
        },
        {
          day: "Wed",
          date: "Jan 1",
          condition: Cloudy,
          low_c: 6,
          high_c: 13,
          precip_pct: 30,
        },
        {
          day: "Thu",
          date: "Jan 2",
          condition: Clear,
          low_c: 7,
          high_c: 16,
          precip_pct: 10,
        },
        {
          day: "Fri",
          date: "Jan 3",
          condition: Cloudy,
          low_c: 8,
          high_c: 15,
          precip_pct: 20,
        },
        {
          day: "Sat",
          date: "Jan 4",
          condition: Snow,
          low_c: 2,
          high_c: 7,
          precip_pct: 75,
        },
        {
          day: "Sun",
          date: "Jan 5",
          condition: Storm,
          low_c: 4,
          high_c: 10,
          precip_pct: 85,
        },
      ],
    },
    {
      id: "tokyo",
      name: "Tokyo",
      short_name: "Tokyo",
      region: "Kanto",
      country: "JP",
      lat_lon: "35.68°N · 139.69°E",
      temp_c: 18,
      feels_like_c: 17,
      high_c: 21,
      low_c: 12,
      condition: WeatherCondition::Clear,
      phase: DayPhase::Dusk,
      humidity: 58,
      wind_kmh: 14,
      wind_dir: "SE",
      uv_index: 2,
      pressure_hpa: 1018,
      visibility_km: 24,
      dew_point_c: 10,
      aqi: 32,
      sunrise: "06:48",
      sunset: "16:39",
      daylight_label: "9 h 51 m",
      sun_progress: 0.86,
      radar_seed: 3.1,
      nowcast_mm: [
        0.04, 0.05, 0.08, 0.12, 0.18, 0.15, 0.10, 0.06, 0.04, 0.04, 0.05, 0.08, 0.10,
        0.12, 0.10, 0.08, 0.06, 0.05, 0.04, 0.04, 0.05, 0.04,
      ],
      hourly: [
        {
          label: "Now",
          temp_c: 18,
          condition: Clear,
          precip_pct: 5,
          is_day: true,
        },
        {
          label: "17:00",
          temp_c: 17,
          condition: Clear,
          precip_pct: 5,
          is_day: false,
        },
        {
          label: "18:00",
          temp_c: 16,
          condition: Cloudy,
          precip_pct: 10,
          is_day: false,
        },
        {
          label: "19:00",
          temp_c: 15,
          condition: Cloudy,
          precip_pct: 15,
          is_day: false,
        },
        {
          label: "20:00",
          temp_c: 14,
          condition: Clear,
          precip_pct: 10,
          is_day: false,
        },
        {
          label: "21:00",
          temp_c: 14,
          condition: Clear,
          precip_pct: 5,
          is_day: false,
        },
        {
          label: "22:00",
          temp_c: 13,
          condition: Clear,
          precip_pct: 5,
          is_day: false,
        },
        {
          label: "23:00",
          temp_c: 12,
          condition: Clear,
          precip_pct: 5,
          is_day: false,
        },
      ],
      hourly_24: [
        18, 17, 16, 15, 14, 14, 13, 12, 12, 13, 14, 16, 18, 19, 20, 21, 21, 20, 19,
        18, 17, 16, 15, 14,
      ],
      precip_24: [
        5, 5, 10, 15, 10, 5, 5, 5, 10, 15, 20, 15, 10, 5, 5, 10, 15, 20, 25, 20,
        15, 10, 5, 5,
      ],
      daily: [
        {
          day: "Today",
          date: "Dec 30",
          condition: Clear,
          low_c: 12,
          high_c: 21,
          precip_pct: 10,
        },
        {
          day: "Tue",
          date: "Dec 31",
          condition: Cloudy,
          low_c: 11,
          high_c: 19,
          precip_pct: 25,
        },
        {
          day: "Wed",
          date: "Jan 1",
          condition: Rain,
          low_c: 10,
          high_c: 16,
          precip_pct: 75,
        },
        {
          day: "Thu",
          date: "Jan 2",
          condition: Clear,
          low_c: 9,
          high_c: 18,
          precip_pct: 5,
        },
        {
          day: "Fri",
          date: "Jan 3",
          condition: Clear,
          low_c: 10,
          high_c: 20,
          precip_pct: 5,
        },
        {
          day: "Sat",
          date: "Jan 4",
          condition: Cloudy,
          low_c: 12,
          high_c: 19,
          precip_pct: 30,
        },
        {
          day: "Sun",
          date: "Jan 5",
          condition: Rain,
          low_c: 11,
          high_c: 17,
          precip_pct: 65,
        },
      ],
    },
    {
      id: "reykjavik",
      name: "Reykjavik",
      short_name: "Reykjavik",
      region: "Capital Region",
      country: "IS",
      lat_lon: "64.15°N · 21.94°W",
      temp_c: -2,
      feels_like_c: -7,
      high_c: 1,
      low_c: -5,
      condition: WeatherCondition::Snow,
      phase: DayPhase::Dawn,
      humidity: 82,
      wind_kmh: 26,
      wind_dir: "NE",
      uv_index: 1,
      pressure_hpa: 996,
      visibility_km: 6,
      dew_point_c: -4,
      aqi: 14,
      sunrise: "11:18",
      sunset: "15:42",
      daylight_label: "4 h 24 m",
      sun_progress: 0.14,
      radar_seed: 4.9,
      nowcast_mm: [
        0.35, 0.42, 0.50, 0.58, 0.65, 0.70, 0.68, 0.62, 0.55, 0.48, 0.42, 0.38, 0.44,
        0.50, 0.56, 0.52, 0.46, 0.40, 0.35, 0.32, 0.30, 0.28,
      ],
      hourly: [
        {
          label: "Now",
          temp_c: -2,
          condition: Snow,
          precip_pct: 80,
          is_day: true,
        },
        {
          label: "12:00",
          temp_c: -1,
          condition: Snow,
          precip_pct: 85,
          is_day: true,
        },
        {
          label: "13:00",
          temp_c: 0,
          condition: Snow,
          precip_pct: 75,
          is_day: true,
        },
        {
          label: "14:00",
          temp_c: 1,
          condition: Cloudy,
          precip_pct: 45,
          is_day: true,
        },
        {
          label: "15:00",
          temp_c: 0,
          condition: Cloudy,
          precip_pct: 35,
          is_day: true,
        },
        {
          label: "16:00",
          temp_c: -2,
          condition: Snow,
          precip_pct: 65,
          is_day: false,
        },
        {
          label: "17:00",
          temp_c: -3,
          condition: Snow,
          precip_pct: 70,
          is_day: false,
        },
        {
          label: "18:00",
          temp_c: -4,
          condition: Clear,
          precip_pct: 20,
          is_day: false,
        },
      ],
      hourly_24: [
        -2, -1, 0, 1, 0, -2, -3, -4, -4, -5, -5, -4, -3, -2, -1, 0, 0, -1, -2, -3,
        -4, -4, -3, -2,
      ],
      precip_24: [
        80, 85, 75, 45, 35, 65, 70, 20, 15, 25, 40, 55, 75, 80, 70, 50, 45, 60, 75,
        65, 40, 30, 50, 65,
      ],
      daily: [
        {
          day: "Today",
          date: "Dec 30",
          condition: Snow,
          low_c: -5,
          high_c: 1,
          precip_pct: 80,
        },
        {
          day: "Tue",
          date: "Dec 31",
          condition: Snow,
          low_c: -6,
          high_c: 0,
          precip_pct: 75,
        },
        {
          day: "Wed",
          date: "Jan 1",
          condition: Cloudy,
          low_c: -4,
          high_c: 2,
          precip_pct: 30,
        },
        {
          day: "Thu",
          date: "Jan 2",
          condition: Clear,
          low_c: -7,
          high_c: -1,
          precip_pct: 10,
        },
        {
          day: "Fri",
          date: "Jan 3",
          condition: Snow,
          low_c: -5,
          high_c: 1,
          precip_pct: 85,
        },
        {
          day: "Sat",
          date: "Jan 4",
          condition: Rain,
          low_c: 0,
          high_c: 4,
          precip_pct: 70,
        },
        {
          day: "Sun",
          date: "Jan 5",
          condition: Cloudy,
          low_c: -3,
          high_c: 2,
          precip_pct: 35,
        },
      ],
    },
    {
      id: "zurich",
      name: "Zurich",
      short_name: "Zurich",
      region: "Zurich",
      country: "CH",
      lat_lon: "47.37°N · 8.54°E",
      temp_c: 11,
      feels_like_c: 9,
      high_c: 14,
      low_c: 5,
      condition: WeatherCondition::Storm,
      phase: DayPhase::Night,
      humidity: 76,
      wind_kmh: 22,
      wind_dir: "W",
      uv_index: 1,
      pressure_hpa: 1004,
      visibility_km: 8,
      dew_point_c: 6,
      aqi: 22,
      sunrise: "08:12",
      sunset: "16:45",
      daylight_label: "8 h 33 m",
      sun_progress: 0.56,
      radar_seed: 6.4,
      nowcast_mm: [
        0.52, 0.64, 0.78, 0.88, 0.94, 0.90, 0.82, 0.72, 0.60, 0.54, 0.62, 0.74, 0.84,
        0.88, 0.80, 0.70, 0.62, 0.54, 0.46, 0.40, 0.36, 0.32,
      ],
      hourly: [
        {
          label: "Now",
          temp_c: 11,
          condition: Storm,
          precip_pct: 85,
          is_day: false,
        },
        {
          label: "14:00",
          temp_c: 13,
          condition: Rain,
          precip_pct: 60,
          is_day: true,
        },
        {
          label: "15:00",
          temp_c: 14,
          condition: Cloudy,
          precip_pct: 25,
          is_day: true,
        },
        {
          label: "16:00",
          temp_c: 12,
          condition: Cloudy,
          precip_pct: 30,
          is_day: true,
        },
        {
          label: "17:00",
          temp_c: 10,
          condition: Cloudy,
          precip_pct: 35,
          is_day: false,
        },
        {
          label: "18:00",
          temp_c: 9,
          condition: Rain,
          precip_pct: 55,
          is_day: false,
        },
        {
          label: "19:00",
          temp_c: 8,
          condition: Rain,
          precip_pct: 60,
          is_day: false,
        },
        {
          label: "20:00",
          temp_c: 7,
          condition: Cloudy,
          precip_pct: 30,
          is_day: false,
        },
      ],
      hourly_24: [
        11, 13, 14, 12, 10, 9, 8, 7, 6, 6, 5, 5, 6, 7, 8, 10, 11, 12, 13, 13, 12,
        10, 9, 8,
      ],
      precip_24: [
        85, 60, 25, 30, 35, 55, 60, 30, 25, 20, 15, 10, 15, 20, 25, 30, 35, 40, 30,
        25, 20, 15, 20, 25,
      ],
      daily: [
        {
          day: "Today",
          date: "Dec 30",
          condition: Storm,
          low_c: 5,
          high_c: 14,
          precip_pct: 85,
        },
        {
          day: "Tue",
          date: "Dec 31",
          condition: Rain,
          low_c: 4,
          high_c: 11,
          precip_pct: 70,
        },
        {
          day: "Wed",
          date: "Jan 1",
          condition: Snow,
          low_c: -1,
          high_c: 4,
          precip_pct: 80,
        },
        {
          day: "Thu",
          date: "Jan 2",
          condition: Clear,
          low_c: -2,
          high_c: 6,
          precip_pct: 10,
        },
        {
          day: "Fri",
          date: "Jan 3",
          condition: Clear,
          low_c: 0,
          high_c: 9,
          precip_pct: 10,
        },
        {
          day: "Sat",
          date: "Jan 4",
          condition: Cloudy,
          low_c: 2,
          high_c: 10,
          precip_pct: 35,
        },
        {
          day: "Sun",
          date: "Jan 5",
          condition: Rain,
          low_c: 3,
          high_c: 9,
          precip_pct: 65,
        },
      ],
    },
    {
      id: "sf",
      name: "San Francisco",
      short_name: "SF",
      region: "California",
      country: "US",
      lat_lon: "37.77°N · 122.42°W",
      temp_c: 14,
      feels_like_c: 12,
      high_c: 16,
      low_c: 10,
      condition: WeatherCondition::Rain,
      phase: DayPhase::Day,
      humidity: 86,
      wind_kmh: 22,
      wind_dir: "NW",
      uv_index: 2,
      pressure_hpa: 1008,
      visibility_km: 9,
      dew_point_c: 12,
      aqi: 28,
      sunrise: "07:24",
      sunset: "17:01",
      daylight_label: "9 h 37 m",
      sun_progress: 0.44,
      radar_seed: 8.3,
      nowcast_mm: [
        0.55, 0.64, 0.72, 0.80, 0.88, 0.95, 0.90, 0.82, 0.72, 0.65, 0.58, 0.50, 0.44,
        0.36, 0.42, 0.48, 0.54, 0.60, 0.56, 0.52, 0.46, 0.40,
      ],
      hourly: [
        {
          label: "Now",
          temp_c: 14,
          condition: Rain,
          precip_pct: 85,
          is_day: true,
        },
        {
          label: "12:00",
          temp_c: 15,
          condition: Rain,
          precip_pct: 90,
          is_day: true,
        },
        {
          label: "13:00",
          temp_c: 16,
          condition: Rain,
          precip_pct: 80,
          is_day: true,
        },
        {
          label: "14:00",
          temp_c: 15,
          condition: Rain,
          precip_pct: 70,
          is_day: true,
        },
        {
          label: "15:00",
          temp_c: 14,
          condition: Cloudy,
          precip_pct: 45,
          is_day: true,
        },
        {
          label: "16:00",
          temp_c: 13,
          condition: Cloudy,
          precip_pct: 35,
          is_day: true,
        },
        {
          label: "17:00",
          temp_c: 12,
          condition: Rain,
          precip_pct: 60,
          is_day: false,
        },
        {
          label: "18:00",
          temp_c: 11,
          condition: Cloudy,
          precip_pct: 30,
          is_day: false,
        },
      ],
      hourly_24: [
        14, 15, 16, 15, 14, 13, 12, 11, 11, 10, 10, 10, 11, 12, 13, 14, 15, 16, 16,
        15, 14, 13, 12, 12,
      ],
      precip_24: [
        85, 90, 80, 70, 45, 35, 60, 30, 25, 20, 35, 50, 65, 70, 55, 40, 30, 25, 30,
        40, 55, 65, 50, 40,
      ],
      daily: [
        {
          day: "Today",
          date: "Dec 30",
          condition: Rain,
          low_c: 10,
          high_c: 16,
          precip_pct: 85,
        },
        {
          day: "Tue",
          date: "Dec 31",
          condition: Rain,
          low_c: 9,
          high_c: 15,
          precip_pct: 75,
        },
        {
          day: "Wed",
          date: "Jan 1",
          condition: Cloudy,
          low_c: 10,
          high_c: 16,
          precip_pct: 30,
        },
        {
          day: "Thu",
          date: "Jan 2",
          condition: Clear,
          low_c: 11,
          high_c: 18,
          precip_pct: 10,
        },
        {
          day: "Fri",
          date: "Jan 3",
          condition: Clear,
          low_c: 10,
          high_c: 17,
          precip_pct: 15,
        },
        {
          day: "Sat",
          date: "Jan 4",
          condition: Cloudy,
          low_c: 9,
          high_c: 15,
          precip_pct: 40,
        },
        {
          day: "Sun",
          date: "Jan 5",
          condition: Rain,
          low_c: 10,
          high_c: 14,
          precip_pct: 80,
        },
      ],
    },
  ]
}
