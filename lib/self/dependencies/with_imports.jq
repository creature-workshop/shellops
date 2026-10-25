# A dependencies section with a new imports map. The input is
# {section, imports}: the section as the lock has it, and the map to set
# under imports. The git map of a lock written before the imports map
# existed is dropped, since the imports and the tools record the same
# trees.

. as $in
| .section
| .imports = $in.imports
| del(.git)
