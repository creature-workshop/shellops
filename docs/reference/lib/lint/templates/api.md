# lib/lint/templates/api.sh (module)

Three lint checks on a catalog's CI component templates:

  - template-declares-inputs: every template starts with a spec.inputs block.
  - template-inherits-bootstrap: only the base template defines
    before_script; every other job extends the base job.
  - job-lands-once: a job runs once per merge request, in the landing run,
    unless its template is listed as one that runs on every push.

The checks read the catalog's facts from lint.json's `templates` block:
`glob` names the template files, `base` the base template, `mark` the
landing mark as the rules spell it, and `every_push` the templates that run
on every push. A yaml file `glob` does not match is not a template, and the
checks skip it.

## Public functions

### `lint__templates__declares_inputs`

Reports each template in <files...> that has no spec.inputs block. The
finding is on line 1, since a missing block has no line of its own. Files
that are not templates are skipped.

  lint__templates__declares_inputs "$opts" templates/shell--lint/template.yml
    ->  templates/shell--lint/template.yml:1: no spec.inputs block; every template starts with one

Returns 0 when every template has the block, 1 otherwise.

Usage: lint__templates__declares_inputs <opts> <files...>

### `lint__templates__inherits_bootstrap`

Reports each job in <files...> that defines its own before_script. The base
template lint.json names is exempt; files that are not templates are
skipped.

  lint__templates__inherits_bootstrap "$opts" templates/shell--test/template.yml
    ->  templates/shell--test/template.yml:12: job '$[[ inputs.job-name ]]' defines before_script; remove it and extend the base job

Returns 0 when no job outside the base defines one, 1 otherwise.

Usage: lint__templates__inherits_bootstrap <opts> <files...>

### `lint__templates__job_lands_once`

Reports each job in <files...> with a rule that matches a merge-request
pipeline without requiring the landing mark. Templates lint.json lists
under every_push are exempt; files that are not templates are skipped. When
lint.json names no mark, the check does nothing and returns 0.

  lint__templates__job_lands_once "$opts" templates/rust--test/template.yml
    ->  templates/rust--test/template.yml:38: job '$[[ inputs.job-name ]]' runs on every push: its rule matches merge_request_event without the mark 'scheduler\/next-merge'

Returns 0 when every job lands once, 1 otherwise.

Usage: lint__templates__job_lands_once <opts> <files...>

### `lint__templates__glob`

Prints the template file pattern from <opts>.config, relative to the
repository root.

  lint__templates__glob "$(@obj)"  ->  templates/*/template.yml

### `lint__templates__base`

Prints the base template's path from <opts>.config, relative to the
repository root, or nothing when lint.json names none.

### `lint__templates__mark`

Prints the landing mark from <opts>.config, spelled as the templates' rules
spell it, or nothing when lint.json names none.

### `lint__templates__every_push`

Prints the templates <opts>.config lists as running on every push, as a
struct array of paths relative to the repository root.

## Private functions

- `__lint__templates__config`
- `__lint__templates__key`
- `__lint__templates__is_template`
- `__lint__templates__select`
- `__lint__templates__without`
- `__lint__templates__keep_unless_exempt`
- `__lint__templates__key_eq`
- `__lint__templates__report`
- `__lint__templates__awk`

