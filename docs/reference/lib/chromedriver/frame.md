# lib/chromedriver/frame.sh (fragment)

The frame driver: chromedriver_frame takes the frames an options struct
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

## Public functions

### `look`

*Undocumented.*

### `look`

*Undocumented.*

### `chromedriver_frame`

Takes the frames the options describe and prints one report line per
frame: the state, the file, and the rate when one was asked for. Fails
before launching anything when chromedriver or Chrome is missing, and
stops the browser however the run ends.

  chromedriver_frame "$(@obj '.url' 'http://localhost:3000' '.chrome' /usr/bin/google-chrome ...)"

## Private functions

`__chromedriver_frame__run`, `__chromedriver_frame__capabilities`, `__chromedriver_frame__prepare`, `__chromedriver_frame__wants_rate`, `__chromedriver_frame__count_preamble`, `__chromedriver_frame__open`, `__chromedriver_frame__wait_for`, `__chromedriver_frame__judge_renderer`, `__chromedriver_frame__is_software`, `__chromedriver_frame__await_ready`, `__chromedriver_frame__readout`, `__chromedriver_frame__hide`, `__chromedriver_frame__shoot_all`, `__chromedriver_frame__shoot_at`, `__chromedriver_frame__shoot`, `__chromedriver_frame__enter`, `__chromedriver_frame__js_args`, `__chromedriver_frame__rate`, `__chromedriver_frame__grace`, `__chromedriver_frame__take`, `__chromedriver_frame__file`, `__chromedriver_frame__report`

