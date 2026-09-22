#!/bin/sh

: <<'FRAGMENT'
The frame driver: chromedriver__frame takes the frames an options struct
describes, one PNG per state, in Chrome on the GPU. What every page shares
is here: Chrome on the card with vsync off, the software-renderer refusal,
settle-then-shoot, and deadlines that say what the page was doing when they
ran out. What is the page's own arrives in the options as JavaScript the
caller wrote, run in the page: how it is put in a state (.state, a function
of one .at value), how it says it is ready (.ready, a regex the text of
.ready_in has to match), and what a rate counts (.count, a function handed
a tick to call per unit).

The options are the struct `action browser frame` builds from its flags;
its usage names every field.
FRAGMENT

__chromedriver__frame__SOFTWARE_RENDERERS='swiftshader|llvmpipe|softpipe|software'

__chromedriver__frame__DEFAULT_COUNT='tick => {
  const loop = () => { tick(); requestAnimationFrame(loop); };
  requestAnimationFrame(loop);
}'

__chromedriver__frame__RENDERER_SCRIPT='const gl = document.createElement("canvas").getContext("webgl2");
if (!gl) { return null; }
const info = gl.getExtension("WEBGL_debug_renderer_info");
return info ? gl.getParameter(info.UNMASKED_RENDERER_WEBGL) : gl.getParameter(gl.RENDERER);'

__chromedriver__frame__WAIT_FOR_SCRIPT='const [selector, done] = arguments;
const look = () => { if (document.querySelector(selector)) { done(true); } else { setTimeout(look, 100); } };
look();'

__chromedriver__look__chromedriver_frame__READY_SCRIPT='const [selector, pattern, done] = arguments;
const ready = () => new RegExp(pattern).test(document.querySelector(selector)?.textContent ?? "");
const look = () => { if (ready()) { done(true); } else { setTimeout(look, 100); } };
look();'

__chromedriver__look__chromedriver_frame__READOUT_SCRIPT='const [selector] = arguments;
return (document.querySelector(selector)?.textContent ?? "").replace(/\s+/g, " ").trim();'

__chromedriver__look__chromedriver_frame__HIDE_SCRIPT='const [selector] = arguments;
document.querySelectorAll(selector).forEach((element) => { element.style.display = "none"; });'

__chromedriver__look__chromedriver_frame__RATE_SCRIPT='const [seconds, done] = arguments;
const from = window.__frame_ticks;
const startedAt = performance.now();
setTimeout(() => { done((window.__frame_ticks - from) / ((performance.now() - startedAt) / 1000)); }, seconds * 1000);'

: <<'PUB_FUN'
Takes the frames the options describe and prints one report line per
frame: the state, the file, and the rate when one was asked for. Fails
before launching anything when chromedriver or Chrome is missing, and
stops the browser however the run ends.

  chromedriver__frame "$(@obj '.url' 'http://localhost:3000' '.chrome' /usr/bin/google-chrome ...)"
PUB_FUN
chromedriver__frame() {
  __chromedriver__frame__options="${1:?usage: chromedriver__frame <options>}"
  @let "$__chromedriver__frame__options" __chromedriver__frame__ chrome out_dir

  chromedriver__assert "$__chromedriver__frame__chrome" || return 1
  mkdir -p "$__chromedriver__frame__out_dir"

  __chromedriver__frame__session="$(chromedriver__start \
    "$(__chromedriver__frame__capabilities "$__chromedriver__frame__options")"
  )" || return 1

  # Judged in an if so a failed run reaches the stop under errexit too.
  if __chromedriver__frame__run "$__chromedriver__frame__session" "$__chromedriver__frame__options"; then
    __chromedriver__frame__status=0
  else
    __chromedriver__frame__status=$?
  fi
  chromedriver__stop "$__chromedriver__frame__session"
  @unlet __chromedriver__frame__ chrome out_dir
  return "$__chromedriver__frame__status"
}

__chromedriver__frame__run() {
  __chromedriver__frame__prepare "$1" "$2" \
    && __chromedriver__frame__open "$1" "$2" \
    && __chromedriver__frame__shoot_all "$1" "$2"
}

: <<'FUN'
Prints the capabilities that launch the options' Chrome headless on the
card: the ANGLE backend the options name, the GPU blocklist ignored, vsync
and the frame-rate limit off so a rate reports throughput, and no
scrollbars in the picture.
FUN
__chromedriver__frame__capabilities() {
  @let "$1" __chromedriver__frame__capabilities__ chrome angle width height

  chromedriver__capabilities \
    "$__chromedriver__frame__capabilities__chrome" \
    "$(@arr \
      '--headless=new' \
      '--hide-scrollbars' \
      "--use-angle=$__chromedriver__frame__capabilities__angle" \
      '--ignore-gpu-blocklist' \
      '--enable-gpu-rasterization' \
      '--disable-gpu-vsync' \
      '--disable-frame-rate-limit' \
      "--window-size=${__chromedriver__frame__capabilities__width},${__chromedriver__frame__capabilities__height}"
    )"
  __chromedriver__frame__capabilities__status=$?
  @unlet __chromedriver__frame__capabilities__ chrome angle width height
  return "$__chromedriver__frame__capabilities__status"
}

