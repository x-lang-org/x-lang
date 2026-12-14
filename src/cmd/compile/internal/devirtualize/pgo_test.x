// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/devirtualize/pgo_test.go
module devirtualize

import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.pgoir
import cmd.compile.internal.typecheck
import cmd.compile.internal.types
import cmd.internal.obj
import cmd.internal.pgo
import cmd.internal.src
import cmd.internal.sys
import testing

function init() {
    types::ptr_size = 8
    types::reg_size = 8
    types::max_width = 1 << 50
    base::ctxt = &obj::Link { arch: &obj::LinkArch { arch: &sys::Arch { alignment: 1, can_merge_loads: true } } }
    typecheck::init_universe()
    base::debug.pgo_debug = 3
}

function make_pos(b: &src::PosBase, line: uint, col: uint) -> src::XPos {
    return base::ctxt.pos_table.x_pos(src::make_pos(b, line, col))
}

struct ProfileBuilder {
    p: &pgoir::Profile,
}

function new_profile_builder() -> &ProfileBuilder {
    return &ProfileBuilder { p: &pgoir::Profile { weighted_cg: &pgoir::IRGraph { ir_nodes: ({string: &pgoir::IRNode})::new() } } }
}

// ProfileBuilder.profile returns the constructed profile.
export function (p: &ProfileBuilder).profile() -> &pgoir::Profile {
    return p.p
}

// ProfileBuilder.new_node creates a new IRNode and adds it to the profile.
// fn may be nil, in which case the node will set LinkerSymbolName.
export function (mutable p: &ProfileBuilder).new_node(name: string, fn: &ir::Func) -> &pgoir::IRNode {
    let mutable n = &pgoir::IRNode { out_edges: ({pgo::NamedCallEdge: &pgoir::IREdge})::new() }
    if fn != nil {
        n.ast = fn
    } else {
        n.linker_symbol_name = name
    }
    p.p.weighted_cg.ir_nodes[name] = n
    return n
}

// Add a new call edge from caller to callee.
function add_edge(mutable caller: &pgoir::IRNode, mutable callee: &pgoir::IRNode, offset: integer, weight: int64) {
    let named_edge = pgo::NamedCallEdge { caller_name: caller.name(), callee_name: callee.name(), call_site_offset: offset }
    let ir_edge = &pgoir::IREdge { src: caller, dst: callee, call_site_offset: offset, weight: weight }
    caller.out_edges[named_edge] = ir_edge
}

// Create a new struct type named structName with a method named methName and
// return the method.
function make_struct_with_method(mutable pkg: &types::Pkg, struct_name: string, meth_name: string) -> &ir::Func {
    let mutable struct_type = types::new_struct(nil)
    let recv = types::new_field(src::no_x_pos, typecheck::lookup(struct_name), struct_type)
    let sig = types::new_signature(recv, nil, nil)
    let fn = ir::new_func(src::no_x_pos, src::no_x_pos, pkg.lookup(struct_name + "." + meth_name), sig)
    struct_type.set_methods([types::new_field(src::no_x_pos, typecheck::lookup(meth_name), sig)])
    return fn
}

