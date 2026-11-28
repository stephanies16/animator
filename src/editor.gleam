//// The draw-function code pane: the CodeMirror FFI glue and the side-by-side
//// panel view. app wires the editor's messages through the generic msg-typed
//// helpers here, so this module never depends back on app.

import gleam/list
import lustre/attribute as attr
import lustre/effect.{type Effect}
import lustre/element.{type Element}
import lustre/element/html
import lustre/event

// ── CodeMirror FFI ──────────────────────────────────────────────────────────

@external(javascript, "./editor_ffi.mjs", "mountEditor")
fn do_mount(text: String, on_change: fn(String) -> Nil) -> Nil

/// Mount a CodeMirror editor showing text, routing every edit through on_change.
/// Mounting tears down any previous editor itself, so re-mounting just calls this
/// again — there is no separate unmount.
/// Mounting an editor doesn't change the animation. To animate the text in a
/// new editor, the caller has to update the animation too.
pub fn mount(text: String, on_change: fn(String) -> msg) -> Effect(msg) {
  effect.from(fn(dispatch) { do_mount(text, fn(t) { dispatch(on_change(t)) }) })
}

// ── View ──────────────────────────────────────────────────────────────────────

/// The code panel that sits beside the drawing: the live editor and a reference
/// of the built-in inputs and functions. The latest code that runs is rendered
/// continuously, so there is no explicit apply step.
pub fn view_panel(on_collapse: msg) -> Element(msg) {
  html.div([attr.class("code-panel")], [
    html.div([attr.class("code-header")], [
      html.span([attr.class("code-title")], [html.text("draw code")]),
      html.button(
        [
          attr.class("icon-btn"),
          attr.attribute("title", "Hide code"),
          event.on_click(on_collapse),
        ],
        [html.text("⟨")],
      ),
    ]),
    // The editor fills this wrapper.
    html.div([attr.class("code-editor-wrap")], [
      // CodeMirror mounts into this node (see mount). It is rendered as
      // unsafe_raw_html with constant empty content so Lustre never
      // re-patches it and the editor DOM survives re-renders.
      element.unsafe_raw_html(
        "",
        "div",
        [attr.id("code-editor"), attr.class("code-editor")],
        "",
      ),
    ]),
    view_reference_panel(),
  ])
}

// ── Built-in reference ──────────────────────────────────────────────────────

// One entry in the reference panel: a signature (monospace) and a plain-English
// description.
type RefEntry {
  RefEntry(signature: String, description: String)
}

fn inputs() -> List(RefEntry) {
  [
    RefEntry("shape_slider: Int", "the shape slider value, in [0, 100]"),
  ]
}

fn functions() -> List(RefEntry) {
  [
    RefEntry("random(min: Int, max: Int) -> Int", "a random int in [min, max)"),
    RefEntry("abs(n: Int) -> Int", "the absolute value of `n`"),
    RefEntry(
      "Point(x: Int, y: Int)",
      "a point on the canvas: (0, 0) is the center, x and y run from -500 to 500, and y grows downward",
    ),
    RefEntry("Line(start: Point, end: Point)", "a straight-line shape"),
    RefEntry(
      "Path(shape, start: Int, end: Int, thickness: Int)",
      "draws a shape between times `start` and `end`, in 1/10 s (end <= start draws it instantly)",
    ),
  ]
}

// The gleam/list functions the language supports, under their real names. A
// fn(...) below is any function: a fn(x) { ... } written on the spot, a
// helper's name, or a capture like add(1, _).
fn list_functions() -> List(RefEntry) {
  [
    RefEntry(
      "list.map(list, fn(a) -> b) -> List(b)",
      "each element through `fn`",
    ),
    RefEntry(
      "list.filter(list, fn(a) -> Bool) -> List(a)",
      "only the elements `fn` says True to",
    ),
    RefEntry("list.append(list, list) -> List(a)", "one list after the other"),
    RefEntry("list.length(list) -> Int", "the number of elements"),
    RefEntry(
      "list.flatten(List(List(a))) -> List(a)",
      "the inner lists, end to end",
    ),
  ]
}

// Colored curves and filled glass. Angles are degrees: 0 points right, and
// positive is clockwise, because y grows downward. Channels are 0..255.
fn lantern_functions() -> List(RefEntry) {
  [
    RefEntry("Ink(r: Int, g: Int, b: Int)", "a color; channels clamp to 0..255"),
    RefEntry(
      "Stroke(start: Point, end: Point, ink: Ink)",
      "a straight line in that color",
    ),
    RefEntry(
      "Ring(center: Point, radius: Int, ink: Ink)",
      "a circle outline (a negative radius is drawn positive)",
    ),
    RefEntry(
      "Disk(center: Point, radius: Int, ink: Ink)",
      "a filled circle that fades in; thickness outlines it, 0 is fill only",
    ),
    RefEntry(
      "Arc(center, radius, from: Int, sweep: Int, ink: Ink)",
      "part of a circle; sweep is how many degrees clockwise",
    ),
    RefEntry(
      "Curve(start: Point, control: Point, end: Point, ink: Ink)",
      "a quadratic curve bending toward control",
    ),
    RefEntry(
      "Ribbon(start, control1, control2, end, ink: Ink)",
      "a cubic curve through two control points",
    ),
    RefEntry(
      "Polygon(points: List(Point), ink: Ink)",
      "a closed outline; needs at least 3 points",
    ),
    RefEntry(
      "Pane(points: List(Point), ink: Ink)",
      "a filled polygon that fades in, same outline rule as Disk",
    ),
    RefEntry(
      "mix(a: Ink, b: Ink, t: Int) -> Ink",
      "blend a toward b; t is a percent, clamped to 0..100",
    ),
    RefEntry(
      "hue(ink: Ink, degrees: Int) -> Ink",
      "rotate a color around the wheel",
    ),
    RefEntry(
      "spin(point: Point, around: Point, degrees: Int) -> Point",
      "rotate point clockwise around another",
    ),
    RefEntry(
      "shift(point: Point, dx: Int, dy: Int) -> Point",
      "move a point by dx and dy",
    ),
    RefEntry("mid(a: Point, b: Point) -> Point", "the midpoint, truncated"),
    RefEntry(
      "regular(center, radius, sides: Int, turn: Int) -> List(Point)",
      "vertices of a regular polygon, 3 to 360 sides, turned clockwise",
    ),
  ]
}

// A collapsible panel of the inputs and built-ins available to draw, with
// their types/signatures. Uses native <details>/<summary> so it needs no model
// state, and starts collapsed to leave more room for the editor.
fn view_reference_panel() -> Element(msg) {
  html.details([attr.class("reference")], [
    html.summary([attr.class("reference-summary")], [
      html.text("Built-ins"),
    ]),
    html.div([attr.class("reference-body")], [
      ref_group("Inputs", inputs()),
      ref_group("Functions", functions()),
      ref_group("Lists", list_functions()),
      ref_group("Lantern", lantern_functions()),
    ]),
  ])
}

fn ref_group(title: String, entries: List(RefEntry)) -> Element(msg) {
  html.div([attr.class("reference-group")], [
    html.div([attr.class("reference-group-title")], [html.text(title)]),
    html.div(
      [attr.class("reference-rows")],
      list.map(entries, fn(e) {
        html.div([attr.class("reference-row")], [
          html.code([attr.class("reference-sig")], [
            html.text(e.signature),
          ]),
          html.span([attr.class("reference-desc")], [
            html.text(e.description),
          ]),
        ])
      }),
    ),
  ])
}
