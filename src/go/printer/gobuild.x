// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/printer/gobuild.go
module printer

import go.build.constraint
import slices
import text.tabwriter

function (mutable p: &Printer).fix_go_build_lines() {
    if p.go_build.length() + p.plus_build.length() == 0 {
        return
    }
    let mutable insert = 0
    {
        let mutable pos = 0
        loop {
            let mutable blank = true
            while pos < p.output.length() and (p.output[pos] == ' ' or p.output[pos] == '\t') {
                pos += 1
            }
            if pos + 3 < p.output.length() and p.output[pos] == tabwriter::ESCAPE and p.output[pos + 1] == '/' and p.output[pos + 2] == '/' {
                blank = false
                while pos < p.output.length() and not is_nl(p.output[pos]) {
                    pos += 1
                }
            }
            if pos >= p.output.length() or not is_nl(p.output[pos]) {
                break
            }
            pos += 1
            if blank {
                insert = pos
            }
        }
    }
    if p.go_build.length() > 0 and p.go_build[0] < insert {
        insert = p.go_build[0]
    } else if p.plus_build.length() > 0 and p.plus_build[0] < insert {
        insert = p.plus_build[0]
    }
    let mutable x: constraint::Expr = nil
    when p.go_build.length() is {
        0 => {
            for pos in p.plus_build {
                let (y, err) = constraint::parse(p.comment_text_at(pos))
                if err != nil {
                    x = nil
                    break
                }
                if x == nil {
                    x = y
                } else {
                    x = &constraint::AndExpr { x: x, y: y }
                }
            }
        }
        1 => {
            (x, _) = constraint::parse(p.comment_text_at(p.go_build[0]))
        }
    }
    let mutable block: [byte] = nil
    if x == nil {
        for pos in p.go_build {
            block = block.extend(p.line_at(pos))
        }
        for pos in p.plus_build {
            block = block.extend(p.line_at(pos))
        }
    } else {
        block = block.appending(tabwriter::ESCAPE)
        block = block.extend("//go:build ")
        block = block.extend(x.string())
        block = block.appending_all([tabwriter::ESCAPE, '\n'])
        if p.plus_build.length() > 0 {
            let (mutable lines, err) = constraint::plus_build_lines(x)
            if err != nil {
                lines = ["// +build error: " + err.error()]
            }
            for line in lines {
                block = block.appending(tabwriter::ESCAPE)
                block = block.extend(line)
                block = block.appending_all([tabwriter::ESCAPE, '\n'])
            }
        }
    }
    block = block.appending('\n')
    let to_delete = p.go_build.extend(p.plus_build)
    slices::sort(to_delete)
    let mutable after: [byte] = nil
    let mutable start = insert
    for end in to_delete {
        if end < start {
            continue
        }
        after = append_lines(after, p.output[start..<end])
        start = end + p.line_at(end).length()
    }
    after = append_lines(after, p.output[start..])
    {
        let n = after.length()
        if n >= 2 and is_nl(after[n - 1]) and is_nl(after[n - 2]) {
            after = after[..<n - 1]
        }
    }
    p.output = p.output[..<insert]
    p.output = p.output.extend(block)
    p.output = p.output.extend(after)
}

// append_lines is like append(x, y...)
// but it avoids creating doubled blank lines,
// which would not be gofmt-standard output.
// It assumes that only whole blocks of lines are being appended,
// not line fragments.
function append_lines(x: [byte], mutable y: [byte]) -> [byte] {
    if y.length() > 0 and is_nl(y[0]) and (x.length() == 0 or (x.length() >= 2 and is_nl(x[x.length() - 1]) and is_nl(x[x.length() - 2]))) {
        y = y[1..]
    }
    return x.extend(y)
}

function (p: &Printer).line_at(start: integer) -> [byte] {
    let mutable pos = start
    while pos < p.output.length() and not is_nl(p.output[pos]) {
        pos += 1
    }
    if pos < p.output.length() {
        pos += 1
    }
    return p.output[start..<pos]
}

function (p: &Printer).comment_text_at(mutable start: integer) -> string {
    if start < p.output.length() and p.output[start] == tabwriter::ESCAPE {
        start += 1
    }
    let mutable pos = start
    while pos < p.output.length() and p.output[pos] != tabwriter::ESCAPE and not is_nl(p.output[pos]) {
        pos += 1
    }
    return p.output[start..<pos] as string
}

function is_nl(b: byte) -> boolean {
    return b == '\n' or b == '\f'
}
