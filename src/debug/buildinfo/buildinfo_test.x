// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/debug/buildinfo/buildinfo_test.go
module buildinfo_test

import bytes
import debug.buildinfo
import debug.pe
import encoding.binary
import flag
import fmt
import internal.obscuretestdata
import internal.testenv
import os
import os.exec
import path
import path.filepath
import regexp
import runtime
import strings
import testing

let flag_all = flag::bool("all", false, "test all supported GOOS/GOARCH platforms, instead of only the current platform")

// test_read_file confirms that ReadFile can read build information from binaries
// on supported target platforms. It builds a trivial binary on the current
// platforms (or all platforms if -all is set) in various configurations and
// checks that build information can or cannot be read.
export function test_read_file(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("test requires compiling and linking, which may be slow")
    }
    testenv::must_have_go_build(t)
    struct Platform {
        goos: string,
        goarch: string,
    }
    let mutable platforms: [Platform] = [
        Platform { goos: "aix", goarch: "ppc64" }, Platform { goos: "darwin", goarch: "amd64" },
        Platform { goos: "darwin", goarch: "arm64" }, Platform { goos: "linux", goarch: "386" },
        Platform { goos: "linux", goarch: "amd64" }, Platform { goos: "windows", goarch: "386" },
        Platform { goos: "windows", goarch: "amd64" }
    ]
    let runtime_platform = Platform { goos: runtime::GOOS, goarch: runtime::GOARCH }
    let mutable have_runtime_platform = false
    for p in platforms {
        if p == runtime_platform {
            have_runtime_platform = true
            break
        }
    }
    if not have_runtime_platform {
        platforms = platforms.appending(runtime_platform)
    }
    let mutable build_modes = ["pie", "exe"]
    if testenv::has_cgo() {
        build_modes = build_modes.appending("c-shared")
    }
    let badmode = function(goos: string, goarch: string, buildmode: string) -> string {
        return fmt::sprintf("-buildmode=%s not supported on %s/%s", buildmode, goos, goarch)
    }
    let build_with_modules = function(mutable t: &testing::T, goos: string, goarch: string, buildmode: string) -> string {
        let dir = t.common.temp_dir()
        let gomod_path = filepath::join(dir, "go.mod")
        let gomod_data = "module example.com/m\ngo 1.18\n" as [byte]
        {
            let err = os::write_file(gomod_path, gomod_data, 0o666)
            if err != nil {
                t.common.fatal(err)
            }
        }
        let hello_path = filepath::join(dir, "hello.go")
        let hello_data = "package main\nfunc main() {}\n" as [byte]
        {
            let err = os::write_file(hello_path, hello_data, 0o666)
            if err != nil {
                t.common.fatal(err)
            }
        }
        let out_path = filepath::join(dir, path::base(t.common.name()))
        let mutable cmd = exec::command(testenv::go_tool_path(t), "build", "-o=" + out_path, "-buildmode=" + buildmode)
        cmd.dir = dir
        cmd.env = os::environ().appending_all(["GO111MODULE=on", "GOOS=" + goos, "GOARCH=" + goarch])
        let mutable stderr = &strings::Builder {}
        cmd.stderr = stderr
        {
            let err = cmd.run()
            if err != nil {
                {
                    let badmode_msg = badmode(goos, goarch, buildmode)
                    if strings::contains(stderr.string(), badmode_msg) {
                        t.common.skip(badmode_msg)
                    }
                }
                t.common.fatalf("failed building test file: %v\n%s", err, stderr.string())
            }
        }
        return out_path
    }
    let build_with_gopath = function(mutable t: &testing::T, goos: string, goarch: string, buildmode: string) -> string {
        let gopath_dir = t.common.temp_dir()
        let pkg_dir = filepath::join(gopath_dir, "src/example.com/m")
        {
            let err = os::mkdir_all(pkg_dir, 0o777)
            if err != nil {
                t.common.fatal(err)
            }
        }
        let hello_path = filepath::join(pkg_dir, "hello.go")
        let hello_data = "package main\nfunc main() {}\n" as [byte]
        {
            let err = os::write_file(hello_path, hello_data, 0o666)
            if err != nil {
                t.common.fatal(err)
            }
        }
        let out_path = filepath::join(gopath_dir, path::base(t.common.name()))
        let mutable cmd = exec::command(testenv::go_tool_path(t), "build", "-o=" + out_path, "-buildmode=" + buildmode)
        cmd.dir = pkg_dir
        cmd.env = os::environ().appending_all(["GO111MODULE=off", "GOPATH=" + gopath_dir, "GOOS=" + goos, "GOARCH=" + goarch])
        let mutable stderr = &strings::Builder {}
        cmd.stderr = stderr
        {
            let err = cmd.run()
            if err != nil {
                {
                    let badmode_msg = badmode(goos, goarch, buildmode)
                    if strings::contains(stderr.string(), badmode_msg) {
                        t.common.skip(badmode_msg)
                    }
                }
                t.common.fatalf("failed building test file: %v\n%s", err, stderr.string())
            }
        }
        return out_path
    }
    let damage_build_info = function(mutable t: &testing::T, name: string) {
        let (mutable data, err) = os::read_file(name)
        if err != nil {
            t.common.fatal(err)
        }
        let i = bytes::index(data, "\xff Go buildinf:" as [byte])
        if i < 0 {
            t.common.fatal("Go buildinf not found")
        }
        data[i + 2] = 'N'
        {
            let err = os::write_file(name, data, 0o666)
            if err != nil {
                t.common.fatal(err)
            }
        }
    }
    let damage_string_len = function(mutable t: &testing::T, name: string) {
        let (data, err) = os::read_file(name)
        if err != nil {
            t.common.fatal(err)
        }
        let i = bytes::index(data, "\xff Go buildinf:" as [byte])
        if i < 0 {
            t.common.fatal("Go buildinf not found")
        }
        let ver_len = data[i + 32..]
        binary::put_uvarint(ver_len, 16 << 40)
        {
            let err = os::write_file(name, data, 0o666)
            if err != nil {
                t.common.fatal(err)
            }
        }
    }
    let mutable go_version_re = regexp::must_compile("(?m)^go\t.*\n")
    let mutable build_re = regexp::must_compile("(?m)^build\t.*\n")
    let clean_output_for_comparison = function(mutable got: string) -> string {
        got = go_version_re.replace_all_string(got, "go\tGOVERSION\n")
        got = build_re.replace_all_string_func(got, function(match: string) -> string {
            if strings::has_prefix(match, "build\t-compiler=") {
                return match
            }
            return ""
        })
        return got
    }
    let cases: [struct { name: string, build: (&testing::T, string, string, string) -> string, want: string, want_err: string }] = [struct { name: string, build: (&testing::T, string, string, string) -> string, want: string, want_err: string } { name: "doesnotexist", build: function(t: &testing::T, goos: string, goarch: string, buildmode: string) -> string {
        return "doesnotexist.txt"
    }, want_err: "doesnotexist" }, struct { name: string, build: (&testing::T, string, string, string) -> string, want: string, want_err: string } { name: "empty", build: function(mutable t: &testing::T, _: string, _: string, _: string) -> string {
        let dir = t.common.temp_dir()
        let name = filepath::join(dir, "empty")
        {
            let err = os::write_file(name, nil, 0o666)
            if err != nil {
                t.common.fatal(err)
            }
        }
        return name
    }, want_err: "unrecognized file format" }, struct { name: string, build: (&testing::T, string, string, string) -> string, want: string, want_err: string } { name: "valid_modules", build: build_with_modules, want: "go\tGOVERSION\n" + "path\texample.com/m\n" + "mod\texample.com/m\t(devel)\t\n" + "build\t-compiler=gc\n" }, struct { name: string, build: (&testing::T, string, string, string) -> string, want: string, want_err: string } { name: "invalid_modules", build: function(t: &testing::T, goos: string, goarch: string, buildmode: string) -> string {
        let name = build_with_modules(t, goos, goarch, buildmode)
        damage_build_info(t, name)
        return name
    }, want_err: "not a Go executable" }, struct { name: string, build: (&testing::T, string, string, string) -> string, want: string, want_err: string } { name: "invalid_str_len", build: function(t: &testing::T, goos: string, goarch: string, buildmode: string) -> string {
        let name = build_with_modules(t, goos, goarch, buildmode)
        damage_string_len(t, name)
        return name
    }, want_err: "not a Go executable" }, struct { name: string, build: (&testing::T, string, string, string) -> string, want: string, want_err: string } { name: "valid_gopath", build: build_with_gopath, want: "go\tGOVERSION\n" + "path\texample.com/m\n" + "build\t-compiler=gc\n" }, struct { name: string, build: (&testing::T, string, string, string) -> string, want: string, want_err: string } { name: "invalid_gopath", build: function(t: &testing::T, goos: string, goarch: string, buildmode: string) -> string {
        let name = build_with_gopath(t, goos, goarch, buildmode)
        damage_build_info(t, name)
        return name
    }, want_err: "not a Go executable" }]
    for p in platforms {
        t.run(p.goos + "_" + p.goarch, function(mutable t: &testing::T) {
            if p != runtime_platform and not (*flag_all) {
                t.common.skipf("skipping platforms other than %s_%s because -all was not set", runtime_platform.goos, runtime_platform.goarch)
            }
            for mode in build_modes {
                t.run(mode, function(mutable t: &testing::T) {
                    for tc in cases {
                        t.run(tc.name, function(mutable t: &testing::T) {
                            t.parallel()
                            let name = tc.build(t, p.goos, p.goarch, mode)
                            {
                                let (mutable info, err) = buildinfo::read_file(name)
                                if err != nil {
                                    if tc.want_err == "" {
                                        t.common.fatalf("unexpected error: %v", err)
                                    } else {
                                        {
                                            let err_msg = err.error()
                                            if not strings::contains(err_msg, tc.want_err) {
                                                t.common.fatalf("got error %q; want error containing %q", err_msg, tc.want_err)
                                            }
                                        }
                                    }
                                } else {
                                    if tc.want_err != "" {
                                        t.common.fatalf("unexpected success; want error containing %q", tc.want_err)
                                    }
                                    let got = info.string()
                                    {
                                        let clean = clean_output_for_comparison(got)
                                        if got != tc.want and clean != tc.want {
                                            t.common.fatalf("got:\n%s\nwant:\n%s", got, tc.want)
                                        }
                                    }
                                }
                            }
                        })
                    }
                })
            }
        })
    }
}

