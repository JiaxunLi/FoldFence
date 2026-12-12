///|
/// A prediction made at 'at', using observations from 'start'.
/// The target becomes usable for training at 'ready'.
#derive(@json.ToJson, @json.FromJson, Eq)
pub(all) struct Sample {
  id : String
  group : String
  start : Int64
  at : Int64
  ready : Int64
}

///|
/// Test decisions occupy [cut, until).
#derive(@json.ToJson, @json.FromJson, Eq)
pub(all) struct Window {
  cut : Int64
  until : Int64
}

///|
/// A lookback of zero allows all prior prediction times.
/// Purge accepts "none", "group", or "global".
#derive(@json.ToJson, @json.FromJson, Eq)
pub(all) struct Policy {
  gap : Int64
  lookback : Int64
  purge : String
  isolate : Bool
}

///|
/// A dropped training candidate can fail more than one check.
/// Witnesses point at actual test samples in this fold.
#derive(@json.ToJson, Eq)
pub(all) struct Exclusion {
  id : String
  reasons : Array[String]
  overlap_with : String?
  group_with : String?
}

///|
/// All output buckets preserve the caller's row order.
/// Future rows are not training candidates and are listed separately.
#derive(@json.ToJson, Eq)
pub(all) struct Fold {
  window : Window
  train : Array[String]
  test_ids : Array[String]
  future : Array[String]
  excluded : Array[Exclusion]
  usable : Bool
}

///|
/// Input for both the library and the JSON bridge.
#derive(@json.ToJson, @json.FromJson, Eq)
pub(all) struct Plan {
  samples : Array[Sample]
  windows : Array[Window]
  policy : Policy
}
