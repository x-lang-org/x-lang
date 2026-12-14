// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/gc/obj.go
module gc

import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.noder
import cmd.compile.internal.objw
import cmd.compile.internal.pkginit
import cmd.compile.internal.reflectdata
import cmd.compile.internal.staticdata
import cmd.compile.internal.typecheck
import cmd.compile.internal.types
import cmd.internal.archive
import cmd.internal.bio
import cmd.internal.obj
import cmd.internal.objabi
import encoding.json
import fmt
import strings

const MODE_COMPILER_OBJ = 1

const MODE_LINKER_OBJ = 2

function dumpobj() {
    if base::flag.link_obj == "" {
        dumpobj1(base::flag.lower_o, MODE_COMPILER_OBJ | MODE_LINKER_OBJ)
        return
    }
    dumpobj1(base::flag.lower_o, MODE_COMPILER_OBJ)
    dumpobj1(base::flag.link_obj, MODE_LINKER_OBJ)
}

function dumpobj1(outfile: string, mode: integer) {
    let (mutable bout, err) = bio::create(outfile)
    if err != nil {
        base::flush_errors()
        fmt::printf("can't create %s: %v\n", outfile, err)
        base::error_exit()
    }
    bout.writer.write_string("!<arch>\n")
    if mode & MODE_COMPILER_OBJ != 0 {
        let start = start_archive_entry(bout)
        dump_compiler_obj(bout)
        finish_archive_entry(bout, start, "__.PKGDEF")
    }
    if mode & MODE_LINKER_OBJ != 0 {
        let start = start_archive_entry(bout)
        dump_linker_obj(bout)
        finish_archive_entry(bout, start, "_go_.o")
    }
    {
        let err = bout.close()
        if err != nil {
            base::flush_errors()
            fmt::printf("error while writing to file %s: %v\n", outfile, err)
            base::error_exit()
        }
    }
}

function print_obj_header(mutable bout: &bio::Writer) {
    bout.writer.write_string(objabi::header_string())
    if base::flag.build_id != "" {
        fmt::fprintf(bout, "build id %q\n", base::flag.build_id)
    }
    if types::local_pkg.name == "main" {
        fmt::fprintf(bout, "main\n")
    }
    fmt::fprintf(bout, "\n")
}

function start_archive_entry(mutable bout: &bio::Writer) -> int64 {
    let arhdr: [byte; 60] = ([byte; 60])::zero()
    bout.writer.write(arhdr[..])
    return bout.offset()
}

function finish_archive_entry(mutable bout: &bio::Writer, start: int64, name: string) {
    bout.writer.flush()
    let size = bout.offset() - start
    if size & 1 != 0 {
        bout.writer.write_byte(0)
    }
    bout.must_seek(start - archive::HEADER_SIZE, 0)
    let arhdr: [byte; 60] = ([byte; 60])::zero()
    archive::format_header(arhdr[..], name, size)
    bout.writer.write(arhdr[..])
    bout.writer.flush()
    bout.must_seek(start + size + (size & 1), 0)
}

function dump_compiler_obj(bout: &bio::Writer) {
    print_obj_header(bout)
    noder::write_exports(bout)
}

function dumpdata() {
    reflectdata::write_gc_symbols()
    reflectdata::write_plugin_table()
    dumpembeds()
    if reflectdata::zero_size > 0 {
        let mutable zero = base::pkg_linksym("go:map", "zero", obj::ABI0)
        objw::global(zero, reflectdata::zero_size as int32, obj::DUPOK | obj::RODATA)
        zero.attribute.set(obj::ATTR_STATIC, true)
    }
    staticdata::write_func_syms()
    add_gc_locals()
}

function dump_linker_obj(bout: &bio::Writer) {
    print_obj_header(bout)
    if typecheck::target.cgo_pragmas.length() != 0 {
        fmt::fprintf(bout, "\n$$\n\n$$\n\n")
        fmt::fprintf(bout, "\n$$  // cgo\n")
        {
            let err = json::new_encoder(bout).encode(typecheck::target.cgo_pragmas)
            if err != nil {
                base::fatalf("serializing pragcgobuf: %v", err)
            }
        }
        fmt::fprintf(bout, "\n$$\n\n")
    }
    fmt::fprintf(bout, "\n!\n")
    obj::write_obj_file(base::ctxt, bout)
}