// test117 verifies that parsing of the old, pre-1.18 format works.
export function test117(mutable t: &testing::T) {
    let (b, mutable err) = obscuretestdata::read_file("testdata/go117/go117.base64")
    if err != nil {
        t.common.fatalf("ReadFile got err %v, want nil", err)
    }
    let mutable info: &buildinfo::BuildInfo = nil
    (info, err) = buildinfo::read(bytes::new_reader(b))
    if err != nil {
        t.common.fatalf("Read got err %v, want nil", err)
    }
    if info.go_version != "go1.17" {
        t.common.errorf("GoVersion got %s want go1.17", info.go_version)
    }
    if info.path != "example.com/go117" {
        t.common.errorf("Path got %s want example.com/go117", info.path)
    }
    if info.main.path != "example.com/go117" {
        t.common.errorf("Main.Path got %s want example.com/go117", info.main.path)
    }
}

// test_not_go verifies that parsing of a non-Go binary returns the proper error.
export function test_not_go(mutable t: &testing::T) {
    let (b, mutable err) = obscuretestdata::read_file("testdata/notgo/notgo.base64")
    if err != nil {
        t.common.fatalf("ReadFile got err %v, want nil", err)
    }
    (_, err) = buildinfo::read(bytes::new_reader(b))
    if err == nil {
        t.common.fatalf("Read got nil err, want non-nil")
    }
    if not strings::contains(err.error(), "not a Go executable") {
        t.common.errorf("ReadFile got err %v want not a Go executable", err)
    }
}

