///|
/// Errors raised when decoding malformed Lottie JSON documents.
#derive(Eq, Debug)
pub(all) suberror LottieError {
  InvalidJson(message~ : String)
  InvalidSchema(message~ : String)
}

///|
priv struct LottieKeyframe {
  t : Double
  start : Array[Double]
  end : Array[Double]
  out_x : Double
  out_y : Double
  in_x : Double
  in_y : Double
  hold : Bool
}

///|
priv enum AnimProp {
  Static(Array[Double])
  Keyframed(Array[LottieKeyframe])
}

///|
priv struct BezierShapeData {
  vertices : Array[(Double, Double)]
  in_tangents : Array[(Double, Double)]
  out_tangents : Array[(Double, Double)]
  closed : Bool
}

///|
priv struct ShapeKeyframe {
  t : Double
  start : BezierShapeData
  end : BezierShapeData
  out_x : Double
  out_y : Double
  in_x : Double
  in_y : Double
  hold : Bool
}

///|
priv enum AnimShape {
  Static(@ui_svg.VectorPath)
  Keyframed(Array[ShapeKeyframe])
}

///|
priv struct LottieTransform {
  anchor : AnimProp
  position : AnimProp
  scale : AnimProp
  rotation : AnimProp
  opacity : AnimProp
}

///|
priv enum LottieShapeItem {
  Group(items~ : Array[LottieShapeItem], transform~ : LottieTransform)
  Ellipse(pos~ : AnimProp, size~ : AnimProp)
  Rect(pos~ : AnimProp, size~ : AnimProp, radius~ : AnimProp)
  Path(shape~ : AnimShape)
  Fill(color~ : AnimProp, opacity~ : AnimProp, rule~ : @ui_svg.FillRule)
  Stroke(
    color~ : AnimProp,
    opacity~ : AnimProp,
    width~ : AnimProp,
    cap~ : @ui_svg.LineCap,
    join~ : @ui_svg.LineJoin,
  )
  Trim(start~ : AnimProp, end~ : AnimProp, offset~ : AnimProp)
}

///|
priv struct LottieLayer {
  ind : Int32
  parent : Int32?
  ip : Double
  op : Double
  transform : LottieTransform
  shapes : Array[LottieShapeItem]
}

///|
/// Parsed pure-MoonBit Lottie (Bodymovin JSON) vector animation document.
pub struct LottieAnimation {
  width : Double
  height : Double
  fps : Double
  ip : Double
  op : Double
  priv layers : Array[LottieLayer]
  priv by_ind : Map[Int32, LottieLayer]
}

///|
/// Return the composition dimensions `(width, height)`.
pub fn LottieAnimation::size(self : LottieAnimation) -> (Double, Double) {
  (self.width, self.height)
}

///|
/// Return frames per second (`fr`).
pub fn LottieAnimation::fps(self : LottieAnimation) -> Double {
  self.fps
}

///|
/// Return total animation duration in milliseconds.
pub fn LottieAnimation::duration_ms(self : LottieAnimation) -> Double {
  let frames = self.op - self.ip
  if frames <= 0.0 || self.fps <= 0.0 {
    0.0
  } else {
    frames / self.fps * 1000.0
  }
}

///|
/// Return total frame count (`op - ip`).
pub fn LottieAnimation::frame_count(self : LottieAnimation) -> Double {
  let frames = self.op - self.ip
  if frames > 0.0 {
    frames
  } else {
    0.0
  }
}

///|
fn json_obj_get(obj : Map[String, Json], key : String) -> Json? {
  obj.get(key)
}

///|
fn json_to_num(j : Json, def : Double) -> Double {
  match j {
    Json::Number(n, ..) => n
    _ => def
  }
}

///|
fn json_to_bool(j : Json, def : Bool) -> Bool {
  match j {
    Json::True => true
    Json::False => false
    Json::Number(n, ..) => n != 0.0
    _ => def
  }
}

///|
fn json_to_str(j : Json, def : String) -> String {
  match j {
    Json::String(s) => s
    _ => def
  }
}

///|
fn json_to_num_array(j : Json) -> Array[Double] {
  match j {
    Json::Number(n, ..) => [n]
    Json::Array(arr) => {
      let out : Array[Double] = []
      for item in arr {
        match item {
          Json::Number(n, ..) => out.push(n)
          _ => ()
        }
      }
      out
    }
    _ => []
  }
}

