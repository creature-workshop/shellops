# Prints what jq -r prints for the value at $SP_PATH: strings decoded,
# everything else compact JSON, "null" when the path walks off the document.
{ J_BUF = J_BUF $0 "\n" }
END {
  print json_print_raw(json_doc_path(json_doc()))
}
