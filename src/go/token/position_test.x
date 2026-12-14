// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/token/position_test.go
module token

import fmt
import math.rand
import slices
import strings
import sync
import testing

function check_pos(mutable t: &testing::T, msg: string, got: Position, want: Position) {
    if got.filename != want.filename {
        t.common.errorf("%s: got filename = %q; want %q", msg, got.filename, want.filename)
    }
    if got.offset != want.offset {
        t.common.errorf("%s: got offset = %d; want %d", msg, got.offset, want.offset)
    }
    if got.line != want.line {
        t.common.errorf("%s: got line = %d; want %d", msg, got.line, want.line)
    }
    if got.column != want.column {
        t.common.errorf("%s: got column = %d; want %d", msg, got.column, want.column)
    }
}

export function test_no_pos(mutable t: &testing::T) {
    if NO_POS.is_valid() {
        t.common.errorf("NoPos should not be valid")
    }
    let mutable fset: &FileSet = nil
    check_pos(t, "nil NoPos", fset.position(NO_POS), Position {})
    fset = new_file_set()
    check_pos(t, "fset NoPos", fset.position(NO_POS), Position {})
}

let tests: [struct { filename: string, source: [byte], size: integer, lines: [integer] }] = [struct { filename: string, source: [byte], size: integer, lines: [integer] } {
    filename: "a",
    source: [],
    size: 0,
    lines: [],
}, struct { filename: string, source: [byte], size: integer, lines: [integer] } {
    filename: "b",
    source: "01234" as [byte],
    size: 5,
    lines: [0],
}, struct { filename: string, source: [byte], size: integer, lines: [integer] } {
    filename: "c",
    source: "\n\n\n\n\n\n\n\n\n" as [byte],
    size: 9,
    lines: [0, 1, 2, 3, 4, 5, 6, 7, 8],
}, struct { filename: string, source: [byte], size: integer, lines: [integer] } {
    filename: "d",
    source: nil,
    size: 100,
    lines: [0, 5, 10, 20, 30, 70, 71, 72, 80, 85, 90, 99],
}, struct { filename: string, source: [byte], size: integer, lines: [integer] } {
    filename: "e",
    source: nil,
    size: 777,
    lines: [0, 80, 100, 120, 130, 180, 267, 455, 500, 567, 620],
}, struct { filename: string, source: [byte], size: integer, lines: [integer] } {
    filename: "f",
    source: "package p\n\nimport \"fmt\"" as [byte],
    size: 23,
    lines: [0, 10, 11],
}, struct { filename: string, source: [byte], size: integer, lines: [integer] } {
    filename: "g",
    source: "package p\n\nimport \"fmt\"\n" as [byte],
    size: 24,
    lines: [0, 10, 11],
}, struct { filename: string, source: [byte], size: integer, lines: [integer] } {
    filename: "h",
    source: "package p\n\nimport \"fmt\"\n " as [byte],
    size: 25,
    lines: [0, 10, 11, 24],
}]

function linecol(lines: [integer], offs: integer) -> (integer, integer) {
    let mutable prev_line_offs = 0
    for (line, line_offs) in lines {
        if offs < line_offs {
            return (line, offs - prev_line_offs + 1)
        }
        prev_line_offs = line_offs
    }
    return (lines.length(), offs - prev_line_offs + 1)
}

function verify_positions(mutable t: &testing::T, mutable fset: &FileSet, mutable f: &File, lines: [integer]) {
    {
        let mutable offs = 0
        while offs < f.size() {
            let p = f.pos(offs)
            let offs2 = f.offset(p)
            if offs2 != offs {
                t.common.errorf("%s, Offset: got offset %d; want %d", f.name(), offs2, offs)
            }
            let (line, col) = linecol(lines, offs)
            let msg = fmt::sprintf("%s (offs = %d, p = %d)", f.name(), offs, p)
            check_pos(t, msg, f.position(f.pos(offs)), Position { filename: f.name(), offset: offs, line: line, column: col })
            check_pos(t, msg, fset.position(p), Position { filename: f.name(), offset: offs, line: line, column: col })
            offs += 1
        }
    }
}

