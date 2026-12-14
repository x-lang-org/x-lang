// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/pprof/label_test.go
module pprof

import context
import fmt
import internal.runtime.pprof.label
import reflect
import slices
import strings
import testing

function labels_sorted(ctx: context::Context) -> [label::Label] {
    let mutable ls = []
    for_labels(ctx, function(key: string, value: string) -> boolean {
        ls = ls.appending(label::Label { key: key, value: value })
        return true
    })
    slices::sort_func(ls, function(a: label::Label, b: label::Label) -> integer {
        return strings::compare(a.key, b.key)
    })
    return ls
}

export function test_context_labels(mutable t: &testing::T) {
    let mutable ctx = context::background()
    let labels = labels_sorted(ctx)
    if labels.length() != 0 {
        t.common.errorf("labels on background context: want [], got %v ", labels)
    }
    ctx = with_labels(ctx, labels("key", "value"))
    let (mutable v, mutable ok) = label(ctx, "key")
    if not ok or v != "value" {
        t.common.errorf("Label(ctx, \"key\"): got %v, %v; want \"value\", ok", v, ok)
    }
    let mutable got_labels = labels_sorted(ctx)
    let mutable want_labels: [label::Label] = [label::Label { key: "key", value: "value" }]
    if not reflect::deep_equal(got_labels, want_labels) {
        t.common.errorf("(sorted) labels on context: got %v, want %v", got_labels, want_labels)
    }
    ctx = with_labels(ctx, labels("key2", "value2"))
    (v, ok) = label(ctx, "key2")
    if not ok or v != "value2" {
        t.common.errorf("Label(ctx, \"key2\"): got %v, %v; want \"value2\", ok", v, ok)
    }
    got_labels = labels_sorted(ctx)
    want_labels = [label::Label { key: "key", value: "value" }, label::Label { key: "key2", value: "value2" }]
    if not reflect::deep_equal(got_labels, want_labels) {
        t.common.errorf("(sorted) labels on context: got %v, want %v", got_labels, want_labels)
    }
    ctx = with_labels(ctx, labels("key", "value3"))
    (v, ok) = label(ctx, "key")
    if not ok or v != "value3" {
        t.common.errorf("Label(ctx, \"key3\"): got %v, %v; want \"value3\", ok", v, ok)
    }
    got_labels = labels_sorted(ctx)
    want_labels = [label::Label { key: "key", value: "value3" }, label::Label { key: "key2", value: "value2" }]
    if not reflect::deep_equal(got_labels, want_labels) {
        t.common.errorf("(sorted) labels on context: got %v, want %v", got_labels, want_labels)
    }
    ctx = with_labels(ctx, labels("key4", "value4a", "key4", "value4b"))
    (v, ok) = label(ctx, "key4")
    if not ok or v != "value4b" {
        t.common.errorf("Label(ctx, \"key4\"): got %v, %v; want \"value4b\", ok", v, ok)
    }
    got_labels = labels_sorted(ctx)
    want_labels = [label::Label { key: "key", value: "value3" }, label::Label { key: "key2", value: "value2" }, label::Label { key: "key4", value: "value4b" }]
    if not reflect::deep_equal(got_labels, want_labels) {
        t.common.errorf("(sorted) labels on context: got %v, want %v", got_labels, want_labels)
    }
}

export function test_label_map_stringer(mutable t: &testing::T) {
    for tbl in [struct { m: LabelMap, expected: string } { m: LabelMap {}, expected: "{}" }, struct { m: LabelMap, expected: string } { m: LabelMap { set: label::new_set(labels("foo", "bar").list) }, expected: "{\"foo\":\"bar\"}" }, struct { m: LabelMap, expected: string } { m: LabelMap { set: label::new_set(labels("foo", "bar", "key1", "value1", "key2", "value2", "key3", "value3", "key4WithNewline", "\nvalue4").list) }, expected: "{\"foo\":\"bar\", \"key1\":\"value1\", \"key2\":\"value2\", \"key3\":\"value3\", \"key4WithNewline\":\"\\nvalue4\"}" }] {
        {
            let got = tbl.m.string()
            if tbl.expected != got {
                t.common.errorf("%#v.String() = %q; want %q", tbl.m, got, tbl.expected)
            }
        }
    }
}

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
    for scenario in ["ordered", "unordered"] {
        let mutable labels: [string] = nil
        {
            let mutable i = 0
            while i < 10 {
                labels = labels.appending_all([fmt::sprintf("key%03d", i), fmt::sprintf("value%03d", i)])
                i += 1
            }
        }
        if scenario == "unordered" {
            (labels[0], labels[labels.length() - 1]) = (labels[labels.length() - 1], labels[0])
        }
        b.run(scenario, function(mutable b: &testing::B) {
            b.run("set-many", function(mutable b: &testing::B) {
                b.report_allocs()
                b.reset_timer()
                {
                    let mutable i = 0
                    while i < b.n {
                        do(context::background(), labels(labels...), function(_: context::Context) {
                        })
                        i += 1
                    }
                }
            })
            b.run("merge-many", function(mutable b: &testing::B) {
                let ctx = with_labels(context::background(), labels(labels[..<labels.length() / 2]...))
                b.reset_timer()
                b.report_allocs()
                {
                    let mutable i = 0
                    while i < b.n {
                        do(ctx, labels(labels[labels.length() / 2..]...), function(_: context::Context) {
                        })
                        i += 1
                    }
                }
            })
            b.run("overwrite-many", function(mutable b: &testing::B) {
                let ctx = with_labels(context::background(), labels(labels...))
                b.report_allocs()
                b.reset_timer()
                {
                    let mutable i = 0
                    while i < b.n {
                        do(ctx, labels(labels...), function(_: context::Context) {
                        })
                        i += 1
                    }
                }
            })
        })
    }
}
