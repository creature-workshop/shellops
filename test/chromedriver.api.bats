#!/usr/bin/env bats
# Covers lib/chromedriver/api.sh: how an ops.lock pin becomes the build to
# download and where it lands, the Chrome default and the major-version
# match, and how a WebDriver answer is read. Nothing here launches Chrome or
# reaches the network: Chrome, chromedriver, curl and unzip are scripts on a
# PATH of the test's own.
#
# shellcheck disable=SC2317
# shellcheck disable=SC2030,SC2031  # bats runs each test in its own subshell

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/chromedriver/api.sh"

  export CHROMEDRIVER_HOME="$BATS_TEST_TMPDIR/chromedriver"
  export SHELLOPS_TOOLS_HOME="$BATS_TEST_TMPDIR/tools"
  export STUBS="$BATS_TEST_TMPDIR/stubs"
  mkdir -p "$STUBS"
  export PATH="$STUBS:$PATH"
  unset BROWSER_CHROME
}

# A program at $1 that prints "$2" to stdout.
stub() {
  printf '#!/bin/sh\nprintf "%%s\\n" "%s"\n' "$2" > "$1"
  chmod +x "$1"
}

stub_chrome() {
  stub "$STUBS/chrome" "Google Chrome $1"
}

stub_chromedriver() {
  stub "$STUBS/chromedriver" "ChromeDriver $1 (e967b7961d80199276ce493904c95f5fbbc42fca-refs/branch-heads/8037@{#1})"
}

# An unzip that unpacks the build Chrome for Testing ships for $1: the
# chromedriver binary in its platform folder, at whatever -d names.
stub_unzip() {
  cat > "$STUBS/unzip" <<UNZIP
#!/bin/sh
[ -f "\$3" ] || exit 9
mkdir -p "\$5/chromedriver-linux64"
{
  echo '#!/bin/sh'
  echo 'echo "ChromeDriver $1 (abc)"'
} > "\$5/chromedriver-linux64/chromedriver"
UNZIP
  chmod +x "$STUBS/unzip"
}

# A curl that answers every request with the body in $1.
stub_curl() {
  printf '#!/bin/sh\ncat >/dev/null\nprintf "%%s" '"'"'%s'"'"'\n' "$1" > "$STUBS/curl"
  chmod +x "$STUBS/curl"
}

session() {
  @obj '.base' 'http://127.0.0.1:9515' '.id' 'abc' '.pid' 1 '.log' /dev/null
}

@test "resolve_version: a pinned version is itself" {
  run chromedriver__resolve_version 154.0.8037.0 "$STUBS/chrome"
  assert_success
  assert_output "154.0.8037.0"
}

@test "resolve_version: latest follows the installed Chrome" {
  stub_chrome 154.0.8037.0

  run chromedriver__resolve_version latest "$STUBS/chrome"
  assert_success
  assert_output "154.0.8037.0"
}

@test "resolve_version: latest with no Chrome to follow is refused" {
  run chromedriver__resolve_version latest "$STUBS/chrome"
  assert_failure
  assert_output --partial "no Chrome at $STUBS/chrome"
  assert_output --partial "BROWSER_CHROME"
}

@test "chrome_version: reads the four-part version out of Chrome's banner" {
  stub_chrome "154.0.8037.0 beta"

  run chromedriver__chrome_version "$STUBS/chrome"
  assert_success
  assert_output "154.0.8037.0"
}

@test "version_of: reads chromedriver's banner, and nothing for no binary" {
  stub_chromedriver 154.0.8037.0

  assert_equal "$(chromedriver__version_of "$STUBS/chromedriver")" "154.0.8037.0"
  assert_equal "$(chromedriver__version_of "$STUBS/nowhere")" ""
}

@test "installed_version: the chromedriver on PATH, or nothing" {
  assert_equal "$(chromedriver__installed_version)" ""
  stub_chromedriver 154.0.8037.0
  assert_equal "$(chromedriver__installed_version)" "154.0.8037.0"
}

@test "download_url: Chrome for Testing's path for the version and platform" {
  function xplat__os() { echo linux; }
  function xplat__arch_uname() { echo x86_64; }
  export -f xplat__os xplat__arch_uname

  run chromedriver__download_url 154.0.8037.0
  assert_success
  assert_output "https://storage.googleapis.com/chrome-for-testing-public/154.0.8037.0/linux64/chromedriver-linux64.zip"
}

@test "platform: linux64, mac-x64 and mac-arm64" {
  function xplat__os() { echo "$OS"; }
  function xplat__arch_uname() { echo "$ARCH"; }
  export -f xplat__os xplat__arch_uname

  OS=linux ARCH=x86_64
  assert_equal "$(chromedriver__platform)" linux64
  OS=darwin ARCH=x86_64
  assert_equal "$(chromedriver__platform)" mac-x64
  OS=darwin ARCH=arm64
  assert_equal "$(chromedriver__platform)" mac-arm64
}

@test "chrome_default: BROWSER_CHROME wins" {
  export BROWSER_CHROME=/opt/chrome/chrome

  run chromedriver__chrome_default
  assert_success
  assert_output "/opt/chrome/chrome"
}