///|
fn parse_ease_component(j : Json?, def : Double) -> Double {
  match j {
    Some(Json::Number(n, ..)) => n
    Some(Json::Array(arr)) =>
      if arr.length() > 0 {
        json_to_num(arr[0], def)
      } else {
        def
      }
    _ => def
  }
}

///|
fn parse_anim_prop(j : Json?, def : Array[Double]) -> AnimProp {
  match j {
    Some(Json::Object(obj)) => {
      let animated = match json_obj_get(obj, "a") {
        Some(v) => json_to_num(v, 0.0) >= 0.5
        None => false
      }
      match json_obj_get(obj, "k") {
        Some(k_val) =>
          if !animated {
            let nums = json_to_num_array(k_val)
            if nums.length() > 0 {
              AnimProp::Static(nums)
            } else {
              AnimProp::Static(def)
            }
          } else {
            match k_val {
              Json::Array(kfs) => {
                let parsed : Array[LottieKeyframe] = []
                for idx in 0..<kfs.length() {
                  if kfs[idx] is Json::Object(kf) {
                    let t = match json_obj_get(kf, "t") {
                      Some(v) => json_to_num(v, 0.0)
                      None => 0.0
                    }
                    let start = match json_obj_get(kf, "s") {
                      Some(v) => json_to_num_array(v)
                      None => def
                    }
                    let end = match json_obj_get(kf, "e") {
                      Some(v) => json_to_num_array(v)
                      None =>
                        if idx + 1 < kfs.length() &&
                          kfs[idx + 1] is Json::Object(nkf) {
                          match json_obj_get(nkf, "s") {
                            Some(nv) => json_to_num_array(nv)
                            None => start
                          }
                        } else {
                          start
                        }
                    }
                    let hold = match json_obj_get(kf, "h") {
                      Some(v) => json_to_num(v, 0.0) >= 0.5
                      None => false
                    }
                    let (ox, oy) = match json_obj_get(kf, "o") {
                      Some(Json::Object(oobj)) =>
                        (
                          parse_ease_component(json_obj_get(oobj, "x"), 0.0),
                          parse_ease_component(json_obj_get(oobj, "y"), 0.0),
                        )
                      _ => (0.0, 0.0)
                    }
                    let (ix, iy) = match json_obj_get(kf, "i") {
                      Some(Json::Object(iobj)) =>
                        (
                          parse_ease_component(json_obj_get(iobj, "x"), 1.0),
                          parse_ease_component(json_obj_get(iobj, "y"), 1.0),
                        )
                      _ => (1.0, 1.0)
                    }
                    parsed.push({
                      t,
                      start,
                      end,
                      out_x: ox,
                      out_y: oy,
                      in_x: ix,
                      in_y: iy,
                      hold,
                    })
                  }
                }
                if parsed.length() > 0 {
                  AnimProp::Keyframed(parsed)
                } else {
                  AnimProp::Static(def)
                }
              }
              _ => AnimProp::Static(def)
            }
          }
        None => AnimProp::Static(def)
      }
    }
    Some(Json::Number(n, ..)) => AnimProp::Static([n])
    Some(Json::Array(_)) as arr => {
      let nums = json_to_num_array(arr.unwrap())
      if nums.length() > 0 {
        AnimProp::Static(nums)
      } else {
        AnimProp::Static(def)
      }
    }
    _ => AnimProp::Static(def)
  }
}

///|
fn parse_point_array(j : Json?) -> Array[(Double, Double)] {
  let out : Array[(Double, Double)] = []
  match j {
    Some(Json::Array(arr)) =>
      for item in arr {
        if item is Json::Array(pair) && pair.length() >= 2 {
          out.push((json_to_num(pair[0], 0.0), json_to_num(pair[1], 0.0)))
        }
      }
    _ => ()
  }
  out
}

