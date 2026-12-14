// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/noder/import.go
module noder

import errors
import fmt
import internal.buildcfg
import internal.exportdata
import internal.pkgbits
import os
import path as pathpkg
import runtime
import strings
import unicode
import unicode.utf8
import cmd.compile.internal.base
import cmd.compile.internal.importer
import cmd.compile.internal.ir
import cmd.compile.internal.typecheck
import cmd.compile.internal.types
import cmd.compile.internal.types2
import cmd.internal.bio
import cmd.internal.goobj
import cmd.internal.objabi

struct Gcimports {
    ctxt: &types2::Context,
    packages: {string: &types2::Package},
}

export function (mutable m: &Gcimports).import(path: string) -> (&types2::Package, Error) {
    return m.import_from(path, "", 0)
}

export function (m: &Gcimports).import_from(path: string, src_dir: string, mode: types2::ImportMode) -> (&types2::Package, Error) {
    if mode != 0 {
        panic("mode must be 0")
    }
    let (_, pkg, err) = read_import_file(path, typecheck::target, m.ctxt, m.packages)
    return (pkg, err)
}

function is_drive_letter(b: byte) -> boolean {
    return ('a' <= b and b <= 'z') or ('A' <= b and b <= 'Z')
}

// is this path a local name? begins with ./ or ../ or /
function islocalname(name: string) -> boolean {
    return strings::has_prefix(name, "/") or (runtime::GOOS == "windows" and name.length() >= 3 and is_drive_letter(name[0]) and name[1] == ':' and name[2] == '/') or strings::has_prefix(name, "./") or name == "." or strings::has_prefix(name, "../") or name == ".."
}

function open_package(path: string) -> (&os::File, Error) {
    if islocalname(path) {
        if base::flag.no_local_imports {
            return (nil, errors::new("local imports disallowed"))
        }
        if base::flag.cfg.package_file != nil {
            return os::open(base::flag.cfg.package_file[path])
        }
        {
            let (file, err) = os::open(fmt::sprintf("%s.a", path))
            if err == nil {
                return (file, nil)
            }
        }
        {
            let (file, err) = os::open(fmt::sprintf("%s.o", path))
            if err == nil {
                return (file, nil)
            }
        }
        return (nil, errors::new("file not found"))
    }
    {
        let q = pathpkg::clean(path)
        if q != path {
            return (nil, fmt::errorf("non-canonical import path %q (should be %q)", path, q))
        }
    }
    if base::flag.cfg.package_file != nil {
        return os::open(base::flag.cfg.package_file[path])
    }
    for dir in base::flag.cfg.import_dirs {
        {
            let (file, err) = os::open(fmt::sprintf("%s/%s.a", dir, path))
            if err == nil {
                return (file, nil)
            }
        }
        {
            let (file, err) = os::open(fmt::sprintf("%s/%s.o", dir, path))
            if err == nil {
                return (file, nil)
            }
        }
    }
    if buildcfg::goroot != "" {
        let mutable suffix = ""
        if base::flag.install_suffix != "" {
            suffix = "_" + base::flag.install_suffix
        } else if base::flag.race {
            suffix = "_race"
        } else if base::flag.m_san {
            suffix = "_msan"
        } else if base::flag.a_san {
            suffix = "_asan"
        }
        {
            let (file, err) = os::open(fmt::sprintf("%s/pkg/%s_%s%s/%s.a", buildcfg::goroot, buildcfg::goos, buildcfg::goarch, suffix, path))
            if err == nil {
                return (file, nil)
            }
        }
        {
            let (file, err) = os::open(fmt::sprintf("%s/pkg/%s_%s%s/%s.o", buildcfg::goroot, buildcfg::goos, buildcfg::goarch, suffix, path))
            if err == nil {
                return (file, nil)
            }
        }
    }
    return (nil, errors::new("file not found"))
}

// resolve_import_path resolves an import path as it appears in a Go
// source file to the package's full path.
function resolve_import_path(mutable path: string) -> (string, Error) {
    if path == "main" {
        return ("", errors::new("cannot import \"main\""))
    }
    if base::ctxt.pkgpath == "" {
        panic("missing pkgpath")
    }
    if path == base::ctxt.pkgpath {
        return ("", fmt::errorf("import %q while compiling that package (import cycle)", path))
    }
    {
        let (mapped, ok) = base::flag.cfg.import_map[path]
        if ok {
            path = mapped
        }
    }
    if islocalname(path) {
        if path[0] == '/' {
            return ("", errors::new("import path cannot be absolute path"))
        }
        let mutable prefix = base::flag.d
        if prefix == "" {
            prefix = base::ctxt.pathname
        }
        path = pathpkg::join(prefix, path)
        {
            let err = check_import_path(path, true)
            if err != nil {
                return ("", err)
            }
        }
    }
    return (path, nil)
}

