//// Geometry and color math for the lantern extension. The draw language only
//// has integers, so circles, beziers, and hue shifts are sampled here and the
//// built-ins round back to ints when they return a Point or an Ink.

import gleam/float
import gleam/int
import gleam/list
import shape.{type Point, Point}

const pi = 3.141592653589793

const tau = 6.283185307179586

const half_pi = 1.5707963267948966

/// `rgb(r,g,b)` with each channel clamped to 0..255.
pub fn css_rgb(r: Int, g: Int, b: Int) -> String {
  "rgb("
  <> int.to_string(int.clamp(r, 0, 255))
  <> ","
  <> int.to_string(int.clamp(g, 0, 255))
  <> ","
  <> int.to_string(int.clamp(b, 0, 255))
  <> ")"
}

/// Rotate an RGB color by `degrees` around the hue wheel.
pub fn hue_shift(r: Int, g: Int, b: Int, degrees: Int) -> #(Int, Int, Int) {
  let #(h, s, l) = rgb_to_hsl(unit(r), unit(g), unit(b))
  let turned = case float.modulo(h +. int.to_float(degrees), 360.0) {
    Ok(v) -> v
    Error(_) -> 0.0
  }
  hsl_to_rgb(turned, s, l)
}

/// Rotate `(x, y)` clockwise around `(ox, oy)`. 0° leaves the point put;
/// 90° sends a point to the right of the origin downward, matching the canvas.
pub fn spin_xy(x: Int, y: Int, ox: Int, oy: Int, degrees: Int) -> #(Int, Int) {
  let t = int.to_float(degrees) *. pi /. 180.0
  let dx = int.to_float(x - ox)
  let dy = int.to_float(y - oy)
  let c = cos(t)
  let s = sin(t)
  #(
    float.round(int.to_float(ox) +. dx *. c -. dy *. s),
    float.round(int.to_float(oy) +. dx *. s +. dy *. c),
  )
}

/// Vertices of a regular polygon, clockwise from the +x axis, then turned by
/// `turn` degrees. `sides` is assumed to be at least 3.
pub fn regular_points(
  cx: Int,
  cy: Int,
  radius: Int,
  sides: Int,
  turn: Int,
) -> List(#(Int, Int)) {
  do_regular(0, sides, cx, cy, int.absolute_value(radius), turn, [])
}

/// A circular arc, including both endpoints. A sweep of ±360° (or more, which
/// is clamped) is a closed loop whose last point is exactly its first.
pub fn arc_points(
  center: Point,
  radius: Float,
  from_deg: Float,
  sweep_deg: Float,
) -> List(Point) {
  let sweep = clamp_sweep(sweep_deg)
  let steps = sample_count(radius, sweep)
  let closed = float.absolute_value(sweep) >=. 359.999
  let last = case closed {
    True -> steps - 1
    False -> steps
  }
  let pts = do_arc(0, last, steps, center, radius, from_deg, sweep, [])
  case closed, pts {
    True, [first, ..] -> list.append(pts, [first])
    _, _ -> pts
  }
}

/// Points of a full circle, closed exactly.
pub fn circle_points(center: Point, radius: Float) -> List(Point) {
  arc_points(center, radius, 0.0, 360.0)
}

/// Quadratic Bezier from `a` through control `b` to `c`.
pub fn quad_points(a: Point, b: Point, c: Point) -> List(Point) {
  sample_quad(0, 24, a, b, c, [])
}

/// Cubic Bezier from `a` through controls `b` and `c` to `d`.
pub fn cubic_points(a: Point, b: Point, c: Point, d: Point) -> List(Point) {
  sample_cubic(0, 28, a, b, c, d, [])
}

fn unit(n: Int) -> Float {
  int.to_float(int.clamp(n, 0, 255)) /. 255.0
}

fn rgb_to_hsl(rf: Float, gf: Float, bf: Float) -> #(Float, Float, Float) {
  let max = max3(rf, gf, bf)
  let min = min3(rf, gf, bf)
  let l = { max +. min } /. 2.0
  let d = max -. min
  case d <. 0.000001 {
    True -> #(0.0, 0.0, l)
    False -> {
      let s = case l >. 0.5 {
        True -> d /. { 2.0 -. max -. min }
        False -> d /. { max +. min }
      }
      let h6 = case max == rf {
        True -> {
          let h = { gf -. bf } /. d
          case gf <. bf {
            True -> h +. 6.0
            False -> h
          }
        }
        False ->
          case max == gf {
            True -> { bf -. rf } /. d +. 2.0
            False -> { rf -. gf } /. d +. 4.0
          }
      }
      #(h6 *. 60.0, s, l)
    }
  }
}

fn hsl_to_rgb(h: Float, s: Float, l: Float) -> #(Int, Int, Int) {
  case s <. 0.000001 {
    True -> {
      let c = float.round(l *. 255.0)
      #(c, c, c)
    }
    False -> {
      let q = case l <. 0.5 {
        True -> l *. { 1.0 +. s }
        False -> l +. s -. l *. s
      }
      let p = 2.0 *. l -. q
      let hk = h /. 360.0
      #(
        float.round(hue_to_rgb(p, q, hk +. 1.0 /. 3.0) *. 255.0),
        float.round(hue_to_rgb(p, q, hk) *. 255.0),
        float.round(hue_to_rgb(p, q, hk -. 1.0 /. 3.0) *. 255.0),
      )
    }
  }
}