// fuzz_issue57002 is a regression test for golang.org/issue/57002.
// The cause of issue 57002 is when pointerSize is not being checked,
// the read can panic with slice bounds out of range
export function fuzz_issue57002(mutable f: &testing::F) {
    f.add([
        0x4d, 0x5a, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x50, 0x45, 0x0, 0x0, 0x0, 0x0, 0x5,
        0x0, 0x20, 0x20, 0x20, 0x20, 0x0, 0x0, 0x0, 0x0, 0x20, 0x3f, 0x0, 0x20, 0x0, 0x0, 0x20,
        0x20, 0x20, 0x20, 0x20, 0xff, 0x20, 0x20, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xb,
        0x20, 0x20, 0x20, 0xfc, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x9, 0x0,
        0x0, 0x0, 0x20, 0x0, 0x0, 0x0, 0x20, 0x20, 0x20, 0x20, 0x20, 0xef, 0x20, 0xff, 0xbf, 0xff,
        0xff, 0xff, 0xff, 0xff, 0xf, 0x0, 0x2, 0x0, 0x20, 0x0, 0x0, 0x9, 0x0, 0x4, 0x0, 0x20, 0xf6,
        0x0, 0xd3, 0x0, 0x0, 0x0, 0x0, 0x0, 0x0, 0x0, 0x20, 0x1, 0x0, 0x0, 0x20, 0x20, 0x20, 0x20,
        0x20, 0x20, 0xa, 0x20, 0xa, 0x20, 0x20, 0x20, 0xff, 0x20, 0x20, 0xff, 0x20, 0x47, 0x6f,
        0x20, 0x62, 0x75, 0x69, 0x6c, 0x64, 0x69, 0x6e, 0x66, 0x3a, 0xde, 0xb5, 0xdf, 0xff, 0xff,
        0xff, 0xff, 0xff, 0x0, 0x0, 0x0, 0x1, 0x0, 0x0, 0x0, 0x0, 0x0, 0x0, 0x6, 0x7f, 0x7f, 0x7f,
        0x20, 0xf4, 0xb2, 0x0, 0x0, 0x0, 0x0, 0x0, 0x0, 0x0, 0x0, 0x1, 0x0, 0x0, 0xb, 0x0, 0x0,
        0x0, 0x0, 0x0, 0x0, 0x0, 0x20, 0x20, 0x0, 0x0, 0x0, 0x0, 0x5, 0x0, 0x20, 0x20, 0x20, 0x20,
        0x0, 0x0, 0x0, 0x0, 0x20, 0x3f, 0x27, 0x20, 0x0, 0xd, 0x0, 0xa, 0x20, 0x20, 0x20, 0x20,
        0x20, 0xff, 0x20, 0x20, 0xff, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x0, 0x20,
        0x20, 0x0, 0x0, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20,
        0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20,
        0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20,
        0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20,
        0x5c, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20
    ])
    f.fuzz(function(t: &testing::T, input: [byte]) {
        buildinfo::read(bytes::new_reader(input))
    })
}

