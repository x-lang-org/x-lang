// Copyright 2022 Google Inc. All Rights Reserved.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

// X 0.0.2 — src/cmd/vendor/github.com/google/pprof/internal/report/stacks.x
module report

import crypto.sha256
import encoding.binary
import fmt
import path.filepath
import "github.com/google/pprof/internal/measurement"
import "github.com/google/pprof/profile"

// StackSet holds a set of stacks corresponding to a profile.
// Slices in StackSet and the types it contains are always non-nil,
// which makes Javascript code that uses the JSON encoding less error-prone.
export struct StackSet {
    export total: int64,
    export scale: float,
    export type: string,
    export unit: string,
    export stacks: [Stack],
    export sources: [StackSource],
    report: &Report,
}

// Stack holds a single stack instance.
export struct Stack {
    export value: int64,
    export sources: [integer],
}

// StackSource holds function/location info for a stack entry.
export struct StackSource {
    export full_name: string,
    export file_name: string,
    export unique_name: string,
    export inlined: boolean,
    export display: [string],
    export places: [StackSlot],
    export self: int64,
    export color: integer,
}

// StackSlot identifies a particular StackSlot.
export struct StackSlot {
    export stack: integer,
    export pos: integer,
}

// Report.stacks returns a StackSet for the profile in rpt.
export function (rpt: &Report).stacks() -> StackSet {
    let (mutable scale, mutable unit_val) = measurement::scale(1, rpt.options.sample_unit, "default")
    if unit_val == "default" {
        unit_val = ""
    }
    if rpt.options.ratio > 0 {
        scale *= rpt.options.ratio
    }
    let mutable s = &StackSet {
        total: rpt.total_field,
        scale: scale,
        type: rpt.options.sample_type,
        unit: unit_val,
        stacks: ([Stack])::with_length(0),
        sources: ([StackSource])::with_length(0),
        report: rpt,
    }
    s.make_initial_stacks(rpt)
    s.fill_places()
    return *s
}

function (mutable s: &StackSet).make_initial_stacks(rpt: &Report) {
    struct Key {
        func_name: string,
        file_name: string,
        line: int64,
        column: int64,
        inlined: boolean,
    }
    let mutable srcs = ({Key: integer})::new()
    let mutable seen_functions = ({string: boolean})::new()
    let mutable unknown_index = 1
    let get_src = function(line: profile::Line, inlined: boolean) -> integer {
        let mutable fn = line.function
        if fn == nil {
            fn = &profile::Function { name: fmt::sprintf("?%d?", unknown_index) }
            unknown_index += 1
        }
        let k = Key { func_name: fn.name, file_name: fn.filename, line: line.line, column: line.column, inlined: inlined }
        {
            let (i, ok) = srcs[k]
            if ok {
                return i
            }
        }
        let file_name = trim_path(fn.filename, rpt.options.trim_path, rpt.options.source_path)
        let mutable x = StackSource { file_name: file_name, inlined: inlined, places: ([StackSlot])::with_length(0) }
        if fn.name != "" {
            x.full_name = add_line_info(fn.name, line)
            x.display = short_name_list(x.full_name)
            x.color = pick_color(package_name(fn.name))
        } else {
            x.full_name = add_line_info(file_name, line)
            x.display = file_name_suffixes(x.full_name)
            x.color = pick_color(filepath::dir(file_name))
        }
        if not seen_functions[x.full_name] {
            x.unique_name = x.full_name
            seen_functions[x.full_name] = true
        } else {
            x.unique_name = fmt::sprint(x.full_name, "#", fn.id)
        }
        s.sources = s.sources.appending(x)
        srcs[k] = s.sources.length() - 1
        return s.sources.length() - 1
    }
    s.sources = [StackSource { full_name: "root", display: ["root"], places: ([StackSlot])::with_length(0) }]
    for sample in rpt.prof.sample {
        let value = rpt.options.sample_value(sample.value)
        let mutable stack = Stack { value: value, sources: [0] }
        {
            let mutable i = sample.location.length() - 1
            while i >= 0 {
                let loc = sample.location[i]
                {
                    let mutable j = loc.line.length() - 1
                    while j >= 0 {
                        let line = loc.line[j]
                        let inlined = j != loc.line.length() - 1
                        stack.sources = stack.sources.appending(get_src(line, inlined))
                        j -= 1
                    }
                }
                i -= 1
            }
        }
        let leaf = stack.sources[stack.sources.length() - 1]
        s.sources[leaf].self += value
        s.stacks = s.stacks.appending(stack)
    }
}

function (mutable s: &StackSet).fill_places() {
    for (i, stack) in s.stacks {
        let mutable seen_srcs = ({integer: boolean})::new()
        for (j, src) in stack.sources {
            if seen_srcs[src] {
                continue
            }
            seen_srcs[src] = true
            s.sources[src].places = s.sources[src].places.appending(StackSlot { stack: i, pos: j })
        }
    }
}

// pick_color picks a color for key.
function pick_color(key: string) -> integer {
    const NUM_COLORS = 1048576
    let h = sha256::sum256(key as [byte])
    let index = binary::little_endian.uint32(h[..])
    return (index % NUM_COLORS) as integer
}

// StackSet.legend returns the list of lines to display as the legend.
export function (s: &StackSet).legend() -> [string] {
    return report_labels(s.report, s.report.total_field, s.sources.length(), s.sources.length(), 0, 0, false)
}

function add_line_info(str: string, line: profile::Line) -> string {
    if line.column != 0 {
        return fmt::sprint(str, ":", line.line, ":", line.column)
    }
    if line.line != 0 {
        return fmt::sprint(str, ":", line.line)
    }
    return str
}
