// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/debug/dwarf/line_test.x
module dwarf_test

import debug.dwarf as .
import io
import strings
import testing
import debug.dwarf as dwarf_pkg

let file1_c = &LineFile { name: "/home/austin/go.dev/src/debug/dwarf/testdata/line1.c" }

let file1_h = &LineFile { name: "/home/austin/go.dev/src/debug/dwarf/testdata/line1.h" }

let file2_c = &LineFile { name: "/home/austin/go.dev/src/debug/dwarf/testdata/line2.c" }

export function test_line_elfgcc(t: &testing::T) {
    let want: [LineEntry] = [
        dwarf_pkg::LineEntry { address: 0x40059d, file: file1_h, line: 2, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x4005a5, file: file1_h, line: 2, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x4005b4, file: file1_h, line: 5, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x4005bd, file: file1_h, line: 6, is_stmt: true, discriminator: 2 },
        dwarf_pkg::LineEntry { address: 0x4005c7, file: file1_h, line: 5, is_stmt: true, discriminator: 2 },
        dwarf_pkg::LineEntry { address: 0x4005cb, file: file1_h, line: 5, is_stmt: false, discriminator: 1 },
        dwarf_pkg::LineEntry { address: 0x4005d1, file: file1_h, line: 7, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x4005e7, file: file1_c, line: 6, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x4005eb, file: file1_c, line: 7, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x4005f5, file: file1_c, line: 8, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x4005ff, file: file1_c, line: 9, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x400601, end_sequence: true },
        dwarf_pkg::LineEntry { address: 0x400601, file: file2_c, line: 4, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x400605, file: file2_c, line: 5, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x40060f, file: file2_c, line: 6, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x400611, end_sequence: true }
    ]
    let files: [[&LineFile]] = [[nil, file1_h, file1_c], [nil, file2_c]]
    test_line_table(t, want, files, elf_data(t, "testdata/line-gcc.elf"))
}

export function test_line_elfgcc_zstd(t: &testing::T) {
    let zfile1_h = &LineFile { name: "/home/iant/go/src/debug/dwarf/testdata/line1.h" }
    let zfile1_c = &LineFile { name: "/home/iant/go/src/debug/dwarf/testdata/line1.c" }
    let zfile2_c = &LineFile { name: "/home/iant/go/src/debug/dwarf/testdata/line2.c" }
    let want: [LineEntry] = [
        dwarf_pkg::LineEntry { address: 0x401126, file: zfile1_h, line: 2, column: 1, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x40112a, file: zfile1_h, line: 5, column: 8, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x401131, file: zfile1_h, line: 5, column: 2, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x401133, file: zfile1_h, line: 6, column: 10, is_stmt: true, discriminator: 3 },
        dwarf_pkg::LineEntry { address: 0x40113d, file: zfile1_h, line: 5, column: 22, is_stmt: true, discriminator: 3 },
        dwarf_pkg::LineEntry { address: 0x401141, file: zfile1_h, line: 5, column: 15, is_stmt: true, discriminator: 1 },
        dwarf_pkg::LineEntry { address: 0x401147, file: zfile1_h, line: 7, column: 1, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x40114b, file: zfile1_c, line: 6, column: 1, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x40114f, file: zfile1_c, line: 7, column: 2, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x401159, file: zfile1_c, line: 8, column: 2, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x401168, file: zfile1_c, line: 9, column: 1, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x40116a, end_sequence: true },
        dwarf_pkg::LineEntry { address: 0x40116a, file: zfile2_c, line: 4, column: 1, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x40116e, file: zfile2_c, line: 5, column: 2, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x40117d, file: zfile2_c, line: 6, column: 1, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x401180, end_sequence: true }
    ]
    let files: [[&LineFile]] = [[zfile1_c, zfile1_h, zfile1_c], [zfile2_c, zfile2_c]]
    test_line_table(t, want, files, elf_data(t, "testdata/line-gcc-zstd.elf"))
}

