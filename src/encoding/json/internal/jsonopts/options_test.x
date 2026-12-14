// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/internal/jsonopts/options_test.go
module jsonopts_test

import reflect
import testing
import encoding.json.internal.jsonflags
import encoding.json.internal.jsonopts as .
import encoding.json.jsontext
import encoding.json.v2 as json

function make_flags(f: [jsonflags::Bools]...) -> jsonflags::Flags {
    let mutable fs = jsonflags::Flags {}
    for f in f {
        fs.set(f)
    }
    return fs
}

export function test_join(mutable t: &testing::T) {
    let tests: [struct { in: Options, want: &Struct }] = [struct { in: jsonopts::Options, want: &jsonopts::Struct } { in: jsonflags::ALLOW_INVALID_UTF8 | 1, want: &Struct { flags: make_flags(jsonflags::ALLOW_INVALID_UTF8 | 1) } }, struct { in: jsonopts::Options, want: &jsonopts::Struct } { in: jsonflags::MULTILINE | 0, want: &Struct { flags: make_flags(jsonflags::ALLOW_INVALID_UTF8 | 1, jsonflags::MULTILINE | 0) } }, struct { in: jsonopts::Options, want: &jsonopts::Struct } { in: "\t" as Indent, want: &Struct { flags: make_flags(jsonflags::ALLOW_INVALID_UTF8 | jsonflags::MULTILINE | jsonflags::INDENT | 1), coder_values: CoderValues { indent: "\t" } } }, struct { in: jsonopts::Options, want: &jsonopts::Struct } { in: &Struct { flags: make_flags(jsonflags::MULTILINE | jsonflags::ESCAPE_FOR_JS | 0, jsonflags::ALLOW_INVALID_UTF8 | 1) }, want: &Struct { flags: make_flags(jsonflags::ALLOW_INVALID_UTF8 | jsonflags::INDENT | 1, jsonflags::MULTILINE | jsonflags::ESCAPE_FOR_JS | 0), coder_values: CoderValues { indent: "\t" } } }, struct { in: jsonopts::Options, want: &jsonopts::Struct } { in: &default_options_v1, want: function() -> &Struct {
        let mutable v1 = default_options_v1
        v1.flags.set(jsonflags::INDENT | 1)
        v1.flags.set(jsonflags::MULTILINE | 0)
        v1.coder_values.indent = "\t"
        return &v1
    }() }, struct { in: jsonopts::Options, want: &jsonopts::Struct } { in: &default_options_v2, want: function() -> &Struct {
        let mutable v2 = default_options_v2
        v2.flags.set(jsonflags::INDENT | 1)
        v2.flags.set(jsonflags::MULTILINE | 0)
        v2.coder_values.indent = "\t"
        return &v2
    }() }, struct { in: jsonopts::Options, want: &jsonopts::Struct } { in: jsontext::with_indent_prefix("    "), want: function() -> &Struct {
        let mutable v2 = default_options_v2
        v2.flags.set(jsonflags::INDENT | 1)
        v2.flags.set(jsonflags::INDENT_PREFIX | 1)
        v2.flags.set(jsonflags::MULTILINE | 1)
        v2.coder_values.indent = "\t"
        v2.coder_values.indent_prefix = "    "
        return &v2
    }() }, struct { in: jsonopts::Options, want: &jsonopts::Struct } { in: &Struct { flags: jsonflags::Flags { presence: (jsonflags::DETERMINISTIC | jsonflags::INDENT | jsonflags::INDENT_PREFIX) as uint64, values: (jsonflags::INDENT | jsonflags::INDENT_PREFIX) as uint64 }, coder_values: CoderValues { indent: "  ", indent_prefix: "  " } }, want: function() -> &Struct {
        let mutable v2 = default_options_v2
        v2.flags.set(jsonflags::INDENT | 1)
        v2.flags.set(jsonflags::INDENT_PREFIX | 1)
        v2.flags.set(jsonflags::MULTILINE | 1)
        v2.coder_values.indent = "  "
        v2.coder_values.indent_prefix = "  "
        return &v2
    }() }, struct { in: jsonopts::Options, want: &jsonopts::Struct } { in: experimental_support_format_tag(true), want: function() -> &Struct {
        let mutable v2 = default_options_v2
        v2.flags.set(jsonflags::INDENT | 1)
        v2.flags.set(jsonflags::INDENT_PREFIX | 1)
        v2.flags.set(jsonflags::MULTILINE | 1)
        v2.flags.set(jsonflags::FORMAT_TAG_SUPPORTED | 1)
        v2.coder_values.indent = "  "
        v2.coder_values.indent_prefix = "  "
        return &v2
    }() }, struct { in: jsonopts::Options, want: &jsonopts::Struct } { in: &Struct { flags: jsonflags::Flags { presence: jsonflags::FORMAT_TAG_SUPPORTED as uint64 } }, want: function() -> &Struct {
        let mutable v2 = default_options_v2
        v2.flags.set(jsonflags::INDENT | 1)
        v2.flags.set(jsonflags::INDENT_PREFIX | 1)
        v2.flags.set(jsonflags::MULTILINE | 1)
        v2.flags.set(jsonflags::FORMAT_TAG_SUPPORTED | 0)
        v2.coder_values.indent = "  "
        v2.coder_values.indent_prefix = "  "
        return &v2
    }() }]
    let mutable got = &Struct {}
    for (i, tt) in tests {
        got.join(tt.in)
        if not reflect::deep_equal(got, tt.want) {
            t.common.fatalf("%d: Join:\n\tgot:  %+v\n\twant: %+v", i, got, tt.want)
        }
    }
}

