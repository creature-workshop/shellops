#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/terraform/api.sh"

:<<'DOC'
Terraform as a tool plugin: the version ops.lock pins, fetched into the
tools home and checked against HashiCorp's published sum, with `terraform`
on the recorded PATH. See lib/toolchain/tool.sh for what the roles mean and
_install.sh beside this file for the install itself.
DOC
@tool.terraform() {
  @summary() {
    println "Terraform, at the version ops.lock pins, checked against HashiCorp's published sum."
  }

  @install() {
    terraform__install "$(@get "$1" '.version' '')"
  }

  @uninstall() {
    terraform__uninstall "$(@get "$1" '.version' '')"
  }

  @installed() {
    terraform__installed "$(@get "$1" '.version' '')"
  }
}
