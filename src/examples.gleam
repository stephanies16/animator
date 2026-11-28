//// The drawings that a browser with no saved library starts with: each one's
//// name and source.

pub const all = [
  #(
    "fan",
    "fn draw(shape_slider: Int) -> List(Path) {
  fan(30, Point(-200, -200))
}

fn fan(n: Int, start: Point) -> List(Path) {
  case n > 0 {
    True -> [Path(Line(start, Point(n * 10, 200)), 0, 30, 3), ..fan(n - 1, start)]
    False -> []
  }
}
",
  ),
  #(
    "square_spiral",
    "fn draw(shape_slider: Int) -> List(Path) {
  let turns = 20 + shape_slider / 4
  spiral(Point(0, 0), Point(1, 0), 0, turns)
}

fn spiral(p: Point, d: Point, i: Int, n: Int) -> List(Path) {
  case i == n {
    True -> []
    False -> {
      let len = { i / 2 + 1 } * 24
      let q = Point(p.x + d.x * len, p.y + d.y * len)
      [
        Path(Line(p, q), i * 3, i * 3 + 3, 3),
        ..spiral(q, Point(0 - d.y, d.x), i + 1, n)
      ]
    }
  }
}
",
  ),
  #(
    "string_art",
    "fn draw(shape_slider: Int) -> List(Path) {
  let n = 8 + shape_slider / 10
  list.flatten([
    quadrant(1, 1, n, 0),
    quadrant(-1, 1, n, n + 1),
    quadrant(-1, -1, n, { n + 1 } * 2),
    quadrant(1, -1, n, { n + 1 } * 3),
  ])
}

fn quadrant(sx: Int, sy: Int, n: Int, base: Int) -> List(Path) {
  strings(0, sx, sy, n, base)
}

fn strings(i: Int, sx: Int, sy: Int, n: Int, base: Int) -> List(Path) {
  case i > n {
    True -> []
    False -> {
      let a = Point(sx * 420 * i / n, 0)
      let b = Point(0, sy * 420 * { n - i } / n)
      let t = { base + i } * 2
      [Path(Line(a, b), t, t + 8, 2), ..strings(i + 1, sx, sy, n, base)]
    }
  }
}
",
  ),
  #(
    "tree",
    "fn draw(shape_slider: Int) -> List(Path) {
  let depth = 4 + shape_slider / 20
  branch(Point(0, 420), Point(0, -220), 0, depth)
}

fn branch(p: Point, d: Point, level: Int, depth: Int) -> List(Path) {
  case level == depth {
    True -> []
    False -> {
      let q = Point(p.x + d.x, p.y + d.y)
      let left = Point({ d.x - d.y } / 2, { d.y + d.x } / 2)
      let right = Point({ d.x + d.y } / 2, { d.y - d.x } / 2)
      [
        Path(Line(p, q), level * 4, level * 4 + 4, depth - level),
        ..list.append(
          branch(q, left, level + 1, depth),
          branch(q, right, level + 1, depth),
        )
      ]
    }
  }
}
",
  ),
  #(
    "rose_window",
    "fn draw(shape_slider: Int) -> List(Path) {
  let n = 6 + shape_slider / 8
  let turn = shape_slider * 4
  list.flatten([
    ground(n),
    panes(0, n, turn, turn),
    leading(0, n, turn, turn),
    tips(0, n, turn, turn),
    center(turn),
  ])
}

fn ground(n: Int) -> List(Path) {
  let gold = Ink(232, 196, 104)
  [
    Path(Ring(Point(0, 0), 300, gold), 0, n * 2 + 16, 4),
    Path(Ring(Point(0, 0), 86, gold), 0, 18, 3),
  ]
}

fn center(turn: Int) -> List(Path) {
  let gold = Ink(232, 196, 104)
  let cream = mix(Ink(255, 214, 120), Ink(255, 255, 255), 35)
  [
    Path(Disk(Point(0, 0), 34, cream), 0, 8, 0),
    Path(Disk(Point(0, 0), 14, Ink(92, 36, 28)), 4, 12, 0),
    Path(Ring(Point(0, 0), 48, gold), 2, 14, 3),
    Path(Polygon(regular(Point(0, 0), 26, 6, turn), gold), 6, 16, 2),
  ]
}

fn step_of(i: Int, n: Int, turn: Int, cursor: Int) -> Int {
  case i == { n - 1 } {
    True -> turn + 360 - cursor
    False -> 360 / n
  }
}

fn panes(i: Int, n: Int, turn: Int, cursor: Int) -> List(Path) {
  case i == n {
    True -> []
    False -> {
      let step = step_of(i, n, turn, cursor)
      let half = cursor + step / 2
      let origin = Point(0, 0)
      let inner = spin(Point(96, 0), origin, half)
      let shoulder0 = spin(Point(188, 0), origin, cursor)
      let shoulder1 = spin(Point(188, 0), origin, cursor + step)
      let tip = spin(Point(268, 0), origin, half)
      let glass = hue(Ink(42, 108, 214), cursor)
      let spark = mix(glass, Ink(255, 255, 255), 45)
      [
        Path(
          Pane([inner, shoulder0, tip, shoulder1], glass),
          i * 2,
          i * 2 + 10,
          0,
        ),
        Path(Disk(mid(inner, tip), 5, spark), i * 2 + 3, i * 2 + 9, 0),
        ..panes(i + 1, n, turn, cursor + step)
      ]
    }
  }
}

fn leading(i: Int, n: Int, turn: Int, cursor: Int) -> List(Path) {
  case i == n {
    True -> []
    False -> {
      let step = step_of(i, n, turn, cursor)
      let half = cursor + step / 2
      let origin = Point(0, 0)
      let inner = spin(Point(96, 0), origin, half)
      let shoulder0 = spin(Point(188, 0), origin, cursor)
      let shoulder1 = spin(Point(188, 0), origin, cursor + step)
      let tip = spin(Point(268, 0), origin, half)
      let bow = spin(Point(64, 0), origin, half)
      let gold = Ink(232, 196, 104)
      let wine = hue(Ink(186, 64, 96), cursor)
      [
        Path(Arc(origin, 188, cursor, step, gold), i * 2, i * 2 + 8, 2),
        Path(Curve(shoulder0, tip, shoulder1, gold), i * 2 + 1, i * 2 + 9, 2),
        Path(Stroke(inner, shoulder0, gold), i * 2, i * 2 + 7, 2),
        Path(Stroke(inner, shoulder1, gold), i * 2, i * 2 + 7, 2),
        Path(Ribbon(shoulder0, bow, bow, shoulder1, wine), i * 2 + 2, i * 2 + 11, 2),
        ..leading(i + 1, n, turn, cursor + step)
      ]
    }
  }
}

fn tips(i: Int, n: Int, turn: Int, cursor: Int) -> List(Path) {
  case i == n {
    True -> []
    False -> {
      let step = step_of(i, n, turn, cursor)
      let tip = spin(Point(268, 0), Point(0, 0), cursor + step / 2)
      let gem = shift(tip, tip.x / 18, tip.y / 18)
      [
        Path(Disk(gem, 11, hue(Ink(255, 176, 64), cursor)), i * 2 + 4, i * 2 + 12, 0),
        ..tips(i + 1, n, turn, cursor + step)
      ]
    }
  }
}
",
  ),
]
