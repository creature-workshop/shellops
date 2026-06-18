# Entrypoint: flatten a nested tree to a flat $sep-joined map (see structs.jq).
include "structs";
flatten($child_key; $sep)
