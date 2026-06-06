
## Standard Library Modules

How the shellops standard library under `lib/` is organized into modules, how
operations are authored and discovered, how each op's fully-qualified registry
name (FQN) is derived from its path, and how the DSL's `@use` resolves a handle
path against that layout.

This is the convention behind `lib/git/current-branch.op.sh` and
`lib/log/info.op.sh` (the skeleton primitives) and the prototype demos under
`planning/prototype/ops/`. It complements the op-authoring contract in
[bash_api.md](./bash_api.md) and the two-layer model in
[architecture.md](./architecture.md).

### Module convention

- `lib/` is the home of shellops' standard library.
- **A folder containing an `api.sh` file IS a module.** `api.sh` is the module's
  *barrel* — the bash helper API for that domain (e.g. `git_diff_name_only`,
  `cargo_metadata`) — and it is the marker that distinguishes a module from a
  plain organizational folder.
- A module's operations are `*.op.sh` files living as **siblings of `api.sh`**,
  named by their **local op name only** — `current-branch.op.sh`, `info.op.sh`,
  `sign.op.sh` — never prefixed with the module name.
- Modules may **nest**: a module folder can contain submodule folders, each with
  its own `api.sh`. The standard library should nonetheless stay mostly flat;
  reach for a submodule only when a domain genuinely subdivides.

```
lib/
  git/
    api.sh                 # module barrel: git_* bash helpers
    current-branch.op.sh    # local op `current-branch`  -> FQN git.current-branch
    remote/                 # submodule (opt-in; only if it earns its own api.sh)
      api.sh
      add.op.sh             # local op `add`             -> FQN git.remote.add
  log/
    api.sh                 # module barrel: log/info/warn/error helpers
    info.op.sh             # local op `info`             -> FQN log.info
```

### Op authoring: declare module-relative

An op file declares its operation with the **local op name only** — never the
fully-qualified name:

```bash
# lib/git/current-branch.op.sh
@operation.current-branch() {
    @out.string branch
    @do() {
        branch=$(git rev-parse --abbrev-ref HEAD)
        @out.string branch "$branch"
        @return.out
    }
}
```

The inner declaration is `@operation.current-branch`, **not**
`@operation.git.current-branch`. Rationale (DRY): the folder already supplies the
namespace. Repeating it in the function name would force renaming the function
every time a module is moved or renamed, and would let the on-disk path and the
declared name drift out of sync. The path is the single source of truth for
where an op lives; the file only names the leaf.

### FQN derived from path

The fully-qualified registry name is **composed by discovery from the path**, not
read from the function name:

```
FQN = <module-path-with-dots>.<filename-stem>
```

The handle path mirrors the filesystem path under `lib/`, with `/` becoming `.`:

| File | FQN |
| --- | --- |
| `lib/git/current-branch.op.sh` | `git.current-branch` |
| `lib/log/info.op.sh` | `log.info` |
| `lib/git/remote/add.op.sh` | `git.remote.add` |
| `lib/deploy.op.sh` *(top-level, no module)* | `deploy` |

A **top-level** op is a `*.op.sh` file at the library root with no enclosing
module folder; its FQN is the bare filename stem (a single segment).

### Glob discovery, never hand-listed

Op discovery **globs** the module folder for `*.op.sh` (non-recursive per
import). Barrels NEVER hand-list their ops: adding a file to the folder is all it
takes to register a new op. A module's `api.sh` is for helper functions, not an
op manifest.

### DSL `@use` / submodule resolution

The DSL handle path mirrors the filesystem path under `lib/`, `/` → `.`. So
`lib/git/remote/add.op.sh` is callable as `git.remote.add()` in `.ops` source.

`@use '<path>'` imports exactly the ops **directly in that folder**
(non-recursive) and binds them at the corresponding dotted handle:

```
@use 'git'           # imports git.current-branch()  — NOT git.remote.*
@use 'git/remote'    # imports git.remote.add()       — submodules are opt-in
```

Rules:

- **Shallow.** `@use 'git'` binds the ops directly in `git/`, not those in any
  submodule. Submodules are opt-in.
