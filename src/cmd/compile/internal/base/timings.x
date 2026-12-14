// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/base/timings.go
module base

import fmt
import io
import strings
import time

export let mutable timer: Timings

// Timings collects the execution times of labeled phases
// which are added through a sequence of Start/Stop calls.
// Events may be associated with each phase via AddEvent.
export struct Timings {
    list: [Timestamp],
    events: {integer: [&Event]},
}

struct Timestamp {
    time: time::Time,
    label: string,
    start: boolean,
}

struct Event {
    size: int64,
    unit: string,
}

function (mutable t: &Timings).append(labels: [string], start: boolean) {
    t.list = t.list.appending(Timestamp { time: time::now(), label: strings::join(labels, ":"), start: start })
}

// Timings.start marks the beginning of a new phase and implicitly stops the previous phase.
// The phase name is the colon-separated concatenation of the labels.
export function (mutable t: &Timings).start(labels: [string]...) {
    t.append(labels, true)
}

// Timings.stop marks the end of a phase and implicitly starts a new phase.
// The labels are added to the labels of the ended phase.
export function (mutable t: &Timings).stop(labels: [string]...) {
    t.append(labels, false)
}

// Timings.add_event associates an event, i.e., a count, or an amount of data,
// with the most recently started or stopped phase; or the very first
// phase if Start or Stop hasn't been called yet. The unit specifies
// the unit of measurement (e.g., MB, lines, no. of funcs, etc.).
export function (mutable t: &Timings).add_event(size: int64, unit_val: string) {
    let mutable m = t.events
    if m == nil {
        m = ({integer: [&Event]})::new()
        t.events = m
    }
    let mutable i = t.list.length()
    if i > 0 {
        i -= 1
    }
    m[i] = m[i].appending(&Event { size: size, unit: unit_val })
}

// Timings.write prints the phase times to w.
// The prefix is printed at the start of each line.
export function (mutable t: &Timings).write(w: io::Writer, prefix: string) {
    if t.list.length() > 0 {
        let mutable lines: Lines = nil
        let mutable group = struct { label: string, tot: time::Duration, size: integer } {}
        let mutable unaccounted: time::Duration = 0
        let mutable pt = &t.list[0]
        let tot = t.list[t.list.length() - 1].time.sub(pt.time)
        {
            let mutable i = 1
            while i < t.list.length() {
                let qt = &t.list[i]
                let dt = qt.time.sub(pt.time)
                let mutable label: string = ""
                let mutable events: [&Event] = nil
                if pt.start {
                    label = pt.label
                    events = t.events[i - 1]
                    if qt.start {
                    } else {
                        if qt.label != "" {
                            label += ":" + qt.label
                        }
                        {
                            let e = t.events[i]
                            if e != nil {
                                events = e
                            }
                        }
                    }
                } else {
                    if qt.start {
                        unaccounted += dt
                    } else {
                        label = qt.label
                        events = t.events[i]
                    }
                }
                if label != "" {
                    let l = common_prefix(group.label, label)
                    if (group.size == 1 and l != "") or (group.size > 1 and l == group.label) {
                        group.label = l
                        group.tot += dt
                        group.size += 1
                    } else {
                        if group.size > 1 {
                            lines.add(prefix + group.label + "subtotal", 1, group.tot, tot, nil)
                        }
                        group.label = label
                        group.tot = dt
                        group.size = 1
                    }
                    lines.add(prefix + label, 1, dt, tot, events)
                }
                pt = qt
                i += 1
            }
        }
        if group.size > 1 {
            lines.add(prefix + group.label + "subtotal", 1, group.tot, tot, nil)
        }
        if unaccounted != 0 {
            lines.add(prefix + "unaccounted", 1, unaccounted, tot, nil)
        }
        lines.add(prefix + "total", 1, tot, tot, nil)
        lines.write(w)
    }
}

function common_prefix(a: string, b: string) -> string {
    let mutable i = 0
    while i < a.length() and i < b.length() and a[i] == b[i] {
        i += 1
    }
    return a[..<i]
}

type Lines = [[string]]

function (mutable lines: &Lines).add(label: string, n: integer, dt: time::Duration, tot: time::Duration, events: [&Event]) {
    let mutable line: [string] = nil
    let add = function(format: string, args: [any]...) {
        line = line.appending(fmt::sprintf(format, args...))
    }
    add("%s", label)
    add("    %d", n)
    add("    %d ns/op", dt)
    add("    %.2f %%", (dt as float) / (tot as float) * 100)
    for e in events {
        add("    %d", e.size)
        add(" %s", e.unit)
        add("    %d", ((e.size as float) / dt.seconds() + 0.5) as int64)
        add(" %s/s", e.unit)
    }
    *lines = (*lines).appending(line)
}

function (lines: Lines).write(w: io::Writer) {
    let mutable widths: [integer] = nil
    let mutable number: [boolean] = nil
    for line in lines {
        for (i, col) in line {
            if i < widths.length() {
                if col.length() > widths[i] {
                    widths[i] = col.length()
                }
            } else {
                widths = widths.appending(col.length())
                number = number.appending(isnumber(col))
            }
        }
    }
    // make column widths a multiple of align for more stable output
    const ALIGN = 1
    if ALIGN > 1 {
        for (i, w) in widths {
            w += ALIGN - 1
            widths[i] = w - w % ALIGN
        }
    }
    for line in lines {
        for (i, col) in line {
            let mutable format = "%-*s"
            if number[i] {
                format = "%*s"
            }
            fmt::fprintf(w, format, widths[i], col)
        }
        fmt::fprintln(w)
    }
}

function isnumber(s: string) -> boolean {
    for ch in s {
        if ch <= ' ' {
            continue
        }
        return ('0' <= ch and ch <= '9') or ch == '.' or ch == '-' or ch == '+'
    }
    return false
}
