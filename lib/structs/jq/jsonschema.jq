# jsonschema.jq -- JSON Schema validation and assembly defs for the structs jq
# backend.
#
# This module is the single home for working WITH JSON Schema documents:
# `jsonschema_errors` validates a value against a schema, and
# `jsonschema_discriminated_union` builds a schema (a tagged-union type) from a
# set of typed branch fragments. Both are reached by external filters and the
# backend alike via `include "jsonschema"` (the `-L <dir>/jq` search path).
#
# `jsonschema_errors` walks a value against a schema and returns an array of
# human-readable error strings -- an empty array means the value is valid.
# Collecting errors rather than halting on the first is what makes the
# composition keywords (allOf/anyOf/oneOf/not) and same-document `$ref`
# expressible: a candidate subschema can be probed for validity simply by
# asking whether the errors it produces are empty.
#
# $root is the top-level schema, threaded unchanged through the recursion so a
# `$ref` pointer like "#/$defs/toolEntry" resolves against the document root.
# Only same-document refs (those starting with "#") are resolved; an external
# ref (e.g. "other.schema.json#/...") is left unresolved and treated as
# vacuously satisfied, preserving the validator's forward-compatible posture
# toward keywords it does not implement.
#
# Supported keywords: type (including "integer" and a type array), enum, const,
# minLength, maxLength, pattern, minimum, maximum, exclusiveMinimum,
# exclusiveMaximum, multipleOf, required, properties, patternProperties,
# additionalProperties (false or a subschema), minItems, maxItems, uniqueItems,
# items, allOf, anyOf, oneOf, not, and same-document $ref. Anything else is
# ignored.

