// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/staticdata/data.go
module staticdata

import encoding.base64
import fmt
import go.constant
import io
import os
import slices
import strconv
import strings
import sync
import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.objw
import cmd.compile.internal.types
import cmd.internal.hash
import cmd.internal.obj
import cmd.internal.objabi
import cmd.internal.src

// init_addr_offset writes the static name symbol lsym to n, it does not modify n.
// It's the caller responsibility to make sure lsym is from ONAME/PEXTERN node.
export function init_addr_offset(mutable n: &ir::Name, noff: int64, lsym: &obj::LSym, off: int64) {
    if n.mini_expr.mini_node.op() != ir::ONAME {
        base::fatalf("InitAddr n op %v", n.mini_expr.mini_node.op())
    }
    if n.sym() == nil {
        base::fatalf("InitAddr nil n sym")
    }
    let mutable s = n.linksym()
    s.write_addr(base::ctxt, noff, types::ptr_size, lsym, off)
}

// init_addr is InitAddrOffset, with offset fixed to 0.
export function init_addr(n: &ir::Name, noff: int64, lsym: &obj::LSym) {
    init_addr_offset(n, noff, lsym, 0)
}

// init_slice writes a static slice symbol {lsym, lencap, lencap} to n+noff, it does not modify n.
// It's the caller responsibility to make sure lsym is from ONAME node.
export function init_slice(mutable n: &ir::Name, noff: int64, lsym: &obj::LSym, lencap: int64) {
    let mutable s = n.linksym()
    s.write_addr(base::ctxt, noff, types::ptr_size, lsym, 0)
    s.write_int(base::ctxt, noff + types::slice_len_offset, types::ptr_size, lencap)
    s.write_int(base::ctxt, noff + types::slice_cap_offset, types::ptr_size, lencap)
}

export function init_slice_bytes(mutable nam: &ir::Name, off: int64, s: string) {
    if nam.mini_expr.mini_node.op() != ir::ONAME {
        base::fatalf("InitSliceBytes %v", nam)
    }
    init_slice(nam, off, slicedata(nam.mini_expr.mini_node.pos(), s), s.length() as int64)
}

const STRING_SYM_PREFIX = "go:string."

const STRING_SYM_PATTERN = ".gostring.%d.%s"

// short_hash_string converts the hash to a string for use with stringSymPattern.
// We cut it to 16 bytes and then base64-encode to make it even smaller.
function short_hash_string(hash: [byte]) -> string {
    return base64::std_encoding.encode_to_string(hash[..<16])
}

// string_sym returns a symbol containing the string s.
// The symbol contains the string data, not a string header.
export function string_sym(pos: src::XPos, s: string) -> &obj::LSym {
    let mutable symname: string = ""
    if s.length() > 100 {
        let h = hash::new32()
        io::write_string(h, s)
        symname = fmt::sprintf(STRING_SYM_PATTERN, s.length(), short_hash_string(h.sum(nil)))
    } else {
        symname = strconv::quote(s)
    }
    let mutable symdata = base::ctxt.lookup(STRING_SYM_PREFIX + symname)
    if not symdata.attribute.on_list() {
        let off = dstringdata(symdata, 0, s, pos, "string")
        objw::global(symdata, off as int32, obj::DUPOK | obj::RODATA | obj::LOCAL)
        symdata.attribute.set(obj::ATTR_CONTENT_ADDRESSABLE, true)
        symdata.align = 1
    }
    return symdata
}

// string_sym_no_common is like StringSym, but produces a symbol that is not content-
// addressable. This symbol is not supposed to appear in the final binary, it is
// only used to pass string arguments to the linker like R_USENAMEDMETHOD does.
export function string_sym_no_common(s: string) -> &obj::LSym {
    let mutable name_sym = obj::LSym {}
    name_sym.write_string(base::ctxt, 0, s.length(), s)
    objw::global(&name_sym, s.length() as int32, obj::RODATA)
    return &name_sym
}

