# Lightweight JSON Schema validator (subset).
# Supported: type, required, properties, items, minimum, maximum, enum,
#            minLength, maxLength, minItems, maxItems,
#            additionalProperties (false only).
# Unknown keywords are silently ignored — forward-compatible with richer schemas.
#
# On validation failure, prints the first error to stderr via halt_error(1).
# Expects $data and $schema as --argjson inputs.

def check_value(schema; path):
  if (schema | has("type")) and (type != schema.type) then
    "\(path): expected \(schema.type), got \(type)" | halt_error(1)
  else . end |

  if schema | has("enum") then
    . as $val |
    if (schema.enum | index($val)) == null then
      "\(path): value \($val) is not in enum \(schema.enum)" | halt_error(1)
    else . end
  else . end
;

def check_number(schema; path):
  if (type == "number") and (schema | has("minimum")) then
    if . < schema.minimum then
      "\(path): value \(.) is below minimum \(schema.minimum)" | halt_error(1)
    else . end
  else . end |

  if (type == "number") and (schema | has("maximum")) then
    if . > schema.maximum then
      "\(path): value \(.) exceeds maximum \(schema.maximum)" | halt_error(1)
    else . end
  else . end
;

def check_string(schema; path):
  if (type == "string") and (schema | has("minLength")) then
    if (length < schema.minLength) then
      "\(path): string length \(length) is below minLength \(schema.minLength)" | halt_error(1)
    else . end
  else . end |

  if (type == "string") and (schema | has("maxLength")) then
    if (length > schema.maxLength) then
      "\(path): string length \(length) exceeds maxLength \(schema.maxLength)" | halt_error(1)
    else . end
  else . end
;

# forward declaration via mutual recursion — check_object/check_array call validate
def validate(schema; path):

  def check_object(schema; path):
    if (type == "object") and (schema | has("required")) then
      ((schema.required) - keys) as $missing |
      if ($missing | length) > 0 then
        "\(path): missing required field '\($missing[0])'" | halt_error(1)
      else . end
    else . end |

    if (type == "object") and (schema | has("properties")) then
      . as $obj |
      reduce (schema.properties | keys[]) as $key (
        .;
        if ($obj | has($key)) then
          ($obj[$key] | validate(schema.properties[$key]; "\(path).\($key)")) as $_ | .
        else . end
      )
    else . end |

    if (type == "object") and (schema.additionalProperties == false) and (schema | has("properties")) then
      (keys - (schema.properties | keys)) as $extra |
      if ($extra | length) > 0 then
        "\(path): unexpected property '\($extra[0])'" | halt_error(1)
      else . end
    else . end
  ;

  def check_array(schema; path):
    if (type == "array") and (schema | has("minItems")) then
      if (length < schema.minItems) then
        "\(path): array has \(length) items, minimum is \(schema.minItems)" | halt_error(1)
      else . end
    else . end |

    if (type == "array") and (schema | has("maxItems")) then
      if (length > schema.maxItems) then
        "\(path): array has \(length) items, maximum is \(schema.maxItems)" | halt_error(1)
      else . end
    else . end |

    if (type == "array") and (schema | has("items")) then
      . as $arr |
      reduce range($arr | length) as $i (
        .;
        ($arr[$i] | validate(schema.items; "\(path)[\($i)]")) as $_ | .
      )
    else . end
  ;

  check_value(schema; path) |
  check_number(schema; path) |
  check_string(schema; path) |
  check_object(schema; path) |
  check_array(schema; path)
;

$data | validate($schema; "$")
