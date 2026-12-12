///|
/// Validate all folds before producing any output. An empty training or
/// test partition is a valid diagnostic, not a usable evaluation.
fn validate(plan : Plan) -> Unit raise {
  let p = plan.policy
  guard p.gap >= 0L && p.lookback >= 0L else {
    fail("gap and lookback must be non-negative")
  }
  guard p.purge == "none" || p.purge == "group" || p.purge == "global" else {
    fail("purge must be none, group, or global")
  }
  guard !plan.windows.is_empty() else { fail("no windows") }
  for i, w in plan.windows {
    guard w.cut < w.until else { fail("empty or reversed window \{i}") }
    if i > 0 && plan.windows[i - 1].cut >= w.cut {
      fail("cutoffs must be strictly increasing at window \{i}")
    }
  }
  let seen : Map[String, Bool] = Map([])
  for i, row in plan.samples {
    guard !row.id.trim().is_empty() && !row.group.trim().is_empty() else {
      fail("blank id or group at row \{i}")
    }
    guard !seen.contains(row.id) else { fail("duplicate id: \{row.id}") }
    seen[row.id] = true
    guard row.start <= row.at && row.at < row.ready else {
      fail("expected start <= at < ready at row \{i} (\{row.id})")
    }
  }
}

///|
/// All train candidates start before every test row ends. Therefore
/// intersection reduces to one strict comparison with the earliest test
/// start. Tie-break by id so reordering rows can't change the witness.
fn earlier(best : Sample?, row : Sample) -> Sample {
  match best {
    Some(old) if old.start < row.start ||
      (old.start == row.start && old.id.lexical_compare(row.id) <= 0) => old
    _ => row
  }
}

///|
fn split_window(samples : Array[Sample], w : Window, p : Policy) -> Fold {
  let by_group : Map[String, Sample] = Map([])
  let mut first : Sample? = None
  let test_ids = []
  for row in samples {
    if row.at >= w.cut && row.at < w.until {
      test_ids.push(row.id)
      first = Some(earlier(first, row))
      by_group[row.group] = earlier(by_group.get(row.group), row)
    }
  }
  let train = []
  let future = []
  let excluded = []
  for row in samples {
    if row.at >= w.until {
      future.push(row.id)
      continue
    }
    if row.at >= w.cut {
      continue
    }
    let reasons = []
    // Subtract only when representable, even for MIN_VALUE cutoffs.
    if p.lookback > 0L &&
      w.cut >= @int64.MIN_VALUE + p.lookback &&
      row.at < w.cut - p.lookback {
      reasons.push("expired")
    }
    if row.ready > w.cut {
      reasons.push("unavailable")
    } else if w.cut < @int64.MIN_VALUE + p.gap || row.ready > w.cut - p.gap {
      reasons.push("gap")
    }
    let peer = by_group.get(row.group)
    let group_with = match peer {
      Some(other) if p.isolate => {
        reasons.push("group")
        Some(other.id)
      }
      _ => None
    }
    let reference = match p.purge {
      "group" => peer
      "global" => first
      _ => None
    }
    let overlap_with = match reference {
      Some(other) if row.ready > other.start => {
        reasons.push("overlap")
        Some(other.id)
      }
      _ => None
    }
    if reasons.is_empty() {
      train.push(row.id)
    } else {
      excluded.push(Exclusion::{
        id: row.id,
        reasons,
        overlap_with,
        group_with,
      })
    }
  }
  {
    window: w,
    train,
    test_ids,
    future,
    excluded,
    usable: !train.is_empty() && !test_ids.is_empty(),
  }
}

///|
/// Produce a walk-forward evaluation and explain every rejection.
/// Input can be out of order. No sample is silently discarded.
pub fn split(plan : Plan) -> Array[Fold] raise {
  validate(plan)
  plan.windows.map(w => split_window(plan.samples, w, plan.policy))
}

///|
/// Public wire format. Int64 fields are strings to avoid loss in JS.
pub fn run_json(input : String) -> String {
  try {
    let raw = @json.parse(input, reject_duplicate_keys=true)
    let plan = decode_plan(raw)
    let folds = split(plan)
    let response : Json = { "folds": @json.to_json(folds) }
    response.stringify()
  } catch {
    err => {
      let response : Json = { "error": err.to_string() }
      response.stringify()
    }
  }
}
