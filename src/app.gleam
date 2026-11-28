//// Animator -- an application for program-generated drawings.

import builtins
import data.{type Library}
import drawing
import editor
import errors
import gleam/float
import gleam/int
import gleam/list
import gleam/result
import lustre
import lustre/attribute as attr
import lustre/effect.{type Effect}
import lustre/element.{type Element}
import lustre/element/html
import lustre/event
import parser
import render
import shape.{type Path}

/// Your app's public address, once you've deployed it in Problem 13, such as
/// "https://your-username.github.io/animator/".
pub const public_url = "https://stephanies16.github.io/animator/"

/// Set to True if you would like your app's URL included in the course gallery.
pub const include_app_in_gallery = False

/// A link to your video from Problem 14, which anyone with the link can watch.
pub const video_url = ""

/// Set to True if you would like your video included in the course gallery.
pub const include_video_in_gallery = False

/// Starter source for a newly created drawing.
const new_drawing_source = "fn draw(shape_slider: Int) -> List(Path) {\n  []\n}\n"

/// Sentinel <option> value that triggers the new-drawing prompt.
const new_option = "__new__"

// ── Model ──────────────────────────────────────────────────────────────────────

pub type Model {
  Model(
    source: String,
    code_open: Bool,
    output: String,
    shape_slider: Int,
    speed: Float,
    library: Library,
  )
}

pub type Msg {
  SetCode(String)
  SetShapeSlider(Int)
  SetSpeed(Float)
  ResetClock
  SelectDrawing(String)

  // Layout controls
  ToggleCode
}

// ── Init ───────────────────────────────────────────────────────────────────────

pub fn init(_flags: Nil) -> #(Model, Effect(Msg)) {
  let library = data.load_library()
  let source = data.current_source(library)
  #(
    Model(
      source:,
      code_open: True,
      output: "",
      shape_slider: 10,
      speed: 1.0,
      library:,
    ),
    effect.batch([
      editor.mount(source, SetCode),
      effect.from(fn(dispatch) { dispatch(SetCode(source)) }),
    ]),
  )
}

// Parse and evaluate a draw function at the given shape-slider value, returning
// the rendered paths on success, or a human-readable message on failure.
fn run_source(shape_slider: Int, source: String) -> Result(List(Path), String) {
  case parser.parse_program(source, builtins.global_frame()) {
    Error(msg) -> Error(msg)
    Ok(program) ->
      drawing.try_draw(shape_slider, program)
      // Convert Error(EvalError) to Error(String) with a useful error message.
      |> result.map_error(errors.error_message)
  }
}

/// Push paths (or clear on error) to the canvas; return an updated output string.
fn apply_drawing(shape_slider: Int, source: String) -> String {
  case run_source(shape_slider, source) {
    Ok(paths) -> {
      let render_paths =
        list.map(paths, fn(p) { render.render_path(p, "black") })
      render.set_drawing(render_paths)
      ""
    }
    Error(msg) -> {
      render.set_drawing([])
      msg
    }
  }
}

/// Open `source` in the editor, evaluate it, and return the updated model.
fn open_source(model: Model, source: String) -> #(Model, Effect(Msg)) {
  render.reset_clock()
  render.set_speed(model.speed)
  let output = apply_drawing(model.shape_slider, source)
  #(
    Model(..model, source:, output:),
    editor.mount(source, SetCode),
  )
}

// ── Update ─────────────────────────────────────────────────────────────────────

pub fn update(model: Model, msg: Msg) -> #(Model, Effect(Msg)) {
  case msg {
    ToggleCode -> #(Model(..model, code_open: !model.code_open), effect.none())

    ResetClock -> {
      render.reset_clock()
      render.set_speed(model.speed)
      #(model, effect.none())
    }

    // After each keystroke, evaluate, persist the current drawing, and animate.
    SetCode(text) -> {
      render.reset_clock()
      render.set_speed(model.speed)
      let output = apply_drawing(model.shape_slider, text)
      let library =
        data.set_drawing_source(model.library, model.library.current, text)
      data.save_library(library)
      #(Model(..model, source: text, output:, library:), effect.none())
    }

    // Re-draw with the new shape parameter; keep the clock so a finished
    // animation updates in place while dragging (see canvas.mjs).
    SetShapeSlider(value) -> {
      let output = apply_drawing(value, model.source)
      #(Model(..model, shape_slider: value, output:), effect.none())
    }

    SetSpeed(rate) -> {
      render.set_speed(rate)
      #(Model(..model, speed: rate), effect.none())
    }

    SelectDrawing(choice) ->
      case choice == new_option {
        True ->
          case data.ask_drawing_name() {
            Error(_) -> #(model, effect.none())
            Ok(name) -> {
              let library =
                data.add_drawing(model.library, name, new_drawing_source)
              data.save_library(library)
              let source = data.current_source(library)
              open_source(Model(..model, library:), source)
            }
          }
        False -> {
          let library = data.select_drawing(model.library, choice)
          data.save_library(library)
          let source = data.current_source(library)
          open_source(Model(..model, library:), source)
        }
      }
  }
}