- **Symmetric non-recursion.** Importing a parent never pulls submodules, and
  importing a submodule never pulls the parent. `@use 'git/remote'` works without
  `@use 'git'`.
- **Intermediate segments are pure namespace nodes.** `git` in `git.remote.add`
  is just a path component; a folder need not export any ops to host submodules.

The result is a **minimal, predictable imported surface**: a program imports
exactly the leaf ops it names, at handles that match their on-disk location.

#### Prior art (why shallow + explicit)

This is the mainstream module model:

- **Python** — `import git.remote` binds the `git.remote` module; it does not
  reach into `git.remote.*` subpackages or pull `git`'s own members.
- **Java** — `import git.*` is shallow: it imports the members of `git`, not
  `git.remote.*`.
- **Rust** — `use git::remote::add` names the exact item along an explicit path.
- **JS / TS** — path imports plus explicit barrels; importing a directory's index
  does not transitively re-export nested directories unless the barrel says so.

The **rejected alternative** is Go's leaf-segment handle (a package imported from
`a/b/c` is referenced as `c.Thing`). It discards the namespace, so two modules
with the same leaf name collide and force aliasing. Keeping the full dotted
handle preserves the namespace and avoids forced aliases on collision.

#### Future (noted, not implemented now)

These are part of the DSL plan but are **out of scope** for the current work; the
default stays explicit and shallow:

- **Alias form** — `@use 'git/remote' as gr` → `gr.add()`. Rebinds the imported
  surface under a short local handle.
- **Deep-glob form** — `@use 'git/**'` → import a module *and* all its
  submodules. The explicit opt-in escape hatch for the rare "give me everything"
  case.

### Two layers, one path↔handle mapping

The same path↔handle mapping is used in both layers; they never disagree because
both derive names from the filesystem.

1. **Bash op interpreter.** Helpers are obtained by `import`/`source` of
   `lib/<module>/api.sh`. Op discovery globs `lib/<module>/*.op.sh`, and
   `load_ops` builds the registry, deriving each op's FQN from its path. Ops are
   authored module-relative (`@operation.<local>`); the loader composes the FQN
   from the path and passes it to `interpreter_load_op` (see `interpreter/api.sh`).

2. **Engine / DSL.** `@use` resolves a handle path against the generated
   registry using the same path↔handle mapping. The engine never parses
   `.op.sh`; it reads the registry JSON produced by `load_ops` and validates
   `.ops` call targets against it.

### Builtins: the global namespace

`builtins/` is a sibling of `lib/` for ops and types that are **always in scope**
— no `@use`. Authoring is identical to `lib/` (`.op.sh` files, `@operation` /
`@type`, same markers, same loader); the only difference is the folder, which
makes everything in it global. Its layout is **flat** and the FQN is the
**filename stem**:

| File | FQN | Kind |
| --- | --- | --- |
| `builtins/string.op.sh` | `string` | primitive type |
| `builtins/port.op.sh` | `port` | primitive type |
| `builtins/condition.eq.op.sh` | `condition.eq` | operator (`==`) |

Contrast with `lib/`: a `lib/` op is **opt-in** (imported via `@use`, FQN
composed from its module path), whereas a `builtins/` op needs no import. The
loader treats the folder specially only in that it routes its `@type`s to the
registry's `primitives` set; builtins grow as needed, exactly like the standard
library.

### Types: global primitives vs module types

Types come in two kinds, and only one of them is path-qualified.

#### Primitives are global builtins

The **primitives** are ordinary `@type` declarations in `builtins/` (one file
each, FQN = stem). They are global — referenced by **bare name**, never
imported, never path-qualified:

- **Structural primitives:** `string`, `int`, `float`, `bool`, `object`, and
  their array forms (`string[]`, `int[]?`, …).
- **Common domain scalars:** genuinely ubiquitous scalars are promoted to
  primitives too — `semver`, `port`, and `secret`. The bar is *universality* —
  a type earns primitive status when nearly any program might reach for it and
  there is a single obvious meaning. `secret` is semantically a masked/redacted
  value: its never-logged/never-echoed handling is enforced by the engine, not
  the interpreter (which accepts it like any string).

