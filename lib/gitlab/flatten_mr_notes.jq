# Flatten GraphQL MR notes into a shape that parallels the REST note
# response, so comment lifecycle callers stay transport-agnostic.
#
# The id is the gid the API returned; the type segment is surfaced
# separately for reply detection (DiscussionNote vs standalone).
# REST stores the base class as null; the gid spells it "Note".

[.[] | {
  id:         .id,
  body:       .body,
  type:       (.id | split("/")[-2] | if . == "Note" then null else . end),
  author:     .author,
  created_at: .createdAt,
  updated_at: .updatedAt,
  system:     .system
}]