function make_test_source(size: integer, lines: [integer]) -> [byte] {
    let mutable src = ([byte])::with_length(size)
    for offs in lines {
        if offs > 0 {
            src[offs - 1] = '\n'
        }
    }
    return src
}

export function test_positions(mutable t: &testing::T) {
    const DELTA = 7
    let mutable fset = new_file_set()
    for test in tests {
        if test.source != nil and test.source.length() != test.size {
            t.common.errorf("%s: inconsistent test case: got file size %d; want %d", test.filename, test.source.length(), test.size)
        }
        let mutable f = fset.add_file(test.filename, fset.base() + DELTA, test.size)
        if f.name() != test.filename {
            t.common.errorf("got filename %q; want %q", f.name(), test.filename)
        }
        if f.size() != test.size {
            t.common.errorf("%s: got file size %d; want %d", f.name(), f.size(), test.size)
        }
        if fset.file(f.pos(0)) != f {
            t.common.errorf("%s: f.Pos(0) was not found in f", f.name())
        }
        for (i, offset) in test.lines {
            f.add_line(offset)
            if f.line_count() != i + 1 {
                t.common.errorf("%s, AddLine: got line count %d; want %d", f.name(), f.line_count(), i + 1)
            }
            f.add_line(offset)
            if f.line_count() != i + 1 {
                t.common.errorf("%s, AddLine: got unchanged line count %d; want %d", f.name(), f.line_count(), i + 1)
            }
            verify_positions(t, fset, f, test.lines[0..<i + 1])
        }
        {
            let ok = f.set_lines(test.lines)
            if not ok {
                t.common.errorf("%s: SetLines failed", f.name())
            }
        }
        if f.line_count() != test.lines.length() {
            t.common.errorf("%s, SetLines: got line count %d; want %d", f.name(), f.line_count(), test.lines.length())
        }
        if not slices::equal(f.lines(), test.lines) {
            t.common.errorf("%s, Lines after SetLines(v): got %v; want %v", f.name(), f.lines(), test.lines)
        }
        verify_positions(t, fset, f, test.lines)
        let mutable src = test.source
        if src == nil {
            src = make_test_source(test.size, test.lines)
        }
        f.set_lines_for_content(src)
        if f.line_count() != test.lines.length() {
            t.common.errorf("%s, SetLinesForContent: got line count %d; want %d", f.name(), f.line_count(), test.lines.length())
        }
        verify_positions(t, fset, f, test.lines)
    }
}

export function test_line_info(t: &testing::T) {
    let mutable fset = new_file_set()
    let mutable f = fset.add_file("foo", fset.base(), 500)
    let lines = [0, 42, 77, 100, 210, 220, 277, 300, 333, 401]
    for offs in lines {
        f.add_line(offs)
        f.add_line_info(offs, "bar", 42)
    }
    {
        let mutable offs = 0
        while offs <= f.size() {
            let p = f.pos(offs)
            let (_, col) = linecol(lines, offs)
            let msg = fmt::sprintf("%s (offs = %d, p = %d)", f.name(), offs, p)
            check_pos(t, msg, f.position(f.pos(offs)), Position { filename: "bar", offset: offs, line: 42, column: col })
            check_pos(t, msg, fset.position(p), Position { filename: "bar", offset: offs, line: 42, column: col })
            offs += 1
        }
    }
}

export function test_files(mutable t: &testing::T) {
    let mutable fset = new_file_set()
    for (i, test) in tests {
        let mutable base = fset.base()
        if i % 2 == 1 {
            base = -1
        }
        fset.add_file(test.filename, base, test.size)
        let mutable j = 0
        fset.iterate(function(mutable f: &File) -> boolean {
            if f.name() != tests[j].filename {
                t.common.errorf("got filename = %s; want %s", f.name(), tests[j].filename)
            }
            j += 1
            return true
        })
        if j != i + 1 {
            t.common.errorf("got %d files; want %d", j, i + 1)
        }
    }
}

