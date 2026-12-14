// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Distpack creates the tgz and zip files for a Go distribution.
// It writes into GOROOT/pkg/distpack:
//
//   - a binary distribution (tgz or zip) for the current GOOS and GOARCH
//   - a source distribution that is independent of GOOS/GOARCH
//   - the module mod, info, and zip files for a distribution in module form
//     (as used by GOTOOLCHAIN support in the go command).
//
// Distpack is typically invoked by the -distpack flag to make.bash.
// A cross-compiled distribution for goos/goarch can be built using:
//
//	GOOS=goos GOARCH=goarch ./make.bash -distpack
//
// To test that the module downloads are usable with the go command:
//
//	./make.bash -distpack
//	mkdir -p /tmp/goproxy/golang.org/toolchain/
//	ln -sf $(pwd)/../pkg/distpack /tmp/goproxy/golang.org/toolchain/@v
//	GOPROXY=file:///tmp/goproxy GOTOOLCHAIN=$(sed 1q ../VERSION) gotip version
//
// gotip can be replaced with an older released Go version once there is one.
// It just can't be the one make.bash built, because it knows it is already that
// version and will skip the download.

// Translated from go1.27.5 src/cmd/distpack/pack.go
module main

import archive.tar
import archive.zip
import compress.flate
import compress.gzip
import crypto.sha256
import flag
import fmt
import io
import io.fs
import log
import os
import path
import path.filepath
import runtime
import strings
import time
import cmd.internal.telemetry.counter

function usage() {
    fmt::fprintf(os::stderr, "usage: distpack\n")
    os::exit(2)
}

const MOD_PATH = "golang.org/toolchain"

const MOD_VERSION_PREFIX = "v0.0.1"

let mutable goroot: string

let mutable gohostos: string

let mutable gohostarch: string

let mutable goos: string

let mutable goarch: string

