# Entrypoint: flatten a nested tree to a flat $sep-joined map (see jq/flatten.jq).
include "flatten";
flatten($child_key; $sep)
