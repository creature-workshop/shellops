# jsonschema.jq -- JSON Schema validation and assembly defs for the structs jq
# backend.
#
# This module is the single home for working WITH JSON Schema documents:
# `jsonschema_errors` validates a value against a schema,
# `jsonschema_error_report` renders what it collected for human consumption, and
# `jsonschema_discriminated_union` builds a schema (a tagged-union type) from a
# set of typed branch fragments. All are reached by external filters and the
# backend alike via `include "jsonschema"` (the `-L <dir>/jq` search path).
#
# `jsonschema_errors` walks a value against a schema and returns an array of
# human-readable error strings -- an empty array means the value is valid.
# Collecting errors rather than halting on the first is what makes the
# composition keywords (allOf/anyOf/oneOf/not) and `$ref` expressible: a
# candidate subschema can be probed for validity simply by asking whether the
# errors it produces are empty. Every keyword reports each offending item it
# finds, so a value with several problems yields several errors in one pass.
#
# The validator targets the draft 2020-12 subset listed below. In particular,
# `$ref` is evaluated alongside its sibling keywords (2019-09+ semantics, not
# the draft-07 "siblings are ignored" rule), and boolean schemas (`true` /
# `false`) are honored wherever a schema is expected.
#
# `$ref` resolution:
#   - Same-document refs ("#/$defs/...") resolve against the document the
#     referencing schema belongs to.
#   - Cross-document refs ("path/to/other.schema.json#/...") resolve through a
#     docs map of document key -> schema document. Keys are paths relative to
#     the root schema document; a ref URI is first joined against the
#     referencing document's own key (its base), so nested documents may use
#     paths relative to themselves. A document declaring "$id" can also be
#     referenced by that identifier verbatim. Absolute URIs, URI %-escapes,
#     and network retrieval are unsupported.
#   - An unresolvable `$ref` is a validation error, never a silent pass.
#   - A `$ref` chain that revisits the same target without moving to a new
#     instance location is reported as "circular $ref" instead of recursing
#     forever; recursive schemas over nested data terminate naturally because
#     each level consumes input.
#
# Supported keywords: type (including "integer" and a type array), enum, const,
# minLength, maxLength, pattern, minimum, maximum, exclusiveMinimum,
# exclusiveMaximum, multipleOf, required, properties, patternProperties,
# additionalProperties (false or a subschema), minItems, maxItems, uniqueItems,
# items, allOf, anyOf, oneOf, not, and $ref. Anything else is ignored.

# Joins a ref URI against a base document key, collapsing "." and ".."
# segments, yielding the referenced document's key.
def jsonschema_uri_join($base; $ref):
  (($base | split("/"))[:-1] + ($ref | split("/")))
  | reduce .[] as $segment ([];
      if $segment == "" or $segment == "." then .
      elif $segment == ".." then
        if length > 0 and .[-1] != ".." then .[:-1] else . + [$segment] end
      else . + [$segment] end)
  | join("/");

# The document-URI part of a "$ref" (before "#"); "" means same-document.
def jsonschema_ref_uri($ref): ($ref | split("#")[0]) // "";

# The JSON-pointer fragment of a "$ref" (after "#"); "" means the whole document.
def jsonschema_ref_frag($ref): ($ref | split("#")[1]) // "";

# Lists the document keys referenced by cross-document `$ref`s anywhere in the
# input schema, normalized against the schema's own document key $base.
def jsonschema_external_refs($base):
  [ .. | objects | .["$ref"]? | strings
    | jsonschema_ref_uri(.)
    | select(. != "")
    | jsonschema_uri_join($base; .) ]
  | unique;

# The next batch of document keys to load: every cross-document key reachable
# from this (root) schema and from each already-loaded document, minus the keys
# already attempted ($tried). Drives the incremental loader, which refreshes
# this set as newly loaded documents contribute their own refs. $docs is the
# loader's entry array ({key, value} pairs); each value is scanned for refs
# relative to its own key.
def jsonschema_pending_refs($docs; $tried):
  ( jsonschema_external_refs("")
    + [ $docs[] as $e | ($e.value | jsonschema_external_refs($e.key))[] ] )
  | unique
  | map(select(. as $k | ($tried | index($k)) == null));

