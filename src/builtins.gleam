//// The built-in functions of the draw mini-language: random, the type
//// constructors, universal equality, the integer operators/comparisons, the
//// boolean operators, and a curated subset of gleam/list.
////
//// global_frame() produces a global frame that binds the built-ins, to which
//// parser.parse_program adds a program's functions. The split runs one direction —
//// this module builds on the evaluator's Values and calls its apply, while
//// the evaluator knows nothing about which built-ins exist — so the interpreter
//// itself can be read in evaluator.gleam alone.

import errors.{type EvalError, TypeError}
import evaluator.{
  type Bindings, type GlobalFrame, type Value, Builtin, VBool, VData, VFunc,
  VInt, VList, apply,
}
import geometry
import gleam/dict
import gleam/float
import gleam/int
import gleam/list
import gleam/result
import limits
import mutable_dict

/// A new global frame that binds the built-ins, ready for
/// parser.parse_program to add a program's functions.
pub fn global_frame() -> GlobalFrame {
  let frame = mutable_dict.new()
  let bind = fn(name, value) { mutable_dict.insert(frame, name, value) }
  dict.each(builtins(), bind)
  frame
}

// The built-in bindings of the global frame, shared by every draw function.
fn builtins() -> Bindings {
  dict.from_list([
    builtin("random", 2, builtin_random),
    builtin("abs", 1, builtin_abs),
    builtin("==", 2, builtin_eq),
    builtin("!=", 2, builtin_not_eq),
    // The parser only calls these once it has evaluated the left side to decide
    // that the right side is needed (see parser.convert_short_circuit).
    bool_op("&&", fn(x, y) { x && y }),
    bool_op("||", fn(x, y) { x || y }),
    int_op("+", fn(x, y) { x + y }),
    int_op("-", fn(x, y) { x - y }),
    int_op("*", fn(x, y) { x * y }),
    // Gleam's integer division truncates toward zero and yields 0 when
    // dividing by zero, so arithmetic can never crash the interpreter.
    int_op("/", fn(x, y) { x / y }),
    // Likewise, % is the remainder of that division, taking the sign of x,
    // and yields 0 when dividing by zero.
    int_op("%", fn(x, y) { x % y }),
    int_cmp("<", fn(x, y) { x < y }),
    int_cmp(">", fn(x, y) { x > y }),
    int_cmp("<=", fn(x, y) { x <= y }),
    int_cmp(">=", fn(x, y) { x >= y }),
    ..list.flatten([constructors(), list_builtins(), geometry_builtins()])
  ])
}

// Every record type's constructor, taking one argument per field. The field
// names come from the evaluator's constructors table, which also tells
// field access how to read them back. A constructor accepts any values, so it
// never errors.
fn constructors() -> List(#(String, Value)) {
  list.map(evaluator.constructors, fn(entry: evaluator.Constructor) {
    let #(tag, fields) = entry
    builtin(tag, list.length(fields), fn(args) { Ok(VData(tag, args)) })
  })
}

// An entry in the global environment: a named built-in function value.
fn builtin(
  name: String,
  num_args: Int,
  run: fn(List(Value)) -> Result(Value, EvalError),
) -> #(String, Value) {
  #(name, VFunc(Builtin(name, num_args, run)))
}

// ── gleam/list built-ins ────────────────────────────────────────────────────
//
// A curated subset of gleam/list, under its real names (list.map) and with
// gleam/list's own argument order and semantics, so what a user learns here
// is just Gleam. Much of the rest of gleam/list names types this language
// does not have (tuples, Result, Order, Dict).
//
// Every entry has the same shape — builtin(name, num_args, run) — and every run
// function pattern-matches its arguments, answering expects(name, "…") to anything
// of the wrong type. An argument that should be a function is simply handed to
// apply, which reports a non-function itself.

