#!/usr/bin/env bash

# Demo op (module git): one input, one object field, with undo/is-done.
@operation.sign() {
    @in.string key
    @out.string signature
    @note "Requires GPG key on the local machine"

    @do() {
        local key
        local sig

        key=$(@in key)
        sig="PGP-SIGNED-BY-${key}-$(date +%s)"

        @out.string signature "$sig"
        @return.out
    }

    @undo() {
        @return "$(@string "reset HEAD~1")"
    }

    @is-done() {
        return 1
    }
}
