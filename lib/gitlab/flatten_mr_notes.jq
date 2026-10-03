# Flatten GraphQL MR notes into a shape that parallels the REST note
# response, so comment lifecycle callers stay transport-agnostic.
#
# The id is the gid the API returned; the type segment is surfaced
# separately for reply detection (DiscussionNote vs standalone).
# REST stores the base class as null; the gid spells it "Note".
#
# The position is the line of the diff a note is anchored to, and null for
# a note on the conversation, which is what tells the two kinds apart.
#
# The discussion is the thread a note sits in: its gid, which a reply on
# the thread is addressed to, and the thread's first note, whose id against
# the note's own says whether the note opened the thread. Null when the API
# sent none.

# The thread's opening note, or null when the API sent no discussion.
def first_note:
  .discussion.notes.nodes[0]? // null
  | if . == null then null else {id: .id, body: .body} end;

def discussion:
  if .discussion == null then null
  else {id: .discussion.id, first_note: first_note}
  end;

[.[] | {
  id:         .id,
  body:       .body,
  type:       (.id | split("/")[-2] | if . == "Note" then null else . end),
  author:     .author,
  created_at: .createdAt,
  updated_at: .updatedAt,
  system:     .system,
  position:   .position,
  discussion: discussion
}]
