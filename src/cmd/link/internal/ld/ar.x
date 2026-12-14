// Inferno utils/include/ar.h
// https://bitbucket.org/inferno-os/inferno-os/src/master/utils/include/ar.h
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

// Translated from go1.27.5 src/cmd/link/internal/ld/ar.go
module ld

import cmd.internal.bio
import cmd.link.internal.loader
import cmd.link.internal.sym
import encoding.binary
import fmt
import internal.buildcfg
import io
import os
import path.filepath
import strings

export const SARMAG = 8

export const SAR_HDR = 16 + 44

export const ARMAG = "!<arch>\n"

export struct ArHdr {
    name: string,
    date: string,
    uid: string,
    gid: string,
    mode: string,
    size: string,
    fmag: string,
}

// prune_undefs_for_windows trims the list "undefs" of currently
// outstanding unresolved symbols to remove references to DLL import
// symbols (e.g. "__imp_XXX"). In older versions of the linker, we
// would just immediately forward references from the import sym
// (__imp_XXX) to the DLL sym (XXX), but with newer compilers this
// strategy falls down in certain cases. We instead now do this
// forwarding later on as a post-processing step, and meaning that
// during the middle part of host object loading we can see a lot of
// unresolved (SXREF) import symbols. We do not, however, want to
// trigger the inclusion of an object from a host archive if the
// reference is going to be eventually forwarded to the corresponding
// SDYNIMPORT symbol, so here we strip out such refs from the undefs
// list.
function prune_undefs_for_windows(mutable ldr: &loader::Loader, undefs: [loader::Sym], froms: [loader::Sym]) -> ([loader::Sym], [loader::Sym]) {
    let mutable newundefs: [loader::Sym] = nil
    let mutable newfroms: [loader::Sym] = nil
    for s in undefs {
        let sname = ldr.sym_name(s)
        if strings::has_prefix(sname, "__imp_") {
            let dname = sname["__imp_".length()..]
            let ds = ldr.lookup(dname, 0)
            if ds != 0 and ldr.sym_type(ds) == sym::SDYNIMPORT {
                continue
            }
        }
        newundefs = newundefs.appending(s)
        newfroms = newfroms.appending(s)
    }
    return (newundefs, newfroms)
}

// host_archive reads an archive file holding host objects and links in
// required objects. The general format is the same as a Go archive
// file, but it has an armap listing symbols and the objects that
// define them. This is used for the compiler support library
// libgcc.a.
function host_archive(mutable ctxt: &Link, name: string) {
    if ctxt.debugvlog > 1 {
        ctxt.logf("hostArchive(%s)\n", name)
    }
    let (mutable f, err) = bio::open(name)
    if err != nil {
        if os::is_not_exist(err) {
            if ctxt.debugvlog != 0 {
                ctxt.logf("skipping libgcc file: %v\n", err)
            }
            return
        }
        exitf("cannot open file %s: %v", name, err)
    }
    defer f.close()
    let magbuf: [byte; ARMAG.length()] = ([byte; 8])::zero()
    {
        let (_, err) = io::read_full(f, magbuf[..])
        if err != nil {
            exitf("file %s too short", name)
        }
    }
    if magbuf[..] as string != ARMAG {
        exitf("%s is not an archive file", name)
    }
    let mutable arhdr = ArHdr {}
    let l = nextar(f, f.offset(), &arhdr)
    if l <= 0 {
        exitf("%s missing armap", name)
    }
    let mutable armap: ArchiveMap = nil
    if arhdr.name == "/" or arhdr.name == "/SYM64/" {
        armap = read_armap(name, f, arhdr)
    } else {
        exitf("%s missing armap", name)
    }
    let mutable loaded = ({uint64: boolean})::new()
    let mutable any_val = true
    while any_val {
        let mutable load: [uint64] = nil
        let return_all_undefs = -1
        let (mutable undefs, mutable froms) = ctxt.loader.undefined_reloc_targets(return_all_undefs)
        if buildcfg::goos == "windows" {
            (undefs, froms) = prune_undefs_for_windows(ctxt.loader, undefs, froms)
        }
        for (k, sym_idx) in undefs {
            let sname = ctxt.loader.sym_name(sym_idx)
            {
                let off = armap[sname]
                if off != 0 and not loaded[off] {
                    load = load.appending(off)
                    loaded[off] = true
                    if ctxt.debugvlog > 1 {
                        ctxt.logf("hostArchive(%s): selecting object at offset %x to resolve %s [%d] reference from %s [%d]\n", name, off, sname, sym_idx, ctxt.loader.sym_name(froms[k]), froms[k])
                    }
                }
            }
        }
        for off in load {
            let mutable l = nextar(f, off as int64, &arhdr)
            if l <= 0 {
                exitf("%s missing archive entry at offset %d", name, off)
            }
            let pname = fmt::sprintf("%s(%s)", name, arhdr.name)
            l = atolwhex(arhdr.size)
            let mutable pkname = filepath::base(name)
            {
                let i = strings::last_index(pkname, ".a")
                if i >= 0 {
                    pkname = pkname[..<i]
                }
            }
            let mutable libar = sym::Library { pkg: pkname }
            let h = ldobj(ctxt, f, &libar, l, pname, name)
            if h.ld == nil {
                errorf("%s unrecognized object file at offset %d", name, off)
                continue
            }
            f.must_seek(h.off, 0)
            h.ld(ctxt, f, h.pkg, h.length, h.pn)
            if *flag_capture_host_objs != "" {
                capture_host_obj(h)
            }
        }
        any_val = load.length() > 0
    }
}

// ArchiveMap is an archive symbol map: a mapping from symbol name to
// offset within the archive file.
type ArchiveMap = {string: uint64}

// read_armap reads the archive symbol map.
function read_armap(filename: string, f: &bio::Reader, arhdr: ArHdr) -> ArchiveMap {
    let is64 = arhdr.name == "/SYM64/"
    let mutable word_size = 4
    if is64 {
        word_size = 8
    }
    let mutable contents = ([byte])::with_length(atolwhex(arhdr.size))
    {
        let (_, err) = io::read_full(f, contents)
        if err != nil {
            exitf("short read from %s", filename)
        }
    }
    let mutable c: uint64 = 0
    if is64 {
        c = binary::big_endian.uint64(contents)
    } else {
        c = binary::big_endian.uint32(contents) as uint64
    }
    contents = contents[word_size..]
    let mutable ret = ArchiveMap::new()
    let mutable names = contents[c * (word_size as uint64)..]
    {
        let mutable i = 0 as uint64
        while i < c {
            let mutable n = 0
            while names[n] != 0 {
                n += 1
            }
            let mutable name = names[..<n] as string
            names = names[n + 1..]
            if buildcfg::goos == "darwin" or buildcfg::goos == "ios" or (buildcfg::goos == "windows" and buildcfg::goarch == "386") {
                if name[0] == '_' and name.length() > 1 {
                    name = name[1..]
                }
            }
            let mutable off: uint64 = 0
            if is64 {
                off = binary::big_endian.uint64(contents)
            } else {
                off = binary::big_endian.uint32(contents) as uint64
            }
            contents = contents[word_size..]
            ret[name] = off
            i += 1
        }
    }
    return ret
}
