# Structural rules for a GitLab CI/CD component template, a two-document file
# whose first document is the `spec:` block and whose second holds the job
# definitions. Prints one
#   <file>:<lineno>: <message>
# line per finding and nothing for clean input; the exit status is always 0
# (the caller decides severity from the presence of output).
#
# Two rules. The template declares a spec.inputs block, so what it takes is
# readable without the job body. And no job defines its own before_script,
# because the bootstrap belongs to the hidden base job every member extends and
# a job that redefines the key drops it.
#
# The structural model does the work of telling a job's own before_script from
# the same word written as an input name, a script line, or heredoc text; it
# lives in yaml_scan.awk. Load it and the shared emitter first:
# `awk -f scan.awk -f yaml_scan.awk -f ci_template_scan.awk`.
#
# Vars: -v fname=<display name> (default FILENAME); -v allow_before_script=1
# exempts the file from the before_script rule, which is how the base template
# is named -- the caller owns that choice, since which template is the base is
# a fact about the catalog and not about this scanner.

# The spec block belongs to the first document, and the jobs to the ones after
# it. A file with no document break declares no spec at all, which the first
# rule reports on its own.
function is_spec_document() {
  return (yaml_doc == 1)
}

function is_job_document() {
  return (yaml_doc > 1)
}

# True when the key just read is the `inputs` block of the top-level `spec`.
function declares_spec_inputs_block() {
  return (yaml_key == "inputs" && yaml_key_is_child_of_root() && yaml_key_parent == "spec")
}

# True when the key just read is a `spec` written as a flow mapping that names
# `inputs` inside it.
function declares_spec_inputs_inline() {
  if (!yaml_key_is_root() || yaml_key != "spec") {
    return 0
  }
  return yaml_flow_declares(yaml_value, "inputs")
}

function check_spec_inputs() {
  if (!is_spec_document()) {
    return
  }
  if (declares_spec_inputs_block() || declares_spec_inputs_inline()) {
    spec_inputs = 1
  }
}

# True when the key just read is a job's own before_script: the key sits one
# level inside a named top-level key, which in a job document is a job.
function is_job_before_script() {
  return (yaml_key == "before_script" && yaml_key_is_child_of_root())
}

# True when the key just read is a job whose body is a flow mapping naming
# before_script. Flow style puts the key inside a value, out of the structural
# model's reach, so it is matched in the value text instead -- strictly, since
# a job written this way is worth a reader either way.
function is_flow_job_before_script() {
  if (!yaml_key_is_root()) {
    return 0
  }
  return yaml_flow_declares(yaml_value, "before_script")
}

# The charge for one before_script finding. A `default:` override applies
# pipeline-wide, reaching jobs the template does not own, so it gets its own
# message; a job's own override points at the base job that owns the bootstrap.
function before_script_note(owner) {
  if (owner == "default") {
    return "'default:' sets a pipeline-wide before_script, reaching jobs the template does not own; jobs extend the base job, which owns the bootstrap"
  }
  return "job '" owner "' defines before_script; extend the base job instead, which owns the bootstrap"
}

function check_before_script() {
  if (allow_before_script || !is_job_document()) {
    return
  }
  if (is_job_before_script()) {
    note(FNR, before_script_note(yaml_key_parent))
    return
  }
  if (is_flow_job_before_script()) {
    note(FNR, before_script_note(yaml_key))
  }
}

function scan_line() {
  if (yaml_advance($0) != "key") {
    return
  }
  check_spec_inputs()
  check_before_script()
}

BEGIN {
  spec_inputs = 0
}

# Reset per-file state so a single awk run can scan many files.
FNR == 1 {
  yaml_reset()
  spec_inputs = 0
}

{
  scan_line()
}

# The absence of a block is only known once the file is read, so this finding
# is anchored to line 1 and printed after any the rules above emitted.
END {
  if (!spec_inputs) {
    note(1, "no spec.inputs block; a template declares the inputs it takes")
  }
}
