#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031
# SC2317: manifest__get stubs are invoked indirectly via bats `run`.
# shellcheck disable=SC2317

setup() {
  load helpers/json_setup.bash

  # GitLab client + http stub. http_mock.bash must be loaded after
  # http/api.sh so its http__request overrides the real curl-based one.
  source "$SHELLOPS_DIR/lib/manifest/api.sh"
  source "$SHELLOPS_DIR/lib/graphql/api.sh"
  source "$SHELLOPS_DIR/lib/gitlab/api.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset
}

@test "forge__new_release_options: includes a ref field (GitLab-specific)" {
  local opts
  opts="$(forge__new_release_options)"

  local ref
  ref="$(text_at "$opts" .ref)"
  # Forgejo parity surface plus GitLab's optional ref (commit/branch).
  assert_equal "$ref" ""
}

@test "forge__new_release_options: matches Forgejo key shape for tag_name/name/body/prerelease" {
  local opts
  opts="$(forge__new_release_options)"

  local keys
  keys="$(key_names "$opts")"
  assert_equal "$keys" "body,name,owner,prerelease,ref,repo,tag_name,token"
}

@test "forge__new_create_review_options: carries the fields an open takes" {
  local keys
  keys="$(key_names "$(forge__new_create_review_options)")"
  assert_equal "$keys" "assignees,base,body,head,labels,owner,repo,title,token"
}

@test "forge__new_review_options: carries the fields a lookup or hand-back takes" {
  # A separate shape from the one above, and neither may shadow the other:
  # opening a code review and asking about one take different keys.
  local keys
  keys="$(key_names "$(forge__new_review_options)")"
  assert_equal "$keys" "branch,max_time,owner,repo,retries,review_number,reviewer,token"
}

@test "gitlab_create_review: sends the labels with the mutation and assigns nobody on its own" {
  http_mock_enqueue '{"data":{"mergeRequestCreate":{"mergeRequest":{"iid":"214","title":"t","webUrl":"https://gl/mr/214"},"errors":[]}}}'

  run gitlab_create_review '{"owner":"a","repo":"b","title":"promote: 1.0.0","head":"promote/1.0.0","base":"main","body":"B","labels":["release/promote"],"assignees":[],"token":"gl-xxx"}'
  assert_success
  assert_equal "$(text_at "$output" .iid)" "214"

  # One request: the mutation. An empty assignee list asks the forge nothing.
  run http_mock_request_log
  assert_equal "$(printf '%s\n' "$output" | grep -c .)" "1"
}

@test "gitlab_create_review: assigns by username, which GitLab takes as a quick action" {
  http_mock_enqueue '{"data":{"mergeRequestCreate":{"mergeRequest":{"iid":"214","title":"t","webUrl":"https://gl/mr/214"},"errors":[]}}}'
  http_mock_enqueue '{"data":{"project":{"mergeRequest":{"id":"gid://gitlab/MergeRequest/9"}}}}'
  http_mock_enqueue '{"data":{"createNote":{"note":{"id":"gid://gitlab/Note/5"},"errors":[]}}}'

  run gitlab_create_review '{"owner":"a","repo":"b","title":"t","head":"h","base":"main","body":"","labels":[],"assignees":["blizz"],"token":"gl-xxx"}'
  assert_success

  run http_mock_body_log
  assert_output --partial '/assign @blizz'
}

@test "forge__new_upload_options: includes tag_name (GitLab keys releases by tag)" {
  local opts
  opts="$(forge__new_upload_options)"

  local tag
  tag="$(text_at "$opts" .tag_name)"
  assert_equal "$tag" ""
}

@test "forge__new_upload_options: defaults link_type to 'other'" {
  local opts
  opts="$(forge__new_upload_options)"

  local link_type
  link_type="$(text_at "$opts" .link_type)"
  assert_equal "$link_type" "other"
}

@test "gitlab_upload_artifact: sends link_type as GitLab's upper-case ReleaseAssetLinkType" {
  http_mock_enqueue '{"url":"/uploads/abc/report.pdf"}'
  http_mock_enqueue '{"data":{"releaseAssetLinkCreate":{"link":{"id":"gid://gitlab/Releases::Link/1","linkType":"OTHER"},"errors":[]}}}'
  printf 'pdf\n' > "$BATS_TEST_TMPDIR/report.pdf"

  local opts
  @set opts '{}' \
    '.owner'    'kernelle' \
    '.repo'     'docs' \
    '.tag_name' 'v1.2.3' \
    '.filename' 'report.pdf' \
    '.filepath' "$BATS_TEST_TMPDIR/report.pdf" \
    '.token'    'gl-xxx'

  run gitlab_upload_artifact "$opts"
  assert_success

  run http_mock_body_log
  assert_output --partial '"linkType":"OTHER"'
  assert_output --partial '"tagName":"v1.2.3"'
}

@test "__gitlab__link_type_enum: upper-cases every option word onto the enum" {
  assert_equal "$(__gitlab__link_type_enum other)" "OTHER"
  assert_equal "$(__gitlab__link_type_enum runbook)" "RUNBOOK"
  assert_equal "$(__gitlab__link_type_enum package)" "PACKAGE"
  assert_equal "$(__gitlab__link_type_enum image)" "IMAGE"
}

@test "gitlab_create_release: requires token" {
  local opts
  opts='{"owner":"a","repo":"b","tag_name":"v1.0.0"}'

  run gitlab_create_release "$opts"
  assert_failure
  assert_output --partial "No authorization token set"
}

@test "gitlab_create_release: requires tag_name" {
  local opts='{"owner":"a","repo":"b","tag_name":"","token":"x"}'

  run gitlab_create_release "$opts"
  assert_failure
  assert_output --partial "Missing tag_name"
}

@test "gitlab_create_release: posts to GraphQL endpoint and returns release shape with id=tag" {
  http_mock_enqueue '{"data":{"releaseCreate":{"release":{"tagName":"v1.2.3","name":"Title","description":"Body"},"errors":[]}}}'

  local opts
  @set opts '{}' \
    '.owner'    'kernelle' \
    '.repo'     'shellops' \
    '.tag_name' 'v1.2.3' \
    '.name'     'Title' \
    '.body'     'Body' \
    '.token'    'gl-xxx'

  run gitlab_create_release "$opts"
  assert_success

  local id tag
  id="$(text_at "$output" .id)"
  tag="$(text_at "$output" .tagName)"
  assert_equal "$id" "v1.2.3"
  assert_equal "$tag" "v1.2.3"

  run http_mock_request_log
  assert_output --partial "POST"
  assert_output --partial "/api/graphql"
}

@test "gitlab_create_release: surfaces GitLab mutation errors" {
  http_mock_enqueue '{"data":{"releaseCreate":{"release":null,"errors":["tag already exists"]}}}'

  local opts
  @set opts '{}' \
    '.owner'    'kernelle' \
    '.repo'     'shellops' \
    '.tag_name' 'v1.2.3' \
    '.token'    'gl-xxx'

  run gitlab_create_release "$opts"
  assert_failure
  assert_output --partial "releaseCreate mutation failed"
  assert_output --partial "tag already exists"
}

@test "gitlab_get_review: requires review_number" {
  local opts='{"owner":"a","repo":"b","token":"x"}'

  run gitlab_get_review "$opts"
  assert_failure
  assert_output --partial "Missing review_number"
}

@test "gitlab_get_review: flattens GitLab GraphQL MR into Forgejo-like PR shape" {
  http_mock_enqueue '{"data":{"project":{"mergeRequest":{"iid":"42","title":"Add x","description":"body","state":"opened","sourceBranch":"feat/x","targetBranch":"main","webUrl":"https://gl/a/b/-/merge_requests/42","draft":false,"labels":{"nodes":[{"title":"type/feature","color":"#447755","description":"d"}]},"assignees":{"nodes":[{"username":"alice","name":"Alice"}]},"author":{"username":"bob","name":"Bob"}}}}}'

  local opts
  @set opts '{}' \
    '.owner'     'kernelle' \
    '.repo'      'shellops' \
    '.review_number' '42' \
    '.token'     'gl-xxx'

  run gitlab_get_review "$opts"
  assert_success

  local title body label_name assignee_login
  title="$(text_at "$output" .title)"
  body="$(text_at "$output" .body)"
  label_name="$(text_at "$output" '.labels[0].name')"
  assignee_login="$(text_at "$output" '.assignees[0].login')"

  assert_equal "$title" "Add x"
  assert_equal "$body" "body"
  assert_equal "$label_name" "type/feature"
  assert_equal "$assignee_login" "alice"
}

@test "gitlab_get_review: carries the merge request's head as sha" {
  http_mock_enqueue '{"data":{"project":{"mergeRequest":{"iid":"42","title":"t","description":"","state":"opened","diffHeadSha":"1f447d08aa","sourceBranch":"feat/x","targetBranch":"main","webUrl":"u","draft":false,"labels":{"nodes":[]},"assignees":{"nodes":[]},"author":null}}}}'

  local opts='{"owner":"a","repo":"b","review_number":"42","token":"gl-xxx"}'

  run gitlab_get_review "$opts"
  assert_success
  assert_equal "$(text_at "$output" .sha)" "1f447d08aa"
}