///|
fn parse_bezier_shape_data(j : Json) -> BezierShapeData {
  match j {
    Json::Object(obj) => {
      let verts = parse_point_array(json_obj_get(obj, "v"))
      let ins = parse_point_array(json_obj_get(obj, "i"))
      let outs = parse_point_array(json_obj_get(obj, "o"))
      let closed = match json_obj_get(obj, "c") {
        Some(v) => json_to_bool(v, false)
        None => false
      }
      { vertices: verts, in_tangents: ins, out_tangents: outs, closed, }
    }
    Json::Array(arr) =>
      if arr.length() > 0 {
        parse_bezier_shape_data(arr[0])
      } else {
        { vertices: [], in_tangents: [], out_tangents: [], closed: false, }
      }
    _ => { vertices: [], in_tangents: [], out_tangents: [], closed: false, }
  }
}

///|
fn parse_anim_shape(j : Json?) -> AnimShape {
  let empty_shape : BezierShapeData = {
    vertices: [],
    in_tangents: [],
    out_tangents: [],
    closed: false,
  }
  match j {
    Some(Json::Object(obj)) => {
      let animated = match json_obj_get(obj, "a") {
        Some(v) => json_to_num(v, 0.0) >= 0.5
        None => false
      }
      match json_obj_get(obj, "k") {
        Some(k_val) =>
          if !animated {
            AnimShape::Static(
              bezier_shape_to_path(parse_bezier_shape_data(k_val)),
            )
          } else {
            match k_val {
              Json::Array(kfs) => {
                let parsed : Array[ShapeKeyframe] = []
                for idx in 0..<kfs.length() {
                  if kfs[idx] is Json::Object(kf) {
                    let t = match json_obj_get(kf, "t") {
                      Some(v) => json_to_num(v, 0.0)
                      None => 0.0
                    }
                    let start = match json_obj_get(kf, "s") {
                      Some(v) => parse_bezier_shape_data(v)
                      None => empty_shape
                    }
                    let end = match json_obj_get(kf, "e") {
                      Some(v) => parse_bezier_shape_data(v)
                      None =>
                        if idx + 1 < kfs.length() &&
                          kfs[idx + 1] is Json::Object(nkf) {
                          match json_obj_get(nkf, "s") {
                            Some(nv) => parse_bezier_shape_data(nv)
                            None => start
                          }
                        } else {
                          start
                        }
                    }
                    let hold = match json_obj_get(kf, "h") {
                      Some(v) => json_to_num(v, 0.0) >= 0.5
                      None => false
                    }
                    let (ox, oy) = match json_obj_get(kf, "o") {
                      Some(Json::Object(oobj)) =>
                        (
                          parse_ease_component(json_obj_get(oobj, "x"), 0.0),
                          parse_ease_component(json_obj_get(oobj, "y"), 0.0),
                        )
                      _ => (0.0, 0.0)
                    }
                    let (ix, iy) = match json_obj_get(kf, "i") {
                      Some(Json::Object(iobj)) =>
                        (
                          parse_ease_component(json_obj_get(iobj, "x"), 1.0),
                          parse_ease_component(json_obj_get(iobj, "y"), 1.0),
                        )
                      _ => (1.0, 1.0)
                    }
                    parsed.push({
                      t,
                      start,
                      end,
                      out_x: ox,
                      out_y: oy,
                      in_x: ix,
                      in_y: iy,
                      hold,
                    })
                  }
                }
                if parsed.length() > 0 {
                  AnimShape::Keyframed(parsed)
                } else {
                  AnimShape::Static(@ui_svg.VectorPath::new())
                }
              }
              _ => AnimShape::Static(@ui_svg.VectorPath::new())
            }
          }
        None => AnimShape::Static(@ui_svg.VectorPath::new())
      }
    }
    _ => AnimShape::Static(@ui_svg.VectorPath::new())
  }
}

///|
fn default_lottie_transform() -> LottieTransform {
  {
    anchor: AnimProp::Static([0.0, 0.0]),
    position: AnimProp::Static([0.0, 0.0]),
    scale: AnimProp::Static([100.0, 100.0]),
    rotation: AnimProp::Static([0.0]),
    opacity: AnimProp::Static([100.0]),
  }
}

