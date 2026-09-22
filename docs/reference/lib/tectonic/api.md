# lib/tectonic/api.sh (module)

LaTeX compiled to PDF with Tectonic.

Tectonic is a self-contained TeX engine that fetches the packages a document
needs on first use and keeps them in a cache, so a compile is deterministic
and offline once that cache is warm. This library installs a pinned Tectonic
into the tools home, keeps its package cache beside it so the runner's tools
cache carries both, and compiles one LaTeX source into a PDF. Markdown is
not Tectonic's concern: pandoc (lib/pandoc) turns it into LaTeX first, and
the render action chains the two.

## Public functions

### `tectonic__home`

Prints the directory Tectonic versions install under: TECTONIC_HOME when set,
otherwise the tectonic entry of the tools home.

### `tectonic__cache_home`

Prints the directory Tectonic's package cache lives in. It sits inside the
Tectonic home so the tools cache that carries the binary carries the
packages too, which is what makes a warm compile offline.

### `tectonic__install_dir`

Prints the install directory for Tectonic version $1.

### `tectonic__tarball_name`

Prints the release tarball name for Tectonic version $1.

    tectonic__tarball_name 0.15.0  ->  tectonic-0.15.0-x86_64-unknown-linux-musl.tar.gz

### `tectonic__installed`

Prints true when Tectonic version $1 is installed in the tools home, false
otherwise.

### `tectonic__install`

Installs Tectonic version $1 into the tools home and puts it on PATH. The
version comes from ops.lock through the installer, the one place it is
written (ADR 000007); an empty one fails. A version already installed is
only put on PATH.

### `tectonic__uninstall`

Removes Tectonic version $1 from the tools home. The package cache stays,
since every version shares it.

### `tectonic__compile`

Compiles the LaTeX source $1 into directory $2 with Tectonic, its package
cache under the cache home, and prints the path of the PDF it wrote, named
after the source. Only the path goes to stdout: Tectonic's own chatter is
sent to stderr so a caller capturing the path never picks it up.

    tectonic__compile src/report.tex dist  ->  dist/report.pdf

## Private functions

- `__tectonic__target`
- `__tectonic__export_env`
- `__tectonic__download_and_extract`

