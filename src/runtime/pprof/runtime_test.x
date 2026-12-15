// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/pprof/runtime_test.x
module pprof

import context
import fmt
import maps
import testing
import unsafe as _

//x:linkname test_set_goroutine_labels runtime/pprof.TestSetGoroutineLabels
export function test_set_goroutine_labels(mutable t: &testing::T) {
    let sync = Channel<struct {}>::new()
    let mutable want_labels = ({string: string})::new()
    {
        let got_labels = get_prof_label()
        if not maps::equal(got_labels, want_labels) {
            t.errorf("Expected parent goroutine's profile labels to be empty before test, got %v", got_labels)
        }
    }
    concurrently { function() {
        {
            let got_labels = get_prof_label()
            if not maps::equal(got_labels, want_labels) {
                t.errorf("Expected child goroutine's profile labels to be empty before test, got %v", got_labels)
            }
        }
        sync.send(struct {})
    }() }
    sync.receive()
    want_labels = { "key": "value" }
    let mutable ctx = with_labels(context::background(), labels("key", "value"))
    set_goroutine_labels(ctx)
    {
        let got_labels = get_prof_label()
        if not maps::equal(got_labels, want_labels) {
            t.errorf("parent goroutine's profile labels: got %v, want %v", got_labels, want_labels)
        }
    }
    concurrently { function() {
        {
            let got_labels = get_prof_label()
            if not maps::equal(got_labels, want_labels) {
                t.errorf("child goroutine's profile labels: got %v, want %v", got_labels, want_labels)
            }
        }
        sync.send(struct {})
    }() }
    sync.receive()
    want_labels = ({string: string})::new()
    ctx = context::background()
    set_goroutine_labels(ctx)
    {
        let got_labels = get_prof_label()
        if not maps::equal(got_labels, want_labels) {
            t.errorf("Expected parent goroutine's profile labels to be empty, got %v", got_labels)
        }
    }
    concurrently { function() {
        {
            let got_labels = get_prof_label()
            if not maps::equal(got_labels, want_labels) {
                t.errorf("Expected child goroutine's profile labels to be empty, got %v", got_labels)
            }
        }
        sync.send(struct {})
    }() }
    sync.receive()
}

//x:linkname test_do runtime/pprof.TestDo
export function test_do(mutable t: &testing::T) {
    let mutable want_labels = ({string: string})::new()
    {
        let got_labels = get_prof_label()
        if not maps::equal(got_labels, want_labels) {
            t.errorf("Expected parent goroutine's profile labels to be empty before Do, got %v", got_labels)
        }
    }
    do(context::background(), labels("key1", "value1", "key2", "value2"), function(ctx: context::Context) {
        let want_labels: {string: string} = { "key1": "value1", "key2": "value2" }
        {
            let got_labels = get_prof_label()
            if not maps::equal(got_labels, want_labels) {
                t.errorf("parent goroutine's profile labels: got %v, want %v", got_labels, want_labels)
            }
        }
        let sync = Channel<struct {}>::new()
        concurrently { function() {
            let want_labels: {string: string} = { "key1": "value1", "key2": "value2" }
            {
                let got_labels = get_prof_label()
                if not maps::equal(got_labels, want_labels) {
                    t.errorf("child goroutine's profile labels: got %v, want %v", got_labels, want_labels)
                }
            }
            sync.send(struct {})
        }() }
        sync.receive()
    })
    want_labels = ({string: string})::new()
    {
        let got_labels = get_prof_label()
        if not maps::equal(got_labels, want_labels) {
            fmt::printf("%#v", got_labels)
            fmt::printf("%#v", want_labels)
            t.errorf("Expected parent goroutine's profile labels to be empty after Do, got %v", got_labels)
        }
    }
}

//x:linkname get_prof_label runtime/pprof.getProfLabel
function get_prof_label() -> {string: string} {
    let l = runtime_get_prof_label() as &LabelMap
    if l == nil {
        return ({string: string})::new()
    }
    let ls = l.set.list
    let mutable m = ({string: string})::with_capacity(ls.length())
    for lbl in ls {
        m[lbl.key] = lbl.value
    }
    return m
}
