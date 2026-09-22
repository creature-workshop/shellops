#!/bin/sh
# shellcheck disable=SC2119  # bare @obj is the structs empty constructor

import \
  "$SHELLOPS_DIR/lib/fingerprint/api.sh" \
  "$SHELLOPS_DIR/lib/http/api.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'FRAGMENT'
Bearer tokens for a Google service account.

A service account authenticates with a signed JWT: the account's key file
names who it is (client_email), where to ask (token_uri), and the private
key that signs the claim. This library signs that claim for the Drive and
Sheets scopes, trades it for an access token at token_uri, and keeps the
token on disk until a minute before it expires, so a run makes one token
request however many calls it goes on to make. The Drive and Sheets clients
take the token through __google__auth__http_opts and never see the key.
FRAGMENT

# The key reaches this client as an option, but GOOGLE_SERVICE_ACCOUNT_KEY is
# where it comes from: a run that imports the clients needs the variable set.
fingerprint__secret GOOGLE_SERVICE_ACCOUNT_KEY

GOOGLE_AUTH_SCOPES="https://www.googleapis.com/auth/drive https://www.googleapis.com/auth/spreadsheets"
GOOGLE_AUTH_TOKEN_TTL_SECS=3600
GOOGLE_AUTH_REFRESH_MARGIN_SECS=60

: <<'PUB_FUN'
Creates default Google options: the key path from GOOGLE_SERVICE_ACCOUNT_KEY
and the Drive and Sheets scopes.

    google__new_google_options  ->  {"key_path":"/keys/sa.json","scopes":"https://www.googleapis.com/auth/drive https://www.googleapis.com/auth/spreadsheets"}
PUB_FUN
google__new_google_options() {
  @obj \
    '.key_path' "${GOOGLE_SERVICE_ACCOUNT_KEY:-}" \
    '.scopes' "$GOOGLE_AUTH_SCOPES"
}

: <<'PUB_FUN'
Prints the file the minted token is cached in: GOOGLE_TOKEN_CACHE when set,
otherwise google-token.json under the shellops cache directory.
PUB_FUN
google__token_cache() {
  echo "${GOOGLE_TOKEN_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/shellops/google-token.json}"
}

: <<'PUB_FUN'
Forgets the cached token, so the next google__access_token mints a fresh
one: what a client does when Google answers 401 to a token the cache still
held as good.
PUB_FUN
google__forget_token() {
  rm -f "$(google__token_cache)"
}

: <<'FUN'
Encodes stdin as base64url, the alphabet a JWT is written in: no padding,
- and _ for + and /.
FUN
__google__auth__base64url() {
  openssl base64 -A | tr '+/' '-_' | tr -d '='
}

: <<'FUN'
Prints the key file named by the options $1, or fails naming what is
missing: the variable, or the file it points at.
FUN
__google__auth__key() {
  __google__auth__key__path="$(@get "$1" '.key_path' '')"
  if ! @defined "$__google__auth__key__path"; then
    error "GOOGLE_SERVICE_ACCOUNT_KEY is not set: it names the service account's key file"
    return 1
  fi
  if [ ! -f "$__google__auth__key__path" ]; then
    error "service account key not found: $__google__auth__key__path"
    return 1
  fi
  cat "$__google__auth__key__path"
}

: <<'FUN'
Prints the claims the service account in key $1 asserts for the scopes in
options $2, issued now and good for GOOGLE_AUTH_TOKEN_TTL_SECS.

    {"iss":"sa@project.iam.gserviceaccount.com","scope":"…","aud":"https://oauth2.googleapis.com/token","iat":1757300000,"exp":1757303600}
FUN
__google__auth__claims() {
  __google__auth__claims__now="$(date +%s)"
  @let "$1" __google__auth__claims__ client_email token_uri
  @obj \
    '.iss' "$__google__auth__claims__client_email" \
    '.scope' "$(@get "$2" '.scopes')" \
    '.aud' "$__google__auth__claims__token_uri" \
    '.iat' "$__google__auth__claims__now" \
    '.exp' "$((__google__auth__claims__now + GOOGLE_AUTH_TOKEN_TTL_SECS))"
  @unlet __google__auth__claims__ client_email token_uri
}

: <<'FUN'
Signs the string $1 with the private key in key $2 (RS256) and prints the
signature as base64url. The key touches disk only as a 0600 temp file that
is removed before the function returns.
FUN
__google__auth__sign() {
  __google__auth__sign__pem="$(mktemp)"
  chmod 600 "$__google__auth__sign__pem"
  @get "$2" '.private_key' > "$__google__auth__sign__pem"
  __google__auth__sign__signature="$(printf '%s' "$1" | openssl dgst -sha256 -sign "$__google__auth__sign__pem" -binary | __google__auth__base64url)"
  rm -f "$__google__auth__sign__pem"
  printf '%s\n' "$__google__auth__sign__signature"
}

: <<'FUN'
Prints the signed JWT the service account in key $1 presents for the
options $2: header.claims.signature, each part base64url.
FUN
__google__auth__jwt() {
  __google__auth__jwt__header_json="$(@obj '.alg' 'RS256' '.typ' 'JWT')"
  __google__auth__jwt__header="$(printf '%s' "$__google__auth__jwt__header_json" | __google__auth__base64url)"
  __google__auth__jwt__claims_json="$(__google__auth__claims "$1" "$2")"
  __google__auth__jwt__claims="$(printf '%s' "$__google__auth__jwt__claims_json" | __google__auth__base64url)"
  __google__auth__jwt__input="${__google__auth__jwt__header}.${__google__auth__jwt__claims}"
  printf '%s.%s\n' "$__google__auth__jwt__input" "$(__google__auth__sign "$__google__auth__jwt__input" "$1")"
}