function main() {
    log::set_prefix("distpack: ")
    log::set_flags(0)
    counter::open()
    flag::usage = usage
    flag::parse()
    counter::inc("distpack/invocations")
    counter::count_flags("distpack/flag:", *flag::command_line)
    if flag::n_arg() != 0 {
        usage()
    }
    goroot = runtime::goroot()
    if goroot == "" {
        log::fatalf("missing $GOROOT")
    }
    gohostos = runtime::GOOS
    gohostarch = runtime::GOARCH
    goos = os::getenv("GOOS")
    if goos == "" {
        goos = gohostos
    }
    goarch = os::getenv("GOARCH")
    if goarch == "" {
        goarch = gohostarch
    }
    let goos_under_goarch = goos + "_" + goarch
    let goos_dash_goarch = goos + "-" + goarch
    let mutable exe = ""
    if goos == "windows" {
        exe = ".exe"
    }
    let (version, version_time) = read_version(goroot)
    let (mutable base, err) = new_archive(goroot)
    if err != nil {
        log::fatal(err)
    }
    base.set_time(version_time)
    base.set_mode(mode)
    base.remove(".git/**", ".gitattributes", ".github/**", ".gitignore", ".jj/**", "VERSION.cache", "misc/cgo/*/_obj/**", "**/.DS_Store", "**/*.exe~", "src/cmd/dist/dist", "src/cmd/dist/dist.exe")
    let mutable src_arch = base.clone()
    src_arch.remove("bin/**", "pkg/**", "src/cmd/go/internal/cfg/zdefaultcc.go", "src/go/build/zcgo.go", "src/internal/runtime/sys/zversion.go", "src/time/tzdata/zzipdata.go", "src/cmd/cgo/zdefaultcc.go", "src/cmd/internal/objabi/zbootstrap.go", "src/internal/buildcfg/zbootstrap.go", "src/cmd/go/internal/cfg/zosarch.go")
    src_arch.add_prefix("go")
    test_src(src_arch)
    let mutable bin_arch = base.clone()
    bin_arch.filter(function(name: string) -> boolean {
        if strings::has_prefix(name, "bin/") {
            return false
        }
        if strings::has_prefix(name, "pkg/") {
            if strings::has_prefix(name, "pkg/include/") {
                return true
            }
            if not strings::has_prefix(name, "pkg/tool/") {
                return false
            }
            if not strings::has_prefix(name, "pkg/tool/" + goos_under_goarch + "/") {
                return false
            }
            when strings::trim_suffix(path::base(name), ".exe") is {
                "asm" | "cgo" | "compile" | "cover" | "fix" | "link" | "preprofile" | "vet" => {
                }
                _ => {
                    return false
                }
            }
        }
        return true
    })
    let bin_exes = ["go", "gofmt"]
    let mutable cross_bin = "bin"
    if goos != gohostos or goarch != gohostarch {
        cross_bin = "bin/" + goos_under_goarch
    }
    for b in bin_exes {
        let name = "bin/" + b + exe
        let src = filepath::join(goroot, cross_bin, b + exe)
        let (info, err) = os::stat(src)
        if err != nil {
            log::fatal(err)
        }
        bin_arch.add(name, src, info)
    }
    bin_arch.sort()
    bin_arch.set_time(version_time)
    bin_arch.set_mode(mode)
    let mutable zip_arch = bin_arch.clone()
    zip_arch.add_prefix("go")
    test_zip(zip_arch)
    let mutable mod_arch = bin_arch.clone()
    mod_arch.remove("api/**", "doc/**", "misc/**", "test/**")
    let mod_vers = MOD_VERSION_PREFIX + "-" + version + "." + goos_dash_goarch
    mod_arch.add_prefix(MOD_PATH + "@" + mod_vers)
    mod_arch.rename_go_mod()
    mod_arch.sort()
    test_mod(mod_arch)
    let distpack = function(name: string) -> string {
        return filepath::join(goroot, "pkg/distpack", name)
    }
    {
        let err = os::mkdir_all(filepath::join(goroot, "pkg/distpack"), 0o777)
        if err != nil {
            log::fatal(err)
        }
    }
    write_tgz(distpack(version + ".src.tar.gz"), src_arch)
    if goos == "windows" {
        write_zip(distpack(version + "." + goos + "-" + goarch + ".zip"), zip_arch)
    } else {
        write_tgz(distpack(version + "." + goos + "-" + goarch + ".tar.gz"), zip_arch)
    }
    write_zip(distpack(mod_vers + ".zip"), mod_arch)
    write_file(distpack(mod_vers + ".mod"), fmt::sprintf("module %s\n", MOD_PATH) as [byte])
    write_file(distpack(mod_vers + ".info"), fmt::sprintf("{%q:%q, %q:%q}\n", "Version", mod_vers, "Time", version_time.format(time::RFC3339)) as [byte])
}

// mode computes the mode for the given file name.
function mode(name: string, _: fs::FileMode) -> fs::FileMode {
    if strings::has_prefix(name, "bin/") or strings::has_prefix(name, "pkg/tool/") or strings::has_suffix(name, ".bash") or strings::has_suffix(name, ".sh") or strings::has_suffix(name, ".pl") or strings::has_suffix(name, ".rc") {
        return 0o755
    } else {
        {
            let (ok, _) = amatch("**/go_?*_?*_exec", name)
            if ok {
                return 0o755
            }
        }
    }
    return 0o644
}

// read_version reads the VERSION file.
// The first line of the file is the Go version.
// Additional lines are 'key value' pairs setting other data.
// The only valid key at the moment is 'time', which sets the modification time for file archives.
function read_version(goroot: string) -> (string, time::Time) {
    let mutable version: string = ""
    let mutable t = time::Time {}
    let (data, mutable err) = os::read_file(filepath::join(goroot, "VERSION"))
    if err != nil {
        log::fatal(err)
    }
    let mutable rest: string = ""
    (version, rest, _) = strings::cut(data as string, "\n")
    for line in strings::split_seq(rest, "\n") {
        let f = strings::fields(line)
        if f.length() == 0 {
            continue
        }
        when f[0] is {
            "time" => {
                if f.length() != 2 {
                    log::fatalf("VERSION: unexpected time line: %s", line)
                }
                (t, err) = time::parse_in_location(time::RFC3339, f[1], time::utc)
                if err != nil {
                    log::fatalf("VERSION: bad time: %s", err)
                }
            }
            _ => {
                log::fatalf("VERSION: unexpected line: %s", line)
            }
        }
    }
    return (version, t)
}

