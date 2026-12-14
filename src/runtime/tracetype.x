// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Trace type table.

// Translated from go1.27.5 src/runtime/tracetype.go
module runtime

import internal.abi
import internal.goarch
import internal.trace.tracev2
import unsafe

// TraceTypeTable maps types to unique uint32 ids.
// It is lock-free for reading.
struct TraceTypeTable {
    tab: TraceMap,
}

// TraceTypeTable.put returns a unique id for the type typ and caches it in the table,
// if it's seeing it for the first time.
// N.B. typ must be kept alive forever for this to work correctly.
function (mutable t: &TraceTypeTable).put(mutable typ: &abi::Type) -> uint64 {
    if typ == nil {
        return 0
    }
    let (id, _) = t.tab.put(noescape((&typ) as unsafe::Pointer), goarch::PTR_SIZE)
    return id
}

// TraceTypeTable.dump writes all previously cached types to trace buffers and
// releases all memory and resets state. It must only be called once the caller
// can guarantee that there are no more writers to the table.
function (mutable t: &TraceTypeTable).dump(gen: uintptr) {
    let mutable w = unsafe_trace_exp_writer(gen, nil, tracev2::ALLOC_FREE)
    {
        let root = t.tab.root.load() as &TraceMapNode
        if root != nil {
            w = dump_types_rec(root, w)
        }
    }
    w.flush().end()
    t.tab.reset()
}

//go:linkname dump_types_rec runtime.dumpTypesRec
function dump_types_rec(mutable node: &TraceMapNode, mutable w: TraceWriter) -> TraceWriter {
    let mutable typ = (*((&node.data[0]) as unsafe::Pointer as &unsafe::Pointer)) as &abi::Type
    let typ_name = to_r_type(typ).string()
    let max_bytes = 1 + 5 * TRACE_BYTES_PER_NUMBER + typ_name.length()
    let mutable flushed: boolean = false
    (w, flushed) = w.ensure(1 + max_bytes)
    if flushed {
        w.trace_buf.byte(TRACE_ALLOC_FREE_TYPES_BATCH as byte)
    }
    w.trace_buf.varint(node.id)
    w.trace_buf.varint(typ as unsafe::Pointer as uintptr as uint64)
    w.trace_buf.varint(typ.size() as uint64)
    w.trace_buf.varint(typ.ptr_bytes as uint64)
    w.trace_buf.varint(typ_name.length() as uint64)
    w.trace_buf.string_data(typ_name)
    for i in 0..<node.children.length() {
        let child = node.children[i].load()
        if child == nil {
            continue
        }
        w = dump_types_rec(child as &TraceMapNode, w)
    }
    return w
}
