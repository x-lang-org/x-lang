// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/pprof/label_test.x
module pprof

import context
import fmt
import internal.runtime.pprof.label as label_pkg
import reflect
import slices
import strings
import testing
import unsafe as _

//x:linkname labels_sorted runtime/pprof.labelsSorted
function labels_sorted(ctx: context::Context) -> [label_pkg::Label] {
    let mutable ls = ([label_pkg::Label])::with_length(0)
    for_labels(ctx, function(key: string, value: string) -> boolean {
        ls = ls.appending(label_pkg::Label { key: key, value: value })
        return true
    })
    slices::sort_func(ls, function(a: label_pkg::Label, b: label_pkg::Label) -> integer {
        return strings::compare(a.key, b.key)
    })
    return ls
}

//x:linkname test_context_labels runtime/pprof.TestContextLabels
export function test_context_labels(mutable t: &testing::T) {
    let mutable ctx = context::background()
    let labels_1 = labels_sorted(ctx)
    if labels_1.length() != 0 {
        t.errorf("labels on background context: want [], got %v ", labels_1)
    }
    ctx = with_labels(ctx, labels("key", "value"))
    let (mutable v, mutable ok) = label(ctx, "key")
    if not ok or v != "value" {
        t.errorf("Label(ctx, \"key\"): got %v, %v; want \"value\", ok", v, ok)
    }
    let mutable got_labels = labels_sorted(ctx)
    let mutable want_labels: [label_pkg::Label] = [label_pkg::Label { key: "key", value: "value" }]
    if not reflect::deep_equal(got_labels, want_labels) {
        t.errorf("(sorted) labels on context: got %v, want %v", got_labels, want_labels)
    }
    ctx = with_labels(ctx, labels("key2", "value2"))
    (v, ok) = label(ctx, "key2")
    if not ok or v != "value2" {
        t.errorf("Label(ctx, \"key2\"): got %v, %v; want \"value2\", ok", v, ok)
    }
    got_labels = labels_sorted(ctx)
    want_labels = [label_pkg::Label { key: "key", value: "value" }, label_pkg::Label { key: "key2", value: "value2" }]
    if not reflect::deep_equal(got_labels, want_labels) {
        t.errorf("(sorted) labels on context: got %v, want %v", got_labels, want_labels)
    }
    ctx = with_labels(ctx, labels("key", "value3"))
    (v, ok) = label(ctx, "key")
    if not ok or v != "value3" {
        t.errorf("Label(ctx, \"key3\"): got %v, %v; want \"value3\", ok", v, ok)
    }
    got_labels = labels_sorted(ctx)
    want_labels = [label_pkg::Label { key: "key", value: "value3" }, label_pkg::Label { key: "key2", value: "value2" }]
    if not reflect::deep_equal(got_labels, want_labels) {
        t.errorf("(sorted) labels on context: got %v, want %v", got_labels, want_labels)
    }
    ctx = with_labels(ctx, labels("key4", "value4a", "key4", "value4b"))
    (v, ok) = label(ctx, "key4")
    if not ok or v != "value4b" {
        t.errorf("Label(ctx, \"key4\"): got %v, %v; want \"value4b\", ok", v, ok)
    }
    got_labels = labels_sorted(ctx)
    want_labels = [label_pkg::Label { key: "key", value: "value3" }, label_pkg::Label { key: "key2", value: "value2" }, label_pkg::Label { key: "key4", value: "value4b" }]
    if not reflect::deep_equal(got_labels, want_labels) {
        t.errorf("(sorted) labels on context: got %v, want %v", got_labels, want_labels)
    }
}

//x:linkname test_label_map_stringer runtime/pprof.TestLabelMapStringer
export function test_label_map_stringer(mutable t: &testing::T) {
    for tbl in (([struct { m: LabelMap, expected: string }]) { struct { m: LabelMap, expected: string } { m: LabelMap {}, expected: "{}" }, struct { m: LabelMap, expected: string } { m: LabelMap { set: label_pkg::new_set(labels("foo", "bar").list) }, expected: "{\"foo\":\"bar\"}" }, struct { m: LabelMap, expected: string } { m: LabelMap { set: label_pkg::new_set(labels("foo", "bar", "key1", "value1", "key2", "value2", "key3", "value3", "key4WithNewline", "\nvalue4").list) }, expected: "{\"foo\":\"bar\", \"key1\":\"value1\", \"key2\":\"value2\", \"key3\":\"value3\", \"key4WithNewline\":\"\\nvalue4\"}" } }) {
        {
            let got = tbl.m.string()
            if tbl.expected != got {
                t.errorf("%#v.String() = %q; want %q", tbl.m, got, tbl.expected)
            }
        }
    }
}

//x:linkname benchmark_labels runtime/pprof.BenchmarkLabels
export function benchmark_labels(mutable b: &testing::B) {
    b.run("set-one", function(mutable b: &testing::B) {
        b.report_allocs()
        b.reset_timer()
        {
            let mutable i = 0
            while i < b.n {
                do(context::background(), labels("key", "value"), function(_: context::Context) {
                })
                i += 1
            }
        }
    })
    b.run("merge-one", function(mutable b: &testing::B) {
        let ctx = with_labels(context::background(), labels("key1", "val1"))
        b.report_allocs()
        b.reset_timer()
        {
            let mutable i = 0
            while i < b.n {
                do(ctx, labels("key2", "value2"), function(_: context::Context) {
                })
                i += 1
            }
        }
    })
    b.run("overwrite-one", function(mutable b: &testing::B) {
        let ctx = with_labels(context::background(), labels("key", "val"))
        b.report_allocs()
        b.reset_timer()
        {
            let mutable i = 0
            while i < b.n {
                do(ctx, labels("key", "value"), function(_: context::Context) {
                })
                i += 1
            }
        }
    })
    for scenario in (([string]) { "ordered", "unordered" }) {
        let mutable labels_1: [string] = nil
        {
            let mutable i = 0
            while i < 10 {
                labels_1 = labels_1.appending_all([fmt::sprintf("key%03d", i), fmt::sprintf("value%03d", i)])
                i += 1
            }
        }
        if scenario == "unordered" {
            (labels_1[0], labels_1[labels_1.length() - 1]) = (labels_1[labels_1.length() - 1], labels_1[0])
        }
        b.run(scenario, function(mutable b: &testing::B) {
            b.run("set-many", function(mutable b: &testing::B) {
                b.report_allocs()
                b.reset_timer()
                {
                    let mutable i = 0
                    while i < b.n {
                        do(context::background(), labels(labels_1...), function(_: context::Context) {
                        })
                        i += 1
                    }
                }
            })
            b.run("merge-many", function(mutable b: &testing::B) {
                let ctx = with_labels(context::background(), labels(labels_1[..<labels_1.length() / 2]...))
                b.reset_timer()
                b.report_allocs()
                {
                    let mutable i = 0
                    while i < b.n {
                        do(ctx, labels(labels_1[labels_1.length() / 2..]...), function(_: context::Context) {
                        })
                        i += 1
                    }
                }
            })
            b.run("overwrite-many", function(mutable b: &testing::B) {
                let ctx = with_labels(context::background(), labels(labels_1...))
                b.report_allocs()
                b.reset_timer()
                {
                    let mutable i = 0
                    while i < b.n {
                        do(ctx, labels(labels_1...), function(_: context::Context) {
                        })
                        i += 1
                    }
                }
            })
        })
    }
}
