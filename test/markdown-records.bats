#!/usr/bin/env bats

setup() {
  load helpers/setup.bash

  untraced import "$SHELLOPS_DIR/lib/markdown/api.sh"
}

@test "markdown__is_record: prints true for a numbered directory's adr.md and a numbered file, false for the rest" {
  assert_equal "$(markdown__is_record adrs/000007-fragments/adr.md adrs)" true
  assert_equal "$(markdown__is_record /repo/docs/decisions/000034-a-climb.md docs/decisions)" true
  assert_equal "$(markdown__is_record adrs/template/adr.md adrs)" false
  assert_equal "$(markdown__is_record adrs/000007-fragments/figures/notes.md adrs)" false
  assert_equal "$(markdown__is_record adrs/000007-fragments/tables/000001-kinds.md adrs)" false
  assert_equal "$(markdown__is_record README.md adrs)" false
}

@test "markdown__is_table: prints true for a markdown file under a numbered record's tables directory, false for the rest" {
  assert_equal "$(markdown__is_table adrs/000007-fragments/tables/kinds.md adrs)" true
  assert_equal "$(markdown__is_table /repo/adrs/000007-fragments/tables/kinds.md adrs)" true
  assert_equal "$(markdown__is_table adrs/000007-fragments/adr.md adrs)" false
  assert_equal "$(markdown__is_table adrs/000007-fragments/tables/kinds.c4 adrs)" false
  assert_equal "$(markdown__is_table adrs/template/tables/kinds.md adrs)" false
  assert_equal "$(markdown__is_table notes/000007-fragments/tables/kinds.md adrs)" false
}

@test "markdown__records_among: prints the records among the paths on stdin, in order, and nothing else" {
  run markdown__records_among adrs <<'EOF'
adrs/000008-later/adr.md
adrs/template/adr.md
adrs/000007-fragments/tables/kinds.md
adrs/000007-fragments/adr.md
README.md
EOF
  assert_success
  assert_output "adrs/000008-later/adr.md
adrs/000007-fragments/adr.md"
}

@test "markdown__tables_among: prints the table files among the paths on stdin, in order, and nothing else" {
  run markdown__tables_among adrs <<'EOF'
adrs/000007-fragments/tables/kinds.md
adrs/000007-fragments/adr.md
adrs/template/tables/kinds.md
adrs/000008-later/tables/costs.md
EOF
  assert_success
  assert_output "adrs/000007-fragments/tables/kinds.md
adrs/000008-later/tables/costs.md"
}

@test "markdown__record_name, markdown__record_number, markdown__table_record: read a record's name and number off its path" {
  assert_equal "$(markdown__record_name adrs/000007-fragments/adr.md)" 000007-fragments
  assert_equal "$(markdown__record_name docs/decisions/000034-a-climb.md)" 000034-a-climb.md
  assert_equal "$(markdown__record_number 000007-fragments)" 000007
  assert_equal "$(markdown__record_number template)" ""
  assert_equal "$(markdown__table_record adrs/000007-fragments/tables/kinds.md)" 000007-fragments
  assert_equal "$(markdown__table_record adrs/000007-fragments/adr.md)" ""
}