@test "gitlab_get_review: carries the number of files the merge request changes as changed_files" {
  http_mock_enqueue '{"data":{"project":{"mergeRequest":{"iid":"42","title":"t","description":"","state":"opened","sourceBranch":"promote/1.2.0","targetBranch":"main","webUrl":"u","draft":false,"diffStatsSummary":{"fileCount":0},"labels":{"nodes":[]},"assignees":{"nodes":[]},"author":null}}}}'

  local opts='{"owner":"a","repo":"b","review_number":"42","token":"gl-xxx"}'

  run gitlab_get_review "$opts"
  assert_success
  assert_equal "$(text_at "$output" .changed_files)" "0"
}

@test "gitlab_get_review: returns failure when MR not found" {
  http_mock_enqueue '{"data":{"project":{"mergeRequest":null}}}'

  local opts='{"owner":"a","repo":"b","review_number":"99","token":"gl-xxx"}'

  run gitlab_get_review "$opts"
  assert_failure
  assert_output --partial "not found"
}

@test "__gitlab__iid_var: keeps iid a JSON string for GraphQL String! vars" {
  # A bare numeric iid would be promoted to a JSON number by @set's
  # --argjson, which GitLab rejects ("Variable \$iid of type String!").
  local vars
  @set vars '{}' '.iid' "$(__gitlab__iid_var 42)"
  assert_equal "$(type_at "$vars" .iid)" "string"
  assert_equal "$(text_at "$vars" .iid)" "42"
}

@test "gitlab_list_review_comments: resolves a subgroup-aware project path for the GraphQL query" {
  http_mock_enqueue '{"data":{"project":{"mergeRequest":{"notes":{"pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[]}}}}}'
  export CI_PROJECT_PATH="group/sub/repo"

  run gitlab_list_review_comments '{"review_number":"7","token":"gl-xxx"}'
  assert_success

  run http_mock_body_log
  assert_output --partial '"projectPath":"group/sub/repo"'
}

@test "normalize_review_options: does not backfill flat manifest org/repo" {
  # The manifest identity is flat; backfilling it would shadow
  # CI_PROJECT_PATH in the resolver and collapse subgroups. Comment/MR-id
  # paths (gitlab__create_mr_comment) resolve via project_path, so the
  # normalized options must leave owner/repo empty to defer to the chain.
  export CI_PROJECT_PATH="group/sub/repo"

  local norm
  @set options '{}' '.review_number' '5' '.token' 't'
  norm="$(__gitlab__normalize_review_options "$options")"
  assert_equal "$(text_at "$norm" .owner)" ""
  assert_equal "$(text_at "$norm" .repo)" ""

  run __gitlab__project_path "$norm"
  assert_output "group/sub/repo"
}

@test "gitlab_update_review_comment: sends an updateNote mutation to the GraphQL endpoint" {
  http_mock_enqueue '{"data":{"updateNote":{"note":{"id":"gid://gitlab/Note/4607","body":"rewritten"},"errors":[]}}}'

  run gitlab_update_review_comment '{"review_number":"7","comment_id":"gid://gitlab/Note/4607","token":"gl-xxx"}' 'rewritten'
  assert_success

  run http_mock_request_log
  assert_output --partial "POST"
  assert_output --partial "/api/graphql"
}

@test "gitlab_update_review_comment: carries the note gid and new body in the mutation variables" {
  http_mock_enqueue '{"data":{"updateNote":{"note":{"id":"gid://gitlab/Note/4607","body":"rewritten"},"errors":[]}}}'

  run gitlab_update_review_comment '{"review_number":"7","comment_id":"gid://gitlab/Note/4607","token":"gl-xxx"}' 'rewritten'
  assert_success

  run http_mock_body_log
  assert_output --partial '"noteId":"gid://gitlab/Note/4607"'
  assert_output --partial '"body":"rewritten"'
}

@test "gitlab_update_review_comment: refuses a missing comment_id" {
  run gitlab_update_review_comment '{"review_number":"7","token":"gl-xxx"}' 'x'
  assert_failure
  assert_output --partial "missing comment_id"
}

@test "gitlab_list_review_comments: paginates MR notes via GraphQL" {
  http_mock_enqueue '{"data":{"project":{"mergeRequest":{"notes":{"pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[{"id":"gid://gitlab/Note/4917","body":"hello","author":{"username":"blizz","name":"Blizz"},"createdAt":"2026-08-16T22:14:01Z","updatedAt":"2026-08-16T22:14:01Z","system":false}]}}}}}'

  local notes
  notes="$(gitlab_list_review_comments '{"review_number":"7","token":"gl-xxx"}')"

  assert_equal "$(text_at "$notes" '.[0].id')" "gid://gitlab/Note/4917"
  assert_equal "$(text_at "$notes" '.[0].body')" "hello"
}

@test "gitlab_delete_review_comment: sends a destroyNote mutation to the GraphQL endpoint" {
  http_mock_enqueue '{"data":{"destroyNote":{"note":{"id":"gid://gitlab/Note/4607"},"errors":[]}}}'

  run gitlab_delete_review_comment '{"review_number":"7","comment_id":"gid://gitlab/Note/4607","token":"gl-xxx"}'
  assert_success

  run http_mock_request_log
  assert_output --partial "POST"
  assert_output --partial "/api/graphql"

  run http_mock_body_log
  assert_output --partial '"noteId":"gid://gitlab/Note/4607"'
}

@test "gitlab_delete_review_comment: refuses a missing comment_id" {
  run gitlab_delete_review_comment '{"review_number":"7","token":"gl-xxx"}'
  assert_failure
  assert_output --partial "missing comment_id"
}

# Every note the adaptor creates, lists, updates, or deletes is addressed by
# the gid the GraphQL API returned. The id a caller receives is the id it
# hands back; nobody parses it.
@test "gitlab__create_mr_comment: the note carries the gid the API returned" {
  export CI_PROJECT_PATH="group/repo"
  http_mock_enqueue '{"data":{"project":{"mergeRequest":{"id":"gid://gitlab/MergeRequest/900"}}}}'
  http_mock_enqueue '{"data":{"createNote":{"note":{"id":"gid://gitlab/Note/4607","body":"hello"},"errors":[]}}}'

  local note
  note="$(gitlab__create_mr_comment '{"review_number":"7","token":"gl-xxx"}' 'hello')"

  assert_equal "$(text_at "$note" .id)" "gid://gitlab/Note/4607"
  assert_equal "$(text_at "$note" .body)" "hello"
}

@test "gitlab__create_mr_comment: the gid round-trips through update" {
  export CI_PROJECT_PATH="group/repo"
  http_mock_enqueue '{"data":{"project":{"mergeRequest":{"id":"gid://gitlab/MergeRequest/900"}}}}'
  http_mock_enqueue '{"data":{"createNote":{"note":{"id":"gid://gitlab/Note/4607","body":"hello"},"errors":[]}}}'
  http_mock_enqueue '{"data":{"updateNote":{"note":{"id":"gid://gitlab/Note/4607","body":"rewritten"},"errors":[]}}}'

  local note options
  note="$(gitlab__create_mr_comment '{"review_number":"7","token":"gl-xxx"}' 'hello')"
  @get id "$note" '.id'
  @set options '{"review_number":"7","token":"gl-xxx"}' '.comment_id' "$id"

  run gitlab_update_review_comment "$options" 'rewritten'
  assert_success

  run http_mock_body_log
  assert_output --partial '"noteId":"gid://gitlab/Note/4607"'
}

@test "gitlab__create_mr_comment: the gid round-trips through delete" {
  export CI_PROJECT_PATH="group/repo"
  http_mock_enqueue '{"data":{"project":{"mergeRequest":{"id":"gid://gitlab/MergeRequest/900"}}}}'
  http_mock_enqueue '{"data":{"createNote":{"note":{"id":"gid://gitlab/Note/4607","body":"hello"},"errors":[]}}}'
  http_mock_enqueue '{"data":{"destroyNote":{"note":{"id":"gid://gitlab/Note/4607"},"errors":[]}}}'

  local note options
  note="$(gitlab__create_mr_comment '{"review_number":"7","token":"gl-xxx"}' 'hello')"
  @get id "$note" '.id'
  @set options '{"review_number":"7","token":"gl-xxx"}' '.comment_id' "$id"

  run gitlab_delete_review_comment "$options"
  assert_success

  run http_mock_body_log
  assert_output --partial '"noteId":"gid://gitlab/Note/4607"'
}

@test "gitlab_create_comment: an issue note carries its gid" {
  export CI_PROJECT_PATH="group/repo"
  http_mock_enqueue '{"data":{"project":{"issue":{"id":"gid://gitlab/Issue/500"}}}}'
  http_mock_enqueue '{"data":{"createNote":{"note":{"id":"gid://gitlab/Note/4608","body":"hi"},"errors":[]}}}'

  local note
  note="$(gitlab_create_comment '{"issue_number":"12","token":"gl-xxx"}' 'hi')"

  assert_equal "$(text_at "$note" .id)" "gid://gitlab/Note/4608"
}

