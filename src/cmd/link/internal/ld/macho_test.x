// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin

// Translated from go1.27.5 src/cmd/link/internal/ld/macho_test.go
module ld

import debug.macho
import fmt
import internal.testenv
import os
import path.filepath
import testing

export function test_macho_sections_read_only(mutable t: &testing::T) {
    t.parallel()
    testenv::must_have_go_build(t)
    const PROG = "package main; func main() {}"
    const PROG_C = "package main; import \"C\"; func main() {}"
    let tests: [struct { name: string, args: [string], prog: string, want_secs_ro: [string], must_have_cgo: boolean, must_internal_link: boolean }] = [struct { name: string, args: [string], prog: string, want_secs_ro: [string], must_have_cgo: boolean, must_internal_link: boolean } {
        name: "linkmode-internal",
        args: ["-ldflags", "-linkmode=internal"],
        prog: PROG,
        must_internal_link: true,
        want_secs_ro: ["__got", "__rodata"],
    }, struct { name: string, args: [string], prog: string, want_secs_ro: [string], must_have_cgo: boolean, must_internal_link: boolean } {
        name: "linkmode-external",
        args: ["-ldflags", "-linkmode=external"],
        prog: PROG,
        must_have_cgo: true,
        want_secs_ro: ["__got", "__rodata"],
    }, struct { name: string, args: [string], prog: string, want_secs_ro: [string], must_have_cgo: boolean, must_internal_link: boolean } {
        name: "cgo-linkmode-internal",
        args: ["-ldflags", "-linkmode=external"],
        prog: PROG_C,
        must_have_cgo: true,
        must_internal_link: true,
        want_secs_ro: ["__got", "__rodata"],
    }, struct { name: string, args: [string], prog: string, want_secs_ro: [string], must_have_cgo: boolean, must_internal_link: boolean } {
        name: "cgo-linkmode-external",
        args: ["-ldflags", "-linkmode=external"],
        prog: PROG_C,
        must_have_cgo: true,
        want_secs_ro: ["__got", "__rodata"],
    }]
    for test in tests {
        t.run(test.name, function(mutable t: &testing::T) {
            if test.must_internal_link {
                testenv::must_internal_link(t, testenv::SpecialBuildTypes { cgo: test.must_have_cgo })
            }
            if test.must_have_cgo {
                testenv::must_have_cgo(t)
            }
            let dir = t.common.temp_dir()
            let src = filepath::join(dir, fmt::sprintf("macho_%s.go", test.name))
            let bin_file = filepath::join(dir, test.name)
            {
                let err = os::write_file(src, test.prog as [byte], 0o666)
                if err != nil {
                    t.common.fatal(err)
                }
            }
            let cmd_args = ["build", "-o", bin_file].extend(test.args.appending(src))
            let mutable cmd = testenv::command(t, testenv::go_tool_path(t), cmd_args...)
            {
                let (out, err) = cmd.combined_output()
                if err != nil {
                    t.common.fatalf("failed to build %v: %v:\n%s", cmd.args, err, out)
                }
            }
            let (mutable fi, mutable err) = os::open(bin_file)
            if err != nil {
                t.common.fatalf("failed to open built file: %v", err)
            }
            defer fi.close()
            let mutable macho_file: &macho::File = nil
            (macho_file, err) = macho::new_file(fi)
            if err != nil {
                t.common.fatalf("failed to parse macho file: %v", err)
            }
            defer macho_file.close()
            let mutable segs = ({string: &macho::Segment})::new()
            for l in macho_file.loads {
                {
                    let (s, ok) = try_as<&macho::Segment>(l)
                    if ok {
                        segs[s.segment_header.name] = s
                    }
                }
            }
            for wsroname in test.want_secs_ro {
                let mutable wsro: &macho::Section = nil
                let mutable found_ro = false
                for s in macho_file.sections {
                    if s.section_header.name == wsroname {
                        let seg = segs[s.section_header.seg]
                        if seg == nil {
                            t.common.fatalf("test %s: can't locate segment for %q section", test.name, wsroname)
                        }
                        if seg.segment_header.flag == 0x10 {
                            found_ro = true
                            wsro = s
                            break
                        }
                    }
                }
                if wsro == nil {
                    t.common.fatalf("test %s: can't locate %q section", test.name, wsroname)
                    continue
                }
                if not found_ro {
                    t.common.logf("test %s: %q section not in readonly segment", wsro.section_header.name, test.name)
                    t.common.logf("section %s location: st=0x%x en=0x%x\n", wsro.section_header.name, wsro.section_header.addr, wsro.section_header.addr + wsro.section_header.size)
                    t.common.logf("sec %s found in this segment: ", wsro.section_header.seg)
                    t.common.logf("\nall segments: \n")
                    for l in macho_file.loads {
                        {
                            let (s, ok) = try_as<&macho::Segment>(l)
                            if ok {
                                t.common.logf("cmd=%s fl=%d st=0x%x en=0x%x\n", s.segment_header.cmd, s.segment_header.flag, s.segment_header.addr, s.segment_header.addr + s.segment_header.filesz)
                            }
                        }
                    }
                    t.common.fatalf("test %s failed", test.name)
                }
            }
        })
    }
}