///|
fn parse_lottie_transform(j : Json?) -> LottieTransform {
  match j {
    Some(Json::Object(obj)) =>
      {
        anchor: parse_anim_prop(json_obj_get(obj, "a"), [0.0, 0.0]),
        position: parse_anim_prop(json_obj_get(obj, "p"), [0.0, 0.0]),
        scale: parse_anim_prop(json_obj_get(obj, "s"), [100.0, 100.0]),
        rotation: parse_anim_prop(json_obj_get(obj, "r"), [0.0]),
        opacity: parse_anim_prop(json_obj_get(obj, "o"), [100.0]),
      }
    _ => default_lottie_transform()
  }
}

///|
fn parse_shape_items(j : Json?) -> Array[LottieShapeItem] {
  let out : Array[LottieShapeItem] = []
  let arr = match j {
    Some(Json::Array(a)) => a
    _ => return out
  }
  for item in arr {
    if item is Json::Object(obj) {
      let ty = match json_obj_get(obj, "ty") {
        Some(v) => json_to_str(v, "")
        None => ""
      }
      match ty {
        "gr" => {
          let mut grp_tr = default_lottie_transform()
          let nested : Array[LottieShapeItem] = []
          if json_obj_get(obj, "it") is Some(Json::Array(sub_items)) {
            for sub in sub_items {
              if sub is Json::Object(sobj) &&
                json_obj_get(sobj, "ty") is Some(Json::String("tr")) {
                grp_tr = parse_lottie_transform(Some(sub))
              }
            }
            for it in parse_shape_items(json_obj_get(obj, "it")) {
              nested.push(it)
            }
          }
          out.push(LottieShapeItem::Group(items=nested, transform=grp_tr))
        }
        "el" =>
          out.push(
            LottieShapeItem::Ellipse(
              pos=parse_anim_prop(json_obj_get(obj, "p"), [0.0, 0.0]),
              size=parse_anim_prop(json_obj_get(obj, "s"), [0.0, 0.0]),
            ),
          )
        "rc" =>
          out.push(
            LottieShapeItem::Rect(
              pos=parse_anim_prop(json_obj_get(obj, "p"), [0.0, 0.0]),
              size=parse_anim_prop(json_obj_get(obj, "s"), [0.0, 0.0]),
              radius=parse_anim_prop(json_obj_get(obj, "r"), [0.0]),
            ),
          )
        "sh" =>
          out.push(
            LottieShapeItem::Path(
              shape=parse_anim_shape(json_obj_get(obj, "ks")),
            ),
          )
        "fl" => {
          let rule = match json_obj_get(obj, "r") {
            Some(v) if json_to_num(v, 1.0).to_int() == 2 =>
              @ui_svg.FillRule::EvenOdd
            _ => @ui_svg.FillRule::NonZero
          }
          out.push(
            LottieShapeItem::Fill(
              color=parse_anim_prop(json_obj_get(obj, "c"), [0.0, 0.0, 0.0]),
              opacity=parse_anim_prop(json_obj_get(obj, "o"), [100.0]),
              rule~,
            ),
          )
        }
        "st" => {
          let cap = match json_obj_get(obj, "lc") {
            Some(v) =>
              match json_to_num(v, 2.0).to_int() {
                1 => @ui_svg.LineCap::Butt
                3 => @ui_svg.LineCap::Square
                _ => @ui_svg.LineCap::Round
              }
            None => @ui_svg.LineCap::Round
          }
          let join = match json_obj_get(obj, "lj") {
            Some(v) =>
              match json_to_num(v, 2.0).to_int() {
                1 => @ui_svg.LineJoin::Miter
                3 => @ui_svg.LineJoin::Bevel
                _ => @ui_svg.LineJoin::Round
              }
            None => @ui_svg.LineJoin::Round
          }
          out.push(
            LottieShapeItem::Stroke(
              color=parse_anim_prop(json_obj_get(obj, "c"), [0.0, 0.0, 0.0]),
              opacity=parse_anim_prop(json_obj_get(obj, "o"), [100.0]),
              width=parse_anim_prop(json_obj_get(obj, "w"), [2.0]),
              cap~,
              join~,
            ),
          )
        }
        "tm" =>
          out.push(
            LottieShapeItem::Trim(
              start=parse_anim_prop(json_obj_get(obj, "s"), [0.0]),
              end=parse_anim_prop(json_obj_get(obj, "e"), [100.0]),
              offset=parse_anim_prop(json_obj_get(obj, "o"), [0.0]),
            ),
          )
        _ => ()
      }
    }
  }
  out
}

