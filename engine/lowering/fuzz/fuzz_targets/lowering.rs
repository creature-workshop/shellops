#![no_main]

use std::path::Path;

use libfuzzer_sys::fuzz_target;

// Lowering a successfully-parsed file must never panic, whatever the input.
fuzz_target!(|data: &[u8]| {
  let source = String::from_utf8_lossy(data);
  if let Ok(file) = parser::parse(Path::new("fuzz-input.ops"), &source) {
    let _ = lowering::lower("fuzz-input.ops", &source, &file);
  }
});
