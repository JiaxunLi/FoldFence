///|
/// Build contiguous test folds over [first, until). Rows before
/// first remain available as history. Equal prediction times never split.
#derive(@json.FromJson, @json.ToJson, Eq)
pub(all) struct Balance {
  first : Int64
  until : Int64
  parts : Int32
}

///|
#derive(@json.FromJson)
priv struct AutoPlan {
  samples : Array[Sample]
  policy : Policy
  balance : Balance
}

///|
/// Count greedy bins at a proposed maximum load. Taking the longest
/// valid prefix can never require more bins than cutting earlier.
fn bins_needed(loads : Array[Int32], cap : Int32) -> Int32 {
  let mut count = 1
  let mut size = 0
  for load in loads {
    if load > cap - size {
      count += 1
      size = 0
    }
    size += load
  }
  count
}

///|
/// Minimize the largest test set size across exactly K nonempty folds.
/// The objective uses decision times only. It never reads target values.
pub fn balanced_windows(
  samples : Array[Sample],
  b : Balance,
) -> Array[Window] raise {
  guard b.first < b.until && b.parts > 0 else {
    fail("balance needs first < until and positive parts")
  }
  let counts : Map[Int64, Int32] = Map([])
  let times = []
  let mut lower = 1
  let mut upper = 0
  for row in samples {
    if row.at >= b.first && row.at < b.until {
      let load = match counts.get(row.at) {
        Some(n) => n + 1
        None => {
          times.push(row.at)
          1
        }
      }
      counts[row.at] = load
      if load > lower {
        lower = load
      }
      upper += 1
    }
  }
  guard times.length() >= b.parts else {
    fail("not enough distinct decision times for requested parts")
  }
  times.sort()
  let loads = times.map(t => counts[t])
  while lower < upper {
    let mid = lower + (upper - lower) / 2
    if bins_needed(loads, mid) <= b.parts {
      upper = mid
    } else {
      lower = mid + 1
    }
  }
  // Fill from the right, reserving one timestamp for each earlier fold.
  let reversed = []
  let mut right = b.until
  let mut cursor = times.length()
  for left = b.parts - 1; left > 0; left = left - 1 {
    let mut size = 0
    while cursor > left && loads[cursor - 1] <= lower - size {
      cursor -= 1
      size += loads[cursor]
    }
    reversed.push(Window::{ cut: times[cursor], until: right, })
    right = times[cursor]
  }
  reversed.push(Window::{ cut: b.first, until: right, })
  reversed.rev()
}

///|
/// Wire callers must choose exactly one mode. Validate object keys so
/// a misspelled optional-looking field never silently changes a split.
fn decode_plan(raw : Json) -> Plan raise {
  check_schema(raw)
  guard raw is Object(obj) else { fail("expected a plan object") }
  guard obj.contains("windows") != obj.contains("balance") else {
    fail("specify exactly one of windows or balance")
  }
  if obj.contains("balance") {
    let p : AutoPlan = @json.from_json(raw)
    {
      samples: p.samples,
      policy: p.policy,
      windows: balanced_windows(p.samples, p.balance),
    }
  } else {
    @json.from_json(raw)
  }
}
