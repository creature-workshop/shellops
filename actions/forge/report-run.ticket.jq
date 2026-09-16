# Renders the red-run ticket held in report-run.ticket.json: in every field of
# the template, a {name} placeholder becomes the argument named name.
#
#   input  {"title": "Red run on {status_name}"}
#   args   --arg status_name forgejo/site
#   ->     {"title": "Red run on forgejo/site"}

def fill($values):
  reduce ($values | to_entries[]) as $value (
    .;
    split("{" + $value.key + "}") | join($value.value)
  );

map_values(fill($ARGS.named))