///|
/// Parse a Lottie / Bodymovin JSON string into a reusable `LottieAnimation`.
pub fn LottieAnimation::parse(
  json_str : String,
) -> LottieAnimation raise LottieError {
  let root = @json.parse(json_str) catch {
    err => raise LottieError::InvalidJson(message=err.to_string())
  }
  let obj = match root {
    Json::Object(o) => o
    _ =>
      raise LottieError::InvalidSchema(message="Lottie root must be an object")
  }
  let width = match json_obj_get(obj, "w") {
    Some(v) => json_to_num(v, 100.0)
    None => 100.0
  }
  let height = match json_obj_get(obj, "h") {
    Some(v) => json_to_num(v, 100.0)
    None => 100.0
  }
  let fps = match json_obj_get(obj, "fr") {
    Some(v) => json_to_num(v, 60.0)
    None => 60.0
  }
  let ip = match json_obj_get(obj, "ip") {
    Some(v) => json_to_num(v, 0.0)
    None => 0.0
  }
  let op = match json_obj_get(obj, "op") {
    Some(v) => json_to_num(v, 60.0)
    None => 60.0
  }
  let layers : Array[LottieLayer] = []
  if json_obj_get(obj, "layers") is Some(Json::Array(arr)) {
    for l_json in arr {
      if l_json is Json::Object(lobj) {
        let ind = match json_obj_get(lobj, "ind") {
          Some(v) => json_to_num(v, 0.0).to_int()
          None => 0
        }
        let parent : Int32? = match json_obj_get(lobj, "parent") {
          Some(v) => Some(json_to_num(v, -1.0).to_int())
          None => None
        }
        let lip = match json_obj_get(lobj, "ip") {
          Some(v) => json_to_num(v, ip)
          None => ip
        }
        let lop = match json_obj_get(lobj, "op") {
          Some(v) => json_to_num(v, op)
          None => op
        }
        let tr = parse_lottie_transform(json_obj_get(lobj, "ks"))
        let shapes = parse_shape_items(json_obj_get(lobj, "shapes"))
        layers.push({ ind, parent, ip: lip, op: lop, transform: tr, shapes, })
      }
    }
  }
  let by_ind : Map[Int32, LottieLayer] = Map([])
  for l in layers {
    by_ind[l.ind] = l
  }
  {
    width: if width > 0.0 {
      width
    } else {
      100.0
    },
    height: if height > 0.0 {
      height
    } else {
      100.0
    },
    fps: if fps > 0.0 {
      fps
    } else {
      60.0
    },
    ip,
    op,
    layers,
    by_ind,
  }
}

///|
fn eval_anim_prop(prop : AnimProp, frame : Double) -> Array[Double] {
  match prop {
    Static(v) => v
    Keyframed(kfs) => {
      let n = kfs.length()
      if n == 0 {
        return []
      }
      if frame <= kfs[0].t {
        return kfs[0].start
      }
      let last = kfs[n - 1]
      if frame >= last.t {
        return last.start
      }
      for i in 0..<(n - 1) {
        let cur = kfs[i]
        let next = kfs[i + 1]
        if frame >= cur.t && frame < next.t {
          if cur.hold {
            return cur.start
          }
          let span = next.t - cur.t
          let raw_u = if span <= 1.0e-9 { 0.0 } else { (frame - cur.t) / span }
          let u = @ui_svg.eval_cubic_bezier(
            cur.out_x,
            cur.out_y,
            cur.in_x,
            cur.in_y,
            raw_u,
          )
          let a = cur.start
          let b = if cur.end.length() >= a.length() {
            cur.end
          } else {
            next.start
          }
          let m = if a.length() < b.length() { a.length() } else { b.length() }
          let out : Array[Double] = []
          for k in 0..<m {
            out.push(a[k] + (b[k] - a[k]) * u)
          }
          return out
        }
      }
      last.start
    }
  }
}

///|
fn eval_prop_scalar(prop : AnimProp, frame : Double, def : Double) -> Double {
  let v = eval_anim_prop(prop, frame)
  if v.length() >= 1 {
    v[0]
  } else {
    def
  }
}

