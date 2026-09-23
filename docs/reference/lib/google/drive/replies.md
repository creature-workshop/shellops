# lib/google/drive/replies.sh (module)

Drive replies: the answers under a comment thread, listed, read, posted
and edited.

A reply is Google's Reply resource under the fields reply.fields names:
what it says, the action it carries when it resolved or reopened the
thread, and who left it. Replies post as the service account, which is
no person, so what one says goes out behind the attribution the options
name, the way a comment does.

There is no delete: a deleted reply loses its content for good, the way
a deleted comment does, so a reply that should not stand is edited.

Every call names its fields, since Google refuses a reply request
without them; a read also asks for deleted replies when the options say
includeDeleted.

## Public functions

### `google__drive__list_replies`

Prints the replies under comment $2 on file $1 as the account in options
$3, every page joined into one array, oldest first.

    google__drive__list_replies 1OtM AAAB "$opts"  ->  [{"id":"AAAD…","content":"Split into four comp columns in v2.","action":"resolve",…},…]

### `google__drive__get_reply`

Prints reply $3 under comment $2 on file $1 as the account in options $4.

    google__drive__get_reply 1OtM AAAB AAAD "$opts"  ->  {"id":"AAAD…","content":"Split into four comp columns in v2.","action":"resolve",…}

### `google__drive__create_reply`

Posts content $3 as a reply under comment $2 on file $1, behind the
attribution the options name, as the account in options $4, and prints
the reply. Empty content is refused.

    google__drive__create_reply 1OtM AAAB "Noted; the split lands in v2." "$(@set "$opts" '.attribution' 'From the bizdev session:')"  ->  {"id":"AAAE…","content":"From the bizdev session: Noted; the split lands in v2.",…}

### `google__drive__update_reply`

Replaces the content of reply $3 under comment $2 on file $1 with $4,
behind the attribution the options name, as the account in options $5,
and prints the reply.

    google__drive__update_reply 1OtM AAAB AAAE "Noted; the split landed in v2." "$opts"  ->  {"id":"AAAE…","content":"Noted; the split landed in v2.",…}

## Private functions

- `__google__drive__replies__fields`
- `__google__drive__replies__read_query`

