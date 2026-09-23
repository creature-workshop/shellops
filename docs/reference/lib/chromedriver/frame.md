# lib/chromedriver/frame.sh (fragment)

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

## Public functions

### `look`

*Undocumented.*

### `look`

*Undocumented.*

### `chromedriver__frame`

Takes the frames the options describe and prints one report line per
frame: the state, the file, and the rate when one was asked for. Fails
before launching anything when chromedriver or Chrome is missing, and
stops the browser however the run ends.

  chromedriver__frame "$(@obj '.url' 'http://localhost:3000' '.chrome' /usr/bin/google-chrome ...)"

## Private functions

- `__chromedriver__frame__run`
- `__chromedriver__frame__capabilities`
- `__chromedriver__frame__prepare`
- `__chromedriver__frame__wants_rate`
- `__chromedriver__frame__count_preamble`
- `__chromedriver__frame__open`
- `__chromedriver__frame__wait_for`
- `__chromedriver__frame__judge_renderer`
- `__chromedriver__frame__is_software`
- `__chromedriver__frame__await_ready`
- `__chromedriver__frame__readout`
- `__chromedriver__frame__hide`
- `__chromedriver__frame__shoot_all`
- `__chromedriver__frame__shoot_at`
- `__chromedriver__frame__shoot`
- `__chromedriver__frame__enter`
- `__chromedriver__frame__js_args`
- `__chromedriver__frame__rate`
- `__chromedriver__frame__grace`
- `__chromedriver__frame__take`
- `__chromedriver__frame__file`
- `__chromedriver__frame__report`