def jsonschema_errors($schema; $root; path):

  # --- shared primitives --------------------------------------------------

  def ref_target($ref):
    if ($ref | type) != "string" or ($ref | startswith("#") | not) then null
    else
      ($ref | ltrimstr("#") | ltrimstr("/")) as $ptr
      | (if $ptr == "" then []
         else ($ptr | split("/") | map(gsub("~1"; "/") | gsub("~0"; "~")))
         end) as $tokens
      | $root | getpath($tokens)
    end;

  def type_matches($t):
    . as $v | ($v | type) as $actual
    | (if ($t | type) == "array" then $t else [$t] end)
    | any(.[];
        . == $actual
        or (. == "integer" and $actual == "number" and ($v == ($v | floor))));

  def err(msg): ["\(path): \(msg)"];

  # --- per-keyword validators ---------------------------------------------
  # Each returns [] when the keyword is absent or satisfied, else a
  # single-element error array.  Guards go first so the happy path is flat.

  # -- $ref ----------------------------------------------------------------

  def check_ref:
    if ($schema | has("$ref") | not) then [] else
      ref_target($schema["$ref"]) as $target
      | if $target == null then [] else jsonschema_errors($target; $root; path) end
    end;

  # -- type / enum / const -------------------------------------------------

  def check_type:
    if ($schema | has("type") | not) or type_matches($schema.type) then []
    else err("expected \($schema.type), got \(type)") end;

  def check_enum:
    if ($schema | has("enum") | not) then [] else
      . as $v
      | if any($schema.enum[]; . == $v) then []
        else err("value \($v) is not in enum \($schema.enum)") end
    end;

  def check_const:
    if ($schema | has("const") | not) or (. == $schema.const) then []
    else err("value \(.) does not equal const \($schema.const)") end;

  # -- string keywords -----------------------------------------------------

  def check_min_length:
    if ($schema | has("minLength") | not) or (length >= $schema.minLength) then []
    else err("string length \(length) is below minLength \($schema.minLength)") end;

  def check_max_length:
    if ($schema | has("maxLength") | not) or (length <= $schema.maxLength) then []
    else err("string length \(length) exceeds maxLength \($schema.maxLength)") end;

  def check_pattern:
    if ($schema | has("pattern") | not) or test($schema.pattern) then []
    else err("string \"\(.)\" does not match pattern \($schema.pattern)") end;

  def check_string:
    if type != "string" then []
    else check_min_length + check_max_length + check_pattern end;

  # -- numeric keywords ----------------------------------------------------

  def check_minimum:
    if ($schema | has("minimum") | not) or (. >= $schema.minimum) then []
    else err("value \(.) is below minimum \($schema.minimum)") end;

  def check_maximum:
    if ($schema | has("maximum") | not) or (. <= $schema.maximum) then []
    else err("value \(.) exceeds maximum \($schema.maximum)") end;

  def check_exclusive_minimum:
    if ($schema | has("exclusiveMinimum") | not) or (. > $schema.exclusiveMinimum) then []
    else err("value \(.) is not above exclusiveMinimum \($schema.exclusiveMinimum)") end;

  def check_exclusive_maximum:
    if ($schema | has("exclusiveMaximum") | not) or (. < $schema.exclusiveMaximum) then []
    else err("value \(.) is not below exclusiveMaximum \($schema.exclusiveMaximum)") end;

  def check_multiple_of:
    if ($schema | has("multipleOf") | not)
       or ((. / $schema.multipleOf) == ((. / $schema.multipleOf) | floor)) then []
    else err("value \(.) is not a multiple of \($schema.multipleOf)") end;

  def check_number:
    if type != "number" then []
    else check_minimum + check_maximum + check_exclusive_minimum
         + check_exclusive_maximum + check_multiple_of end;

  # -- object keywords -----------------------------------------------------

  def check_required:
    if ($schema | has("required") | not) then [] else
      ($schema.required - keys) as $missing
      | if ($missing | length) == 0 then []
        else err("missing required field '\($missing[0])'") end
    end;

  def check_properties:
    if ($schema | has("properties") | not) then [] else
      . as $obj
      | [ $schema.properties | keys[] as $k
          | select($obj | has($k))
          | ($obj[$k] | jsonschema_errors($schema.properties[$k]; $root; "\(path).\($k)"))[] ]
    end;

  def check_pattern_properties:
    if ($schema | has("patternProperties") | not) then [] else
      . as $obj
      | [ $schema.patternProperties | keys[] as $re
          | $obj | keys[] as $k | select($k | test($re))
          | ($obj[$k] | jsonschema_errors($schema.patternProperties[$re]; $root; "\(path).\($k)"))[] ]
    end;

  def extra_keys:
    ($schema.properties // {} | keys) as $known
    | ($schema.patternProperties // {} | keys) as $pats
    | [ keys[] as $k
        | select(($known | index($k)) == null)
        | select([$pats[] | . as $pat | select($k | test($pat))] | length == 0)
        | $k ];

  def check_additional_properties:
    if ($schema | has("additionalProperties") | not) then [] else
      . as $obj | ($obj | extra_keys) as $extra
      | if $schema.additionalProperties == false then
          if ($extra | length) == 0 then []
          else err("unexpected property '\($extra[0])'") end
        elif ($schema.additionalProperties | type) == "object" then
          [ $extra[] as $k
            | ($obj[$k] | jsonschema_errors($schema.additionalProperties; $root; "\(path).\($k)"))[] ]
        else [] end
    end;

  def check_object:
    if type != "object" then []
    else check_required + check_properties + check_pattern_properties
         + check_additional_properties end;

  # -- array keywords ------------------------------------------------------

  def check_min_items:
    if ($schema | has("minItems") | not) or (length >= $schema.minItems) then []
    else err("array has \(length) items, minimum is \($schema.minItems)") end;

  def check_max_items:
    if ($schema | has("maxItems") | not) or (length <= $schema.maxItems) then []
    else err("array has \(length) items, maximum is \($schema.maxItems)") end;

  def check_unique_items:
    if ($schema.uniqueItems != true) or ((unique | length) == length) then []
    else err("array items are not unique") end;

  def check_items:
    if ($schema | has("items") | not) then [] else
      . as $arr
      | [ range($arr | length) as $i
          | ($arr[$i] | jsonschema_errors($schema.items; $root; "\(path)[\($i)]"))[] ]
    end;

  def check_array:
    if type != "array" then []
    else check_min_items + check_max_items + check_unique_items + check_items end;

  # -- composition keywords ------------------------------------------------

  def check_allof:
    if ($schema | has("allOf") | not) then [] else
      . as $v | [ $schema.allOf[] as $s | ($v | jsonschema_errors($s; $root; path))[] ]
    end;

  def check_anyof:
    if ($schema | has("anyOf") | not) then [] else
      . as $v
      | if any($schema.anyOf[]; . as $s | ($v | jsonschema_errors($s; $root; path) | length) == 0)
        then [] else err("value does not match any of anyOf") end
    end;

  def check_oneof:
    if ($schema | has("oneOf") | not) then [] else
      . as $v
      | ([ $schema.oneOf[]
           | select(. as $s | ($v | jsonschema_errors($s; $root; path) | length) == 0)
         ] | length) as $matches
      | if $matches == 1 then []
        else err("value matches \($matches) of oneOf, expected exactly 1") end
    end;

  def check_not:
    if ($schema | has("not") | not) then [] else
      . as $v
      | if ($v | jsonschema_errors($schema.not; $root; path) | length) > 0 then []
        else err("value must not match the 'not' schema") end
    end;

  def check_composition:
    check_allof + check_anyof + check_oneof + check_not;

  # --- compose all validators ---------------------------------------------

  check_ref + check_type + check_enum + check_const
  + check_string + check_number + check_object + check_array
  + check_composition;

# jsonschema_discriminated_union($discriminator; $branches)
#
# Builds a tagged-union object schema: a value is an object that must carry the
# $discriminator property (set to one of the branch tag values) and must match
# exactly one branch. Each branch in $branches is a schema fragment that pins the
# discriminator to a single value via `.properties[$discriminator].const`; the
# fragment is responsible for its own field surface (typically
# `additionalProperties:false`), which is what makes the branches mutually
# exclusive once the const-pinned discriminator differs.
#
# The result has:
#   - a base `required: [$discriminator]` with `properties[$discriminator].enum`
#     listing every branch's tag value, so an unknown tag fails cleanly at the
#     base layer rather than as an opaque "matches 0 of oneOf";
#   - `oneOf: $branches`, the branches INLINED (not `$ref`'d) so the same-document
#     validator (`jsonschema_errors`) enforces them at any embed depth.
#
# Branches are emitted in the caller's given order; pass them pre-sorted when a
# deterministic, byte-stable document is required. This def is deliberately
# general -- it carries no vocabulary from any particular schema's domain.
def jsonschema_discriminated_union($discriminator; $branches):
  {
    "type": "object",
    "required": [$discriminator],
    "properties": {
      ($discriminator): {
        "enum": [ $branches[] | .properties[$discriminator].const ]
      }
    },
    "oneOf": $branches
  };