///|
fn eval_prop_vec2(
  prop : AnimProp,
  frame : Double,
  dx : Double,
  dy : Double,
) -> (Double, Double) {
  let v = eval_anim_prop(prop, frame)
  if v.length() >= 2 {
    (v[0], v[1])
  } else if v.length() == 1 {
    (v[0], v[0])
  } else {
    (dx, dy)
  }
}

///|
fn eval_prop_color(prop : AnimProp, frame : Double) -> @ui_protocol.Color {
  let v = eval_anim_prop(prop, frame)
  if v.length() >= 3 {
    // Support both normalized 0..1 (standard Lottie) and legacy 0..255 colors.
    let scale = if v[0] > 1.0 || v[1] > 1.0 || v[2] > 1.0 { 1.0 } else { 255.0 }
    let r = (v[0] * scale + 0.5).to_int()
    let g = (v[1] * scale + 0.5).to_int()
    let b = (v[2] * scale + 0.5).to_int()
    let a = if v.length() >= 4 {
      if v[3] > 1.0 {
        v[3] / 255.0
      } else {
        v[3]
      }
    } else {
      1.0
    }
    @ui_protocol.Color::rgba(r, g, b, a)
  } else {
    @ui_protocol.Color::rgb(0, 0, 0)
  }
}

///|
fn eval_lottie_transform(
  tr : LottieTransform,
  frame : Double,
) -> (@ui_svg.Affine2D, Double) {
  let (ax, ay) = eval_prop_vec2(tr.anchor, frame, 0.0, 0.0)
  let (px, py) = eval_prop_vec2(tr.position, frame, 0.0, 0.0)
  let (sx, sy) = eval_prop_vec2(tr.scale, frame, 100.0, 100.0)
  let rot = eval_prop_scalar(tr.rotation, frame, 0.0)
  let op = eval_prop_scalar(tr.opacity, frame, 100.0) / 100.0
  let mat = @ui_svg.Affine2D::translate(px, py)
    .multiply(@ui_svg.Affine2D::rotate_deg(rot))
    .multiply(@ui_svg.Affine2D::scale(sx / 100.0, sy / 100.0))
    .multiply(@ui_svg.Affine2D::translate(-ax, -ay))
  let clamped_op = if op < 0.0 { 0.0 } else if op > 1.0 { 1.0 } else { op }
  (mat, clamped_op)
}

///|
fn bezier_shape_to_path(s : BezierShapeData) -> @ui_svg.VectorPath {
  let pb = @ui_svg.PathBuilder::new()
  let n = s.vertices.length()
  if n == 0 {
    return pb.build()
  }
  let get_pt = fn(
    arr : Array[(Double, Double)],
    i : Int32,
  ) -> (Double, Double) {
    if i >= 0 && i < arr.length() {
      arr[i]
    } else {
      (0.0, 0.0)
    }
  }
  pb.move_to(s.vertices[0].0, s.vertices[0].1)
  let segs = if s.closed { n } else { n - 1 }
  for i in 0..<segs {
    let next = (i + 1) % n
    let p0 = s.vertices[i]
    let p1 = s.vertices[next]
    let o0 = get_pt(s.out_tangents, i)
    let i1 = get_pt(s.in_tangents, next)
    if o0.0 == 0.0 && o0.1 == 0.0 && i1.0 == 0.0 && i1.1 == 0.0 {
      pb.line_to(p1.0, p1.1)
    } else {
      pb.cubic_to(
        p0.0 + o0.0,
        p0.1 + o0.1,
        p1.0 + i1.0,
        p1.1 + i1.1,
        p1.0,
        p1.1,
      )
    }
  }
  if s.closed {
    pb.close()
  }
  pb.build()
}

///|
fn lerp_bezier_shape(
  a : BezierShapeData,
  b : BezierShapeData,
  u : Double,
) -> BezierShapeData {
  let n = if a.vertices.length() < b.vertices.length() {
    a.vertices.length()
  } else {
    b.vertices.length()
  }
  let lerp_arr = fn(
    p : Array[(Double, Double)],
    q : Array[(Double, Double)],
  ) -> Array[(Double, Double)] {
    let out : Array[(Double, Double)] = []
    for i in 0..<n {
      let pa = if i < p.length() { p[i] } else { (0.0, 0.0) }
      let qb = if i < q.length() { q[i] } else { (0.0, 0.0) }
      out.push((pa.0 + (qb.0 - pa.0) * u, pa.1 + (qb.1 - pa.1) * u))
    }
    out
  }
  {
    vertices: lerp_arr(a.vertices, b.vertices),
    in_tangents: lerp_arr(a.in_tangents, b.in_tangents),
    out_tangents: lerp_arr(a.out_tangents, b.out_tangents),
    closed: a.closed,
  }
}

