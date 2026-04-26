use std::collections::HashMap;
use std::sync::LazyLock;

pub const CATALOG_TEXT: &str = include_str!("../error_catalog.en.txt");
pub const RENDERER_SH: &str = include_str!("../opx_error.lib.sh");

static CATALOG: LazyLock<HashMap<&'static str, &'static str>> = LazyLock::new(|| {
  let mut map = HashMap::new();
  for line in CATALOG_TEXT.lines() {
    let line = line.trim();
    if line.is_empty() || line.starts_with('#') {
      continue;
    }
    if let Some((key, value)) = line.split_once(" = ") {
      map.insert(key, value);
    }
  }
  map
});

pub fn get(key: &str) -> Option<&'static str> {
  CATALOG.get(key).copied()
}

pub fn format(template: &str, params: &[(&str, &str)]) -> String {
  let mut result = template.to_string();
  for (name, value) in params {
    result = result.replace(&format!("{{{name}}}"), value);
  }
  result
}
