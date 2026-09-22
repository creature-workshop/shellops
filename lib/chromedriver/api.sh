#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/http/api.sh" \
  "$SHELLOPS_DIR/lib/self/api.sh" \
  "$SHELLOPS_DIR/lib/self/assert.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh" \
  "$SHELLOPS_DIR/lib/xplat/api.sh" \
  "$SHELLOPS_DIR/lib/chromedriver/frame.sh"

: <<'MODULE'
ChromeDriver API: real Chrome on the GPU, driven over WebDriver with curl.

chromedriver is Chrome's own WebDriver server. It launches the browser and
answers HTTP with JSON, so a page is driven from shell with curl and read
with structs, with no runtime beyond the browser itself. This file
provisions the binary and speaks the protocol; lib/chromedriver/frame.sh,
loaded here so one import brings the whole module, is the frame driver
built on it.

A session is a struct the primitives pass around: the server's base URL
and process, and the id of the one session open in it. chromedriver__start
launches a server on a free port and opens a session in the Chrome the
capabilities name; chromedriver__call sends one WebDriver command and prints
the value it answers with; chromedriver__stop ends both.

`ops install chromedriver` is a script-channel tool whose pin is either a
Chrome for Testing version or `latest`, which means the build matching the
installed Chrome: chromedriver refuses a browser of another major, and a
desktop Chrome updates itself, so following it is the pin that holds.
MODULE

CHROMEDRIVER_DOWNLOAD_BASE_URL="https://storage.googleapis.com/chrome-for-testing-public"

__chromedriver__CALL_SECONDS=30
__chromedriver__CURL_TIMED_OUT=28

: <<'PUB_FUN'
Installs chromedriver under its home and puts its bin dir on PATH,
persistently via lib/self. `latest` follows the installed Chrome; a version
is downloaded as pinned. Returns 1 when no Chrome is there to follow, or
Chrome for Testing has no build of the version.

  chromedriver__install latest
  chromedriver__install 154.0.8037.0
PUB_FUN
chromedriver__install() {
  __chromedriver__install__pin="${1:?usage: chromedriver__install <version|latest>}"
  __chromedriver__install__version="$(chromedriver__resolve_version \
    "$__chromedriver__install__pin" \
    "$(chromedriver__chrome_default)"
  )" || return 1
  __chromedriver__install__bin="$(__chromedriver__home)/bin"

  if [ "$(chromedriver__version_of "$__chromedriver__install__bin/chromedriver")" = "$__chromedriver__install__version" ]; then
    log "chromedriver $__chromedriver__install__version already installed"
    __chromedriver__export_env "$__chromedriver__install__bin"
    return 0
  fi

  log "downloading chromedriver $__chromedriver__install__version"
  __chromedriver__download "$__chromedriver__install__version" "$__chromedriver__install__bin" || return 1
  __chromedriver__export_env "$__chromedriver__install__bin"
  log "chromedriver $(chromedriver__version_of "$__chromedriver__install__bin/chromedriver") ready"
}

: <<'PUB_FUN'
Removes the chromedriver home.

  chromedriver__uninstall
PUB_FUN
chromedriver__uninstall() {
  __chromedriver__uninstall__home="$(__chromedriver__home)"

  if [ -d "$__chromedriver__uninstall__home" ]; then
    log "removing chromedriver"
    rm -rf "$__chromedriver__uninstall__home"
  else
    log "chromedriver not installed, nothing to remove"
  fi
}

__chromedriver__home() {
  printf '%s\n' "${CHROMEDRIVER_HOME:-$(self__tool_home .chromedriver)}"
}

__chromedriver__export_env() {
  export PATH="$1:${PATH}"
  self__add_persistent_path "$1"
}

: <<'FUN'
Downloads a version's build for this platform and leaves the binary alone
in <bin dir>; the zip's licence files stay behind.

args:
  $1  The version to download
  $2  The bin dir the binary lands in
