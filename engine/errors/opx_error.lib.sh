#!/bin/sh
# opx_error.lib.sh — shellops error renderer (POSIX sh / dash compatible)
#
# Single rendering implementation shared by:
#   - opc (embedded via include_str!, invoked on compile errors)
#   - opdiag.sh (thin wrapper for piping)
#   - compiled POSIX scripts (inlined in the runtime shim)
#
# Public API:  opx_render_error --code E003 --severity error --message "..." [flags...]
# Catalog:     $__OPS_ERROR_CATALOG (file path) or $__OPS_ERROR_CATALOG_INLINE (content)
# Output:      formatted diagnostic on stderr

# ---- catalog lookup ----

__opx_error__cat_get() {
  if [ -n "$__OPS_ERROR_CATALOG_INLINE" ]; then
    printf '%s\n' "$__OPS_ERROR_CATALOG_INLINE" | sed -n "s/^$1 = //p"
  elif [ -n "$__OPS_ERROR_CATALOG" ]; then
    sed -n "s/^$1 = //p" "$__OPS_ERROR_CATALOG"
  else
    printf ''
  fi
}

# ---- color detection ----

__opx_error__color_mode() {
  [ -n "${NO_COLOR+x}" ] && echo none && return
  [ "${OPS_COLOR:-}" = never ] && echo none && return
  [ "${OPS_DIAGNOSTIC_FORMAT:-}" = plain ] && echo none && return
  [ -n "${FORCE_COLOR+x}" ] && echo truecolor && return
  [ "${OPS_COLOR:-}" = always ] && echo truecolor && return
  [ "${TERM:-}" = dumb ] && echo none && return
  [ -n "${CI+x}" ] && echo none && return
  [ "${OPS_RENDERER_STDERR_IS_TERMINAL:-}" = 0 ] && echo none && return
  if [ "${OPS_RENDERER_STDERR_IS_TERMINAL:-}" = 1 ]; then
    case "${COLORTERM:-}" in
      truecolor|24bit) echo truecolor ;;
      *) echo basic ;;
    esac
    return
  fi
  [ -t 2 ] || { echo none; return; }
  case "${COLORTERM:-}" in
    truecolor|24bit) echo truecolor ;;
    *) echo basic ;;
  esac
}

# ---- ANSI styling ----

__opx_error__style() {
  # $1 = style name (e.g. "severity_error", "annotation")
  # $2 = text to style
  case "$__OPS_TIER" in
    none) printf '%s' "$2" ;;
    *)
      _code=$(__opx_error__cat_get "style.${__OPS_TIER}.$1")
      if [ -n "$_code" ]; then
        printf '\033[%sm%s\033[0m' "$_code" "$2"
      else
        printf '%s' "$2"
      fi
      ;;
  esac
}

# ---- template expansion ----

__opx_error__expand() {
  _tpl="$1"
  shift
  for _pair in "$@"; do
    _name="${_pair%%=*}"
    _val="${_pair#*=}"
    _tpl=$(printf '%s' "$_tpl" | awk -v name="{$_name}" -v val="$_val" '{gsub(name, val)}1')
  done
  printf '%s' "$_tpl"
}

# ---- span helpers ----

__opx_error__repeat_char() {
  _i=0
  while [ "$_i" -lt "$2" ]; do
    printf '%s' "$1"
    _i=$((_i + 1))
  done
}

__opx_error__substr() {
  # $1 = string, $2 = start (0-based), $3 = length
  [ "$3" -le 0 ] && return
  printf '%s' "$1" | cut -c"$(($2 + 1))"-"$(($2 + $3))"
}

__opx_error__strlen() {
  printf '%s' "$1" | wc -m | tr -d ' '
}

__opx_error__truncate_span() {
  _len=$(__opx_error__strlen "$1")
  if [ "$_len" -le 40 ]; then
    printf '%s' "$1"
  else
    _keep=$(printf '%s' "$1" | cut -c1-37)
    printf '%s...' "$_keep"
  fi
}

# ---- rendering helpers ----
# All helpers read from _d_* variables set by opx_render_error.

__opx_error__parse_flags() {
  _d_code="" _d_severity="error" _d_message=""
  _d_file="" _d_line="" _d_col="" _d_end_col=""
  _d_source="" _d_ctx_before="" _d_ctx_after=""

  while [ $# -gt 0 ]; do
    case "$1" in
      --code)       _d_code="$2";       shift 2 ;;
      --severity)   _d_severity="$2";   shift 2 ;;
      --message)    _d_message="$2";    shift 2 ;;
      --file)       _d_file="$2";       shift 2 ;;
      --line)       _d_line="$2";       shift 2 ;;
      --col)        _d_col="$2";        shift 2 ;;
      --end-col)    _d_end_col="$2";    shift 2 ;;
      --source)     _d_source="$2";     shift 2 ;;
      --context-before) _d_ctx_before="$2"; shift 2 ;;
      --context-after)  _d_ctx_after="$2";  shift 2 ;;
      *)            shift ;;
    esac
  done
}

__opx_error__resolve_catalog() {
  if [ -z "${__OPS_TIER+x}" ]; then
    __OPS_TIER=$(__opx_error__color_mode)
  fi
  _d_key=$(__opx_error__cat_get "catalog.${_d_code}.key")
  _d_help=$(__opx_error__cat_get "catalog.${_d_code}.help")
  [ -z "$_d_key" ] && _d_key="unknown"
}

