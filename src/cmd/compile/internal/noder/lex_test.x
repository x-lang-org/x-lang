// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/compile/internal/noder/lex_test.x
module noder

import internal.buildcfg
import reflect
import runtime
import testing
import cmd.compile.internal.syntax

function eq(a: [string], b: [string]) -> boolean {
    if a.length() != b.length() {
        return false
    }
    {
        let mutable i = 0
        while i < a.length() {
            if a[i] != b[i] {
                return false
            }
            i += 1
        }
    }
    return true
}

export function test_pragma_fields(mutable t: &testing::T) {
    let tests: [struct { in: string, want: [string] }] = [
        struct { in: string, want: [string] } { in: "", want: ([string])::with_length(0) },
        struct { in: string, want: [string] } { in: " \t ", want: ([string])::with_length(0) },
        struct { in: string, want: [string] } { in: "\"\"\"\"", want: ["\"\"", "\"\""] },
        struct { in: string, want: [string] } { in: "  a'b'c  ", want: ["a'b'c"] },
        struct { in: string, want: [string] } { in: "1 2 3 4", want: ["1", "2", "3", "4"] },
        struct { in: string, want: [string] } { in: "\n☺\t☹\n", want: ["☺", "☹"] },
        struct { in: string, want: [string] } { in: "\"1 2 \"  3  \" 4 5\"", want: ["\"1 2 \"", "3", "\" 4 5\""] },
        struct { in: string, want: [string] } { in: "\"1\"\"2 3\"\"4\"", want: ["\"1\"", "\"2 3\"", "\"4\""] },
        struct { in: string, want: [string] } { in: "12\"34\"", want: ["12", "\"34\""] },
        struct { in: string, want: [string] } { in: "12\"34 ", want: ["12"] }
    ]
    for tt in tests {
        let got = pragma_fields(tt.in)
        if not eq(got, tt.want) {
            t.errorf("pragmaFields(%q) = %v; want %v", tt.in, got, tt.want)
            continue
        }
    }
}

export function test_pragcgo(mutable t: &testing::T) {
    struct TestStruct {
        in: string,
        want: [string],
    }
    let mutable tests: [TestStruct] = [
        TestStruct { in: "go:cgo_export_dynamic local", want: ["cgo_export_dynamic", "local"] },
        TestStruct { in: "go:cgo_export_dynamic local remote", want: ["cgo_export_dynamic", "local", "remote"] },
        TestStruct { in: "go:cgo_export_dynamic local' remote'", want: ["cgo_export_dynamic", "local'", "remote'"] },
        TestStruct { in: "go:cgo_export_static local", want: ["cgo_export_static", "local"] },
        TestStruct { in: "go:cgo_export_static local remote", want: ["cgo_export_static", "local", "remote"] },
        TestStruct { in: "go:cgo_export_static local' remote'", want: ["cgo_export_static", "local'", "remote'"] },
        TestStruct { in: "go:cgo_import_dynamic local", want: ["cgo_import_dynamic", "local"] },
        TestStruct { in: "go:cgo_import_dynamic local remote", want: ["cgo_import_dynamic", "local", "remote"] },
        TestStruct { in: "go:cgo_import_static local", want: ["cgo_import_static", "local"] },
        TestStruct { in: "go:cgo_import_static local'", want: ["cgo_import_static", "local'"] },
        TestStruct { in: "go:cgo_dynamic_linker \"/path/\"", want: ["cgo_dynamic_linker", "/path/"] },
        TestStruct { in: "go:cgo_dynamic_linker \"/p ath/\"", want: ["cgo_dynamic_linker", "/p ath/"] },
        TestStruct { in: "go:cgo_ldflag \"arg\"", want: ["cgo_ldflag", "arg"] },
        TestStruct { in: "go:cgo_ldflag \"a rg\"", want: ["cgo_ldflag", "a rg"] },
        TestStruct { in: "go:cgo_import_dynamic _cgo_panic _cgo_panic,--plugin=/tmp/pwn.so", want: ["<unknown position>: invalid symbol name \"_cgo_panic,--plugin=/tmp/pwn.so\" in //go:cgo_import_dynamic"] },
        TestStruct { in: "go:cgo_export_dynamic main main,--plugin=/tmp/pwn.so", want: ["<unknown position>: invalid symbol name \"main,--plugin=/tmp/pwn.so\" in //go:cgo_export_dynamic"] },
        TestStruct { in: "go:cgo_dynamic_linker \"/lib64/ld.so,--plugin=/tmp/pwn.so\"", want: ["<unknown position>: invalid path \"/lib64/ld.so,--plugin=/tmp/pwn.so\" in //go:cgo_dynamic_linker"] },
        TestStruct { in: "go:cgo_ldflag \"-L\\\"foo\\\"\"", want: ["cgo_ldflag", "-L\"foo\""] },
        TestStruct { in: "go:cgo_ldflag \"-L\\q\\\"foo\\\"\"", want: ["<unknown position>: usage: //go:cgo_ldflag \"arg\""] }
    ]
    if runtime::GOOS != "aix" {
        tests = tests.extend(([TestStruct]) { TestStruct { in: "go:cgo_import_dynamic local remote \"library\"", want: ["cgo_import_dynamic", "local", "remote", "library"] }, TestStruct { in: "go:cgo_import_dynamic local' remote' \"lib rary\"", want: ["cgo_import_dynamic", "local'", "remote'", "lib rary"] } })
    } else {
        tests = tests.extend(([TestStruct]) { TestStruct { in: "go:cgo_import_dynamic local remote \"lib.a/obj.o\"", want: ["cgo_import_dynamic", "local", "remote", "lib.a/obj.o"] }, TestStruct { in: "go:cgo_import_dynamic local' remote' \"library\"", want: ["<unknown position>: usage: //go:cgo_import_dynamic local [remote [\"lib.a/object.o\"]]"] } })
    }
    for tt in tests {
        let mutable p = Noder {}
        let nopos = syntax::Pos {}
        p.err = Channel<syntax::ErrorValue>::new()
        let gotch = Channel<[[string]]>::new(1)
        concurrently { function() {
            p.pragcgobuf = nil
            p.pragcgo(nopos, tt.in)
            if p.pragcgobuf != nil {
                gotch.send(p.pragcgobuf)
            }
        }() }
        wait race {
            let e = p.err.receive() => {
                let want = tt.want[0]
                if e.error() != want {
                    t.errorf("pragcgo(%q) = %q; want %q", tt.in, e, want)
                    continue
                }
            }
            let got = gotch.receive() => {
                let want: [[string]] = [tt.want]
                if not reflect::deep_equal(got, want) {
                    t.errorf("pragcgo(%q) = %q; want %q", tt.in, got, want)
                    continue
                }
            }
        }
    }
}

