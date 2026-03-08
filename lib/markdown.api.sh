#!/usr/bin/env bash
function markdown_h1() {
  local doc="$1" header="$2"

  jpush "$doc" "# $header"
}

function markdown_h2() {
  local doc="$1" header="$2"
  jpush "$doc" "## $header"
}

function markdown_h3() {
  local doc="$1" header="$2"
  jpush "$doc" "### $header"
}

function markdown_h4() {
  local doc="$1" header="$2"
  jpush "$doc" "#### $header"
}

function markdown_tab() {
  local doc="$1"
  local peek=".[length-1]"
  jset "$doc" "$peek" "\"  $(jget "$doc" "$peek")\""
}

function markdown_bullet() {
  local doc="$1" point="$2"
  jpush "$doc" "- $point"
}

function markdown_line() {
  local doc="$1" content="$2"
  jpush "$doc" "$content"
}

function markdown_nl() {
  jpush "$1" ""
}

function markdown_code_start() {
  local doc="$1" lang="$2"
  jpush "$doc" "\`\`\`$lang"
}

function markdown_code_end() {
  jpush "$1" "\`\`\`"
}

function markdown_render() {
  jq -r 'join("\n")' <<< "$1"
}

function markdown_link() {
  local link="$1" text="${2:-$1}"
  echo "[$text]($link)"
}
