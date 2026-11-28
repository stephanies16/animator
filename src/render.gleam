//// Convert each shape into a list of points called a RenderPath.

import geometry
import gleam/list
import shape.{
  type Path, type Point, Arc, Curve, Disk, Line, Pane, Polygon, Ribbon, Ring,
  Stroke,
}

/// One path as canvas.mjs setDrawing consumes it (field by field): the
/// polyline, stroke colour/width, and the start and end times (in tenths of a second)
/// between which the reveal runs — so the renderer's clock needs no shape
/// knowledge.
pub type RenderPath {
  RenderPath(
    points: List(Point),
    thickness: Float,
    color: String,
    start: Float,
    end: Float,
  )
}

// ── The canvas (canvas.mjs) ───────────────────────────────────────────────────

/// Replace the drawing being animated in the page's
/// `<canvas id="animation-canvas">` element. If that element doesn't appear within
/// about 10 seconds, this logs an error to the browser console. This keeps the
/// current time, so a drawing that replaces a finished one appears complete. To
/// animate it from the start, also call reset_clock.
@external(javascript, "./canvas.mjs", "setDrawing")
pub fn set_drawing(paths: List(RenderPath)) -> Nil

/// Set the animation's speed, as a multiple of its normal speed: 1.0 is normal and
/// is where it starts, 0.0 pauses, and a negative rate plays it backward.
/// Time stops at the start of the drawing and when its last path finishes, so
/// playing a finished drawing again takes a call to reset_clock.
@external(javascript, "./canvas.mjs", "setSpeed")
pub fn set_speed(rate: Float) -> Nil

/// Jump the animation back to its start, where the canvas is empty.
@external(javascript, "./canvas.mjs", "resetClock")
pub fn reset_clock() -> Nil

pub fn render_path(path: Path, color: String) -> RenderPath {
  case path.shape {
    Line(a, b) -> stroke_path(path, [a, b], color)
    Stroke(a, b, ink) -> stroke_path(path, [a, b], ink)
    Ring(center, radius, ink) ->
      stroke_path(path, geometry.circle_points(center, radius), ink)
    Disk(center, radius, ink) ->
      fill_path(path, geometry.circle_points(center, radius), ink)
    Arc(center, radius, from_deg, sweep_deg, ink) ->
      stroke_path(
        path,
        geometry.arc_points(center, radius, from_deg, sweep_deg),
        ink,
      )
    Curve(a, control, b, ink) ->
      stroke_path(path, geometry.quad_points(a, control, b), ink)
    Ribbon(a, c1, c2, b, ink) ->
      stroke_path(path, geometry.cubic_points(a, c1, c2, b), ink)
    Polygon(points, ink) -> stroke_path(path, close_loop(points), ink)
    Pane(points, ink) -> fill_path(path, points, ink)
  }
}

fn stroke_path(path: Path, points: List(Point), color: String) -> RenderPath {
  RenderPath(points, path.thickness, color, path.start, path.end)
}

// The canvas treats a color beginning with "fill:" as a shape that fades in
// rather than a pen stroke. RenderPath itself stays a polyline plus a color,
// which is what the existing canvas fields already carry.
fn fill_path(path: Path, points: List(Point), color: String) -> RenderPath {
  RenderPath(points, path.thickness, "fill:" <> color, path.start, path.end)
}

fn close_loop(points: List(Point)) -> List(Point) {
  case points {
    [first, ..] -> list.append(points, [first])
    [] -> []
  }
}
