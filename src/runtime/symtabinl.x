// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/symtabinl.go
module runtime

import internal.abi
import unsafe as _

// InlinedCall is the encoding of entries in the FUNCDATA_InlTree table.
struct InlinedCall {
    func_id: abi::FuncID,
    _pad0: [byte; 3],
    name_off: int32,
    parent_pc: int32,
    start_line: int32,
}

// An inlineUnwinder iterates over the stack of inlined calls at a PC by
// decoding the inline table. The last step of iteration is always the frame of
// the physical function, so there's always at least one frame.
// This is typically used as:
// for u, uf := newInlineUnwinder(...); uf.valid(); uf = u.next(uf) { ... }
// Implementation note: This is used in contexts that disallow write barriers.
// Hence, the constructor returns this by value and pointer receiver methods
// must not mutate pointer fields. Also, we keep the mutable state in a separate
// struct mostly to keep both structs SSA-able, which generates much better
// code.
struct InlineUnwinder {
    f: FuncInfo,
    inl_tree: &[InlinedCall; 1 << 20],
}

// An inlineFrame is a position in an inlineUnwinder.
struct InlineFrame {
    pc: uintptr,
    index: int32,
}

// new_inline_unwinder creates an inlineUnwinder initially set to the inner-most
// inlined frame at PC. PC should be a "call PC" (not a "return PC").
// This unwinder uses non-strict handling of PC because it's assumed this is
// only ever used for symbolic debugging. If things go really wrong, it'll just
// fall back to the outermost frame.
// newInlineUnwinder should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/phuslu/log
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname new_inline_unwinder runtime.newInlineUnwinder
function new_inline_unwinder(f: FuncInfo, pc: uintptr) -> (InlineUnwinder, InlineFrame) {
    let inldata = funcdata(f, abi::FUNCDATA_INL_TREE)
    if inldata == nil {
        return (InlineUnwinder { f: f }, InlineFrame { pc: pc, index: -1 })
    }
    let inl_tree = inldata as &[InlinedCall; 1 << 20]
    let mutable u = InlineUnwinder { f: f, inl_tree: inl_tree }
    return (u, u.resolve_internal(pc))
}

function (u: &InlineUnwinder).resolve_internal(pc: uintptr) -> InlineFrame {
    return InlineFrame { pc: pc, index: pcdatavalue1(u.f, abi::PCDATA_INL_TREE_INDEX, pc, false) }
}

function (uf: InlineFrame).valid() -> boolean {
    return uf.pc != 0
}

// InlineUnwinder.next returns the frame representing uf's logical caller.
function (mutable u: &InlineUnwinder).next(mutable uf: InlineFrame) -> InlineFrame {
    if uf.index < 0 {
        uf.pc = 0
        return uf
    }
    let parent_pc = u.inl_tree[uf.index].parent_pc
    return u.resolve_internal(u.f.entry() + (parent_pc as uintptr))
}

// InlineUnwinder.is_inlined returns whether uf is an inlined frame.
function (u: &InlineUnwinder).is_inlined(uf: InlineFrame) -> boolean {
    return uf.index >= 0
}

// InlineUnwinder.src_func returns the srcFunc representing the given frame.
// srcFunc should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/phuslu/log
// Do not remove or change the type signature.
// See go.dev/issue/67401.
// The go:linkname is below.
function (mutable u: &InlineUnwinder).src_func(uf: InlineFrame) -> SrcFunc {
    if uf.index < 0 {
        return u.f.src_func()
    }
    let t = &u.inl_tree[uf.index]
    return SrcFunc { datap: u.f.datap, name_off: t.name_off, start_line: t.start_line, func_id: t.func_id }
}

//go:linkname bad_src_func runtime.(*inlineUnwinder).srcFunc
extern function bad_src_func(_: &InlineUnwinder, _: InlineFrame) -> SrcFunc

// InlineUnwinder.file_line returns the file name and line number of the call within the given
// frame. As a convenience, for the innermost frame, it returns the file and
//line of the PC this unwinder was started at (often this is a call to another
// physical function).
// It returns "?", 0 if something goes wrong.
function (u: &InlineUnwinder).file_line(uf: InlineFrame) -> (string, integer) {
    let mutable file: string = ""
    let mutable line32: int32 = 0
    (file, line32) = funcline1(u.f, uf.pc, false)
    return (file, line32 as integer)
}