: <<'FUN'
Sets the viewport before the page loads, since resizing later would start
the page over, and installs the tick counter ahead of the page's own
scripts when a rate is asked for.
FUN
__chromedriver__frame__prepare() {
  @let "$2" __chromedriver__frame__prepare__ width height count

  chromedriver__cdp "$1" Emulation.setDeviceMetricsOverride "$(@obj \
    '.width' "$__chromedriver__frame__prepare__width" \
    '.height' "$__chromedriver__frame__prepare__height" \
    '.deviceScaleFactor' 1 \
    '.mobile' "$(@false)"
  )" >/dev/null || return 1

  if [ "$(__chromedriver__frame__wants_rate "$2")" = false ]; then
    return 0
  fi

  chromedriver__cdp "$1" Page.addScriptToEvaluateOnNewDocument "$(@obj \
    '.source' "$(@wrap "$(__chromedriver__frame__count_preamble "$__chromedriver__frame__prepare__count")")"
  )" >/dev/null
  __chromedriver__frame__prepare__status=$?
  @unlet __chromedriver__frame__prepare__ width height count
  return "$__chromedriver__frame__prepare__status"
}

: <<'FUN'
Prints true when the options ask for a rate at each state.
FUN
__chromedriver__frame__wants_rate() {
  @succeeds [ "$(awk -v rate="$(@get "$1" '.rate')" 'BEGIN { print (rate > 0) }')" = 1 ]
}

: <<'FUN'
Prints the script that counts ticks from before the page's scripts run:
the count function the options carry, or one tick per animation frame,
handed a tick that bumps window.__frame_ticks.

  __chromedriver__frame__count_preamble 'tick => setInterval(tick, 10)'
FUN
__chromedriver__frame__count_preamble() {
  __chromedriver__frame__count_preamble__count="$1"
  @defined "$__chromedriver__frame__count_preamble__count" \
    || __chromedriver__frame__count_preamble__count="$__chromedriver__frame__DEFAULT_COUNT"

  printf 'window.__frame_ticks = 0;\n(%s)(() => { window.__frame_ticks += 1; });\n' \
    "$__chromedriver__frame__count_preamble__count"
}

: <<'FUN'
Loads the page and judges it: the element waited for is there, the
renderer is hardware unless a software one is allowed, the readout says
ready, and whatever is to be hidden is hidden.
FUN
__chromedriver__frame__open() {
  chromedriver__navigate "$1" "$(@get "$2" '.url')" || return 1
  __chromedriver__frame__wait_for "$1" "$2" || return 1
  __chromedriver__frame__judge_renderer "$1" "$2" || return 1
  __chromedriver__frame__await_ready "$1" "$2" || return 1
  __chromedriver__frame__hide "$1" "$2"
}

__chromedriver__frame__wait_for() {
  @let "$2" __chromedriver__frame__wait_for__ wait_for ready_seconds
  __chromedriver__frame__wait_for__selector="$__chromedriver__frame__wait_for__wait_for"
  __chromedriver__frame__wait_for__seconds="$__chromedriver__frame__wait_for__ready_seconds"
  @unlet __chromedriver__frame__wait_for__ wait_for ready_seconds
  @defined "$__chromedriver__frame__wait_for__selector" || return 0

  chromedriver__execute_async "$1" \
    "$__chromedriver__frame__WAIT_FOR_SCRIPT" \
    "$(@arr "$(@wrap "$__chromedriver__frame__wait_for__selector")")" \
    "$__chromedriver__frame__wait_for__seconds" \
    >/dev/null 2>&1 && return 0

  error "no $__chromedriver__frame__wait_for__selector on the page within ${__chromedriver__frame__wait_for__seconds}s"
  return 1
}

