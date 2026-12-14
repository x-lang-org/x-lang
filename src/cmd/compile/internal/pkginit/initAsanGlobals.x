// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/pkginit/initAsanGlobals.go
module pkginit

import strings
import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.typecheck
import cmd.compile.internal.types
import cmd.internal.src

// instrument_globals declares a global array of _asan_global structures and initializes it.
function instrument_globals(mutable fn: &ir::Func) -> &ir::Name {
    let (asan_global_struct, asan_location_struct, def_stringstruct) = createtypes()
    let lname = typecheck::lookup
    let tconv = typecheck::conv_nop
    let mutable arraytype = types::new_array(asan_global_struct, instrument_globals_map.length() as int64)
    let mutable sym_g = lname(".asanglobals")
    let mutable globals = ir::new_name_at(base::pos, sym_g, arraytype)
    globals.class = ir::PEXTERN
    sym_g.def = globals
    typecheck::target.externs = typecheck::target.externs.appending(globals)
    arraytype = types::new_array(asan_location_struct, instrument_globals_map.length() as int64)
    let mutable sym_l = lname(".asanL")
    let mutable asanlocation = ir::new_name_at(base::pos, sym_l, arraytype)
    asanlocation.class = ir::PEXTERN
    sym_l.def = asanlocation
    typecheck::target.externs = typecheck::target.externs.appending(asanlocation)
    sym_l = lname(".asanName")
    let mutable asan_name = ir::new_name_at(base::pos, sym_l, types::types[types::TSTRING])
    asan_name.class = ir::PEXTERN
    sym_l.def = asan_name
    typecheck::target.externs = typecheck::target.externs.appending(asan_name)
    sym_l = lname(".asanModulename")
    let mutable asan_modulename = ir::new_name_at(base::pos, sym_l, types::types[types::TSTRING])
    asan_modulename.class = ir::PEXTERN
    sym_l.def = asan_modulename
    typecheck::target.externs = typecheck::target.externs.appending(asan_modulename)
    sym_l = lname(".asanFilename")
    let mutable asan_filename = ir::new_name_at(base::pos, sym_l, types::types[types::TSTRING])
    asan_filename.class = ir::PEXTERN
    sym_l.def = asan_filename
    typecheck::target.externs = typecheck::target.externs.appending(asan_filename)
    let mutable init: ir::Nodes = nil
    let mutable c: ir::Node = nil
    for (i, n) in instrument_globals_slice {
        let set_field = function(f: string, val: ir::Node, i: integer) {
            let r = ir::new_assign_stmt(base::pos, ir::new_selector_expr(base::pos, ir::ODOT, ir::new_index_expr(base::pos, globals, ir::new_int(base::pos, i as int64)), lname(f)), val)
            init.append(typecheck::stmt(r))
        }
        c = tconv(typecheck::nod_addr(n), types::types[types::TUNSAFEPTR])
        c = tconv(c, types::types[types::TUINTPTR])
        set_field("beg", c, i)
        let mutable g = assert_as<&ir::Name>(n)
        let size = g.mini_expr.type().size()
        c = typecheck::default_lit(ir::new_int(base::pos, size), types::types[types::TUINTPTR])
        set_field("size", c, i)
        let rz_size = get_redzone_size_for_global(size)
        let size_with_rz = rz_size + size
        c = typecheck::default_lit(ir::new_int(base::pos, size_with_rz), types::types[types::TUINTPTR])
        set_field("sizeWithRedzone", c, i)
        let name = g.linksym().name
        init.append(typecheck::stmt(ir::new_assign_stmt(base::pos, asan_name, ir::new_string(base::pos, name + "\000"))))
        c = tconv(typecheck::nod_addr(asan_name), types::types[types::TUNSAFEPTR])
        c = tconv(c, types::new_ptr(def_stringstruct))
        c = ir::new_selector_expr(base::pos, ir::ODOT, c, lname("data"))
        set_field("name", c, i)
        init.append(typecheck::stmt(ir::new_assign_stmt(base::pos, asan_modulename, ir::new_string(base::pos, types::local_pkg.name + "\000"))))
        c = tconv(typecheck::nod_addr(asan_modulename), types::types[types::TUNSAFEPTR])
        c = tconv(c, types::new_ptr(def_stringstruct))
        c = ir::new_selector_expr(base::pos, ir::ODOT, c, lname("data"))
        set_field("moduleName", c, i)
        let asan_li = ir::new_index_expr(base::pos, asanlocation, ir::new_int(base::pos, i as int64))
        let filename = ir::new_string(base::pos, base::ctxt.pos_table.pos(n.pos()).filename() + "\000")
        init.append(typecheck::stmt(ir::new_assign_stmt(base::pos, asan_filename, filename)))
        c = tconv(typecheck::nod_addr(asan_filename), types::types[types::TUNSAFEPTR])
        c = tconv(c, types::new_ptr(def_stringstruct))
        c = ir::new_selector_expr(base::pos, ir::ODOT, c, lname("data"))
        init.append(typecheck::stmt(ir::new_assign_stmt(base::pos, ir::new_selector_expr(base::pos, ir::ODOT, asan_li, lname("filename")), c)))
        let line = ir::new_int(base::pos, n.pos().lico.line() as int64)
        init.append(typecheck::stmt(ir::new_assign_stmt(base::pos, ir::new_selector_expr(base::pos, ir::ODOT, asan_li, lname("line")), line)))
        let col = ir::new_int(base::pos, n.pos().lico.col() as int64)
        init.append(typecheck::stmt(ir::new_assign_stmt(base::pos, ir::new_selector_expr(base::pos, ir::ODOT, asan_li, lname("column")), col)))
        c = tconv(typecheck::nod_addr(asan_li), types::types[types::TUNSAFEPTR])
        c = tconv(c, types::types[types::TUINTPTR])
        set_field("sourceLocation", c, i)
    }
    fn.body.append(init...)
    return globals
}

