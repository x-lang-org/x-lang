// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/inline/inlheur/dumpscores_test.go
module inlheur

import internal.testenv
import os
import path.filepath
import strings
import testing

export function test_dump_call_site_score_dump(mutable t: &testing::T) {
    let td = t.common.temp_dir()
    testenv::must_have_go_build(t)
    let scenarios: [struct { name: string, promoted: integer, indirectly_promoted: integer, demoted: integer, unchanged: integer }] = [struct { name: string, promoted: integer, indirectly_promoted: integer, demoted: integer, unchanged: integer } {
        name: "dumpscores",
        promoted: 1,
        indirectly_promoted: 1,
        demoted: 1,
        unchanged: 5,
    }]
    for scen in scenarios {
        let (dumpfile, err) = gather_inl_call_sites_scores_for_file(t, scen.name, td)
        if err != nil {
            t.common.fatalf("dumping callsite scores for %q: error %v", scen.name, err)
        }
        let mutable lines: [string] = nil
        {
            let (content, err) = os::read_file(dumpfile)
            if err != nil {
                t.common.fatalf("reading dump %q: error %v", dumpfile, err)
            } else {
                lines = strings::split(content as string, "\n")
            }
        }
        let mutable prom = 0
        let mutable indprom = 0
        let mutable dem = 0
        let mutable unch = 0
        for line in lines {
            when {
                strings::trim_space(line) == "" => {
                }
                not strings::contains(line, "|") => {
                }
                strings::has_prefix(line, "#") => {
                }
                strings::contains(line, "PROMOTED") => {
                    prom += 1
                }
                strings::contains(line, "INDPROM") => {
                    indprom += 1
                }
                strings::contains(line, "DEMOTED") => {
                    dem += 1
                }
                _ => {
                    unch += 1
                }
            }
        }
        let mutable showout = false
        if prom != scen.promoted {
            t.common.errorf("testcase %q, got %d promoted want %d promoted", scen.name, prom, scen.promoted)
            showout = true
        }
        if indprom != scen.indirectly_promoted {
            t.common.errorf("testcase %q, got %d indirectly promoted want %d", scen.name, indprom, scen.indirectly_promoted)
            showout = true
        }
        if dem != scen.demoted {
            t.common.errorf("testcase %q, got %d demoted want %d demoted", scen.name, dem, scen.demoted)
            showout = true
        }
        if unch != scen.unchanged {
            t.common.errorf("testcase %q, got %d unchanged want %d unchanged", scen.name, unch, scen.unchanged)
            showout = true
        }
        if showout {
            t.common.logf(">> dump output: %s", strings::join(lines, "\n"))
        }
    }
}

// gather_inl_call_sites_scores_for_file builds the specified testcase 'testcase'
// from testdata/props passing the "-d=dumpinlcallsitescores=1"
// compiler option, to produce a dump, then returns the path of the
// newly created file.
function gather_inl_call_sites_scores_for_file(mutable t: &testing::T, testcase: string, td: string) -> (string, Error) {
    t.common.helper()
    let gopath = "testdata/" + testcase + ".go"
    let outpath = filepath::join(td, testcase + ".a")
    let dumpfile = filepath::join(td, testcase + ".callsites.txt")
    let run = [testenv::go_tool_path(t), "build", "-gcflags=-d=dumpinlcallsitescores=1", "-o", outpath, gopath]
    let (out, err) = testenv::command(t, run[0], run[1..]...).combined_output()
    t.common.logf("run: %+v\n", run)
    if err != nil {
        return ("", err)
    }
    {
        let err = os::write_file(dumpfile, out, 0o666)
        if err != nil {
            return ("", err)
        }
    }
    return (dumpfile, nil)
}
