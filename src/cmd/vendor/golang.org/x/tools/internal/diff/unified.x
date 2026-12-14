// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/diff/unified.go
module diff

import fmt
import log
import regexp
import strconv
import strings as strings_pkg

// DEFAULT_CONTEXT_LINES is the number of unchanged lines of surrounding
// context displayed by Unified. Use ToUnified to specify a different value.
export const DEFAULT_CONTEXT_LINES = 3

// unified returns a unified diff of the old and new strings.
// The old and new labels are the names of the old and new files.
// If the strings are equal, it returns the empty string.
export function unified(old_label: string, new_label: string, old: string, new: string) -> string {
    let edits = lines(old, new)
    let (unified, err) = to_unified(old_label, new_label, old, edits, DEFAULT_CONTEXT_LINES)
    if err != nil {
        log::fatalf("internal error in diff.Unified: %v", err)
    }
    return unified
}

// to_unified applies the edits to content and returns a unified diff,
// with contextLines lines of (unchanged) context around each diff hunk.
// The old and new labels are the names of the content and result files.
// It returns an error if the edits are inconsistent; see ApplyEdits.
export function to_unified(old_label: string, new_label: string, content: string, edits: [Edit], context_lines: integer) -> (string, Error) {
    let (u, err) = to_unified_inner(old_label, new_label, content, edits, context_lines)
    if err != nil {
        return ("", err)
    }
    return (u.string(), nil)
}

// Unified represents a set of edits as a unified diff.
struct Unified {
    from: string,
    to: string,
    hunks: [&Hunk],
}

// Hunk represents a contiguous set of line edits to apply.
struct Hunk {
    from_line: integer,
    to_line: integer,
    lines: [Line],
}

// Line represents a single line operation to apply as part of a Hunk.
struct Line {
    kind: OpKind,
    content: string,
}

// OpKind is used to denote the type of operation a line represents.
type OpKind = integer

// OP_DELETE is the operation kind for a line that is present in the input
// but not in the output.
const OP_DELETE: OpKind = 0

// OP_INSERT is the operation kind for a line that is new in the output.
const OP_INSERT: OpKind = 1

// OP_EQUAL is the operation kind for a line that is the same in the input and
// output, often used to provide context around edited lines.
const OP_EQUAL: OpKind = 2

// OpKind.string returns a human readable representation of an OpKind. It is not
// intended for machine processing.
export function (k: OpKind).string() -> string {
    when k is {
        OP_DELETE => {
            return "delete"
        }
        OP_INSERT => {
            return "insert"
        }
        OP_EQUAL => {
            return "equal"
        }
        _ => {
            panic("unknown operation kind")
        }
    }
}

// to_unified_inner takes a file contents and a sequence of edits, and calculates
// a unified diff that represents those edits.
function to_unified_inner(from_name: string, to_name: string, content: string, mutable edits: [Edit], context_lines: integer) -> (Unified, Error) {
    let gap = context_lines * 2
    let mutable u = Unified { from: from_name, to: to_name }
    if edits.length() == 0 {
        return (u, nil)
    }
    let mutable err: Error = nil
    (edits, err) = line_edits(content, edits)
    if err != nil {
        return (u, err)
    }
    let (lines, _) = split_lines(content)
    let mutable h: &Hunk = nil
    let mutable last = 0
    let mutable to_line = 0
    for edit in edits {
        let start = strings_pkg::count(content[..<edit.start], "\n")
        let mutable end = strings_pkg::count(content[..<edit.end], "\n")
        if edit.end == content.length() and content.length() > 0 and content[content.length() - 1] != '\n' {
            end += 1
        }
        when {
            h != nil and start == last => {
            }
            h != nil and start <= last + gap => {
                add_equal_lines(h, lines, last, start)
            }
            _ => {
                if h != nil {
                    add_equal_lines(h, lines, last, last + context_lines)
                    u.hunks = u.hunks.appending(h)
                }
                to_line += start - last
                h = &Hunk { from_line: start + 1, to_line: to_line + 1 }
                let delta = add_equal_lines(h, lines, start - context_lines, start)
                h.from_line -= delta
                h.to_line -= delta
            }
        }
        last = start
        {
            let mutable i = start
            while i < end {
                h.lines = h.lines.appending(Line { kind: OP_DELETE, content: lines[i] })
                last += 1
                i += 1
            }
        }
        if edit.new != "" {
            let (v, _) = split_lines(edit.new)
            for content in v {
                h.lines = h.lines.appending(Line { kind: OP_INSERT, content: content })
                to_line += 1
            }
        }
    }
    if h != nil {
        add_equal_lines(h, lines, last, last + context_lines)
        u.hunks = u.hunks.appending(h)
    }
    return (u, nil)
}