// write_file writes a file with the given name and data or fatals.
function write_file(name: string, data: [byte]) {
    {
        let err = os::write_file(name, data, 0o666)
        if err != nil {
            log::fatal(err)
        }
    }
    report_hash(name)
}

// check panics if err is not nil. Otherwise it returns x.
// It is only meant to be used in a function that has deferred
// a function to recover appropriately from the panic.
function check<T>(x: T, err: Error) -> T {
    check1(err)
    return x
}

// check1 panics if err is not nil.
// It is only meant to be used in a function that has deferred
// a function to recover appropriately from the panic.
function check1(err: Error) {
    if err != nil {
        panic(err)
    }
}

// write_tgz writes the archive in tgz form to the file named name.
function write_tgz(name: string, a: &Archive) {
    let (mutable out, err) = os::create(name)
    if err != nil {
        log::fatal(err)
    }
    let mutable f = File {}
    defer function() {
        {
            let err = recover()
            if err != nil {
                let mutable extra = ""
                if f.name != "" {
                    extra = " " + f.name
                }
                log::fatalf("writing %s%s: %v", name, extra, err)
            }
        }
    }()
    let mutable zw = check(gzip::new_writer_level(out, gzip::BEST_COMPRESSION))
    let mutable tw = tar::new_writer(zw)
    let mutable dir_mode: fs::FileMode = 0
    let mutable mtime = time::Time {}
    for f in a.files {
        dir_mode = fs::MODE_DIR | f.mode | ((f.mode & 0o444) >> 2)
        mtime = f.time
        break
    }
    let mutable have_dir = { ".": true }
    let mutable mkdir_all: (string) -> unit = nil
    mkdir_all = function(dir: string) {
        if dir == "/" {
            panic("mkdirAll /")
        }
        if have_dir[dir] {
            return
        }
        have_dir[dir] = true
        mkdir_all(path::dir(dir))
        let mutable df = &File { name: dir + "/", time: mtime, mode: dir_mode }
        let mutable h = check(tar::file_info_header(df.info(), ""))
        h.name = dir + "/"
        {
            let err = tw.write_header(h)
            if err != nil {
                panic(err)
            }
        }
    }
    for _range_v in a.files {
        f = _range_v
        let mutable h = check(tar::file_info_header(f.info(), ""))
        mkdir_all(path::dir(f.name))
        h.name = f.name
        {
            let err = tw.write_header(h)
            if err != nil {
                panic(err)
            }
        }
        let mutable r = check(os::open(f.src))
        check(io::copy(tw, r))
        check1(r.close())
    }
    f.name = ""
    check1(tw.close())
    check1(zw.close())
    check1(out.close())
    report_hash(name)
}

// write_zip writes the archive in zip form to the file named name.
function write_zip(name: string, a: &Archive) {
    let (mutable out, err) = os::create(name)
    if err != nil {
        log::fatal(err)
    }
    let mutable f = File {}
    defer function() {
        {
            let err = recover()
            if err != nil {
                let mutable extra = ""
                if f.name != "" {
                    extra = " " + f.name
                }
                log::fatalf("writing %s%s: %v", name, extra, err)
            }
        }
    }()
    let mutable zw = zip::new_writer(out)
    zw.register_compressor(zip::DEFLATE, function(out: io::Writer) -> (io::WriteCloser, Error) {
        return flate::new_writer(out, flate::BEST_COMPRESSION)
    })
    for _range_v in a.files {
        f = _range_v
        let mutable h = check(zip::file_info_header(f.info()))
        h.name = f.name
        h.method = zip::DEFLATE
        let w = check(zw.create_header(h))
        let mutable r = check(os::open(f.src))
        check(io::copy(w, r))
        check1(r.close())
    }
    f.name = ""
    check1(zw.close())
    check1(out.close())
    report_hash(name)
}

function report_hash(name: string) {
    let (mutable f, err) = os::open(name)
    if err != nil {
        log::fatal(err)
    }
    let h = sha256::new()
    io::copy(h, f)
    f.close()
    fmt::printf("distpack: %x %s\n", h.sum(nil)[..<8], filepath::base(name))
}