// MAX_FILE_SIZE is the maximum file size permitted by the linker
// (see issue #9862).
const MAX_FILE_SIZE = obj::MAX_SYM_SIZE

// file_string_sym returns a symbol for the contents and the size of file.
// If readonly is true, the symbol shares storage with any literal string
// or other file with the same content and is placed in a read-only section.
// If readonly is false, the symbol is a read-write copy separate from any other,
// for use as the backing store of a [byte].
// The content hash of file is copied into hashBytes. (If hash is nil, nothing is copied.)
// The returned symbol contains the data itself, not a string header.
function file_string_sym(pos: src::XPos, file: string, readonly: boolean, hash_bytes: [byte]) -> (&obj::LSym, int64, Error) {
    let (mutable f, mutable err) = os::open(file)
    if err != nil {
        return (nil, 0, err)
    }
    defer f.close()
    let mutable info: os::FileInfo = nil
    (info, err) = f.stat()
    if err != nil {
        return (nil, 0, err)
    }
    if not info.mode().is_regular() {
        return (nil, 0, fmt::errorf("not a regular file"))
    }
    let size = info.size()
    if size <= 1 * 1024 {
        let (data, err) = io::read_all(f)
        if err != nil {
            return (nil, 0, err)
        }
        if data.length() as int64 != size {
            return (nil, 0, fmt::errorf("file changed between reads"))
        }
        let mutable sym: &obj::LSym = nil
        if readonly {
            sym = string_sym(pos, data as string)
        } else {
            sym = slicedata(pos, data as string)
        }
        if hash_bytes.length() > 0 {
            let sum = hash::sum32(data)
            hash_bytes.copy_from(sum[..])
        }
        return (sym, size, nil)
    }
    if size > MAX_FILE_SIZE {
        return (nil, 0, fmt::errorf("file too large (%d bytes > %d bytes)", size, MAX_FILE_SIZE))
    }
    let mutable sum: [byte] = nil
    if readonly or hash_bytes.length() > 0 {
        let h = hash::new32()
        let (n, err) = io::copy(h, f)
        if err != nil {
            return (nil, 0, err)
        }
        if n != size {
            return (nil, 0, fmt::errorf("file changed between reads"))
        }
        sum = h.sum(nil)
        hash_bytes.copy_from(sum)
    }
    let mutable symdata: &obj::LSym = nil
    if readonly {
        let symname = fmt::sprintf(STRING_SYM_PATTERN, size, short_hash_string(sum))
        symdata = base::ctxt.lookup(STRING_SYM_PREFIX + symname)
        if not symdata.attribute.on_list() {
            let mutable info = symdata.new_file_info()
            info.name = file
            info.size = size
            objw::global(symdata, size as int32, obj::DUPOK | obj::RODATA | obj::LOCAL)
            symdata.align = 1
        }
    } else {
        symdata = slicedata(pos, "")
        symdata.size = size
        symdata.type = objabi::SNOPTRDATA
        let mutable info = symdata.new_file_info()
        info.name = file
        info.size = size
    }
    return (symdata, size, nil)
}

let mutable slicedata_gen: integer = 0

function slicedata(pos: src::XPos, s: string) -> &obj::LSym {
    slicedata_gen += 1
    let symname = fmt::sprintf(".gobytes.%d", slicedata_gen)
    let mutable lsym = types::local_pkg.lookup(symname).linksym_abi(obj::ABI0)
    let off = dstringdata(lsym, 0, s, pos, "slice")
    objw::global(lsym, off as int32, obj::NOPTR | obj::LOCAL)
    lsym.align = 1
    return lsym
}

function dstringdata(mutable s: &obj::LSym, off: integer, t: string, pos: src::XPos, what: string) -> integer {
    if t.length() as int64 > 2e9 {
        base::errorf_at(pos, 0, "%v with length %v is too big", what, t.length())
        return 0
    }
    s.write_string(base::ctxt, off as int64, t.length(), t)
    return off + t.length()
}

let mutable funcsymsmu = sync::Mutex {}

let mutable funcsyms: [&ir::Name] = nil