@test "gitlab_list_comments: listed notes carry gids" {
  export CI_PROJECT_PATH="group/repo"
  http_mock_enqueue '{"data":{"project":{"issue":{"notes":{"pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[{"id":"gid://gitlab/Note/4607","body":"one"},{"id":"gid://gitlab/Note/4608","body":"two"}]}}}}}'

  local notes
  notes="$(gitlab_list_comments '{"issue_number":"12","token":"gl-xxx"}')"

  assert_equal "$(joined_at "$(plucked "$notes" .id)" . ",")" "gid://gitlab/Note/4607,gid://gitlab/Note/4608"
}

@test "gitlab_list_review_comments: a note anchored to the diff is not part of the conversation" {
  http_mock_enqueue_file "$TEST_DIR/fixtures/linear/gitlab-mr-notes-threads.json"

  local notes
  notes="$(gitlab_list_review_comments '{"review_number":"7","token":"gl-xxx"}')"

  assert_equal "$(joined_at "$(plucked "$notes" .id)" . ",")" "gid://gitlab/Note/2001"
}

@test "gitlab_list_review_thread_comments: keeps the notes anchored to the diff, with their position and type" {
  http_mock_enqueue_file "$TEST_DIR/fixtures/linear/gitlab-mr-notes-threads.json"

  local notes
  notes="$(gitlab_list_review_thread_comments '{"review_number":"7","token":"gl-xxx"}')"

  assert_equal "$(joined_at "$(plucked "$notes" .id)" . ",")" \
    "gid://gitlab/DiffNote/2002,gid://gitlab/DiffNote/2003,gid://gitlab/DiffNote/2004"
  assert_equal "$(text_at "$notes" '.[0].type')" "DiffNote"
  assert_equal "$(json_at "$notes" '.[0].position')" '{"filePath":"lib/linear/refs.sh","newLine":27,"oldLine":null}'
}

@test "gitlab_list_review_thread_comments: each note carries its discussion, the thread's gid and its first note" {
  http_mock_enqueue_file "$TEST_DIR/fixtures/linear/gitlab-mr-notes-threads.json"

  local notes
  notes="$(gitlab_list_review_thread_comments '{"review_number":"7","token":"gl-xxx"}')"

  assert_equal "$(text_at "$notes" '.[0].discussion.id')" "gid://gitlab/Discussion/b2"
  assert_equal "$(text_at "$notes" '.[0].discussion.first_note.id')" "gid://gitlab/DiffNote/2002"
  assert_equal "$(text_at "$notes" '.[2].discussion.id')" "gid://gitlab/Discussion/b2"
  assert_equal "$(json_at "$notes" '.[2].discussion.first_note')" '{"id":"gid://gitlab/DiffNote/2002","body":"OPS-412"}'
}

@test "gitlab_list_review_comments: a conversation note carries its discussion too, and null when the API sent none" {
  http_mock_enqueue_file "$TEST_DIR/fixtures/linear/gitlab-mr-notes-threads.json"
  local notes
  notes="$(gitlab_list_review_comments '{"review_number":"7","token":"gl-xxx"}')"
  assert_equal "$(text_at "$notes" '.[0].discussion.id')" "gid://gitlab/Discussion/a1"

  http_mock_enqueue '{"data":{"project":{"mergeRequest":{"notes":{"pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[{"id":"gid://gitlab/Note/4917","body":"hello","author":{"username":"blizz","name":"Blizz"},"createdAt":"2026-08-16T22:14:01Z","updatedAt":"2026-08-16T22:14:01Z","system":false}]}}}}}'
  notes="$(gitlab_list_review_comments '{"review_number":"7","token":"gl-xxx"}')"
  assert_equal "$(json_at "$notes" '.[0].discussion')" 'null'
}

@test "gitlab_list_review_thread_comments: asks the same notes query as the conversation does" {
  http_mock_enqueue_file "$TEST_DIR/fixtures/linear/gitlab-mr-notes-threads.json"

  run gitlab_list_review_thread_comments '{"review_number":"7","token":"gl-xxx"}'
  assert_success

  run http_mock_request_log
  assert_output --partial "/api/graphql"
  run http_mock_body_log
  assert_output --partial '"iid":"7"'
}

@test "gitlab_list_review_comments: a DiscussionNote gid is preserved with type DiscussionNote" {
  http_mock_enqueue '{"data":{"project":{"mergeRequest":{"notes":{"pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[{"id":"gid://gitlab/DiscussionNote/4635","body":"threaded reply","author":{"username":"jerrod","name":"Jerrod"},"createdAt":"2026-08-16T22:00:00Z","updatedAt":"2026-08-16T22:00:00Z","system":false}]}}}}}'

  local notes
  notes="$(gitlab_list_review_comments '{"review_number":"7","token":"gl-xxx"}')"

  assert_equal "$(text_at "$notes" '.[0].id')" "gid://gitlab/DiscussionNote/4635"
  assert_equal "$(text_at "$notes" '.[0].type')" "DiscussionNote"
}

@test "gitlab_list_review_comments: a standalone Note has null type" {
  http_mock_enqueue '{"data":{"project":{"mergeRequest":{"notes":{"pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[{"id":"gid://gitlab/Note/4917","body":"standalone","author":{"username":"blizz","name":"Blizz"},"createdAt":"2026-08-16T22:00:00Z","updatedAt":"2026-08-16T22:00:00Z","system":false}]}}}}}'

  local notes
  notes="$(gitlab_list_review_comments '{"review_number":"7","token":"gl-xxx"}')"

  assert_equal "$(text_at "$notes" '.[0].type')" "null"
}

@test "gitlab_comment_is_reply: a DiscussionNote is a reply" {
  run gitlab_comment_is_reply '{"type":"DiscussionNote","body":"threaded"}'
  assert_output "true"
}

@test "gitlab_comment_is_reply: a DiffNote is a reply, since a note on the diff is always in a thread" {
  run gitlab_comment_is_reply '{"type":"DiffNote","body":"on a line"}'
  assert_output "true"
}

@test "gitlab_comment_is_reply: a standalone note is not a reply" {
  run gitlab_comment_is_reply '{"type":null,"body":"standalone"}'
  assert_output "false"
}

@test "gitlab_update_review: PUTs to the merge-request endpoint" {
  http_mock_enqueue '{"iid":7}'

  run gitlab_update_review '{"review_number":"7","body":"new description","token":"gl-xxx"}'
  assert_success

  run http_mock_request_log
  assert_output --partial "PUT"
  assert_output --partial "/merge_requests/7"
}

@test "gitlab_update_review: maps body onto GitLab's description field" {
  http_mock_enqueue '{"iid":7}'

  run gitlab_update_review '{"review_number":"7","body":"new description","token":"gl-xxx"}'
  assert_success

  run http_mock_body_log
  assert_struct '{"description":"new description"}'
}

@test "gitlab_update_review: an empty title is left out, not cleared" {
  http_mock_enqueue '{"iid":7}'

  # forge__new_create_review_options pre-fills title with "", so a
  # description-only update must not blank the real title.
  run gitlab_update_review '{"review_number":"7","title":"","body":"desc","token":"gl-xxx"}'
  assert_success

  run http_mock_body_log
  assert_struct '{"description":"desc"}'
}

@test "gitlab_update_review: sends title and description together" {
  http_mock_enqueue '{"iid":7}'

  run gitlab_update_review '{"review_number":"7","title":"t","body":"d","token":"gl-xxx"}'
  assert_success

  run http_mock_body_log
  assert_struct '{"title":"t","description":"d"}'
}

@test "gitlab_update_review: refuses an update with no fields" {
  run gitlab_update_review '{"review_number":"7","title":"","body":"","token":"gl-xxx"}'
  assert_failure
  assert_output --partial "nothing to update"
}

@test "gitlab_list_labels: handles single page and normalizes color (strips '#')" {
  http_mock_enqueue '[{"id":1,"name":"type/fix","color":"#447755","description":"Fix"}]'

  local opts
  @set opts '{}' \
    '.owner' 'kernelle' \
    '.repo'  'shellops' \
    '.token' 'gl-xxx'

  run gitlab_list_labels "$opts"
  assert_success

  local count name color
  count="$(count_at "$output")"
  name="$(text_at "$output" '.[0].name')"
  color="$(text_at "$output" '.[0].color')"

  assert_equal "$count" "1"
  assert_equal "$name" "type/fix"
  assert_equal "$color" "447755"
}

@test "is_manifest_identity: prints the answer, and false when there is no manifest to read" {
  manifest__get() { case "$1" in org) echo "creature-workshop" ;; repo) echo "shellops" ;; esac; }
  assert_equal "$(__gitlab__is_manifest_identity creature-workshop shellops)" true
  assert_equal "$(__gitlab__is_manifest_identity creature-workshop other)" false

  manifest__get() { return 1; }
  assert_equal "$(__gitlab__is_manifest_identity creature-workshop shellops)" false
}