# Core validator. $ctx bundles the recursion state:
#   root: the document the current (sub)schema belongs to
#   docs: cross-document map (see header)
#   base: the current document's key in docs ("" for the root document)
#   seen: ref targets already expanded at this instance location (cycle guard)
def jsonschema_ctx_errors($schema; $ctx; path):

  # --- shared primitives --------------------------------------------------

  # Walks the JSON-pointer fragment $frag (RFC 6901, with ~1/~0 unescaping) from
  # the current value, yielding the targeted node or null when a step is absent.
  def pointer($frag):
    ( if $frag == "" then []
      else ($frag | ltrimstr("/") | split("/") | map(gsub("~1"; "/") | gsub("~0"; "~")))
      end ) as $tokens
    | reduce $tokens[] as $token (.;
        if type == "object" then .[$token]
        elif type == "array" and ($token | test("^[0-9]+$")) then .[$token | tonumber]
        else null end);

  # A schema is either an object or a boolean (`true`/`false`).
  def is_schema: type == "object" or type == "boolean";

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

  # Looks up the document a ref URI points at, by joined key first and then by
  # a declared "$id" match; null when no loaded document answers to the URI.
  def ref_document($uri):
    jsonschema_uri_join($ctx.base; $uri) as $key
    | if ($ctx.docs | has($key)) then {doc: $ctx.docs[$key], base: $key}
      else
        first(
          (($ctx.docs | to_entries[])
           | select((.value | type) == "object" and .value["$id"] == $uri)
           | {doc: .value, base: .key}),
          null)
      end;

  # Resolves "$ref" to {ref, frag, document}, where document is {doc, base} (the
  # document the ref points into and its key) or null when no loaded document
  # answers the ref's URI. A same-document ref points back at the current doc.
  def ref_resolution($ref):
    jsonschema_ref_uri($ref) as $uri
    | { ref: $ref,
        frag: jsonschema_ref_frag($ref),
        document: (if $uri == "" then {doc: $ctx.root, base: $ctx.base}
                   else ref_document($uri) end) };

  # The errors from following one resolved ref: an unresolvable document, a
  # fragment that targets a non-schema, a cycle (the same target revisited at
  # this instance location), or -- the happy path -- the target's own errors.
  def follow_ref($r):
    if $r.document == null then err("unresolvable $ref '\($r.ref)'")
    else
      ($r.document.doc | pointer($r.frag)) as $target
      | "\($r.document.base)#\($r.frag)" as $visit
      | if ($target | is_schema | not) then
          err("$ref '\($r.ref)' does not resolve to a schema")
        elif ($ctx.seen | index($visit)) then
          err("circular $ref '\($r.ref)'")
        else
          jsonschema_ctx_errors($target;
            $ctx + {root: $r.document.doc, base: $r.document.base,
                    seen: ($ctx.seen + [$visit])};
            path)
        end
    end;

  def check_ref:
    if ($schema | has("$ref") | not) then []
    elif ($schema["$ref"] | type) != "string" then err("$ref must be a string")
    else follow_ref(ref_resolution($schema["$ref"])) end;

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
  # Descents into a property reset the cycle guard: the instance location
  # moved, so a recursive schema consuming nested data is progress, not a
  # cycle.

  def check_required:
    if ($schema | has("required") | not) then [] else
      ($schema.required - keys) as $missing
      | [ $missing[] | err("missing required field '\(.)'")[] ]
    end;

  def check_properties:
    if ($schema | has("properties") | not) then [] else
      . as $obj
      | [ $schema.properties | keys[] as $k
          | select($obj | has($k))
          | ($obj[$k] | jsonschema_ctx_errors($schema.properties[$k]; $ctx + {seen: []}; "\(path).\($k)"))[] ]
    end;

  def check_pattern_properties:
    if ($schema | has("patternProperties") | not) then [] else
      . as $obj
      | [ $schema.patternProperties | keys[] as $re
          | $obj | keys[] as $k | select($k | test($re))
          | ($obj[$k] | jsonschema_ctx_errors($schema.patternProperties[$re]; $ctx + {seen: []}; "\(path).\($k)"))[] ]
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
          [ $extra[] | err("unexpected property '\(.)'")[] ]
        elif ($schema.additionalProperties | type) == "object" then
          [ $extra[] as $k
            | ($obj[$k] | jsonschema_ctx_errors($schema.additionalProperties; $ctx + {seen: []}; "\(path).\($k)"))[] ]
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
          | ($arr[$i] | jsonschema_ctx_errors($schema.items; $ctx + {seen: []}; "\(path)[\($i)]"))[] ]
    end;

  def check_array:
    if type != "array" then []
    else check_min_items + check_max_items + check_unique_items + check_items end;

  # -- composition keywords ------------------------------------------------
  # Composition stays at the same instance location, so the cycle guard is
  # threaded through unchanged.

  def check_allof:
    if ($schema | has("allOf") | not) then [] else
      . as $v | [ $schema.allOf[] as $s | ($v | jsonschema_ctx_errors($s; $ctx; path))[] ]
    end;

  def check_anyof:
    if ($schema | has("anyOf") | not) then [] else
      . as $v
      | if any($schema.anyOf[]; . as $s | ($v | jsonschema_ctx_errors($s; $ctx; path) | length) == 0)
        then [] else err("value does not match any of anyOf") end
    end;

  def check_oneof:
    if ($schema | has("oneOf") | not) then [] else
      . as $v
      | ([ $schema.oneOf[]
           | select(. as $s | ($v | jsonschema_ctx_errors($s; $ctx; path) | length) == 0)
         ] | length) as $matches
      | if $matches == 1 then []
        else err("value matches \($matches) of oneOf, expected exactly 1") end
    end;

  def check_not:
    if ($schema | has("not") | not) then [] else
      . as $v
      | if ($v | jsonschema_ctx_errors($schema.not; $ctx; path) | length) > 0 then []
        else err("value must not match the 'not' schema") end
    end;

  def check_composition:
    check_allof + check_anyof + check_oneof + check_not;

  # --- compose all validators ---------------------------------------------

  if $schema == true then []
  elif $schema == false then err("value disallowed by 'false' schema")
  else
    check_ref + check_type + check_enum + check_const
    + check_string + check_number + check_object + check_array
    + check_composition
  end;

# Validates against $schema with $root as the root document and $docs as the
# cross-document map (see header).
def jsonschema_errors($schema; $root; path; $docs):
  jsonschema_ctx_errors($schema; {root: $root, docs: $docs, base: "", seen: []}; path);

# Single-document validation: cross-document refs are unresolvable errors.
def jsonschema_errors($schema; $root; path):
  jsonschema_errors($schema; $root; path; {});

# Duplicate-free array keeping first-seen order. jq's `unique` sorts, which
# would scatter the error list's instance-path grouping.
def jsonschema_ordered_unique:
  reduce .[] as $item ([]; if index($item) then . else . + [$item] end);

# Renders a collected error array as the report a caller writes to stderr: one
# error per line, in traversal order, which already walks the value depth-first
# and so groups errors by instance path. Exact duplicates are dropped because
# `allOf` branches failing the same way at the same location repeat a line
# verbatim.
def jsonschema_error_report:
  jsonschema_ordered_unique | join("\n") + "\n";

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