Primitives are always in scope: `@in.string name`, `@in.semver version`,
`@out.port[] ports`. There is no `@use` for them.

#### Module-defined types are namespaced exactly like ops

Everything project- or domain-specific is a **module type**, and module types
follow the same rules as ops:

- **Declared in `.op.sh` files** (there is no separate `.type.sh` extension). A
  single file may **bundle** several `@type.*` declarations, and a `types.op.sh`
  inside a module is an allowed convention — but neither is required; a `@type.*`
  can live in any `.op.sh` file in the module.
- **Module-scoped FQN.** A type's fully-qualified name is composed from its
  **module** (the folder path under the lib/ops root, dotted) plus its declared
  **local name** — *independent of which file holds it*:

  ```
  type FQN = <module-path-with-dots>.<local-type-name>
  ```

  | Declaration | In file | Module | FQN |
  | --- | --- | --- | --- |
  | `@type.datacenter` | `cloud/types.op.sh` | `cloud` | `cloud.datacenter` |
  | `@type.datacenter` | `cloud/dc.op.sh` | `cloud` | `cloud.datacenter` |
  | `@type.config` | `a/types.op.sh` | `a` | `a.config` |
  | `@type.config` | `b/types.op.sh` | `b` | `b.config` |

  The first two rows show that the FQN tracks the *module*, not the filename. The
  last two show why that matters: two modules can each define a `config` type
  with **no collision** (`a.config` vs `b.config`) and no forced aliasing.

- **Module-private until imported via `@use`** — the same import rules as ops. A
  module type is visible inside its own module; another module must `@use` the
  module to reference it. Once imported it is referenced by its **dotted handle**
  (`@in.cloud.datacenter`, `@out.cloud.datacenter`), while primitives stay bare
  (`@in.semver`, `@in.string`).

#### Where privacy lives

The `@use`-gated privacy is a **DSL / engine resolution** concern: the engine
decides whether a referenced type FQN is in scope for the consuming file. The
**bash interpreter does not enforce import privacy** — it registers every
discovered type under its module-scoped FQN and lets ops reference it by that
FQN. So the prototype demonstrates module-scoped FQN derivation and reference,
not import gating. See [bash_api.md](./bash_api.md) for type authoring (`@is`,
`@default`, `@regex`, modifiers).

### Prototype reconciliation

The loader and serializer live in `interpreter/api.sh`. The throwaway
sandbox under `planning/prototype/` (`run.sh` + demo ops) drives them against
`builtins/`, `lib/`, and its own demo ops; `test/interpreter.bats` is the
CI-enforced contract test (dispatch, primitive validation, registry snapshot):

- **Discovery is purely path-based.** `interpreter_load_ops_tree <root>` globs `<root>` for
  `*.op.sh`, derives each op's FQN from its path, and dispatches. It is *not*
  gated on `api.sh`, so the prototype's demo folders (`git/`, `cloud/`) carry
  **no `api.sh` barrels** — the prototype exercises the path→FQN + dispatch
  mechanics only, not the helper-import layer. In the real `lib/`, `api.sh` is
  both the module marker and the helper barrel (e.g. `lib/git/api.sh` already
  exists, so `lib/git/` is a genuine module hosting `current-branch.op.sh`).
- **Primitives vs module types.** The primitives load from `builtins/` as
  global `@type` decls; ops reference them bare (`@in.semver`, `@in.port`). The
  one demo module type, `@type.datacenter`, lives in `cloud/types.op.sh`; the
  loader derives its FQN from the **module path** (`cloud`) + local name, giving
  `cloud.datacenter`, and `release` references it by the dotted handle
  (`@in.cloud.datacenter`). This proves module-scoped FQN derivation — the file
  stem (`types`) does not appear in the FQN.
- **Ordering.** `interpreter_load_ops_tree` runs two passes — register types first, then
  operations — so an op body that uses a module type (e.g. `release` using
  `cloud.datacenter`) sees it already registered.
- **Top-level vs module ops.** The demos cover both branches of the convention:
  `git.sign` / `condition.eq` live in module folders, while `deploy` / `release`
  are top-level single-segment ops at the ops root.
