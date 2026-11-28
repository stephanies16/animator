//// Drawing a program: call its draw function on the shape slider's value and
//// convert the list it returns into the Paths the animator renders.
////
//// The user's integers become the Float fields the geometry needs.

import errors.{type EvalError, BadDrawing, PathLimit}
import evaluator.{type GlobalFrame, type Value, VData, VInt, VList}
import geometry
import gleam/int
import gleam/list
import gleam/result
import limits
import shape.{
  type Path, type Point, type Shape, Arc, Curve, Disk, Line, Pane, Path, Point,
  Polygon, Ribbon, Ring, Stroke,
}

/// Call the program's draw function on shape_slider, returning its list of
/// paths or the evaluation error, so the app can show failures.
pub fn try_draw(
  shape_slider: Int,
  global: GlobalFrame,
) -> Result(List(Path), EvalError) {
  case evaluator.run("draw", [VInt(shape_slider)], global) {
    Ok(VList(items)) ->
      // The step allowance bounds what evaluation can build, but the
      // renderer redraws every path each frame, so a finished drawing is
      // also capped.
      case list.length(items) > limits.path_limit {
        True -> Error(PathLimit)
        False -> list.try_map(items, to_path)
      }
    Ok(_) -> Error(BadDrawing("return value of draw is not a list"))
    Error(err) -> Error(err)
  }
}

fn to_path(v: Value) -> Result(Path, EvalError) {
  case v {
    VData("Path", [shape, VInt(start), VInt(end), VInt(thickness)]) -> {
      use s <- result.try(to_shape(shape))
      Ok(Path(
        s,
        int.to_float(start),
        int.to_float(end),
        int.to_float(thickness),
      ))
    }
    _ -> Error(BadDrawing("some element is not a well-formed path"))
  }
}

fn to_shape(v: Value) -> Result(Shape, EvalError) {
  case v {
    VData("Line", [start, end]) -> {
      use a <- result.try(to_point(start))
      use b <- result.try(to_point(end))
      Ok(Line(a, b))
    }
    VData("Stroke", [start, end, ink]) -> {
      use a <- result.try(to_point(start))
      use b <- result.try(to_point(end))
      use color <- result.try(to_color(ink))
      Ok(Stroke(a, b, color))
    }
    VData("Ring", [center, radius, ink]) -> {
      use c <- result.try(to_point(center))
      use r <- result.try(to_radius(radius))
      use color <- result.try(to_color(ink))
      Ok(Ring(c, r, color))
    }
    VData("Disk", [center, radius, ink]) -> {
      use c <- result.try(to_point(center))
      use r <- result.try(to_radius(radius))
      use color <- result.try(to_color(ink))
      Ok(Disk(c, r, color))
    }
    VData("Arc", [center, radius, from, sweep, ink]) -> {
      use c <- result.try(to_point(center))
      use r <- result.try(to_radius(radius))
      use a <- result.try(to_angle(from))
      use s <- result.try(to_angle(sweep))
      use color <- result.try(to_color(ink))
      Ok(Arc(c, r, a, s, color))
    }
    VData("Curve", [start, control, end, ink]) -> {
      use a <- result.try(to_point(start))
      use b <- result.try(to_point(control))
      use c <- result.try(to_point(end))
      use color <- result.try(to_color(ink))
      Ok(Curve(a, b, c, color))
    }
    VData("Ribbon", [start, control1, control2, end, ink]) -> {
      use a <- result.try(to_point(start))
      use b <- result.try(to_point(control1))
      use c <- result.try(to_point(control2))
      use d <- result.try(to_point(end))
      use color <- result.try(to_color(ink))
      Ok(Ribbon(a, b, c, d, color))
    }
    VData("Polygon", [points, ink]) -> {
      use pts <- result.try(to_points(points, 3))
      use color <- result.try(to_color(ink))
      Ok(Polygon(pts, color))
    }
    VData("Pane", [points, ink]) -> {
      use pts <- result.try(to_points(points, 3))
      use color <- result.try(to_color(ink))
      Ok(Pane(pts, color))
    }
    _ -> Error(BadDrawing("a Path's shape must be a recognized shape"))
  }
}

fn to_color(v: Value) -> Result(String, EvalError) {
  case v {
    VData("Ink", [VInt(r), VInt(g), VInt(b)]) -> Ok(geometry.css_rgb(r, g, b))
    _ -> Error(BadDrawing("expected an Ink(r, g, b) color"))
  }
}

fn to_radius(v: Value) -> Result(Float, EvalError) {
  case v {
    VInt(n) -> Ok(int.to_float(int.absolute_value(n)))
    _ -> Error(BadDrawing("expected a radius"))
  }
}

fn to_angle(v: Value) -> Result(Float, EvalError) {
  case v {
    VInt(n) -> Ok(int.to_float(n))
    _ -> Error(BadDrawing("expected an angle in degrees"))
  }
}

fn to_points(v: Value, at_least: Int) -> Result(List(Point), EvalError) {
  case v {
    VList(items) ->
      case list.length(items) < at_least {
        True ->
          Error(BadDrawing(
            "a polygon needs at least " <> int.to_string(at_least) <> " points",
          ))
        False -> list.try_map(items, to_point)
      }
    _ -> Error(BadDrawing("expected a list of Points"))
  }
}

fn to_point(v: Value) -> Result(Point, EvalError) {
  case v {
    VData("Point", [VInt(x), VInt(y)]) ->
      Ok(Point(int.to_float(x), int.to_float(y)))
    _ -> Error(BadDrawing("expected a Point"))
  }
}