// FileSet.File should return nil if Pos is past the end of the FileSet.
export function test_file_set_past_end(mutable t: &testing::T) {
    let mutable fset = new_file_set()
    for test in tests {
        fset.add_file(test.filename, fset.base(), test.size)
    }
    {
        let f = fset.file(fset.base() as Pos)
        if f != nil {
            t.common.errorf("got %v, want nil", f)
        }
    }
}

export function test_file_set_cache_unlikely(mutable t: &testing::T) {
    let mutable fset = new_file_set()
    let mutable offsets = ({string: integer})::new()
    for test in tests {
        offsets[test.filename] = fset.base()
        fset.add_file(test.filename, fset.base(), test.size)
    }
    for (file, pos) in offsets {
        let mutable f = fset.file(pos as Pos)
        if f.name() != file {
            t.common.errorf("got %q at position %d, want %q", f.name(), pos, file)
        }
    }
}

// issue 4345. Test that concurrent use of FileSet.Pos does not trigger a
// race in the FileSet position cache.
export function test_file_set_race(t: &testing::T) {
    let mutable fset = new_file_set()
    {
        let mutable i = 0
        while i < 100 {
            fset.add_file(fmt::sprintf("file-%d", i), fset.base(), 1031)
            i += 1
        }
    }
    let max = fset.base() as int32
    let mutable stop = sync::WaitGroup {}
    let mutable r = rand::new(rand::new_source(7))
    {
        let mutable i = 0
        while i < 2 {
            let mutable r = rand::new(rand::new_source(r.int63()))
            stop.add(1)
            concurrently { function() {
                {
                    let mutable i = 0
                    while i < 1000 {
                        fset.position(r.int31n(max) as Pos)
                        i += 1
                    }
                }
                stop.done()
            }() }
            i += 1
        }
    }
    stop.wait()
}

// issue 16548. Test that concurrent use of File.AddLine and FileSet.PositionFor
// does not trigger a race in the FileSet position cache.
export function test_file_set_race2(t: &testing::T) {
    const N = 1e3
    let mutable fset = new_file_set()
    let mutable file = fset.add_file("", -1, N)
    let ch = Channel<integer>::new(2)
    concurrently { function() {
        {
            let mutable i = 0
            while i < N {
                file.add_line(i)
                i += 1
            }
        }
        ch.send(1)
    }() }
    concurrently { function() {
        let pos = file.pos(0)
        {
            let mutable i = 0
            while i < N {
                fset.position_for(pos, false)
                i += 1
            }
        }
        ch.send(1)
    }() }
    ch.receive()
    ch.receive()
}

export function test_position_for(t: &testing::T) {
    let src = "\nfoo\nb\nar\n//line :100\nfoobar\n//line bar:3\ndone\n" as [byte]
    const FILENAME = "foo"
    let mutable fset = new_file_set()
    let mutable f = fset.add_file(FILENAME, fset.base(), src.length())
    f.set_lines_for_content(src)
    for (i, offs) in f.lines_field {
        let got1 = f.position_for(f.pos(offs), false)
        let got2 = f.position_for(f.pos(offs), true)
        let got3 = f.position(f.pos(offs))
        let want = Position { filename: FILENAME, offset: offs, line: i + 1, column: 1 }
        check_pos(t, "1. PositionFor unadjusted", got1, want)
        check_pos(t, "1. PositionFor adjusted", got2, want)
        check_pos(t, "1. Position", got3, want)
    }
    // manually add //line info on lines l1, l2
    const L1 = 5
    const L2 = 7
    f.add_line_info(f.lines_field[L1 - 1], "", 100)
    f.add_line_info(f.lines_field[L2 - 1], "bar", 3)
    for (i, offs) in f.lines_field {
        let got1 = f.position_for(f.pos(offs), false)
        let want = Position { filename: FILENAME, offset: offs, line: i + 1, column: 1 }
        check_pos(t, "2. PositionFor unadjusted", got1, want)
    }
    for (i, offs) in f.lines_field {
        let got2 = f.position_for(f.pos(offs), true)
        let got3 = f.position(f.pos(offs))
        let mutable want = Position { filename: FILENAME, offset: offs, line: i + 1, column: 1 }
        let line = want.line
        if i + 1 >= L1 {
            want.filename = ""
            want.line = line - L1 + 100
        }
        if i + 1 >= L2 {
            want.filename = "bar"
            want.line = line - L2 + 3
        }
        check_pos(t, "3. PositionFor adjusted", got2, want)
        check_pos(t, "3. Position", got3, want)
    }
}

