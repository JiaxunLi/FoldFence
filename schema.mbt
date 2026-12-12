///|
/// The JS viewer and the library must read exactly the same timestamps.
/// Accept ordinary signed decimal strings only, with no digit separators.
/// The derived decoder still checks Int64 range and missing fields.
fn check_fields(
  value : Json,
  path : String,
  fields : Array[String],
  ticks : Array[String],
) -> Unit raise {
  guard value is Object(obj) else { fail("\{path} must be an object") }
  for key, entry in obj {
    guard fields.contains(key) else { fail("unknown field \{path}.\{key}") }
    if ticks.contains(key) {
      guard entry is String(s) else {
        fail("\{path}.\{key} must be a decimal string")
      }
      let mut i = 0
      for ch in s {
        guard (ch >= '0' && ch <= '9') || (i == 0 && ch == '-') else {
          fail("\{path}.\{key} has invalid decimal syntax")
        }
        i += 1
      }
      guard i > 0 && s != "-" else { fail("missing digits at \{path}.\{key}") }
    }
  }
}

///|
fn check_schema(raw : Json) -> Unit raise {
  check_fields(raw, "plan", ["samples", "policy", "windows", "balance"], [])
  guard raw is Object(obj) else { fail("expected a plan object") }
  if obj.get("samples") is Some(Array(rows)) {
    for i, row in rows {
      check_fields(
        row,
        "samples[\{i}]",
        ["id", "group", "start", "at", "ready"],
        ["start", "at", "ready"],
      )
    }
  }
  if obj.get("policy") is Some(p) {
    check_fields(p, "policy", ["gap", "lookback", "isolate", "purge"], [
      "gap", "lookback",
    ])
  }
  if obj.get("balance") is Some(b) {
    check_fields(b, "balance", ["first", "until", "parts"], ["first", "until"])
  }
  if obj.get("windows") is Some(Array(ws)) {
    for i, w in ws {
      check_fields(w, "windows[\{i}]", ["cut", "until"], ["cut", "until"])
    }
  }
}
