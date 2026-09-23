# lib/google/auth.sh (fragment)

Bearer tokens for a Google service account.

A service account authenticates with a signed JWT: the account's key file
names who it is (client_email), where to ask (token_uri), and the private
key that signs the claim. This library signs that claim for the Drive and
Sheets scopes, trades it for an access token at token_uri, and keeps the
token on disk until a minute before it expires, so a run makes one token
request however many calls it goes on to make. The Drive and Sheets clients
take the token through __google__auth__http_opts and never see the key.

## Public functions

### `google__new_google_options`

Creates default Google options: the key path from GOOGLE_SERVICE_ACCOUNT_KEY
and the Drive and Sheets scopes.

    google__new_google_options  ->  {"key_path":"/keys/sa.json","scopes":"https://www.googleapis.com/auth/drive https://www.googleapis.com/auth/spreadsheets"}

### `google__token_cache`

Prints the file the minted token is cached in: GOOGLE_TOKEN_CACHE when set,
otherwise google-token.json under the shellops cache directory.

### `google__forget_token`

Forgets the cached token, so the next google__access_token mints a fresh
one: what a client does when Google answers 401 to a token the cache still
held as good.

### `google__access_token`

Prints a bearer token for the service account the options $1 name, minting
one when the cache holds none that is still good.

    google__access_token "$(google__new_google_options)"  ->  ya29.c.…

## Private functions

- `__google__auth__base64url`
- `__google__auth__key`
- `__google__auth__claims`
- `__google__auth__sign`
- `__google__auth__jwt`
- `__google__auth__cached_token`
- `__google__auth__cache_token`
- `__google__auth__mint`
- `__google__auth__http_opts`

