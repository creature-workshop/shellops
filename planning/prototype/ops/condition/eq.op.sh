#!/usr/bin/env bash
# shellcheck disable=SC2317  # indirect @do dispatch

# Demo infix op (module condition): returns a bool.
@operation.eq() {
    @symbol '=='
    @in.string left
    @in.string right
    @out.bool result

    @do() {
        local left
        local right

        left=$(@in left)
        right=$(@in right)

        if [[ "$left" = "$right" ]]; then
            @out.bool result true
        else
            @out.bool result false
        fi

        @return.out
    }
}
