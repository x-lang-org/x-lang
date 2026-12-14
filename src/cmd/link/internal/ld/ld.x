// Derived from Inferno utils/6l/obj.c and utils/6l/span.c
// https://bitbucket.org/inferno-os/inferno-os/src/master/utils/6l/obj.c
// https://bitbucket.org/inferno-os/inferno-os/src/master/utils/6l/span.c
//
//	Copyright © 1994-1999 Lucent Technologies Inc.  All rights reserved.
//	Portions Copyright © 1995-1997 C H Forsyth (forsyth@terzarima.net)
//	Portions Copyright © 1997-1999 Vita Nuova Limited
//	Portions Copyright © 2000-2007 Vita Nuova Holdings Limited (www.vitanuova.com)
//	Portions Copyright © 2004,2006 Bruce Ellis
//	Portions Copyright © 2005-2007 C H Forsyth (forsyth@terzarima.net)
//	Revisions Copyright © 2000-2007 Lucent Technologies Inc. and others
//	Portions Copyright © 2009 The Go Authors. All rights reserved.
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in
// all copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.  IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
// THE SOFTWARE.

// Translated from go1.27.5 src/cmd/link/internal/ld/ld.go
module ld

import log
import os
import path
import path.filepath
import strconv
import strings
import cmd.internal.goobj
import cmd.link.internal.loader
import cmd.link.internal.sym

function (mutable ctxt: &Link).read_import_cfg(file: string) {
    ctxt.package_file = ({string: string})::new()
    ctxt.package_shlib = ({string: string})::new()
    let (data, err) = os::read_file(file)
    if err != nil {
        log::fatalf("-importcfg: %v", err)
    }
    for (line_num, line) in strings::split(data as string, "\n") {
        line_num += 1
        line = strings::trim_space(line)
        if line == "" {
            continue
        }
        if line == "" or strings::has_prefix(line, "#") {
            continue
        }
        let (verb, mutable args, found) = strings::cut(line, " ")
        if found {
            args = strings::trim_space(args)
        }
        let (mutable before, after, exist) = strings::cut(args, "=")
        if not exist {
            before = ""
        }
        when verb is {
            "packagefile" => {
                if before == "" or after == "" {
                    log::fatalf("%s:%d: invalid packagefile: syntax is \"packagefile path=filename\"", file, line_num)
                }
                ctxt.package_file[before] = after
            }
            "packageshlib" => {
                if before == "" or after == "" {
                    log::fatalf("%s:%d: invalid packageshlib: syntax is \"packageshlib path=filename\"", file, line_num)
                }
                ctxt.package_shlib[before] = after
            }
            "modinfo" => {
                let (s, err) = strconv::unquote(args)
                if err != nil {
                    log::fatalf("%s:%d: invalid modinfo: %v", file, line_num, err)
                }
                addstrdata1(ctxt, "runtime.modinfo=" + s)
            }
            _ => {
                log::fatalf("%s:%d: unknown directive %q", file, line_num, verb)
            }
        }
    }
}

function pkgname(ctxt: &Link, lib: string) -> string {
    return path::clean(lib)
}

function findlib(mutable ctxt: &Link, lib: string) -> (string, boolean) {
    let name = path::clean(lib)
    let mutable pname: string = ""
    let mutable isshlib = false
    if ctxt.target.link_shared and ctxt.package_shlib[name] != "" {
        pname = ctxt.package_shlib[name]
        isshlib = true
    } else if ctxt.package_file != nil {
        pname = ctxt.package_file[name]
        if pname == "" {
            ctxt.logf("cannot find package %s (using -importcfg)\n", name)
            return ("", false)
        }
    } else {
        let pkg = pkgname(ctxt, lib)
        for dir in ctxt.libdir {
            if ctxt.target.link_shared {
                pname = filepath::join(dir, pkg + ".shlibname")
                {
                    let (_, err) = os::stat(pname)
                    if err == nil {
                        isshlib = true
                        break
                    }
                }
            }
            pname = filepath::join(dir, name + ".a")
            {
                let (_, err) = os::stat(pname)
                if err == nil {
                    break
                }
            }
            pname = filepath::join(dir, name + ".o")
            {
                let (_, err) = os::stat(pname)
                if err == nil {
                    break
                }
            }
        }
        pname = filepath::clean(pname)
    }
    return (pname, isshlib)
}