@test "chrome_default: Linux installs google-chrome on PATH" {
  function xplat__os() { echo linux; }
  export -f xplat__os

  run chromedriver__chrome_default
  assert_success
  assert_output "/usr/bin/google-chrome"
}

@test "chrome_default: macOS keeps Chrome in its app bundle" {
  function xplat__os() { echo darwin; }
  export -f xplat__os

  run chromedriver__chrome_default
  assert_success
  assert_output "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
}

@test "matches_chrome: true on the same major, false across majors" {
  stub_chromedriver 154.0.8037.0

  stub_chrome 154.0.8100.12
  assert_equal "$(chromedriver__matches_chrome "$STUBS/chrome")" true

  stub_chrome 155.0.8200.0
  assert_equal "$(chromedriver__matches_chrome "$STUBS/chrome")" false
}

@test "assert: succeeds quietly when chromedriver matches the Chrome" {
  stub_chromedriver 154.0.8037.0
  stub_chrome 154.0.8037.0

  run chromedriver__assert "$STUBS/chrome"
  assert_success
  assert_output ""
}

@test "assert: fails with an ops.lock hint when chromedriver is missing" {
  stub_chrome 154.0.8037.0

  run chromedriver__assert "$STUBS/chrome"
  assert_failure
  assert_output --partial "chromedriver is not installed"
  assert_output --partial "shell/ops install chromedriver"
  assert_output --partial '"script"'
}

@test "assert: fails naming the missing Chrome" {
  stub_chromedriver 154.0.8037.0

  run chromedriver__assert "$STUBS/chrome"
  assert_failure
  assert_output --partial "no Chrome at $STUBS/chrome"
}

@test "assert: fails across majors with the reinstall that follows Chrome" {
  stub_chromedriver 153.0.7000.0
  stub_chrome 154.0.8037.0

  run chromedriver__assert "$STUBS/chrome"
  assert_failure
  assert_output --partial "chromedriver 153.0.7000.0 drives Chrome 153, not the Chrome 154.0.8037.0"
  assert_output --partial "shell/ops install --force chromedriver"
}

@test "install: downloads the build the pin resolves to and puts it on PATH" {
  stub_chrome 154.0.8037.0
  stub_unzip 154.0.8037.0
  export BROWSER_CHROME="$STUBS/chrome"
  function http__download() {
    echo "downloading $1"
    : > "$2"
  }
  function self__add_persistent_path() { echo "persisted $1"; }
  function xplat__os() { echo linux; }
  function xplat__arch_uname() { echo x86_64; }
  export -f http__download self__add_persistent_path xplat__os xplat__arch_uname

  run chromedriver__install latest
  assert_success
  assert_output --partial "downloading https://storage.googleapis.com/chrome-for-testing-public/154.0.8037.0/linux64/chromedriver-linux64.zip"
  assert_output --partial "persisted $CHROMEDRIVER_HOME/bin"
  assert_output --partial "chromedriver 154.0.8037.0 ready"
  [ -x "$CHROMEDRIVER_HOME/bin/chromedriver" ]
}

@test "install: the version already there is not downloaded again" {
  mkdir -p "$CHROMEDRIVER_HOME/bin"
  stub "$CHROMEDRIVER_HOME/bin/chromedriver" "ChromeDriver 154.0.8037.0 (abc)"
  function http__download() { echo "downloaded"; return 1; }
  function self__add_persistent_path() { :; }
  export -f http__download self__add_persistent_path

  run chromedriver__install 154.0.8037.0
  assert_success
  assert_output --partial "already installed"
  refute_output --partial "downloaded"
}

@test "install: a version Chrome for Testing does not have fails on the download" {
  function http__download() { return 1; }
  function self__add_persistent_path() { :; }
  export -f http__download self__add_persistent_path

  run chromedriver__install 1.2.3.4
  assert_failure
  [ ! -e "$CHROMEDRIVER_HOME/bin/chromedriver" ]
}

@test "uninstall: removes the home" {
  mkdir -p "$CHROMEDRIVER_HOME/bin"

  run chromedriver__uninstall
  assert_success
  [ ! -d "$CHROMEDRIVER_HOME" ]
}

@test "home: follows SHELLOPS_TOOLS_HOME when CHROMEDRIVER_HOME is unset" {
  unset CHROMEDRIVER_HOME

  run __chromedriver__home
  assert_success
  assert_output "$BATS_TEST_TMPDIR/tools/chromedriver"
}

@test "capabilities: name the Chrome and its flags under goog:chromeOptions" {
  caps="$(chromedriver__capabilities /opt/chrome "$(@arr '--headless=new' '--use-angle=vulkan')")"

  assert_equal "$(@get "$caps" '.alwaysMatch.browserName')" chrome
  assert_equal "$(@get "$caps" '.alwaysMatch."goog:chromeOptions".binary')" /opt/chrome
  assert_equal "$(@join "$(@get "$caps" '.alwaysMatch."goog:chromeOptions".args')" " ")" "--headless=new --use-angle=vulkan"
}

