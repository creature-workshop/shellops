# lib/chromedriver/api.sh (module)

ChromeDriver API: real Chrome on the GPU, driven over WebDriver with curl.

chromedriver is Chrome's own WebDriver server. It launches the browser and
answers HTTP with JSON, so a page is driven from shell with curl and read
with structs, with no runtime beyond the browser itself. This file
provisions the binary and speaks the protocol; lib/chromedriver/frame.sh,
loaded here so one import brings the whole module, is the frame driver
built on it.

A session is a struct the primitives pass around: the server's base URL
and process, and the id of the one session open in it. chromedriver_start
launches a server on a free port and opens a session in the Chrome the
capabilities name; chromedriver_call sends one WebDriver command and prints
the value it answers with; chromedriver_stop ends both.

`ops install chromedriver` is a script-channel tool whose pin is either a
Chrome for Testing version or `latest`, which means the build matching the
installed Chrome: chromedriver refuses a browser of another major, and a
desktop Chrome updates itself, so following it is the pin that holds.

## Public functions

### `chromedriver_install`

Installs chromedriver under its home and puts its bin dir on PATH,
persistently via lib/self. `latest` follows the installed Chrome; a version
is downloaded as pinned. Returns 1 when no Chrome is there to follow, or
Chrome for Testing has no build of the version.

  chromedriver_install latest
  chromedriver_install 154.0.8037.0

### `chromedriver_uninstall`

Removes the chromedriver home.

  chromedriver_uninstall

### `chromedriver_resolve_version`

Prints the version an ops.lock pin resolves to: the pin itself, or for
`latest` the version of the Chrome at <chrome>. Returns 1 when `latest` has
no Chrome to follow.

  chromedriver_resolve_version 154.0.8037.0 /usr/bin/google-chrome  ->  154.0.8037.0
  chromedriver_resolve_version latest /usr/bin/google-chrome        ->  154.0.8037.0

### `chromedriver_chrome_version`

Prints the version of the Chrome at <chrome>. Returns 1 with a hint when
nothing runs there.

  chromedriver_chrome_version /usr/bin/google-chrome  ->  154.0.8037.0

### `chromedriver_version_of`

Prints the version a chromedriver binary reports, or nothing when there is
no binary at the path.

  chromedriver_version_of "$(command -v chromedriver)"  ->  154.0.8037.0

### `chromedriver_installed_version`

Prints the version of the chromedriver on PATH, or nothing when there is
none.

  chromedriver_installed_version  ->  154.0.8037.0

### `chromedriver_download_url`

Prints the Chrome for Testing URL of a version's chromedriver for this
platform.

  chromedriver_download_url 154.0.8037.0
    ->  https://storage.googleapis.com/chrome-for-testing-public/154.0.8037.0/linux64/chromedriver-linux64.zip

### `chromedriver_platform`

Prints the Chrome for Testing platform name of this host.

  chromedriver_platform  ->  linux64   (on an x86_64 Linux host)

### `chromedriver_chrome_default`

Prints the Chrome a session launches when none is named: BROWSER_CHROME
when set, otherwise where the OS's Google Chrome installs.

  chromedriver_chrome_default  ->  /usr/bin/google-chrome

### `chromedriver_matches_chrome`

Prints true when the chromedriver on PATH and the Chrome at <chrome> share
a major version, which is what chromedriver requires of the browser it
drives.

  chromedriver_matches_chrome /usr/bin/google-chrome  ->  true

### `chromedriver_assert`

Asserts that a chromedriver is on PATH, a Chrome runs at <chrome>, and the
two share a major. Returns 1 with a hint at what provisions the missing
piece.

  chromedriver_assert /usr/bin/google-chrome

### `chromedriver_capabilities`

Prints the WebDriver capabilities that launch the Chrome at <chrome> with
the flags in <args>, a struct array of strings.

  chromedriver_capabilities /usr/bin/google-chrome "$(@arr '--headless=new')"
    ->  {"alwaysMatch":{"browserName":"chrome","goog:chromeOptions":{"binary":"/usr/bin/google-chrome","args":["--headless=new"]}}}

### `chromedriver_start`

Starts a chromedriver on a free port and opens a session in it with
<capabilities> (chromedriver_capabilities). Prints the session struct.
Returns 1, with what chromedriver said, when the server does not come up
or the browser refuses to launch; nothing is left running either way.

  session="$(chromedriver_start "$(chromedriver_capabilities "$chrome" "$args")")"

### `chromedriver_stop`

Ends the session and the server behind it. Safe on a server that never
opened a session.

  chromedriver_stop "$session"

### `chromedriver_call`

Sends one WebDriver command to the session and prints the value it
answers with. Returns 1 with the reason when the command fails, or when
no answer comes within <seconds> (default 30).

  chromedriver_call "$session" POST /url "$(@obj '.url' 'http://localhost:3000')"
  chromedriver_call "$session" GET /screenshot '' 180

args:
  $1  The session
  $2  The HTTP method
  $3  The path under the session, such as /execute/sync
  $4  The JSON body, or empty for none
  $5  How many seconds to wait for the answer

| Argument | Meaning |
| --- | --- |
| `$1` | The session |
| `$2` | The HTTP method |
| `$3` | The path under the session, such as /execute/sync |
| `$4` | The JSON body, or empty for none |
| `$5` | How many seconds to wait for the answer |

### `chromedriver_cdp`

Sends a Chrome DevTools Protocol command through the session, for what
WebDriver has no verb for.

  chromedriver_cdp "$session" Page.addScriptToEvaluateOnNewDocument "$(@obj '.source' "$(@wrap "$js")")"

### `chromedriver_execute`

Runs a JavaScript function body in the page and prints what it returns.
<args> is a struct array the body reads as `arguments`.

  chromedriver_execute "$session" 'return document.title;'
  chromedriver_execute "$session" 'return arguments[0] * 2;' "$(@arr 21)"  ->  42

### `chromedriver_execute_async`

Runs a JavaScript function body in the page that finishes by calling its
last argument, and prints what it was called with. Gives the body
<seconds> to do so; past that the call fails with a script timeout.

  chromedriver_execute_async "$session" 'setTimeout(() => arguments[0](1), 500);' '' 5  ->  1

args:
  $1  The session
  $2  The function body
  $3  A struct array the body reads as `arguments`, before the callback
  $4  How many seconds the body may take

| Argument | Meaning |
| --- | --- |
| `$1` | The session |
| `$2` | The function body |
| `$3` | A struct array the body reads as `arguments`, before the callback |
| `$4` | How many seconds the body may take |

### `chromedriver_navigate`

Loads a URL in the page and returns once the document has loaded.

  chromedriver_navigate "$session" 'http://localhost:3000/?debug'

### `chromedriver_screenshot`

Writes a PNG of the page's viewport to <file>, waiting up to <seconds> for
the frame to come back.

  chromedriver_screenshot "$session" shots/frame.png 180

## Private functions

- `__chromedriver__home`
- `__chromedriver__export_env`
- `__chromedriver__download`
- `__chromedriver__version_in`
- `__chromedriver__await_port`
- `__chromedriver__request`
- `__chromedriver__request_failed`
- `__chromedriver__script_body`
- `__chromedriver__ms`
- `__chromedriver__whole`

