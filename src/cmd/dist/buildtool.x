// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Build toolchain using Go bootstrap version.
//
// The general strategy is to copy the source files we need into
// a new GOPATH workspace, adjust import paths appropriately,
// invoke the Go bootstrap toolchains go command to build those sources,
// and then copy the binaries back.

// Translated from go1.27.5 src/cmd/dist/buildtool.go
module main

import fmt
import go.version
import os
import path.filepath
import regexp
import strings
import unsafe as _

//go:linkname bootstrap_dirs cmd/dist.bootstrapDirs
// bootstrap_dirs is a list of directories holding code that must be
// compiled with the Go bootstrap toolchain to produce the bootstrapTargets.
// All directories in this list are relative to and must be below $GOROOT/src.
// The list has two kinds of entries: names beginning with cmd/ with
// no other slashes, which are commands, and other paths, which are packages
// supporting the commands. Packages in the standard library can be listed
// if a newer copy needs to be substituted for the Go bootstrap copy when used
// by the command packages. Paths ending with /... automatically
// include all packages within subdirectories as well.
// These will be imported during bootstrap as bootstrap/name, like bootstrap/math/big.
let bootstrap_dirs = [
    "cmp", "cmd/asm", "cmd/asm/internal/...", "cmd/cgo", "cmd/compile",
    "cmd/compile/internal/...", "cmd/internal/archive", "cmd/internal/bio",
    "cmd/internal/codesign", "cmd/internal/dwarf", "cmd/internal/edit", "cmd/internal/gcprog",
    "cmd/internal/goobj", "cmd/internal/hash", "cmd/internal/macho", "cmd/internal/obj/...",
    "cmd/internal/objabi", "cmd/internal/par", "cmd/internal/pgo", "cmd/internal/pkgpath",
    "cmd/internal/quoted", "cmd/internal/src", "cmd/internal/sys", "cmd/internal/telemetry",
    "cmd/internal/telemetry/counter", "cmd/link", "cmd/link/internal/...", "compress/flate",
    "compress/zlib", "container/heap", "debug/dwarf", "debug/elf", "debug/macho", "debug/pe",
    "go/build/constraint", "go/constant", "go/version", "internal/abi", "internal/coverage",
    "cmd/internal/cov/covcmd", "internal/bisect", "internal/buildcfg", "internal/exportdata",
    "internal/goarch", "internal/godebugs", "internal/goexperiment", "internal/goroot",
    "internal/gover", "internal/goversion", "internal/lazyregexp", "internal/pkgbits",
    "internal/platform", "internal/profile", "internal/race", "internal/runtime/gc",
    "internal/saferio", "internal/strconv", "internal/syscall/unix", "internal/types/errors",
    "internal/unsafeheader", "internal/xcoff", "internal/zstd", "math/bits", "sort"
]

//go:linkname ignore_prefixes cmd/dist.ignorePrefixes
// File prefixes that are ignored by go/build anyway, and cause
// problems with editor generated temporary files (#18931).
let ignore_prefixes = [".", "_", "#"]

//go:linkname ignore_suffixes cmd/dist.ignoreSuffixes
// File suffixes that use build tags introduced since Go 1.17.
// These must not be copied into the bootstrap build directory.
// Also ignore test files.
let ignore_suffixes = ["_test.s", "_test.go", ".pgo", "~"]

const MIN_BOOTSTRAP = "go1.24.6"

//go:linkname try_dirs cmd/dist.tryDirs
let try_dirs = ["sdk/" + MIN_BOOTSTRAP, MIN_BOOTSTRAP]