// func_linksym returns n·f, the function value symbol for n.
export function func_linksym(mutable n: &ir::Name) -> &obj::LSym {
    if n.mini_expr.mini_node.op() != ir::ONAME or n.class != ir::PFUNC {
        base::fatalf("expected func name: %v", n)
    }
    let mutable s = n.sym()
    funcsymsmu.lock()
    let (mutable sf, existed) = s.pkg.lookup_ok(ir::func_sym_name(s))
    if not existed {
        funcsyms = funcsyms.appending(n)
    }
    funcsymsmu.unlock()
    return sf.linksym()
}

export function global_linksym(mutable n: &ir::Name) -> &obj::LSym {
    if n.mini_expr.mini_node.op() != ir::ONAME or n.class != ir::PEXTERN {
        base::fatalf("expected global variable: %v", n)
    }
    return n.linksym()
}

export function write_func_syms() {
    slices::sort_func(funcsyms, function(mutable a: &ir::Name, mutable b: &ir::Name) -> integer {
        return strings::compare(a.linksym().name, b.linksym().name)
    })
    for nam in funcsyms {
        let mutable s = nam.sym()
        let mutable sf = s.pkg.lookup(ir::func_sym_name(s)).linksym()
        if base::flag.compiling_runtime and sf.attribute.on_list() {
            continue
        }
        let mutable target = s.linksym()
        if target.attribute.abi() != obj::ABI_INTERNAL {
            base::fatalf("expected ABIInternal: %v has %v", target, target.attribute.abi())
        }
        objw::sym_ptr(sf, 0, target, 0)
        objw::global(sf, types::ptr_size as int32, obj::DUPOK | obj::RODATA)
    }
}

// init_const writes the static literal c to n.
// Neither n nor c is modified.
export function init_const(mutable n: &ir::Name, noff: int64, c: ir::Node, wid: integer) {
    if n.mini_expr.mini_node.op() != ir::ONAME {
        base::fatalf("InitConst n op %v", n.mini_expr.mini_node.op())
    }
    if n.sym() == nil {
        base::fatalf("InitConst nil n sym")
    }
    if c.op() == ir::ONIL {
        return
    }
    if c.op() != ir::OLITERAL {
        base::fatalf("InitConst c op %v", c.op())
    }
    let mutable s = n.linksym()
    {
        let u = c.val()
        when u.kind() is {
            constant::BOOL => {
                let i = obj::bool2int(constant::bool_val(u)) as int64
                s.write_int(base::ctxt, noff, wid, i)
            }
            constant::INT => {
                s.write_int(base::ctxt, noff, wid, ir::int_val(c.type(), u))
            }
            constant::FLOAT => {
                let (f, _) = constant::float64_val(u)
                when c.type().kind() is {
                    types::TFLOAT32 => {
                        s.write_float32(base::ctxt, noff, f as float32)
                    }
                    types::TFLOAT64 => {
                        s.write_float64(base::ctxt, noff, f)
                    }
                }
            }
            constant::COMPLEX => {
                let (re, _) = constant::float64_val(constant::real(u))
                let (im, _) = constant::float64_val(constant::imag(u))
                when c.type().kind() is {
                    types::TCOMPLEX64 => {
                        s.write_float32(base::ctxt, noff, re as float32)
                        s.write_float32(base::ctxt, noff + 4, im as float32)
                    }
                    types::TCOMPLEX128 => {
                        s.write_float64(base::ctxt, noff, re)
                        s.write_float64(base::ctxt, noff + 8, im)
                    }
                }
            }
            constant::STRING => {
                let i = constant::string_val(u)
                let symdata = string_sym(n.mini_expr.mini_node.pos(), i)
                s.write_addr(base::ctxt, noff, types::ptr_size, symdata, 0)
                s.write_int(base::ctxt, noff + (types::ptr_size as int64), types::ptr_size, i.length() as int64)
            }
            _ => {
                base::fatalf("InitConst unhandled OLITERAL %v", c)
            }
        }
    }
}