///|
fn eval_anim_shape(shape : AnimShape, frame : Double) -> @ui_svg.VectorPath {
  match shape {
    Static(path) => path
    Keyframed(kfs) => {
      let n = kfs.length()
      if n == 0 {
        return @ui_svg.VectorPath::new()
      }
      if frame <= kfs[0].t {
        return bezier_shape_to_path(kfs[0].start)
      }
      let last = kfs[n - 1]
      if frame >= last.t {
        return bezier_shape_to_path(last.start)
      }
      for i in 0..<(n - 1) {
        let cur = kfs[i]
        let next = kfs[i + 1]
        if frame >= cur.t && frame < next.t {
          if cur.hold {
            return bezier_shape_to_path(cur.start)
          }
          let span = next.t - cur.t
          let raw_u = if span <= 1.0e-9 { 0.0 } else { (frame - cur.t) / span }
          let u = @ui_svg.eval_cubic_bezier(
            cur.out_x,
            cur.out_y,
            cur.in_x,
            cur.in_y,
            raw_u,
          )
          return bezier_shape_to_path(lerp_bezier_shape(cur.start, cur.end, u))
        }
      }
      bezier_shape_to_path(last.start)
    }
  }
}

///|
fn render_shape_group(
  items : Array[LottieShapeItem],
  mat : @ui_svg.Affine2D,
  opacity : Double,
  frame : Double,
  canvas : @ui_svg.VectorCanvas,
) -> Unit {
  if opacity <= 0.001 {
    return
  }
  // Collect local geometry paths and active trim modifier within this group.
  let paths : Array[@ui_svg.VectorPath] = []
  let mut trim_opt : (Double, Double, Double)? = None
  for item in items {
    match item {
      LottieShapeItem::Trim(start~, end~, offset~) => {
        let s = eval_prop_scalar(start, frame, 0.0) / 100.0
        let e = eval_prop_scalar(end, frame, 100.0) / 100.0
        let o = eval_prop_scalar(offset, frame, 0.0) / 360.0
        trim_opt = Some((s, e, o))
      }
      _ => ()
    }
  }
  let apply_trim = fn(p : @ui_svg.VectorPath) -> @ui_svg.VectorPath {
    match trim_opt {
      Some((s, e, o)) => @ui_svg.trim_vector_path(p, s, e, offset_frac=o)
      None => p
    }
  }
  for item in items {
    match item {
      LottieShapeItem::Group(items=sub_items, transform=gtr) => {
        let (gm, gop) = eval_lottie_transform(gtr, frame)
        render_shape_group(
          sub_items,
          mat.multiply(gm),
          opacity * gop,
          frame,
          canvas,
        )
      }
      LottieShapeItem::Ellipse(pos~, size~) => {
        let (px, py) = eval_prop_vec2(pos, frame, 0.0, 0.0)
        let (sw, sh) = eval_prop_vec2(size, frame, 0.0, 0.0)
        let pb = @ui_svg.PathBuilder::new()
        pb.add_ellipse(px, py, sw * 0.5, sh * 0.5)
        paths.push(pb.build())
      }
      LottieShapeItem::Rect(pos~, size~, radius~) => {
        let (px, py) = eval_prop_vec2(pos, frame, 0.0, 0.0)
        let (sw, sh) = eval_prop_vec2(size, frame, 0.0, 0.0)
        let r = eval_prop_scalar(radius, frame, 0.0)
        let pb = @ui_svg.PathBuilder::new()
        pb.add_rect(px - sw * 0.5, py - sh * 0.5, sw, sh, rx=r, ry=r)
        paths.push(pb.build())
      }
      LottieShapeItem::Path(shape~) => paths.push(eval_anim_shape(shape, frame))
      LottieShapeItem::Fill(color~, opacity=fop, rule~) => {
        let c = eval_prop_color(color, frame)
        let op = opacity * (eval_prop_scalar(fop, frame, 100.0) / 100.0)
        if op > 0.001 {
          for p in paths {
            let wp = p.transformed(mat)
            canvas.fill_path(
              wp,
              @ui_svg.VectorPaint::Solid(c),
              rule~,
              opacity=op,
            )
          }
        }
      }
      LottieShapeItem::Stroke(color~, opacity=sop, width~, cap~, join~) => {
        let c = eval_prop_color(color, frame)
        let op = opacity * (eval_prop_scalar(sop, frame, 100.0) / 100.0)
        let w = eval_prop_scalar(width, frame, 2.0)
        if op > 0.001 && w > 0.0 {
          let scale = mat.approx_scale()
          for p in paths {
            let trimmed = apply_trim(p).transformed(mat)
            canvas.stroke_path(trimmed, {
              paint: @ui_svg.VectorPaint::Solid(c),
              width: w * scale,
              cap,
              join,
              opacity: op,
              dasharray: [],
              dashoffset: 0.0,
            })
          }
        }
      }
      LottieShapeItem::Trim(..) => ()
    }
  }
}