//go:linkname bootstrap_build_tools cmd/dist.bootstrapBuildTools
function bootstrap_build_tools() {
    let mutable goroot_bootstrap = os::getenv("GOROOT_BOOTSTRAP")
    if goroot_bootstrap == "" {
        let home = os::getenv("HOME")
        goroot_bootstrap = pathf("%s/go1.4", home)
        for d in try_dirs {
            {
                let p = pathf("%s/%s", home, d)
                if isdir(p) {
                    goroot_bootstrap = p
                }
            }
        }
    }
    let mutable ver = run(pathf("%s/bin", goroot_bootstrap), CHECK_EXIT, pathf("%s/bin/go", goroot_bootstrap), "env", "GOVERSION")
    ver = ver[..<ver.length() - 1]
    if version::compare(ver, version::lang(MIN_BOOTSTRAP)) > 0 and version::compare(ver, MIN_BOOTSTRAP) < 0 {
        fatalf("%s does not meet the minimum bootstrap requirement of %s or later", ver, MIN_BOOTSTRAP)
    }
    xprintf("Building Go toolchain1 using %s.\n", goroot_bootstrap)
    mkbuildcfg(pathf("%s/src/internal/buildcfg/zbootstrap.go", goroot))
    mkobjabi(pathf("%s/src/cmd/internal/objabi/zbootstrap.go", goroot))
    let workspace = pathf("%s/pkg/bootstrap", goroot)
    xremoveall(workspace)
    xatexit(function() {
        xremoveall(workspace)
    })
    let base = pathf("%s/src/bootstrap", workspace)
    xmkdirall(base)
    let min_bootstrap_vers = required_bootstrap_version(go_mod_version())
    writefile("module bootstrap\ngo " + min_bootstrap_vers + "\n", pathf("%s/%s", base, "go.mod"), 0)
    for dir in bootstrap_dirs {
        let recurse = strings::has_suffix(dir, "/...")
        dir = strings::trim_suffix(dir, "/...")
        filepath::walk(dir, function(path: string, info: os::FileInfo, err: Error) -> Error {
            if err != nil {
                fatalf("walking bootstrap dirs failed: %v: %v", path, err)
            }
            let name = filepath::base(path)
            let src = pathf("%s/src/%s", goroot, path)
            let dst = pathf("%s/%s", base, path)
            if info.is_dir() {
                if (not recurse and path != dir) or name == "testdata" {
                    return filepath::skip_dir
                }
                xmkdirall(dst)
                if path == "cmd/cgo" {
                    mkzdefaultcc("", pathf("%s/zdefaultcc.go", src))
                    mkzdefaultcc("", pathf("%s/zdefaultcc.go", dst))
                }
                return nil
            }
            for pre in ignore_prefixes {
                if strings::has_prefix(name, pre) {
                    return nil
                }
            }
            for suf in ignore_suffixes {
                if strings::has_suffix(name, suf) {
                    return nil
                }
            }
            let text = bootstrap_rewrite_file(src)
            writefile(text, dst, 0)
            return nil
        })
    }
    defer os::setenv("GOROOT", os::getenv("GOROOT"))
    os::setenv("GOROOT", goroot_bootstrap)
    defer os::setenv("GOPATH", os::getenv("GOPATH"))
    os::setenv("GOPATH", workspace)
    defer os::setenv("GOBIN", os::getenv("GOBIN"))
    os::setenv("GOBIN", "")
    defer os::setenv("GOFIPS140", os::getenv("GOFIPS140"))
    os::setenv("GOFIPS140", "off")
    os::setenv("GOOS", "")
    os::setenv("GOHOSTOS", "")
    os::setenv("GOARCH", "")
    os::setenv("GOHOSTARCH", "")
    let mutable cmd = [pathf("%s/bin/go", goroot_bootstrap), "install", "-tags=math_big_pure_go compiler_bootstrap purego"]
    if vflag > 0 {
        cmd = cmd.appending("-v")
    }
    {
        let tool = os::getenv("GOBOOTSTRAP_TOOLEXEC")
        if tool != "" {
            cmd = cmd.appending("-toolexec=" + tool)
        }
    }
    cmd = cmd.appending("bootstrap/cmd/...")
    run(base, SHOW_OUTPUT | CHECK_EXIT, cmd...)
    for name in bootstrap_dirs {
        if not strings::has_prefix(name, "cmd/") {
            continue
        }
        name = name["cmd/".length()..]
        if not strings::contains(name, "/") {
            copyfile(pathf("%s/%s%s", tooldir, name, exe), pathf("%s/bin/%s%s", workspace, name, exe), WRITE_EXEC)
        }
    }
    if vflag > 0 {
        xprintf("\n")
    }
}

//go:linkname ssa_rewrite_file_substring cmd/dist.ssaRewriteFileSubstring
let ssa_rewrite_file_substring = filepath::from_slash("src/cmd/compile/internal/ssa/rewrite")

