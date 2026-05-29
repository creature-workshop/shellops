#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031

setup() {
  load helpers/json_setup.bash

  # Isolate from the GitLab CI job environment, which sets these and
  # would otherwise change auth-push routing mid-test.
  unset BLIZZ_SSH_KEY BLIZZ_TOKEN BLIZZ_PR_TOKEN CI_JOB_TOKEN \
    CI_SERVER_SHELL_SSH_HOST CI_SERVER_SHELL_SSH_PORT CI_PROJECT_PATH

  MOCK_BIN="$(mktemp -d)"
  REPO_DIR="$(mktemp -d)"

  git -C "$REPO_DIR" init -q
  git -C "$REPO_DIR" -c user.name=test -c user.email=test@test commit --allow-empty -m "init" -q
  git -C "$REPO_DIR" remote add origin "https://placeholder.example.com/org/repo.git"

  # Stubs for SSH tooling — record calls instead of doing real work.
  # ssh-keyscan output is redirected into known_hosts by auth-ssh, so we
  # echo the args there to allow assertions on host/port.
  cat > "$MOCK_BIN/ssh-keyscan" <<'SH'
#!/usr/bin/env bash
echo "# keyscan-args: $*"
SH

  cat > "$MOCK_BIN/ssh-agent" <<'SH'
#!/usr/bin/env bash
echo "SSH_AUTH_SOCK=/tmp/fake-agent.sock; export SSH_AUTH_SOCK;"
echo "SSH_AGENT_PID=99999; export SSH_AGENT_PID;"
SH

  cat > "$MOCK_BIN/ssh-add" <<'SH'
#!/usr/bin/env bash
echo "ssh-add-args: $*"
if [[ "$1" == "-" ]]; then
  echo "ssh-add-stdin: $(cat)"
fi
SH

  chmod +x "$MOCK_BIN"/*
}

teardown() {
  rm -rf "$MOCK_BIN" "$REPO_DIR"
}

# ======================================================================
# actions/git/auth-ssh
# ======================================================================

@test "auth-ssh: fails when BLIZZ_SSH_KEY is not set" {
  unset BLIZZ_SSH_KEY
  git -C "$REPO_DIR" remote set-url origin "ssh://git@forge.example.com/org/repo.git"

  run env -C "$REPO_DIR" PATH="$MOCK_BIN:$PATH" \
    bash "$SHELLOPS_DIR/actions/git/auth-ssh"
  assert_failure
  assert_output --partial "BLIZZ_SSH_KEY is not set"
}

@test "auth-ssh: fails when origin is not SSH" {
  git -C "$REPO_DIR" remote set-url origin "https://forge.example.com/org/repo.git"
  export BLIZZ_SSH_KEY="-----BEGIN OPENSSH PRIVATE KEY-----fake-----END OPENSSH PRIVATE KEY-----"

  run env -C "$REPO_DIR" PATH="$MOCK_BIN:$PATH" \
    bash "$SHELLOPS_DIR/actions/git/auth-ssh"
  assert_failure
  assert_output --partial "origin is not an SSH URL"
}

@test "auth-ssh: extracts host from ssh:// URL" {
  git -C "$REPO_DIR" remote set-url origin "ssh://git@forge.example.com/org/repo.git"
  export BLIZZ_SSH_KEY="-----BEGIN OPENSSH PRIVATE KEY-----fake-----END OPENSSH PRIVATE KEY-----"

  run env -C "$REPO_DIR" PATH="$MOCK_BIN:$PATH" HOME="$REPO_DIR" \
    bash "$SHELLOPS_DIR/actions/git/auth-ssh"
  assert_success
  # ssh-keyscan should have been called against the host on default port
  assert [ -f "$REPO_DIR/.ssh/known_hosts" ]
  run cat "$REPO_DIR/.ssh/known_hosts"
  assert_output --partial "keyscan-args: -H -p 22 forge.example.com"
}

@test "auth-ssh: extracts host and port from ssh:// URL with port" {
  git -C "$REPO_DIR" remote set-url origin "ssh://git@forge.example.com:2222/org/repo.git"
  export BLIZZ_SSH_KEY="-----BEGIN OPENSSH PRIVATE KEY-----fake-----END OPENSSH PRIVATE KEY-----"

  run env -C "$REPO_DIR" PATH="$MOCK_BIN:$PATH" HOME="$REPO_DIR" \
    bash "$SHELLOPS_DIR/actions/git/auth-ssh"
  assert_success
  run cat "$REPO_DIR/.ssh/known_hosts"
  assert_output --partial "keyscan-args: -H -p 2222 forge.example.com"
}

@test "auth-ssh: extracts host from git@ URL" {
  git -C "$REPO_DIR" remote set-url origin "git@forge.example.com:org/repo.git"
  export BLIZZ_SSH_KEY="-----BEGIN OPENSSH PRIVATE KEY-----fake-----END OPENSSH PRIVATE KEY-----"

  run env -C "$REPO_DIR" PATH="$MOCK_BIN:$PATH" HOME="$REPO_DIR" \
    bash "$SHELLOPS_DIR/actions/git/auth-ssh"
  assert_success
  assert [ -f "$REPO_DIR/.ssh/known_hosts" ]
}

@test "auth-ssh: loads key from file path" {
  local keyfile="$REPO_DIR/blizz.key"
  echo "-----BEGIN OPENSSH PRIVATE KEY-----file-content-----END OPENSSH PRIVATE KEY-----" > "$keyfile"

  git -C "$REPO_DIR" remote set-url origin "ssh://git@forge.example.com/org/repo.git"
  export BLIZZ_SSH_KEY="$keyfile"

  run env -C "$REPO_DIR" PATH="$MOCK_BIN:$PATH" HOME="$REPO_DIR" \
    bash "$SHELLOPS_DIR/actions/git/auth-ssh"
  assert_success
  assert_output --partial "ssh-add-args: $keyfile"
}

@test "auth-ssh: loads inline PEM key via stdin" {
  git -C "$REPO_DIR" remote set-url origin "ssh://git@forge.example.com/org/repo.git"
  export BLIZZ_SSH_KEY="-----BEGIN OPENSSH PRIVATE KEY-----inline-pem-----END OPENSSH PRIVATE KEY-----"

  run env -C "$REPO_DIR" PATH="$MOCK_BIN:$PATH" HOME="$REPO_DIR" \
    bash "$SHELLOPS_DIR/actions/git/auth-ssh"
  assert_success
  assert_output --partial "ssh-add-args: -"
  assert_output --partial "ssh-add-stdin: -----BEGIN OPENSSH PRIVATE KEY-----inline-pem-----END OPENSSH PRIVATE KEY-----"
}

@test "auth-ssh: decodes base64-encoded key" {
  local raw_key="-----BEGIN OPENSSH PRIVATE KEY-----b64test-----END OPENSSH PRIVATE KEY-----"
  local b64_key
  b64_key="$(echo -n "$raw_key" | base64 -w0)"

  git -C "$REPO_DIR" remote set-url origin "ssh://git@forge.example.com/org/repo.git"
  export BLIZZ_SSH_KEY="$b64_key"

  run env -C "$REPO_DIR" PATH="$MOCK_BIN:$PATH" HOME="$REPO_DIR" \
    bash "$SHELLOPS_DIR/actions/git/auth-ssh"
  assert_success
  assert_output --partial "ssh-add-args: -"
  assert_output --partial "ssh-add-stdin: $raw_key"
}

# ======================================================================
# actions/git/auth-push
# ======================================================================

@test "auth-push: routes SSH origin to auth-ssh" {
  git -C "$REPO_DIR" remote set-url origin "ssh://git@forge.example.com/org/repo.git"

  # Stub auth-ssh to just log that it was called
  cat > "$MOCK_BIN/auth-ssh" <<'SH'
#!/usr/bin/env bash
echo "auth-ssh called"
SH
  chmod +x "$MOCK_BIN/auth-ssh"

  # Point auth-push at our stub directory
  local auth_push="$REPO_DIR/auth-push"
  sed "s|action_dir=.*|action_dir=\"$MOCK_BIN\"|" \
    "$SHELLOPS_DIR/actions/git/auth-push" > "$auth_push"
  chmod +x "$auth_push"

  run env -C "$REPO_DIR" bash "$auth_push"
  assert_success
  assert_output "auth-ssh called"
}

@test "auth-push: routes git@ origin to auth-ssh" {
  git -C "$REPO_DIR" remote set-url origin "git@forge.example.com:org/repo.git"

  cat > "$MOCK_BIN/auth-ssh" <<'SH'
#!/usr/bin/env bash
echo "auth-ssh called"
SH
  chmod +x "$MOCK_BIN/auth-ssh"

  local auth_push="$REPO_DIR/auth-push"
  sed "s|action_dir=.*|action_dir=\"$MOCK_BIN\"|" \
    "$SHELLOPS_DIR/actions/git/auth-push" > "$auth_push"
  chmod +x "$auth_push"

  run env -C "$REPO_DIR" bash "$auth_push"
  assert_success
  assert_output "auth-ssh called"
}

@test "auth-push: rewrites HTTPS origin to SSH when BLIZZ_SSH_KEY is set" {
  git -C "$REPO_DIR" remote set-url origin \
    "https://gitlab-ci-token:job-tok@forge.example.com/org/repo.git"
  export BLIZZ_SSH_KEY="-----BEGIN OPENSSH PRIVATE KEY-----k-----END OPENSSH PRIVATE KEY-----"
  export CI_SERVER_SHELL_SSH_HOST="forge.example.com"
  export CI_SERVER_SHELL_SSH_PORT="2223"
  export CI_PROJECT_PATH="org/repo"

  # Stub auth-ssh to report the (rewritten) origin it would act on.
  cat > "$MOCK_BIN/auth-ssh" <<'SH'
#!/usr/bin/env bash
echo "auth-ssh origin: $(git remote get-url origin)"
SH
  chmod +x "$MOCK_BIN/auth-ssh"

  local auth_push="$REPO_DIR/auth-push"
  sed "s|action_dir=.*|action_dir=\"$MOCK_BIN\"|" \
    "$SHELLOPS_DIR/actions/git/auth-push" > "$auth_push"
  chmod +x "$auth_push"

  run env -C "$REPO_DIR" bash "$auth_push"
  assert_success
  assert_output "auth-ssh origin: ssh://git@forge.example.com:2223/org/repo.git"
}

@test "auth-push: SSH rewrite fails without CI_SERVER_SHELL_SSH_HOST" {
  git -C "$REPO_DIR" remote set-url origin \
    "https://gitlab-ci-token:job-tok@forge.example.com/org/repo.git"
  export BLIZZ_SSH_KEY="-----BEGIN OPENSSH PRIVATE KEY-----k-----END OPENSSH PRIVATE KEY-----"
  unset CI_SERVER_SHELL_SSH_HOST
  export CI_PROJECT_PATH="org/repo"

  local auth_push="$REPO_DIR/auth-push"
  sed "s|action_dir=.*|action_dir=\"$MOCK_BIN\"|" \
    "$SHELLOPS_DIR/actions/git/auth-push" > "$auth_push"
  chmod +x "$auth_push"

  run env -C "$REPO_DIR" bash "$auth_push"
  assert_failure
  assert_output --partial "CI_SERVER_SHELL_SSH_HOST"
}

@test "auth-push: routes HTTPS origin to auth with BLIZZ_TOKEN" {
  git -C "$REPO_DIR" remote set-url origin "https://forge.example.com/org/repo.git"
  export BLIZZ_TOKEN="test-token-123"

  cat > "$MOCK_BIN/auth" <<'SH'
#!/usr/bin/env bash
echo "auth called: user=$1 token=$2"
SH
  chmod +x "$MOCK_BIN/auth"

  local auth_push="$REPO_DIR/auth-push"
  sed "s|action_dir=.*|action_dir=\"$MOCK_BIN\"|" \
    "$SHELLOPS_DIR/actions/git/auth-push" > "$auth_push"
  chmod +x "$auth_push"

  run env -C "$REPO_DIR" bash "$auth_push"
  assert_success
  assert_output "auth called: user=blizz token=test-token-123"
}

@test "auth-push: falls back to CI_JOB_TOKEN for HTTPS" {
  git -C "$REPO_DIR" remote set-url origin "https://forge.example.com/org/repo.git"
  unset BLIZZ_TOKEN
  export CI_JOB_TOKEN="job-token-456"

  cat > "$MOCK_BIN/auth" <<'SH'
#!/usr/bin/env bash
echo "auth called: user=$1 token=$2"
SH
  chmod +x "$MOCK_BIN/auth"

  local auth_push="$REPO_DIR/auth-push"
  sed "s|action_dir=.*|action_dir=\"$MOCK_BIN\"|" \
    "$SHELLOPS_DIR/actions/git/auth-push" > "$auth_push"
  chmod +x "$auth_push"

  run env -C "$REPO_DIR" bash "$auth_push"
  assert_success
  assert_output "auth called: user=gitlab-ci-token token=job-token-456"
}

@test "auth-push: fails for HTTPS with no tokens" {
  git -C "$REPO_DIR" remote set-url origin "https://forge.example.com/org/repo.git"
  unset BLIZZ_TOKEN CI_JOB_TOKEN

  local auth_push="$REPO_DIR/auth-push"
  sed "s|action_dir=.*|action_dir=\"$MOCK_BIN\"|" \
    "$SHELLOPS_DIR/actions/git/auth-push" > "$auth_push"
  chmod +x "$auth_push"

  run env -C "$REPO_DIR" bash "$auth_push"
  assert_failure
  assert_output --partial "No git push credentials available"
}

@test "auth-push: fails for unsupported scheme" {
  git -C "$REPO_DIR" remote set-url origin "ftp://forge.example.com/org/repo.git"

  local auth_push="$REPO_DIR/auth-push"
  sed "s|action_dir=.*|action_dir=\"$MOCK_BIN\"|" \
    "$SHELLOPS_DIR/actions/git/auth-push" > "$auth_push"
  chmod +x "$auth_push"

  run env -C "$REPO_DIR" bash "$auth_push"
  assert_failure
  assert_output --partial "Unsupported origin URL scheme"
}

# ======================================================================
# actions/git/auth
# ======================================================================

@test "auth: injects credentials into a clean HTTPS origin" {
  git -C "$REPO_DIR" remote set-url origin "https://forge.example.com/org/repo.git"

  run env -C "$REPO_DIR" bash "$SHELLOPS_DIR/actions/git/auth" "blizz" "tok123"
  assert_success

  run git -C "$REPO_DIR" remote get-url origin
  assert_output "https://blizz:tok123@forge.example.com/org/repo.git"
}

@test "auth: replaces pre-existing embedded credentials (no double creds)" {
  git -C "$REPO_DIR" remote set-url origin \
    "https://gitlab-ci-token:oldjobtoken@forge.example.com/org/repo.git"

  run env -C "$REPO_DIR" bash "$SHELLOPS_DIR/actions/git/auth" "blizz" "tok123"
  assert_success

  run git -C "$REPO_DIR" remote get-url origin
  assert_output "https://blizz:tok123@forge.example.com/org/repo.git"
  refute_output --partial "gitlab-ci-token"
  refute_output --partial "oldjobtoken"
}
