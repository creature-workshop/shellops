# Sets $SP_N path/value pairs (SP_PATH_i to SP_VAL_i) on the document and
# prints the whole of it. Missing parents grow in as objects, the way jq's
# assignment makes them.
{ J_BUF = J_BUF $0 "\n" }
END {
  root = json_doc()

  for (i = 0; i < ENVIRON["SP_N"] + 0; i++) {
    value = json_env_value(i)
    path = ENVIRON["SP_PATH_" i]

    n = json_path_parse(path)
    if (n < 0) {
      json_must(json_fail("unsupported path: " path))
    }

    if (n == 0) {
      root = value
    } else if (json_set(root, n, value) < 0) {
      json_must(json_fail("cannot set " path " on a scalar"))
    }
  }

  print json_serialize(root)
}
