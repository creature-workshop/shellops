testing__trace__latest() {
  __testing__trace__latest__dir="$1"
  __trace_latest__map="$(__testing__trace__read "$__testing__trace__latest__dir")"
  printf '%s\n' "$__trace_latest__map"
}
read_map() {
  __read_map__path="$1"
  __read_map__map="$(testing__trace__read "$__read_map__path")"
  printf '%s\n' "$__read_map__map" "$__testing__trace__CACHE" "$__other_fn__x"
}
__testing__trace__api__helper() {
  :
}
