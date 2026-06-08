# Entrypoint: parse JSON from text that may be wrapped in a markdown code fence.
# Input is read raw (-Rs); output is compact JSON.
include "structs";
from_codeblock
