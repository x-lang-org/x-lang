// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/simd/archsimd/_gen/simdgen/gen_simdGenericOps.go
module main

import bytes
import simd.archsimd._gen.sgutil

// write_simd_generic_ops generates the generic ops for the current architecture,
// merges them with existing ops from other architectures, and returns the
// result as a buffer ready for writing.
function write_simd_generic_ops(ops: [Operation], generic_ops_file_path: string) -> &bytes::Buffer {
    let current_arch_1 = current_arch().arch
    let mutable new_ops: [sgutil::GenericOpsData] = nil
    for op in ops {
        if op.raw_operation.no_generic_ops != nil and *op.raw_operation.no_generic_ops == "true" {
            continue
        }
        if op.skip_masked_method() {
            continue
        }
        let (_, _, _, imm_type, g_op, _) = op.shape()
        new_ops = new_ops.appending(sgutil::GenericOpsData {
            op_name: g_op.generic_name(),
            op_in_len: g_op.in.length(),
            comm: op.raw_operation.commutative,
            has_aux: imm_type == VAR_IMM or imm_type == VAR_IMM_LIM or imm_type == CONST_VAR_IMM,
            archs: [current_arch_1],
        })
    }
    let buf = sgutil::merge_simd_generic_ops(new_ops, generic_ops_file_path, current_arch_1)
    return buf
}