function createtypes() -> (&types::Type, &types::Type, &types::Type) {
    let up = types::types[types::TUINTPTR]
    let i32 = types::types[types::TINT32]
    let fname = typecheck::lookup
    let nxp = src::no_x_pos
    let nfield = types::new_field
    let asan_global = types::new_struct([
        nfield(nxp, fname("beg"), up), nfield(nxp, fname("size"), up),
        nfield(nxp, fname("sizeWithRedzone"), up), nfield(nxp, fname("name"), up),
        nfield(nxp, fname("moduleName"), up), nfield(nxp, fname("hasDynamicInit"), up),
        nfield(nxp, fname("sourceLocation"), up), nfield(nxp, fname("odrIndicator"), up)
    ])
    types::calc_size(asan_global)
    let asan_location = types::new_struct([nfield(nxp, fname("filename"), up), nfield(nxp, fname("line"), i32), nfield(nxp, fname("column"), i32)])
    types::calc_size(asan_location)
    let def_string = types::new_struct([types::new_field(nxp, fname("data"), up), types::new_field(nxp, fname("len"), up)])
    types::calc_size(def_string)
    return (asan_global, asan_location, def_string)
}

// Calculate redzone for globals.
export function get_redzone_size_for_global(size: int64) -> int64 {
    let max_rz = (1 << 18) as int64
    let min_rz = 32 as int64
    let mutable red_zone = size / min_rz / 4 * min_rz
    when {
        red_zone > max_rz => {
            red_zone = max_rz
        }
        red_zone < min_rz => {
            red_zone = min_rz
        }
    }
    if size % min_rz != 0 {
        red_zone += min_rz - size % min_rz
    }
    return red_zone
}

// instrument_globals_map contains only package-local (and unlinknamed from somewhere else)
// globals.
// And the key is the object name. For example, in package p, a global foo would be in this
// map as "foo".
// Consider range over maps is nondeterministic, make a slice to hold all the values in the
// InstrumentGlobalsMap and iterate over the InstrumentGlobalsSlice.
export let mutable instrument_globals_map = ({string: ir::Node})::new()

export let mutable instrument_globals_slice = ([ir::Node])::with_capacity(0)

function can_instrument_global(g: ir::Node) -> boolean {
    if g.op() != ir::ONAME {
        return false
    }
    let mutable n = assert_as<&ir::Name>(g)
    if n.class == ir::PFUNC {
        return false
    }
    if n.sym().pkg != types::local_pkg {
        return false
    }
    if strings::contains(n.sym().name, "cgo") {
        return false
    }
    if n.sym().pkg.path == "internal/fuzz" and (n.sym().name == "_counters" or n.sym().name == "_ecounters") {
        return false
    }
    if n.sym().linkname != "" {
        return false
    }
    return true
}