fn list_builtins() -> List(#(String, Value)) {
  [
    builtin("list.map", 2, fn(args) {
      case args {
        [VList(xs), f] ->
          result.map(list.try_map(xs, fn(x) { apply(f, [x]) }), VList)
        _ -> expects("list.map", "a list and a function")
      }
    }),
    builtin("list.filter", 2, fn(args) {
      case args {
        [VList(xs), keep] -> {
          use kept <- result.map(
            list.try_fold(xs, [], fn(acc, x) {
              case apply(keep, [x]) {
                Ok(VBool(True)) -> Ok([x, ..acc])
                Ok(VBool(False)) -> Ok(acc)
                Ok(_) ->
                  Error(TypeError(
                    "list.filter's function must return True or False",
                  ))
                Error(e) -> Error(e)
              }
            }),
          )
          VList(list.reverse(kept))
        }
        _ -> expects("list.filter", "a list and a function")
      }
    }),
    builtin("list.append", 2, fn(args) {
      case args {
        // Appending copies xs, one new cell per element (ys is shared), so
        // charge that many steps. Counting the copy is what keeps repeated
        // appends honest: doubling a list over and over soon asks a single
        // append for more cells than the whole allowance, so it trips
        // StepLimit instead of hanging or exhausting memory.
        [VList(xs), VList(ys)] -> {
          limits.charge(list.length(xs))
          Ok(VList(list.append(xs, ys)))
        }
        _ -> expects("list.append", "two lists")
      }
    }),
    builtin("list.length", 1, fn(args) {
      case args {
        // Counting walks the whole list, so charge that many steps.
        [VList(xs)] -> {
          let length = list.length(xs)
          limits.charge(length)
          Ok(VInt(length))
        }
        _ -> expects("list.length", "a list")
      }
    }),
    builtin("list.flatten", 1, fn(args) {
      case args {
        [VList(xss)] -> {
          use lists <- result.try(
            list.try_map(xss, fn(xs) {
              case xs {
                VList(elements) -> Ok(elements)
                _ -> expects("list.flatten", "a list")
              }
            }),
          )
          // The concatenation can dwarf every input (many sublists, possibly
          // shared), so charge for walking every sublist and copying every
          // element before building it — a huge result trips StepLimit
          // without ever being materialized.
          let total = list.fold(lists, 0, fn(n, l) { n + list.length(l) })
          limits.charge(list.length(lists) + total)
          Ok(VList(list.flatten(lists)))
        }
        _ -> expects("list.flatten", "a list of lists")
      }
    }),
  ]
}

// The type error a built-in reports for arguments of the wrong shape.
fn expects(name: String, what: String) -> Result(a, EvalError) {
  Error(TypeError(name <> " expects " <> what))
}

// ── Lantern geometry ──────────────────────────────────────────────────────────
//
// Colored shapes are ordinary constructors (see evaluator.constructors). These
// helpers are the part a constructor cannot do: rotate a point, blend an ink,
// and lay out a regular polygon, all in the integer-only language.

fn geometry_builtins() -> List(#(String, Value)) {
  [
    builtin("mix", 3, builtin_mix),
    builtin("hue", 2, builtin_hue),
    builtin("spin", 3, builtin_spin),
    builtin("shift", 3, builtin_shift),
    builtin("mid", 2, builtin_mid),
    builtin("regular", 4, builtin_regular),
  ]
}

fn builtin_mix(args: List(Value)) -> Result(Value, EvalError) {
  case args {
    [a, b, VInt(t)] -> {
      use a <- result.try(read_ink(a, "mix"))
      use b <- result.try(read_ink(b, "mix"))
      let t = int.clamp(t, 0, 100)
      Ok(ink_value(
        a.0 + { b.0 - a.0 } * t / 100,
        a.1 + { b.1 - a.1 } * t / 100,
        a.2 + { b.2 - a.2 } * t / 100,
      ))
    }
    _ -> expects("mix", "two Inks and an int")
  }
}

fn builtin_hue(args: List(Value)) -> Result(Value, EvalError) {
  case args {
    [ink, VInt(degrees)] -> {
      use rgb <- result.try(read_ink(ink, "hue"))
      let #(r, g, b) = geometry.hue_shift(rgb.0, rgb.1, rgb.2, degrees)
      Ok(ink_value(r, g, b))
    }
    _ -> expects("hue", "an Ink and an int")
  }
}

fn builtin_spin(args: List(Value)) -> Result(Value, EvalError) {
  case args {
    [point, around, VInt(degrees)] -> {
      use p <- result.try(read_point(point, "spin"))
      use o <- result.try(read_point(around, "spin"))
      let #(x, y) = geometry.spin_xy(p.0, p.1, o.0, o.1, degrees)
      Ok(point_value(x, y))
    }
    _ -> expects("spin", "two Points and an int")
  }
}

fn builtin_shift(args: List(Value)) -> Result(Value, EvalError) {
  case args {
    [point, VInt(dx), VInt(dy)] -> {
      use p <- result.try(read_point(point, "shift"))
      Ok(point_value(p.0 + dx, p.1 + dy))
    }
    _ -> expects("shift", "a Point and two ints")
  }
}

fn builtin_mid(args: List(Value)) -> Result(Value, EvalError) {
  case args {
    [a, b] -> {
      use a <- result.try(read_point(a, "mid"))
      use b <- result.try(read_point(b, "mid"))
      Ok(point_value({ a.0 + b.0 } / 2, { a.1 + b.1 } / 2))
    }
    _ -> expects("mid", "two Points")
  }
}