@test "call: prints the value chromedriver answers with" {
  stub_curl '{"value":{"sessionId":"abc"}}'

  run chromedriver__call "$(session)" POST /url "$(@obj '.url' 'http://localhost')"
  assert_success
  assert_equal "$(@get "$output" '.sessionId')" abc
}

@test "call: a null value is a quiet success" {
  stub_curl '{"value":null}'

  run chromedriver__call "$(session)" POST /url "$(@obj '.url' 'http://localhost')"
  assert_success
  assert_output "null"
}

@test "call: a WebDriver error fails with its message" {
  stub_curl '{"value":{"error":"script timeout","message":"script timeout\n  (Session info: chrome=154.0.8037.0)"}}'

  run chromedriver__call "$(session)" POST /execute/async "$(@obj '.script' 'x')"
  assert_failure
  assert_output --partial "POST /session/abc/execute/async: script timeout"
  refute_output --partial "Session info"
}

@test "call: an answer that is not WebDriver's fails quoting it" {
  stub_curl 'unknown command'

  run chromedriver__call "$(session)" GET /nope
  assert_failure
  assert_output --partial "GET /session/abc/nope with: unknown command"
}

@test "call: an unreachable server fails saying so" {
  printf '#!/bin/sh\nexit 7\n' > "$STUBS/curl"
  chmod +x "$STUBS/curl"

  run chromedriver__call "$(session)" POST /url "$(@obj '.url' 'http://localhost')"
  assert_failure
  assert_output --partial "could not be reached for POST /session/abc/url (curl exit 7)"
}

@test "call: no answer in time fails naming the deadline" {
  printf '#!/bin/sh\nexit 28\n' > "$STUBS/curl"
  chmod +x "$STUBS/curl"

  run chromedriver__call "$(session)" GET /screenshot '' 7
  assert_failure
  assert_output --partial "did not answer GET /session/abc/screenshot in 7s"
}

@test "execute: sends the body and its arguments" {
  printf '#!/bin/sh\ncat > "%s/body"\nprintf %%s '"'"'{"value":42}'"'"'\n' "$BATS_TEST_TMPDIR" > "$STUBS/curl"
  chmod +x "$STUBS/curl"

  run chromedriver__execute "$(session)" 'return arguments[0] * 2;' "$(@arr 21)"
  assert_success
  assert_output 42
  assert_equal "$(@get "$(cat "$BATS_TEST_TMPDIR/body")" '.script')" 'return arguments[0] * 2;'
  assert_equal "$(@get "$(cat "$BATS_TEST_TMPDIR/body")" '.args[0]')" 21
}

@test "execute_async: sets the script deadline in milliseconds first" {
  printf '#!/bin/sh\njq -c . >> "%s/bodies"\nprintf %%s '"'"'{"value":true}'"'"'\n' "$BATS_TEST_TMPDIR" > "$STUBS/curl"
  chmod +x "$STUBS/curl"

  run chromedriver__execute_async "$(session)" 'arguments[0](true);' '' 1.5
  assert_success
  assert_equal "$(@get "$(sed -n 1p "$BATS_TEST_TMPDIR/bodies")" '.script')" 1500
  assert_equal "$(@get "$(sed -n 2p "$BATS_TEST_TMPDIR/bodies")" '.script')" 'arguments[0](true);'
}

@test "screenshot: decodes the PNG into the file" {
  stub_curl "{\"value\":\"$(printf 'PNG bytes' | base64)\"}"

  run chromedriver__screenshot "$(session)" "$BATS_TEST_TMPDIR/shot.png" 5
  assert_success
  assert_equal "$(cat "$BATS_TEST_TMPDIR/shot.png")" "PNG bytes"
}

@test "start: fails with chromedriver's own words when it never listens" {
  printf '#!/bin/sh\necho "chromedriver: cannot bind"\nexit 1\n' > "$STUBS/chromedriver"
  chmod +x "$STUBS/chromedriver"

  run chromedriver__start "$(chromedriver__capabilities /opt/chrome "$(@arr)")"
  assert_failure
  assert_output --partial "chromedriver did not start: chromedriver: cannot bind"
}

@test "start: opens a session on the port chromedriver reports, not the 0 it was asked for" {
  printf '#!/bin/sh\necho "Starting ChromeDriver 154.0.8037.0 on port 0"\necho "ChromeDriver was started successfully on port 34009."\nsleep 5\n' > "$STUBS/chromedriver"
  chmod +x "$STUBS/chromedriver"
  printf '#!/bin/sh\ncat >/dev/null\necho "$@" > "%s/curl-args"\nprintf %%s '"'"'{"value":{"sessionId":"abc"}}'"'"'\n' "$BATS_TEST_TMPDIR" > "$STUBS/curl"
  chmod +x "$STUBS/curl"

  session="$(chromedriver__start "$(chromedriver__capabilities /opt/chrome "$(@arr)")")"
  chromedriver__stop "$session"

  assert_equal "$(@get "$session" '.base')" "http://127.0.0.1:34009"
  assert_equal "$(@get "$session" '.id')" abc
  grep -q 'http://127.0.0.1:34009/session' "$BATS_TEST_TMPDIR/curl-args"
}