// read_import_file reads the import file for the given package path and
// returns its types.Pkg representation. If packages is non-nil, the
// types2.Package representation is also returned.
function read_import_file(mutable path: string, mutable target: &ir::Package, env: &types2::Context, packages: {string: &types2::Package}) -> (&types::Pkg, &types2::Package, Error) {
    let mutable pkg1: &types::Pkg = nil
    let mutable pkg2: &types2::Package = nil
    let mutable err: Error = nil
    (path, err) = resolve_import_path(path)
    if err != nil {
        return (pkg1, pkg2, err)
    }
    if path == "unsafe" {
        (pkg1, pkg2) = (types::unsafe_pkg, types2::unsafe)
        if not pkg1.direct {
            pkg1.direct = true
            target.imports = target.imports.appending(pkg1)
        }
        return (pkg1, pkg2, err)
    }
    pkg1 = types::new_pkg(path, "")
    if packages != nil {
        pkg2 = packages[path]
        if not (pkg1.direct == (pkg2 != nil and pkg2.complete())) {
            base::fatalf("pkg1.Direct == (pkg2 != nil && pkg2.Complete()), path=%s\npackages=%v", path, packages)
        }
    }
    if pkg1.direct {
        return (pkg1, pkg2, err)
    }
    pkg1.direct = true
    target.imports = target.imports.appending(pkg1)
    let mutable f: &os::File = nil
    (f, err) = open_package(path)
    if err != nil {
        return (pkg1, pkg2, err)
    }
    defer f.close()
    let mutable data: string = ""
    (data, err) = read_export_data(f)
    if err != nil {
        return (pkg1, pkg2, err)
    }
    if base::debug.export != 0 {
        fmt::printf("importing %s (%s)\n", path, f.name())
    }
    let pr = pkgbits::new_pkg_decoder(pkg1.path, data)
    read_package(new_pkg_reader(pr), pkg1, false)
    pkg2 = importer::read_package(env, packages, pr)
    err = add_fingerprint(path, data)
    return (pkg1, pkg2, err)
}

// read_export_data returns the contents of GC-created unified export data.
function read_export_data(f: &os::File) -> (string, Error) {
    let mutable data: string = ""
    let mutable err: Error = nil
    let mutable r = bio::new_reader(f)
    let mutable sz: integer = 0
    (sz, err) = exportdata::find_package_definition(r.reader)
    if err != nil {
        return (data, err)
    }
    let end = r.offset() + (sz as int64)
    let mutable abihdr: string = ""
    (abihdr, _, err) = exportdata::read_object_headers(r.reader)
    if err != nil {
        return (data, err)
    }
    {
        let expect = objabi::header_string()
        if abihdr != expect {
            err = fmt::errorf("object is [%s] expected [%s]", abihdr, expect)
            return (data, err)
        }
    }
    (_, err) = exportdata::read_export_data_header(r.reader)
    if err != nil {
        return (data, err)
    }
    let pos = r.offset()
    let mutable mapped: string = ""
    (mapped, err) = base::map_file(r.file(), pos, end - pos)
    if err != nil {
        return (data, err)
    }
    // check for end-of-section marker "\n$$\n" and remove it
    const MARKER = "\n$$\n"
    let mutable ok: boolean = false
    (data, ok) = strings::cut_suffix(mapped, MARKER)
    if not ok {
        let mutable cutoff = data
        if cutoff.length() >= 10 {
            cutoff = cutoff[cutoff.length() - 10..]
        }
        err = fmt::errorf("expected $$ marker, but found %q (recompile package)", cutoff)
        return (data, err)
    }
    return (data, err)
}

// add_fingerprint reads the linker fingerprint included at the end of
// the exportdata.
function add_fingerprint(path: string, data: string) -> Error {
    let fingerprint: goobj::FingerprintType = goobj::FingerprintType::zero()
    let pos = data.length() - fingerprint.length()
    if pos < 0 {
        return fmt::errorf("missing linker fingerprint in exportdata, but found %q", data)
    }
    let buf = data[pos..] as [byte]
    fingerprint[..].copy_from(buf)
    base::ctxt.add_import(path, fingerprint)
    return nil
}

function check_import_path(path: string, allow_space: boolean) -> Error {
    if path == "" {
        return errors::new("import path is empty")
    }
    if strings::contains(path, "\x00") {
        return errors::new("import path contains NUL")
    }
    for ri in base::reserved_imports.keys() {
        if path == ri {
            return fmt::errorf("import path %q is reserved and cannot be used", path)
        }
    }
    for r in path {
        when {
            r == utf8::RUNE_ERROR => {
                return fmt::errorf("import path contains invalid UTF-8 sequence: %q", path)
            }
            r < 0x20 or r == 0x7f => {
                return fmt::errorf("import path contains control character: %q", path)
            }
            r == '\\' => {
                return fmt::errorf("import path contains backslash; use slash: %q", path)
            }
            not allow_space and unicode::is_space(r) => {
                return fmt::errorf("import path contains space character: %q", path)
            }
            strings::contains_rune("!\"#$%&'()*,:;<=>?[]^`{|}", r) => {
                return fmt::errorf("import path contains invalid character '%c': %q", r, path)
            }
        }
    }
    return nil
}
