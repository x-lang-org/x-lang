// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/internal/ld/seh.go
module ld

import cmd.internal.sys
import cmd.link.internal.loader
import cmd.link.internal.sym
import cmp
import slices

let mutable sehp = struct { pdata: [sym::LoaderSym], xdata: [sym::LoaderSym] } {}

// collect_seh collects the SEH unwind information for all functions and organizes
// it into .pdata and .xdata sections.
function collect_seh(ctxt: &Link) {
    when ctxt.target.arch.family is {
        sys::AMD64 => {
            collect_sehamd64(ctxt)
        }
    }
}

function collect_sehamd64(ctxt: &Link) {
    let mutable ldr = ctxt.loader
    let mk_sec_sym = function(name: string, kind: sym::SymKind) -> &loader::SymbolBuilder {
        let mutable s = ldr.create_sym_for_update(name, 0)
        s.set_type(kind)
        s.set_align(4)
        return s
    }
    let mutable pdata = mk_sec_sym(".pdata", sym::SSEHSECT)
    let mutable xdata = mk_sec_sym(".xdata", sym::SSEHSECT)
    let mutable uwcache = ({string: int64})::new()
    struct PdataEntry {
        start: sym::LoaderSym,
        xdata_off: int64,
    }
    let mutable entries: [PdataEntry] = nil
    for s in ctxt.textp {
        {
            let mutable fi = ldr.func_info(s)
            if not fi.valid() {
                continue
            }
        }
        let uw = ldr.seh_unwind_sym(s)
        if uw == 0 {
            continue
        }
        let name = ctxt.error_reporter.sym_name(uw)
        let (mutable off, cached) = uwcache[name]
        if not cached {
            off = xdata.size()
            uwcache[name] = off
            xdata.add_bytes(ldr.data(uw))
            let mutable rels = ldr.relocs(uw)
            {
                let mutable i = 0
                while i < rels.count() {
                    let mutable r = rels.at(i)
                    let (mutable rel, _) = xdata.add_rel(r.type())
                    rel.reloc.set_off((off as int32) + r.reloc.off())
                    rel.reloc.set_siz(r.reloc.siz())
                    rel.set_sym(r.sym())
                    rel.reloc.set_add(r.reloc.add())
                    i += 1
                }
            }
        }
        entries = entries.appending(PdataEntry { start: s, xdata_off: off })
    }
    slices::sort_func(entries, function(a: PdataEntry, b: PdataEntry) -> integer {
        return cmp::compare(ldr.sym_addr(a.start), ldr.sym_addr(b.start))
    })
    for ent in entries {
        pdata.add_pe_image_relative_addr_plus(ctxt.target.arch, ent.start, 0)
        pdata.add_pe_image_relative_addr_plus(ctxt.target.arch, ent.start, ldr.sym_size(ent.start))
        pdata.add_pe_image_relative_addr_plus(ctxt.target.arch, xdata.sym(), ent.xdata_off)
    }
    if pdata.size() > 0 {
        sehp.pdata = sehp.pdata.appending(pdata.sym())
    }
    if xdata.size() > 0 {
        sehp.xdata = sehp.xdata.appending(xdata.sym())
    }
}