// test_issue54968 is a regression test for golang.org/issue/54968.
// The cause of issue 54968 is when the first buildInfoMagic is invalid, it
// enters an infinite loop.
export function test_issue54968(mutable t: &testing::T) {
    t.parallel()
    const PADDING_SIZE = 200
    const BUILD_INFO_ALIGN = 16
    let build_info_magic = "\xff Go buildinf:" as [byte]
    let mutable buf = bytes::Buffer {}
    buf.write(['M', 'Z'])
    buf.write(bytes::repeat([0], 0x3c - 2))
    binary::write(&buf, binary::little_endian, (0x3c + 4) as int32)
    buf.write(['P', 'E', 0, 0])
    binary::write(&buf, binary::little_endian, pe::FileHeader { number_of_sections: 1 })
    let mutable sh = pe::SectionHeader32 { name: ['t', 0], size_of_raw_data: (PADDING_SIZE + build_info_magic.length()) as uint32, pointer_to_raw_data: buf.len() as uint32 }
    sh.pointer_to_raw_data = (buf.len() + binary::size(sh)) as uint32
    binary::write(&buf, binary::little_endian, sh)
    let start = buf.len()
    buf.write(bytes::repeat([0], PADDING_SIZE + build_info_magic.length()))
    let data = buf.bytes()
    {
        let (_, err) = pe::new_file(bytes::new_reader(data))
        if err != nil {
            t.common.fatalf("need a valid PE header for the misaligned buildInfoMagic test: %s", err)
        }
    }
    {
        let mutable i = 1
        while i < PADDING_SIZE - build_info_magic.length() {
            if i % BUILD_INFO_ALIGN == 0 {
                i += 1
                continue
            }
            t.run(fmt::sprintf("start_at_%d", i), function(mutable t: &testing::T) {
                let mutable d = data[..<start]
                d = d.extend(bytes::repeat([0], i))
                d = d.extend(build_info_magic)
                d = d.extend(bytes::repeat([0], PADDING_SIZE - i))
                let (_, err) = buildinfo::read(bytes::new_reader(d))
                let want_err = "not a Go executable"
                if err == nil {
                    t.common.errorf("got error nil; want error containing %q", want_err)
                } else {
                    {
                        let err_msg = err.error()
                        if not strings::contains(err_msg, want_err) {
                            t.common.errorf("got error %q; want error containing %q", err_msg, want_err)
                        }
                    }
                }
            })
            i += 1
        }
    }
}

export function fuzz_read(mutable f: &testing::F) {
    let (go117, mutable err) = obscuretestdata::read_file("testdata/go117/go117.base64")
    if err != nil {
        f.common.errorf("Error reading go117: %v", err)
    }
    f.add(go117)
    let mutable notgo: [byte] = nil
    (notgo, err) = obscuretestdata::read_file("testdata/notgo/notgo.base64")
    if err != nil {
        f.common.errorf("Error reading notgo: %v", err)
    }
    f.add(notgo)
    f.fuzz(function(t: &testing::T, in: [byte]) {
        buildinfo::read(bytes::new_reader(in))
    })
}