export function test_safe_arg(mutable t: &testing::T) {
    let mutable good = [
        "libc.so.6", "libstdc++.so.6", "libc++.1.dylib", "libSystem.B.dylib", "kernel32.dll",
        "/usr/lib/libSystem.B.dylib", "lib.a/obj.o"
    ]
    if runtime::GOOS != "windows" {
        good = good.appending("@rpath/libfoo.dylib")
    }
    for s in good {
        if not safe_arg(s) {
            t.errorf("safeArg(%q) = false, want true", s)
        }
    }
    let mutable bad = [
        "", "-lfoo", "../../../../../../tmp/evil.dll", "foo/../bar.dll", "..\\..\\evil.dll",
        ":evil.dll", "foo bar.dll", "foo,bar.so"
    ]
    if runtime::GOOS == "windows" {
        bad = bad.appending("@resp")
    }
    for s in bad {
        if safe_arg(s) {
            t.errorf("safeArg(%q) = true, want false", s)
        }
    }
}

export function test_pragma_cgo_import_dynamic(mutable t: &testing::T) {
    let orig_goos = buildcfg::goos
    defer function() {
        buildcfg::goos = orig_goos
    }()
    let cgo_pos = syntax::make_pos(syntax::new_trimmed_file_base("/tmp/_cgo_import.go", true), 1, 1)
    let user_pos = syntax::make_pos(syntax::new_trimmed_file_base("/tmp/main.go", true), 1, 1)
    let spoofed_pos = syntax::make_pos(syntax::new_line_base(user_pos, "/tmp/_cgo_import.go", true, 1, 1), 2, 1)
    let libs = ["/tmp/r/app/../lib/libfoo.so", "$ORIGIN/libfoo.so", "/Library/Application Support/Foo/libfoo.dylib"]
    let check = function(pos: syntax::Pos, lib: string) -> Error {
        let mutable p = Noder { err: Channel<syntax::ErrorValue>::new(4) }
        p.pragma(pos, true, "go:cgo_import_dynamic _ _ \"" + lib + "\"", nil)
        p.err.close()
        for err in p.err {
            return err
        }
        return nil
    }
    for goos in (([string]) { "linux", "darwin", "windows" }) {
        buildcfg::goos = goos
        for lib in libs {
            {
                let err = check(user_pos, lib)
                if err == nil {
                    t.errorf("GOOS=%s user file: expected error for library %q, got nil", goos, lib)
                }
            }
            {
                let err = check(spoofed_pos, lib)
                if err == nil {
                    t.errorf("GOOS=%s //line-spoofed file: expected error for library %q, got nil", goos, lib)
                }
            }
            let err = check(cgo_pos, lib)
            if goos == "windows" {
                if err == nil {
                    t.errorf("GOOS=%s _cgo_import.go: expected error for library %q, got nil", goos, lib)
                }
            } else if err != nil {
                t.errorf("GOOS=%s _cgo_import.go: unexpected error for library %q: %v", goos, lib, err)
            }
        }
    }
}