@test "gitlab_list_labels: manifest-flat owner/repo resolves the subgroup URL on CI" {
  # End-to-end reproduction of the release sync-labels failure: the options
  # carry the backfilled flat identity, but with CI_PROJECT_PATH set the GET
  # must target the nested subgroup path, not the collapsed group%2Frepo.
  # Failing job: https://gitlab.creature-workshop.com/creature-workshop/operations/shellops/-/jobs/313
  # Fix MR:      https://gitlab.creature-workshop.com/creature-workshop/operations/shellops/-/merge_requests/4
  http_mock_enqueue '[]'
  manifest__get() { case "$1" in org) echo "creature-workshop" ;; repo) echo "shellops" ;; esac; }
  CI_PROJECT_PATH="creature-workshop/operations/shellops"

  run gitlab_list_labels '{"owner":"creature-workshop","repo":"shellops","token":"x"}'
  assert_success

  run http_mock_request_log
  assert_output --partial "/api/v4/projects/creature-workshop%2Foperations%2Fshellops/labels"
}

@test "gitlab_list_labels: paginates when first page is full" {
  # First page returns 100 items -> client requests another page.
  local first
  first="[$(seq 0 99 | sed 's/.*/{"id":&,"name":"l&","color":"#000000","description":""}/' | paste -sd, -)]"
  http_mock_enqueue "$first"
  http_mock_enqueue '[]'

  local opts='{"owner":"a","repo":"b","token":"x"}'

  run gitlab_list_labels "$opts"
  assert_success

  local count
  count="$(count_at "$output")"
  assert_equal "$count" "100"

  run http_mock_request_log
  # Two GET calls = pagination kicked in.
  assert_output --partial "page=1"
  assert_output --partial "page=2"
}

@test "gitlab_create_label: posts to /labels with hash-prefixed color" {
  http_mock_enqueue '{"id":7,"name":"type/feature","color":"#447755","description":"new"}'

  local opts label
  opts='{"owner":"kernelle","repo":"shellops","token":"x"}'
  label='{"name":"type/feature","color":"447755","description":"new"}'

  run gitlab_create_label "$opts" "$label"
  assert_success

  run http_mock_request_log
  assert_output --partial "POST"
  assert_output --partial "/api/v4/projects/kernelle%2Fshellops/labels"
}

# The release job's label sync creates each missing label through
# forge__create_label. A client timeout retries that POST, and GitLab
# answers 409 because the first attempt already created the name.
@test "gitlab_create_label: a timeout and then a 409 lets the label sync carry on" {
  source "$SHELLOPS_DIR/lib/http/api.sh"
  __http__COOLDOWN_SECS=0
  __http__RETRIES=3

  cat > "$BATS_TEST_TMPDIR/curl" << 'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "${CURL_LOG:?}"
case "$*" in
  *-X\ POST*)
    printf 'x\n' >> "$CURL_LOG.posts"
    __n=$(grep -c x "$CURL_LOG.posts")
    if [ "$__n" -eq 1 ]; then
      printf '%s\n' "curl: (28) Operation timed out after 8000 milliseconds with 0 bytes received" >&2
      printf '\n000'
      exit 28
    fi
    printf '%s\n' '{"message":"Label already exists"}'
    printf '409\n'
    ;;
  *)
    printf '%s\n' '[]'
    printf '200\n'
    ;;
esac
EOF
  chmod +x "$BATS_TEST_TMPDIR/curl"
  export CURL_LOG="$BATS_TEST_TMPDIR/curl.log"
  : > "$CURL_LOG"
  export PATH="$BATS_TEST_TMPDIR:$PATH"

  run gitlab_create_label \
    '{"owner":"ksoft","repo":"domains","token":"x"}' \
    '{"name":"type/fix","color":"447755","description":"Bug fix"}'
  assert_success
  refute_output --partial "failed after retries"
  [ "$(grep -c x "$CURL_LOG.posts")" -eq 2 ]
}

@test "gitlab_create_label: a refusal other than 409 still fails" {
  source "$SHELLOPS_DIR/lib/http/api.sh"
  __http__COOLDOWN_SECS=0
  __http__RETRIES=1

  cat > "$BATS_TEST_TMPDIR/curl" << 'EOF'
#!/bin/sh
printf '%s\n' '{"message":"no"}'
printf '400\n'
EOF
  chmod +x "$BATS_TEST_TMPDIR/curl"
  export PATH="$BATS_TEST_TMPDIR:$PATH"

  run gitlab_create_label \
    '{"owner":"ksoft","repo":"domains","token":"x"}' \
    '{"name":"type/fix","color":"447755","description":"Bug fix"}'
  assert_failure
  assert_output --partial "failed after retries"
  assert_output --partial "last status 400"
}

@test "gitlab_edit_label: delete path when edit_data carries is_archived=true" {
  http_mock_enqueue '{}'

  local opts archive_body
  opts='{"owner":"a","repo":"b","label_id":42,"token":"x"}'
  archive_body='{"is_archived":true}'

  run gitlab_edit_label "$opts" "$archive_body"
  assert_success

  run http_mock_request_log
  # GitLab has no archive -> sync-labels archive intent maps to DELETE.
  assert_output --partial "DELETE"
  assert_output --partial "/labels/42"
}

@test "gitlab_edit_label: PUT path with normalized body when not archiving" {
  http_mock_enqueue '{"id":42,"name":"x","color":"#aabbcc","description":"d"}'

  local opts edit
  opts='{"owner":"a","repo":"b","label_id":42,"token":"x"}'
  edit='{"name":"x","color":"aabbcc","description":"d"}'

  run gitlab_edit_label "$opts" "$edit"
  assert_success

  run http_mock_request_log
  assert_output --partial "PUT"
  assert_output --partial "/labels/42"

  # Pins the payload through http__put, which replaced a hand-rolled
  # http__request "PUT" here.
  run http_mock_body_log
  assert_output --partial '"color":"#aabbcc"'
}

@test "gitlab_edit_label: sends the name as new_name, which is how GitLab renames a label" {
  http_mock_enqueue '{"id":42,"name":"release/stable"}'

  run gitlab_edit_label '{"owner":"a","repo":"b","label_id":42,"token":"x"}' '{"id":42,"from":"meta/release","name":"release/stable","color":"#555566","description":"d"}'
  assert_success

  run http_mock_body_log
  assert_output --partial '"new_name":"release/stable"'
  refute_output --partial '"from"'
}

@test "gitlab_publish_release: creates the release of a tag on another GitLab, at the owner and repo it was given" {
  http_mock_enqueue_error 404 '{"message":"404 Not Found"}'
  http_mock_enqueue '{"tag_name":"1.2.0"}'

  run gitlab_publish_release '{"host":"https://gitlab.test","owner":"acme","repo":"tool","tag":"1.2.0","body":"the notes","token":"x"}'
  assert_success

  run http_mock_request_log
  assert_output --partial "GET https://gitlab.test/api/v4/projects/acme%2Ftool/releases/1.2.0"
  assert_output --partial "POST https://gitlab.test/api/v4/projects/acme%2Ftool/releases"
  run http_mock_body_log
  assert_output --partial '"tag_name":"1.2.0"'
  assert_output --partial '"description":"the notes"'
}

@test "gitlab_publish_release: the release is called the name the options give, and the tag when they give none" {
  http_mock_enqueue_error 404 '{"message":"404 Not Found"}'
  http_mock_enqueue '{"tag_name":"1.2.0"}'

  run gitlab_publish_release '{"host":"https://gitlab.test","owner":"acme","repo":"tool","tag":"1.2.0","name":"1.2.0: Harbour","body":"the notes","token":"x"}'
  assert_success

  run http_mock_body_log
  assert_output --partial '"name":"1.2.0: Harbour"'
}

@test "gitlab_publish_release: a tag that has a release already is left as it is" {
  http_mock_enqueue '{"tag_name":"1.2.0"}'

  run gitlab_publish_release '{"host":"https://gitlab.test","owner":"acme","repo":"tool","tag":"1.2.0","body":"the notes","token":"x"}'
  assert_success

  run http_mock_request_log
  refute_output --partial "POST"
}

@test "gitlab_publish_release: without a tag it fails" {
  run gitlab_publish_release '{"owner":"acme","repo":"tool","token":"x"}'
  assert_failure
  assert_output --partial "no tag to publish"
}

@test "__gitlab__project_path: options that name a host keep their owner and repo, even when they are the manifest's" {
  manifest__get() { case "$1" in org) echo "creature-workshop" ;; repo) echo "shellops" ;; esac; }
  CI_PROJECT_PATH="should/not/win"

  run __gitlab__project_path '{"host":"https://gitlab.test","owner":"creature-workshop","repo":"shellops"}'
  assert_success
  assert_output "creature-workshop/shellops"
}

@test "__gitlab__project_path: explicit owner/repo takes precedence" {
  CI_PROJECT_PATH="should/not/win"
  run __gitlab__project_path '{"owner":"kernelle","repo":"shellops"}'
  assert_success
  assert_output "kernelle/shellops"
}

@test "__gitlab__project_id: URL-encodes the slash" {
  run __gitlab__project_id '{"owner":"kernelle","repo":"shellops"}'
  assert_success
  assert_output "kernelle%2Fshellops"
}