export function test_line_start(mutable t: &testing::T) {
    const SRC = "one\ntwo\nthree\n"
    let mutable fset = new_file_set()
    let mutable f = fset.add_file("input", -1, SRC.length())
    f.set_lines_for_content(SRC as [byte])
    {
        let mutable line = 1
        while line <= 3 {
            let pos = f.line_start(line)
            let position = fset.position(pos)
            if position.line != line or position.column != 1 {
                t.common.errorf("LineStart(%d) returned wrong pos %d: %s", line, pos, position)
            }
            line += 1
        }
    }
}

export function test_remove_file(mutable t: &testing::T) {
    let content_a = "this\nis\nfileA" as [byte]
    let content_b = "this\nis\nfileB" as [byte]
    let mutable fset = new_file_set()
    let mutable a = fset.add_file("fileA", -1, content_a.length())
    a.set_lines_for_content(content_a)
    let mutable b = fset.add_file("fileB", -1, content_b.length())
    b.set_lines_for_content(content_b)
    let check_pos = function(pos: Pos, want: string) {
        {
            let got = fset.position(pos).string()
            if got != want {
                t.common.errorf("Position(%d) = %s, want %s", pos, got, want)
            }
        }
    }
    let check_num_files = function(want: integer) {
        let mutable got = 0
        fset.iterate(function(_: &File) -> boolean {
            got += 1
            return true
        })
        if got != want {
            t.common.errorf("Iterate called %d times, want %d", got, want)
        }
    }
    let apos3 = a.pos(3)
    let bpos3 = b.pos(3)
    check_pos(apos3, "fileA:1:4")
    check_pos(bpos3, "fileB:1:4")
    check_num_files(2)
    fset.remove_file(a)
    check_pos(apos3, "-")
    check_pos(bpos3, "fileB:1:4")
    check_num_files(1)
    fset.remove_file(a)
    check_pos(apos3, "-")
    check_pos(bpos3, "fileB:1:4")
    check_num_files(1)
}