FUN
__chromedriver__download() {
  __chromedriver__download__unpacked="$(mktemp -d)"
  __chromedriver__download__zip="$__chromedriver__download__unpacked/chromedriver.zip"

  http__download "$(chromedriver__download_url "$1")" "$__chromedriver__download__zip" || return 1
  unzip -o -q "$__chromedriver__download__zip" -d "$__chromedriver__download__unpacked"
  mkdir -p "$2"
  mv "$__chromedriver__download__unpacked/chromedriver-$(chromedriver__platform)/chromedriver" "$2/chromedriver"
  chmod +x "$2/chromedriver"
  rm -rf "$__chromedriver__download__unpacked"
}

: <<'PUB_FUN'
Prints the version an ops.lock pin resolves to: the pin itself, or for
`latest` the version of the Chrome at <chrome>. Returns 1 when `latest` has
no Chrome to follow.

  chromedriver__resolve_version 154.0.8037.0 /usr/bin/google-chrome  ->  154.0.8037.0
  chromedriver__resolve_version latest /usr/bin/google-chrome        ->  154.0.8037.0
PUB_FUN
chromedriver__resolve_version() {
  case "$1" in
    latest) chromedriver__chrome_version "$2" ;;
    *) printf '%s\n' "$1" ;;
  esac
}

: <<'PUB_FUN'
Prints the version of the Chrome at <chrome>. Returns 1 with a hint when
nothing runs there.

  chromedriver__chrome_version /usr/bin/google-chrome  ->  154.0.8037.0
PUB_FUN
chromedriver__chrome_version() {
  if [ ! -x "$1" ]; then
    error "no Chrome at $1"
    hint "Point BROWSER_CHROME at one, or name it with --chrome."
    return 1
  fi

  "$1" --version 2>/dev/null | __chromedriver__version_in
}

: <<'PUB_FUN'
Prints the version a chromedriver binary reports, or nothing when there is
no binary at the path.

  chromedriver__version_of "$(command -v chromedriver)"  ->  154.0.8037.0
PUB_FUN
chromedriver__version_of() {
  if [ ! -x "$1" ]; then
    return 0
  fi

  "$1" --version 2>/dev/null | __chromedriver__version_in
}

: <<'PUB_FUN'
Prints the version of the chromedriver on PATH, or nothing when there is
none.

  chromedriver__installed_version  ->  154.0.8037.0
PUB_FUN
chromedriver__installed_version() {
  chromedriver__version_of "$(command -v chromedriver 2>/dev/null || true)"
}

: <<'FUN'
Prints the first dotted four-part version in the text on stdin.

  printf 'Google Chrome 154.0.8037.0 beta\n' | __chromedriver__version_in  ->  154.0.8037.0
FUN
__chromedriver__version_in() {
  grep -oE '[0-9]+(\.[0-9]+){3}' | head -n 1
}

: <<'PUB_FUN'
Prints the Chrome for Testing URL of a version's chromedriver for this
platform.

  chromedriver__download_url 154.0.8037.0
    ->  https://storage.googleapis.com/chrome-for-testing-public/154.0.8037.0/linux64/chromedriver-linux64.zip
PUB_FUN
chromedriver__download_url() {
  __chromedriver__download_url__platform="$(chromedriver__platform)"

  printf '%s/%s/%s/chromedriver-%s.zip\n' \
    "$CHROMEDRIVER_DOWNLOAD_BASE_URL" \
    "$1" \
    "$__chromedriver__download_url__platform" \
    "$__chromedriver__download_url__platform"
}

: <<'PUB_FUN'
Prints the Chrome for Testing platform name of this host.

  chromedriver__platform  ->  linux64   (on an x86_64 Linux host)
