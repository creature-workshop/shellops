# Appends $SP_N values (SP_VAL_i) to the array at $SP_PATH and prints the
# whole document.
{ J_BUF = J_BUF $0 "\n" }
END {
  root = json_doc()

  arr = json_doc_path(root)
  if (arr < 0 || J_TYPE[arr] != "array") {
    json_must(json_fail("no array at " ENVIRON["SP_PATH"]))
  }

  for (i = 0; i < ENVIRON["SP_N"] + 0; i++) {
    J_N[arr]++
    J_CHILD[arr, J_N[arr]] = json_env_value(i)
  }

  print json_serialize(root)
}
