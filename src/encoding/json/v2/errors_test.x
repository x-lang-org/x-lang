// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/v2/errors_test.go
module json

import archive.tar
import bytes
import errors
import io
import strings
import testing
import encoding.json.internal.jsonwire
import encoding.json.jsontext

export function test_semantic_error(mutable t: &testing::T) {
    let tests: [struct { err: Error, want: string }] = [struct { err: Error, want: string } { err: &SemanticError {}, want: "json: cannot handle" }, struct { err: Error, want: string } { err: &SemanticError { json_kind: 'n' }, want: "json: cannot handle JSON null" }, struct { err: Error, want: string } { err: &SemanticError { action: "unmarshal", json_kind: 't' }, want: "json: cannot unmarshal JSON boolean" }, struct { err: Error, want: string } { err: &SemanticError { action: "unmarshal", json_kind: 'x' }, want: "json: cannot unmarshal" }, struct { err: Error, want: string } { err: &SemanticError { action: "marshal", json_kind: '"' }, want: "json: cannot marshal JSON string" }, struct { err: Error, want: string } { err: &SemanticError { go_type: t<boolean>() }, want: "json: cannot handle Go bool" }, struct { err: Error, want: string } { err: &SemanticError { action: "marshal", go_type: t<integer>() }, want: "json: cannot marshal from Go int" }, struct { err: Error, want: string } { err: &SemanticError { action: "unmarshal", go_type: t<uint>() }, want: "json: cannot unmarshal into Go uint" }, struct { err: Error, want: string } { err: &SemanticError { go_type: t<struct { export alpha: string, export bravo: string, export charlie: string, export delta: string, export echo: string, export foxtrot: string, export golf: string, export hotel: string }>() }, want: "json: cannot handle Go struct" }, struct { err: Error, want: string } { err: &SemanticError { go_type: t<struct { export alpha: string, export bravo: string, export charlie: string, export delta: string, export echo: string, export foxtrot: string, export golf: string, export hotel: string, x: string }>() }, want: "json: cannot handle Go v2.struct" }, struct { err: Error, want: string } { err: &SemanticError { json_kind: '0', go_type: t<tar::Header>() }, want: "json: cannot handle JSON number with Go tar.Header" }, struct { err: Error, want: string } { err: &SemanticError { action: "unmarshal", json_kind: '0', json_value: "1e1000" as jsontext::Value, go_type: t<integer>() }, want: "json: cannot unmarshal JSON number 1e1000 into Go int" }, struct { err: Error, want: string } { err: &SemanticError { action: "marshal", json_kind: '{', go_type: t<bytes::Buffer>() }, want: "json: cannot marshal JSON object from Go bytes.Buffer" }, struct { err: Error, want: string } { err: &SemanticError { action: "unmarshal", json_kind: ']', go_type: t<strings::Reader>() }, want: "json: cannot unmarshal JSON array into Go strings.Reader" }, struct { err: Error, want: string } { err: &SemanticError { action: "unmarshal", json_kind: '{', go_type: t<float>(), byte_offset: 123 }, want: "json: cannot unmarshal JSON object into Go float64 after offset 123" }, struct { err: Error, want: string } { err: &SemanticError {
        action: "marshal",
        json_kind: 'f',
        go_type: t<complex64>(),
        byte_offset: 123,
        json_pointer: "/foo/2/bar/3",
    }, want: "json: cannot marshal JSON boolean from Go complex128 within \"/foo/2/bar/3\"" }, struct { err: Error, want: string } { err: &SemanticError {
        action: "unmarshal",
        json_kind: '}',
        go_type: t<io::Reader>(),
        byte_offset: 123,
        json_pointer: "/foo/2/bar/3",
        err: errors::new("some underlying error"),
    }, want: "json: cannot unmarshal JSON object into Go io.Reader within \"/foo/2/bar/3\": some underlying error" }, struct { err: Error, want: string } { err: &SemanticError { err: errors::new("some underlying error") }, want: "json: cannot handle: some underlying error" }, struct { err: Error, want: string } { err: &SemanticError { byte_offset: 123 }, want: "json: cannot handle after offset 123" }, struct { err: Error, want: string } { err: &SemanticError { json_pointer: "/foo/2/bar/3" }, want: "json: cannot handle within \"/foo/2/bar/3\"" }, struct { err: Error, want: string } { err: &SemanticError {
        action: "unmarshal",
        json_pointer: "/3",
        go_type: t<struct { export fizz: string, export buzz: string }>(),
        err: err_unknown_name,
    }, want: "json: cannot unmarshal into Go struct { Fizz string; Buzz string }: unknown object member name \"3\"" }, struct { err: Error, want: string } { err: &SemanticError {
        action: "unmarshal",
        json_pointer: "/foo/2/bar/3",
        go_type: t<struct { export foo: string }>(),
        err: err_unknown_name,
    }, want: "json: cannot unmarshal into Go struct { Foo string }: unknown object member name \"3\" within \"/foo/2/bar\"" }, struct { err: Error, want: string } { err: &SemanticError {
        json_pointer: "/foo/bar",
        byte_offset: 16,
        go_type: t<string>(),
        err: &jsontext::SyntacticError { json_pointer: "/foo/bar/baz", byte_offset: 53, err: jsonwire::err_invalid_utf8 },
    }, want: "json: cannot handle Go string: invalid UTF-8 within \"/foo/bar/baz\" after offset 53" }, struct { err: Error, want: string } { err: &SemanticError {
        json_pointer: "/fizz/bar",
        byte_offset: 16,
        go_type: t<string>(),
        err: &jsontext::SyntacticError { json_pointer: "/foo/bar/baz", byte_offset: 53, err: jsonwire::err_invalid_utf8 },
    }, want: "json: cannot handle Go string within \"/fizz/bar\": invalid UTF-8 within \"/foo/bar/baz\" after offset 53" }, struct { err: Error, want: string } { err: &SemanticError { byte_offset: 16, go_type: t<string>(), err: &jsontext::SyntacticError { json_pointer: "/foo/bar/baz", byte_offset: 53, err: jsonwire::err_invalid_utf8 } }, want: "json: cannot handle Go string: invalid UTF-8 within \"/foo/bar/baz\" after offset 53" }, struct { err: Error, want: string } { err: &SemanticError { byte_offset: 85, go_type: t<string>(), err: &jsontext::SyntacticError { json_pointer: "/foo/bar/baz", byte_offset: 53, err: jsonwire::err_invalid_utf8 } }, want: "json: cannot handle Go string after offset 85: invalid UTF-8 within \"/foo/bar/baz\" after offset 53" }]
    for tt in tests {
        let mutable got = tt.err.error()
        if strings::has_prefix(got, ERROR_PREFIX + "unable to ") {
            got = ERROR_PREFIX + "cannot " + strings::trim_prefix(got, ERROR_PREFIX + "unable to ")
        }
        if got != tt.want {
            t.common.errorf("%#v.Error mismatch:\ngot  %v\nwant %v", tt.err, got, tt.want)
        }
    }
}