: <<'FUN'
Prints the cached token for options $1 when the cache was minted for the
same key and scopes and is still good for more than the refresh margin;
prints nothing otherwise.
FUN
__google__auth__cached_token() {
  __google__auth__cached_token__file="$(google__token_cache)"
  [ -f "$__google__auth__cached_token__file" ] || return 0
  __google__auth__cached_token__cache="$(cat "$__google__auth__cached_token__file")"
  @let "$__google__auth__cached_token__cache" __google__auth__cached_token__ key_path scopes expires_at access_token
  @defined "$__google__auth__cached_token__expires_at" || __google__auth__cached_token__expires_at=0
  if [ "$__google__auth__cached_token__key_path" != "$(@get "$1" '.key_path' '')" ]; then
    return 0
  fi
  if [ "$__google__auth__cached_token__scopes" != "$(@get "$1" '.scopes' '')" ]; then
    return 0
  fi
  if [ "$((__google__auth__cached_token__expires_at - GOOGLE_AUTH_REFRESH_MARGIN_SECS))" -le "$(date +%s)" ]; then
    return 0
  fi
  printf '%s\n' "$__google__auth__cached_token__access_token"
  @unlet __google__auth__cached_token__ key_path scopes expires_at access_token
}

: <<'FUN'
Writes token $2, good for $3 seconds from now, to the cache for options $1,
readable by the owner alone.
FUN
__google__auth__cache_token() {
  __google__auth__cache_token__file="$(google__token_cache)"
  __google__auth__cache_token__dir="$(dirname "$__google__auth__cache_token__file")"
  mkdir -p "$__google__auth__cache_token__dir"
  __google__auth__cache_token__now="$(date +%s)"
  @let "$1" __google__auth__cache_token__ key_path scopes
  __google__auth__cache_token__entry="$(@obj \
    '.access_token' "$2" \
    '.expires_at' "$((__google__auth__cache_token__now + $3))" \
    '.key_path' "$__google__auth__cache_token__key_path" \
    '.scopes' "$__google__auth__cache_token__scopes"
  )"
  (umask 077; printf '%s\n' "$__google__auth__cache_token__entry" > "$__google__auth__cache_token__file")
  @unlet __google__auth__cache_token__ key_path scopes
}

: <<'FUN'
Trades the JWT for key $1 and options $2 for an access token at the key's
token_uri and prints the token response. A refusal fails with Google's
error_description.
FUN
__google__auth__mint() {
  @let "$1" __google__auth__mint__ token_uri client_email
  __google__auth__mint__body="grant_type=urn%3Aietf%3Aparams%3Aoauth%3Agrant-type%3Ajwt-bearer&assertion=$(__google__auth__jwt "$1" "$2")"
  __google__auth__mint__response="$(mktemp)"
  if ! http__post "$__google__auth__mint__token_uri" "$__google__auth__mint__body" "$(@obj '.content_type' 'application/x-www-form-urlencoded')" > "$__google__auth__mint__response"; then
    __google__auth__mint__body="$(http__last_body)"
    __google__auth__mint__reason="$(@get "$__google__auth__mint__body" '.error_description' '')"
    rm -f "$__google__auth__mint__response"
    error "google: token request refused for $__google__auth__mint__client_email: ${__google__auth__mint__reason:-no error_description in the response}"
    return 1
  fi
  cat "$__google__auth__mint__response"
  rm -f "$__google__auth__mint__response"
  __google__auth__mint__status=$?
  @unlet __google__auth__mint__ token_uri client_email
  return "$__google__auth__mint__status"
}

: <<'PUB_FUN'
Prints a bearer token for the service account the options $1 name, minting
one when the cache holds none that is still good.

    google__access_token "$(google__new_google_options)"  ->  ya29.c.…
PUB_FUN
google__access_token() {
  __google__access_token__cached="$(__google__auth__cached_token "$1")"
  if @defined "$__google__access_token__cached"; then
    printf '%s\n' "$__google__access_token__cached"
    return 0
  fi

  __google__access_token__key="$(__google__auth__key "$1")" || return 1
  __google__access_token__response="$(__google__auth__mint "$__google__access_token__key" "$1")" || return 1
  @let "$__google__access_token__response" __google__access_token__ access_token expires_in
  @defined "$__google__access_token__expires_in" || __google__access_token__expires_in="$GOOGLE_AUTH_TOKEN_TTL_SECS"
  if ! @defined "$__google__access_token__access_token"; then
    error "google: token response carries no access_token"
    return 1
  fi
  __google__auth__cache_token "$1" "$__google__access_token__access_token" "$__google__access_token__expires_in"
  printf '%s\n' "$__google__access_token__access_token"
  @unlet __google__access_token__ access_token expires_in
}

: <<'FUN'
Prints the http options the Drive and Sheets clients hand to http_*: the
bearer token for the options $1.

    __google__auth__http_opts "$opts"  ->  {"auth":"Bearer ya29.c.…"}
FUN
__google__auth__http_opts() {
  __google__auth__http_opts__token="$(google__access_token "$1")" || return 1
  @obj '.auth' "Bearer $__google__auth__http_opts__token"
}