@test "__gitlab__project_path: falls back to CI_PROJECT_PATH (subgroups)" {
  CI_PROJECT_PATH="creature-workshop/operations/shellops"
  run __gitlab__project_path '{}'
  assert_success
  assert_output "creature-workshop/operations/shellops"
}

@test "__gitlab__project_id: encodes every separator for subgroups" {
  CI_PROJECT_PATH="creature-workshop/operations/shellops"
  run __gitlab__project_id '{}'
  assert_success
  assert_output "creature-workshop%2Foperations%2Fshellops"
}

@test "__gitlab__project_path: manifest-flat owner/repo defers to CI_PROJECT_PATH (subgroup)" {
  # forge_new_*_options backfill the flat manifest identity (org/repo) into
  # every options blob. On a subgroup project that flat path is wrong and must
  # not shadow the subgroup-correct CI_PROJECT_PATH. Regression: the release
  # job's `action forge sync-labels` 404'd on .../projects/creature-workshop%2Fshellops/labels.
  manifest__get() { case "$1" in org) echo "creature-workshop" ;; repo) echo "shellops" ;; esac; }
  CI_PROJECT_PATH="creature-workshop/operations/shellops"

  run __gitlab__project_path '{"owner":"creature-workshop","repo":"shellops"}'
  assert_success
  assert_output "creature-workshop/operations/shellops"
}

@test "__gitlab__project_path: a genuine owner/repo override still wins over CI_PROJECT_PATH" {
  # An owner/repo that does NOT match the manifest identity is a real
  # cross-repo override and must be honored ahead of CI_PROJECT_PATH.
  manifest__get() { case "$1" in org) echo "creature-workshop" ;; repo) echo "shellops" ;; esac; }
  CI_PROJECT_PATH="creature-workshop/operations/shellops"

  run __gitlab__project_path '{"owner":"other","repo":"thing"}'
  assert_success
  assert_output "other/thing"
}

@test "__gitlab__project_path: falls back to the git remote" {
  unset CI_PROJECT_PATH
  local repo
  repo="$(mktemp -d)"
  git -C "$repo" init -q
  git -C "$repo" remote add origin "git@forge.example.com:creature-workshop/operations/shellops.git"
  cd "$repo"

  run __gitlab__project_path '{}'
  assert_success
  assert_output "creature-workshop/operations/shellops"
  rm -rf "$repo"
}

@test "__gitlab__project_path_from_remote: parses https origin with embedded creds" {
  local repo
  repo="$(mktemp -d)"
  git -C "$repo" init -q
  git -C "$repo" remote add origin \
    "https://gitlab-ci-token:secret@forge.example.com/creature-workshop/operations/shellops.git"
  cd "$repo"

  run __gitlab__project_path_from_remote
  assert_success
  assert_output "creature-workshop/operations/shellops"
  rm -rf "$repo"
}

@test "__gitlab__project_path_from_remote: parses ssh origin with port" {
  local repo
  repo="$(mktemp -d)"
  git -C "$repo" init -q
  git -C "$repo" remote add origin \
    "ssh://git@forge.example.com:2222/creature-workshop/operations/shellops.git"
  cd "$repo"

  run __gitlab__project_path_from_remote
  assert_success
  assert_output "creature-workshop/operations/shellops"
  rm -rf "$repo"
}

@test "gitlab_get_raw_file: requests REST raw endpoint with URL-encoded path" {
  http_mock_enqueue 'file contents'

  local opts
  opts='{"owner":"kernelle","repo":"shellops","token":"x"}'

  run gitlab_get_raw_file "$opts" "shell/manifest.json"
  assert_success
  assert_output "file contents"

  run http_mock_request_log
  assert_output --partial "/api/v4/projects/kernelle%2Fshellops/repository/files/shell%2Fmanifest.json/raw?ref=HEAD"
}

@test "gitlab_current_user: asks the instance who the token is, and answers the username" {
  http_mock_enqueue '{"id":4,"username":"blizz","name":"Blizz"}'

  run gitlab_current_user '{"owner":"kernelle","repo":"shellops","token":"x"}'
  assert_success
  assert_output "blizz"

  run http_mock_request_log
  assert_output --partial "/api/v4/user"
  refute_output --partial "projects"
}

@test "gitlab_list_org_repos: paginates GraphQL and flattens to Forgejo-like shape" {
  http_mock_enqueue '{"data":{"group":{"projects":{"pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[{"id":"gid://gitlab/Project/1","name":"Shellops","fullPath":"kernelle/shellops","path":"shellops","archived":false,"webUrl":"https://gl/kernelle/shellops","sshUrlToRepo":"git@gl:kernelle/shellops.git","httpUrlToRepo":"https://gl/kernelle/shellops.git","description":"d"}]}}}}'

  local opts
  opts='{"org":"kernelle","token":"x"}'

  run gitlab_list_org_repos "$opts"
  assert_success

  local count name full_name archived
  count="$(count_at "$output")"
  name="$(text_at "$output" '.[0].name')"
  full_name="$(text_at "$output" '.[0].full_name')"
  archived="$(text_at "$output" '.[0].archived')"

  assert_equal "$count" "1"
  assert_equal "$name" "shellops"
  assert_equal "$full_name" "kernelle/shellops"
  assert_equal "$archived" "false"
}

@test "forge.api.sh: defaults to gitlab when SHELLOPS_FORGE is unset" {
  run env -u SHELLOPS_FORGE bash -euo pipefail <<EOF
export SHELLOPS_DIR="$SHELLOPS_DIR" PROJ="$PROJ"
source "\$SHELLOPS_DIR/.envrc"
import "\$SHELLOPS_DIR/lib/forge/api.sh"
forge__selected
EOF
  assert_success
  assert_output "gitlab"
}




@test "forge.api.sh: SHELLOPS_FORGE=gitlab selects GitLab, loaded at the first call" {
  run env SHELLOPS_FORGE=gitlab bash -euo pipefail <<EOF
export SHELLOPS_DIR="$SHELLOPS_DIR" PROJ="$PROJ"
source "\$SHELLOPS_DIR/.envrc"
import "\$SHELLOPS_DIR/lib/forge/api.sh"
forge__selected
echo "before: gitlab=\$(forge__adaptor_loaded gitlab) forgejo=\$(forge__adaptor_loaded forgejo)"
forge__mention jerrod >/dev/null
echo "after: gitlab=\$(forge__adaptor_loaded gitlab) forgejo=\$(forge__adaptor_loaded forgejo)"
EOF
  assert_success
  assert_line "gitlab"
  assert_line "before: gitlab=false forgejo=false"
  assert_line "after: gitlab=true forgejo=false"
}

@test "forge.api.sh: SHELLOPS_FORGE=forgejo selects Forgejo, loaded at the first call" {
  run env SHELLOPS_FORGE=forgejo bash -euo pipefail <<EOF
export SHELLOPS_DIR="$SHELLOPS_DIR" PROJ="$PROJ"
source "\$SHELLOPS_DIR/.envrc"
import "\$SHELLOPS_DIR/lib/forge/api.sh"
forge__selected
forge__mention jerrod >/dev/null
echo "after: gitlab=\$(forge__adaptor_loaded gitlab) forgejo=\$(forge__adaptor_loaded forgejo)"
EOF
  assert_success
  assert_line "forgejo"
  assert_line "after: gitlab=false forgejo=true"
}

@test "forge.api.sh: an unknown SHELLOPS_FORGE fails at the first call, not at import" {
  run env SHELLOPS_FORGE=bogus bash <<EOF
set -uo pipefail
export SHELLOPS_DIR="$SHELLOPS_DIR" PROJ="$PROJ"
source "\$SHELLOPS_DIR/.envrc"
import "\$SHELLOPS_DIR/lib/forge/api.sh" && echo imported
forge__mention jerrod
EOF
  assert_failure
  assert_line "imported"
  assert_output --partial "Unknown forge 'bogus'"
}

@test "gitlab_merged_reviews_since: flattens nodes to {iid,merged_at,labels}" {
  export FORGE_ADMIN_TOKEN="x"
  export CI_PROJECT_PATH="group/sub/repo"

  http_mock_enqueue '{"data":{"project":{"mergeRequests":{"pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[{"iid":"42","mergedAt":"2026-02-01T00:00:00Z","labels":{"nodes":[{"title":"type/feature"},{"title":"area/cli"}]}}]}}}}'

  run gitlab_merged_reviews_since "2026-01-01T00:00:00Z" "main"
  assert_success

  local iid labels merged_at
  iid="$(text_at "$output" '.[0].iid')"
  merged_at="$(text_at "$output" '.[0].merged_at')"
  labels="$(text_at "$output" '.[0].labels')"
  assert_equal "$iid" "42"
  assert_equal "$merged_at" "2026-02-01T00:00:00Z"
  assert_equal "$(json_of "$labels")" '["type/feature","area/cli"]'

  run http_mock_request_log
  assert_output --partial "/api/graphql"
}

