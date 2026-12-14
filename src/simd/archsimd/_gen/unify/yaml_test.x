// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/simd/archsimd/_gen/unify/yaml_test.go
module unify

import bytes
import fmt
import iter
import log
import strings
import testing
import testing.fstest
import "gopkg.in/yaml.v3"

function must_parse(expr: string) -> Closure {
    let mutable c = Closure {}
    {
        let err = yaml.unmarshal(expr as [byte], &c)
        if err != nil {
            panic(err)
        }
    }
    return c
}

function one_value(mutable t: &testing::T, c: Closure) -> &Value {
    t.common.helper()
    let v: &Value = nil
    let mutable i: integer = 0
    for v in c.all() {
        i += 1
    }
    if i != 1 {
        t.common.fatalf("expected 1 value, got %d", i)
    }
    return v
}

function print_yaml(val: any) {
    fmt::println(pretty_yaml(val))
}

function pretty_yaml(val: any) -> string {
    let (mutable b, mutable err) = yaml.marshal(val)
    if err != nil {
        panic(err)
    }
    let mutable node: Node = any::zero()
    {
        let err = yaml.unmarshal(b, &node)
        if err != nil {
            panic(err)
        }
    }
    let mutable lines = [-1, 0]
    {
        let mutable pos = 0
        while pos < b.length() {
            let next = bytes::index_byte(b[pos..], '\n')
            if next == -1 {
                break
            }
            pos += next + 1
            lines = lines.appending(pos)
        }
    }
    lines = lines.appending(b.length())
    clean_yaml(&node, lines, b.length())
    (b, err) = yaml.marshal(&node)
    if err != nil {
        panic(err)
    }
    return b as string
}

function clean_yaml(mutable node: &Node, lines: [integer], end_pos: integer) {
    node.head_comment = ""
    node.foot_comment = ""
    node.line_comment = ""
    for (i, n2) in node.content {
        let mutable end2 = end_pos
        if i < node.content.length() - 1 {
            end2 = lines[node.content[i + 1].line]
        }
        clean_yaml(n2, lines, end2)
    }
    when node.kind is {
        yaml.mapping_node | yaml.sequence_node => {
            if end_pos - lines[node.line] < 40 {
                node.style = yaml.flow_style
            }
        }
    }
}

function all_yaml_nodes(n: &Node) -> iter::Seq<&Node> {
    return function(yield: (&Node) -> boolean) {
        if not yield(n) {
            return
        }
        for (_, n2) in n.content {
            for n3 in all_yaml_nodes(n2) {
                if not yield(n3) {
                    return
                }
            }
        }
    }
}

export function test_round_trip_string(mutable t: &testing::T) {
    // Check that we can round-trip a string with regexp meta-characters in it.
    const Y = "!string test*"
    t.common.logf("input:\n%s", Y)
    let v1 = one_value(t, must_parse(Y))
    let mutable buf1 = strings::Builder {}
    let mutable enc = yaml.new_encoder(&buf1)
    {
        let err = enc.encode(v1)
        if err != nil {
            log::fatal(err)
        }
    }
    enc.close()
    t.common.logf("after parse 1:\n%s", buf1.string())
    let v2 = one_value(t, must_parse(buf1.string()))
    let mutable buf2 = strings::Builder {}
    enc = yaml.new_encoder(&buf2)
    {
        let err = enc.encode(v2)
        if err != nil {
            log::fatal(err)
        }
    }
    enc.close()
    t.common.logf("after parse 2:\n%s", buf2.string())
    if buf1.string() != buf2.string() {
        t.common.fatal("parse 1 and parse 2 differ")
    }
}

export function test_empty_string(mutable t: &testing::T) {
    // Regression test. Make sure an empty string is parsed as an exact string,
    // not a regexp.
    const Y = "\"\""
    t.common.logf("input:\n%s", Y)
    let mutable v1 = one_value(t, must_parse(Y))
    if not v1.exact() {
        t.common.fatal("expected exact string")
    }
}

export function test_import(mutable t: &testing::T) {
    let main = strings::new_reader("!import x/y.yaml")
    let fs = { "x/y.yaml": &fstest::MapFile { "!import y/*.yaml" as [byte] }, "x/y/z.yaml": &fstest::MapFile { "42" as [byte] } }
    let (cl, err) = read(main, "x.yaml", ReadOpts { fs: fs })
    if err != nil {
        t.common.fatal(err)
    }
    let mutable x = 42
    check_decode(t, one_value(t, cl), &x)
}

export function test_import_escape(mutable t: &testing::T) {
    let main = strings::new_reader("!import x/y.yaml")
    let fs = { "x/y.yaml": &fstest::MapFile { "!import ../y/*.yaml" as [byte] }, "y/z.yaml": &fstest::MapFile { "42" as [byte] } }
    let (_, err) = read(main, "x.yaml", ReadOpts { fs: fs })
    if err == nil {
        t.common.fatal("relative !import should have failed")
    }
    if not strings::contains(err.error(), "must not contain") {
        t.common.fatalf("unexpected error %v", err)
    }
}

export function test_import_scope(mutable t: &testing::T) {
    let main = strings::new_reader("[!import y.yaml, !import y.yaml]")
    let fs = { "y.yaml": &fstest::MapFile { "$v" as [byte] } }
    let (cl1, mutable err) = read(main, "x.yaml", ReadOpts { fs: fs })
    if err != nil {
        t.common.fatal(err)
    }
    let cl2 = must_parse("[1, 2]")
    let mutable res = Closure {}
    (res, err) = unify(cl1, cl2)
    if err != nil {
        t.common.fatal(err)
    }
    check_decode(t, one_value(t, res), [1, 2])
}
