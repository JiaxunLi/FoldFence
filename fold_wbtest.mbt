///|
fn item(
  id : String,
  group : String,
  start : Int64,
  at : Int64,
  ready : Int64,
) -> Sample {
  { id, group, start, at, ready, }
}

///|
fn fixture() -> Plan {
  {
    samples: [
      item("in", "x", 8L, 10L, 13L),
      item("left", "x", 0L, 1L, 8L),
      item("touch", "y", 5L, 7L, 10L),
      item("late", "x", 1L, 2L, 12L),
      item("out", "x", 0L, 14L, 18L),
    ],
    windows: [{ cut: 10L, until: 14L, }],
    policy: { purge: "group", gap: 0L, lookback: 0L, isolate: false, },
  }
}

///|
test "endpoints, maturity at cut and input order" {
  let f = split(fixture())[0]
  assert_true(f.train == ["left", "touch"])
  assert_true(f.test_ids == ["in"])
  assert_true(f.future == ["out"])
  assert_true(f.excluded[0].reasons == ["unavailable", "overlap"])
  assert_true(f.excluded[0].overlap_with == Some("in"))
  assert_true(f.usable)
}

///|
test "gap and lookback include equality, distinct from unavailable" {
  let p = fixture()
  let f = split({ ..p, policy: { ..p.policy, gap: 2L, lookback: 9L, }, })[0]
  assert_true(f.train == ["left"])
  assert_true(f.excluded[0].reasons == ["gap"])
  assert_true(f.excluded[1].reasons == ["unavailable", "overlap"])
}

///|
test "global overlap sees different groups" {
  let p = fixture()
  let f = split({ ..p, policy: { ..p.policy, purge: "global", }, })[0]
  assert_true(f.train == ["left"])
  assert_true(f.excluded[0].overlap_with == Some("in"))
}

///|
test "same group isolation independent of interval checks" {
  let p = fixture()
  let f = split({ ..p, policy: { ..p.policy, purge: "none", isolate: true, }, })[0]
  assert_true(f.train == ["touch"])
  assert_true(f.excluded[0].group_with == Some("in"))
  assert_true(f.excluded[1].reasons == ["unavailable", "group"])
}

///|
test "the earliest test feature start may come from a later decision" {
  let p = fixture()
  let rows = p.samples.copy()
  rows.push(item("b", "x", 6L, 11L, 12L))
  rows.push(item("a", "x", 6L, 12L, 13L))
  let f = split({ ..p, samples: rows, })[0]
  assert_true(f.excluded[0].overlap_with == Some("a"))
  let g = split({ ..p, samples: rows.rev(), })[0]
  assert_true(g.excluded[1].overlap_with == Some("a"))
}

///|
test "no test or train marks fold unusable" {
  let p = fixture()
  let fs = split({
    ..p,
    windows: [{ cut: 0L, until: 3L, }, { cut: 40L, until: 50L, }],
  })
  assert_false(fs[0].usable || fs[1].usable)
  assert_true(fs[1].train.length() == p.samples.length())
}

///|
test "underflow in backward margins is handled mathematically" {
  let a = @int64.MIN_VALUE
  let f = split({
      samples: [
        item("old", "y", a, a, a + 1L),
        item("new", "x", a + 2L, a + 2L, a + 3L),
      ],
      windows: [{ cut: a + 2L, until: a + 3L, }],
      policy: { gap: 9L, lookback: 9L, isolate: false, purge: "global", },
    })[0]
  assert_true(f.excluded[0].reasons == ["gap"])
}

///|
test "minimax keeps ties intact and cuts the requested range" {
  let rows = [1L, 2L, 2L, 2L, 4L, 5L, 9L].mapi((i, x) => {
    item(i.to_string(), "x", x, x, x + 1L)
  })
  let b = balanced_windows(rows, { first: 0L, until: 9L, parts: 3, })
  assert_true(
    b ==
    [{ cut: 0L, until: 2L, }, { cut: 2L, until: 4L, }, { cut: 4L, until: 9L, }],
  )
}

///|
test "json failures are reported, never a partial plan" {
  let p = fixture()
  let bad = {
    ..p,
    windows: [{ cut: 10L, until: 12L, }, { cut: 13L, until: 13L, }],
  }
  assert_true(
    run_json(@json.to_json(bad).stringify()).contains("reversed window"),
  )
  assert_true(run_json("{").contains("error"))
  assert_true(run_json("{}").contains("error"))
}

///|
test "witness ties use lexical order even across lengths" {
  let p = fixture()
  let rows = [
    item("old", "x", 1L, 2L, 9L),
    item("s3", "x", 7L, 11L, 13L),
    item("s13", "x", 7L, 12L, 14L),
  ]
  let f = split({ ..p, samples: rows, })[0]
  assert_true(f.excluded[0].overlap_with == Some("s13"))
}

///|
test "duplicate samples are rejected" {
  let p = fixture()
  p.samples.push(p.samples[0])
  assert_true(run_json(@json.to_json(p).stringify()).contains("duplicate id"))
}