PUB_FUN
chromedriver__platform() {
  case "$(xplat__os)/$(xplat__arch_uname)" in
    darwin/arm64|darwin/aarch64) printf 'mac-arm64\n' ;;
    darwin/*) printf 'mac-x64\n' ;;
    *) printf 'linux64\n' ;;
  esac
}

: <<'PUB_FUN'
Prints the Chrome a session launches when none is named: BROWSER_CHROME
when set, otherwise where the OS's Google Chrome installs.

  chromedriver__chrome_default  ->  /usr/bin/google-chrome
PUB_FUN
chromedriver__chrome_default() {
  if [ -n "${BROWSER_CHROME:-}" ]; then
    printf '%s\n' "$BROWSER_CHROME"
    return 0
  fi

  case "$(xplat__os)" in
    darwin) printf '%s\n' "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" ;;
    *) printf '%s\n' "/usr/bin/google-chrome" ;;
  esac
}

: <<'PUB_FUN'
Prints true when the chromedriver on PATH and the Chrome at <chrome> share
a major version, which is what chromedriver requires of the browser it
drives.

  chromedriver__matches_chrome /usr/bin/google-chrome  ->  true
PUB_FUN
chromedriver__matches_chrome() {
  __chromedriver__matches_chrome__driver="$(chromedriver__installed_version)"
  __chromedriver__matches_chrome__chrome="$(chromedriver__chrome_version "$1" 2>/dev/null)"

  @succeeds [ "${__chromedriver__matches_chrome__driver%%.*}" = "${__chromedriver__matches_chrome__chrome%%.*}" ]
}

: <<'PUB_FUN'
Asserts that a chromedriver is on PATH, a Chrome runs at <chrome>, and the
two share a major. Returns 1 with a hint at what provisions the missing
piece.

  chromedriver__assert /usr/bin/google-chrome
PUB_FUN
chromedriver__assert() {
  __chromedriver__assert__driver="$(chromedriver__installed_version)"

  if ! @defined "$__chromedriver__assert__driver"; then
    error "chromedriver is not installed"
    hint "Provision it with: shell/ops install chromedriver"
    hint ""
    self__hint_lock_entry chromedriver script "$(@obj '.version' '<version>')"
    hint ""
    hint 'A version of "latest" follows the installed Chrome.'
    return 1
  fi

  __chromedriver__assert__chrome="$(chromedriver__chrome_version "$1")" || return 1

  if @is_true "$(chromedriver__matches_chrome "$1")"; then
    return 0
  fi

  error "chromedriver $__chromedriver__assert__driver drives Chrome ${__chromedriver__assert__driver%%.*}, not the Chrome $__chromedriver__assert__chrome at $1"
  hint "Match it to the installed Chrome with: shell/ops install --force chromedriver"
  return 1
}

: <<'PUB_FUN'
Prints the WebDriver capabilities that launch the Chrome at <chrome> with
the flags in <args>, a struct array of strings.

  chromedriver__capabilities /usr/bin/google-chrome "$(@arr '--headless=new')"
    ->  {"alwaysMatch":{"browserName":"chrome","goog:chromeOptions":{"binary":"/usr/bin/google-chrome","args":["--headless=new"]}}}
PUB_FUN
chromedriver__capabilities() {
  @obj '.alwaysMatch' "$(@obj \
    '.browserName' 'chrome' \
    '."goog:chromeOptions"' "$(@obj \
      '.binary' "$(@wrap "$1")" \
      '.args' "$2"
    )"
  )"
}

: <<'PUB_FUN'
Starts a chromedriver on a free port and opens a session in it with
<capabilities> (chromedriver__capabilities). Prints the session struct.
Returns 1, with what chromedriver said, when the server does not come up
or the browser refuses to launch; nothing is left running either way.

  session="$(chromedriver__start "$(chromedriver__capabilities "$chrome" "$args")")"
PUB_FUN
chromedriver__start() {
  __chromedriver__start__log="$(mktemp)"
  chromedriver --port=0 >"$__chromedriver__start__log" 2>&1 &
  __chromedriver__start__server="$(@obj \
    '.pid' "$!" \
    '.log' "$(@wrap "$__chromedriver__start__log")"
  )"

  __chromedriver__start__port="$(__chromedriver__await_port "$__chromedriver__start__log")" || {
    chromedriver__stop "$__chromedriver__start__server"
    return 1
  }
  __chromedriver__start__server="$(@set "$__chromedriver__start__server" \
    '.base' "$(@wrap "http://127.0.0.1:$__chromedriver__start__port")"
  )"

  __chromedriver__start__opened="$(__chromedriver__request \
    "$__chromedriver__start__server" \
    POST \
    /session \
    "$(@obj '.capabilities' "$1")"
  )" || {
    chromedriver__stop "$__chromedriver__start__server"
    return 1
  }

  @set "$__chromedriver__start__server" '.id' "$(@get "$__chromedriver__start__opened" '.sessionId')"
}

: <<'FUN'
Prints the port a starting chromedriver reports in its log, polling for up
to ten seconds. Returns 1 with the log's contents when it never does.
FUN
__chromedriver__await_port() {
  __chromedriver__await_port__tries=0

  while [ "$__chromedriver__await_port__tries" -lt 50 ]; do
    __chromedriver__await_port__port="$(grep -oE 'successfully on port [0-9]+' "$1" | grep -oE '[0-9]+$' | head -n 1)"
    if @defined "$__chromedriver__await_port__port"; then
      printf '%s\n' "$__chromedriver__await_port__port"
      return 0
    fi
    __chromedriver__await_port__tries=$((__chromedriver__await_port__tries + 1))
    sleep 0.2
  done

  error "chromedriver did not start: $(tr '\n' ' ' < "$1")"
  return 1
}

: <<'PUB_FUN'
Ends the session and the server behind it. Safe on a server that never
opened a session.

  chromedriver__stop "$session"
PUB_FUN
chromedriver__stop() {
  @let "$1" __chromedriver__stop__ id pid log

  if @defined "$__chromedriver__stop__id"; then
    __chromedriver__request "$1" DELETE "/session/$__chromedriver__stop__id" >/dev/null 2>&1 || true
  fi

  kill "$__chromedriver__stop__pid" 2>/dev/null || true
  wait "$__chromedriver__stop__pid" 2>/dev/null || true
  rm -f "$__chromedriver__stop__log"
  @unlet __chromedriver__stop__ id pid log
}

: <<'PUB_FUN'
Sends one WebDriver command to the session and prints the value it
answers with. Returns 1 with the reason when the command fails, or when
no answer comes within <seconds> (default 30).

  chromedriver__call "$session" POST /url "$(@obj '.url' 'http://localhost:3000')"
  chromedriver__call "$session" GET /screenshot '' 180

args:
  $1  The session
  $2  The HTTP method
  $3  The path under the session, such as /execute/sync
  $4  The JSON body, or empty for none
  $5  How many seconds to wait for the answer
PUB_FUN
chromedriver__call() {
  __chromedriver__request "$1" "$2" "/session/$(@get "$1" '.id')$3" "${4:-}" "${5:-}"
}

: <<'FUN'
Sends one request to the server and prints the value in its answer.
WebDriver reports a failed command as an error status carrying the reason
in the body, which lib/http's retry-and-classify would hide, so this speaks
curl directly. Returns 1 with the reason when the command fails, when the
server cannot be reached, or when no answer comes within the seconds given
(default 30).

args:
  $1  The server (a session struct, with or without an id)
  $2  The HTTP method
  $3  The absolute path
  $4  The JSON body, or empty for none
  $5  How many seconds to wait for the answer
FUN
__chromedriver__request() {
  __chromedriver__request__body="$(printf '%s' "${4:-}" | curl \
    --silent \
    --max-time "${5:-$__chromedriver__CALL_SECONDS}" \
    --request "$2" \
    --header 'Content-Type: application/json' \
    --data-binary @- \
    "$(@get "$1" '.base')$3"
  )" || {
    __chromedriver__request_failed "$?" "$2" "$3" "${5:-$__chromedriver__CALL_SECONDS}"
    return 1
  }

  __chromedriver__request__value="$(@get "$__chromedriver__request__body" '.value' 2>/dev/null)" || {
    error "chromedriver answered $2 $3 with: $__chromedriver__request__body"
    return 1
  }

  @let "$__chromedriver__request__value" __chromedriver__request__ error message
  if @defined "$__chromedriver__request__error"; then
    error "$2 $3: $(printf '%s\n' "$__chromedriver__request__message" | head -n 1)"
    return 1
  fi

  printf '%s\n' "$__chromedriver__request__value"
  @unlet __chromedriver__request__ error message
}

: <<'FUN'
Says why curl came back without an answer: the deadline passed, or the
server could not be reached at all.

args:
  $1  curl's exit status
  $2  The HTTP method
  $3  The path
  $4  The seconds the answer had
FUN
__chromedriver__request_failed() {
  if [ "$1" -eq "$__chromedriver__CURL_TIMED_OUT" ]; then
    error "chromedriver did not answer $2 $3 in ${4}s"
  else
    error "chromedriver could not be reached for $2 $3 (curl exit $1)"
  fi
}

: <<'PUB_FUN'
Sends a Chrome DevTools Protocol command through the session, for what
WebDriver has no verb for.

  chromedriver__cdp "$session" Page.addScriptToEvaluateOnNewDocument "$(@obj '.source' "$(@wrap "$js")")"
PUB_FUN
chromedriver__cdp() {
  chromedriver__call "$1" POST /goog/cdp/execute "$(@obj \
    '.cmd' "$(@wrap "$2")" \
    '.params' "$3"
  )"
}

: <<'PUB_FUN'
Runs a JavaScript function body in the page and prints what it returns.
<args> is a struct array the body reads as `arguments`.

  chromedriver__execute "$session" 'return document.title;'
  chromedriver__execute "$session" 'return arguments[0] * 2;' "$(@arr 21)"  ->  42
PUB_FUN
chromedriver__execute() {
  chromedriver__call "$1" POST /execute/sync "$(__chromedriver__script_body "$2" "${3:-}")"
}

: <<'PUB_FUN'
Runs a JavaScript function body in the page that finishes by calling its
last argument, and prints what it was called with. Gives the body
<seconds> to do so; past that the call fails with a script timeout.

  chromedriver__execute_async "$session" 'setTimeout(() => arguments[0](1), 500);' '' 5  ->  1

args:
  $1  The session
  $2  The function body
  $3  A struct array the body reads as `arguments`, before the callback
  $4  How many seconds the body may take
PUB_FUN
chromedriver__execute_async() {
  __chromedriver__execute_async__whole="$(__chromedriver__whole "$4")"
  __chromedriver__execute_async__deadline="$((__chromedriver__execute_async__whole + 10))"

  chromedriver__call "$1" POST /timeouts "$(@obj '.script' "$(__chromedriver__ms "$4")")" >/dev/null || return 1
  chromedriver__call "$1" POST /execute/async "$(__chromedriver__script_body "$2" "${3:-}")" "$__chromedriver__execute_async__deadline"
}

__chromedriver__script_body() {
  __chromedriver__script_body__args="${2:-}"
  @defined "$__chromedriver__script_body__args" || __chromedriver__script_body__args="$(@arr)"

  @obj \
    '.script' "$(@wrap "$1")" \
    '.args' "$__chromedriver__script_body__args"
}

: <<'FUN'
Prints a number of seconds as whole milliseconds.

  __chromedriver__ms 1.5  ->  1500
FUN
__chromedriver__ms() {
  awk -v seconds="$1" 'BEGIN { printf "%d\n", seconds * 1000 }'
}

: <<'FUN'
Prints a number of seconds rounded up to a whole one.

  __chromedriver__whole 1.5  ->  2
FUN
__chromedriver__whole() {
  awk -v seconds="$1" 'BEGIN { printf "%d\n", seconds + 0.999999 }'
}

: <<'PUB_FUN'
Loads a URL in the page and returns once the document has loaded.

  chromedriver__navigate "$session" 'http://localhost:3000/?debug'
PUB_FUN
chromedriver__navigate() {
  chromedriver__call "$1" POST /url "$(@obj '.url' "$(@wrap "$2")")" >/dev/null
}

: <<'PUB_FUN'
Writes a PNG of the page's viewport to <file>, waiting up to <seconds> for
the frame to come back.

  chromedriver__screenshot "$session" shots/frame.png 180
PUB_FUN
chromedriver__screenshot() {
  __chromedriver__screenshot__encoded="$(chromedriver__call "$1" GET /screenshot '' "$3")" || return 1
  printf '%s' "$__chromedriver__screenshot__encoded" | base64 -d > "$2"
}