export function test_file_add_line_column_info(mutable t: &testing::T) {
    const FILENAME = "test.go"
    const FILESIZE = 100
    let tests: [struct { name: string, infos: [LineInfo], want: [LineInfo] }] = [
        struct { name: string, infos: [LineInfo], want: [LineInfo] } { name: "normal", infos: [LineInfo { offset: 10, filename: FILENAME, line: 2, column: 1 }, LineInfo { offset: 50, filename: FILENAME, line: 3, column: 1 }, LineInfo { offset: 80, filename: FILENAME, line: 4, column: 2 }], want: [LineInfo { offset: 10, filename: FILENAME, line: 2, column: 1 }, LineInfo { offset: 50, filename: FILENAME, line: 3, column: 1 }, LineInfo { offset: 80, filename: FILENAME, line: 4, column: 2 }] },
        struct { name: string, infos: [LineInfo], want: [LineInfo] } { name: "offset1 == file size", infos: [LineInfo { offset: FILESIZE, filename: FILENAME, line: 2, column: 1 }], want: nil },
        struct { name: string, infos: [LineInfo], want: [LineInfo] } { name: "offset1 > file size", infos: [LineInfo { offset: FILESIZE + 1, filename: FILENAME, line: 2, column: 1 }], want: nil },
        struct { name: string, infos: [LineInfo], want: [LineInfo] } { name: "offset2 == file size", infos: [LineInfo { offset: 10, filename: FILENAME, line: 2, column: 1 }, LineInfo { offset: FILESIZE, filename: FILENAME, line: 3, column: 1 }], want: [LineInfo { offset: 10, filename: FILENAME, line: 2, column: 1 }] },
        struct { name: string, infos: [LineInfo], want: [LineInfo] } { name: "offset2 > file size", infos: [LineInfo { offset: 10, filename: FILENAME, line: 2, column: 1 }, LineInfo { offset: FILESIZE + 1, filename: FILENAME, line: 3, column: 1 }], want: [LineInfo { offset: 10, filename: FILENAME, line: 2, column: 1 }] },
        struct { name: string, infos: [LineInfo], want: [LineInfo] } { name: "offset2 == offset1", infos: [LineInfo { offset: 10, filename: FILENAME, line: 2, column: 1 }, LineInfo { offset: 10, filename: FILENAME, line: 3, column: 1 }], want: [LineInfo { offset: 10, filename: FILENAME, line: 2, column: 1 }] },
        struct { name: string, infos: [LineInfo], want: [LineInfo] } { name: "offset2 < offset1", infos: [LineInfo { offset: 10, filename: FILENAME, line: 2, column: 1 }, LineInfo { offset: 9, filename: FILENAME, line: 3, column: 1 }], want: [LineInfo { offset: 10, filename: FILENAME, line: 2, column: 1 }] }
    ]
    for test in tests {
        t.run(test.name, function(mutable t: &testing::T) {
            let mutable fs = new_file_set()
            let mutable f = fs.add_file(FILENAME, -1, FILESIZE)
            for info in test.infos {
                f.add_line_column_info(info.offset, info.filename, info.line, info.column)
            }
            if not slices::equal(f.infos, test.want) {
                t.common.errorf("\ngot %+v, \nwant %+v", f.infos, test.want)
            }
        })
    }
}

export function test_issue57490(mutable t: &testing::T) {
    if DEBUG {
        defer function() {
            if recover() == nil {
                t.common.errorf("got no panic")
            }
        }()
    }
    const FSIZE = 5
    let mutable fset = new_file_set()
    let base = fset.base()
    let mutable f = fset.add_file("f", base, FSIZE)
    {
        let got = f.offset(NO_POS)
        if got != 0 {
            t.common.errorf("offset = %d, want %d", got, 0)
        }
    }
    {
        let got = f.offset((-1) as Pos)
        if got != 0 {
            t.common.errorf("offset = %d, want %d", got, 0)
        }
    }
    {
        let got = f.offset((base + FSIZE + 1) as Pos)
        if got != FSIZE {
            t.common.errorf("offset = %d, want %d", got, FSIZE)
        }
    }
    {
        let got = f.pos(-1)
        if got != base as Pos {
            t.common.errorf("pos = %d, want %d", got, base)
        }
    }
    {
        let got = f.pos(FSIZE + 1)
        if got != (base + FSIZE) as Pos {
            t.common.errorf("pos = %d, want %d", got, base + FSIZE)
        }
    }
    let mutable want = fmt::sprintf("%s:1:1", f.name())
    {
        let got = f.position((-1) as Pos).string()
        if got != want {
            t.common.errorf("position = %s, want %s", got, want)
        }
    }
    want = fmt::sprintf("%s:1:%d", f.name(), FSIZE + 1)
    {
        let got = f.position((FSIZE + 1) as Pos).string()
        if got != want {
            t.common.errorf("position = %s, want %s", got, want)
        }
    }
    // check invariants
    const XSIZE = FSIZE + 5
    {
        let mutable offset = -XSIZE
        while offset < XSIZE {
            let want1 = f.offset((f.base_field + offset) as Pos)
            {
                let got = f.offset(f.pos(offset))
                if got != want1 {
                    t.common.errorf("offset = %d, want %d", got, want1)
                }
            }
            let want2 = f.pos(offset)
            {
                let got = f.pos(f.offset(want2))
                if got != want2 {
                    t.common.errorf("pos = %d, want %d", got, want2)
                }
            }
            offset += 1
        }
    }
}

