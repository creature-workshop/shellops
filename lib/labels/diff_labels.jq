# Compare desired vs actual Forgejo/GitLab label arrays.
# Returns {create, update, archive}. Color comparison strips leading '#' and
# is case-insensitive; description comparison is exact.

def normalize_color:
  if . == null then ""
  else sub("^#"; "") | ascii_downcase
  end;

def actual_by_name:
  reduce .[] as $lbl ({}; .[$lbl.name] = $lbl);

def empty_diff:
  {create: [], update: [], archive: []};

def desired_names:
  [.[].name];

def create_entry($desired):
  $desired | {name, color, description};

def update_entry($desired; $actual):
  $desired | {name, color, description, id: $actual.id};

def archive_entry($lbl):
  {id: $lbl.id, name: $lbl.name};

def labels_drifted($desired; $actual):
  ($desired.color | normalize_color) != ($actual.color | normalize_color)
  or $desired.description != ($actual.description // "");

def fold_desired($actual_by):
  reduce .[] as $desired (empty_diff;
    ($actual_by[$desired.name] // null) as $actual
    | if $actual == null then
        .create += [create_entry($desired)]
      elif labels_drifted($desired; $actual) then
        .update += [update_entry($desired; $actual)]
      else
        .
      end
  );

def should_archive($lbl; $desired_names):
  ($lbl.is_archived // false) != true
  and (($desired_names | index($lbl.name)) | not);

def fold_archive($actual; $desired_names):
  reduce ($actual | .[]) as $lbl (.;
    if should_archive($lbl; $desired_names) then
      .archive += [archive_entry($lbl)]
    else
      .
    end
  );

($actual | actual_by_name) as $actual_by
| desired_names as $desired_names
| fold_desired($actual_by)
| fold_archive($actual; $desired_names)