: <<'FUN'
Reports the WebGL2 renderer Chrome settled on and refuses a software one
unless the options allow it. Both ways this can go wrong are silent: no
WebGL2 leaves a canvas blank, and a software renderer fills it with
something that is not what a visitor sees, slowly.
FUN
__chromedriver__frame__judge_renderer() {
  __chromedriver__frame__judge_renderer__renderer="$(chromedriver__execute "$1" "$__chromedriver__frame__RENDERER_SCRIPT")" || return 1

  if ! @defined "$__chromedriver__frame__judge_renderer__renderer"; then
    error "no WebGL2 in this Chrome; try another --angle backend"
    return 1
  fi

  if @is_false "$(__chromedriver__frame__is_software "$__chromedriver__frame__judge_renderer__renderer")"; then
    info "renderer: $__chromedriver__frame__judge_renderer__renderer"
    return 0
  fi

  if @is_true "$(@get "$2" '.allow_software')"; then
    warn "renderer: $__chromedriver__frame__judge_renderer__renderer (software; the picture is layout, not what a visitor sees)"
    return 0
  fi

  error "software renderer ($__chromedriver__frame__judge_renderer__renderer); frames and timings would be meaningless. --allow-software accepts it"
  return 1
}

: <<'FUN'
Prints true when a renderer string names a software rasterizer.

  __chromedriver__frame__is_software 'ANGLE (Google, Vulkan 1.3.0 (SwiftShader Device (Subzero)))'  ->  true
  __chromedriver__frame__is_software 'ANGLE (NVIDIA, Vulkan 1.3 (NVIDIA GeForce RTX 4090))'         ->  false
FUN
__chromedriver__frame__is_software() {
  if printf '%s' "$1" | grep -qiE "$__chromedriver__frame__SOFTWARE_RENDERERS"; then
    @true
  else
    @false
  fi
}

: <<'FUN'
Waits for the readout to match the ready regex, for as long as the options
allow. Past that, fails quoting what the readout said instead: how long a
page takes to be ready is its own business, and the readout says whether
it was getting there.
FUN
__chromedriver__frame__await_ready() {
  @let "$2" __chromedriver__frame__await_ready__ ready ready_in ready_seconds
  __chromedriver__frame__await_ready__pattern="$__chromedriver__frame__await_ready__ready"
  __chromedriver__frame__await_ready__selector="$__chromedriver__frame__await_ready__ready_in"
  __chromedriver__frame__await_ready__seconds="$__chromedriver__frame__await_ready__ready_seconds"
  @unlet __chromedriver__frame__await_ready__ ready ready_in ready_seconds
  @defined "$__chromedriver__frame__await_ready__pattern" || return 0

  chromedriver__execute_async "$1" \
    "$__chromedriver__look__chromedriver_frame__READY_SCRIPT" \
    "$(@arr \
      "$(@wrap "$__chromedriver__frame__await_ready__selector")" \
      "$(@wrap "$__chromedriver__frame__await_ready__pattern")"
    )" \
    "$__chromedriver__frame__await_ready__seconds" \
    >/dev/null 2>&1 && return 0

  __chromedriver__frame__await_ready__readout="$(__chromedriver__frame__readout "$1" "$__chromedriver__frame__await_ready__selector")"
  error "the page was not ready in ${__chromedriver__frame__await_ready__seconds}s ($__chromedriver__frame__await_ready__selector: $__chromedriver__frame__await_ready__readout); raise --ready-seconds, or take this as the finding"
  return 1
}

: <<'FUN'
Prints the text of the readout element on one line.
FUN
__chromedriver__frame__readout() {
  __chromedriver__frame__readout__text="$(chromedriver__execute "$1" \
    "$__chromedriver__look__chromedriver_frame__READOUT_SCRIPT" \
    "$(@arr "$(@wrap "$2")")" \
    2>/dev/null
  )" || return 0
  printf '%s\n' "$__chromedriver__frame__readout__text"
}

__chromedriver__frame__hide() {
  __chromedriver__frame__hide__selector="$(@get "$2" '.hide' '')"
  @defined "$__chromedriver__frame__hide__selector" || return 0

  chromedriver__execute "$1" \
    "$__chromedriver__look__chromedriver_frame__HIDE_SCRIPT" \
    "$(@arr "$(@wrap "$__chromedriver__frame__hide__selector")")" \
    >/dev/null
}

: <<'FUN'
Takes one frame per .at value, or one of the page as loaded when there
are none.
FUN
__chromedriver__frame__shoot_all() {
  __chromedriver__frame__shoot_all__states="$(@get "$2" '.at')"

  if [ "$(@len "$__chromedriver__frame__shoot_all__states")" -eq 0 ]; then
    __chromedriver__frame__shoot "$1" "$2" ""
    return $?
  fi

  @foreach __chromedriver__frame__shoot_at "$__chromedriver__frame__shoot_all__states" "$1" "$2"
}

__chromedriver__frame__shoot_at() {
  __chromedriver__frame__shoot "$2" "$3" "$(@unwrap "$1")"
}

: <<'FUN'
Puts the page in the state <at> names (none when empty), lets it settle,
counts the rate when one is asked for, writes the frame, and prints the
report line.

args:
  $1  The session
  $2  The options
  $3  The --at value handed to the state function, or empty for none