// ── View ──────────────────────────────────────────────────────────────────
//
// Two side-by-side panes: the code editor on the left and its rendered output on
// the right. The code column can be hidden to expand the right pane.

pub fn view(model: Model) -> Element(Msg) {
  let app_class = case model.code_open {
    True -> "app"
    False -> "app code-hidden"
  }
  // The code column still exists even when hidden (CSS collapses it) so the
  // mounted CodeMirror editor keeps its state across show/hide.
  html.div([attr.class(app_class)], [
    html.div([attr.class("code-col")], [
      editor.view_panel(ToggleCode),
    ]),
    view_anim(model),
  ])
}

fn view_anim(model: Model) -> Element(Msg) {
  html.div([attr.class("canvas-area")], [
    view_reveal_code(model),
    html.canvas([
      attr.id("animation-canvas"),
      attr.class("canvas"),
    ]),
    view_controls(model),
    case model.output {
      "" -> element.none()
      msg -> html.pre([attr.class("output")], [html.text(msg)])
    },
  ])
}

fn view_controls(model: Model) -> Element(Msg) {
  html.div([attr.class("controls")], [
    view_drawing_select(model),
    view_slider(
      "Shape",
      "shape-slider",
      int.to_string(model.shape_slider),
      "0",
      "100",
      "1",
      fn(s) {
        case int.parse(s) {
          Ok(n) -> SetShapeSlider(n)
          Error(_) -> SetShapeSlider(model.shape_slider)
        }
      },
    ),
    view_slider(
      "Speed",
      "speed-slider",
      float.to_string(model.speed),
      "-3",
      "3",
      "0.1",
      fn(s) {
        case parse_rate(s) {
          Ok(r) -> SetSpeed(r)
          Error(_) -> SetSpeed(model.speed)
        }
      },
    ),
    html.button(
      [
        attr.class("icon-btn"),
        attr.attribute("title", "Restart animation"),
        event.on_click(ResetClock),
      ],
      [html.text("↺")],
    ),
  ])
}

fn view_drawing_select(model: Model) -> Element(Msg) {
  let options =
    list.map(model.library.drawings, fn(pair) {
      let #(name, _) = pair
      html.option(
        [
          attr.value(name),
          attr.selected(name == model.library.current),
        ],
        name,
      )
    })
  let new_opt =
    html.option([attr.value(new_option)], "+ new drawing…")
  html.label([attr.class("control drawing-select")], [
    html.span([], [html.text("Drawing")]),
    html.select(
      [
        attr.attribute("data-test-id", "drawing-select"),
        attr.value(model.library.current),
        event.on_change(SelectDrawing),
      ],
      list.append(options, [new_opt]),
    ),
  ])
}

/// Parse a range-input value as a Float. HTML may send whole numbers like
/// "-3" or "3", which Gleam's float.parse rejects (it requires a decimal).
fn parse_rate(s: String) -> Result(Float, Nil) {
  case float.parse(s) {
    Ok(rate) -> Ok(rate)
    Error(_) ->
      case int.parse(s) {
        Ok(n) -> Ok(int.to_float(n))
        Error(_) -> Error(Nil)
      }
  }
}

fn view_slider(
  label: String,
  test_id: String,
  value: String,
  min: String,
  max: String,
  step: String,
  on_change: fn(String) -> Msg,
) -> Element(Msg) {
  html.label([attr.class("control")], [
    html.span([], [html.text(label <> " " <> value)]),
    html.input([
      attr.type_("range"),
      attr.attribute("data-test-id", test_id),
      attr.min(min),
      attr.max(max),
      attr.step(step),
      attr.value(value),
      event.on_input(on_change),
    ]),
  ])
}

// The button that brings the code column back, overlaid on the top-left of the
// right pane. Nothing is rendered while the column is already showing (its own
// header holds the button that hides it).
fn view_reveal_code(model: Model) -> Element(Msg) {
  case model.code_open {
    True -> element.none()
    False ->
      html.button(
        [
          attr.class("icon-btn reveal-code"),
          attr.attribute("title", "Show code"),
          event.on_click(ToggleCode),
        ],
        [html.text("⟩")],
      )
  }
}

// ── Main ───────────────────────────────────────────────────────────────────────

pub fn main() -> Nil {
  let app = lustre.application(init, update, view)
  let assert Ok(_) = lustre.start(app, "#app", Nil)
  Nil
}