export function test_line_gcc_windows(t: &testing::T) {
    let to_windows = function(lf: &LineFile) -> &LineFile {
        let mutable lf2 = *lf
        lf2.name = strings::replace_all(lf2.name, "/home/austin/go.dev/", "C:\\workdir\\go\\")
        lf2.name = strings::replace_all(lf2.name, "/", "\\")
        return &lf2
    }
    let file1_c_1 = to_windows(file1_c)
    let file1_h_1 = to_windows(file1_h)
    let file2_c_1 = to_windows(file2_c)
    let want: [LineEntry] = [
        dwarf_pkg::LineEntry { address: 0x401530, file: file1_h_1, line: 2, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x401538, file: file1_h_1, line: 5, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x401541, file: file1_h_1, line: 6, is_stmt: true, discriminator: 3 },
        dwarf_pkg::LineEntry { address: 0x40154b, file: file1_h_1, line: 5, is_stmt: true, discriminator: 3 },
        dwarf_pkg::LineEntry { address: 0x40154f, file: file1_h_1, line: 5, is_stmt: false, discriminator: 1 },
        dwarf_pkg::LineEntry { address: 0x401555, file: file1_h_1, line: 7, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x40155b, file: file1_c_1, line: 6, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x401563, file: file1_c_1, line: 6, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x401568, file: file1_c_1, line: 7, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x40156d, file: file1_c_1, line: 8, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x401572, file: file1_c_1, line: 9, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x401578, end_sequence: true },
        dwarf_pkg::LineEntry { address: 0x401580, file: file2_c_1, line: 4, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x401588, file: file2_c_1, line: 5, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x401595, file: file2_c_1, line: 6, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x40159b, end_sequence: true }
    ]
    let files: [[&LineFile]] = [[nil, file1_h_1, file1_c_1], [nil, file2_c_1]]
    test_line_table(t, want, files, pe_data(t, "testdata/line-gcc-win.bin"))
}

export function test_line_elf_clang(t: &testing::T) {
    let want: [LineEntry] = [
        dwarf_pkg::LineEntry { address: 0x400530, file: file1_c, line: 6, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x400534, file: file1_c, line: 7, is_stmt: true, prologue_end: true },
        dwarf_pkg::LineEntry { address: 0x400539, file: file1_c, line: 8, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x400545, file: file1_c, line: 9, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x400550, file: file1_h, line: 2, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x400554, file: file1_h, line: 5, is_stmt: true, prologue_end: true },
        dwarf_pkg::LineEntry { address: 0x400568, file: file1_h, line: 6, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x400571, file: file1_h, line: 5, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x400581, file: file1_h, line: 7, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x400583, end_sequence: true },
        dwarf_pkg::LineEntry { address: 0x400590, file: file2_c, line: 4, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x4005a0, file: file2_c, line: 5, is_stmt: true, prologue_end: true },
        dwarf_pkg::LineEntry { address: 0x4005a7, file: file2_c, line: 6, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x4005b0, end_sequence: true }
    ]
    let files: [[&LineFile]] = [[nil, file1_c, file1_h], [nil, file2_c]]
    test_line_table(t, want, files, elf_data(t, "testdata/line-clang.elf"))
}

export function test_line_rnglists(t: &testing::T) {
    let file = &LineFile { name: "/usr/local/google/home/iant/foo.c" }
    let want: [LineEntry] = [
        dwarf_pkg::LineEntry { address: 0x401020, file: file, line: 12, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x401020, file: file, line: 13, column: 12, is_stmt: true, prologue_end: true },
        dwarf_pkg::LineEntry { address: 0x401022, file: file, line: 13, column: 7 },
        dwarf_pkg::LineEntry { address: 0x401024, file: file, line: 17, column: 1, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x401027, file: file, line: 16, column: 10, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x40102c, end_sequence: true },
        dwarf_pkg::LineEntry { address: 0x401000, file: file, line: 2, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x401000, file: file, line: 6, column: 17, is_stmt: true, prologue_end: true },
        dwarf_pkg::LineEntry { address: 0x401002, file: file, line: 6, column: 3 },
        dwarf_pkg::LineEntry { address: 0x401019, file: file, line: 9, column: 3, is_stmt: true },
        dwarf_pkg::LineEntry { address: 0x40101a, file: file, line: 0, column: 3 },
        dwarf_pkg::LineEntry { address: 0x40101c, file: file, line: 9, column: 3 },
        dwarf_pkg::LineEntry { address: 0x40101d, end_sequence: true }
    ]
    let files: [[&LineFile]] = [[file]]
    test_line_table(t, want, files, elf_data(t, "testdata/rnglistx.elf"))
}

