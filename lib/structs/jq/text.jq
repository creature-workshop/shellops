# text.jq -- the defs that turn text into values and values into text:
# DEFS-ONLY, included by the entrypoints beside the module and by any filter that
# runs them.

# A run of values, each preceded by RS (U+001E), as an array: a value that
# parses whole as JSON joins as that value, any other joins as a string. The
# text before the first RS is the empty lead-in and is dropped, so an empty
# run is []. The one trailing newline the shell's printf adds goes first.
def collect:
  rtrimstr("\n")
  | split("\u001e")
  | .[1:]
  | map(. as $raw | try fromjson catch $raw);

# Emits $v unchanged -- with `-n --arg v`, encodes a bash string as a JSON
# string value.
def encode_string($v): $v;

# Parses JSON from text that may be wrapped in a markdown code fence: trims
# whitespace, tries fromjson, then strips one fence (``` or ```lang ...) and
# parses the inner body. Input is read raw (-Rs); output is JSON.
def from_codeblock:
  def trim: gsub("^\\s+"; "") | gsub("\\s+$"; "");
  def strip_fence:
    trim
    | if test("^```") then
        sub("^```[A-Za-z0-9]*[[:space:]]*\n"; "")
        | sub("\n[[:space:]]*```[[:space:]]*$"; "")
      else . end
    | trim;
  . as $raw
  | try ($raw | trim | fromjson) catch ($raw | strip_fence | fromjson);

# Emits true; under `jq -e` this yields exit 0 only for valid parseable input.
def is_valid: true;

# Coerces a value to a single scalar string: arrays -> first element,
# strings -> as-is, null/missing -> "", anything else -> stringified.
def scalar:
  if type == "array" then .[0] // ""
  elif type == "string" then .
  elif . == null then ""
  else tostring
  end;

# Splits raw input on $d into a non-empty string array.
def split_lines($d): [rtrimstr("\n") | split($d) | .[] | select(length > 0)];

# Decodes a value to raw text. $opts.compact (default false): when true,
# structured values (objects, arrays) render as compact single-line JSON;
# strings are always verbatim and scalars (number/boolean/null) are identical
# in both modes, so the default reproduces `jq -r '.'`.
def unwrap($opts):
  if ($opts.compact // false) and type != "string" then tojson else . end;
