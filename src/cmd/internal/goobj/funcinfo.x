// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/goobj/funcinfo.go
module goobj

import bytes
import encoding.binary
import internal.abi

// CUFileIndex is used to index the filenames that are stored in the
// per-package/per-CU FileList.
export type CUFileIndex = uint32

// FuncInfo is serialized as a symbol (aux symbol). The symbol data is
// the binary encoding of the struct below.
export struct FuncInfo {
    export args: uint32,
    export locals: uint32,
    export func_id: abi::FuncID,
    export func_flag: abi::FuncFlag,
    export start_line: int32,
    export file: [CUFileIndex],
    export inl_tree: [InlTreeNode],
}

export function (mutable a: &FuncInfo).write(mutable w: &bytes::Buffer) {
    let write_uint8 = function(x: uint8) {
        w.write_byte(x)
    }
    let b: [byte; 4] = ([byte; 4])::zero()
    let write_uint32 = function(x: uint32) {
        binary::little_endian.put_uint32(b[..], x)
        w.write(b[..])
    }
    write_uint32(a.args)
    write_uint32(a.locals)
    write_uint8(a.func_id as uint8)
    write_uint8(a.func_flag as uint8)
    write_uint8(0)
    write_uint8(0)
    write_uint32(a.start_line as uint32)
    write_uint32(a.file.length() as uint32)
    for f in a.file {
        write_uint32(f as uint32)
    }
    write_uint32(a.inl_tree.length() as uint32)
    for i in 0..<a.inl_tree.length() {
        a.inl_tree[i].write(w)
    }
}

// FuncInfoLengths is a cache containing a roadmap of offsets and
// lengths for things within a serialized FuncInfo. Each length field
// stores the number of items (e.g. files, inltree nodes, etc), and the
// corresponding "off" field stores the byte offset of the start of
// the items in question.
export struct FuncInfoLengths {
    export num_file: uint32,
    export file_off: uint32,
    export num_inl_tree: uint32,
    export inl_tree_off: uint32,
    export initialized: boolean,
}

export function (&FuncInfo).read_func_info_lengths(b: [byte]) -> FuncInfoLengths {
    let mutable result = FuncInfoLengths {}
    // Offset to the number of the file table. This value is determined by counting
    // the number of bytes until we write funcdataoff to the file.
    const NUMFILE_OFF = 16
    result.num_file = binary::little_endian.uint32(b[NUMFILE_OFF..])
    result.file_off = NUMFILE_OFF + 4
    let numinltree_off = result.file_off + 4 * result.num_file
    result.num_inl_tree = binary::little_endian.uint32(b[numinltree_off..])
    result.inl_tree_off = numinltree_off + 4
    result.initialized = true
    return result
}

export function (&FuncInfo).read_args(b: [byte]) -> uint32 {
    return binary::little_endian.uint32(b)
}

export function (&FuncInfo).read_locals(b: [byte]) -> uint32 {
    return binary::little_endian.uint32(b[4..])
}

export function (&FuncInfo).read_func_id(b: [byte]) -> abi::FuncID {
    return b[8] as abi::FuncID
}

export function (&FuncInfo).read_func_flag(b: [byte]) -> abi::FuncFlag {
    return b[9] as abi::FuncFlag
}

export function (&FuncInfo).read_start_line(b: [byte]) -> int32 {
    return binary::little_endian.uint32(b[12..]) as int32
}

export function (&FuncInfo).read_file(b: [byte], filesoff: uint32, k: uint32) -> CUFileIndex {
    return binary::little_endian.uint32(b[filesoff + 4 * k..]) as CUFileIndex
}

export function (&FuncInfo).read_inl_tree(b: [byte], inltreeoff: uint32, k: uint32) -> InlTreeNode {
    const INL_TREE_NODE_SIZE = 4 * 6
    let mutable result = InlTreeNode {}
    result.read(b[inltreeoff + k * INL_TREE_NODE_SIZE..])
    return result
}

// InlTreeNode is the serialized form of FileInfo.InlTree.
export struct InlTreeNode {
    export parent: int32,
    export file: CUFileIndex,
    export line: int32,
    export func: SymRef,
    export parent_pc: int32,
}

export function (inl: &InlTreeNode).write(mutable w: &bytes::Buffer) {
    let b: [byte; 4] = ([byte; 4])::zero()
    let write_uint32 = function(x: uint32) {
        binary::little_endian.put_uint32(b[..], x)
        w.write(b[..])
    }
    write_uint32(inl.parent as uint32)
    write_uint32(inl.file as uint32)
    write_uint32(inl.line as uint32)
    write_uint32(inl.func.pkg_idx)
    write_uint32(inl.func.sym_idx)
    write_uint32(inl.parent_pc as uint32)
}

// InlTreeNode.read an InlTreeNode from b, return the remaining bytes.
export function (mutable inl: &InlTreeNode).read(mutable b: [byte]) -> [byte] {
    let read_uint32 = function() -> uint32 {
        let x = binary::little_endian.uint32(b)
        b = b[4..]
        return x
    }
    inl.parent = read_uint32() as int32
    inl.file = read_uint32() as CUFileIndex
    inl.line = read_uint32() as int32
    inl.func = SymRef { pkg_idx: read_uint32(), sym_idx: read_uint32() }
    inl.parent_pc = read_uint32() as int32
    return b
}
