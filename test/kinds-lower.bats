#!/usr/bin/env bats
# kinds__lower: a structural contract spelled with inner @<method>() functions
# becomes the plain functions a load reads. The outer is dropped, each method
# and each call to one is named for the plugin, the body comes one indent
# level out, and a heredoc body, a helper and the file's own doc pass through
# as they are. What the file declares is held to the kind, each failure a
# diagnostic naming kind, plugin and method.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/kinds/lower.sh"
  cd "$SHELLOPS_DIR" || exit 1
}

@test "kinds__lower: drops the outer, names the methods and their calls for the plugin, and carries a heredoc, a helper and the doc as they are" {
  run kinds__lower widget gadget "summary run" "run" test/fixtures/kinds/lower/gadget.widget.op.sh
  assert_success
  assert_output "$(cat test/fixtures/kinds/lower/gadget.widget.fixture.sh)"
}

@test "kinds__lower: the lowered widget defines its methods under the plugin's name and nothing under the method's" {
  eval "$(kinds__lower widget gadget "summary run" "run" test/fixtures/kinds/lower/gadget.widget.op.sh)"

  run gadget_run a b
  assert_success
  assert_output "2"
  run command -v @run
  assert_failure
}

@test "kinds__lower: refuses a method the kind does not declare, naming kind, plugin and method" {
  run kinds__lower widget stray "summary run" "run" test/fixtures/kinds/lower/stray.widget.op.sh
  assert_failure
  assert_output --partial "test/fixtures/kinds/lower/stray.widget.op.sh: kind widget, plugin stray: defines @fly, which the kind does not declare"
}

@test "kinds__lower: refuses a plugin that leaves a required method out, naming it" {
  run kinds__lower widget short "summary run" "run" test/fixtures/kinds/lower/short.widget.op.sh
  assert_failure
  assert_output --partial "kind widget, plugin short: does not define @run"
}

@test "kinds__lower: refuses a file declaring another plugin than named, or none" {
  run kinds__lower widget misnamed "summary run" "run" test/fixtures/kinds/lower/misnamed.widget.op.sh
  assert_failure
  assert_output --partial "plugin misnamed: declares @widget.other, not @widget.misnamed"

  run kinds__lower widget lower "summary run" "run" lib/kinds/lower.sh
  assert_failure
  assert_output --partial "plugin lower: no @widget.lower() is declared"
}
