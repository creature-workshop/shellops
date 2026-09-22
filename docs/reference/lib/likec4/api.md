# lib/likec4/api.sh (module)

Figures drawn as LikeC4 views, exported to images beside their sources.

A LikeC4 project is a directory of .c4 files. A view whose id opens with the
figure prefix, `f` by default, is a figure: view f1a becomes 1a.png in the
same directory, where it is committed and a document links it. Views without
the prefix are working views and are left alone. Dynamic views come out as
sequence diagrams.

The LikeC4 CLI is a tool the project locks. In ops.lock it is an npm tool, so
`ops install` brings node and puts likec4 on the PATH with no package.json:

  { "npm": { "likec4": { "version": "1.59.3", "bin": "bin/likec4.mjs" } } }

The PNG export drives a headless browser, and LikeC4 lays views out through
Graphviz's dot where that is installed.

## Public functions

### `likec4__export_figures`

Exports every figure view of the LikeC4 project in <project-dir> to a PNG in
the same directory, named for the view without its prefix. A directory that
does not exist exports nothing, so a caller can pass every place a project
might be.

  likec4__export_figures adrs/0003-the-trunk-moves-once/figures
    ->  adrs/0003-the-trunk-moves-once/figures/1a.png

Fails when the sources do not parse, since an export draws whatever did parse
and exits clean, and when no figure came out, since LikeC4 reports a layout
that produced nothing as a warning and exits clean.

Usage: likec4__export_figures <project-dir> [view-prefix]

### `likec4__assert_cli`

Asserts that the LikeC4 CLI is on the PATH. On a miss it says so, how to
provision it, and the ops.lock entry that does, then returns 1.

  likec4__assert_cli
    ->  ERROR: likec4 is not installed
        HINT: Provision it with: shell/ops install likec4

## Private functions

- `__likec4__validate`
- `__likec4__export_png`
- `__likec4__require_figures`
- `__likec4__strip_view_prefix`

