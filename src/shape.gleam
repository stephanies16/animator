//// The drawing Path types produced by the evaluator and rendered by the
//// animator.
////
//// The canvas maps a 1000-wide box centred on the origin onto its full size, and
//// x, y, and thickness are all in those units.

/// A point in world coordinates.
pub type Point {
  Point(x: Float, y: Float)
}

pub type Shape {
  Line(start: Point, end: Point)
  // Lantern extension. Color is a css rgb() string. Line is unchanged, so the
  // app still chooses its color; these variants carry their own.
  Stroke(start: Point, end: Point, color: String)
  Ring(center: Point, radius: Float, color: String)
  Disk(center: Point, radius: Float, color: String)
  Arc(
    center: Point,
    radius: Float,
    from_deg: Float,
    sweep_deg: Float,
    color: String,
  )
  Curve(start: Point, control: Point, end: Point, color: String)
  Ribbon(
    start: Point,
    control1: Point,
    control2: Point,
    end: Point,
    color: String,
  )
  Polygon(points: List(Point), color: String)
  Pane(points: List(Point), color: String)
}

pub type Path {
  // start and end are the times (in tenths of a second) between which the path is
  // drawn: the reveal runs linearly from nothing at start to the complete shape at
  // end. A path with end <= start appears complete the moment it starts.
  Path(shape: Shape, start: Float, end: Float, thickness: Float)
}
