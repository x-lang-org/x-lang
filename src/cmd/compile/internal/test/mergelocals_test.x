// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/test/mergelocals_test.go
module test

import cmd.compile.internal.ir
import cmd.compile.internal.liveness
import cmd.compile.internal.typecheck
import cmd.compile.internal.types
import cmd.internal.src
import internal.testenv
import path.filepath
import sort
import strings
import testing

function mkiv(name: string) -> &ir::Name {
    let i32 = types::types[types::TINT32]
    let s = typecheck::lookup(name)
    let v = ir::new_name_at(src::no_x_pos, s, i32)
    return v
}

export function test_merge_local_state(mutable t: &testing::T) {
    let v1 = mkiv("v1")
    let v2 = mkiv("v2")
    let v3 = mkiv("v3")
    let testcases: [struct { vars: [&ir::Name], partition: {&ir::Name: [integer]}, experr: boolean }] = [
        struct { vars: [&ir::Name], partition: {&ir::Name: [integer]}, experr: boolean } { vars: [v1, v2, v3], partition: { v1: [0, 1, 2], v2: [0, 1, 2], v3: [0, 1, 2] }, experr: false },
        struct { vars: [&ir::Name], partition: {&ir::Name: [integer]}, experr: boolean } { vars: [v1, v2, v3], partition: { v1: [-1, 0], v2: [0, 1, 2], v3: [0, 1, 2] }, experr: true },
        struct { vars: [&ir::Name], partition: {&ir::Name: [integer]}, experr: boolean } { vars: [v1, v2, v2], partition: { v1: [0, 1, 2], v2: [0, 1, 2], v3: [0, 1, 2] }, experr: true },
        struct { vars: [&ir::Name], partition: {&ir::Name: [integer]}, experr: boolean } { vars: [v1, v2, v3], partition: { v1: [0], v2: [0, 1, 2], v3: [0, 1, 2] }, experr: true },
        struct { vars: [&ir::Name], partition: {&ir::Name: [integer]}, experr: boolean } { vars: [v1, v2, v3], partition: { v1: [0, 1], v2: [0, 1], v3: [0, 1] }, experr: true },
        struct { vars: [&ir::Name], partition: {&ir::Name: [integer]}, experr: boolean } { vars: [v1, v2, v3], partition: { v1: [0, 1, 2], v2: [1, 0, 2], v3: [0, 1, 2] }, experr: true }
    ]
    for (k, testcase) in testcases {
        let (mutable mls, err) = liveness::make_merge_locals_state(testcase.partition, testcase.vars)
        t.common.logf("tc %d err is %v\n", k, err)
        if testcase.experr and err == nil {
            t.common.fatalf("tc:%d missing error mls %v", k, mls)
        } else if not testcase.experr and err != nil {
            t.common.fatalf("tc:%d unexpected error mls %v", k, err)
        }
        if mls != nil {
            t.common.logf("tc %d: mls: %v\n", k, mls.string())
        }
    }
}

export function test_merge_locals_integration(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    let tmpdir = t.common.temp_dir()
    let src = filepath::join("testdata", "mergelocals", "integration.go")
    let obj = filepath::join(tmpdir, "p.a")
    let (out, err) = testenv::command(t, testenv::go_tool_path(t), "tool", "compile", "-p=p", "-c", "1", "-o", obj, "-d=mergelocalstrace=2,mergelocals=1", src).combined_output()
    if err != nil {
        t.common.fatalf("failed to compile: %v\n%s", err, out)
    }
    let mutable vars = ({string: string})::new()
    let lines = strings::split(out as string, "\n")
    let mutable prolog = true
    let mutable vars_at_frame_offset = ({string: integer})::new()
    for line in lines {
        if line == "=-= stack layout for ABC:" {
            prolog = false
            continue
        } else if prolog or line == "" {
            continue
        }
        let fields = strings::fields(line)
        let want_fields = 9
        if fields.length() != want_fields {
            t.common.log(out as string)
            t.common.fatalf("bad trace output line, wanted %d fields got %d: %s", want_fields, fields.length(), line)
        }
        let vname = fields[1]
        let frameoff = fields[3]
        vars_at_frame_offset[frameoff] = vars_at_frame_offset[frameoff] + 1
        vars[vname] = frameoff
    }
    let wantvnum = 8
    let gotvnum = vars.length()
    if wantvnum != gotvnum {
        t.common.log(out as string)
        t.common.fatalf("expected trace output on %d vars got %d\n", wantvnum, gotvnum)
    }
    let mutable n3 = 0
    let mutable got = []
    for v in vars_at_frame_offset.values() {
        if v > 2 {
            n3 += 1
        }
        got = got.appending(v)
    }
    sort::ints(got)
    if n3 == 0 {
        t.common.logf("%s\n", out as string)
        t.common.fatalf("expected at least one clump of 3, got: %+v", got)
    }
}