export function test_find_hot_concrete_interface_callee(mutable t: &testing::T) {
    let mutable p = new_profile_builder()
    let mutable pkg_foo = types::new_pkg("example.com/foo", "foo")
    let base_pos = src::new_file_base("foo.go", "/foo.go")
    // Caller start line.
    const CALLER_START = 42
    // The line offset of the call we care about.
    const CALL_OFFSET = 1
    // The line offset of some other call we don't care about.
    const WRONG_CALL_OFFSET = 2
    let foo_sig = types::new_signature(types::fake_recv(), nil, nil)
    let method = types::new_field(src::no_x_pos, typecheck::lookup("Foo"), foo_sig)
    let iface = types::new_interface([method])
    let caller_fn = ir::new_func(make_pos(base_pos, CALLER_START, 1), src::no_x_pos, pkg_foo.lookup("Caller"), types::new_signature(nil, nil, nil))
    let hot_callee_fn = make_struct_with_method(pkg_foo, "HotCallee", "Foo")
    let cold_callee_fn = make_struct_with_method(pkg_foo, "ColdCallee", "Foo")
    let wrong_line_callee_fn = make_struct_with_method(pkg_foo, "WrongLineCallee", "Foo")
    let wrong_method_callee_fn = make_struct_with_method(pkg_foo, "WrongMethodCallee", "Bar")
    let caller_node = p.new_node("example.com/foo.Caller", caller_fn)
    let hot_callee_node = p.new_node("example.com/foo.HotCallee.Foo", hot_callee_fn)
    let cold_callee_node = p.new_node("example.com/foo.ColdCallee.Foo", cold_callee_fn)
    let wrong_line_callee_node = p.new_node("example.com/foo.WrongCalleeLine.Foo", wrong_line_callee_fn)
    let wrong_method_callee_node = p.new_node("example.com/foo.WrongCalleeMethod.Foo", wrong_method_callee_fn)
    let hot_missing_callee_node = p.new_node("example.com/bar.HotMissingCallee.Foo", nil)
    add_edge(caller_node, wrong_line_callee_node, WRONG_CALL_OFFSET, 100)
    add_edge(caller_node, wrong_method_callee_node, CALL_OFFSET, 100)
    add_edge(caller_node, hot_callee_node, CALL_OFFSET, 10)
    add_edge(caller_node, cold_callee_node, CALL_OFFSET, 1)
    add_edge(caller_node, hot_missing_callee_node, CALL_OFFSET, 10)
    let sel = typecheck::new_method_expr(src::no_x_pos, iface, typecheck::lookup("Foo"))
    let call = ir::new_call_expr(make_pos(base_pos, CALLER_START + CALL_OFFSET, 1), ir::OCALLINTER, sel, nil)
    let (got_fn, got_weight) = find_hot_concrete_interface_callee(p.profile(), caller_fn, call)
    if got_fn != hot_callee_fn {
        t.common.errorf("findHotConcreteInterfaceCallee func got %v want %v", got_fn, hot_callee_fn)
    }
    if got_weight != 10 {
        t.common.errorf("findHotConcreteInterfaceCallee weight got %v want 10", got_weight)
    }
}

export function test_find_hot_concrete_function_callee(mutable t: &testing::T) {
    let mutable p = new_profile_builder()
    let mutable pkg_foo = types::new_pkg("example.com/foo", "foo")
    let base_pos = src::new_file_base("foo.go", "/foo.go")
    // Caller start line.
    const CALLER_START = 42
    // The line offset of the call we care about.
    const CALL_OFFSET = 1
    let caller_fn = ir::new_func(make_pos(base_pos, CALLER_START, 1), src::no_x_pos, pkg_foo.lookup("Caller"), types::new_signature(nil, nil, nil))
    let hot_callee_fn = ir::new_func(src::no_x_pos, src::no_x_pos, pkg_foo.lookup("HotCallee"), types::new_signature(nil, nil, nil))
    let wrong_callee_fn = ir::new_func(src::no_x_pos, src::no_x_pos, pkg_foo.lookup("WrongCallee"), types::new_signature(nil, nil, [types::new_field(src::no_x_pos, nil, types::types[types::TBOOL])]))
    let caller_node = p.new_node("example.com/foo.Caller", caller_fn)
    let hot_callee_node = p.new_node("example.com/foo.HotCallee", hot_callee_fn)
    let wrong_callee_node = p.new_node("example.com/foo.WrongCallee", wrong_callee_fn)
    add_edge(caller_node, wrong_callee_node, CALL_OFFSET, 100)
    add_edge(caller_node, hot_callee_node, CALL_OFFSET, 10)
    let name = ir::new_name_at(src::no_x_pos, typecheck::lookup("fn"), types::new_signature(nil, nil, nil))
    let call = ir::new_call_expr(make_pos(base_pos, CALLER_START + CALL_OFFSET, 1), ir::OCALL, name, nil)
    let (got_fn, got_weight) = find_hot_concrete_function_callee(p.profile(), caller_fn, call)
    if got_fn != hot_callee_fn {
        t.common.errorf("findHotConcreteFunctionCallee func got %v want %v", got_fn, hot_callee_fn)
    }
    if got_weight != 10 {
        t.common.errorf("findHotConcreteFunctionCallee weight got %v want 10", got_weight)
    }
}