@test "gitlab_merged_reviews_since: filters out MRs merged before since" {
  export FORGE_ADMIN_TOKEN="x"
  export CI_PROJECT_PATH="group/sub/repo"

  # GitLab's updatedAfter over-includes (it filters updated_at), so the server
  # can return an MR merged before the anchor. The client-side mergedAt filter
  # must drop it.
  http_mock_enqueue '{"data":{"project":{"mergeRequests":{"pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[{"iid":"42","mergedAt":"2026-02-01T00:00:00Z","labels":{"nodes":[{"title":"type/feature"}]}},{"iid":"7","mergedAt":"2025-12-01T00:00:00Z","labels":{"nodes":[{"title":"type/fix"}]}}]}}}}'

  run gitlab_merged_reviews_since "2026-01-01T00:00:00Z" "main"
  assert_success

  local count iids
  count="$(count_at "$output")"
  iids="$(plucked "$output" .iid)"
  assert_equal "$count" "1"
  assert_equal "$(json_of "$iids")" '["42"]'
}

@test "gitlab_merged_reviews_since: paginates across two pages" {
  export FORGE_ADMIN_TOKEN="x"
  export CI_PROJECT_PATH="group/sub/repo"

  http_mock_enqueue '{"data":{"project":{"mergeRequests":{"pageInfo":{"hasNextPage":true,"endCursor":"CURSOR1"},"nodes":[{"iid":"1","mergedAt":"2026-02-01T00:00:00Z","labels":{"nodes":[{"title":"type/feature"}]}}]}}}}'
  http_mock_enqueue '{"data":{"project":{"mergeRequests":{"pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[{"iid":"2","mergedAt":"2026-02-02T00:00:00Z","labels":{"nodes":[{"title":"type/fix"}]}}]}}}}'

  run gitlab_merged_reviews_since "2026-01-01T00:00:00Z" "main"
  assert_success

  local count iids
  count="$(count_at "$output")"
  iids="$(plucked "$output" .iid)"
  assert_equal "$count" "2"
  assert_equal "$(json_of "$iids")" '["1","2"]'
}

@test "gitlab_merged_reviews_since: empty since selects every merged MR" {
  export FORGE_ADMIN_TOKEN="x"
  export CI_PROJECT_PATH="group/sub/repo"

  http_mock_enqueue '{"data":{"project":{"mergeRequests":{"pageInfo":{"hasNextPage":false,"endCursor":null},"nodes":[{"iid":"1","mergedAt":"2024-01-01T00:00:00Z","labels":{"nodes":[{"title":"type/feature"}]}}]}}}}'

  run gitlab_merged_reviews_since "" "main"
  assert_success

  local count
  count="$(count_at "$output")"
  assert_equal "$count" "1"
}

@test "gitlab_default_branch: returns CI_DEFAULT_BRANCH when set" {
  export CI_DEFAULT_BRANCH="release/2.x"

  run gitlab_default_branch
  assert_success
  assert_output "release/2.x"
}

@test "gitlab_default_branch: falls back to git when CI_DEFAULT_BRANCH is unset" {
  unset CI_DEFAULT_BRANCH
  git__default_branch() { echo "trunk"; }

  run gitlab_default_branch
  assert_success
  assert_output "trunk"
}

@test "gitlab_token_env: names the variable a token for GitLab arrives in" {
  run gitlab_token_env
  assert_success
  assert_output "GITLAB_TOKEN"
}

@test "gitlab_current_review: returns the iid on a merge-request pipeline" {
  export CI_MERGE_REQUEST_IID="42"

  run gitlab_current_review
  assert_success
  assert_output "42"
}

@test "gitlab_current_review: returns nothing on a branch pipeline" {
  unset CI_MERGE_REQUEST_IID

  run gitlab_current_review
  assert_success
  assert_output ""
}

@test "gitlab_current_review: names the MR even when it carries no labels" {
  export CI_MERGE_REQUEST_IID="42"
  unset CI_MERGE_REQUEST_LABELS

  run gitlab_current_review
  assert_success
  assert_output "42"
}

@test "gitlab_review_labels: splits CI_MERGE_REQUEST_LABELS" {
  export CI_MERGE_REQUEST_LABELS="type/fix,area/cli"

  # @unique sorts; labels are consumed as a set, so order carries no meaning.
  run gitlab_review_labels
  assert_success
  assert_struct '["area/cli","type/fix"]'
}

@test "gitlab_review_labels: an MR carrying no labels is an empty array, not a failure" {
  unset CI_MERGE_REQUEST_LABELS

  run gitlab_review_labels
  assert_success
  assert_struct "[]"
}

@test "gitlab_review_labels: de-duplicates repeated labels" {
  export CI_MERGE_REQUEST_LABELS="release/promote,type/fix,release/promote"

  run gitlab_review_labels
  assert_success
  assert_struct '["release/promote","type/fix"]'
}

@test "gitlab_reconcile_review_labels: PUTs add_labels and remove_labels as comma lists" {
  http_mock_enqueue '{"iid":7}'

  run gitlab_reconcile_review_labels '{"review_number":"7","token":"gl-xxx"}' '["role/platform"]' '["role/unknown","role/ktlo"]'
  assert_success

  run http_mock_request_log
  assert_output --partial "PUT"
  assert_output --partial "/merge_requests/7"

  run http_mock_body_log
  assert_output --partial '"add_labels":"role/platform"'
  assert_output --partial '"remove_labels":"role/unknown,role/ktlo"'
}

@test "gitlab_reconcile_review_labels: leaves an empty side out of the body" {
  http_mock_enqueue '{"iid":7}'

  run gitlab_reconcile_review_labels '{"review_number":"7","token":"gl-xxx"}' '["role/platform"]' '[]'
  assert_success

  run http_mock_body_log
  assert_output --partial '"add_labels":"role/platform"'
  refute_output --partial 'remove_labels'
}

@test "gitlab_reconcile_review_labels: sends nothing when both sides are empty" {
  run gitlab_reconcile_review_labels '{"review_number":"7","token":"gl-xxx"}' '[]' '[]'
  assert_success

  run http_mock_request_log
  assert_output ""
}

@test "gitlab_reconcile_review_labels: refuses a missing review_number" {
  run gitlab_reconcile_review_labels '{"token":"gl-xxx"}' '["role/platform"]' '[]'
  assert_failure
  assert_output --partial "missing review_number"
}

# A commit as the commits endpoint returns it, carrying pipeline status $1 or
# no pipeline at all when $1 is empty.
gitlab_commit_with_pipeline() {
  if [ -z "$1" ]; then
    printf '{"id":"abc","last_pipeline":null}'
  else
    printf '{"id":"abc","last_pipeline":{"id":7,"status":"%s","web_url":"https://gl/p/7"}}' "$1"
  fi
}

@test "gitlab_run_status: reads the commit under the project, with the SHA in the path" {
  http_mock_enqueue "$(gitlab_commit_with_pipeline success)"

  run --separate-stderr gitlab_run_status '{"owner":"g","repo":"r","sha":"abc","token":"t"}'
  assert_success

  run http_mock_request_log
  assert_output --partial "GET "
  assert_output --partial "/api/v4/projects/g%2Fr/repository/commits/abc"
}

@test "gitlab_run_status: a host in the options is the instance asked, in place of this run's own" {
  http_mock_enqueue "$(gitlab_commit_with_pipeline success)"

  run --separate-stderr gitlab_run_status '{"owner":"g","repo":"r","sha":"abc","token":"t","host":"https://gitlab.com"}'
  assert_success

  run http_mock_request_log
  assert_output --partial "https://gitlab.com/api/v4/projects/g%2Fr/repository/commits/abc"
}

@test "gitlab_run_status: a commit GitLab does not hold is not carried" {
  http_mock_enqueue_error 404 '{"message":"404 Commit Not Found"}'

  run --separate-stderr gitlab_run_status '{"owner":"g","repo":"r","sha":"abc","token":"t"}'
  assert_success
  assert_equal "$(json_of "$output")" '{"carried":false,"state":"","url":""}'
}

@test "gitlab_run_status: maps the latest pipeline's status onto the run state" {
  http_mock_enqueue "$(gitlab_commit_with_pipeline success)"
  http_mock_enqueue "$(gitlab_commit_with_pipeline failed)"
  http_mock_enqueue "$(gitlab_commit_with_pipeline canceled)"
  http_mock_enqueue "$(gitlab_commit_with_pipeline running)"
  http_mock_enqueue "$(gitlab_commit_with_pipeline manual)"
  http_mock_enqueue "$(gitlab_commit_with_pipeline skipped)"
  http_mock_enqueue "$(gitlab_commit_with_pipeline "")"

  local opts='{"owner":"g","repo":"r","sha":"abc","token":"t"}'
  local states
  states="$(for _ in 1 2 3 4 5 6 7; do text_at "$(gitlab_run_status "$opts")" .state; done | paste -sd,)"
  assert_equal "$states" "success,failure,failure,pending,pending,none,none"
}

@test "gitlab_run_status: the pipeline's page is the run's url" {
  http_mock_enqueue "$(gitlab_commit_with_pipeline failed)"

  run --separate-stderr gitlab_run_status '{"owner":"g","repo":"r","sha":"abc","token":"t"}'
  assert_success
  assert_equal "$(json_of "$output")" '{"carried":true,"state":"failure","url":"https://gl/p/7"}'
}

