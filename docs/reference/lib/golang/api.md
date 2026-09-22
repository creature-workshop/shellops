# lib/golang/api.sh (module)

The Go toolchain, and the tools built with it.

A pinned Go installs from go.dev's release archive into a prefix the whole
machine shares, /usr/local by default, so `go` is on PATH for every shell.
The tools `go install` builds land in the Go tool home, GOPATH when the
caller exports one and the go entry of the tools home otherwise, which the
runner's tools cache carries between runs. Both bin directories are recorded
for every later shell that sources .envrc.

## Public functions

### `golang__prefix`

Prints the prefix Go installs under: GOLANG_PREFIX when set, /usr/local
otherwise. The toolchain sits at <prefix>/go.

### `golang__root`

Prints the directory the Go toolchain sits in.

### `golang__gopath`

Prints the directory `go install` builds tools into: GOPATH when exported,
the go entry of the tools home otherwise.

### `golang__archive_name`

Prints the archive go.dev publishes for version $1 on this host.

  golang__archive_name 1.25.5  ->  go1.25.5.linux-amd64.tar.gz

### `golang__installed`

Prints true when the go on PATH is version $1, false otherwise -- when no
go is on PATH, or another version is.

### `golang__install`

Installs Go version $1 under the prefix and puts it on PATH. The version
comes from ops.lock through the installer, the one place it is written
(ADR 000007); an empty one fails. A version already installed is only put
on PATH.

### `golang__uninstall`

Removes the Go toolchain from under the prefix.

### `golang__install_package`

Builds the Go module $1 at version $2 with `go install`, into the Go tool
home, and records that home's bin directory for every later shell.

  golang__install_package github.com/evilmartians/lefthook 1.13.6

## Private functions

- `__golang__on_path_at`
- `__golang__export_env`
- `__golang__download_and_extract`
- `__golang__privileged`