// split into lines removing a final empty line,
// and also return the offsets of the line beginnings.
function split_lines(text: string) -> ([string], [integer]) {
    let mutable lines: [string] = nil
    let mutable offsets = [0]
    let mutable start = 0
    for (i, r) in text {
        if r == '\n' {
            lines = lines.appending(text[start..<i + 1])
            start = i + 1
            offsets = offsets.appending(start)
        }
    }
    if start < text.length() {
        lines = lines.appending(text[start..])
        offsets = offsets.appending(text.length())
    }
    return (lines, offsets)
}

function add_equal_lines(mutable h: &Hunk, lines: [string], start: integer, end: integer) -> integer {
    let mutable delta = 0
    {
        let mutable i = start
        while i < end {
            if i < 0 {
                i += 1
                continue
            }
            if i >= lines.length() {
                return delta
            }
            h.lines = h.lines.appending(Line { kind: OP_EQUAL, content: lines[i] })
            delta += 1
            i += 1
        }
    }
    return delta
}

// Unified.string converts a unified diff to the standard textual form for that diff.
// The output of this function can be passed to tools like patch.
export function (u: Unified).string() -> string {
    if u.hunks.length() == 0 {
        return ""
    }
    let mutable b = &strings_pkg::Builder {}
    fmt::fprintf(b, "--- %s\n", u.from)
    fmt::fprintf(b, "+++ %s\n", u.to)
    for hunk in u.hunks {
        let mutable from_count = 0
        let mutable to_count = 0
        for l in hunk.lines {
            when l.kind is {
                OP_DELETE => {
                    from_count += 1
                }
                OP_INSERT => {
                    to_count += 1
                }
                _ => {
                    from_count += 1
                    to_count += 1
                }
            }
        }
        fmt::fprint(b, "@@")
        if from_count > 1 {
            fmt::fprintf(b, " -%d,%d", hunk.from_line, from_count)
        } else if hunk.from_line == 1 and from_count == 0 {
            fmt::fprintf(b, " -0,0")
        } else {
            fmt::fprintf(b, " -%d", hunk.from_line)
        }
        if to_count > 1 {
            fmt::fprintf(b, " +%d,%d", hunk.to_line, to_count)
        } else if hunk.to_line == 1 and to_count == 0 {
            fmt::fprintf(b, " +0,0")
        } else {
            fmt::fprintf(b, " +%d", hunk.to_line)
        }
        fmt::fprint(b, " @@\n")
        for l in hunk.lines {
            when l.kind is {
                OP_DELETE => {
                    fmt::fprintf(b, "-%s", l.content)
                }
                OP_INSERT => {
                    fmt::fprintf(b, "+%s", l.content)
                }
                _ => {
                    fmt::fprintf(b, " %s", l.content)
                }
            }
            if not strings_pkg::has_suffix(l.content, "\n") {
                fmt::fprintf(b, "\n\\ No newline at end of file\n")
            }
        }
    }
    return b.string()
}

// apply_unified applies the unified diffs.
export function apply_unified(udiffs: string, bef: string) -> (string, Error) {
    let before = strings_pkg::split(bef, "\n")
    let unif = strings_pkg::split(udiffs, "\n")
    let mutable got: [string] = nil
    let mutable left = 0
    for l in unif {
        if l.length() == 0 {
            continue
        }
        when l[0] is {
            '@' => {
                let m = atregexp.find_string_submatch(l)
                let (from_line, err) = strconv::atoi(m[1])
                if err != nil {
                    return ("", fmt::errorf("missing line number in %q", l))
                }
                while left < from_line - 1 {
                    got = got.appending(before[left])
                    left += 1
                }
            }
            '+' => {
                if strings_pkg::has_prefix(l, "+++ ") {
                    continue
                }
                got = got.appending(l[1..])
            }
            '-' => {
                if strings_pkg::has_prefix(l, "--- ") {
                    continue
                }
                left += 1
            }
            ' ' => {
                return ("", fmt::errorf("unexpected line %q", l))
            }
            _ => {
                return ("", fmt::errorf("invalid unified diff: <<%s>>", udiffs))
            }
        }
    }
    while left < before.length() {
        got = got.appending(before[left])
        left += 1
    }
    return (strings_pkg::join(got, "\n"), nil)
}

// The first number in the @@ lines is the line number in the 'before' data
let mutable atregexp = regexp::must_compile("@@ -(\\d+).* @@")