@test "gitlab_review_for_branch: the open merge request from a branch, its pipeline and which jobs kept an archive" {
  http_mock_enqueue '{"data":{"project":{"mergeRequests":{"nodes":[{"iid":"12","targetBranch":"main","headPipeline":{"id":"gid://gitlab/Ci::Pipeline/3092","status":"FAILED","jobs":{"nodes":[{"id":"gid://gitlab/Ci::Build/20359","name":"shellops/shell/test","status":"FAILED","artifacts":{"nodes":[{"fileType":"ARCHIVE"},{"fileType":"METADATA"}]}},{"id":"gid://gitlab/Ci::Build/20349","name":"shellops/shell/lint","status":"SUCCESS","artifacts":{"nodes":[{"fileType":"TRACE"}]}}]}}}]}}}}'

  local opts='{"owner":"kernelle","repo":"shellops","branch":"feat/lower","token":"gl-xxx"}'

  run gitlab_review_for_branch "$opts"
  assert_success
  assert_struct '{"iid":"12","base":"main","pipeline":{"id":"3092","status":"FAILED"},"jobs":[{"id":"20359","name":"shellops/shell/test","status":"FAILED","archive":true},{"id":"20349","name":"shellops/shell/lint","status":"SUCCESS","archive":false}]}'

  local body
  body="$(http_mock_body_log | head -n1)"
  assert_equal "$(text_at "$body" .variables.branch)" "feat/lower"
}

@test "gitlab_review_for_branch: a merge request with no pipeline yet has a null pipeline and no jobs" {
  http_mock_enqueue '{"data":{"project":{"mergeRequests":{"nodes":[{"iid":"12","targetBranch":"main","headPipeline":null}]}}}}'

  run gitlab_review_for_branch '{"owner":"a","repo":"b","branch":"feat/lower","token":"gl-xxx"}'
  assert_success
  assert_struct '{"iid":"12","base":"main","pipeline":null,"jobs":[]}'
}

@test "gitlab_review_for_branch: a branch with no open merge request is a failure" {
  http_mock_enqueue '{"data":{"project":{"mergeRequests":{"nodes":[]}}}}'

  run gitlab_review_for_branch '{"owner":"a","repo":"b","branch":"feat/none","token":"gl-xxx"}'
  assert_failure
  assert_output --partial "No open GitLab merge request from branch 'feat/none'"
}

@test "gitlab_review_for_branch: requires a branch" {
  run gitlab_review_for_branch '{"owner":"a","repo":"b","token":"gl-xxx"}'
  assert_failure
  assert_output --partial "missing branch"
}

@test "gitlab_review_pipeline: a merge request by number, its pipeline and which jobs kept an archive" {
  http_mock_enqueue '{"data":{"project":{"mergeRequest":{"iid":"12","targetBranch":"main","headPipeline":{"id":"gid://gitlab/Ci::Pipeline/3092","status":"SUCCESS","jobs":{"nodes":[{"id":"gid://gitlab/Ci::Build/20359","name":"shellops/testing/impacted","status":"SUCCESS","artifacts":{"nodes":[{"fileType":"ARCHIVE"},{"fileType":"METADATA"}]}},{"id":"gid://gitlab/Ci::Build/20349","name":"shellops/shell/lint","status":"SUCCESS","artifacts":{"nodes":[{"fileType":"TRACE"}]}}]}}}}}}'

  run gitlab_review_pipeline '{"owner":"kernelle","repo":"shellops","review_number":"12","token":"gl-xxx"}'
  assert_success
  assert_struct '{"iid":"12","base":"main","pipeline":{"id":"3092","status":"SUCCESS"},"jobs":[{"id":"20359","name":"shellops/testing/impacted","status":"SUCCESS","archive":true},{"id":"20349","name":"shellops/shell/lint","status":"SUCCESS","archive":false}]}'

  local body
  body="$(http_mock_body_log | head -n1)"
  assert_equal "$(text_at "$body" .variables.iid)" "12"
}

@test "gitlab_review_pipeline: a number no merge request carries is a failure" {
  http_mock_enqueue '{"data":{"project":{"mergeRequest":null}}}'

  run gitlab_review_pipeline '{"owner":"a","repo":"b","review_number":"99","token":"gl-xxx"}'
  assert_failure
  assert_output --partial "GitLab merge request !99 not found"
}

@test "gitlab_review_pipeline: requires a review number" {
  run gitlab_review_pipeline '{"owner":"a","repo":"b","token":"gl-xxx"}'
  assert_failure
  assert_output --partial "missing review_number"
}

@test "gitlab_download_job_artifacts: fetches the job's archive from the REST endpoint with the token" {
  # The download helper, stubbed to print what it was asked for.
  http__download() { printf 'DOWNLOAD %s -> %s auth=%s\n' "$1" "$2" "$(text_at "$3" .auth)"; }

  run gitlab_download_job_artifacts '{"owner":"kernelle","repo":"shellops","job_id":"20359","token":"gl-xxx"}' "$BATS_TEST_TMPDIR/20359.zip"
  assert_success
  assert_output "DOWNLOAD $(gitlab_api_base)/api/v4/projects/kernelle%2Fshellops/jobs/20359/artifacts -> $BATS_TEST_TMPDIR/20359.zip auth=Bearer gl-xxx"
}

@test "gitlab_download_job_artifacts: requires a job id" {
  run gitlab_download_job_artifacts '{"owner":"a","repo":"b","token":"gl-xxx"}' "$BATS_TEST_TMPDIR/x.zip"
  assert_failure
  assert_output --partial "missing job_id"
}

@test "forge__new_commit_status_options: carries the keys a status is recorded from" {
  local keys
  keys="$(key_names "$(forge__new_commit_status_options)")"
  assert_equal "$keys" "description,forge,name,owner,repo,sha,state,token,url"
}

@test "forge__base__commit_status_body: spells a failed run the backend's way and links the run" {
  run forge__base__commit_status_body '{"name":"forgejo/site","state":"failure","url":"https://forgejo/runs/469","description":"forgejo failed."}' '{"failure":"failed","none":"skipped"}' '.name'
  assert_success
  assert_equal "$(json_of "$output")" '{"state":"failed","name":"forgejo/site","target_url":"https://forgejo/runs/469","description":"forgejo failed."}'
}

@test "forge__base__commit_status_body: names a status under the key the backend uses" {
  run forge__base__commit_status_body '{"name":"forgejo/site","state":"success","url":"","description":""}' '{"failure":"failure","none":"error"}' '.context'
  assert_success
  assert_equal "$(json_of "$output")" '{"state":"success","context":"forgejo/site"}'
}

@test "forge__base__commit_status_body: spells a commit the backend ran nothing on its own way" {
  run forge__base__commit_status_body '{"name":"forgejo/site","state":"none","url":"","description":"forgejo has no run."}' '{"failure":"failed","none":"skipped"}' '.name'
  assert_success
  assert_equal "$(json_of "$output")" '{"state":"skipped","name":"forgejo/site","description":"forgejo has no run."}'
}

@test "forge__base__commit_status_body: an outcome no run reached is refused by name" {
  run forge__base__commit_status_body '{"name":"forgejo/site","state":"pending","url":"","description":""}' '{"failure":"failed","none":"skipped"}' '.name'
  assert_failure
  assert_output --partial "not one that is 'pending'"
}

@test "gitlab_create_commit_status: POSTs the status to the commit's statuses endpoint" {
  http_mock_enqueue '{"id":1,"name":"forgejo/site","status":"failed"}'

  run gitlab_create_commit_status '{"owner":"kernelle","repo":"shellops","sha":"abc123","name":"forgejo/site","state":"failure","url":"https://forgejo/runs/469","description":"forgejo failed.","token":"gl-xxx"}'
  assert_success

  run http_mock_request_log
  assert_output --partial "POST"
  assert_output --partial "/api/v4/projects/kernelle%2Fshellops/statuses/abc123"
}

@test "gitlab_create_commit_status: records a commit GitLab ran nothing on as skipped" {
  http_mock_enqueue '{"id":1,"name":"forgejo/site","status":"skipped"}'

  run gitlab_create_commit_status '{"owner":"kernelle","repo":"shellops","sha":"abc123","name":"forgejo/site","state":"none","url":"","description":"forgejo has no run.","token":"gl-xxx"}'
  assert_success

  run http_mock_body_log
  assert_struct '{"state":"skipped","name":"forgejo/site","description":"forgejo has no run."}'
}

@test "gitlab_create_commit_status: requires a sha" {
  run gitlab_create_commit_status '{"owner":"a","repo":"b","state":"success","token":"gl-xxx"}'
  assert_failure
  assert_output --partial "Missing sha"
}

@test "gitlab_create_commit_status: requires a token" {
  run gitlab_create_commit_status '{"owner":"a","repo":"b","sha":"abc123","state":"success"}'
  assert_failure
  assert_output --partial "No authorization token set"
}