///|
fn resolve_layer_world_matrix(
  layer : LottieLayer,
  by_ind : Map[Int32, LottieLayer],
  frame : Double,
  depth : Int32,
) -> (@ui_svg.Affine2D, Double) {
  let (local_m, local_op) = eval_lottie_transform(layer.transform, frame)
  if depth > 16 {
    return (local_m, local_op)
  }
  match layer.parent {
    Some(pid) =>
      match by_ind.get(pid) {
        Some(parent_layer) => {
          let (pm, _pop) = resolve_layer_world_matrix(
            parent_layer,
            by_ind,
            frame,
            depth + 1,
          )
          // Per Lottie spec, parent transforms inherit geometry only (not opacity).
          (pm.multiply(local_m), local_op)
        }
        None => (local_m, local_op)
      }
    None => (local_m, local_op)
  }
}

///|
/// Rasterize this `LottieAnimation` at exact frame number `frame` into a `VectorCanvas`.
pub fn LottieAnimation::render_to_canvas(
  self : LottieAnimation,
  canvas : @ui_svg.VectorCanvas,
  frame~ : Double = 0.0,
) -> Unit {
  canvas.clear()
  let cw = canvas.width().to_double()
  let ch = canvas.height().to_double()
  let sx = cw / self.width
  let sy = ch / self.height
  let scale = if sx < sy { sx } else { sy }
  let pad_x = (cw - self.width * scale) * 0.5
  let pad_y = (ch - self.height * scale) * 0.5
  let comp_mat = @ui_svg.Affine2D::translate(pad_x, pad_y).multiply(
    @ui_svg.Affine2D::scale(scale, scale),
  )
  let by_ind = self.by_ind
  // Lottie layers are ordered top-most first -> draw back-to-front.
  let mut idx = self.layers.length() - 1
  while idx >= 0 {
    let layer = self.layers[idx]
    if frame >= layer.ip && frame < layer.op && layer.shapes.length() > 0 {
      let (lm, lop) = resolve_layer_world_matrix(layer, by_ind, frame, 0)
      render_shape_group(
        layer.shapes,
        comp_mat.multiply(lm),
        lop,
        frame,
        canvas,
      )
    }
    idx = idx - 1
  }
}

///|
/// Rasterize this `LottieAnimation` at timestamp `time_ms` directly to RGBA8 `Bytes`.
pub fn LottieAnimation::render_rgba(
  self : LottieAnimation,
  width : Int32,
  height : Int32,
  time_ms~ : Double = 0.0,
  loop_anim~ : Bool = true,
) -> Bytes {
  let canvas = @ui_svg.VectorCanvas::new(width, height)
  let total_frames = self.frame_count()
  let frame = if total_frames <= 0.0 {
    self.ip
  } else {
    let raw = time_ms / 1000.0 * self.fps
    if loop_anim {
      self.ip + raw % total_frames
    } else if raw >= total_frames {
      self.op - 0.001
    } else if raw < 0.0 {
      self.ip
    } else {
      self.ip + raw
    }
  }
  self.render_to_canvas(canvas, frame~)
  canvas.to_rgba_bytes()
}