function addlib(mutable ctxt: &Link, src: string, obj: string, lib: string, fingerprint: goobj::FingerprintType) -> &sym::Library {
    let pkg = pkgname(ctxt, lib)
    {
        let l = ctxt.library_by_pkg[pkg]
        if l != nil and not l.fingerprint.is_zero() {
            check_fingerprint(l, l.fingerprint, src, fingerprint)
            return l
        }
    }
    let (pname, isshlib) = findlib(ctxt, lib)
    if ctxt.debugvlog > 1 {
        ctxt.logf("addlib: %s %s pulls in %s isshlib %v\n", obj, src, pname, isshlib)
    }
    if isshlib {
        return addlibpath(ctxt, src, obj, "", pkg, pname, fingerprint)
    }
    return addlibpath(ctxt, src, obj, pname, pkg, "", fingerprint)
}

// add library to library list, return added library.
// srcref: src file referring to package
// objref: object file referring to package
// file: object file, e.g., /home/rsc/go/pkg/container/vector.a
// pkg: package import path, e.g. container/vector
// shlib: path to shared library, or .shlibname file holding path
// fingerprint: if not 0, expected fingerprint for import from srcref
// fingerprint is 0 if the library is not imported (e.g. main)
function addlibpath(mutable ctxt: &Link, srcref: string, objref: string, file: string, pkg: string, mutable shlib: string, fingerprint: goobj::FingerprintType) -> &sym::Library {
    {
        let l = ctxt.library_by_pkg[pkg]
        if l != nil {
            return l
        }
    }
    if ctxt.debugvlog > 1 {
        ctxt.logf("addlibpath: srcref: %s objref: %s file: %s pkg: %s shlib: %s fingerprint: %x\n", srcref, objref, file, pkg, shlib, fingerprint)
    }
    let mutable l = &sym::Library {}
    ctxt.library_by_pkg[pkg] = l
    ctxt.library = ctxt.library.appending(l)
    l.objref = objref
    l.srcref = srcref
    l.file = file
    l.pkg = pkg
    l.fingerprint = fingerprint
    if shlib != "" {
        if strings::has_suffix(shlib, ".shlibname") {
            let (data, err) = os::read_file(shlib)
            if err != nil {
                errorf("cannot read %s: %v", shlib, err)
            }
            shlib = strings::trim_space(data as string)
        }
        l.shlib = shlib
    }
    return l
}

function atolwhex(s: string) -> int64 {
    let (n, _) = strconv::parse_int(s, 0, 64)
    return n
}

// prepare_addmoduledata returns a symbol builder that target-specific
// code can use to build up the linker-generated go.link.addmoduledata
// function, along with the sym for runtime.addmoduledata itself. If
// this function is not needed (for example in cases where we're
// linking a module that contains the runtime) the returned builder
// will be nil.
export function prepare_addmoduledata(mutable ctxt: &Link) -> (&loader::SymbolBuilder, loader::Sym) {
    if not ctxt.dynlinking_go() {
        return (nil, 0)
    }
    let amd = ctxt.loader.lookup_or_create_sym("runtime.addmoduledata", 0)
    if ctxt.loader.sym_type(amd).is_text() and ctxt.target.build_mode != BUILD_MODE_PLUGIN {
        return (nil, 0)
    }
    ctxt.loader.set_attr_reachable(amd, true)
    let ifs = ctxt.loader.lookup_or_create_sym("go:link.addmoduledata", 0)
    let mutable initfunc = ctxt.loader.make_symbol_updater(ifs)
    ctxt.loader.set_attr_reachable(ifs, true)
    ctxt.loader.set_attr_local(ifs, true)
    initfunc.set_type(sym::STEXT)
    if ctxt.target.build_mode == BUILD_MODE_PLUGIN {
        ctxt.textp = ctxt.textp.appending(amd)
    }
    ctxt.textp = ctxt.textp.appending(initfunc.sym())
    let amdi = ctxt.loader.lookup_or_create_sym("go:link.addmoduledatainit", 0)
    let mutable initarray_entry = ctxt.loader.make_symbol_updater(amdi)
    ctxt.loader.set_attr_reachable(amdi, true)
    ctxt.loader.set_attr_local(amdi, true)
    initarray_entry.set_type(sym::SINITARR)
    initarray_entry.add_addr(ctxt.target.arch, ifs)
    return (initfunc, amd)
}
