// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/internal/loadpe/seh.go
module loadpe

import cmd.internal.objabi
import cmd.internal.sys
import cmd.link.internal.loader
import cmd.link.internal.sym
import fmt
import sort

export const UNW_FLAG_EHANDLER = 1 << 3

export const UNW_FLAG_UHANDLER = 2 << 3

export const UNW_FLAG_CHAININFO = 4 << 3

const UNW_STATIC_DATA_SIZE = 4

const UNW_CODE_SIZE = 2

// process_seh walks host-object pdata relocations and returns the set of
// per-entry pdata symbols created from the input section.
function process_seh(ldr: &loader::Loader, arch: &sys::Arch, pdata: sym::LoaderSym) -> ([loader::Sym], Error) {
    when arch.family is {
        sys::AMD64 => {
            return process_sehamd64(ldr, pdata)
        }
        _ => {
            return (nil, fmt::errorf("unsupported architecture for SEH: %v", arch.family))
        }
    }
}

function process_sehamd64(mutable ldr: &loader::Loader, pdata: sym::LoaderSym) -> ([loader::Sym], Error) {
    let mutable rels = ldr.relocs(pdata)
    if rels.count() % 3 != 0 {
        return (nil, fmt::errorf(".pdata symbol %q has invalid relocation count", ldr.sym_name(pdata)))
    }
    let data = ldr.data(pdata)
    let mutable entries = ([loader::Sym])::with_capacity(rels.count() / 3)
    {
        let mutable i = 0
        while i < rels.count() {
            let mutable entry = ldr.make_symbol_builder("")
            entry.set_type(sym::SSEHSECT)
            entry.set_align(4)
            entry.set_size(12)
            let entry_off = rels.at(i).reloc.off() as integer
            let entry_end = entry_off + 4 * 3
            entry.set_data(data[entry_off..<entry_end].clip())
            {
                let target_func = rels.at(i).sym()
                if target_func != 0 {
                    let mutable sb = ldr.make_symbol_updater(target_func)
                    let (mutable r, _) = sb.add_rel(objabi::R_KEEP)
                    r.set_sym(entry.sym())
                    let mutable xrel = rels.at(i + 2)
                    if xrel.sym() != 0 {
                        (r, _) = sb.add_rel(objabi::R_KEEP)
                        r.set_sym(xrel.sym())
                    }
                    let handler = find_handler_in_x_data_amd64(ldr, xrel.sym(), xrel.reloc.add())
                    if handler != 0 {
                        (r, _) = sb.add_rel(objabi::R_KEEP)
                        r.set_sym(handler)
                    }
                }
            }
            for j in 0..<3 {
                let mutable r_old = rels.at(i + j)
                let mutable typ = r_old.type()
                if r_old.weak() {
                    typ |= objabi::R_WEAK
                }
                let (mutable rel, _) = entry.add_rel(typ)
                rel.reloc.set_off((j * 4) as int32)
                rel.reloc.set_siz(r_old.reloc.siz())
                rel.set_sym(r_old.sym())
                rel.reloc.set_add(r_old.reloc.add())
            }
            entries = entries.appending(entry.sym())
            i += 3
        }
    }
    return (entries, nil)
}

// find_handler_in_x_data_amd64 finds the symbol in the .xdata section that
// corresponds to the exception handler.
// Reference:
// https://learn.microsoft.com/en-us/cpp/build/exception-handling-x64#struct-unwind_info
function find_handler_in_x_data_amd64(mutable ldr: &loader::Loader, xsym: sym::LoaderSym, add: int64) -> loader::Sym {
    let mutable data = ldr.data(xsym)
    if add < 0 or add + UNW_STATIC_DATA_SIZE > data.length() as int64 {
        return 0
    }
    data = data[add..]
    let mutable is_chained: boolean = false
    {
        let flag = data[0]
        when {
            flag & UNW_FLAG_EHANDLER != 0 or flag & UNW_FLAG_UHANDLER != 0 => {
            }
            flag & UNW_FLAG_CHAININFO != 0 => {
                is_chained = true
            }
            _ => {
                return 0
            }
        }
    }
    let mutable codes = data[2]
    if codes % 2 != 0 {
        codes += 1
    }
    let target_off = add + UNW_STATIC_DATA_SIZE + UNW_CODE_SIZE * (codes as int64)
    let mutable xrels = ldr.relocs(xsym)
    let xrels_count = xrels.count()
    let mutable idx = sort::search(xrels_count, function(i: integer) -> boolean {
        return xrels.at(i).reloc.off() as int64 >= target_off
    })
    if idx == xrels_count {
        return 0
    }
    if is_chained {
        idx += 2
        if idx >= xrels_count {
            return 0
        }
        let mutable r = xrels.at(idx)
        return find_handler_in_x_data_amd64(ldr, r.sym(), r.reloc.add())
    }
    return xrels.at(idx).sym()
}