fn hue_to_rgb(p: Float, q: Float, t: Float) -> Float {
  let t = case t <. 0.0 {
    True -> t +. 1.0
    False -> t
  }
  let t = case t >. 1.0 {
    True -> t -. 1.0
    False -> t
  }
  case t <. { 1.0 /. 6.0 } {
    True -> p +. { q -. p } *. 6.0 *. t
    False ->
      case t <. 0.5 {
        True -> q
        False ->
          case t <. { 2.0 /. 3.0 } {
            True -> p +. { q -. p } *. { 2.0 /. 3.0 -. t } *. 6.0
            False -> p
          }
      }
  }
}

fn max3(a: Float, b: Float, c: Float) -> Float {
  let m = case a >. b {
    True -> a
    False -> b
  }
  case m >. c {
    True -> m
    False -> c
  }
}

fn min3(a: Float, b: Float, c: Float) -> Float {
  let m = case a <. b {
    True -> a
    False -> b
  }
  case m <. c {
    True -> m
    False -> c
  }
}

fn do_regular(
  i: Int,
  sides: Int,
  cx: Int,
  cy: Int,
  radius: Int,
  turn: Int,
  acc: List(#(Int, Int)),
) -> List(#(Int, Int)) {
  case i == sides {
    True -> list.reverse(acc)
    False -> {
      let deg =
        int.to_float(turn) +. int.to_float(i) *. 360.0 /. int.to_float(sides)
      let t = deg *. pi /. 180.0
      let x = float.round(int.to_float(cx) +. int.to_float(radius) *. cos(t))
      let y = float.round(int.to_float(cy) +. int.to_float(radius) *. sin(t))
      do_regular(i + 1, sides, cx, cy, radius, turn, [#(x, y), ..acc])
    }
  }
}

fn clamp_sweep(sweep: Float) -> Float {
  case sweep >. 360.0 {
    True -> 360.0
    False ->
      case sweep <. -360.0 {
        True -> -360.0
        False -> sweep
      }
  }
}

// About one sample every 5°, and denser on a long arc, clamped to 8..90.
fn sample_count(radius: Float, sweep: Float) -> Int {
  let span = float.absolute_value(sweep)
  let by_angle = float.round(span /. 5.0)
  let by_size = float.round(float.absolute_value(radius) *. span /. 500.0)
  let n = case by_angle > by_size {
    True -> by_angle
    False -> by_size
  }
  case n < 8 {
    True -> 8
    False ->
      case n > 90 {
        True -> 90
        False -> n
      }
  }
}

fn do_arc(
  i: Int,
  last: Int,
  steps: Int,
  center: Point,
  radius: Float,
  from_deg: Float,
  sweep: Float,
  acc: List(Point),
) -> List(Point) {
  case i > last {
    True -> list.reverse(acc)
    False -> {
      let t = int.to_float(i) /. int.to_float(steps)
      let deg = from_deg +. sweep *. t
      do_arc(i + 1, last, steps, center, radius, from_deg, sweep, [
        polar(center, radius, deg),
        ..acc
      ])
    }
  }
}

fn polar(center: Point, radius: Float, deg: Float) -> Point {
  let t = deg *. pi /. 180.0
  Point(center.x +. radius *. cos(t), center.y +. radius *. sin(t))
}

fn sample_quad(
  i: Int,
  steps: Int,
  a: Point,
  b: Point,
  c: Point,
  acc: List(Point),
) -> List(Point) {
  case i > steps {
    True -> list.reverse(acc)
    False -> {
      let t = int.to_float(i) /. int.to_float(steps)
      let u = 1.0 -. t
      let x = u *. u *. a.x +. 2.0 *. u *. t *. b.x +. t *. t *. c.x
      let y = u *. u *. a.y +. 2.0 *. u *. t *. b.y +. t *. t *. c.y
      sample_quad(i + 1, steps, a, b, c, [Point(x, y), ..acc])
    }
  }
}

fn sample_cubic(
  i: Int,
  steps: Int,
  a: Point,
  b: Point,
  c: Point,
  d: Point,
  acc: List(Point),
) -> List(Point) {
  case i > steps {
    True -> list.reverse(acc)
    False -> {
      let t = int.to_float(i) /. int.to_float(steps)
      let u = 1.0 -. t
      let uu = u *. u
      let tt = t *. t
      let x =
        uu
        *. u
        *. a.x
        +. 3.0
        *. uu
        *. t
        *. b.x
        +. 3.0
        *. u
        *. tt
        *. c.x
        +. tt
        *. t
        *. d.x
      let y =
        uu
        *. u
        *. a.y
        +. 3.0
        *. uu
        *. t
        *. b.y
        +. 3.0
        *. u
        *. tt
        *. c.y
        +. tt
        *. t
        *. d.y
      sample_cubic(i + 1, steps, a, b, c, d, [Point(x, y), ..acc])
    }
  }
}

// Range-reduce to [-pi, pi], then to [-pi/2, pi/2], then a Taylor polynomial.
fn sin(x: Float) -> Float {
  let turns = float.floor({ x +. pi } /. tau)
  let y = x -. turns *. tau
  let y = case y >. half_pi {
    True -> pi -. y
    False ->
      case y <. 0.0 -. half_pi {
        True -> 0.0 -. pi -. y
        False -> y
      }
  }
  let y2 = y *. y
  let y3 = y2 *. y
  let y5 = y3 *. y2
  let y7 = y5 *. y2
  let y9 = y7 *. y2
  let y11 = y9 *. y2
  y
  -. y3
  /. 6.0
  +. y5
  /. 120.0
  -. y7
  /. 5040.0
  +. y9
  /. 362_880.0
  -. y11
  /. 39_916_800.0
}

fn cos(x: Float) -> Float {
  sin(x +. half_pi)
}
