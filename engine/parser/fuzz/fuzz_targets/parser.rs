#![no_main]

use std::path::Path;

use libfuzzer_sys::fuzz_target;

fuzz_target!(|data: &[u8]| {
  let source = String::from_utf8_lossy(data);
  let _ = parser::parse(Path::new("fuzz-input.ops"), &source);
});
