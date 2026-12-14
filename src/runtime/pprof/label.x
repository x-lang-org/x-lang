// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/pprof/label.go
module pprof

import context
import fmt
import internal.runtime.pprof.label as label_pkg
import slices
import strings
import unsafe as _

// LabelSet is a set of labels.
export struct LabelSet {
    list: [label_pkg::Label],
}

// LabelContextKey is the type of contextKeys used for profiler labels.
struct LabelContextKey {}

//go:linkname label_value runtime/pprof.labelValue
function label_value(ctx: context::Context) -> LabelMap {
    let (labels, _) = try_as<&LabelMap>(ctx.value(LabelContextKey {}))
    if labels == nil {
        return LabelMap {}
    }
    return *labels
}

// LabelMap is the representation of the label set held in the context type.
// This is an initial implementation, but it will be replaced with something
// that admits incremental immutable modification more efficiently.
struct LabelMap {
    export set: label_pkg::Set,
}

// LabelMap.string satisfies Stringer and returns key, value pairs in a consistent
// order.
export function (l: &LabelMap).string() -> string {
    if l == nil {
        return ""
    }
    let mutable key_vals = ([string])::with_capacity(l.set.list.length())
    for lbl in l.set.list {
        key_vals = key_vals.appending(fmt::sprintf("%q:%q", lbl.key, lbl.value))
    }
    slices::sort(key_vals)
    return "{" + strings::join(key_vals, ", ") + "}"
}

//go:linkname with_labels runtime/pprof.WithLabels
// with_labels returns a new `context::Context` with the given labels added.
// A label overwrites a prior label with the same key.
export function with_labels(ctx: context::Context, labels: LabelSet) -> context::Context {
    let parent_labels = label_value(ctx)
    return context::with_value(ctx, LabelContextKey {}, &LabelMap { set: merge_label_sets(parent_labels.set, labels) })
}

//go:linkname merge_label_sets runtime/pprof.mergeLabelSets
function merge_label_sets(left: label_pkg::Set, right: LabelSet) -> label_pkg::Set {
    if left.list.length() == 0 {
        return label_pkg::new_set(right.list)
    } else if right.list.length() == 0 {
        return left
    }
    let l_list = left.list
    let r_list = right.list
    let mutable l = 0
    let mutable r = 0
    let mutable result = ([label_pkg::Label])::with_capacity(r_list.length())
    while l < l_list.length() and r < r_list.length() {
        when strings::compare(l_list[l].key, r_list[r].key) is {
            -1 => {
                result = result.appending(l_list[l])
                l += 1
            }
            1 => {
                result = result.appending(r_list[r])
                r += 1
            }
            0 => {
                result = result.appending(r_list[r])
                l += 1
                r += 1
            }
        }
    }
    result = result.extend(l_list[l..])
    result = result.extend(r_list[r..])
    return label_pkg::new_set(result)
}

//go:linkname labels runtime/pprof.Labels
// labels takes an even number of strings representing key-value pairs
// and makes a `LabelSet` containing them.
// A label overwrites a prior label with the same key.
// Currently only the CPU and task profiles utilize any labels
// information.
// See https://golang.org/issue/23458 for details.
export function labels(args: [string]...) -> LabelSet {
    if args.length() % 2 != 0 {
        panic("uneven number of arguments to pprof.Labels")
    }
    let mutable list = ([label_pkg::Label])::with_capacity(args.length() / 2)
    let mutable sorted_no_dupes = true
    {
        let mutable i = 0
        while i + 1 < args.length() {
            list = list.appending(label_pkg::Label { key: args[i], value: args[i + 1] })
            sorted_no_dupes = sorted_no_dupes and (i < 2 or args[i] > args[i - 2])
            i += 2
        }
    }
    if not sorted_no_dupes {
        slices::sort_stable_func(list, function(a: label_pkg::Label, b: label_pkg::Label) -> integer {
            return strings::compare(a.key, b.key)
        })
        let mutable deduped = ([label_pkg::Label])::with_capacity(list.length())
        for (i, lbl) in list {
            if i == 0 or lbl.key != list[i - 1].key {
                deduped = deduped.appending(lbl)
            } else {
                deduped[deduped.length() - 1] = lbl
            }
        }
        list = deduped
    }
    return LabelSet { list: list }
}

//go:linkname label runtime/pprof.Label
// label returns the value of the label with the given key on ctx, and a boolean indicating
// whether that label exists.
export function label(ctx: context::Context, key: string) -> (string, boolean) {
    let ctx_labels = label_value(ctx)
    for lbl in ctx_labels.set.list {
        if lbl.key == key {
            return (lbl.value, true)
        }
    }
    return ("", false)
}

//go:linkname for_labels runtime/pprof.ForLabels
// for_labels invokes f with each label set on the context.
// The function f should return true to continue iteration or false to stop iteration early.
export function for_labels(ctx: context::Context, f: (string, string) -> boolean) {
    let ctx_labels = label_value(ctx)
    for lbl in ctx_labels.set.list {
        if not f(lbl.key, lbl.value) {
            break
        }
    }
}
