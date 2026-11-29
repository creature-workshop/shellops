#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031  # bats runs each test in its own subshell

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/bytes/api.sh"
}

# Prints byte values on one line with single spaces, whatever spacing od chose.
on_one_line() {
  xargs
}

@test "bytes__of_text: prints the value of every byte, and adds no newline" {
  [ "$(bytes__of_text abc | on_one_line)" = "97 98 99" ]
}

@test "bytes__of_text: prints each byte of a character that takes two" {
  [ "$(bytes__of_text 'é' | on_one_line)" = "195 169" ]
}

@test "bytes__of_text: prints nothing for an empty text" {
  [ -z "$(bytes__of_text '' | on_one_line)" ]
}

@test "bytes__of_file: prints a NUL byte and a newline as 0 and 10" {
  printf 'a\000\n' > "$BATS_TEST_TMPDIR/data"
  [ "$(bytes__of_file "$BATS_TEST_TMPDIR/data" | on_one_line)" = "97 0 10" ]
}

@test "bytes__of_file: fails when the file does not exist" {
  run bytes__of_file "$BATS_TEST_TMPDIR/absent"
  assert_failure
}

@test "bytes__of_stdin: keeps the newline that ends its input" {
  [ "$(printf 'a\n' | bytes__of_stdin | on_one_line)" = "97 10" ]
}

@test "bytes__of_hex: prints the bytes that digits in either case name" {
  [ "$(bytes__of_hex 00fF10 | on_one_line)" = "0 255 16" ]
}

@test "bytes__of_hex: fails on an odd number of digits" {
  run bytes__of_hex abc
  assert_failure
}

@test "bytes__of_hex: fails on a character that is not a hex digit" {
  run bytes__of_hex zz
  assert_failure
}

@test "bytes__hex: prints two lower-case digits for each byte" {
  [ "$(bytes__of_text abc | bytes__hex)" = "616263" ]
  [ "$(println '0 255 16' | bytes__hex)" = "00ff10" ]
}

@test "bytes__base64: encodes the test vectors of RFC 4648" {
  [ "$(bytes__of_text '' | bytes__base64)" = "" ]
  [ "$(bytes__of_text f | bytes__base64)" = "Zg==" ]
  [ "$(bytes__of_text fo | bytes__base64)" = "Zm8=" ]
  [ "$(bytes__of_text foo | bytes__base64)" = "Zm9v" ]
  [ "$(bytes__of_text foob | bytes__base64)" = "Zm9vYg==" ]
  [ "$(bytes__of_text fooba | bytes__base64)" = "Zm9vYmE=" ]
  [ "$(bytes__of_text foobar | bytes__base64)" = "Zm9vYmFy" ]
}

@test "bytes__base64: prints a long input on one line" {
  long="$(printf 'a%.0s' $(seq 1 100))"
  [ "$(bytes__of_text "$long" | bytes__base64 | wc -l)" -eq 1 ]
  [ "$(bytes__of_text "$long" | bytes__base64)" = "$(printf '%s' "$long" | base64 -w0)" ]
}

@test "bytes__of_base64: decodes the test vectors of RFC 4648" {
  [ "$(bytes__of_base64 Zg== | bytes__write)" = "f" ]
  [ "$(bytes__of_base64 Zm8= | bytes__write)" = "fo" ]
  [ "$(bytes__of_base64 Zm9vYmFy | bytes__write)" = "foobar" ]
}

@test "bytes__of_base64: skips newlines, blanks and padding" {
  wrapped="$(printf 'Zm9v\nYmFy \n')"
  [ "$(bytes__of_base64 "$wrapped" | bytes__write)" = "foobar" ]
}

@test "bytes__of_base64: fails at a character outside the alphabet" {
  run bytes__of_base64 'Zm9*'
  assert_failure
}

@test "bytes__write: writes every byte value, NUL included, as that byte" {
  for value in $(seq 0 255); do
    # shellcheck disable=SC2059  # the format is one octal escape
    printf "\\$(printf '%03o' "$value")"
  done > "$BATS_TEST_TMPDIR/expected"

  seq 0 255 | bytes__write > "$BATS_TEST_TMPDIR/written"

  cmp "$BATS_TEST_TMPDIR/expected" "$BATS_TEST_TMPDIR/written"
}

@test "bytes__write: gives back a file that went through base64" {
  head -c 3000 /dev/urandom > "$BATS_TEST_TMPDIR/data"
  encoded="$(bytes__of_file "$BATS_TEST_TMPDIR/data" | bytes__base64)"

  bytes__of_base64 "$encoded" | bytes__write > "$BATS_TEST_TMPDIR/back"

  cmp "$BATS_TEST_TMPDIR/data" "$BATS_TEST_TMPDIR/back"
}

@test "bytes__write: fails and writes nothing at a value above 255" {
  run bytes__write <<< "1 300 2"
  assert_failure
  assert_output ""
}

@test "bytes__write: fails and writes nothing at a value that is not a number" {
  run bytes__write <<< "7 x"
  assert_failure
  assert_output ""
}

@test "@hex: hex digits in either case make one in lower case, and no value makes the empty one" {
  assert_equal "$(@hex 616263)" '"616263"'
  assert_equal "$(@hex 6A6B)" '"6a6b"'
  assert_equal "$(@hex)" '""'
}

@test "@hex: an odd number of digits, another character and a blank are refused" {
  run @hex 61626
  assert_failure
  assert_output --partial "@hex: not of type hex: 61626"
  run @hex 6g
  assert_failure
  run @hex "61 62"
  assert_failure
}

@test "@is_hex: wrapped lower-case hex is one; upper case and a bare value are not" {
  @wrap lower 6a6b
  run @is_hex "$lower"
  assert_success
  @wrap upper 6A6B
  run @is_hex "$upper"
  assert_failure
  run @is_hex 6a6b
  assert_failure
}

@test "@hex: what bytes__hex prints makes one" {
  digits="$(bytes__of_text abc | bytes__hex)"
  assert_equal "$(@hex "$digits")" '"616263"'
}

@test "@base64: padded base64 text makes one, and no value makes the empty one" {
  assert_equal "$(@base64 dXNlcg==)" '"dXNlcg=="'
  assert_equal "$(@base64 AAA=)" '"AAA="'
  assert_equal "$(@base64 ab+/)" '"ab+/"'
  assert_equal "$(@base64)" '""'
}

@test "@base64: text without its padding, with padding in the middle and with a blank are refused" {
  run @base64 dXNlcg
  assert_failure
  assert_output --partial "@base64: not of type base64: dXNlcg"
  run @base64 dXNl=g==
  assert_failure
  run @base64 A===
  assert_failure
  run @base64 "dXNl cg=="
  assert_failure
}

@test "@is_base64: wrapped base64 text is one; a bare value and misplaced padding are not" {
  @wrap text dXNlcg==
  run @is_base64 "$text"
  assert_success
  run @is_base64 dXNlcg==
  assert_failure
  @wrap misplaced dXNl=g==
  run @is_base64 "$misplaced"
  assert_failure
}

@test "@base64: what bytes__base64 prints makes one" {
  text="$(bytes__of_text user:token | bytes__base64)"
  assert_equal "$(@base64 "$text")" '"dXNlcjp0b2tlbg=="'
}
