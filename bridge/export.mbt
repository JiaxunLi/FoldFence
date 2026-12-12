///|
/// A text boundary keeps all timestamp parsing inside MoonBit.
#export_name("run_json")
pub fn invoke(input : String) -> String {
  @foldfence.run_json(input)
}