export function test_line_seek(mutable t: &testing::T) {
    let mutable d = elf_data(t, "testdata/line-gcc.elf")
    let (cu, mutable err) = d.reader().next()
    if err != nil {
        t.fatal("d.Reader().Next:", err)
    }
    let (mutable lr, _re_0_1) = d.line_reader(cu)
    err = _re_0_1
    if err != nil {
        t.fatal("d.LineReader:", err)
    }
    let mutable line: LineEntry = dwarf_pkg::LineEntry {}
    let mutable pos_table: [LineReaderPos] = nil
    let mutable table: [LineEntry] = nil
    loop {
        pos_table = pos_table.appending(lr.tell())
        let err = lr.next(&line)
        if err != nil {
            if err == io::eof {
                break
            }
            t.fatal("lr.Next:", err)
        }
        table = table.appending(line)
    }
    lr.reset()
    {
        let err = lr.next(&line)
        if err != nil {
            t.fatal("lr.Next after Reset failed:", err)
        } else if line != table[0] {
            t.fatal("lr.Next after Reset returned", line, "instead of", table[0])
        }
    }
    {
        let mutable i = pos_table.length() - 1
        while i >= 0 {
            lr.seek(pos_table[i])
            let err = lr.next(&line)
            if i == pos_table.length() - 1 {
                if err != io::eof {
                    t.fatal("expected io.EOF after seek to end, got", err)
                }
            } else if err != nil {
                t.fatal("lr.Next after seek to", pos_table[i], "failed:", err)
            } else if line != table[i] {
                t.fatal("lr.Next after seek to", pos_table[i], "returned", line, "instead of", table[i])
            }
            i -= 1
        }
    }
    {
        let err = lr.seek_pc(table[0].address - 1, &line)
        if err != err_unknown_pc {
            t.fatalf("lr.SeekPC to %#x returned %v instead of ErrUnknownPC", table[0].address - 1, err)
        }
    }
    for (i, test_line) in table {
        if test_line.end_sequence {
            {
                let err = lr.seek_pc(test_line.address, &line)
                if err != err_unknown_pc {
                    t.fatalf("lr.SeekPC to %#x returned %v instead of ErrUnknownPC", test_line.address, err)
                }
            }
            continue
        }
        let next_pc = table[i + 1].address
        {
            let mutable pc = test_line.address
            while pc < next_pc {
                {
                    let err = lr.seek_pc(pc, &line)
                    if err != nil {
                        t.fatalf("lr.SeekPC to %#x failed: %v", pc, err)
                    } else if line != test_line {
                        t.fatalf("lr.SeekPC to %#x returned %v instead of %v", pc, line, test_line)
                    }
                }
                pc += 1
            }
        }
    }
}

function test_line_table(mutable t: &testing::T, want: [LineEntry], mutable files: [[&LineFile]], mutable d: &Data) {
    let mutable got: [LineEntry] = nil
    let mutable dr = d.reader()
    loop {
        let (mutable ent, mutable err) = dr.next()
        if err != nil {
            t.fatal("dr.Next:", err)
        } else if ent == nil {
            break
        }
        if ent.tag != TAG_COMPILE_UNIT {
            dr.skip_children()
            continue
        }
        let name = assert_as<string>(ent.val(ATTR_NAME))
        let ignore = strings::has_prefix(name, "C:/crossdev/") or strings::has_prefix(name, "../../")
        let (mutable lr, _re_1_1) = d.line_reader(ent)
        err = _re_1_1
        if err != nil {
            t.fatal("d.LineReader:", err)
        } else if lr == nil {
            continue
        }
        loop {
            let mutable line: LineEntry = dwarf_pkg::LineEntry {}
            let err = lr.next(&line)
            if err != nil {
                if err == io::eof {
                    break
                }
                t.fatal("lr.Next:", err)
            }
            if ignore {
                continue
            }
            got = got.appending(line)
        }
        if not ignore {
            if not compare_files(files[0], lr.files()) {
                t.log("File tables do not match. Got:")
                dump_files(t, lr.files())
                t.log("Want:")
                dump_files(t, files[0])
                t.fail()
            }
            files = files[1..]
        }
    }
    if not compare_lines(t, got, want) {
        t.log("Line tables do not match. Got:")
        dump_lines(t, got)
        t.log("Want:")
        dump_lines(t, want)
        t.fail_now()
    }
}

