// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/log/slog/record.x
module slog

import runtime
import slices
import time as time_pkg

const N_ATTRS_INLINE = 5

// A Record holds information about a log event.
// Copies of a Record share state.
// Do not modify a Record after handing out a copy to it.
// Call `new_record` to create a new Record.
// Use `Record.clone` to create a copy with no shared state.
export struct Record {
    export time: time_pkg::Time,
    export message: string,
    export level: Level,
    export pc: uintptr,
    front: [Attr; N_ATTRS_INLINE],
    n_front: integer,
    back: [Attr],
}

// new_record creates a `Record` from the given arguments.
// Use `Record.add_attrs` to add attributes to the Record.
// NewRecord is intended for logging APIs that want to support a `Handler` as
// a backend.
export function new_record(t: time_pkg::Time, level: Level, msg: string, pc: uintptr) -> Record {
    return Record { time: t, message: msg, level: level, pc: pc }
}

// Record.clone returns a copy of the record with no shared state.
// The original record and the clone can both be modified
// without interfering with each other.
export function (mutable r: Record).clone() -> Record {
    r.back = slices::clip(r.back)
    return r
}

// Record.num_attrs returns the number of attributes in the `Record`.
export function (r: Record).num_attrs() -> integer {
    return r.n_front + r.back.length()
}

// Record.attrs calls f on each Attr in the `Record`.
// Iteration stops if f returns false.
export function (r: Record).attrs(f: (Attr) -> boolean) {
    {
        let mutable i = 0
        while i < r.n_front {
            if not f(r.front[i]) {
                return
            }
            i += 1
        }
    }
    for a in r.back {
        if not f(a) {
            return
        }
    }
}

// Record.add_attrs appends the given Attrs to the `Record`'s list of Attrs.
// It omits empty groups.
export function (mutable r: &Record).add_attrs(attrs: [Attr]...) {
    let mutable i: integer = 0
    {
        i = 0
        while i < attrs.length() and r.n_front < r.front.length() {
            let a = attrs[i]
            if a.value.is_empty_group() {
                i += 1
                continue
            }
            r.front[r.n_front] = a
            r.n_front += 1
            i += 1
        }
    }
    if r.back.capacity() > r.back.length() {
        let end = r.back[..<r.back.length() + 1][r.back.length()]
        if not end.is_empty() {
            r.back = slices::clip(r.back)
            r.back = r.back.appending(string_val("!BUG", "AddAttrs unsafely called on copy of Record made without using Record.Clone"))
        }
    }
    let ne = count_empty_groups(attrs[i..])
    r.back = slices::grow(r.back, attrs[i..].length() - ne)
    for a in attrs[i..] {
        if not a.value.is_empty_group() {
            r.back = r.back.appending(a)
        }
    }
}

// Record.add converts the args to Attrs as described in `Logger.log`,
// then appends the Attrs to the `Record`'s list of Attrs.
// It omits empty groups.
export function (mutable r: &Record).add(mutable args: [any]...) {
    let mutable a = Attr {}
    while args.length() > 0 {
        (a, args) = args_to_attr(args)
        if a.value.is_empty_group() {
            continue
        }
        if r.n_front < r.front.length() {
            r.front[r.n_front] = a
            r.n_front += 1
        } else {
            if r.back == nil {
                r.back = ([Attr])::with_capacity(count_attrs(args) + 1)
            }
            r.back = r.back.appending(a)
        }
    }
}

// count_attrs returns the number of Attrs that would be created from args.
function count_attrs(args: [any]) -> integer {
    let mutable n = 0
    {
        let mutable i = 0
        while i < args.length() {
            n += 1
            {
                let (_, ok) = try_as<string>(args[i])
                if ok {
                    i += 1
                }
            }
            i += 1
        }
    }
    return n
}

const BAD_KEY = "!BADKEY"

// args_to_attr turns a prefix of the nonempty args slice into an Attr
// and returns the unconsumed portion of the slice.
// If args[0] is an Attr, it returns it.
// If args[0] is a string, it treats the first two elements as
// a key-value pair.
// Otherwise, it treats args[0] as a value with a missing key.
function args_to_attr(args: [any]) -> (Attr, [any]) {
    {
        let x = args[0]
        when x is {
            string as x => {
                if args.length() == 1 {
                    return (string_val(BAD_KEY, x), nil)
                }
                return (any_val(x, args[1]), args[2..])
            }
            Attr as x => {
                return (x, args[1..])
            }
            _ => {
                return (any_val(BAD_KEY, x), args[1..])
            }
        }
    }
}

// Source describes the location of a line of source code.
export struct Source {
    export function: string `json:"function"`,
    export file: string `json:"file"`,
    export line: integer `json:"line"`,
}

// Source.group_inner returns the non-zero fields of s as a slice of attrs.
// It is similar to a LogValue method, but we don't want Source
// to implement LogValuer because it would be resolved before
// the ReplaceAttr function was called.
function (s: &Source).group_inner() -> Value {
    let mutable as: [Attr] = nil
    if s.function != "" {
        as = as.appending(string_val("function", s.function))
    }
    if s.file != "" {
        as = as.appending(string_val("file", s.file))
    }
    if s.line != 0 {
        as = as.appending(int_val("line", s.line))
    }
    return group_value(as...)
}

// Source.is_empty returns whether the Source struct is nil or only contains zero fields.
function (s: &Source).is_empty() -> boolean {
    return s == nil or *s == Source {}
}

// Record.source returns a new Source for the log event using r's PC.
// If the PC field is zero, meaning the Record was created without the necessary information
// or the location is unavailable, then nil is returned.
export function (r: Record).source() -> &Source {
    if r.pc == 0 {
        return nil
    }
    let mutable fs = runtime::callers_frames([r.pc])
    let (f, _) = fs.next()
    return &Source { function: f.function, file: f.file, line: f.line }
}