export function test_get(mutable t: &testing::T) {
    let opts = &Struct { flags: make_flags(jsonflags::INDENT | jsonflags::DETERMINISTIC | jsonflags::MARSHALERS | jsonflags::FORMAT_TAG_SUPPORTED | 1, jsonflags::MULTILINE | 0), coder_values: CoderValues { indent: "\t" }, arshal_values: ArshalValues { marshalers: &json::Marshalers {} } }
    {
        let (v, ok) = json::get_option(nil, jsontext::allow_duplicate_names)
        if v or ok {
            t.common.errorf("GetOption(..., AllowDuplicateNames) = (%v, %v), want (false, false)", v, ok)
        }
    }
    {
        let (v, ok) = json::get_option(jsonflags::ALLOW_INVALID_UTF8 | 0, jsontext::allow_duplicate_names)
        if v or ok {
            t.common.errorf("GetOption(..., AllowDuplicateNames) = (%v, %v), want (false, false)", v, ok)
        }
    }
    {
        let (v, ok) = json::get_option(jsonflags::ALLOW_DUPLICATE_NAMES | 0, jsontext::allow_duplicate_names)
        if v or not ok {
            t.common.errorf("GetOption(..., AllowDuplicateNames) = (%v, %v), want (false, true)", v, ok)
        }
    }
    {
        let (v, ok) = json::get_option(jsonflags::ALLOW_DUPLICATE_NAMES | 1, jsontext::allow_duplicate_names)
        if not v or not ok {
            t.common.errorf("GetOption(..., AllowDuplicateNames) = (%v, %v), want (true, true)", v, ok)
        }
    }
    {
        let (v, ok) = json::get_option("" as Indent, jsontext::allow_duplicate_names)
        if v or ok {
            t.common.errorf("GetOption(..., AllowDuplicateNames) = (%v, %v), want (false, false)", v, ok)
        }
    }
    {
        let (v, ok) = json::get_option(" " as Indent, jsontext::with_indent)
        if v != " " or not ok {
            t.common.errorf("GetOption(..., WithIndent) = (%q, %v), want (\" \", true)", v, ok)
        }
    }
    {
        let (v, ok) = json::get_option(jsonflags::ALLOW_DUPLICATE_NAMES | 1, jsontext::with_indent)
        if v != "" or ok {
            t.common.errorf("GetOption(..., WithIndent) = (%q, %v), want (\"\", false)", v, ok)
        }
    }
    {
        let (v, ok) = json::get_option(opts, jsontext::allow_duplicate_names)
        if v or ok {
            t.common.errorf("GetOption(..., AllowDuplicateNames) = (%v, %v), want (false, false)", v, ok)
        }
    }
    {
        let (v, ok) = json::get_option(opts, json::deterministic)
        if not v or not ok {
            t.common.errorf("GetOption(..., Deterministic) = (%v, %v), want (true, true)", v, ok)
        }
    }
    {
        let (v, ok) = json::get_option(opts, jsontext::multiline)
        if v or not ok {
            t.common.errorf("GetOption(..., Multiline) = (%v, %v), want (false, true)", v, ok)
        }
    }
    {
        let (v, ok) = json::get_option(opts, jsontext::allow_invalid_utf8)
        if v or ok {
            t.common.errorf("GetOption(..., AllowInvalidUTF8) = (%v, %v), want (false, false)", v, ok)
        }
    }
    {
        let (v, ok) = json::get_option(opts, jsontext::with_indent)
        if v != "\t" or not ok {
            t.common.errorf("GetOption(..., WithIndent) = (%q, %v), want (\"\\t\", true)", v, ok)
        }
    }
    {
        let (v, ok) = json::get_option(opts, jsontext::with_indent_prefix)
        if v != "" or ok {
            t.common.errorf("GetOption(..., WithIndentPrefix) = (%q, %v), want (\"\", false)", v, ok)
        }
    }
    {
        let (v, ok) = json::get_option(opts, json::with_marshalers)
        if v == nil or not ok {
            t.common.errorf("GetOption(..., WithMarshalers) = (%v, %v), want (non-nil, true)", v, ok)
        }
    }
    {
        let (v, ok) = json::get_option(opts, json::with_unmarshalers)
        if v != nil or ok {
            t.common.errorf("GetOption(..., WithUnmarshalers) = (%v, %v), want (nil, false)", v, ok)
        }
    }
    {
        let (v, ok) = json::get_option(json::default_options_v2(), json::with_marshalers)
        if v != nil or ok {
            t.common.errorf("GetOption(..., WithMarshalers) = (%v, %v), want (nil, false)", v, ok)
        }
    }
    {
        let (v, ok) = json::get_option(opts, experimental_support_format_tag)
        if not v or not ok {
            t.common.errorf("GetOption(..., ExperimentalSupportFormatTag) = (%v, %v), want (true, true)", v, ok)
        }
    }
    {
        let (v, ok) = json::get_option(json::default_options_v2(), experimental_support_format_tag)
        if v or ok {
            t.common.errorf("GetOption(..., ExperimentalSupportFormatTag) = (%v, %v), want (false, false)", v, ok)
        }
    }
}

let mutable sink = struct { export bool: boolean, export string: string, export marshalers: &json::Marshalers } {}

export function benchmark_get_bool(mutable b: &testing::B) {
    b.report_allocs()
    let opts = json::default_options_v2()
    for _ in 0..<b.n {
        (sink.bool, sink.bool) = json::get_option(opts, jsontext::allow_duplicate_names)
    }
}

export function benchmark_get_indent(mutable b: &testing::B) {
    b.report_allocs()
    let opts = json::default_options_v2()
    for _ in 0..<b.n {
        (sink.string, sink.bool) = json::get_option(opts, jsontext::with_indent)
    }
}

export function benchmark_get_marshalers(mutable b: &testing::B) {
    b.report_allocs()
    let opts = json::join_options(json::default_options_v2(), json::with_marshalers(nil))
    for _ in 0..<b.n {
        (sink.marshalers, sink.bool) = json::get_option(opts, json::with_marshalers)
    }
}