function dump_global(mutable n: &ir::Name) {
    if n.mini_expr.type() == nil {
        base::fatalf("external %v nil type\n", n)
    }
    if n.class == ir::PFUNC {
        return
    }
    if n.sym().pkg != types::local_pkg {
        return
    }
    types::calc_size(n.mini_expr.type())
    ggloblnod(n)
    if n.coverage_aux_var() or n.linksym().attribute.static() {
        return
    }
    base::ctxt.dwarf_global(types::type_sym_name(n.mini_expr.type()), n.linksym())
}

function dump_global_const(mutable n: &ir::Name) {
    let mutable t = n.mini_expr.type()
    if t == nil {
        return
    }
    if n.sym().pkg != types::local_pkg {
        return
    }
    if not t.is_integer() {
        return
    }
    let v = n.val()
    if t.is_untyped() {
        t = types::types[types::TINT]
        if ir::const_overflow(v, t) {
            return
        }
    } else {
        _ = reflectdata::type_linksym(t)
    }
    base::ctxt.dwarf_int_const(n.sym().name, types::type_sym_name(t), ir::int_val(t, v))
}

// add_gc_locals adds gcargs, gclocals, gcregs, and stack object symbols to Ctxt.Data.
// This is done during the sequential phase after compilation, since
// global symbols can't be declared during parallel compilation.
function add_gc_locals() {
    for s in base::ctxt.text {
        let fn = s.func()
        if fn == nil {
            continue
        }
        for gcsym in [fn.gc_args, fn.gc_locals] {
            if gcsym != nil and not gcsym.attribute.on_list() {
                objw::global(gcsym, gcsym.p.length() as int32, obj::RODATA | obj::DUPOK)
            }
        }
        {
            let mutable x = fn.stack_objects
            if x != nil {
                objw::global(x, x.p.length() as int32, obj::RODATA)
                x.attribute.set(obj::ATTR_STATIC, true)
            }
        }
        {
            let x = fn.open_coded_defer_info
            if x != nil {
                objw::global(x, x.p.length() as int32, obj::RODATA | obj::DUPOK)
            }
        }
        {
            let mutable x = fn.arg_info
            if x != nil {
                objw::global(x, x.p.length() as int32, obj::RODATA | obj::DUPOK)
                x.attribute.set(obj::ATTR_STATIC, true)
            }
        }
        {
            let mutable x = fn.arg_live_info
            if x != nil {
                objw::global(x, x.p.length() as int32, obj::RODATA | obj::DUPOK)
                x.attribute.set(obj::ATTR_STATIC, true)
            }
        }
        {
            let mutable x = fn.wrap_info
            if x != nil and not x.attribute.on_list() {
                objw::global(x, x.p.length() as int32, obj::RODATA | obj::DUPOK)
                x.attribute.set(obj::ATTR_STATIC, true)
            }
        }
        for jt in fn.jump_tables {
            objw::global(jt.sym, (jt.targets.length() * base::ctxt.arch.arch.ptr_size) as int32, obj::RODATA)
        }
    }
}

function ggloblnod(mutable nam: &ir::Name) {
    let mutable s = nam.linksym()
    if strings::has_suffix(s.name, "..inittask") and s.attribute.on_list() {
        return
    }
    s.gotype = reflectdata::type_linksym(nam.mini_expr.type())
    let mutable flags = 0
    if nam.readonly() {
        flags = obj::RODATA
    }
    if nam.mini_expr.type() != nil and not nam.mini_expr.type().has_pointers() {
        flags |= obj::NOPTR
    }
    let size = nam.mini_expr.type().size()
    let linkname = nam.sym().linkname
    let name = nam.sym().name
    let mutable save_type: objabi::SymKind = 0
    if nam.coverage_aux_var() {
        save_type = s.type
    }
    if base::flag.a_san and linkname == "" and pkginit::instrument_globals_map[name] != nil {
        let rz_size = pkginit::get_redzone_size_for_global(size)
        let size_with_rz = rz_size + size
        base::ctxt.globl(s, size_with_rz, flags)
    } else {
        base::ctxt.globl(s, size, flags)
    }
    if nam.libfuzzer8_bit_counter() {
        s.type = objabi::SLIBFUZZER_8_BIT_COUNTER
    }
    if nam.coverage_aux_var() and save_type == objabi::SCOVERAGE_COUNTER {
        s.type = save_type
    }
    if nam.sym().linkname != "" {
        s.pkg = "_"
    }
}

function dumpembeds() {
    for v in typecheck::target.embeds {
        staticdata::write_embed(v)
    }
}
