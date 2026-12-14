// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// See import_test.go. This is the half that lives in the runtime package.
// TODO: Generate this

// Translated from go1.27.5 src/runtime/importx_test.go
module runtime

export interface TestingT {
    function cleanup(_: () -> unit)
    function error(args: [any]...)
    function errorf(format: string, args: [any]...)
    function fail()
    function fail_now()
    function failed() -> boolean
    function fatal(args: [any]...)
    function fatalf(format: string, args: [any]...)
    function helper()
    function log(args: [any]...)
    function logf(format: string, args: [any]...)
    function name() -> string
    function setenv(key: string, value: string)
    function skip(args: [any]...)
    function skip_now()
    function skipf(format: string, args: [any]...)
    function skipped() -> boolean
    function temp_dir() -> string
}

export let mutable fmt_sprintf: (string, [any]) -> string = nil

export let mutable testenv_optimization_off: () -> boolean = nil
