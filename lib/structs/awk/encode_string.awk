# Emits $SP_V as a JSON string value. Reads no input.
END {
  print json_encode_string(ENVIRON["SP_V"])
}