@test "gitlab_current_run: reads the pipeline, commit, and merge request off the environment, landing under the mark" {
  CI_PIPELINE_ID=4250 CI_COMMIT_SHA=abc123 CI_COMMIT_REF_NAME=feat/x \
  CI_MERGE_REQUEST_REF_PATH=refs/merge-requests/398/head CI_MERGE_REQUEST_IID=398 \
  CI_MERGE_REQUEST_DIFF_BASE_SHA=base1 CI_MERGE_REQUEST_LABELS="type/fix,scheduler/next-merge,area/cli" \
    run gitlab_current_run '{}'
  assert_success

  assert_equal "$(text_at "$output" .pipeline_id)" "4250"
  assert_equal "$(text_at "$output" .sha)" "abc123"
  assert_equal "$(text_at "$output" .ref)" "refs/merge-requests/398/head"
  assert_equal "$(text_at "$output" .review_number)" "398"
  assert_equal "$(text_at "$output" .base_sha)" "base1"
  assert_equal "$(text_at "$output" .landing)" "true"
}

@test "gitlab_current_run: a branch pipeline is listed under its branch, with no merge request and not landing" {
  # shellcheck disable=SC2016  # the $-expressions are for the child shell
  CI_PIPELINE_ID=4254 CI_COMMIT_SHA=def456 CI_COMMIT_REF_NAME=main \
    run env -u CI_MERGE_REQUEST_REF_PATH -u CI_MERGE_REQUEST_IID -u CI_MERGE_REQUEST_DIFF_BASE_SHA -u CI_MERGE_REQUEST_LABELS \
      bash -c 'source "$SHELLOPS_DIR/.envrc"; import "$SHELLOPS_DIR/lib/gitlab/api.sh"; gitlab_current_run "{}"'
  assert_success

  assert_equal "$(text_at "$output" .ref)" "main"
  assert_equal "$(text_at "$output" .review_number)" ""
  assert_equal "$(text_at "$output" .landing)" "false"
}

@test "gitlab_current_run: a merge-request pipeline without the mark is not landing, whatever else it carries" {
  CI_PIPELINE_ID=4251 CI_COMMIT_SHA=abc123 CI_COMMIT_REF_NAME=feat/x \
  CI_MERGE_REQUEST_REF_PATH=refs/merge-requests/398/head CI_MERGE_REQUEST_IID=398 \
  CI_MERGE_REQUEST_DIFF_BASE_SHA=base1 CI_MERGE_REQUEST_LABELS="type/fix,area/cli" \
    run gitlab_current_run '{}'
  assert_success
  assert_equal "$(text_at "$output" .landing)" "false"
}

@test "gitlab_current_run: the mark is the whole label, so a label that merely starts with it does not count" {
  CI_PIPELINE_ID=4252 CI_COMMIT_SHA=abc123 CI_COMMIT_REF_NAME=feat/x \
  CI_MERGE_REQUEST_REF_PATH=refs/merge-requests/398/head CI_MERGE_REQUEST_IID=398 \
  CI_MERGE_REQUEST_DIFF_BASE_SHA=base1 CI_MERGE_REQUEST_LABELS="scheduler/next-merge-pad" \
    run gitlab_current_run '{}'
  assert_success
  assert_equal "$(text_at "$output" .landing)" "false"
}

@test "gitlab_branch_head: reads the head commit off the branch endpoint, branch name encoded" {
  http_mock_enqueue '{"name":"release/1.x","commit":{"id":"0851af33094e"}}'

  run gitlab_branch_head '{"owner":"kernelle","repo":"shellops","token":"x"}' "release/1.x"
  assert_success
  assert_output "0851af33094e"

  run http_mock_request_log
  assert_output --partial "GET"
  assert_output --partial "/api/v4/projects/kernelle%2Fshellops/repository/branches/release%2F1.x"
}

@test "gitlab_branch_head: refuses a missing branch" {
  run gitlab_branch_head '{"owner":"a","repo":"b","token":"x"}' ""
  assert_failure
  assert_output --partial "missing branch"
}

@test "gitlab_running_runs: lists the running pipelines on a ref at a commit, oldest first, by id" {
  http_mock_enqueue '[{"id":4248,"sha":"1f447d08","ref":"refs/merge-requests/398/head","status":"running","created_at":"2026-09-15T21:37:27.969Z"},{"id":4250,"sha":"1f447d08","ref":"refs/merge-requests/398/head","status":"running","created_at":"2026-09-15T21:37:28.794Z"}]'

  run gitlab_running_runs '{"owner":"kernelle","repo":"shellops","token":"x"}' "refs/merge-requests/398/head" "1f447d08"
  assert_success
  assert_equal "$(json_of "$output")" '[{"id":"4248"},{"id":"4250"}]'

  run http_mock_request_log
  assert_output --partial "/api/v4/projects/kernelle%2Fshellops/pipelines?"
  assert_output --partial "ref=refs%2Fmerge-requests%2F398%2Fhead"
  assert_output --partial "sha=1f447d08"
  assert_output --partial "status=running"
  assert_output --partial "order_by=id"
  assert_output --partial "sort=asc"
}

@test "gitlab_running_runs: refuses a missing ref or sha" {
  run gitlab_running_runs '{"owner":"a","repo":"b","token":"x"}' "" "abc"
  assert_failure
  assert_output --partial "missing ref or sha"
}

@test "gitlab_cancel_run: posts to the pipeline's cancel endpoint and prints nothing" {
  http_mock_enqueue '{"id":4250,"status":"canceled"}'

  run gitlab_cancel_run '{"owner":"kernelle","repo":"shellops","token":"x"}' 4250
  assert_success
  assert_output ""

  run http_mock_request_log
  assert_output --partial "POST"
  assert_output --partial "/api/v4/projects/kernelle%2Fshellops/pipelines/4250/cancel"
}

@test "gitlab_cancel_run: refuses a missing pipeline_id" {
  run gitlab_cancel_run '{"owner":"a","repo":"b","token":"x"}' ""
  assert_failure
  assert_output --partial "missing pipeline_id"
}

# A merge request as the merge requests endpoint returns one: <iid> merged
# at <merge_commit_sha>, its head <sha>, and a head pipeline in <status>
# (none when empty).
gitlab_merged_review() {
  if [ -z "$4" ]; then
    printf '{"iid":%s,"sha":"%s","merge_commit_sha":"%s","head_pipeline":null}' "$1" "$3" "$2"
  else
    printf '{"iid":%s,"sha":"%s","merge_commit_sha":"%s","head_pipeline":{"id":7,"sha":"%s","status":"%s"}}' "$1" "$3" "$2" "$3" "$4"
  fi
}

@test "gitlab_landing_at: the merge request whose merge commit the sha is, its head, GitLab's ref for it, and the run on it" {
  http_mock_enqueue "[$(gitlab_merged_review 11 aaa h11 success),$(gitlab_merged_review 12 mmm h12 success)]"
  http_mock_enqueue "$(gitlab_merged_review 12 mmm h12 success)"

  run --separate-stderr gitlab_landing_at '{"owner":"g","repo":"r","sha":"mmm","token":"t"}'
  assert_success
  assert_equal "$(json_of "$output")" '{"iid":12,"head":"h12","head_ref":"refs/merge-requests/12/head","run":{"sha":"h12","state":"success"}}'

  run http_mock_request_log
  assert_output --partial "/api/v4/projects/g%2Fr/repository/commits/mmm/merge_requests"
  assert_output --partial "/api/v4/projects/g%2Fr/merge_requests/12"
}

@test "gitlab_landing_at: null when the sha is no merge request's merge commit, and nothing more is asked" {
  http_mock_enqueue "[$(gitlab_merged_review 11 aaa h11 success)]"

  run --separate-stderr gitlab_landing_at '{"owner":"g","repo":"r","sha":"mmm","token":"t"}'
  assert_success
  assert_output "null"
  assert_equal "$(http_mock_request_log | wc -l | tr -d ' ')" 1
}

@test "gitlab_landing_at: a head with no pipeline, or one that did not pass, reads as the run state the contract names" {
  http_mock_enqueue "[$(gitlab_merged_review 12 mmm h12 "")]"
  http_mock_enqueue "$(gitlab_merged_review 12 mmm h12 "")"
  run --separate-stderr gitlab_landing_at '{"owner":"g","repo":"r","sha":"mmm","token":"t"}'
  assert_success
  assert_equal "$(json_at "$output" .run)" '{"sha":"","state":"none"}'

  http_mock_enqueue "[$(gitlab_merged_review 12 mmm h12 canceled)]"
  http_mock_enqueue "$(gitlab_merged_review 12 mmm h12 canceled)"
  run --separate-stderr gitlab_landing_at '{"owner":"g","repo":"r","sha":"mmm","token":"t"}'
  assert_equal "$(text_at "$output" .run.state)" failure
}

@test "gitlab_landing_at: a forge that cannot be asked fails" {
  http_mock_enqueue_error 500 '{"message":"down"}'

  run --separate-stderr gitlab_landing_at '{"owner":"g","repo":"r","sha":"mmm","token":"t"}'
  assert_failure
}

@test "gitlab_release_url: the page of the release of a tag, under the owner and repo given" {
  run printing gitlab_release_url '{"owner":"org/sub","repo":"tool","tag":"1.2.0"}'
  assert_success
  assert_output --partial "/org/sub/tool/-/releases/1.2.0"
}