function compare_files(a: [&LineFile], b: [&LineFile]) -> boolean {
    if a.length() != b.length() {
        return false
    }
    for i in 0..<a.length() {
        if a[i] == nil and b[i] == nil {
            continue
        }
        if a[i] != nil and b[i] != nil and a[i].name == b[i].name {
            continue
        }
        return false
    }
    return true
}

function dump_files(mutable t: &testing::T, files: [&LineFile]) {
    for (i, f) in files {
        let mutable name = "<nil>"
        if f != nil {
            name = f.name
        }
        t.logf("  %d %s", i, name)
    }
}

function compare_lines(mutable t: &testing::T, a: [LineEntry], b: [LineEntry]) -> boolean {
    t.helper()
    if a.length() != b.length() {
        t.errorf("len(a) == %d, len(b) == %d", a.length(), b.length())
        return false
    }
    for i in 0..<a.length() {
        let mutable al = a[i]
        let mutable bl = b[i]
        if al.end_sequence and bl.end_sequence and al.address == bl.address {
            continue
        }
        if al.file.name != bl.file.name {
            t.errorf("%d: name %v != name %v", i, al.file.name, bl.file.name)
            return false
        }
        al.file = nil
        bl.file = nil
        if al != bl {
            t.errorf("%d: %#v != %#v", i, al, bl)
            return false
        }
    }
    return true
}

function dump_lines(mutable t: &testing::T, lines: [LineEntry]) {
    for l in lines {
        t.logf("  %+v File:%+v", l, l.file)
    }
}

struct JoinTest {
    dirname: string,
    filename: string,
    path: string,
}

let join_tests: [JoinTest] = [
    JoinTest { dirname: "a", filename: "b", path: "a/b" },
    JoinTest { dirname: "a", filename: "", path: "a" },
    JoinTest { dirname: "", filename: "b", path: "b" },
    JoinTest { dirname: "/a", filename: "b", path: "/a/b" },
    JoinTest { dirname: "/a/", filename: "b", path: "/a/b" },
    JoinTest { dirname: "C:\\Windows\\", filename: "System32", path: "C:\\Windows\\System32" },
    JoinTest { dirname: "C:\\Windows\\", filename: "", path: "C:\\Windows\\" },
    JoinTest { dirname: "C:\\", filename: "Windows", path: "C:\\Windows" },
    JoinTest { dirname: "C:\\Windows\\", filename: "C:System32", path: "C:\\Windows\\System32" },
    JoinTest { dirname: "C:\\Windows", filename: "a/b", path: "C:\\Windows\\a/b" },
    JoinTest { dirname: "\\\\host\\share\\", filename: "foo", path: "\\\\host\\share\\foo" },
    JoinTest { dirname: "\\\\host\\share\\", filename: "foo\\bar", path: "\\\\host\\share\\foo\\bar" },
    JoinTest { dirname: "//host/share/", filename: "foo/bar", path: "//host/share/foo/bar" },
    JoinTest { dirname: "c:/workdir/go/src/x", filename: "y.go", path: "c:/workdir/go/src/x/y.go" },
    JoinTest { dirname: "d:/some/thing/", filename: "b.go", path: "d:/some/thing/b.go" },
    JoinTest { dirname: "e:\\blah\\", filename: "foo.c", path: "e:\\blah\\foo.c" },
    JoinTest { dirname: "C:", filename: "a", path: "C:a" },
    JoinTest { dirname: "C:", filename: "a\\b", path: "C:a\\b" },
    JoinTest { dirname: "C:.", filename: "a", path: "C:.\\a" },
    JoinTest { dirname: "C:a", filename: "b", path: "C:a\\b" }
]

export function test_path_join(mutable t: &testing::T) {
    for test in join_tests {
        let got = path_join(test.dirname, test.filename)
        if test.path != got {
            t.errorf("pathJoin(%q, %q) = %q, want %q", test.dirname, test.filename, got, test.path)
        }
    }
}