//go:linkname is_unneeded_ssa_rewrite_file cmd/dist.isUnneededSSARewriteFile
// is_unneeded_ssa_rewrite_file reports whether srcFile is a
// src/cmd/compile/internal/ssa/rewriteARCHNAME.go file for an
// architecture that isn't for the given GOARCH.
// When unneeded is true archCaps is the rewrite base filename without
// the "rewrite" prefix or ".go" suffix: AMD64, 386, ARM, ARM64, etc.
function is_unneeded_ssa_rewrite_file(src_file: string, go_arch: string) -> (string, boolean) {
    let mutable arch_caps: string = ""
    if not strings::contains(src_file, ssa_rewrite_file_substring) {
        return ("", false)
    }
    let mutable file_arch = strings::trim_suffix(strings::trim_prefix(filepath::base(src_file), "rewrite"), ".go")
    if file_arch == "" {
        return ("", false)
    }
    let b = file_arch[0]
    if b == '_' or ('a' <= b and b <= 'z') {
        return ("", false)
    }
    arch_caps = file_arch
    file_arch = strings::to_lower(file_arch)
    file_arch = strings::trim_suffix(file_arch, "splitload")
    file_arch = strings::trim_suffix(file_arch, "latelower")
    if file_arch == go_arch {
        return ("", false)
    }
    if file_arch == strings::trim_suffix(go_arch, "le") {
        return ("", false)
    }
    return (arch_caps, true)
}

//go:linkname bootstrap_rewrite_file cmd/dist.bootstrapRewriteFile
function bootstrap_rewrite_file(src_file: string) -> string {
    {
        let (arch_caps, ok) = is_unneeded_ssa_rewrite_file(src_file, gohostarch)
        if ok {
            return fmt::sprintf("%spackage ssa\n\nfunc rewriteValue%s(v *Value) bool { panic(\"unused during bootstrap\") }\nfunc rewriteBlock%s(b *Block) bool { panic(\"unused during bootstrap\") }\n", GENERATED_HEADER, arch_caps, arch_caps)
        }
    }
    return bootstrap_fix_imports(src_file)
}

//go:linkname import_re cmd/dist.importRE
let mutable import_re = regexp::must_compile("\\Aimport\\s+(\\.|[A-Za-z0-9_]+)?\\s*\"([^\"]+)\"\\s*(//.*)?\\n\\z")

//go:linkname import_block_re cmd/dist.importBlockRE
let mutable import_block_re = regexp::must_compile("\\A\\s*(?:(\\.|[A-Za-z0-9_]+)?\\s*\"([^\"]+)\")?\\s*(//.*)?\\n\\z")

//go:linkname bootstrap_fix_imports cmd/dist.bootstrapFixImports
function bootstrap_fix_imports(src_file: string) -> string {
    let text = readfile(src_file)
    let mutable lines = strings::split_after(text, "\n")
    let mutable in_block = false
    let mutable in_comment = false
    for (i, line) in lines {
        if strings::has_suffix(line, "*/\n") {
            in_comment = false
        }
        if strings::has_suffix(line, "/*\n") {
            in_comment = true
        }
        if in_comment {
            continue
        }
        if strings::has_prefix(line, "import (") {
            in_block = true
            continue
        }
        if in_block and strings::has_prefix(line, ")") {
            in_block = false
            continue
        }
        let mutable m: [string] = nil
        if not in_block {
            if not strings::has_prefix(line, "import ") {
                continue
            }
            m = import_re.find_string_submatch(line)
            if m == nil {
                fatalf("%s:%d: invalid import declaration: %q", src_file, i + 1, line)
            }
        } else {
            m = import_block_re.find_string_submatch(line)
            if m == nil {
                fatalf("%s:%d: invalid import block line", src_file, i + 1)
            }
            if m[2] == "" {
                continue
            }
        }
        let mutable path = m[2]
        if strings::has_prefix(path, "cmd/") {
            path = "bootstrap/" + path
        } else {
            for dir in bootstrap_dirs {
                if path == dir {
                    path = "bootstrap/" + dir
                    break
                }
            }
        }
        if path == "internal/reflectlite" {
            lines[i] = strings::replace_all(line, "\"reflect\"", "reflectlite \"reflect\"")
            continue
        }
        if strings::has_prefix(path, "internal/") {
            fatalf("%s:%d: bootstrap-copied source file cannot import %s", src_file, i + 1, path)
        }
        if path != m[2] {
            lines[i] = strings::replace_all(line, "\"" + m[2] + "\"", "\"" + path + "\"")
        }
    }
    lines[0] = GENERATED_HEADER + "// This is a bootstrap copy of " + src_file + "\n\n//line " + src_file + ":1\n" + lines[0]
    return strings::join(lines, "")
}
