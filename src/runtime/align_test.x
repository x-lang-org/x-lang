// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/align_test.x
module runtime_test

import internal.testenv
import os
import regexp
import runtime
import strings
import testing

// Check that 64-bit fields on which we apply atomic operations
// are aligned to 8 bytes. This can be a problem on 32-bit systems.
export function test_atomic_alignment(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    let mutable checked_vars = ({string: boolean})::new()
    let mutable checked_fields = ({string: boolean})::new()
    let (x, mutable err) = os::read_file("./align_runtime_test.x")
    if err != nil {
        t.fatalf("read failed: %v", err)
    }
    let mutable field_desc = ({integer: string})::new()
    let mutable r = regexp::must_compile("unsafe::offsetof\\((\\w+) \\{\\}\\.(\\w+)\\)")
    let mutable matches = r.find_all_string_submatch(x as string, -1)
    for (i, v) in matches {
        checked_fields[v[2]] = true
        field_desc[i] = v[1] + "." + v[2]
    }
    let mutable var_desc = ({integer: string})::new()
    r = regexp::must_compile("\\(&(\\w+)\\) as unsafe::Pointer")
    matches = r.find_all_string_submatch(x as string, -1)
    for (i, v) in matches {
        checked_vars[v[1]] = true
        var_desc[i] = v[1]
    }
    for (i, d) in runtime::atomic_fields {
        if d % 8 != 0 {
            t.errorf("field alignment of %s failed: offset is %d", field_desc[i], d)
        }
    }
    for (i, p) in runtime::atomic_variables {
        if (p as uintptr) % 8 != 0 {
            t.errorf("variable alignment of %s failed: address is %x", var_desc[i], p)
        }
    }

    // Check that every direct 64-bit atomic operation in the runtime
    // operates on a variable or field listed in align_runtime_test.x.
    let (entries, err) = os::read_dir(".")
    if err != nil {
        t.fatalf("reading runtime directory failed: %v", err)
    }
    for de in entries {
        let name = de.name()
        if de.is_dir() or not strings::has_suffix(name, ".x") or strings::has_suffix(name, "_test.x") or name == "mklockrank.x" {
            continue
        }
        let (data, err) = os::read_file(name)
        if err != nil {
            t.fatalf("reading %s failed: %v", name, err)
        }
        for line in strings::split(data as string, "\n") {
            let trimmed = strings::trim_space(line)
            if strings::has_prefix(trimmed, "//") {
                continue
            }
            check_atomic_line(t, name, line, checked_vars, checked_fields)
        }
    }
}

function is_ident_byte(c: byte) -> boolean {
    return ('a' <= c and c <= 'z') or ('A' <= c and c <= 'Z') or ('0' <= c and c <= '9') or c == '_'
}

function check_addr_text(t: &testing::T, file: string, line: string, expr: string, checked_vars: {string: boolean}, checked_fields: {string: boolean}) {
    let dot = strings::index_byte(expr, '.')
    if dot < 0 {
        if not checked_vars[expr] {
            t.errorf("%s: unchecked variable %s in atomic operation: %s", file, expr, strings::trim_space(line))
        }
        return
    }
    let rest = expr[dot + 1..]
    let end = strings::index_any(rest, ".[")
    let mutable field = rest
    if end >= 0 {
        field = rest[..<end]
    }
    if not checked_fields[field] {
        t.errorf("%s: unchecked field %s in atomic operation: %s", file, field, strings::trim_space(line))
    }
}

function check_atomic_line(t: &testing::T, file: string, line: string, checked_vars: {string: boolean}, checked_fields: {string: boolean}) {
    let mutable pos = 0
    while pos < line.length() {
        let idx = strings::index(line[pos..], "atomic::")
        if idx < 0 {
            return
        }
        let mutable i = pos + idx + "atomic::".length()
        let name_start = i
        while i < line.length() and is_ident_byte(line[i]) {
            i += 1
        }
        let name = line[name_start..<i]
        if i < line.length() and line[i] == '(' and strings::has_suffix(name, "64") {
            i += 1
            if i < line.length() and line[i] == '&' {
                i += 1
                let addr_start = i
                let mutable depth = 0
                while i < line.length() {
                    let c = line[i]
                    if c == '(' or c == '[' {
                        depth += 1
                    } else if c == ')' or c == ']' {
                        if depth == 0 {
                            break
                        }
                        depth -= 1
                    } else if c == ',' and depth == 0 {
                        break
                    }
                    i += 1
                }
                let expr = line[addr_start..<i]
                check_addr_text(t, file, line, expr, checked_vars, checked_fields)
            }
        }
        pos = i + 1
    }
}