__opx_error__render_header() {
  _sev_label=$(__opx_error__cat_get "chrome.severity_${_d_severity}")
  [ -z "$_sev_label" ] && _sev_label="$_d_severity"

  printf '%s %s (%s):\n' \
    "$(__opx_error__style "severity_${_d_severity}" "$_sev_label")" \
    "$(__opx_error__style bold "$_d_key")" \
    "$(__opx_error__style dim "$_d_code")" >&2
}

__opx_error__render_location() {
  [ -z "$_d_file" ] || [ -z "$_d_line" ] && return

  _loc_tpl=$(__opx_error__cat_get "chrome.location")
  [ -z "$_loc_tpl" ] && _loc_tpl="at {file}:{line}:{col}:"
  _loc=$(__opx_error__expand "$_loc_tpl" "file=$_d_file" "line=$_d_line" "col=${_d_col:-1}")
  printf '%s\n' "$(__opx_error__style location "$_loc")" >&2
}

__opx_error__render_snippet() {
  [ -z "$_d_source" ] || [ -z "$_d_line" ] && return

  _line_num=$_d_line
  _col=${_d_col:-1}
  _end_col=${_d_end_col:-$((_col + 1))}

  _last_display=$((_line_num + 1))
  _gutter_w=${#_last_display}
  _pad=$(__opx_error__repeat_char ' ' "$_gutter_w")
  _styled_gutter=$(__opx_error__style gutter "${_pad} |")

  printf '\n%s\n' "$_styled_gutter" >&2

  __opx_error__render_context_line "$((_line_num - 1))" "$_d_ctx_before"

  _src_len=$(__opx_error__strlen "$_d_source")
  _span_start=$((_col - 1))
  [ "$_span_start" -ge "$_src_len" ] && _span_start=$_src_len
  _span_end=$((_end_col - 1))
  [ "$_span_end" -le "$_span_start" ] && _span_end=$((_span_start + 1))
  [ "$_span_end" -gt "$_src_len" ] && _span_end=$_src_len
  _span_len=$((_span_end - _span_start))

  __opx_error__render_error_line
  __opx_error__render_dot_markers

  __opx_error__render_context_line "$((_line_num + 1))" "$_d_ctx_after"

  printf '%s\n' "$_styled_gutter" >&2
}

__opx_error__render_context_line() {
  # $1 = line number, $2 = line text (may be empty)
  [ -z "$2" ] && return
  _ctx_gutter=$(printf "%${_gutter_w}d |" "$1")
  printf '%s %s\n' "$(__opx_error__style gutter "$_ctx_gutter")" "$2" >&2
}

__opx_error__render_error_line() {
  _err_gutter=$(printf "%${_gutter_w}d |" "$_line_num")

  _prefix=$(__opx_error__substr "$_d_source" 0 "$_span_start")
  _span=$(__opx_error__substr "$_d_source" "$_span_start" "$_span_len")
  _suffix=$(__opx_error__substr "$_d_source" "$_span_end" "$((_src_len - _span_end))")

  _span_display=$(__opx_error__truncate_span "$_span")
  _ann_tpl=$(__opx_error__cat_get "chrome.annotation")
  [ -z "$_ann_tpl" ] && _ann_tpl="<--- The issue is \`{span}\`"
  _ann_before="${_ann_tpl%%\{span\}*}"
  _ann_after="${_ann_tpl#*\{span\}}"

  printf '%s %s%s%s  %s%s%s\n' \
    "$(__opx_error__style gutter "$_err_gutter")" \
    "$_prefix" \
    "$(__opx_error__style problem_token "$_span")" \
    "$_suffix" \
    "$(__opx_error__style annotation "$_ann_before")" \
    "$(__opx_error__style problem_token "$_span_display")" \
    "$(__opx_error__style annotation "$_ann_after")" >&2
}

__opx_error__render_dot_markers() {
  _markers="$(__opx_error__repeat_char ' ' "$_span_start")$(__opx_error__repeat_char '˙' "$_span_len")"
  printf '%s %s\n' \
    "$(__opx_error__style gutter "${_pad} |")" \
    "$(__opx_error__style problem_token "$_markers")" >&2
}

__opx_error__render_message() {
  printf '\n%s\n' "$_d_message" >&2

  [ -z "$_d_help" ] && return

  _hint_tpl=$(__opx_error__cat_get "chrome.hint")
  [ -z "$_hint_tpl" ] && _hint_tpl="HINT: {help}"

  _hint_before="${_hint_tpl%%\{help\}*}"
  _hint_after="${_hint_tpl#*\{help\}}"
  _styled_label=$(__opx_error__style hint_label "$(printf '%s' "$_hint_before" | sed 's/ *$//')")

  printf '%s %s%s\n' "$_styled_label" "$_d_help" "$_hint_after" >&2
}

# ---- public entry point ----

opx_render_error() {
  __opx_error__parse_flags "$@"
  __opx_error__resolve_catalog
  __opx_error__render_header
  __opx_error__render_location
  __opx_error__render_snippet
  __opx_error__render_message
}