FUN
__chromedriver__frame__shoot() {
  __chromedriver__frame__shoot__at="$3"
  __chromedriver__frame__shoot__file="$(__chromedriver__frame__file "$2" "$3")"

  __chromedriver__frame__enter "$1" "$2" "$3" || return 1
  sleep "$(@get "$2" '.settle')"

  __chromedriver__frame__shoot__rate="$(__chromedriver__frame__rate "$1" "$2")" || return 1
  __chromedriver__frame__take "$1" "$2" "$3" "$__chromedriver__frame__shoot__file" || return 1

  __chromedriver__frame__report "$3" "$__chromedriver__frame__shoot__file" "$__chromedriver__frame__shoot__rate"
}

: <<'FUN'
Runs the state function with <at>, or nothing when there is no state.
FUN
__chromedriver__frame__enter() {
  @defined "$3" || return 0

  chromedriver__execute "$1" \
    "($(@get "$2" '.state'))(arguments[0]);" \
    "$(__chromedriver__frame__js_args "$3")" \
    >/dev/null
}

: <<'FUN'
Prints a one-element struct array carrying <value> as the page's script
sees it: a number when it is one, a string otherwise.

  __chromedriver__frame__js_args 0.5    ->  [0.5]
  __chromedriver__frame__js_args intro  ->  ["intro"]
FUN
__chromedriver__frame__js_args() {
  case "$1" in
    ''|.*|*.|*.*.*|*[!0-9.]*) @arr "$(@wrap "$1")" ;;
    *) @arr "$1" ;;
  esac
}

: <<'FUN'
Prints the rate counted at the page's state, to one decimal, or nothing
when none was asked for.
FUN
__chromedriver__frame__rate() {
  if [ "$(__chromedriver__frame__wants_rate "$2")" = false ]; then
    return 0
  fi
  __chromedriver__frame__rate__seconds="$(@get "$2" '.rate')"

  __chromedriver__frame__rate__ticks="$(chromedriver__execute_async "$1" \
    "$__chromedriver__look__chromedriver_frame__RATE_SCRIPT" \
    "$(@arr "$__chromedriver__frame__rate__seconds")" \
    "$(__chromedriver__frame__grace "$__chromedriver__frame__rate__seconds")"
  )" || return 1

  awk -v rate="$__chromedriver__frame__rate__ticks" 'BEGIN { printf "%.1f\n", rate }'
}

: <<'FUN'
Prints a count's seconds with five more for the page to hand the count
back, so the count runs its full length before its deadline can.

  __chromedriver__frame__grace 3  ->  8
FUN
__chromedriver__frame__grace() {
  awk -v seconds="$1" 'BEGIN { print seconds + 5 }'
}

: <<'FUN'
Writes the frame, or says what it means that there is not one: the page
hands the card its draws and carries on, so a frame the card is minutes
behind on looks healthy until something asks for the pixels.
FUN
__chromedriver__frame__take() {
  __chromedriver__frame__take__seconds="$(@get "$2" '.frame_seconds')"

  chromedriver__screenshot "$1" "$4" "$__chromedriver__frame__take__seconds" && return 0

  error "no frame at ${3:-the page as loaded} within ${__chromedriver__frame__take__seconds}s: the scene is issuing draws the card has not finished. Raise --frame-seconds, or take this as the finding"
  return 1
}

: <<'FUN'
Prints the file a frame goes to: the prefix under the out dir, with the
--at value after a dash, dots and anything else unfit for a file name
turned to underscores.

  __chromedriver__frame__file "$(@obj '.out_dir' shots '.prefix' frame)" 0.9  ->  shots/frame-0_9.png
  __chromedriver__frame__file "$(@obj '.out_dir' shots '.prefix' frame)" ''   ->  shots/frame.png
FUN
__chromedriver__frame__file() {
  __chromedriver__frame__file__stem="$(@get "$1" '.out_dir')/$(@get "$1" '.prefix')"

  if @defined "$2"; then
    __chromedriver__frame__file__stem="$__chromedriver__frame__file__stem-$(printf '%s' "$2" | tr -c 'A-Za-z0-9_-' '_')"
  fi

  printf '%s.png\n' "$__chromedriver__frame__file__stem"
}

: <<'FUN'
Prints the report line for one frame: the state (a dash for the page as
loaded), the file, and the rate per second when one was counted.

  __chromedriver__frame__report 0.9 shots/frame-0_9.png 28.3  ->  0.9  shots/frame-0_9.png  28.3/s
FUN
__chromedriver__frame__report() {
  if @defined "$3"; then
    printf '%s  %s  %s/s\n' "${1:--}" "$2" "$3"
  else
    printf '%s  %s\n' "${1:--}" "$2"
  fi
}