export function test_file_set_add_existing_files(mutable t: &testing::T) {
    let mutable fset = new_file_set()
    let check = function(descr: string, want: string) {
        t.common.helper()
        {
            let got = fset_string(fset)
            if got != want {
                t.common.errorf("%s: got %s, want %s", descr, got, want)
            }
        }
    }
    let file_a = fset.add_file("A", -1, 3)
    let file_b = fset.add_file("B", -1, 5)
    _ = file_b
    check("after AddFile [AB]", "{A:1-4 B:5-10}")
    fset.add_existing_files()
    check("after AddExistingFiles []", "{A:1-4 B:5-10}")
    let file_c = new_file_set().add_file("C", 100, 5)
    let file_d = new_file_set().add_file("D", 200, 5)
    fset.add_existing_files(file_c, file_a, file_d, file_c)
    check("after AddExistingFiles [CADC]", "{A:1-4 B:5-10 C:100-105 D:200-205}")
    let file_e = fset.add_file("E", -1, 3)
    _ = file_e
    check("after AddFile [E]", "{A:1-4 B:5-10 C:100-105 D:200-205 E:206-209}")
}

function fset_string(mutable fset: &FileSet) -> string {
    let mutable buf = strings::Builder {}
    buf.write_rune('{')
    let mutable sep = ""
    fset.iterate(function(mutable f: &File) -> boolean {
        fmt::fprintf(&buf, "%s%s:%d-%d", sep, f.name(), f.base(), f.end())
        sep = " "
        return true
    })
    buf.write_rune('}')
    return buf.string()
}

// Test that File() does not return the already removed file, while used concurrently.
export function test_remove_file_race(mutable t: &testing::T) {
    let mutable fset = new_file_set()
    let mutable files: [&File] = nil
    for i in 0..<20000 {
        let f = fset.add_file("f", -1, (i + 1) * 10)
        files = files.appending(f)
    }
    let race1 = Channel<&File>::new()
    let race2 = Channel<&File>::new()
    let start = Channel<struct {}>::new()
    concurrently { function() {
        for f in files {
            start.receive()
            race1.send(f)
            race2.send(f)
        }
        start.receive()
        race1.close()
        race2.close()
    }() }
    concurrently { function() {
        for f in race1 {
            fset.file((f.base() as Pos) + 5)
        }
    }() }
    start.send(struct {})
    for f in race2 {
        fset.remove_file(f)
        let got = fset.file((f.base() as Pos) + 5)
        if got != nil {
            t.common.fatalf("file was not removed correctly")
        }
        start.send(struct {})
    }
}

export function test_removed_file_file_returns_nil(mutable t: &testing::T) {
    let mutable fset = new_file_set()
    let mutable files: [&File] = nil
    for i in 0..<1000 {
        let f = fset.add_file("f", -1, (i + 1) * 100)
        files = files.appending(f)
    }
    rand::shuffle(files.length(), function(i: integer, j: integer) {
        (files[i], files[j]) = (files[j], files[i])
    })
    for f in files {
        fset.remove_file(f)
        {
            let mutable got = fset.file((f.base() as Pos) + 10)
            if got != nil {
                t.common.fatalf("file was not removed correctly; got file with base: %v", got.base())
            }
        }
    }
}

export function test_file_end(mutable t: &testing::T) {
    let mutable f = new_file_set().add_file("a.go", 100, 42)
    let got = fmt::sprintf("%d, %d", f.base(), f.end())
    {
        let want = "100, 142"
        if got != want {
            t.common.errorf("Base, End = %s, want %s", got, want)
        }
    }
}

export function test_file_string(mutable t: &testing::T) {
    let mutable f = new_file_set().add_file("a.go", 100, 42)
    let got = f.string()
    {
        let want = "a.go(100-142)"
        if got != want {
            t.common.errorf("String = %q, want %q", got, want)
        }
    }
}