fn builtin_regular(args: List(Value)) -> Result(Value, EvalError) {
  case args {
    [center, VInt(radius), VInt(sides), VInt(turn)] -> {
      use c <- result.try(read_point(center, "regular"))
      case sides < 3 {
        True -> expects("regular", "at least 3 sides")
        False ->
          case sides > 360 {
            True -> expects("regular", "at most 360 sides")
            False -> {
              limits.charge(sides)
              let points =
                geometry.regular_points(c.0, c.1, radius, sides, turn)
              Ok(VList(list.map(points, fn(xy) { point_value(xy.0, xy.1) })))
            }
          }
      }
    }
    _ -> expects("regular", "a Point, a radius, a side count, and a turn")
  }
}

fn read_ink(v: Value, name: String) -> Result(#(Int, Int, Int), EvalError) {
  case v {
    VData("Ink", [VInt(r), VInt(g), VInt(b)]) -> Ok(#(r, g, b))
    _ -> expects(name, "an Ink")
  }
}

fn read_point(v: Value, name: String) -> Result(#(Int, Int), EvalError) {
  case v {
    VData("Point", [VInt(x), VInt(y)]) -> Ok(#(x, y))
    _ -> expects(name, "a Point")
  }
}

fn ink_value(r: Int, g: Int, b: Int) -> Value {
  VData("Ink", [VInt(r), VInt(g), VInt(b)])
}

fn point_value(x: Int, y: Int) -> Value {
  VData("Point", [VInt(x), VInt(y)])
}

// ── The rest of the built-ins ─────────────────────────────────────────────────

fn int_op(name: String, op: fn(Int, Int) -> Int) -> #(String, Value) {
  builtin(name, 2, fn(args) {
    case args {
      [VInt(x), VInt(y)] -> Ok(VInt(op(x, y)))
      _ -> expects(name, "two ints")
    }
  })
}

fn int_cmp(name: String, op: fn(Int, Int) -> Bool) -> #(String, Value) {
  builtin(name, 2, fn(args) {
    case args {
      [VInt(x), VInt(y)] -> Ok(VBool(op(x, y)))
      _ -> expects(name, "two ints")
    }
  })
}

fn bool_op(name: String, op: fn(Bool, Bool) -> Bool) -> #(String, Value) {
  builtin(name, 2, fn(args) {
    case args {
      [VBool(x), VBool(y)] -> Ok(VBool(op(x, y)))
      _ -> expects(name, "two Bools")
    }
  })
}

// A random integer in [min, max). If max <= min the range is empty, so we
// just return min rather than crash.
fn builtin_random(args: List(Value)) -> Result(Value, EvalError) {
  case args {
    [VInt(min), VInt(max)] ->
      case max <= min {
        True -> Ok(VInt(min))
        False ->
          Ok(VInt(
            min + float.truncate(float.random() *. int.to_float(max - min)),
          ))
      }
    _ -> expects("random", "two ints")
  }
}

// Absolute value of an integer.
fn builtin_abs(args: List(Value)) -> Result(Value, EvalError) {
  case args {
    [VInt(n)] -> Ok(VInt(int.absolute_value(n)))
    _ -> expects("abs", "one int")
  }
}

// Universal equality: any two values of the same shape. Integers compare
// exactly (no round-off to absorb), so equality is always reliable.
fn builtin_eq(args: List(Value)) -> Result(Value, EvalError) {
  case args {
    [a, b] -> result.map(value_equal(a, b), VBool)
    _ -> expects("==", "two values")
  }
}

// The opposite of ==, for any two values.
fn builtin_not_eq(args: List(Value)) -> Result(Value, EvalError) {
  case args {
    [a, b] -> result.map(value_equal(a, b), fn(equal) { VBool(!equal) })
    _ -> expects("!=", "two values")
  }
}

// Comparison walks both structures, so each pair of nodes visited costs a step.
// Shared substructure makes a value's walk far larger than any list's length:
// nesting a pair of references k times deep yields 2^k leaves from k cheap builds,
// so without this charge one == could hang the page.
fn value_equal(a: Value, b: Value) -> Result(Bool, EvalError) {
  limits.charge(1)
  case a, b {
    VInt(x), VInt(y) -> Ok(x == y)
    VBool(x), VBool(y) -> Ok(x == y)
    VList(xs), VList(ys) -> value_equal_lists(xs, ys)
    VData(t1, xs), VData(t2, ys) ->
      case t1 == t2 {
        True -> value_equal_lists(xs, ys)
        False -> Ok(False)
      }
    _, _ -> Ok(False)
  }
}

fn value_equal_lists(
  xs: List(Value),
  ys: List(Value),
) -> Result(Bool, EvalError) {
  case xs, ys {
    [], [] -> Ok(True)
    [x, ..rx], [y, ..ry] ->
      case value_equal(x, y) {
        Ok(True) -> value_equal_lists(rx, ry)
        other -> other
      }
    _, _ -> Ok(False)
  }
}
