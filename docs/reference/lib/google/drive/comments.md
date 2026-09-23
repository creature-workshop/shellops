# lib/google/drive/comments.sh (module)

Drive comments: the threads on a file, listed, read, opened, edited,
resolved and reopened.

A comment is a thread: its content, whether a reply has resolved it, the
anchor it hangs on, its author, and the replies under it, as Google's
Comment resource under the fields comment.fields names unless the
options name others; a thread Google leaves unmarked prints as not
resolved. A Sheet's threads are how a human reviews a tracker.

The anchor is Google's: opaque JSON naming the cell or range a thread
hangs on, printed as it came and never built or read here. A comment
created through the API lands on the file whatever anchor it carries, so
nothing here anchors a thread to a cell; those are the ones a human
opens in the Sheet.

There is no delete: a deleted comment loses its content for good, version
history holding cells and tabs but never a thread, so a thread an agent
is done with is resolved, not removed.

Every call names its fields, since Google refuses a comment request
without them; a read also asks for deleted comments when the options say
includeDeleted. What the account writes goes out behind the attribution
the options name, since the account is no person.

## Public functions

### `google__drive__attributed_content`

Prints content $1 as it goes out from the account in options $2: behind
the attribution the options name, when they name one, since the account
is no person and a reader should know who is speaking. Empty content
stays empty, so an action alone carries no signature.

    google__drive__attributed_content "Split into four columns in v2." "$(@set "$opts" '.attribution' 'From the bizdev session:')"  ->  From the bizdev session: Split into four columns in v2.

### `google__drive__require_content`

Fails naming verb $1 when content $2 is empty. Google posts a blank
comment or reply for an empty content rather than refusing it, and a
blank thread helps nobody, so the refusal happens here.

### `google__drive__list_comments`

Prints the comments on file $1 as the account in options $2, every page
joined into one array, each thread with its replies and resolved marked.

    google__drive__list_comments 1OtM "$opts"  ->  [{"id":"AAAB…","content":"Split the comp column","resolved":false,"anchor":"{…}","author":{…},"replies":[…]},…]

### `google__drive__get_comment`

Prints comment $2 on file $1 as the account in options $3, its replies
with it.

    google__drive__get_comment 1OtM AAAB "$opts"  ->  {"id":"AAAB…","content":"Split the comp column","resolved":false,…}

### `google__drive__create_comment`

Opens a thread on file $1 with content $2 as the account in options $3,
behind the attribution the options name, and prints it. On a Sheet the
thread is on the file, not on a cell. Empty content is refused.

    google__drive__create_comment 1OtM "Comp is one column here; v2 splits it in four." "$opts"  ->  {"id":"AAAB…","content":"Comp is one column here; v2 splits it in four.","resolved":false,…}

### `google__drive__update_comment`

Replaces the content of comment $2 on file $1 with $3, behind the
attribution the options name, as the account in options $4, and prints
the comment. The content is the one thing a thread lets its author
change; a reply is how it moves on.

    google__drive__update_comment 1OtM AAAB "Comp is one column here; v2 splits it in four, base and equity apart." "$opts"  ->  {"id":"AAAB…","content":"…","modifiedTime":"2026-09-…",…}

### `google__drive__resolve_comment`

Resolves comment $2 on file $1 as the account in options $4, the reply
that closes it carrying content $3, or nothing when $3 is empty, and
prints that reply. How an agent retires a thread it has answered.

    google__drive__resolve_comment 1OtM AAAB "Split into four comp columns in v2." "$opts"  ->  {"id":"AAAD…","content":"Split into four comp columns in v2.","action":"resolve",…}

### `google__drive__reopen_comment`

Reopens resolved comment $2 on file $1 as the account in options $4, the
reply that reopens it carrying content $3, or nothing when $3 is empty,
and prints that reply: the inverse of google__drive__resolve_comment.

    google__drive__reopen_comment 1OtM AAAB "" "$opts"  ->  {"id":"AAAE…","action":"reopen",…}

## Private functions

- `__google__drive__comments__fields`
- `__google__drive__comments__read_query`
- `__google__drive__comments__marked`
- `__google__drive__comments__act`

