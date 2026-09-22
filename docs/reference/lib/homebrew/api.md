# lib/homebrew/api.sh (module)

Homebrew formula generation and tap management.

Generates Ruby formula files for binary taps and handles
the clone/update/commit/push cycle for tap repositories.

## Public functions

### `homebrew__new_formula_metadata`

The formula metadata a project's manifest implies: the formula, its binary
and its tarballs all named by the command-name, the manifest's description,
the GitHub repository as the homepage, MIT, and no version yet. A caller
patches in the version and whatever else differs.

  name         the formula: the file under Formula/ and the Ruby class
  version      the release version the formula installs
  description  the formula's one line
  homepage     the project's URL
  license      the SPDX identifier
  bin          the binary the formula installs
  artifact     the name the tarballs carry, <artifact>-<version>-<triple>.tar.gz

Usage: homebrew__new_formula_metadata

### `homebrew__build_metadata`

Builds and validates a formula metadata JSON object.

Required:
  name     - formula/binary name
  version  - release version

Optional (pass empty string to omit):
  description - one-line description
  homepage    - project URL
  license     - SPDX identifier (defaults to MIT)
  bin         - binary filename if different from name

  homebrew__build_metadata "insights" "1.2.0" "Knowledge management" "https://..." "MIT" ""

### `homebrew__generate_formula`

Generates a Homebrew formula (.rb) for a pre-built binary distributed
across macOS and Linux for both x86_64 and aarch64.

Computes SHA256 hashes from local tarballs in asset_dir.

Parameters:
  metadata  JSON object:
              name        - formula name: the file and the Ruby class (e.g. "tool")
              version     - release version (e.g. "1.2.0")
              description - one-line description
              homepage    - project URL
              license     - SPDX identifier (e.g. "MIT")
              bin         - binary filename to install (defaults to name)
              artifact    - name the tarballs carry, <artifact>-<version>-<triple>.tar.gz,
                            in the URLs and on disk (defaults to name)
  asset_url - base URL where release tarballs are hosted
  asset_dir - local directory containing the tarballs (for SHA256 computation)

Writes the formula to stdout.

  homebrew__generate_formula "$metadata" "https://example.com/releases/v1.2.0" "./dist"

### `homebrew__update_tap`

Clones or updates a tap repository, writes a formula, commits, and pushes.

Parameters:
  tap_url    - git clone URL of the tap repo, credentials included when the
               push needs them; logs carry it with the credentials removed
  formula_rb - the formula content (string, typically from homebrew__generate_formula)
  name       - formula name (used for the filename and commit message)
  version    - version string (used in the commit message)
  options    - optional JSON object:
                 branch     - branch to push to (default: "main")
                 dir        - working directory for the clone (default: mktemp -d)
                 git_name   - committer name (default: "Blizz")
                 git_email  - committer email (default: "blizz@kernelle-soft.com")

  homebrew__update_tap "$tap_url" "$formula_rb" "insights" "1.2.0"

### `homebrew__redact_url`

Prints the URL $1 with any credentials before its host removed, the form a
log may carry.

  homebrew__redact_url https://oauth2:s3cret@git.example/org/tap.git  ->  https://git.example/org/tap.git
  homebrew__redact_url https://git.example/org/tap.git                ->  https://git.example/org/tap.git

## Private functions

- `__homebrew__metadata_with_defaults`
- `__homebrew__render_formula`
- `__homebrew__tarball_url`
- `__homebrew__sums`
- `__homebrew__sha256_for`
- `__homebrew__ruby_class_name`
- `__homebrew__capitalize`
- `__homebrew__clone`
- `__homebrew__checkout`
- `__homebrew__configure_identity`
- `__homebrew__write_formula`
- `__homebrew__commit_and_push`

## Constants and variables

### `__homebrew__TRIPLE_DARWIN_ARM` (private constant)

The triple the formula's Apple Silicon slot is built for; the template
fills four such slots.

### `__homebrew__TRIPLE_DARWIN_X86` (private constant)

The triple of the Intel Mac slot.

### `__homebrew__TRIPLE_LINUX_ARM` (private constant)

The triple of the ARM Linux slot.

### `__homebrew__TRIPLE_LINUX_X86` (private constant)

The triple of the x86 Linux slot.

