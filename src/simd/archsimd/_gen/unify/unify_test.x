// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/simd/archsimd/_gen/unify/unify_test.go
module unify

import bytes
import fmt
import io
import os
import path.filepath
import slices
import strings
import testing
import "gopkg.in/yaml.v3"

export function test_unify(mutable t: &testing::T) {
    let (paths, err) = filepath::glob("testdata/*")
    if err != nil {
        t.common.fatal(err)
    }
    if paths.length() == 0 {
        t.common.fatal("no testdata found")
    }
    for path in paths {
        let mutable base = filepath::base(path)
        if base[0] == '_' {
            continue
        }
        if not strings::has_suffix(base, ".yaml") {
            t.common.errorf("non-.yaml file in testdata: %s", base)
            continue
        }
        base = strings::trim_suffix(base, ".yaml")
        t.run(base, function(t: &testing::T) {
            test_unify_inner(t, path)
        })
    }
}

function test_unify_inner(mutable t: &testing::T, path: string) {
    let (mutable f, err) = os::open(path)
    if err != nil {
        t.common.fatal(err)
    }
    defer f.close()
    struct TestCase {
        export skip: boolean,
        export name: string,
        export unify: [Closure],
        export want: Node,
        export all: Node,
    }
    let dec = yaml.new_decoder(f)
    {
        let mutable i = 0
        loop {
            let mutable tc = TestCase {}
            let err = dec.decode(&tc)
            if err == io::eof {
                break
            }
            if err != nil {
                t.common.fatal(err)
            }
            let mutable name = tc.name
            if name == "" {
                name = fmt::sprint(i)
            }
            t.run(name, function(mutable t: &testing::T) {
                if tc.skip {
                    t.common.skip("skip: true set in test case")
                }
                defer function() {
                    let p = recover()
                    if p != nil or t.common.failed() {
                        let mutable buf = bytes::Buffer {}
                        debug.unify_log = &buf
                        function() {
                            defer function() {
                                recover()
                            }()
                            unify(tc.unify...)
                        }()
                        debug.unify_log = nil
                        t.common.logf("Trace:\n%s", buf.string())
                    }
                    if p != nil {
                        panic(p)
                    }
                }()
                let (c, err) = unify(tc.unify...)
                if err != nil {
                    t.common.fatal(err)
                }
                let clean = function(val: any) -> &Node {
                    let mutable node: Node = any::zero()
                    node.encode(val)
                    for n in all_yaml_nodes(&node) {
                        n.style &= ~yaml.flow_style
                        n.head_comment = ""
                        n.line_comment = ""
                        n.foot_comment = ""
                    }
                    return &node
                }
                let check = function(got_val: any, want_node: &Node) {
                    let (got, mutable err) = yaml.marshal(clean(got_val))
                    if err != nil {
                        t.common.fatalf("Encoding Value back to yaml failed: %s", err)
                    }
                    let mutable want: any = any::zero()
                    (want, err) = yaml.marshal(clean(want_node))
                    if err != nil {
                        t.common.fatalf("Encoding Want back to yaml failed: %s", err)
                    }
                    if not bytes::equal(got, want) {
                        t.common.errorf("%s:%d:\nwant:\n%sgot\n%s", f.name(), want_node.line, want, got)
                    }
                }
                if tc.want.kind != 0 {
                    check(c.val, &tc.want)
                }
                if tc.all.kind != 0 {
                    let f_val = slices::collect(c.all())
                    check(f_val, &tc.all)
                }
            })
            i += 1
        }
    }
}
