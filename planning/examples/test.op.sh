#!/usr/bin/env bash
# shellcheck disable=SC2329,SC2317

function @operation.test.op() {

  @do() {
    @out.object config "$({
      @out.email email jerrod@kernelle-soft.com
      @out.port  port 3000
      @out.time  timestamp # defaults to create the current moment in iso-8601 UTC

      @return.out
    })"

    @return.out
  }
}