# The resolver with <need> recorded among <tool>'s needs, left as it is when
# the need is already there.
# Args: --arg tool <tool> --arg need <need>

# The needs recorded on $tool so far.
def needs($tool):
  .registry[$tool].needs // [];

# Whether $tool already needs $need.
def has_need($tool; $need):
  needs($tool) | index($need);

# The resolver with $need appended to $tool's needs.
def with_need($tool; $need):
  .registry[$tool].needs = (needs($tool) + [$need]);

if has_need($tool; $need) then
  .
else
  with_need($tool; $need)
end
