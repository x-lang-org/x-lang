// Code generated from _gen/Wasm.rules using 'go generate'; DO NOT EDIT.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/rewriteWasm.go
module ssa

import math
import cmd.compile.internal.types
import unsafe as _

//go:linkname rewrite_value_wasm cmd/compile/internal/ssa.rewriteValueWasm
function rewrite_value_wasm(mutable v: &Value) -> boolean {
    when v.op is {
        OP_ABS => {
            v.op = OP_WASM_F64_ABS
            return true
        }
        OP_ABS_FLOAT32X4 => {
            v.op = OP_WASM_F32X4_ABS
            return true
        }
        OP_ABS_FLOAT64X2 => {
            v.op = OP_WASM_F64X2_ABS
            return true
        }
        OP_ABS_INT16X8 => {
            v.op = OP_WASM_I16X8_ABS
            return true
        }
        OP_ABS_INT32X4 => {
            v.op = OP_WASM_I32X4_ABS
            return true
        }
        OP_ABS_INT64X2 => {
            v.op = OP_WASM_I64X2_ABS
            return true
        }
        OP_ABS_INT8X16 => {
            v.op = OP_WASM_I8X16_ABS
            return true
        }
        OP_ADD16 => {
            v.op = OP_WASM_I64_ADD
            return true
        }
        OP_ADD32 => {
            v.op = OP_WASM_I64_ADD
            return true
        }
        OP_ADD32_F => {
            v.op = OP_WASM_F32_ADD
            return true
        }
        OP_ADD64 => {
            v.op = OP_WASM_I64_ADD
            return true
        }
        OP_ADD64_F => {
            v.op = OP_WASM_F64_ADD
            return true
        }
        OP_ADD8 => {
            v.op = OP_WASM_I64_ADD
            return true
        }
        OP_ADD_FLOAT32X4 => {
            v.op = OP_WASM_F32X4_ADD
            return true
        }
        OP_ADD_FLOAT64X2 => {
            v.op = OP_WASM_F64X2_ADD
            return true
        }
        OP_ADD_INT16X8 => {
            v.op = OP_WASM_I16X8_ADD
            return true
        }
        OP_ADD_INT32X4 => {
            v.op = OP_WASM_I32X4_ADD
            return true
        }
        OP_ADD_INT64X2 => {
            v.op = OP_WASM_I64X2_ADD
            return true
        }
        OP_ADD_INT8X16 => {
            v.op = OP_WASM_I8X16_ADD
            return true
        }
        OP_ADD_PTR => {
            v.op = OP_WASM_I64_ADD
            return true
        }
        OP_ADD_SATURATED_INT16X8 => {
            v.op = OP_WASM_I16X8_ADD_SAT_S
            return true
        }
        OP_ADD_SATURATED_INT8X16 => {
            v.op = OP_WASM_I8X16_ADD_SAT_S
            return true
        }
        OP_ADD_SATURATED_UINT16X8 => {
            v.op = OP_WASM_I16X8_ADD_SAT_U
            return true
        }
        OP_ADD_SATURATED_UINT8X16 => {
            v.op = OP_WASM_I8X16_ADD_SAT_U
            return true
        }
        OP_ADDR => {
            return rewrite_value_wasm_op_addr(v)
        }
        OP_AND16 => {
            v.op = OP_WASM_I64_AND
            return true
        }
        OP_AND32 => {
            v.op = OP_WASM_I64_AND
            return true
        }
        OP_AND64 => {
            v.op = OP_WASM_I64_AND
            return true
        }
        OP_AND8 => {
            v.op = OP_WASM_I64_AND
            return true
        }
        OP_AND_B => {
            v.op = OP_WASM_I64_AND
            return true
        }
        OP_AND_INT16X8 => {
            v.op = OP_WASM_V128_AND
            return true
        }
        OP_AND_INT32X4 => {
            v.op = OP_WASM_V128_AND
            return true
        }
        OP_AND_INT64X2 => {
            v.op = OP_WASM_V128_AND
            return true
        }
        OP_AND_INT8X16 => {
            v.op = OP_WASM_V128_AND
            return true
        }
        OP_AND_NOT_INT16X8 => {
            v.op = OP_WASM_V128_ANDNOT
            return true
        }
        OP_AND_NOT_INT32X4 => {
            v.op = OP_WASM_V128_ANDNOT
            return true
        }
        OP_AND_NOT_INT64X2 => {
            v.op = OP_WASM_V128_ANDNOT
            return true
        }
        OP_AND_NOT_INT8X16 => {
            v.op = OP_WASM_V128_ANDNOT
            return true
        }
        OP_AND_NOT_UINT16X8 => {
            v.op = OP_WASM_V128_ANDNOT
            return true
        }
        OP_AND_NOT_UINT32X4 => {
            v.op = OP_WASM_V128_ANDNOT
            return true
        }
        OP_AND_NOT_UINT64X2 => {
            v.op = OP_WASM_V128_ANDNOT
            return true
        }
        OP_AND_NOT_UINT8X16 => {
            v.op = OP_WASM_V128_ANDNOT
            return true
        }
        OP_AND_UINT16X8 => {
            v.op = OP_WASM_V128_AND
            return true
        }
        OP_AND_UINT32X4 => {
            v.op = OP_WASM_V128_AND
            return true
        }
        OP_AND_UINT64X2 => {
            v.op = OP_WASM_V128_AND
            return true
        }
        OP_AND_UINT8X16 => {
            v.op = OP_WASM_V128_AND
            return true
        }
        OP_AVERAGE_UINT16X8 => {
            v.op = OP_WASM_I16X8_AVGR_U
            return true
        }
        OP_AVERAGE_UINT8X16 => {
            v.op = OP_WASM_I8X16_AVGR_U
            return true
        }
        OP_AVG64U => {
            return rewrite_value_wasm_op_avg64u(v)
        }
        OP_BIT_LEN16 => {
            return rewrite_value_wasm_op_bit_len16(v)
        }
        OP_BIT_LEN32 => {
            return rewrite_value_wasm_op_bit_len32(v)
        }
        OP_BIT_LEN64 => {
            return rewrite_value_wasm_op_bit_len64(v)
        }
        OP_BIT_LEN8 => {
            return rewrite_value_wasm_op_bit_len8(v)
        }
        OP_BIT_SELECT_INT16X8 => {
            v.op = OP_WASM_V128_BITSELECT
            return true
        }
        OP_BIT_SELECT_INT32X4 => {
            v.op = OP_WASM_V128_BITSELECT
            return true
        }
        OP_BIT_SELECT_INT64X2 => {
            v.op = OP_WASM_V128_BITSELECT
            return true
        }
        OP_BIT_SELECT_INT8X16 => {
            v.op = OP_WASM_V128_BITSELECT
            return true
        }
        OP_BIT_SELECT_UINT16X8 => {
            v.op = OP_WASM_V128_BITSELECT
            return true
        }
        OP_BIT_SELECT_UINT32X4 => {
            v.op = OP_WASM_V128_BITSELECT
            return true
        }
        OP_BIT_SELECT_UINT64X2 => {
            v.op = OP_WASM_V128_BITSELECT
            return true
        }
        OP_BIT_SELECT_UINT8X16 => {
            v.op = OP_WASM_V128_BITSELECT
            return true
        }
        OP_BROADCAST_FLOAT32X4 => {
            v.op = OP_WASM_F32X4_SPLAT
            return true
        }
        OP_BROADCAST_FLOAT64X2 => {
            v.op = OP_WASM_F64X2_SPLAT
            return true
        }
        OP_BROADCAST_INT16X8 => {
            v.op = OP_WASM_I16X8_SPLAT
            return true
        }
        OP_BROADCAST_INT32X4 => {
            v.op = OP_WASM_I32X4_SPLAT
            return true
        }
        OP_BROADCAST_INT64X2 => {
            v.op = OP_WASM_I64X2_SPLAT
            return true
        }
        OP_BROADCAST_INT8X16 => {
            v.op = OP_WASM_I8X16_SPLAT
            return true
        }
        OP_CEIL => {
            v.op = OP_WASM_F64_CEIL
            return true
        }
        OP_CEIL_FLOAT32X4 => {
            v.op = OP_WASM_F32X4_CEIL
            return true
        }
        OP_CEIL_FLOAT64X2 => {
            v.op = OP_WASM_F64X2_CEIL
            return true
        }
        OP_CLOSURE_CALL => {
            v.op = OP_WASM_LOWERED_CLOSURE_CALL
            return true
        }
        OP_COM16 => {
            return rewrite_value_wasm_op_com16(v)
        }
        OP_COM32 => {
            return rewrite_value_wasm_op_com32(v)
        }
        OP_COM64 => {
            return rewrite_value_wasm_op_com64(v)
        }
        OP_COM8 => {
            return rewrite_value_wasm_op_com8(v)
        }
        OP_COND_SELECT => {
            v.op = OP_WASM_SELECT
            return true
        }
        OP_CONST16 => {
            return rewrite_value_wasm_op_const16(v)
        }
        OP_CONST32 => {
            return rewrite_value_wasm_op_const32(v)
        }
        OP_CONST32_F => {
            v.op = OP_WASM_F32_CONST
            return true
        }
        OP_CONST64 => {
            v.op = OP_WASM_I64_CONST
            return true
        }
        OP_CONST64_F => {
            v.op = OP_WASM_F64_CONST
            return true
        }
        OP_CONST8 => {
            return rewrite_value_wasm_op_const8(v)
        }
        OP_CONST_BOOL => {
            return rewrite_value_wasm_op_const_bool(v)
        }
        OP_CONST_NIL => {
            return rewrite_value_wasm_op_const_nil(v)
        }
        OP_CONVERT => {
            v.op = OP_WASM_LOWERED_CONVERT
            return true
        }
        OP_CONVERT_LO2_TO_FLOAT64_INT32X4 => {
            v.op = OP_WASM_F64X2_CONVERT_LOW_I32X4_S
            return true
        }
        OP_CONVERT_LO2_TO_FLOAT64_UINT32X4 => {
            v.op = OP_WASM_F64X2_CONVERT_LOW_I32X4_U
            return true
        }
        OP_CONVERT_TO_FLOAT32_INT32X4 => {
            v.op = OP_WASM_F32X4_CONVERT_I32X4_S
            return true
        }
        OP_CONVERT_TO_FLOAT32_UINT32X4 => {
            v.op = OP_WASM_F32X4_CONVERT_I32X4_U
            return true
        }
        OP_CONVERT_TO_INT32_FLOAT32X4 => {
            v.op = OP_WASM_I32X4_TRUNC_SAT_F32X4_S
            return true
        }
        OP_CONVERT_TO_UINT32_FLOAT32X4 => {
            v.op = OP_WASM_I32X4_TRUNC_SAT_F32X4_U
            return true
        }
        OP_COPYSIGN => {
            v.op = OP_WASM_F64_COPYSIGN
            return true
        }
        OP_CTZ16 => {
            return rewrite_value_wasm_op_ctz16(v)
        }
        OP_CTZ16_NON_ZERO => {
            v.op = OP_WASM_I64_CTZ
            return true
        }
        OP_CTZ32 => {
            return rewrite_value_wasm_op_ctz32(v)
        }
        OP_CTZ32_NON_ZERO => {
            v.op = OP_WASM_I64_CTZ
            return true
        }
        OP_CTZ64 => {
            v.op = OP_WASM_I64_CTZ
            return true
        }
        OP_CTZ64_NON_ZERO => {
            v.op = OP_WASM_I64_CTZ
            return true
        }
        OP_CTZ8 => {
            return rewrite_value_wasm_op_ctz8(v)
        }
        OP_CTZ8_NON_ZERO => {
            v.op = OP_WASM_I64_CTZ
            return true
        }
        OP_CVT32_FTO32 => {
            v.op = OP_WASM_I64_TRUNC_SAT_F32_S
            return true
        }
        OP_CVT32_FTO32_U => {
            v.op = OP_WASM_I64_TRUNC_SAT_F32_U
            return true
        }
        OP_CVT32_FTO64 => {
            v.op = OP_WASM_I64_TRUNC_SAT_F32_S
            return true
        }
        OP_CVT32_FTO64_F => {
            v.op = OP_WASM_F64_PROMOTE_F32
            return true
        }
        OP_CVT32_FTO64_U => {
            v.op = OP_WASM_I64_TRUNC_SAT_F32_U
            return true
        }
        OP_CVT32_UTO32_F => {
            return rewrite_value_wasm_op_cvt32_uto32_f(v)
        }
        OP_CVT32_UTO64_F => {
            return rewrite_value_wasm_op_cvt32_uto64_f(v)
        }
        OP_CVT32TO32_F => {
            return rewrite_value_wasm_op_cvt32to32_f(v)
        }
        OP_CVT32TO64_F => {
            return rewrite_value_wasm_op_cvt32to64_f(v)
        }
        OP_CVT64_FTO32 => {
            v.op = OP_WASM_I64_TRUNC_SAT_F64_S
            return true
        }
        OP_CVT64_FTO32_F => {
            v.op = OP_WASM_F32_DEMOTE_F64
            return true
        }
        OP_CVT64_FTO32_U => {
            v.op = OP_WASM_I64_TRUNC_SAT_F64_U
            return true
        }
        OP_CVT64_FTO64 => {
            v.op = OP_WASM_I64_TRUNC_SAT_F64_S
            return true
        }
        OP_CVT64_FTO64_U => {
            v.op = OP_WASM_I64_TRUNC_SAT_F64_U
            return true
        }
        OP_CVT64_UTO32_F => {
            v.op = OP_WASM_F32_CONVERT_I64_U
            return true
        }
        OP_CVT64_UTO64_F => {
            v.op = OP_WASM_F64_CONVERT_I64_U
            return true
        }
        OP_CVT64TO32_F => {
            v.op = OP_WASM_F32_CONVERT_I64_S
            return true
        }
        OP_CVT64TO64_F => {
            v.op = OP_WASM_F64_CONVERT_I64_S
            return true
        }
        OP_CVT_BOOL_TO_UINT8 => {
            v.op = OP_COPY
            return true
        }
        OP_DIV16 => {
            return rewrite_value_wasm_op_div16(v)
        }
        OP_DIV16U => {
            return rewrite_value_wasm_op_div16u(v)
        }
        OP_DIV32 => {
            return rewrite_value_wasm_op_div32(v)
        }
        OP_DIV32_F => {
            v.op = OP_WASM_F32_DIV
            return true
        }
        OP_DIV32U => {
            return rewrite_value_wasm_op_div32u(v)
        }
        OP_DIV64 => {
            return rewrite_value_wasm_op_div64(v)
        }
        OP_DIV64_F => {
            v.op = OP_WASM_F64_DIV
            return true
        }
        OP_DIV64U => {
            v.op = OP_WASM_I64_DIV_U
            return true
        }
        OP_DIV8 => {
            return rewrite_value_wasm_op_div8(v)
        }
        OP_DIV8U => {
            return rewrite_value_wasm_op_div8u(v)
        }
        OP_DIV_FLOAT32X4 => {
            v.op = OP_WASM_F32X4_DIV
            return true
        }
        OP_DIV_FLOAT64X2 => {
            v.op = OP_WASM_F64X2_DIV
            return true
        }
        OP_EQ16 => {
            return rewrite_value_wasm_op_eq16(v)
        }
        OP_EQ32 => {
            return rewrite_value_wasm_op_eq32(v)
        }
        OP_EQ32_F => {
            v.op = OP_WASM_F32_EQ
            return true
        }
        OP_EQ64 => {
            v.op = OP_WASM_I64_EQ
            return true
        }
        OP_EQ64_F => {
            v.op = OP_WASM_F64_EQ
            return true
        }
        OP_EQ8 => {
            return rewrite_value_wasm_op_eq8(v)
        }
        OP_EQ_B => {
            v.op = OP_WASM_I64_EQ
            return true
        }
        OP_EQ_PTR => {
            v.op = OP_WASM_I64_EQ
            return true
        }
        OP_EQUAL_FLOAT32X4 => {
            v.op = OP_WASM_F32X4_EQ
            return true
        }
        OP_EQUAL_FLOAT64X2 => {
            v.op = OP_WASM_F64X2_EQ
            return true
        }
        OP_EQUAL_INT16X8 => {
            v.op = OP_WASM_I16X8_EQ
            return true
        }
        OP_EQUAL_INT32X4 => {
            v.op = OP_WASM_I32X4_EQ
            return true
        }
        OP_EQUAL_INT64X2 => {
            v.op = OP_WASM_I64X2_EQ
            return true
        }
        OP_EQUAL_INT8X16 => {
            v.op = OP_WASM_I8X16_EQ
            return true
        }
        OP_EQUAL_UINT16X8 => {
            v.op = OP_WASM_I16X8_EQ
            return true
        }
        OP_EQUAL_UINT32X4 => {
            v.op = OP_WASM_I32X4_EQ
            return true
        }
        OP_EQUAL_UINT64X2 => {
            v.op = OP_WASM_I64X2_EQ
            return true
        }
        OP_EQUAL_UINT8X16 => {
            v.op = OP_WASM_I8X16_EQ
            return true
        }
        OP_EXTEND_HI2_TO_INT64_INT32X4 => {
            v.op = OP_WASM_I64X2_EXTEND_HIGH_I32X4_S
            return true
        }
        OP_EXTEND_HI2_TO_UINT64_UINT32X4 => {
            v.op = OP_WASM_I64X2_EXTEND_HIGH_I32X4_U
            return true
        }
        OP_EXTEND_HI4_TO_INT32_INT16X8 => {
            v.op = OP_WASM_I32X4_EXTEND_HIGH_I16X8_S
            return true
        }
        OP_EXTEND_HI4_TO_UINT32_UINT16X8 => {
            v.op = OP_WASM_I32X4_EXTEND_HIGH_I16X8_U
            return true
        }
        OP_EXTEND_HI8_TO_INT16_INT8X16 => {
            v.op = OP_WASM_I16X8_EXTEND_HIGH_I8X16_S
            return true
        }
        OP_EXTEND_HI8_TO_UINT16_UINT8X16 => {
            v.op = OP_WASM_I16X8_EXTEND_HIGH_I8X16_U
            return true
        }
        OP_EXTEND_LO2_TO_INT64_INT32X4 => {
            v.op = OP_WASM_I64X2_EXTEND_LOW_I32X4_S
            return true
        }
        OP_EXTEND_LO2_TO_UINT64_UINT32X4 => {
            v.op = OP_WASM_I64X2_EXTEND_LOW_I32X4_U
            return true
        }
        OP_EXTEND_LO4_TO_INT32_INT16X8 => {
            v.op = OP_WASM_I32X4_EXTEND_LOW_I16X8_S
            return true
        }
        OP_EXTEND_LO4_TO_UINT32_UINT16X8 => {
            v.op = OP_WASM_I32X4_EXTEND_LOW_I16X8_U
            return true
        }
        OP_EXTEND_LO8_TO_INT16_INT8X16 => {
            v.op = OP_WASM_I16X8_EXTEND_LOW_I8X16_S
            return true
        }
        OP_EXTEND_LO8_TO_UINT16_UINT8X16 => {
            v.op = OP_WASM_I16X8_EXTEND_LOW_I8X16_U
            return true
        }
        OP_FLOOR => {
            v.op = OP_WASM_F64_FLOOR
            return true
        }
        OP_FLOOR_FLOAT32X4 => {
            v.op = OP_WASM_F32X4_FLOOR
            return true
        }
        OP_FLOOR_FLOAT64X2 => {
            v.op = OP_WASM_F64X2_FLOOR
            return true
        }
        OP_GET_CALLER_PC => {
            v.op = OP_WASM_LOWERED_GET_CALLER_PC
            return true
        }
        OP_GET_CALLER_SP => {
            v.op = OP_WASM_LOWERED_GET_CALLER_SP
            return true
        }
        OP_GET_CLOSURE_PTR => {
            v.op = OP_WASM_LOWERED_GET_CLOSURE_PTR
            return true
        }
        OP_GET_ELEM_FLOAT32X4 => {
            v.op = OP_WASM_F32X4_EXTRACT_LANE
            return true
        }
        OP_GET_ELEM_FLOAT64X2 => {
            v.op = OP_WASM_F64X2_EXTRACT_LANE
            return true
        }
        OP_GET_ELEM_INT16X8 => {
            v.op = OP_WASM_I16X8_EXTRACT_LANE_S
            return true
        }
        OP_GET_ELEM_INT32X4 => {
            v.op = OP_WASM_I32X4_EXTRACT_LANE
            return true
        }
        OP_GET_ELEM_INT64X2 => {
            v.op = OP_WASM_I64X2_EXTRACT_LANE
            return true
        }
        OP_GET_ELEM_INT8X16 => {
            v.op = OP_WASM_I8X16_EXTRACT_LANE_S
            return true
        }
        OP_GET_ELEM_UINT16X8 => {
            v.op = OP_WASM_I16X8_EXTRACT_LANE_U
            return true
        }
        OP_GET_ELEM_UINT32X4 => {
            v.op = OP_WASM_I32X4_EXTRACT_LANE
            return true
        }
        OP_GET_ELEM_UINT64X2 => {
            v.op = OP_WASM_I64X2_EXTRACT_LANE
            return true
        }
        OP_GET_ELEM_UINT8X16 => {
            v.op = OP_WASM_I8X16_EXTRACT_LANE_U
            return true
        }
        OP_GREATER_EQUAL_FLOAT32X4 => {
            v.op = OP_WASM_F32X4_GE
            return true
        }
        OP_GREATER_EQUAL_FLOAT64X2 => {
            v.op = OP_WASM_F64X2_GE
            return true
        }
        OP_GREATER_EQUAL_INT16X8 => {
            v.op = OP_WASM_I16X8_GE_S
            return true
        }
        OP_GREATER_EQUAL_INT32X4 => {
            v.op = OP_WASM_I32X4_GE_S
            return true
        }
        OP_GREATER_EQUAL_INT64X2 => {
            v.op = OP_WASM_I64X2_GE_S
            return true
        }
        OP_GREATER_EQUAL_INT8X16 => {
            v.op = OP_WASM_I8X16_GE_S
            return true
        }
        OP_GREATER_EQUAL_UINT16X8 => {
            v.op = OP_WASM_I16X8_GE_U
            return true
        }
        OP_GREATER_EQUAL_UINT32X4 => {
            v.op = OP_WASM_I32X4_GE_U
            return true
        }
        OP_GREATER_EQUAL_UINT8X16 => {
            v.op = OP_WASM_I8X16_GE_U
            return true
        }
        OP_GREATER_FLOAT32X4 => {
            v.op = OP_WASM_F32X4_GT
            return true
        }
        OP_GREATER_FLOAT64X2 => {
            v.op = OP_WASM_F64X2_GT
            return true
        }
        OP_GREATER_INT16X8 => {
            v.op = OP_WASM_I16X8_GT_S
            return true
        }
        OP_GREATER_INT32X4 => {
            v.op = OP_WASM_I32X4_GT_S
            return true
        }
        OP_GREATER_INT64X2 => {
            v.op = OP_WASM_I64X2_GT_S
            return true
        }
        OP_GREATER_INT8X16 => {
            v.op = OP_WASM_I8X16_GT_S
            return true
        }
        OP_GREATER_UINT16X8 => {
            v.op = OP_WASM_I16X8_GT_U
            return true
        }
        OP_GREATER_UINT32X4 => {
            v.op = OP_WASM_I32X4_GT_U
            return true
        }
        OP_GREATER_UINT8X16 => {
            v.op = OP_WASM_I8X16_GT_U
            return true
        }
        OP_HMUL64 => {
            return rewrite_value_wasm_op_hmul64(v)
        }
        OP_HMUL64U => {
            return rewrite_value_wasm_op_hmul64u(v)
        }
        OP_INTER_CALL => {
            v.op = OP_WASM_LOWERED_INTER_CALL
            return true
        }
        OP_IS_IN_BOUNDS => {
            v.op = OP_WASM_I64_LT_U
            return true
        }
        OP_IS_NON_NIL => {
            return rewrite_value_wasm_op_is_non_nil(v)
        }
        OP_IS_SLICE_IN_BOUNDS => {
            v.op = OP_WASM_I64_LE_U
            return true
        }
        OP_LAST => {
            return rewrite_value_wasm_op_last(v)
        }
        OP_LEQ16 => {
            return rewrite_value_wasm_op_leq16(v)
        }
        OP_LEQ16_U => {
            return rewrite_value_wasm_op_leq16_u(v)
        }
        OP_LEQ32 => {
            return rewrite_value_wasm_op_leq32(v)
        }
        OP_LEQ32_F => {
            v.op = OP_WASM_F32_LE
            return true
        }
        OP_LEQ32_U => {
            return rewrite_value_wasm_op_leq32_u(v)
        }
        OP_LEQ64 => {
            v.op = OP_WASM_I64_LE_S
            return true
        }
        OP_LEQ64_F => {
            v.op = OP_WASM_F64_LE
            return true
        }
        OP_LEQ64_U => {
            v.op = OP_WASM_I64_LE_U
            return true
        }
        OP_LEQ8 => {
            return rewrite_value_wasm_op_leq8(v)
        }
        OP_LEQ8_U => {
            return rewrite_value_wasm_op_leq8_u(v)
        }
        OP_LESS16 => {
            return rewrite_value_wasm_op_less16(v)
        }
        OP_LESS16_U => {
            return rewrite_value_wasm_op_less16_u(v)
        }
        OP_LESS32 => {
            return rewrite_value_wasm_op_less32(v)
        }
        OP_LESS32_F => {
            v.op = OP_WASM_F32_LT
            return true
        }
        OP_LESS32_U => {
            return rewrite_value_wasm_op_less32_u(v)
        }
        OP_LESS64 => {
            v.op = OP_WASM_I64_LT_S
            return true
        }
        OP_LESS64_F => {
            v.op = OP_WASM_F64_LT
            return true
        }
        OP_LESS64_U => {
            v.op = OP_WASM_I64_LT_U
            return true
        }
        OP_LESS8 => {
            return rewrite_value_wasm_op_less8(v)
        }
        OP_LESS8_U => {
            return rewrite_value_wasm_op_less8_u(v)
        }
        OP_LESS_EQUAL_FLOAT32X4 => {
            v.op = OP_WASM_F32X4_LE
            return true
        }
        OP_LESS_EQUAL_FLOAT64X2 => {
            v.op = OP_WASM_F64X2_LE
            return true
        }
        OP_LESS_EQUAL_INT16X8 => {
            v.op = OP_WASM_I16X8_LE_S
            return true
        }
        OP_LESS_EQUAL_INT32X4 => {
            v.op = OP_WASM_I32X4_LE_S
            return true
        }
        OP_LESS_EQUAL_INT64X2 => {
            v.op = OP_WASM_I64X2_LE_S
            return true
        }
        OP_LESS_EQUAL_INT8X16 => {
            v.op = OP_WASM_I8X16_LE_S
            return true
        }
        OP_LESS_EQUAL_UINT16X8 => {
            v.op = OP_WASM_I16X8_LE_U
            return true
        }
        OP_LESS_EQUAL_UINT32X4 => {
            v.op = OP_WASM_I32X4_LE_U
            return true
        }
        OP_LESS_EQUAL_UINT8X16 => {
            v.op = OP_WASM_I8X16_LE_U
            return true
        }
        OP_LESS_FLOAT32X4 => {
            v.op = OP_WASM_F32X4_LT
            return true
        }
        OP_LESS_FLOAT64X2 => {
            v.op = OP_WASM_F64X2_LT
            return true
        }
        OP_LESS_INT16X8 => {
            v.op = OP_WASM_I16X8_LT_S
            return true
        }
        OP_LESS_INT32X4 => {
            v.op = OP_WASM_I32X4_LT_S
            return true
        }
        OP_LESS_INT64X2 => {
            v.op = OP_WASM_I64X2_LT_S
            return true
        }
        OP_LESS_INT8X16 => {
            v.op = OP_WASM_I8X16_LT_S
            return true
        }
        OP_LESS_UINT16X8 => {
            v.op = OP_WASM_I16X8_LT_U
            return true
        }
        OP_LESS_UINT32X4 => {
            v.op = OP_WASM_I32X4_LT_U
            return true
        }
        OP_LESS_UINT8X16 => {
            v.op = OP_WASM_I8X16_LT_U
            return true
        }
        OP_LOAD => {
            return rewrite_value_wasm_op_load(v)
        }
        OP_LOCAL_ADDR => {
            return rewrite_value_wasm_op_local_addr(v)
        }
        OP_LOOKUP_OR_ZERO_INT8X16 => {
            v.op = OP_WASM_I8X16_SWIZZLE
            return true
        }
        OP_LSH16X16 => {
            return rewrite_value_wasm_op_lsh16x16(v)
        }
        OP_LSH16X32 => {
            return rewrite_value_wasm_op_lsh16x32(v)
        }
        OP_LSH16X64 => {
            v.op = OP_LSH64X64
            return true
        }
        OP_LSH16X8 => {
            return rewrite_value_wasm_op_lsh16x8(v)
        }
        OP_LSH32X16 => {
            return rewrite_value_wasm_op_lsh32x16(v)
        }
        OP_LSH32X32 => {
            return rewrite_value_wasm_op_lsh32x32(v)
        }
        OP_LSH32X64 => {
            v.op = OP_LSH64X64
            return true
        }
        OP_LSH32X8 => {
            return rewrite_value_wasm_op_lsh32x8(v)
        }
        OP_LSH64X16 => {
            return rewrite_value_wasm_op_lsh64x16(v)
        }
        OP_LSH64X32 => {
            return rewrite_value_wasm_op_lsh64x32(v)
        }
        OP_LSH64X64 => {
            return rewrite_value_wasm_op_lsh64x64(v)
        }
        OP_LSH64X8 => {
            return rewrite_value_wasm_op_lsh64x8(v)
        }
        OP_LSH8X16 => {
            return rewrite_value_wasm_op_lsh8x16(v)
        }
        OP_LSH8X32 => {
            return rewrite_value_wasm_op_lsh8x32(v)
        }
        OP_LSH8X64 => {
            v.op = OP_LSH64X64
            return true
        }
        OP_LSH8X8 => {
            return rewrite_value_wasm_op_lsh8x8(v)
        }
        OP_MAX_FLOAT32X4 => {
            v.op = OP_WASM_F32X4_MAX
            return true
        }
        OP_MAX_FLOAT64X2 => {
            v.op = OP_WASM_F64X2_MAX
            return true
        }
        OP_MAX_INT16X8 => {
            v.op = OP_WASM_I16X8_MAX_S
            return true
        }
        OP_MAX_INT32X4 => {
            v.op = OP_WASM_I32X4_MAX_S
            return true
        }
        OP_MAX_INT8X16 => {
            v.op = OP_WASM_I8X16_MAX_S
            return true
        }
        OP_MAX_UINT16X8 => {
            v.op = OP_WASM_I16X8_MAX_U
            return true
        }
        OP_MAX_UINT32X4 => {
            v.op = OP_WASM_I32X4_MAX_U
            return true
        }
        OP_MAX_UINT8X16 => {
            v.op = OP_WASM_I8X16_MAX_U
            return true
        }
        OP_MIN_FLOAT32X4 => {
            v.op = OP_WASM_F32X4_MIN
            return true
        }
        OP_MIN_FLOAT64X2 => {
            v.op = OP_WASM_F64X2_MIN
            return true
        }
        OP_MIN_INT16X8 => {
            v.op = OP_WASM_I16X8_MIN_S
            return true
        }
        OP_MIN_INT32X4 => {
            v.op = OP_WASM_I32X4_MIN_S
            return true
        }
        OP_MIN_INT8X16 => {
            v.op = OP_WASM_I8X16_MIN_S
            return true
        }
        OP_MIN_UINT16X8 => {
            v.op = OP_WASM_I16X8_MIN_U
            return true
        }
        OP_MIN_UINT32X4 => {
            v.op = OP_WASM_I32X4_MIN_U
            return true
        }
        OP_MIN_UINT8X16 => {
            v.op = OP_WASM_I8X16_MIN_U
            return true
        }
        OP_MOD16 => {
            return rewrite_value_wasm_op_mod16(v)
        }
        OP_MOD16U => {
            return rewrite_value_wasm_op_mod16u(v)
        }
        OP_MOD32 => {
            return rewrite_value_wasm_op_mod32(v)
        }
        OP_MOD32U => {
            return rewrite_value_wasm_op_mod32u(v)
        }
        OP_MOD64 => {
            return rewrite_value_wasm_op_mod64(v)
        }
        OP_MOD64U => {
            v.op = OP_WASM_I64_REM_U
            return true
        }
        OP_MOD8 => {
            return rewrite_value_wasm_op_mod8(v)
        }
        OP_MOD8U => {
            return rewrite_value_wasm_op_mod8u(v)
        }
        OP_MOVE => {
            return rewrite_value_wasm_op_move(v)
        }
        OP_MUL16 => {
            v.op = OP_WASM_I64_MUL
            return true
        }
        OP_MUL32 => {
            v.op = OP_WASM_I64_MUL
            return true
        }
        OP_MUL32_F => {
            v.op = OP_WASM_F32_MUL
            return true
        }
        OP_MUL64 => {
            v.op = OP_WASM_I64_MUL
            return true
        }
        OP_MUL64_F => {
            v.op = OP_WASM_F64_MUL
            return true
        }
        OP_MUL8 => {
            v.op = OP_WASM_I64_MUL
            return true
        }
        OP_MUL_FLOAT32X4 => {
            v.op = OP_WASM_F32X4_MUL
            return true
        }
        OP_MUL_FLOAT64X2 => {
            v.op = OP_WASM_F64X2_MUL
            return true
        }
        OP_MUL_INT16X8 => {
            v.op = OP_WASM_I16X8_MUL
            return true
        }
        OP_MUL_INT32X4 => {
            v.op = OP_WASM_I32X4_MUL
            return true
        }
        OP_MUL_INT64X2 => {
            v.op = OP_WASM_I64X2_MUL
            return true
        }
        OP_MUL_UINT16X8 => {
            v.op = OP_WASM_I16X8_MUL
            return true
        }
        OP_MUL_UINT32X4 => {
            v.op = OP_WASM_I32X4_MUL
            return true
        }
        OP_MUL_UINT64X2 => {
            v.op = OP_WASM_I64X2_MUL
            return true
        }
        OP_MUL_WIDEN_HI_INT16X8 => {
            v.op = OP_WASM_I32X4_EXTMUL_HIGH_I16X8_S
            return true
        }
        OP_MUL_WIDEN_HI_INT32X4 => {
            v.op = OP_WASM_I64X2_EXTMUL_HIGH_I32X4_S
            return true
        }
        OP_MUL_WIDEN_HI_INT8X16 => {
            v.op = OP_WASM_I16X8_EXTMUL_HIGH_I8X16_S
            return true
        }
        OP_MUL_WIDEN_HI_UINT16X8 => {
            v.op = OP_WASM_I32X4_EXTMUL_HIGH_I16X8_U
            return true
        }
        OP_MUL_WIDEN_HI_UINT32X4 => {
            v.op = OP_WASM_I64X2_EXTMUL_HIGH_I32X4_U
            return true
        }
        OP_MUL_WIDEN_HI_UINT8X16 => {
            v.op = OP_WASM_I16X8_EXTMUL_HIGH_I8X16_U
            return true
        }
        OP_MUL_WIDEN_LO_INT16X8 => {
            v.op = OP_WASM_I32X4_EXTMUL_LOW_I16X8_S
            return true
        }
        OP_MUL_WIDEN_LO_INT32X4 => {
            v.op = OP_WASM_I64X2_EXTMUL_LOW_I32X4_S
            return true
        }
        OP_MUL_WIDEN_LO_INT8X16 => {
            v.op = OP_WASM_I16X8_EXTMUL_LOW_I8X16_S
            return true
        }
        OP_MUL_WIDEN_LO_UINT16X8 => {
            v.op = OP_WASM_I32X4_EXTMUL_LOW_I16X8_U
            return true
        }
        OP_MUL_WIDEN_LO_UINT32X4 => {
            v.op = OP_WASM_I64X2_EXTMUL_LOW_I32X4_U
            return true
        }
        OP_MUL_WIDEN_LO_UINT8X16 => {
            v.op = OP_WASM_I16X8_EXTMUL_LOW_I8X16_U
            return true
        }
        OP_NEG16 => {
            return rewrite_value_wasm_op_neg16(v)
        }
        OP_NEG32 => {
            return rewrite_value_wasm_op_neg32(v)
        }
        OP_NEG32_F => {
            v.op = OP_WASM_F32_NEG
            return true
        }
        OP_NEG64 => {
            return rewrite_value_wasm_op_neg64(v)
        }
        OP_NEG64_F => {
            v.op = OP_WASM_F64_NEG
            return true
        }
        OP_NEG8 => {
            return rewrite_value_wasm_op_neg8(v)
        }
        OP_NEG_FLOAT32X4 => {
            v.op = OP_WASM_F32X4_NEG
            return true
        }
        OP_NEG_FLOAT64X2 => {
            v.op = OP_WASM_F64X2_NEG
            return true
        }
        OP_NEG_INT16X8 => {
            v.op = OP_WASM_I16X8_NEG
            return true
        }
        OP_NEG_INT32X4 => {
            v.op = OP_WASM_I32X4_NEG
            return true
        }
        OP_NEG_INT64X2 => {
            v.op = OP_WASM_I64X2_NEG
            return true
        }
        OP_NEG_INT8X16 => {
            v.op = OP_WASM_I8X16_NEG
            return true
        }
        OP_NEQ16 => {
            return rewrite_value_wasm_op_neq16(v)
        }
        OP_NEQ32 => {
            return rewrite_value_wasm_op_neq32(v)
        }
        OP_NEQ32_F => {
            v.op = OP_WASM_F32_NE
            return true
        }
        OP_NEQ64 => {
            v.op = OP_WASM_I64_NE
            return true
        }
        OP_NEQ64_F => {
            v.op = OP_WASM_F64_NE
            return true
        }
        OP_NEQ8 => {
            return rewrite_value_wasm_op_neq8(v)
        }
        OP_NEQ_B => {
            v.op = OP_WASM_I64_NE
            return true
        }
        OP_NEQ_PTR => {
            v.op = OP_WASM_I64_NE
            return true
        }
        OP_NIL_CHECK => {
            v.op = OP_WASM_LOWERED_NIL_CHECK
            return true
        }
        OP_NOT => {
            v.op = OP_WASM_I64_EQZ
            return true
        }
        OP_NOT_EQUAL_FLOAT32X4 => {
            v.op = OP_WASM_F32X4_NE
            return true
        }
        OP_NOT_EQUAL_FLOAT64X2 => {
            v.op = OP_WASM_F64X2_NE
            return true
        }
        OP_NOT_EQUAL_INT16X8 => {
            v.op = OP_WASM_I16X8_NE
            return true
        }
        OP_NOT_EQUAL_INT32X4 => {
            v.op = OP_WASM_I32X4_NE
            return true
        }
        OP_NOT_EQUAL_INT64X2 => {
            v.op = OP_WASM_I64X2_NE
            return true
        }
        OP_NOT_EQUAL_INT8X16 => {
            v.op = OP_WASM_I8X16_NE
            return true
        }
        OP_NOT_EQUAL_UINT16X8 => {
            v.op = OP_WASM_I16X8_NE
            return true
        }
        OP_NOT_EQUAL_UINT32X4 => {
            v.op = OP_WASM_I32X4_NE
            return true
        }
        OP_NOT_EQUAL_UINT64X2 => {
            v.op = OP_WASM_I64X2_NE
            return true
        }
        OP_NOT_EQUAL_UINT8X16 => {
            v.op = OP_WASM_I8X16_NE
            return true
        }
        OP_NOT_INT16X8 => {
            v.op = OP_WASM_V128_NOT
            return true
        }
        OP_NOT_INT32X4 => {
            v.op = OP_WASM_V128_NOT
            return true
        }
        OP_NOT_INT64X2 => {
            v.op = OP_WASM_V128_NOT
            return true
        }
        OP_NOT_INT8X16 => {
            v.op = OP_WASM_V128_NOT
            return true
        }
        OP_NOT_UINT16X8 => {
            v.op = OP_WASM_V128_NOT
            return true
        }
        OP_NOT_UINT32X4 => {
            v.op = OP_WASM_V128_NOT
            return true
        }
        OP_NOT_UINT64X2 => {
            v.op = OP_WASM_V128_NOT
            return true
        }
        OP_NOT_UINT8X16 => {
            v.op = OP_WASM_V128_NOT
            return true
        }
        OP_OFF_PTR => {
            v.op = OP_WASM_I64_ADD_CONST
            return true
        }
        OP_ONES_COUNT_INT8X16 => {
            v.op = OP_WASM_I8X16_POPCNT
            return true
        }
        OP_OR16 => {
            v.op = OP_WASM_I64_OR
            return true
        }
        OP_OR32 => {
            v.op = OP_WASM_I64_OR
            return true
        }
        OP_OR64 => {
            v.op = OP_WASM_I64_OR
            return true
        }
        OP_OR8 => {
            v.op = OP_WASM_I64_OR
            return true
        }
        OP_OR_B => {
            v.op = OP_WASM_I64_OR
            return true
        }
        OP_OR_INT16X8 => {
            v.op = OP_WASM_V128_OR
            return true
        }
        OP_OR_INT32X4 => {
            v.op = OP_WASM_V128_OR
            return true
        }
        OP_OR_INT64X2 => {
            v.op = OP_WASM_V128_OR
            return true
        }
        OP_OR_INT8X16 => {
            v.op = OP_WASM_V128_OR
            return true
        }
        OP_OR_UINT16X8 => {
            v.op = OP_WASM_V128_OR
            return true
        }
        OP_OR_UINT32X4 => {
            v.op = OP_WASM_V128_OR
            return true
        }
        OP_OR_UINT64X2 => {
            v.op = OP_WASM_V128_OR
            return true
        }
        OP_OR_UINT8X16 => {
            v.op = OP_WASM_V128_OR
            return true
        }
        OP_POP_COUNT16 => {
            return rewrite_value_wasm_op_pop_count16(v)
        }
        OP_POP_COUNT32 => {
            return rewrite_value_wasm_op_pop_count32(v)
        }
        OP_POP_COUNT64 => {
            v.op = OP_WASM_I64_POPCNT
            return true
        }
        OP_POP_COUNT8 => {
            return rewrite_value_wasm_op_pop_count8(v)
        }
        OP_ROTATE_ALL_LEFT_VAR_INT16X8 => {
            return rewrite_value_wasm_op_rotate_all_left_var_int16x8(v)
        }
        OP_ROTATE_ALL_LEFT_VAR_INT32X4 => {
            return rewrite_value_wasm_op_rotate_all_left_var_int32x4(v)
        }
        OP_ROTATE_ALL_LEFT_VAR_INT64X2 => {
            return rewrite_value_wasm_op_rotate_all_left_var_int64x2(v)
        }
        OP_ROTATE_ALL_LEFT_VAR_INT8X16 => {
            return rewrite_value_wasm_op_rotate_all_left_var_int8x16(v)
        }
        OP_ROTATE_ALL_LEFT_VAR_UINT16X8 => {
            return rewrite_value_wasm_op_rotate_all_left_var_uint16x8(v)
        }
        OP_ROTATE_ALL_LEFT_VAR_UINT32X4 => {
            return rewrite_value_wasm_op_rotate_all_left_var_uint32x4(v)
        }
        OP_ROTATE_ALL_LEFT_VAR_UINT64X2 => {
            return rewrite_value_wasm_op_rotate_all_left_var_uint64x2(v)
        }
        OP_ROTATE_ALL_LEFT_VAR_UINT8X16 => {
            return rewrite_value_wasm_op_rotate_all_left_var_uint8x16(v)
        }
        OP_ROTATE_ALL_RIGHT_VAR_INT16X8 => {
            return rewrite_value_wasm_op_rotate_all_right_var_int16x8(v)
        }
        OP_ROTATE_ALL_RIGHT_VAR_INT32X4 => {
            return rewrite_value_wasm_op_rotate_all_right_var_int32x4(v)
        }
        OP_ROTATE_ALL_RIGHT_VAR_INT64X2 => {
            return rewrite_value_wasm_op_rotate_all_right_var_int64x2(v)
        }
        OP_ROTATE_ALL_RIGHT_VAR_INT8X16 => {
            return rewrite_value_wasm_op_rotate_all_right_var_int8x16(v)
        }
        OP_ROTATE_ALL_RIGHT_VAR_UINT16X8 => {
            return rewrite_value_wasm_op_rotate_all_right_var_uint16x8(v)
        }
        OP_ROTATE_ALL_RIGHT_VAR_UINT32X4 => {
            return rewrite_value_wasm_op_rotate_all_right_var_uint32x4(v)
        }
        OP_ROTATE_ALL_RIGHT_VAR_UINT64X2 => {
            return rewrite_value_wasm_op_rotate_all_right_var_uint64x2(v)
        }
        OP_ROTATE_ALL_RIGHT_VAR_UINT8X16 => {
            return rewrite_value_wasm_op_rotate_all_right_var_uint8x16(v)
        }
        OP_ROTATE_LEFT16 => {
            return rewrite_value_wasm_op_rotate_left16(v)
        }
        OP_ROTATE_LEFT32 => {
            v.op = OP_WASM_I32_ROTL
            return true
        }
        OP_ROTATE_LEFT64 => {
            v.op = OP_WASM_I64_ROTL
            return true
        }
        OP_ROTATE_LEFT8 => {
            return rewrite_value_wasm_op_rotate_left8(v)
        }
        OP_ROUND32_F => {
            v.op = OP_COPY
            return true
        }
        OP_ROUND64_F => {
            v.op = OP_COPY
            return true
        }
        OP_ROUND_FLOAT32X4 => {
            v.op = OP_WASM_F32X4_NEAREST
            return true
        }
        OP_ROUND_FLOAT64X2 => {
            v.op = OP_WASM_F64X2_NEAREST
            return true
        }
        OP_ROUND_TO_EVEN => {
            v.op = OP_WASM_F64_NEAREST
            return true
        }
        OP_RSH16_UX16 => {
            return rewrite_value_wasm_op_rsh16_ux16(v)
        }
        OP_RSH16_UX32 => {
            return rewrite_value_wasm_op_rsh16_ux32(v)
        }
        OP_RSH16_UX64 => {
            return rewrite_value_wasm_op_rsh16_ux64(v)
        }
        OP_RSH16_UX8 => {
            return rewrite_value_wasm_op_rsh16_ux8(v)
        }
        OP_RSH16X16 => {
            return rewrite_value_wasm_op_rsh16x16(v)
        }
        OP_RSH16X32 => {
            return rewrite_value_wasm_op_rsh16x32(v)
        }
        OP_RSH16X64 => {
            return rewrite_value_wasm_op_rsh16x64(v)
        }
        OP_RSH16X8 => {
            return rewrite_value_wasm_op_rsh16x8(v)
        }
        OP_RSH32_UX16 => {
            return rewrite_value_wasm_op_rsh32_ux16(v)
        }
        OP_RSH32_UX32 => {
            return rewrite_value_wasm_op_rsh32_ux32(v)
        }
        OP_RSH32_UX64 => {
            return rewrite_value_wasm_op_rsh32_ux64(v)
        }
        OP_RSH32_UX8 => {
            return rewrite_value_wasm_op_rsh32_ux8(v)
        }
        OP_RSH32X16 => {
            return rewrite_value_wasm_op_rsh32x16(v)
        }
        OP_RSH32X32 => {
            return rewrite_value_wasm_op_rsh32x32(v)
        }
        OP_RSH32X64 => {
            return rewrite_value_wasm_op_rsh32x64(v)
        }
        OP_RSH32X8 => {
            return rewrite_value_wasm_op_rsh32x8(v)
        }
        OP_RSH64_UX16 => {
            return rewrite_value_wasm_op_rsh64_ux16(v)
        }
        OP_RSH64_UX32 => {
            return rewrite_value_wasm_op_rsh64_ux32(v)
        }
        OP_RSH64_UX64 => {
            return rewrite_value_wasm_op_rsh64_ux64(v)
        }
        OP_RSH64_UX8 => {
            return rewrite_value_wasm_op_rsh64_ux8(v)
        }
        OP_RSH64X16 => {
            return rewrite_value_wasm_op_rsh64x16(v)
        }
        OP_RSH64X32 => {
            return rewrite_value_wasm_op_rsh64x32(v)
        }
        OP_RSH64X64 => {
            return rewrite_value_wasm_op_rsh64x64(v)
        }
        OP_RSH64X8 => {
            return rewrite_value_wasm_op_rsh64x8(v)
        }
        OP_RSH8_UX16 => {
            return rewrite_value_wasm_op_rsh8_ux16(v)
        }
        OP_RSH8_UX32 => {
            return rewrite_value_wasm_op_rsh8_ux32(v)
        }
        OP_RSH8_UX64 => {
            return rewrite_value_wasm_op_rsh8_ux64(v)
        }
        OP_RSH8_UX8 => {
            return rewrite_value_wasm_op_rsh8_ux8(v)
        }
        OP_RSH8X16 => {
            return rewrite_value_wasm_op_rsh8x16(v)
        }
        OP_RSH8X32 => {
            return rewrite_value_wasm_op_rsh8x32(v)
        }
        OP_RSH8X64 => {
            return rewrite_value_wasm_op_rsh8x64(v)
        }
        OP_RSH8X8 => {
            return rewrite_value_wasm_op_rsh8x8(v)
        }
        OP_SELECT0 => {
            return rewrite_value_wasm_op_select0(v)
        }
        OP_SELECT1 => {
            return rewrite_value_wasm_op_select1(v)
        }
        OP_SET_ELEM_FLOAT32X4 => {
            v.op = OP_WASM_F32X4_REPLACE_LANE
            return true
        }
        OP_SET_ELEM_FLOAT64X2 => {
            v.op = OP_WASM_F64X2_REPLACE_LANE
            return true
        }
        OP_SET_ELEM_INT16X8 => {
            v.op = OP_WASM_I16X8_REPLACE_LANE
            return true
        }
        OP_SET_ELEM_INT32X4 => {
            v.op = OP_WASM_I32X4_REPLACE_LANE
            return true
        }
        OP_SET_ELEM_INT64X2 => {
            v.op = OP_WASM_I64X2_REPLACE_LANE
            return true
        }
        OP_SET_ELEM_INT8X16 => {
            v.op = OP_WASM_I8X16_REPLACE_LANE
            return true
        }
        OP_SET_ELEM_UINT16X8 => {
            v.op = OP_WASM_I16X8_REPLACE_LANE
            return true
        }
        OP_SET_ELEM_UINT32X4 => {
            v.op = OP_WASM_I32X4_REPLACE_LANE
            return true
        }
        OP_SET_ELEM_UINT64X2 => {
            v.op = OP_WASM_I64X2_REPLACE_LANE
            return true
        }
        OP_SET_ELEM_UINT8X16 => {
            v.op = OP_WASM_I8X16_REPLACE_LANE
            return true
        }
        OP_SHIFT_ALL_LEFT_INT16X8 => {
            return rewrite_value_wasm_op_shift_all_left_int16x8(v)
        }
        OP_SHIFT_ALL_LEFT_INT32X4 => {
            return rewrite_value_wasm_op_shift_all_left_int32x4(v)
        }
        OP_SHIFT_ALL_LEFT_INT64X2 => {
            return rewrite_value_wasm_op_shift_all_left_int64x2(v)
        }
        OP_SHIFT_ALL_LEFT_INT8X16 => {
            return rewrite_value_wasm_op_shift_all_left_int8x16(v)
        }
        OP_SHIFT_ALL_LEFT_UINT16X8 => {
            return rewrite_value_wasm_op_shift_all_left_uint16x8(v)
        }
        OP_SHIFT_ALL_LEFT_UINT32X4 => {
            return rewrite_value_wasm_op_shift_all_left_uint32x4(v)
        }
        OP_SHIFT_ALL_LEFT_UINT64X2 => {
            return rewrite_value_wasm_op_shift_all_left_uint64x2(v)
        }
        OP_SHIFT_ALL_LEFT_UINT8X16 => {
            return rewrite_value_wasm_op_shift_all_left_uint8x16(v)
        }
        OP_SHIFT_ALL_RIGHT_INT16X8 => {
            return rewrite_value_wasm_op_shift_all_right_int16x8(v)
        }
        OP_SHIFT_ALL_RIGHT_INT32X4 => {
            return rewrite_value_wasm_op_shift_all_right_int32x4(v)
        }
        OP_SHIFT_ALL_RIGHT_INT64X2 => {
            return rewrite_value_wasm_op_shift_all_right_int64x2(v)
        }
        OP_SHIFT_ALL_RIGHT_INT8X16 => {
            return rewrite_value_wasm_op_shift_all_right_int8x16(v)
        }
        OP_SHIFT_ALL_RIGHT_UINT16X8 => {
            return rewrite_value_wasm_op_shift_all_right_uint16x8(v)
        }
        OP_SHIFT_ALL_RIGHT_UINT32X4 => {
            return rewrite_value_wasm_op_shift_all_right_uint32x4(v)
        }
        OP_SHIFT_ALL_RIGHT_UINT64X2 => {
            return rewrite_value_wasm_op_shift_all_right_uint64x2(v)
        }
        OP_SHIFT_ALL_RIGHT_UINT8X16 => {
            return rewrite_value_wasm_op_shift_all_right_uint8x16(v)
        }
        OP_SIGN_EXT16TO32 => {
            return rewrite_value_wasm_op_sign_ext16to32(v)
        }
        OP_SIGN_EXT16TO64 => {
            return rewrite_value_wasm_op_sign_ext16to64(v)
        }
        OP_SIGN_EXT32TO64 => {
            return rewrite_value_wasm_op_sign_ext32to64(v)
        }
        OP_SIGN_EXT8TO16 => {
            return rewrite_value_wasm_op_sign_ext8to16(v)
        }
        OP_SIGN_EXT8TO32 => {
            return rewrite_value_wasm_op_sign_ext8to32(v)
        }
        OP_SIGN_EXT8TO64 => {
            return rewrite_value_wasm_op_sign_ext8to64(v)
        }
        OP_SLICEMASK => {
            return rewrite_value_wasm_op_slicemask(v)
        }
        OP_SQRT => {
            v.op = OP_WASM_F64_SQRT
            return true
        }
        OP_SQRT32 => {
            v.op = OP_WASM_F32_SQRT
            return true
        }
        OP_SQRT_FLOAT32X4 => {
            v.op = OP_WASM_F32X4_SQRT
            return true
        }
        OP_SQRT_FLOAT64X2 => {
            v.op = OP_WASM_F64X2_SQRT
            return true
        }
        OP_STATIC_CALL => {
            v.op = OP_WASM_LOWERED_STATIC_CALL
            return true
        }
        OP_STORE => {
            return rewrite_value_wasm_op_store(v)
        }
        OP_SUB16 => {
            v.op = OP_WASM_I64_SUB
            return true
        }
        OP_SUB32 => {
            v.op = OP_WASM_I64_SUB
            return true
        }
        OP_SUB32_F => {
            v.op = OP_WASM_F32_SUB
            return true
        }
        OP_SUB64 => {
            v.op = OP_WASM_I64_SUB
            return true
        }
        OP_SUB64_F => {
            v.op = OP_WASM_F64_SUB
            return true
        }
        OP_SUB8 => {
            v.op = OP_WASM_I64_SUB
            return true
        }
        OP_SUB_FLOAT32X4 => {
            v.op = OP_WASM_F32X4_SUB
            return true
        }
        OP_SUB_FLOAT64X2 => {
            v.op = OP_WASM_F64X2_SUB
            return true
        }
        OP_SUB_INT16X8 => {
            v.op = OP_WASM_I16X8_SUB
            return true
        }
        OP_SUB_INT32X4 => {
            v.op = OP_WASM_I32X4_SUB
            return true
        }
        OP_SUB_INT64X2 => {
            v.op = OP_WASM_I64X2_SUB
            return true
        }
        OP_SUB_INT8X16 => {
            v.op = OP_WASM_I8X16_SUB
            return true
        }
        OP_SUB_PTR => {
            v.op = OP_WASM_I64_SUB
            return true
        }
        OP_SUB_SATURATED_INT16X8 => {
            v.op = OP_WASM_I16X8_SUB_SAT_S
            return true
        }
        OP_SUB_SATURATED_INT8X16 => {
            v.op = OP_WASM_I8X16_SUB_SAT_S
            return true
        }
        OP_SUB_SATURATED_UINT16X8 => {
            v.op = OP_WASM_I16X8_SUB_SAT_U
            return true
        }
        OP_SUB_SATURATED_UINT8X16 => {
            v.op = OP_WASM_I8X16_SUB_SAT_U
            return true
        }
        OP_TAIL_CALL => {
            v.op = OP_WASM_LOWERED_TAIL_CALL
            return true
        }
        OP_TAIL_CALL_INTER => {
            v.op = OP_WASM_LOWERED_TAIL_CALL_INTER
            return true
        }
        OP_TRUNC => {
            v.op = OP_WASM_F64_TRUNC
            return true
        }
        OP_TRUNC16TO8 => {
            v.op = OP_COPY
            return true
        }
        OP_TRUNC32TO16 => {
            v.op = OP_COPY
            return true
        }
        OP_TRUNC32TO8 => {
            v.op = OP_COPY
            return true
        }
        OP_TRUNC64TO16 => {
            v.op = OP_COPY
            return true
        }
        OP_TRUNC64TO32 => {
            v.op = OP_COPY
            return true
        }
        OP_TRUNC64TO8 => {
            v.op = OP_COPY
            return true
        }
        OP_TRUNC_FLOAT32X4 => {
            v.op = OP_WASM_F32X4_TRUNC
            return true
        }
        OP_TRUNC_FLOAT64X2 => {
            v.op = OP_WASM_F64X2_TRUNC
            return true
        }
        OP_WB => {
            v.op = OP_WASM_LOWERED_WB
            return true
        }
        OP_WASM_F32_DEMOTE_F64 => {
            return rewrite_value_wasm_op_wasm_f32_demote_f64(v)
        }
        OP_WASM_F64_ADD => {
            return rewrite_value_wasm_op_wasm_f64_add(v)
        }
        OP_WASM_F64_MUL => {
            return rewrite_value_wasm_op_wasm_f64_mul(v)
        }
        OP_WASM_I64_ADD => {
            return rewrite_value_wasm_op_wasm_i64_add(v)
        }
        OP_WASM_I64_ADD_CONST => {
            return rewrite_value_wasm_op_wasm_i64_add_const(v)
        }
        OP_WASM_I64_AND => {
            return rewrite_value_wasm_op_wasm_i64_and(v)
        }
        OP_WASM_I64_EQ => {
            return rewrite_value_wasm_op_wasm_i64_eq(v)
        }
        OP_WASM_I64_EQZ => {
            return rewrite_value_wasm_op_wasm_i64_eqz(v)
        }
        OP_WASM_I64_EXTEND16_S => {
            return rewrite_value_wasm_op_wasm_i64_extend16_s(v)
        }
        OP_WASM_I64_EXTEND32_S => {
            return rewrite_value_wasm_op_wasm_i64_extend32_s(v)
        }
        OP_WASM_I64_EXTEND8_S => {
            return rewrite_value_wasm_op_wasm_i64_extend8_s(v)
        }
        OP_WASM_I64_LE_U => {
            return rewrite_value_wasm_op_wasm_i64_le_u(v)
        }
        OP_WASM_I64_LOAD => {
            return rewrite_value_wasm_op_wasm_i64_load(v)
        }
        OP_WASM_I64_LOAD16_S => {
            return rewrite_value_wasm_op_wasm_i64_load16_s(v)
        }
        OP_WASM_I64_LOAD16_U => {
            return rewrite_value_wasm_op_wasm_i64_load16_u(v)
        }
        OP_WASM_I64_LOAD32_S => {
            return rewrite_value_wasm_op_wasm_i64_load32_s(v)
        }
        OP_WASM_I64_LOAD32_U => {
            return rewrite_value_wasm_op_wasm_i64_load32_u(v)
        }
        OP_WASM_I64_LOAD8_S => {
            return rewrite_value_wasm_op_wasm_i64_load8_s(v)
        }
        OP_WASM_I64_LOAD8_U => {
            return rewrite_value_wasm_op_wasm_i64_load8_u(v)
        }
        OP_WASM_I64_LT_U => {
            return rewrite_value_wasm_op_wasm_i64_lt_u(v)
        }
        OP_WASM_I64_MUL => {
            return rewrite_value_wasm_op_wasm_i64_mul(v)
        }
        OP_WASM_I64_NE => {
            return rewrite_value_wasm_op_wasm_i64_ne(v)
        }
        OP_WASM_I64_OR => {
            return rewrite_value_wasm_op_wasm_i64_or(v)
        }
        OP_WASM_I64_SHL => {
            return rewrite_value_wasm_op_wasm_i64_shl(v)
        }
        OP_WASM_I64_SHR_S => {
            return rewrite_value_wasm_op_wasm_i64_shr_s(v)
        }
        OP_WASM_I64_SHR_U => {
            return rewrite_value_wasm_op_wasm_i64_shr_u(v)
        }
        OP_WASM_I64_STORE => {
            return rewrite_value_wasm_op_wasm_i64_store(v)
        }
        OP_WASM_I64_STORE16 => {
            return rewrite_value_wasm_op_wasm_i64_store16(v)
        }
        OP_WASM_I64_STORE32 => {
            return rewrite_value_wasm_op_wasm_i64_store32(v)
        }
        OP_WASM_I64_STORE8 => {
            return rewrite_value_wasm_op_wasm_i64_store8(v)
        }
        OP_WASM_I64_SUB => {
            return rewrite_value_wasm_op_wasm_i64_sub(v)
        }
        OP_WASM_I64_XOR => {
            return rewrite_value_wasm_op_wasm_i64_xor(v)
        }
        OP_XOR16 => {
            v.op = OP_WASM_I64_XOR
            return true
        }
        OP_XOR32 => {
            v.op = OP_WASM_I64_XOR
            return true
        }
        OP_XOR64 => {
            v.op = OP_WASM_I64_XOR
            return true
        }
        OP_XOR8 => {
            v.op = OP_WASM_I64_XOR
            return true
        }
        OP_XOR_INT16X8 => {
            v.op = OP_WASM_V128_XOR
            return true
        }
        OP_XOR_INT32X4 => {
            v.op = OP_WASM_V128_XOR
            return true
        }
        OP_XOR_INT64X2 => {
            v.op = OP_WASM_V128_XOR
            return true
        }
        OP_XOR_INT8X16 => {
            v.op = OP_WASM_V128_XOR
            return true
        }
        OP_XOR_UINT16X8 => {
            v.op = OP_WASM_V128_XOR
            return true
        }
        OP_XOR_UINT32X4 => {
            v.op = OP_WASM_V128_XOR
            return true
        }
        OP_XOR_UINT64X2 => {
            v.op = OP_WASM_V128_XOR
            return true
        }
        OP_XOR_UINT8X16 => {
            v.op = OP_WASM_V128_XOR
            return true
        }
        OP_ZERO => {
            return rewrite_value_wasm_op_zero(v)
        }
        OP_ZERO_EXT16TO32 => {
            return rewrite_value_wasm_op_zero_ext16to32(v)
        }
        OP_ZERO_EXT16TO64 => {
            return rewrite_value_wasm_op_zero_ext16to64(v)
        }
        OP_ZERO_EXT32TO64 => {
            return rewrite_value_wasm_op_zero_ext32to64(v)
        }
        OP_ZERO_EXT8TO16 => {
            return rewrite_value_wasm_op_zero_ext8to16(v)
        }
        OP_ZERO_EXT8TO32 => {
            return rewrite_value_wasm_op_zero_ext8to32(v)
        }
        OP_ZERO_EXT8TO64 => {
            return rewrite_value_wasm_op_zero_ext8to64(v)
        }
        OP_ZERO_SIMD => {
            return rewrite_value_wasm_op_zero_simd(v)
        }
    }
    return false
}

//go:linkname rewrite_value_wasm_op_addr cmd/compile/internal/ssa.rewriteValueWasm_OpAddr
function rewrite_value_wasm_op_addr(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let sym = aux_to_sym(v.aux)
        let base = v_0
        v.reset(OP_WASM_LOWERED_ADDR)
        v.aux_int = int32_to_aux_int(0)
        v.aux = sym_to_aux(sym)
        v.add_arg(base)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_avg64u cmd/compile/internal/ssa.rewriteValueWasm_OpAvg64u
function rewrite_value_wasm_op_avg64u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_I64_ADD)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_SHR_U, typ.int64)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I64_SUB, typ.int64)
        v1.add_arg2(x, y)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v2.aux_int = int64_to_aux_int(1)
        v0.add_arg2(v1, v2)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_bit_len16 cmd/compile/internal/ssa.rewriteValueWasm_OpBitLen16
function rewrite_value_wasm_op_bit_len16(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_BIT_LEN64)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_bit_len32 cmd/compile/internal/ssa.rewriteValueWasm_OpBitLen32
function rewrite_value_wasm_op_bit_len32(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_BIT_LEN64)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_bit_len64 cmd/compile/internal/ssa.rewriteValueWasm_OpBitLen64
function rewrite_value_wasm_op_bit_len64(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_WASM_I64_SUB)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(64)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I64_CLZ, typ.int64)
        v1.add_arg(x)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_bit_len8 cmd/compile/internal/ssa.rewriteValueWasm_OpBitLen8
function rewrite_value_wasm_op_bit_len8(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_BIT_LEN64)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_com16 cmd/compile/internal/ssa.rewriteValueWasm_OpCom16
function rewrite_value_wasm_op_com16(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_WASM_I64_XOR)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(-1)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_com32 cmd/compile/internal/ssa.rewriteValueWasm_OpCom32
function rewrite_value_wasm_op_com32(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_WASM_I64_XOR)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(-1)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_com64 cmd/compile/internal/ssa.rewriteValueWasm_OpCom64
function rewrite_value_wasm_op_com64(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_WASM_I64_XOR)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(-1)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_com8 cmd/compile/internal/ssa.rewriteValueWasm_OpCom8
function rewrite_value_wasm_op_com8(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_WASM_I64_XOR)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(-1)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_const16 cmd/compile/internal/ssa.rewriteValueWasm_OpConst16
function rewrite_value_wasm_op_const16(mutable v: &Value) -> boolean {
    loop {
        let c = aux_int_to_int16(v.aux_int)
        v.reset(OP_WASM_I64_CONST)
        v.aux_int = int64_to_aux_int(c as int64)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_const32 cmd/compile/internal/ssa.rewriteValueWasm_OpConst32
function rewrite_value_wasm_op_const32(mutable v: &Value) -> boolean {
    loop {
        let c = aux_int_to_int32(v.aux_int)
        v.reset(OP_WASM_I64_CONST)
        v.aux_int = int64_to_aux_int(c as int64)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_const8 cmd/compile/internal/ssa.rewriteValueWasm_OpConst8
function rewrite_value_wasm_op_const8(mutable v: &Value) -> boolean {
    loop {
        let c = aux_int_to_int8(v.aux_int)
        v.reset(OP_WASM_I64_CONST)
        v.aux_int = int64_to_aux_int(c as int64)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_const_bool cmd/compile/internal/ssa.rewriteValueWasm_OpConstBool
function rewrite_value_wasm_op_const_bool(mutable v: &Value) -> boolean {
    loop {
        let c = aux_int_to_bool(v.aux_int)
        v.reset(OP_WASM_I64_CONST)
        v.aux_int = int64_to_aux_int(b2i(c))
        return true
    }
}

//go:linkname rewrite_value_wasm_op_const_nil cmd/compile/internal/ssa.rewriteValueWasm_OpConstNil
function rewrite_value_wasm_op_const_nil(mutable v: &Value) -> boolean {
    loop {
        v.reset(OP_WASM_I64_CONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_ctz16 cmd/compile/internal/ssa.rewriteValueWasm_OpCtz16
function rewrite_value_wasm_op_ctz16(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_WASM_I64_CTZ)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_OR, typ.int64)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v1.aux_int = int64_to_aux_int(0x10000)
        v0.add_arg2(x, v1)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_ctz32 cmd/compile/internal/ssa.rewriteValueWasm_OpCtz32
function rewrite_value_wasm_op_ctz32(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_WASM_I64_CTZ)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_OR, typ.int64)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v1.aux_int = int64_to_aux_int(0x100000000)
        v0.add_arg2(x, v1)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_ctz8 cmd/compile/internal/ssa.rewriteValueWasm_OpCtz8
function rewrite_value_wasm_op_ctz8(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_WASM_I64_CTZ)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_OR, typ.int64)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v1.aux_int = int64_to_aux_int(0x100)
        v0.add_arg2(x, v1)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_cvt32_uto32_f cmd/compile/internal/ssa.rewriteValueWasm_OpCvt32Uto32F
function rewrite_value_wasm_op_cvt32_uto32_f(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_WASM_F32_CONVERT_I64_U)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_cvt32_uto64_f cmd/compile/internal/ssa.rewriteValueWasm_OpCvt32Uto64F
function rewrite_value_wasm_op_cvt32_uto64_f(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_WASM_F64_CONVERT_I64_U)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_cvt32to32_f cmd/compile/internal/ssa.rewriteValueWasm_OpCvt32to32F
function rewrite_value_wasm_op_cvt32to32_f(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_WASM_F32_CONVERT_I64_S)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_cvt32to64_f cmd/compile/internal/ssa.rewriteValueWasm_OpCvt32to64F
function rewrite_value_wasm_op_cvt32to64_f(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_WASM_F64_CONVERT_I64_S)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_div16 cmd/compile/internal/ssa.rewriteValueWasm_OpDiv16
function rewrite_value_wasm_op_div16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if aux_int_to_bool(v.aux_int) != false {
            break
        }
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_I64_DIV_S)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_div16u cmd/compile/internal/ssa.rewriteValueWasm_OpDiv16u
function rewrite_value_wasm_op_div16u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_I64_DIV_U)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_div32 cmd/compile/internal/ssa.rewriteValueWasm_OpDiv32
function rewrite_value_wasm_op_div32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if aux_int_to_bool(v.aux_int) != false {
            break
        }
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_I64_DIV_S)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_div32u cmd/compile/internal/ssa.rewriteValueWasm_OpDiv32u
function rewrite_value_wasm_op_div32u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_I64_DIV_U)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_div64 cmd/compile/internal/ssa.rewriteValueWasm_OpDiv64
function rewrite_value_wasm_op_div64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if aux_int_to_bool(v.aux_int) != false {
            break
        }
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_I64_DIV_S)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_div8 cmd/compile/internal/ssa.rewriteValueWasm_OpDiv8
function rewrite_value_wasm_op_div8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_I64_DIV_S)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_div8u cmd/compile/internal/ssa.rewriteValueWasm_OpDiv8u
function rewrite_value_wasm_op_div8u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_I64_DIV_U)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_eq16 cmd/compile/internal/ssa.rewriteValueWasm_OpEq16
function rewrite_value_wasm_op_eq16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_I64_EQ)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_eq32 cmd/compile/internal/ssa.rewriteValueWasm_OpEq32
function rewrite_value_wasm_op_eq32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_I64_EQ)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_eq8 cmd/compile/internal/ssa.rewriteValueWasm_OpEq8
function rewrite_value_wasm_op_eq8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_I64_EQ)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_hmul64 cmd/compile/internal/ssa.rewriteValueWasm_OpHmul64
function rewrite_value_wasm_op_hmul64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_LAST)
        v.type = t
        let mutable x0 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        x0.add_arg(x)
        let mutable x1 = b.new_value0(v.pos, OP_WASM_I64_SHR_S, typ.int64)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v2.aux_int = int64_to_aux_int(32)
        x1.add_arg2(x, v2)
        let mutable y0 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        y0.add_arg(y)
        let mutable y1 = b.new_value0(v.pos, OP_WASM_I64_SHR_S, typ.int64)
        y1.add_arg2(y, v2)
        let mutable x0y0 = b.new_value0(v.pos, OP_WASM_I64_MUL, typ.int64)
        x0y0.add_arg2(x0, y0)
        let mutable tt = b.new_value0(v.pos, OP_WASM_I64_ADD, typ.int64)
        let mutable v7 = b.new_value0(v.pos, OP_WASM_I64_MUL, typ.int64)
        v7.add_arg2(x1, y0)
        let mutable v8 = b.new_value0(v.pos, OP_WASM_I64_SHR_U, typ.int64)
        v8.add_arg2(x0y0, v2)
        tt.add_arg2(v7, v8)
        let mutable w1 = b.new_value0(v.pos, OP_WASM_I64_ADD, typ.int64)
        let mutable v10 = b.new_value0(v.pos, OP_WASM_I64_MUL, typ.int64)
        v10.add_arg2(x0, y1)
        let mutable v11 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v11.add_arg(tt)
        w1.add_arg2(v10, v11)
        let mutable w2 = b.new_value0(v.pos, OP_WASM_I64_SHR_S, typ.int64)
        w2.add_arg2(tt, v2)
        let mutable v13 = b.new_value0(v.pos, OP_WASM_I64_ADD, typ.int64)
        let mutable v14 = b.new_value0(v.pos, OP_WASM_I64_ADD, typ.int64)
        let mutable v15 = b.new_value0(v.pos, OP_WASM_I64_MUL, typ.int64)
        v15.add_arg2(x1, y1)
        v14.add_arg2(v15, w2)
        let mutable v16 = b.new_value0(v.pos, OP_WASM_I64_SHR_S, typ.int64)
        v16.add_arg2(w1, v2)
        v13.add_arg2(v14, v16)
        v.add_args(x0, x1, y0, y1, x0y0, tt, w1, w2, v13)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_hmul64u cmd/compile/internal/ssa.rewriteValueWasm_OpHmul64u
function rewrite_value_wasm_op_hmul64u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_LAST)
        v.type = t
        let mutable x0 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        x0.add_arg(x)
        let mutable x1 = b.new_value0(v.pos, OP_WASM_I64_SHR_U, typ.int64)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v2.aux_int = int64_to_aux_int(32)
        x1.add_arg2(x, v2)
        let mutable y0 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        y0.add_arg(y)
        let mutable y1 = b.new_value0(v.pos, OP_WASM_I64_SHR_U, typ.int64)
        y1.add_arg2(y, v2)
        let mutable w0 = b.new_value0(v.pos, OP_WASM_I64_MUL, typ.int64)
        w0.add_arg2(x0, y0)
        let mutable tt = b.new_value0(v.pos, OP_WASM_I64_ADD, typ.int64)
        let mutable v7 = b.new_value0(v.pos, OP_WASM_I64_MUL, typ.int64)
        v7.add_arg2(x1, y0)
        let mutable v8 = b.new_value0(v.pos, OP_WASM_I64_SHR_U, typ.int64)
        v8.add_arg2(w0, v2)
        tt.add_arg2(v7, v8)
        let mutable w1 = b.new_value0(v.pos, OP_WASM_I64_ADD, typ.int64)
        let mutable v10 = b.new_value0(v.pos, OP_WASM_I64_MUL, typ.int64)
        v10.add_arg2(x0, y1)
        let mutable v11 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v11.add_arg(tt)
        w1.add_arg2(v10, v11)
        let mutable w2 = b.new_value0(v.pos, OP_WASM_I64_SHR_U, typ.int64)
        w2.add_arg2(tt, v2)
        let mutable hi = b.new_value0(v.pos, OP_WASM_I64_ADD, typ.int64)
        let mutable v14 = b.new_value0(v.pos, OP_WASM_I64_ADD, typ.int64)
        let mutable v15 = b.new_value0(v.pos, OP_WASM_I64_MUL, typ.int64)
        v15.add_arg2(x1, y1)
        v14.add_arg2(v15, w2)
        let mutable v16 = b.new_value0(v.pos, OP_WASM_I64_SHR_U, typ.int64)
        v16.add_arg2(w1, v2)
        hi.add_arg2(v14, v16)
        v.add_args(x0, x1, y0, y1, w0, tt, w1, w2, hi)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_is_non_nil cmd/compile/internal/ssa.rewriteValueWasm_OpIsNonNil
function rewrite_value_wasm_op_is_non_nil(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let p = v_0
        v.reset(OP_WASM_I64_EQZ)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_EQZ, typ.bool)
        v0.add_arg(p)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_last cmd/compile/internal/ssa.rewriteValueWasm_OpLast
function rewrite_value_wasm_op_last(mutable v: &Value) -> boolean {
    loop {
        v.copy_of(v.args[v.args.length() - 1])
        return true
    }
}

//go:linkname rewrite_value_wasm_op_leq16 cmd/compile/internal/ssa.rewriteValueWasm_OpLeq16
function rewrite_value_wasm_op_leq16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_I64_LE_S)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_leq16_u cmd/compile/internal/ssa.rewriteValueWasm_OpLeq16U
function rewrite_value_wasm_op_leq16_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_I64_LE_U)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_leq32 cmd/compile/internal/ssa.rewriteValueWasm_OpLeq32
function rewrite_value_wasm_op_leq32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_I64_LE_S)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_leq32_u cmd/compile/internal/ssa.rewriteValueWasm_OpLeq32U
function rewrite_value_wasm_op_leq32_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_I64_LE_U)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_leq8 cmd/compile/internal/ssa.rewriteValueWasm_OpLeq8
function rewrite_value_wasm_op_leq8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_I64_LE_S)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_leq8_u cmd/compile/internal/ssa.rewriteValueWasm_OpLeq8U
function rewrite_value_wasm_op_leq8_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_I64_LE_U)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_less16 cmd/compile/internal/ssa.rewriteValueWasm_OpLess16
function rewrite_value_wasm_op_less16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_I64_LT_S)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_less16_u cmd/compile/internal/ssa.rewriteValueWasm_OpLess16U
function rewrite_value_wasm_op_less16_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_I64_LT_U)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_less32 cmd/compile/internal/ssa.rewriteValueWasm_OpLess32
function rewrite_value_wasm_op_less32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_I64_LT_S)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_less32_u cmd/compile/internal/ssa.rewriteValueWasm_OpLess32U
function rewrite_value_wasm_op_less32_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_I64_LT_U)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_less8 cmd/compile/internal/ssa.rewriteValueWasm_OpLess8
function rewrite_value_wasm_op_less8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_I64_LT_S)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_less8_u cmd/compile/internal/ssa.rewriteValueWasm_OpLess8U
function rewrite_value_wasm_op_less8_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_I64_LT_U)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_load cmd/compile/internal/ssa.rewriteValueWasm_OpLoad
function rewrite_value_wasm_op_load(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let t = v.type
        let ptr = v_0
        let mem = v_1
        if not is32_bit_float(t) {
            break
        }
        v.reset(OP_WASM_F32_LOAD)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let t = v.type
        let ptr = v_0
        let mem = v_1
        if not is64_bit_float(t) {
            break
        }
        v.reset(OP_WASM_F64_LOAD)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let mutable t = v.type
        let ptr = v_0
        let mem = v_1
        if not (t.size() == 16) {
            break
        }
        v.reset(OP_WASM_V128_LOAD)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let mutable t = v.type
        let ptr = v_0
        let mem = v_1
        if not (t.size() == 8) {
            break
        }
        v.reset(OP_WASM_I64_LOAD)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let mutable t = v.type
        let ptr = v_0
        let mem = v_1
        if not (t.size() == 4 and not t.is_signed()) {
            break
        }
        v.reset(OP_WASM_I64_LOAD32_U)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let mutable t = v.type
        let ptr = v_0
        let mem = v_1
        if not (t.size() == 4 and t.is_signed()) {
            break
        }
        v.reset(OP_WASM_I64_LOAD32_S)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let mutable t = v.type
        let ptr = v_0
        let mem = v_1
        if not (t.size() == 2 and not t.is_signed()) {
            break
        }
        v.reset(OP_WASM_I64_LOAD16_U)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let mutable t = v.type
        let ptr = v_0
        let mem = v_1
        if not (t.size() == 2 and t.is_signed()) {
            break
        }
        v.reset(OP_WASM_I64_LOAD16_S)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let mutable t = v.type
        let ptr = v_0
        let mem = v_1
        if not (t.size() == 1 and not t.is_signed()) {
            break
        }
        v.reset(OP_WASM_I64_LOAD8_U)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let mutable t = v.type
        let ptr = v_0
        let mem = v_1
        if not (t.size() == 1 and t.is_signed()) {
            break
        }
        v.reset(OP_WASM_I64_LOAD8_S)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_local_addr cmd/compile/internal/ssa.rewriteValueWasm_OpLocalAddr
function rewrite_value_wasm_op_local_addr(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let mutable t = v.type
        let sym = aux_to_sym(v.aux)
        let base = v_0
        let mem = v_1
        if not t.elem().has_pointers() {
            break
        }
        v.reset(OP_WASM_LOWERED_ADDR)
        v.aux = sym_to_aux(sym)
        let mutable v0 = b.new_value0(v.pos, OP_S_PANCHORED, typ.uintptr)
        v0.add_arg2(base, mem)
        v.add_arg(v0)
        return true
    }
    loop {
        let mutable t = v.type
        let sym = aux_to_sym(v.aux)
        let base = v_0
        if not (not t.elem().has_pointers()) {
            break
        }
        v.reset(OP_WASM_LOWERED_ADDR)
        v.aux = sym_to_aux(sym)
        v.add_arg(base)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_lsh16x16 cmd/compile/internal/ssa.rewriteValueWasm_OpLsh16x16
function rewrite_value_wasm_op_lsh16x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_LSH64X64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_lsh16x32 cmd/compile/internal/ssa.rewriteValueWasm_OpLsh16x32
function rewrite_value_wasm_op_lsh16x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_LSH64X64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_lsh16x8 cmd/compile/internal/ssa.rewriteValueWasm_OpLsh16x8
function rewrite_value_wasm_op_lsh16x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_LSH64X64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_lsh32x16 cmd/compile/internal/ssa.rewriteValueWasm_OpLsh32x16
function rewrite_value_wasm_op_lsh32x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_LSH64X64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_lsh32x32 cmd/compile/internal/ssa.rewriteValueWasm_OpLsh32x32
function rewrite_value_wasm_op_lsh32x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_LSH64X64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_lsh32x8 cmd/compile/internal/ssa.rewriteValueWasm_OpLsh32x8
function rewrite_value_wasm_op_lsh32x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_LSH64X64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_lsh64x16 cmd/compile/internal/ssa.rewriteValueWasm_OpLsh64x16
function rewrite_value_wasm_op_lsh64x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_LSH64X64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_lsh64x32 cmd/compile/internal/ssa.rewriteValueWasm_OpLsh64x32
function rewrite_value_wasm_op_lsh64x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_LSH64X64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_lsh64x64 cmd/compile/internal/ssa.rewriteValueWasm_OpLsh64x64
function rewrite_value_wasm_op_lsh64x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_WASM_I64_SHL)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_WASM_I64_CONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 < 64) {
            break
        }
        v.reset(OP_WASM_I64_SHL)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(c)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        if v_1.op != OP_WASM_I64_CONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 >= 64) {
            break
        }
        v.reset(OP_WASM_I64_CONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_SELECT)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_SHL, typ.int64)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_LT_U, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v3.aux_int = int64_to_aux_int(64)
        v2.add_arg2(y, v3)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_lsh64x8 cmd/compile/internal/ssa.rewriteValueWasm_OpLsh64x8
function rewrite_value_wasm_op_lsh64x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_LSH64X64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_lsh8x16 cmd/compile/internal/ssa.rewriteValueWasm_OpLsh8x16
function rewrite_value_wasm_op_lsh8x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_LSH64X64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_lsh8x32 cmd/compile/internal/ssa.rewriteValueWasm_OpLsh8x32
function rewrite_value_wasm_op_lsh8x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_LSH64X64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_lsh8x8 cmd/compile/internal/ssa.rewriteValueWasm_OpLsh8x8
function rewrite_value_wasm_op_lsh8x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_LSH64X64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_mod16 cmd/compile/internal/ssa.rewriteValueWasm_OpMod16
function rewrite_value_wasm_op_mod16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if aux_int_to_bool(v.aux_int) != false {
            break
        }
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_I64_REM_S)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_mod16u cmd/compile/internal/ssa.rewriteValueWasm_OpMod16u
function rewrite_value_wasm_op_mod16u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_I64_REM_U)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_mod32 cmd/compile/internal/ssa.rewriteValueWasm_OpMod32
function rewrite_value_wasm_op_mod32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if aux_int_to_bool(v.aux_int) != false {
            break
        }
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_I64_REM_S)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_mod32u cmd/compile/internal/ssa.rewriteValueWasm_OpMod32u
function rewrite_value_wasm_op_mod32u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_I64_REM_U)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_mod64 cmd/compile/internal/ssa.rewriteValueWasm_OpMod64
function rewrite_value_wasm_op_mod64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if aux_int_to_bool(v.aux_int) != false {
            break
        }
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_I64_REM_S)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_mod8 cmd/compile/internal/ssa.rewriteValueWasm_OpMod8
function rewrite_value_wasm_op_mod8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_I64_REM_S)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_mod8u cmd/compile/internal/ssa.rewriteValueWasm_OpMod8u
function rewrite_value_wasm_op_mod8u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_I64_REM_U)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_move cmd/compile/internal/ssa.rewriteValueWasm_OpMove
function rewrite_value_wasm_op_move(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if aux_int_to_int64(v.aux_int) != 0 {
            break
        }
        let mem = v_2
        v.copy_of(mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 1 {
            break
        }
        let dst = v_0
        let src = v_1
        let mem = v_2
        v.reset(OP_WASM_I64_STORE8)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_LOAD8_U, typ.u_int8)
        v0.add_arg2(src, mem)
        v.add_arg3(dst, v0, mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 2 {
            break
        }
        let dst = v_0
        let src = v_1
        let mem = v_2
        v.reset(OP_WASM_I64_STORE16)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_LOAD16_U, typ.u_int16)
        v0.add_arg2(src, mem)
        v.add_arg3(dst, v0, mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 4 {
            break
        }
        let dst = v_0
        let src = v_1
        let mem = v_2
        v.reset(OP_WASM_I64_STORE32)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_LOAD32_U, typ.u_int32)
        v0.add_arg2(src, mem)
        v.add_arg3(dst, v0, mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 8 {
            break
        }
        let dst = v_0
        let src = v_1
        let mem = v_2
        v.reset(OP_WASM_I64_STORE)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_LOAD, typ.u_int64)
        v0.add_arg2(src, mem)
        v.add_arg3(dst, v0, mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 16 {
            break
        }
        let dst = v_0
        let src = v_1
        let mem = v_2
        v.reset(OP_WASM_I64_STORE)
        v.aux_int = int64_to_aux_int(8)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_LOAD, typ.u_int64)
        v0.aux_int = int64_to_aux_int(8)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I64_STORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_LOAD, typ.u_int64)
        v2.add_arg2(src, mem)
        v1.add_arg3(dst, v2, mem)
        v.add_arg3(dst, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 3 {
            break
        }
        let dst = v_0
        let src = v_1
        let mem = v_2
        v.reset(OP_WASM_I64_STORE8)
        v.aux_int = int64_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_LOAD8_U, typ.u_int8)
        v0.aux_int = int64_to_aux_int(2)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I64_STORE16, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_LOAD16_U, typ.u_int16)
        v2.add_arg2(src, mem)
        v1.add_arg3(dst, v2, mem)
        v.add_arg3(dst, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 5 {
            break
        }
        let dst = v_0
        let src = v_1
        let mem = v_2
        v.reset(OP_WASM_I64_STORE8)
        v.aux_int = int64_to_aux_int(4)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_LOAD8_U, typ.u_int8)
        v0.aux_int = int64_to_aux_int(4)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I64_STORE32, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_LOAD32_U, typ.u_int32)
        v2.add_arg2(src, mem)
        v1.add_arg3(dst, v2, mem)
        v.add_arg3(dst, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 6 {
            break
        }
        let dst = v_0
        let src = v_1
        let mem = v_2
        v.reset(OP_WASM_I64_STORE16)
        v.aux_int = int64_to_aux_int(4)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_LOAD16_U, typ.u_int16)
        v0.aux_int = int64_to_aux_int(4)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I64_STORE32, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_LOAD32_U, typ.u_int32)
        v2.add_arg2(src, mem)
        v1.add_arg3(dst, v2, mem)
        v.add_arg3(dst, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 7 {
            break
        }
        let dst = v_0
        let src = v_1
        let mem = v_2
        v.reset(OP_WASM_I64_STORE32)
        v.aux_int = int64_to_aux_int(3)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_LOAD32_U, typ.u_int32)
        v0.aux_int = int64_to_aux_int(3)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I64_STORE32, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_LOAD32_U, typ.u_int32)
        v2.add_arg2(src, mem)
        v1.add_arg3(dst, v2, mem)
        v.add_arg3(dst, v0, v1)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let dst = v_0
        let src = v_1
        let mem = v_2
        if not (s > 8 and s < 16) {
            break
        }
        v.reset(OP_WASM_I64_STORE)
        v.aux_int = int64_to_aux_int(s - 8)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_LOAD, typ.u_int64)
        v0.aux_int = int64_to_aux_int(s - 8)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I64_STORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_LOAD, typ.u_int64)
        v2.add_arg2(src, mem)
        v1.add_arg3(dst, v2, mem)
        v.add_arg3(dst, v0, v1)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let dst = v_0
        let src = v_1
        let mem = v_2
        if not log_large_copy_inner(v, s) {
            break
        }
        v.reset(OP_WASM_LOWERED_MOVE)
        v.aux_int = int64_to_aux_int(s)
        v.add_arg3(dst, src, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_neg16 cmd/compile/internal/ssa.rewriteValueWasm_OpNeg16
function rewrite_value_wasm_op_neg16(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_WASM_I64_SUB)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(0)
        v.add_arg2(v0, x)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_neg32 cmd/compile/internal/ssa.rewriteValueWasm_OpNeg32
function rewrite_value_wasm_op_neg32(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_WASM_I64_SUB)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(0)
        v.add_arg2(v0, x)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_neg64 cmd/compile/internal/ssa.rewriteValueWasm_OpNeg64
function rewrite_value_wasm_op_neg64(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_WASM_I64_SUB)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(0)
        v.add_arg2(v0, x)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_neg8 cmd/compile/internal/ssa.rewriteValueWasm_OpNeg8
function rewrite_value_wasm_op_neg8(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_WASM_I64_SUB)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(0)
        v.add_arg2(v0, x)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_neq16 cmd/compile/internal/ssa.rewriteValueWasm_OpNeq16
function rewrite_value_wasm_op_neq16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_I64_NE)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_neq32 cmd/compile/internal/ssa.rewriteValueWasm_OpNeq32
function rewrite_value_wasm_op_neq32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_I64_NE)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_neq8 cmd/compile/internal/ssa.rewriteValueWasm_OpNeq8
function rewrite_value_wasm_op_neq8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_I64_NE)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_pop_count16 cmd/compile/internal/ssa.rewriteValueWasm_OpPopCount16
function rewrite_value_wasm_op_pop_count16(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_WASM_I64_POPCNT)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_pop_count32 cmd/compile/internal/ssa.rewriteValueWasm_OpPopCount32
function rewrite_value_wasm_op_pop_count32(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_WASM_I64_POPCNT)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_pop_count8 cmd/compile/internal/ssa.rewriteValueWasm_OpPopCount8
function rewrite_value_wasm_op_pop_count8(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_WASM_I64_POPCNT)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rotate_all_left_var_int16x8 cmd/compile/internal/ssa.rewriteValueWasm_OpRotateAllLeftVarInt16x8
function rewrite_value_wasm_op_rotate_all_left_var_int16x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_V128_OR)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I16X8_SHL, typ.vec128)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I16X8_SHR_U, typ.vec128)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_SUB, typ.int64)
        let mutable v3 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v3.aux_int = int64_to_aux_int(16)
        v2.add_arg2(v3, y)
        v1.add_arg2(x, v2)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rotate_all_left_var_int32x4 cmd/compile/internal/ssa.rewriteValueWasm_OpRotateAllLeftVarInt32x4
function rewrite_value_wasm_op_rotate_all_left_var_int32x4(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_V128_OR)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I32X4_SHL, typ.vec128)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I32X4_SHR_U, typ.vec128)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_SUB, typ.int64)
        let mutable v3 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v3.aux_int = int64_to_aux_int(32)
        v2.add_arg2(v3, y)
        v1.add_arg2(x, v2)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rotate_all_left_var_int64x2 cmd/compile/internal/ssa.rewriteValueWasm_OpRotateAllLeftVarInt64x2
function rewrite_value_wasm_op_rotate_all_left_var_int64x2(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_V128_OR)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64X2_SHL, typ.vec128)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I64X2_SHR_U, typ.vec128)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_SUB, typ.int64)
        let mutable v3 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v3.aux_int = int64_to_aux_int(64)
        v2.add_arg2(v3, y)
        v1.add_arg2(x, v2)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rotate_all_left_var_int8x16 cmd/compile/internal/ssa.rewriteValueWasm_OpRotateAllLeftVarInt8x16
function rewrite_value_wasm_op_rotate_all_left_var_int8x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_V128_OR)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I8X16_SHL, typ.vec128)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I8X16_SHR_U, typ.vec128)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_SUB, typ.int64)
        let mutable v3 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v3.aux_int = int64_to_aux_int(8)
        v2.add_arg2(v3, y)
        v1.add_arg2(x, v2)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rotate_all_left_var_uint16x8 cmd/compile/internal/ssa.rewriteValueWasm_OpRotateAllLeftVarUint16x8
function rewrite_value_wasm_op_rotate_all_left_var_uint16x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_V128_OR)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I16X8_SHL, typ.vec128)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I16X8_SHR_U, typ.vec128)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_SUB, typ.int64)
        let mutable v3 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v3.aux_int = int64_to_aux_int(16)
        v2.add_arg2(v3, y)
        v1.add_arg2(x, v2)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rotate_all_left_var_uint32x4 cmd/compile/internal/ssa.rewriteValueWasm_OpRotateAllLeftVarUint32x4
function rewrite_value_wasm_op_rotate_all_left_var_uint32x4(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_V128_OR)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I32X4_SHL, typ.vec128)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I32X4_SHR_U, typ.vec128)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_SUB, typ.int64)
        let mutable v3 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v3.aux_int = int64_to_aux_int(32)
        v2.add_arg2(v3, y)
        v1.add_arg2(x, v2)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rotate_all_left_var_uint64x2 cmd/compile/internal/ssa.rewriteValueWasm_OpRotateAllLeftVarUint64x2
function rewrite_value_wasm_op_rotate_all_left_var_uint64x2(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_V128_OR)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64X2_SHL, typ.vec128)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I64X2_SHR_U, typ.vec128)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_SUB, typ.int64)
        let mutable v3 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v3.aux_int = int64_to_aux_int(64)
        v2.add_arg2(v3, y)
        v1.add_arg2(x, v2)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rotate_all_left_var_uint8x16 cmd/compile/internal/ssa.rewriteValueWasm_OpRotateAllLeftVarUint8x16
function rewrite_value_wasm_op_rotate_all_left_var_uint8x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_V128_OR)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I8X16_SHL, typ.vec128)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I8X16_SHR_U, typ.vec128)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_SUB, typ.int64)
        let mutable v3 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v3.aux_int = int64_to_aux_int(8)
        v2.add_arg2(v3, y)
        v1.add_arg2(x, v2)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rotate_all_right_var_int16x8 cmd/compile/internal/ssa.rewriteValueWasm_OpRotateAllRightVarInt16x8
function rewrite_value_wasm_op_rotate_all_right_var_int16x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_V128_OR)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I16X8_SHR_U, typ.vec128)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I16X8_SHL, typ.vec128)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_SUB, typ.int64)
        let mutable v3 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v3.aux_int = int64_to_aux_int(16)
        v2.add_arg2(v3, y)
        v1.add_arg2(x, v2)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rotate_all_right_var_int32x4 cmd/compile/internal/ssa.rewriteValueWasm_OpRotateAllRightVarInt32x4
function rewrite_value_wasm_op_rotate_all_right_var_int32x4(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_V128_OR)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I32X4_SHR_U, typ.vec128)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I32X4_SHL, typ.vec128)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_SUB, typ.int64)
        let mutable v3 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v3.aux_int = int64_to_aux_int(32)
        v2.add_arg2(v3, y)
        v1.add_arg2(x, v2)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rotate_all_right_var_int64x2 cmd/compile/internal/ssa.rewriteValueWasm_OpRotateAllRightVarInt64x2
function rewrite_value_wasm_op_rotate_all_right_var_int64x2(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_V128_OR)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64X2_SHR_U, typ.vec128)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I64X2_SHL, typ.vec128)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_SUB, typ.int64)
        let mutable v3 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v3.aux_int = int64_to_aux_int(64)
        v2.add_arg2(v3, y)
        v1.add_arg2(x, v2)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rotate_all_right_var_int8x16 cmd/compile/internal/ssa.rewriteValueWasm_OpRotateAllRightVarInt8x16
function rewrite_value_wasm_op_rotate_all_right_var_int8x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_V128_OR)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I8X16_SHR_U, typ.vec128)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I8X16_SHL, typ.vec128)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_SUB, typ.int64)
        let mutable v3 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v3.aux_int = int64_to_aux_int(8)
        v2.add_arg2(v3, y)
        v1.add_arg2(x, v2)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rotate_all_right_var_uint16x8 cmd/compile/internal/ssa.rewriteValueWasm_OpRotateAllRightVarUint16x8
function rewrite_value_wasm_op_rotate_all_right_var_uint16x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_V128_OR)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I16X8_SHR_U, typ.vec128)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I16X8_SHL, typ.vec128)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_SUB, typ.int64)
        let mutable v3 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v3.aux_int = int64_to_aux_int(16)
        v2.add_arg2(v3, y)
        v1.add_arg2(x, v2)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rotate_all_right_var_uint32x4 cmd/compile/internal/ssa.rewriteValueWasm_OpRotateAllRightVarUint32x4
function rewrite_value_wasm_op_rotate_all_right_var_uint32x4(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_V128_OR)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I32X4_SHR_U, typ.vec128)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I32X4_SHL, typ.vec128)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_SUB, typ.int64)
        let mutable v3 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v3.aux_int = int64_to_aux_int(32)
        v2.add_arg2(v3, y)
        v1.add_arg2(x, v2)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rotate_all_right_var_uint64x2 cmd/compile/internal/ssa.rewriteValueWasm_OpRotateAllRightVarUint64x2
function rewrite_value_wasm_op_rotate_all_right_var_uint64x2(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_V128_OR)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64X2_SHR_U, typ.vec128)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I64X2_SHL, typ.vec128)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_SUB, typ.int64)
        let mutable v3 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v3.aux_int = int64_to_aux_int(64)
        v2.add_arg2(v3, y)
        v1.add_arg2(x, v2)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rotate_all_right_var_uint8x16 cmd/compile/internal/ssa.rewriteValueWasm_OpRotateAllRightVarUint8x16
function rewrite_value_wasm_op_rotate_all_right_var_uint8x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_V128_OR)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I8X16_SHR_U, typ.vec128)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I8X16_SHL, typ.vec128)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_SUB, typ.int64)
        let mutable v3 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v3.aux_int = int64_to_aux_int(8)
        v2.add_arg2(v3, y)
        v1.add_arg2(x, v2)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rotate_left16 cmd/compile/internal/ssa.rewriteValueWasm_OpRotateLeft16
function rewrite_value_wasm_op_rotate_left16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_WASM_I64_CONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_OR16)
        let mutable v0 = b.new_value0(v.pos, OP_LSH16X64, t)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v1.aux_int = int64_to_aux_int(c & 15)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_RSH16_UX64, t)
        let mutable v3 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v3.aux_int = int64_to_aux_int(-c & 15)
        v2.add_arg2(x, v3)
        v.add_arg2(v0, v2)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_rotate_left8 cmd/compile/internal/ssa.rewriteValueWasm_OpRotateLeft8
function rewrite_value_wasm_op_rotate_left8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_WASM_I64_CONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_OR8)
        let mutable v0 = b.new_value0(v.pos, OP_LSH8X64, t)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v1.aux_int = int64_to_aux_int(c & 7)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_RSH8_UX64, t)
        let mutable v3 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v3.aux_int = int64_to_aux_int(-c & 7)
        v2.add_arg2(x, v3)
        v.add_arg2(v0, v2)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_rsh16_ux16 cmd/compile/internal/ssa.rewriteValueWasm_OpRsh16Ux16
function rewrite_value_wasm_op_rsh16_ux16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64_UX64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rsh16_ux32 cmd/compile/internal/ssa.rewriteValueWasm_OpRsh16Ux32
function rewrite_value_wasm_op_rsh16_ux32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64_UX64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rsh16_ux64 cmd/compile/internal/ssa.rewriteValueWasm_OpRsh16Ux64
function rewrite_value_wasm_op_rsh16_ux64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64_UX64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rsh16_ux8 cmd/compile/internal/ssa.rewriteValueWasm_OpRsh16Ux8
function rewrite_value_wasm_op_rsh16_ux8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64_UX64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rsh16x16 cmd/compile/internal/ssa.rewriteValueWasm_OpRsh16x16
function rewrite_value_wasm_op_rsh16x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64X64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rsh16x32 cmd/compile/internal/ssa.rewriteValueWasm_OpRsh16x32
function rewrite_value_wasm_op_rsh16x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64X64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rsh16x64 cmd/compile/internal/ssa.rewriteValueWasm_OpRsh16x64
function rewrite_value_wasm_op_rsh16x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64X64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rsh16x8 cmd/compile/internal/ssa.rewriteValueWasm_OpRsh16x8
function rewrite_value_wasm_op_rsh16x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64X64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rsh32_ux16 cmd/compile/internal/ssa.rewriteValueWasm_OpRsh32Ux16
function rewrite_value_wasm_op_rsh32_ux16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64_UX64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rsh32_ux32 cmd/compile/internal/ssa.rewriteValueWasm_OpRsh32Ux32
function rewrite_value_wasm_op_rsh32_ux32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64_UX64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rsh32_ux64 cmd/compile/internal/ssa.rewriteValueWasm_OpRsh32Ux64
function rewrite_value_wasm_op_rsh32_ux64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64_UX64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rsh32_ux8 cmd/compile/internal/ssa.rewriteValueWasm_OpRsh32Ux8
function rewrite_value_wasm_op_rsh32_ux8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64_UX64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rsh32x16 cmd/compile/internal/ssa.rewriteValueWasm_OpRsh32x16
function rewrite_value_wasm_op_rsh32x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64X64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rsh32x32 cmd/compile/internal/ssa.rewriteValueWasm_OpRsh32x32
function rewrite_value_wasm_op_rsh32x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64X64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rsh32x64 cmd/compile/internal/ssa.rewriteValueWasm_OpRsh32x64
function rewrite_value_wasm_op_rsh32x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64X64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rsh32x8 cmd/compile/internal/ssa.rewriteValueWasm_OpRsh32x8
function rewrite_value_wasm_op_rsh32x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64X64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rsh64_ux16 cmd/compile/internal/ssa.rewriteValueWasm_OpRsh64Ux16
function rewrite_value_wasm_op_rsh64_ux16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64_UX64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rsh64_ux32 cmd/compile/internal/ssa.rewriteValueWasm_OpRsh64Ux32
function rewrite_value_wasm_op_rsh64_ux32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64_UX64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rsh64_ux64 cmd/compile/internal/ssa.rewriteValueWasm_OpRsh64Ux64
function rewrite_value_wasm_op_rsh64_ux64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_WASM_I64_SHR_U)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_WASM_I64_CONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 < 64) {
            break
        }
        v.reset(OP_WASM_I64_SHR_U)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(c)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        if v_1.op != OP_WASM_I64_CONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 >= 64) {
            break
        }
        v.reset(OP_WASM_I64_CONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_SELECT)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_SHR_U, typ.int64)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_LT_U, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v3.aux_int = int64_to_aux_int(64)
        v2.add_arg2(y, v3)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rsh64_ux8 cmd/compile/internal/ssa.rewriteValueWasm_OpRsh64Ux8
function rewrite_value_wasm_op_rsh64_ux8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64_UX64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rsh64x16 cmd/compile/internal/ssa.rewriteValueWasm_OpRsh64x16
function rewrite_value_wasm_op_rsh64x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64X64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rsh64x32 cmd/compile/internal/ssa.rewriteValueWasm_OpRsh64x32
function rewrite_value_wasm_op_rsh64x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64X64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rsh64x64 cmd/compile/internal/ssa.rewriteValueWasm_OpRsh64x64
function rewrite_value_wasm_op_rsh64x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_WASM_I64_SHR_S)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_WASM_I64_CONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 < 64) {
            break
        }
        v.reset(OP_WASM_I64_SHR_S)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(c)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_WASM_I64_CONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 >= 64) {
            break
        }
        v.reset(OP_WASM_I64_SHR_S)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(63)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_I64_SHR_S)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_SELECT, typ.int64)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v1.aux_int = int64_to_aux_int(63)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_LT_U, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v3.aux_int = int64_to_aux_int(64)
        v2.add_arg2(y, v3)
        v0.add_arg3(y, v1, v2)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rsh64x8 cmd/compile/internal/ssa.rewriteValueWasm_OpRsh64x8
function rewrite_value_wasm_op_rsh64x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64X64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rsh8_ux16 cmd/compile/internal/ssa.rewriteValueWasm_OpRsh8Ux16
function rewrite_value_wasm_op_rsh8_ux16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64_UX64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rsh8_ux32 cmd/compile/internal/ssa.rewriteValueWasm_OpRsh8Ux32
function rewrite_value_wasm_op_rsh8_ux32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64_UX64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rsh8_ux64 cmd/compile/internal/ssa.rewriteValueWasm_OpRsh8Ux64
function rewrite_value_wasm_op_rsh8_ux64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64_UX64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rsh8_ux8 cmd/compile/internal/ssa.rewriteValueWasm_OpRsh8Ux8
function rewrite_value_wasm_op_rsh8_ux8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64_UX64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rsh8x16 cmd/compile/internal/ssa.rewriteValueWasm_OpRsh8x16
function rewrite_value_wasm_op_rsh8x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64X64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rsh8x32 cmd/compile/internal/ssa.rewriteValueWasm_OpRsh8x32
function rewrite_value_wasm_op_rsh8x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64X64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rsh8x64 cmd/compile/internal/ssa.rewriteValueWasm_OpRsh8x64
function rewrite_value_wasm_op_rsh8x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64X64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_rsh8x8 cmd/compile/internal/ssa.rewriteValueWasm_OpRsh8x8
function rewrite_value_wasm_op_rsh8x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_bool(v.aux_int)
        let x = v_0
        let y = v_1
        v.reset(OP_RSH64X64)
        v.aux_int = bool_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_select0 cmd/compile/internal/ssa.rewriteValueWasm_OpSelect0
function rewrite_value_wasm_op_select0(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let t = v.type
        if v_0.op != OP_MUL64UHILO {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        v.reset(OP_HMUL64U)
        v.type = t
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_select1 cmd/compile/internal/ssa.rewriteValueWasm_OpSelect1
function rewrite_value_wasm_op_select1(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_MUL64UHILO {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        v.reset(OP_WASM_I64_MUL)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_shift_all_left_int16x8 cmd/compile/internal/ssa.rewriteValueWasm_OpShiftAllLeftInt16x8
function rewrite_value_wasm_op_shift_all_left_int16x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let d = v_1
        if d.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(d.aux_int)
        if not (c as uint64 < 16) {
            break
        }
        v.reset(OP_WASM_I16X8_SHL)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(c)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let d = v_1
        if d.op != OP_WASM_I64_CONST {
            break
        }
        let c = aux_int_to_int64(d.aux_int)
        if not (c as uint64 < 16) {
            break
        }
        v.reset(OP_WASM_I16X8_SHL)
        v.add_arg2(x, d)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_SELECT_V)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I16X8_SHL, typ.vec128)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_V128_XOR, typ.vec128)
        v1.add_arg2(x, x)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_LT_U, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v3.aux_int = int64_to_aux_int(16)
        v2.add_arg2(y, v3)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_shift_all_left_int32x4 cmd/compile/internal/ssa.rewriteValueWasm_OpShiftAllLeftInt32x4
function rewrite_value_wasm_op_shift_all_left_int32x4(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let d = v_1
        if d.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(d.aux_int)
        if not (c as uint64 < 32) {
            break
        }
        v.reset(OP_WASM_I32X4_SHL)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(c)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let d = v_1
        if d.op != OP_WASM_I64_CONST {
            break
        }
        let c = aux_int_to_int64(d.aux_int)
        if not (c as uint64 < 32) {
            break
        }
        v.reset(OP_WASM_I32X4_SHL)
        v.add_arg2(x, d)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_SELECT_V)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I32X4_SHL, typ.vec128)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_V128_XOR, typ.vec128)
        v1.add_arg2(x, x)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_LT_U, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v3.aux_int = int64_to_aux_int(32)
        v2.add_arg2(y, v3)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_shift_all_left_int64x2 cmd/compile/internal/ssa.rewriteValueWasm_OpShiftAllLeftInt64x2
function rewrite_value_wasm_op_shift_all_left_int64x2(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let d = v_1
        if d.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(d.aux_int)
        if not (c as uint64 < 64) {
            break
        }
        v.reset(OP_WASM_I64X2_SHL)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(c)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let d = v_1
        if d.op != OP_WASM_I64_CONST {
            break
        }
        let c = aux_int_to_int64(d.aux_int)
        if not (c as uint64 < 64) {
            break
        }
        v.reset(OP_WASM_I64X2_SHL)
        v.add_arg2(x, d)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_SELECT_V)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64X2_SHL, typ.vec128)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_V128_XOR, typ.vec128)
        v1.add_arg2(x, x)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_LT_U, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v3.aux_int = int64_to_aux_int(64)
        v2.add_arg2(y, v3)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_shift_all_left_int8x16 cmd/compile/internal/ssa.rewriteValueWasm_OpShiftAllLeftInt8x16
function rewrite_value_wasm_op_shift_all_left_int8x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let d = v_1
        if d.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(d.aux_int)
        if not (c as uint64 < 8) {
            break
        }
        v.reset(OP_WASM_I8X16_SHL)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(c)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let d = v_1
        if d.op != OP_WASM_I64_CONST {
            break
        }
        let c = aux_int_to_int64(d.aux_int)
        if not (c as uint64 < 8) {
            break
        }
        v.reset(OP_WASM_I8X16_SHL)
        v.add_arg2(x, d)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_SELECT_V)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I8X16_SHL, typ.vec128)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_V128_XOR, typ.vec128)
        v1.add_arg2(x, x)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_LT_U, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v3.aux_int = int64_to_aux_int(8)
        v2.add_arg2(y, v3)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_shift_all_left_uint16x8 cmd/compile/internal/ssa.rewriteValueWasm_OpShiftAllLeftUint16x8
function rewrite_value_wasm_op_shift_all_left_uint16x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let d = v_1
        if d.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(d.aux_int)
        if not (c as uint64 < 16) {
            break
        }
        v.reset(OP_WASM_I16X8_SHL)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(c)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let d = v_1
        if d.op != OP_WASM_I64_CONST {
            break
        }
        let c = aux_int_to_int64(d.aux_int)
        if not (c as uint64 < 16) {
            break
        }
        v.reset(OP_WASM_I16X8_SHL)
        v.add_arg2(x, d)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_SELECT_V)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I16X8_SHL, typ.vec128)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_V128_XOR, typ.vec128)
        v1.add_arg2(x, x)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_LT_U, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v3.aux_int = int64_to_aux_int(16)
        v2.add_arg2(y, v3)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_shift_all_left_uint32x4 cmd/compile/internal/ssa.rewriteValueWasm_OpShiftAllLeftUint32x4
function rewrite_value_wasm_op_shift_all_left_uint32x4(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let d = v_1
        if d.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(d.aux_int)
        if not (c as uint64 < 32) {
            break
        }
        v.reset(OP_WASM_I32X4_SHL)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(c)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let d = v_1
        if d.op != OP_WASM_I64_CONST {
            break
        }
        let c = aux_int_to_int64(d.aux_int)
        if not (c as uint64 < 32) {
            break
        }
        v.reset(OP_WASM_I32X4_SHL)
        v.add_arg2(x, d)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_SELECT_V)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I32X4_SHL, typ.vec128)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_V128_XOR, typ.vec128)
        v1.add_arg2(x, x)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_LT_U, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v3.aux_int = int64_to_aux_int(32)
        v2.add_arg2(y, v3)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_shift_all_left_uint64x2 cmd/compile/internal/ssa.rewriteValueWasm_OpShiftAllLeftUint64x2
function rewrite_value_wasm_op_shift_all_left_uint64x2(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let d = v_1
        if d.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(d.aux_int)
        if not (c as uint64 < 64) {
            break
        }
        v.reset(OP_WASM_I64X2_SHL)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(c)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let d = v_1
        if d.op != OP_WASM_I64_CONST {
            break
        }
        let c = aux_int_to_int64(d.aux_int)
        if not (c as uint64 < 64) {
            break
        }
        v.reset(OP_WASM_I64X2_SHL)
        v.add_arg2(x, d)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_SELECT_V)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64X2_SHL, typ.vec128)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_V128_XOR, typ.vec128)
        v1.add_arg2(x, x)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_LT_U, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v3.aux_int = int64_to_aux_int(64)
        v2.add_arg2(y, v3)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_shift_all_left_uint8x16 cmd/compile/internal/ssa.rewriteValueWasm_OpShiftAllLeftUint8x16
function rewrite_value_wasm_op_shift_all_left_uint8x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let d = v_1
        if d.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(d.aux_int)
        if not (c as uint64 < 8) {
            break
        }
        v.reset(OP_WASM_I8X16_SHL)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(c)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let d = v_1
        if d.op != OP_WASM_I64_CONST {
            break
        }
        let c = aux_int_to_int64(d.aux_int)
        if not (c as uint64 < 8) {
            break
        }
        v.reset(OP_WASM_I8X16_SHL)
        v.add_arg2(x, d)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_SELECT_V)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I8X16_SHL, typ.vec128)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_V128_XOR, typ.vec128)
        v1.add_arg2(x, x)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_LT_U, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v3.aux_int = int64_to_aux_int(8)
        v2.add_arg2(y, v3)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_shift_all_right_int16x8 cmd/compile/internal/ssa.rewriteValueWasm_OpShiftAllRightInt16x8
function rewrite_value_wasm_op_shift_all_right_int16x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let d = v_1
        if d.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(d.aux_int)
        if not (c as uint64 < 16) {
            break
        }
        v.reset(OP_WASM_I16X8_SHR_S)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(c)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let d = v_1
        if d.op != OP_WASM_I64_CONST {
            break
        }
        let c = aux_int_to_int64(d.aux_int)
        if not (c as uint64 < 16) {
            break
        }
        v.reset(OP_WASM_I16X8_SHR_S)
        v.add_arg2(x, d)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_SELECT_V)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I16X8_SHR_S, typ.vec128)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I16X8_SHR_S, typ.vec128)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v2.aux_int = int64_to_aux_int(15)
        v1.add_arg2(x, v2)
        let mutable v3 = b.new_value0(v.pos, OP_WASM_I64_LT_U, typ.bool)
        let mutable v4 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v4.aux_int = int64_to_aux_int(16)
        v3.add_arg2(y, v4)
        v.add_arg3(v0, v1, v3)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_shift_all_right_int32x4 cmd/compile/internal/ssa.rewriteValueWasm_OpShiftAllRightInt32x4
function rewrite_value_wasm_op_shift_all_right_int32x4(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let d = v_1
        if d.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(d.aux_int)
        if not (c as uint64 < 32) {
            break
        }
        v.reset(OP_WASM_I32X4_SHR_S)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(c)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let d = v_1
        if d.op != OP_WASM_I64_CONST {
            break
        }
        let c = aux_int_to_int64(d.aux_int)
        if not (c as uint64 < 32) {
            break
        }
        v.reset(OP_WASM_I32X4_SHR_S)
        v.add_arg2(x, d)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_SELECT_V)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I32X4_SHR_S, typ.vec128)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I32X4_SHR_S, typ.vec128)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v2.aux_int = int64_to_aux_int(31)
        v1.add_arg2(x, v2)
        let mutable v3 = b.new_value0(v.pos, OP_WASM_I64_LT_U, typ.bool)
        let mutable v4 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v4.aux_int = int64_to_aux_int(32)
        v3.add_arg2(y, v4)
        v.add_arg3(v0, v1, v3)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_shift_all_right_int64x2 cmd/compile/internal/ssa.rewriteValueWasm_OpShiftAllRightInt64x2
function rewrite_value_wasm_op_shift_all_right_int64x2(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let d = v_1
        if d.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(d.aux_int)
        if not (c as uint64 < 64) {
            break
        }
        v.reset(OP_WASM_I64X2_SHR_S)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(c)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let d = v_1
        if d.op != OP_WASM_I64_CONST {
            break
        }
        let c = aux_int_to_int64(d.aux_int)
        if not (c as uint64 < 64) {
            break
        }
        v.reset(OP_WASM_I64X2_SHR_S)
        v.add_arg2(x, d)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_SELECT_V)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64X2_SHR_S, typ.vec128)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I64X2_SHR_S, typ.vec128)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v2.aux_int = int64_to_aux_int(63)
        v1.add_arg2(x, v2)
        let mutable v3 = b.new_value0(v.pos, OP_WASM_I64_LT_U, typ.bool)
        let mutable v4 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v4.aux_int = int64_to_aux_int(64)
        v3.add_arg2(y, v4)
        v.add_arg3(v0, v1, v3)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_shift_all_right_int8x16 cmd/compile/internal/ssa.rewriteValueWasm_OpShiftAllRightInt8x16
function rewrite_value_wasm_op_shift_all_right_int8x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let d = v_1
        if d.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(d.aux_int)
        if not (c as uint64 < 8) {
            break
        }
        v.reset(OP_WASM_I8X16_SHR_S)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(c)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let d = v_1
        if d.op != OP_WASM_I64_CONST {
            break
        }
        let c = aux_int_to_int64(d.aux_int)
        if not (c as uint64 < 8) {
            break
        }
        v.reset(OP_WASM_I8X16_SHR_S)
        v.add_arg2(x, d)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_SELECT_V)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I8X16_SHR_S, typ.vec128)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I8X16_SHR_S, typ.vec128)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v2.aux_int = int64_to_aux_int(7)
        v1.add_arg2(x, v2)
        let mutable v3 = b.new_value0(v.pos, OP_WASM_I64_LT_U, typ.bool)
        let mutable v4 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v4.aux_int = int64_to_aux_int(8)
        v3.add_arg2(y, v4)
        v.add_arg3(v0, v1, v3)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_shift_all_right_uint16x8 cmd/compile/internal/ssa.rewriteValueWasm_OpShiftAllRightUint16x8
function rewrite_value_wasm_op_shift_all_right_uint16x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let d = v_1
        if d.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(d.aux_int)
        if not (c as uint64 < 16) {
            break
        }
        v.reset(OP_WASM_I16X8_SHR_U)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(c)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let d = v_1
        if d.op != OP_WASM_I64_CONST {
            break
        }
        let c = aux_int_to_int64(d.aux_int)
        if not (c as uint64 < 16) {
            break
        }
        v.reset(OP_WASM_I16X8_SHR_U)
        v.add_arg2(x, d)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_SELECT_V)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I16X8_SHR_U, typ.vec128)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_V128_XOR, typ.vec128)
        v1.add_arg2(x, x)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_LT_U, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v3.aux_int = int64_to_aux_int(16)
        v2.add_arg2(y, v3)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_shift_all_right_uint32x4 cmd/compile/internal/ssa.rewriteValueWasm_OpShiftAllRightUint32x4
function rewrite_value_wasm_op_shift_all_right_uint32x4(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let d = v_1
        if d.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(d.aux_int)
        if not (c as uint64 < 32) {
            break
        }
        v.reset(OP_WASM_I32X4_SHR_U)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(c)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let d = v_1
        if d.op != OP_WASM_I64_CONST {
            break
        }
        let c = aux_int_to_int64(d.aux_int)
        if not (c as uint64 < 32) {
            break
        }
        v.reset(OP_WASM_I32X4_SHR_U)
        v.add_arg2(x, d)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_SELECT_V)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I32X4_SHR_U, typ.vec128)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_V128_XOR, typ.vec128)
        v1.add_arg2(x, x)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_LT_U, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v3.aux_int = int64_to_aux_int(32)
        v2.add_arg2(y, v3)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_shift_all_right_uint64x2 cmd/compile/internal/ssa.rewriteValueWasm_OpShiftAllRightUint64x2
function rewrite_value_wasm_op_shift_all_right_uint64x2(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let d = v_1
        if d.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(d.aux_int)
        if not (c as uint64 < 64) {
            break
        }
        v.reset(OP_WASM_I64X2_SHR_U)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(c)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let d = v_1
        if d.op != OP_WASM_I64_CONST {
            break
        }
        let c = aux_int_to_int64(d.aux_int)
        if not (c as uint64 < 64) {
            break
        }
        v.reset(OP_WASM_I64X2_SHR_U)
        v.add_arg2(x, d)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_SELECT_V)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64X2_SHR_U, typ.vec128)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_V128_XOR, typ.vec128)
        v1.add_arg2(x, x)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_LT_U, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v3.aux_int = int64_to_aux_int(64)
        v2.add_arg2(y, v3)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_shift_all_right_uint8x16 cmd/compile/internal/ssa.rewriteValueWasm_OpShiftAllRightUint8x16
function rewrite_value_wasm_op_shift_all_right_uint8x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let d = v_1
        if d.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(d.aux_int)
        if not (c as uint64 < 8) {
            break
        }
        v.reset(OP_WASM_I8X16_SHR_U)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(c)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let d = v_1
        if d.op != OP_WASM_I64_CONST {
            break
        }
        let c = aux_int_to_int64(d.aux_int)
        if not (c as uint64 < 8) {
            break
        }
        v.reset(OP_WASM_I8X16_SHR_U)
        v.add_arg2(x, d)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_WASM_SELECT_V)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I8X16_SHR_U, typ.vec128)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_V128_XOR, typ.vec128)
        v1.add_arg2(x, x)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_LT_U, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v3.aux_int = int64_to_aux_int(8)
        v2.add_arg2(y, v3)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_sign_ext16to32 cmd/compile/internal/ssa.rewriteValueWasm_OpSignExt16to32
function rewrite_value_wasm_op_sign_ext16to32(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if x.op != OP_WASM_I64_LOAD16_S {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        v.reset(OP_WASM_I64_EXTEND16_S)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_sign_ext16to64 cmd/compile/internal/ssa.rewriteValueWasm_OpSignExt16to64
function rewrite_value_wasm_op_sign_ext16to64(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if x.op != OP_WASM_I64_LOAD16_S {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        v.reset(OP_WASM_I64_EXTEND16_S)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_sign_ext32to64 cmd/compile/internal/ssa.rewriteValueWasm_OpSignExt32to64
function rewrite_value_wasm_op_sign_ext32to64(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if x.op != OP_WASM_I64_LOAD32_S {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        v.reset(OP_WASM_I64_EXTEND32_S)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_sign_ext8to16 cmd/compile/internal/ssa.rewriteValueWasm_OpSignExt8to16
function rewrite_value_wasm_op_sign_ext8to16(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if x.op != OP_WASM_I64_LOAD8_S {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        v.reset(OP_WASM_I64_EXTEND8_S)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_sign_ext8to32 cmd/compile/internal/ssa.rewriteValueWasm_OpSignExt8to32
function rewrite_value_wasm_op_sign_ext8to32(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if x.op != OP_WASM_I64_LOAD8_S {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        v.reset(OP_WASM_I64_EXTEND8_S)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_sign_ext8to64 cmd/compile/internal/ssa.rewriteValueWasm_OpSignExt8to64
function rewrite_value_wasm_op_sign_ext8to64(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if x.op != OP_WASM_I64_LOAD8_S {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        v.reset(OP_WASM_I64_EXTEND8_S)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_slicemask cmd/compile/internal/ssa.rewriteValueWasm_OpSlicemask
function rewrite_value_wasm_op_slicemask(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_WASM_I64_SHR_S)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_SUB, typ.int64)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v1.aux_int = int64_to_aux_int(0)
        v0.add_arg2(v1, x)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v2.aux_int = int64_to_aux_int(63)
        v.add_arg2(v0, v2)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_store cmd/compile/internal/ssa.rewriteValueWasm_OpStore
function rewrite_value_wasm_op_store(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let t = aux_to_type(v.aux)
        let ptr = v_0
        let val = v_1
        let mem = v_2
        if not is64_bit_float(t) {
            break
        }
        v.reset(OP_WASM_F64_STORE)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let t = aux_to_type(v.aux)
        let ptr = v_0
        let val = v_1
        let mem = v_2
        if not is32_bit_float(t) {
            break
        }
        v.reset(OP_WASM_F32_STORE)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let mutable t = aux_to_type(v.aux)
        let ptr = v_0
        let val = v_1
        let mem = v_2
        if not (t.size() == 16) {
            break
        }
        v.reset(OP_WASM_V128_STORE)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let mutable t = aux_to_type(v.aux)
        let ptr = v_0
        let val = v_1
        let mem = v_2
        if not (t.size() == 8) {
            break
        }
        v.reset(OP_WASM_I64_STORE)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let mutable t = aux_to_type(v.aux)
        let ptr = v_0
        let val = v_1
        let mem = v_2
        if not (t.size() == 4) {
            break
        }
        v.reset(OP_WASM_I64_STORE32)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let mutable t = aux_to_type(v.aux)
        let ptr = v_0
        let val = v_1
        let mem = v_2
        if not (t.size() == 2) {
            break
        }
        v.reset(OP_WASM_I64_STORE16)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let mutable t = aux_to_type(v.aux)
        let ptr = v_0
        let val = v_1
        let mem = v_2
        if not (t.size() == 1) {
            break
        }
        v.reset(OP_WASM_I64_STORE8)
        v.add_arg3(ptr, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_wasm_f32_demote_f64 cmd/compile/internal/ssa.rewriteValueWasm_OpWasmF32DemoteF64
function rewrite_value_wasm_op_wasm_f32_demote_f64(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_WASM_F64_SQRT {
            break
        }
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_WASM_F64_PROMOTE_F32 {
            break
        }
        let x = v_0_0.args[0]
        v.reset(OP_WASM_F32_SQRT)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_WASM_F64_TRUNC {
            break
        }
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_WASM_F64_PROMOTE_F32 {
            break
        }
        let x = v_0_0.args[0]
        v.reset(OP_WASM_F32_TRUNC)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_WASM_F64_CEIL {
            break
        }
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_WASM_F64_PROMOTE_F32 {
            break
        }
        let x = v_0_0.args[0]
        v.reset(OP_WASM_F32_CEIL)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_WASM_F64_FLOOR {
            break
        }
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_WASM_F64_PROMOTE_F32 {
            break
        }
        let x = v_0_0.args[0]
        v.reset(OP_WASM_F32_FLOOR)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_WASM_F64_NEAREST {
            break
        }
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_WASM_F64_PROMOTE_F32 {
            break
        }
        let x = v_0_0.args[0]
        v.reset(OP_WASM_F32_NEAREST)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_WASM_F64_ABS {
            break
        }
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_WASM_F64_PROMOTE_F32 {
            break
        }
        let x = v_0_0.args[0]
        v.reset(OP_WASM_F32_ABS)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_WASM_F64_COPYSIGN {
            break
        }
        _ = v_0.args[1]
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_WASM_F64_PROMOTE_F32 {
            break
        }
        let x = v_0_0.args[0]
        let v_0_1 = v_0.args[1]
        if v_0_1.op != OP_WASM_F64_PROMOTE_F32 {
            break
        }
        let y = v_0_1.args[0]
        v.reset(OP_WASM_F32_COPYSIGN)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_wasm_f64_add cmd/compile/internal/ssa.rewriteValueWasm_OpWasmF64Add
function rewrite_value_wasm_op_wasm_f64_add(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_WASM_F64_CONST {
            break
        }
        let x = aux_int_to_float64(v_0.aux_int)
        if v_1.op != OP_WASM_F64_CONST {
            break
        }
        let y = aux_int_to_float64(v_1.aux_int)
        v.reset(OP_WASM_F64_CONST)
        v.aux_int = float64_to_aux_int(x + y)
        return true
    }
    loop {
        if v_0.op != OP_WASM_F64_CONST {
            break
        }
        let x = aux_int_to_float64(v_0.aux_int)
        let y = v_1
        if not (y.op != OP_WASM_F64_CONST) {
            break
        }
        v.reset(OP_WASM_F64_ADD)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_F64_CONST, typ.float64)
        v0.aux_int = float64_to_aux_int(x)
        v.add_arg2(y, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_wasm_f64_mul cmd/compile/internal/ssa.rewriteValueWasm_OpWasmF64Mul
function rewrite_value_wasm_op_wasm_f64_mul(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_WASM_F64_CONST {
            break
        }
        let x = aux_int_to_float64(v_0.aux_int)
        if v_1.op != OP_WASM_F64_CONST {
            break
        }
        let y = aux_int_to_float64(v_1.aux_int)
        if not (not math::is_nan(x * y)) {
            break
        }
        v.reset(OP_WASM_F64_CONST)
        v.aux_int = float64_to_aux_int(x * y)
        return true
    }
    loop {
        if v_0.op != OP_WASM_F64_CONST {
            break
        }
        let x = aux_int_to_float64(v_0.aux_int)
        let y = v_1
        if not (y.op != OP_WASM_F64_CONST) {
            break
        }
        v.reset(OP_WASM_F64_MUL)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_F64_CONST, typ.float64)
        v0.aux_int = float64_to_aux_int(x)
        v.add_arg2(y, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_wasm_i64_add cmd/compile/internal/ssa.rewriteValueWasm_OpWasmI64Add
function rewrite_value_wasm_op_wasm_i64_add(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_WASM_I64_CONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        if v_1.op != OP_WASM_I64_CONST {
            break
        }
        let y = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_WASM_I64_CONST)
        v.aux_int = int64_to_aux_int(x + y)
        return true
    }
    loop {
        if v_0.op != OP_WASM_I64_CONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        let y = v_1
        if not (y.op != OP_WASM_I64_CONST) {
            break
        }
        v.reset(OP_WASM_I64_ADD)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(x)
        v.add_arg2(y, v0)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_WASM_I64_CONST {
            break
        }
        let mutable t = v_1.type
        let y = aux_int_to_int64(v_1.aux_int)
        if not (not t.is_ptr()) {
            break
        }
        v.reset(OP_WASM_I64_ADD_CONST)
        v.aux_int = int64_to_aux_int(y)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_wasm_i64_add_const cmd/compile/internal/ssa.rewriteValueWasm_OpWasmI64AddConst
function rewrite_value_wasm_op_wasm_i64_add_const(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if aux_int_to_int64(v.aux_int) != 0 {
            break
        }
        let x = v_0
        v.copy_of(x)
        return true
    }
    loop {
        let off = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_WASM_LOWERED_ADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        if not is_u32_bit(off + (off2 as int64)) {
            break
        }
        v.reset(OP_WASM_LOWERED_ADDR)
        v.aux_int = int32_to_aux_int((off as int32) + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg(base)
        return true
    }
    loop {
        let off = aux_int_to_int64(v.aux_int)
        let x = v_0
        if x.op != OP_SP or not is_u32_bit(off) {
            break
        }
        v.reset(OP_WASM_LOWERED_ADDR)
        v.aux_int = int32_to_aux_int(off as int32)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_wasm_i64_and cmd/compile/internal/ssa.rewriteValueWasm_OpWasmI64And
function rewrite_value_wasm_op_wasm_i64_and(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_WASM_I64_CONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        if v_1.op != OP_WASM_I64_CONST {
            break
        }
        let y = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_WASM_I64_CONST)
        v.aux_int = int64_to_aux_int(x & y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_WASM_I64_CONST or aux_int_to_int64(v_1.aux_int) != -1 {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if v_1.op != OP_WASM_I64_CONST or aux_int_to_int64(v_1.aux_int) != 0 {
            break
        }
        v.reset(OP_WASM_I64_CONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP_WASM_I64_AND {
            break
        }
        _ = v_0.args[1]
        let x = v_0.args[0]
        let v_0_1 = v_0.args[1]
        if v_0_1.op != OP_WASM_I64_CONST {
            break
        }
        let c1 = aux_int_to_int64(v_0_1.aux_int)
        if v_1.op != OP_WASM_I64_CONST {
            break
        }
        let c2 = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_WASM_I64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(c1 & c2)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        if v_0.op != OP_WASM_I64_CONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        let y = v_1
        if not (y.op != OP_WASM_I64_CONST) {
            break
        }
        v.reset(OP_WASM_I64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(x)
        v.add_arg2(y, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_wasm_i64_eq cmd/compile/internal/ssa.rewriteValueWasm_OpWasmI64Eq
function rewrite_value_wasm_op_wasm_i64_eq(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_WASM_I64_CONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        if v_1.op != OP_WASM_I64_CONST {
            break
        }
        let y = aux_int_to_int64(v_1.aux_int)
        if not (x == y) {
            break
        }
        v.reset(OP_WASM_I64_CONST)
        v.aux_int = int64_to_aux_int(1)
        return true
    }
    loop {
        if v_0.op != OP_WASM_I64_CONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        if v_1.op != OP_WASM_I64_CONST {
            break
        }
        let y = aux_int_to_int64(v_1.aux_int)
        if not (x != y) {
            break
        }
        v.reset(OP_WASM_I64_CONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP_WASM_I64_CONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        let y = v_1
        if not (y.op != OP_WASM_I64_CONST) {
            break
        }
        v.reset(OP_WASM_I64_EQ)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(x)
        v.add_arg2(y, v0)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_WASM_I64_CONST or aux_int_to_int64(v_1.aux_int) != 0 {
            break
        }
        v.reset(OP_WASM_I64_EQZ)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_wasm_i64_eqz cmd/compile/internal/ssa.rewriteValueWasm_OpWasmI64Eqz
function rewrite_value_wasm_op_wasm_i64_eqz(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_WASM_I64_EQZ {
            break
        }
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_WASM_I64_EQZ {
            break
        }
        let x = v_0_0.args[0]
        v.reset(OP_WASM_I64_EQZ)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_wasm_i64_extend16_s cmd/compile/internal/ssa.rewriteValueWasm_OpWasmI64Extend16S
function rewrite_value_wasm_op_wasm_i64_extend16_s(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_WASM_I64_EXTEND16_S {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_WASM_I64_EXTEND16_S)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_WASM_I64_EXTEND8_S {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_WASM_I64_EXTEND8_S)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_WASM_I64_AND {
            break
        }
        _ = x.args[1]
        let x_1 = x.args[1]
        if x_1.op != OP_WASM_I64_CONST {
            break
        }
        let c = aux_int_to_int64(x_1.aux_int)
        if not (c >= 0 and c as int16 as int64 == c) {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_wasm_i64_extend32_s cmd/compile/internal/ssa.rewriteValueWasm_OpWasmI64Extend32S
function rewrite_value_wasm_op_wasm_i64_extend32_s(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_WASM_I64_EXTEND32_S {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_WASM_I64_EXTEND32_S)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_WASM_I64_EXTEND16_S {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_WASM_I64_EXTEND16_S)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_WASM_I64_EXTEND8_S {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_WASM_I64_EXTEND8_S)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_WASM_I64_AND {
            break
        }
        _ = x.args[1]
        let x_1 = x.args[1]
        if x_1.op != OP_WASM_I64_CONST {
            break
        }
        let c = aux_int_to_int64(x_1.aux_int)
        if not (c >= 0 and c as int32 as int64 == c) {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_wasm_i64_extend8_s cmd/compile/internal/ssa.rewriteValueWasm_OpWasmI64Extend8S
function rewrite_value_wasm_op_wasm_i64_extend8_s(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_WASM_I64_EXTEND8_S {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_WASM_I64_EXTEND8_S)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_WASM_I64_AND {
            break
        }
        _ = x.args[1]
        let x_1 = x.args[1]
        if x_1.op != OP_WASM_I64_CONST {
            break
        }
        let c = aux_int_to_int64(x_1.aux_int)
        if not (c >= 0 and c as int8 as int64 == c) {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_wasm_i64_le_u cmd/compile/internal/ssa.rewriteValueWasm_OpWasmI64LeU
function rewrite_value_wasm_op_wasm_i64_le_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if v_1.op != OP_WASM_I64_CONST or aux_int_to_int64(v_1.aux_int) != 0 {
            break
        }
        v.reset(OP_WASM_I64_EQZ)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_WASM_I64_CONST or aux_int_to_int64(v_0.aux_int) != 1 {
            break
        }
        let x = v_1
        v.reset(OP_WASM_I64_EQZ)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_EQZ, typ.bool)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_wasm_i64_load cmd/compile/internal/ssa.rewriteValueWasm_OpWasmI64Load
function rewrite_value_wasm_op_wasm_i64_load(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_WASM_I64_ADD_CONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not is_u32_bit(off + off2) {
            break
        }
        v.reset(OP_WASM_I64_LOAD)
        v.aux_int = int64_to_aux_int(off + off2)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_WASM_LOWERED_ADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym = aux_to_sym(v_0.aux)
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_SB or not (sym_is_ro(sym) and is_u32_bit(off + (off2 as int64))) {
            break
        }
        v.reset(OP_WASM_I64_CONST)
        v.aux_int = int64_to_aux_int(read64(sym, off + (off2 as int64), config.ctxt_field.arch.arch.byte_order) as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_wasm_i64_load16_s cmd/compile/internal/ssa.rewriteValueWasm_OpWasmI64Load16S
function rewrite_value_wasm_op_wasm_i64_load16_s(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_WASM_I64_ADD_CONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not is_u32_bit(off + off2) {
            break
        }
        v.reset(OP_WASM_I64_LOAD16_S)
        v.aux_int = int64_to_aux_int(off + off2)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_WASM_LOWERED_ADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym = aux_to_sym(v_0.aux)
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_SB or not (sym_is_ro(sym) and is_u32_bit(off + (off2 as int64))) {
            break
        }
        v.reset(OP_WASM_I64_CONST)
        v.aux_int = int64_to_aux_int(read16(sym, off + (off2 as int64), config.ctxt_field.arch.arch.byte_order) as int16 as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_wasm_i64_load16_u cmd/compile/internal/ssa.rewriteValueWasm_OpWasmI64Load16U
function rewrite_value_wasm_op_wasm_i64_load16_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_WASM_I64_ADD_CONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not is_u32_bit(off + off2) {
            break
        }
        v.reset(OP_WASM_I64_LOAD16_U)
        v.aux_int = int64_to_aux_int(off + off2)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_WASM_LOWERED_ADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym = aux_to_sym(v_0.aux)
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_SB or not (sym_is_ro(sym) and is_u32_bit(off + (off2 as int64))) {
            break
        }
        v.reset(OP_WASM_I64_CONST)
        v.aux_int = int64_to_aux_int(read16(sym, off + (off2 as int64), config.ctxt_field.arch.arch.byte_order) as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_wasm_i64_load32_s cmd/compile/internal/ssa.rewriteValueWasm_OpWasmI64Load32S
function rewrite_value_wasm_op_wasm_i64_load32_s(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_WASM_I64_ADD_CONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not is_u32_bit(off + off2) {
            break
        }
        v.reset(OP_WASM_I64_LOAD32_S)
        v.aux_int = int64_to_aux_int(off + off2)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_WASM_LOWERED_ADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym = aux_to_sym(v_0.aux)
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_SB or not (sym_is_ro(sym) and is_u32_bit(off + (off2 as int64))) {
            break
        }
        v.reset(OP_WASM_I64_CONST)
        v.aux_int = int64_to_aux_int(read32(sym, off + (off2 as int64), config.ctxt_field.arch.arch.byte_order) as int32 as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_wasm_i64_load32_u cmd/compile/internal/ssa.rewriteValueWasm_OpWasmI64Load32U
function rewrite_value_wasm_op_wasm_i64_load32_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_WASM_I64_ADD_CONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not is_u32_bit(off + off2) {
            break
        }
        v.reset(OP_WASM_I64_LOAD32_U)
        v.aux_int = int64_to_aux_int(off + off2)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_WASM_LOWERED_ADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym = aux_to_sym(v_0.aux)
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_SB or not (sym_is_ro(sym) and is_u32_bit(off + (off2 as int64))) {
            break
        }
        v.reset(OP_WASM_I64_CONST)
        v.aux_int = int64_to_aux_int(read32(sym, off + (off2 as int64), config.ctxt_field.arch.arch.byte_order) as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_wasm_i64_load8_s cmd/compile/internal/ssa.rewriteValueWasm_OpWasmI64Load8S
function rewrite_value_wasm_op_wasm_i64_load8_s(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_WASM_I64_ADD_CONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not is_u32_bit(off + off2) {
            break
        }
        v.reset(OP_WASM_I64_LOAD8_S)
        v.aux_int = int64_to_aux_int(off + off2)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_WASM_LOWERED_ADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym = aux_to_sym(v_0.aux)
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_SB or not (sym_is_ro(sym) and is_u32_bit(off + (off2 as int64))) {
            break
        }
        v.reset(OP_WASM_I64_CONST)
        v.aux_int = int64_to_aux_int(read8(sym, off + (off2 as int64)) as int8 as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_wasm_i64_load8_u cmd/compile/internal/ssa.rewriteValueWasm_OpWasmI64Load8U
function rewrite_value_wasm_op_wasm_i64_load8_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_WASM_I64_ADD_CONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not is_u32_bit(off + off2) {
            break
        }
        v.reset(OP_WASM_I64_LOAD8_U)
        v.aux_int = int64_to_aux_int(off + off2)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_WASM_LOWERED_ADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym = aux_to_sym(v_0.aux)
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_SB or not (sym_is_ro(sym) and is_u32_bit(off + (off2 as int64))) {
            break
        }
        v.reset(OP_WASM_I64_CONST)
        v.aux_int = int64_to_aux_int(read8(sym, off + (off2 as int64)) as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_wasm_i64_lt_u cmd/compile/internal/ssa.rewriteValueWasm_OpWasmI64LtU
function rewrite_value_wasm_op_wasm_i64_lt_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_WASM_I64_CONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let x = v_1
        v.reset(OP_WASM_I64_EQZ)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_EQZ, typ.bool)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_WASM_I64_CONST or aux_int_to_int64(v_1.aux_int) != 1 {
            break
        }
        v.reset(OP_WASM_I64_EQZ)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_wasm_i64_mul cmd/compile/internal/ssa.rewriteValueWasm_OpWasmI64Mul
function rewrite_value_wasm_op_wasm_i64_mul(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_WASM_I64_CONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        if v_1.op != OP_WASM_I64_CONST {
            break
        }
        let y = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_WASM_I64_CONST)
        v.aux_int = int64_to_aux_int(x * y)
        return true
    }
    loop {
        if v_1.op != OP_WASM_I64_CONST or aux_int_to_int64(v_1.aux_int) != 0 {
            break
        }
        v.reset(OP_WASM_I64_CONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_WASM_I64_CONST or aux_int_to_int64(v_1.aux_int) != 1 {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if v_0.op != OP_WASM_I64_CONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        let y = v_1
        if not (y.op != OP_WASM_I64_CONST) {
            break
        }
        v.reset(OP_WASM_I64_MUL)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(x)
        v.add_arg2(y, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_wasm_i64_ne cmd/compile/internal/ssa.rewriteValueWasm_OpWasmI64Ne
function rewrite_value_wasm_op_wasm_i64_ne(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_WASM_I64_CONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        if v_1.op != OP_WASM_I64_CONST {
            break
        }
        let y = aux_int_to_int64(v_1.aux_int)
        if not (x == y) {
            break
        }
        v.reset(OP_WASM_I64_CONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP_WASM_I64_CONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        if v_1.op != OP_WASM_I64_CONST {
            break
        }
        let y = aux_int_to_int64(v_1.aux_int)
        if not (x != y) {
            break
        }
        v.reset(OP_WASM_I64_CONST)
        v.aux_int = int64_to_aux_int(1)
        return true
    }
    loop {
        if v_0.op != OP_WASM_I64_CONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        let y = v_1
        if not (y.op != OP_WASM_I64_CONST) {
            break
        }
        v.reset(OP_WASM_I64_NE)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(x)
        v.add_arg2(y, v0)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_WASM_I64_CONST or aux_int_to_int64(v_1.aux_int) != 0 {
            break
        }
        v.reset(OP_WASM_I64_EQZ)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_EQZ, typ.bool)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_wasm_i64_or cmd/compile/internal/ssa.rewriteValueWasm_OpWasmI64Or
function rewrite_value_wasm_op_wasm_i64_or(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_WASM_I64_CONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        if v_1.op != OP_WASM_I64_CONST {
            break
        }
        let y = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_WASM_I64_CONST)
        v.aux_int = int64_to_aux_int(x | y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_WASM_I64_CONST or aux_int_to_int64(v_1.aux_int) != 0 {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if v_1.op != OP_WASM_I64_CONST or aux_int_to_int64(v_1.aux_int) != -1 {
            break
        }
        v.reset(OP_WASM_I64_CONST)
        v.aux_int = int64_to_aux_int(-1)
        return true
    }
    loop {
        if v_0.op != OP_WASM_I64_CONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        let y = v_1
        if not (y.op != OP_WASM_I64_CONST) {
            break
        }
        v.reset(OP_WASM_I64_OR)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(x)
        v.add_arg2(y, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_wasm_i64_shl cmd/compile/internal/ssa.rewriteValueWasm_OpWasmI64Shl
function rewrite_value_wasm_op_wasm_i64_shl(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_WASM_I64_CONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        if v_1.op != OP_WASM_I64_CONST {
            break
        }
        let y = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_WASM_I64_CONST)
        v.aux_int = int64_to_aux_int(x << (y as uint64))
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_wasm_i64_shr_s cmd/compile/internal/ssa.rewriteValueWasm_OpWasmI64ShrS
function rewrite_value_wasm_op_wasm_i64_shr_s(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_WASM_I64_CONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        if v_1.op != OP_WASM_I64_CONST {
            break
        }
        let y = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_WASM_I64_CONST)
        v.aux_int = int64_to_aux_int(x >> (y as uint64))
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_wasm_i64_shr_u cmd/compile/internal/ssa.rewriteValueWasm_OpWasmI64ShrU
function rewrite_value_wasm_op_wasm_i64_shr_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_WASM_I64_CONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        if v_1.op != OP_WASM_I64_CONST {
            break
        }
        let y = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_WASM_I64_CONST)
        v.aux_int = int64_to_aux_int(((x as uint64) >> (y as uint64)) as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_wasm_i64_store cmd/compile/internal/ssa.rewriteValueWasm_OpWasmI64Store
function rewrite_value_wasm_op_wasm_i64_store(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_WASM_I64_ADD_CONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not is_u32_bit(off + off2) {
            break
        }
        v.reset(OP_WASM_I64_STORE)
        v.aux_int = int64_to_aux_int(off + off2)
        v.add_arg3(ptr, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_wasm_i64_store16 cmd/compile/internal/ssa.rewriteValueWasm_OpWasmI64Store16
function rewrite_value_wasm_op_wasm_i64_store16(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_WASM_I64_ADD_CONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not is_u32_bit(off + off2) {
            break
        }
        v.reset(OP_WASM_I64_STORE16)
        v.aux_int = int64_to_aux_int(off + off2)
        v.add_arg3(ptr, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_wasm_i64_store32 cmd/compile/internal/ssa.rewriteValueWasm_OpWasmI64Store32
function rewrite_value_wasm_op_wasm_i64_store32(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_WASM_I64_ADD_CONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not is_u32_bit(off + off2) {
            break
        }
        v.reset(OP_WASM_I64_STORE32)
        v.aux_int = int64_to_aux_int(off + off2)
        v.add_arg3(ptr, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_wasm_i64_store8 cmd/compile/internal/ssa.rewriteValueWasm_OpWasmI64Store8
function rewrite_value_wasm_op_wasm_i64_store8(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_WASM_I64_ADD_CONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not is_u32_bit(off + off2) {
            break
        }
        v.reset(OP_WASM_I64_STORE8)
        v.aux_int = int64_to_aux_int(off + off2)
        v.add_arg3(ptr, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_wasm_i64_sub cmd/compile/internal/ssa.rewriteValueWasm_OpWasmI64Sub
function rewrite_value_wasm_op_wasm_i64_sub(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_WASM_I64_CONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        if v_1.op != OP_WASM_I64_CONST {
            break
        }
        let y = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_WASM_I64_CONST)
        v.aux_int = int64_to_aux_int(x - y)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_wasm_i64_xor cmd/compile/internal/ssa.rewriteValueWasm_OpWasmI64Xor
function rewrite_value_wasm_op_wasm_i64_xor(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_WASM_I64_CONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        if v_1.op != OP_WASM_I64_CONST {
            break
        }
        let y = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_WASM_I64_CONST)
        v.aux_int = int64_to_aux_int(x ^ y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_WASM_I64_CONST or aux_int_to_int64(v_1.aux_int) != 0 {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if v_0.op != OP_WASM_I64_CONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        let y = v_1
        if not (y.op != OP_WASM_I64_CONST) {
            break
        }
        v.reset(OP_WASM_I64_XOR)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(x)
        v.add_arg2(y, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_wasm_op_zero cmd/compile/internal/ssa.rewriteValueWasm_OpZero
function rewrite_value_wasm_op_zero(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if aux_int_to_int64(v.aux_int) != 0 {
            break
        }
        let mem = v_1
        v.copy_of(mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 1 {
            break
        }
        let destptr = v_0
        let mem = v_1
        v.reset(OP_WASM_I64_STORE8)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(0)
        v.add_arg3(destptr, v0, mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 2 {
            break
        }
        let destptr = v_0
        let mem = v_1
        v.reset(OP_WASM_I64_STORE16)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(0)
        v.add_arg3(destptr, v0, mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 4 {
            break
        }
        let destptr = v_0
        let mem = v_1
        v.reset(OP_WASM_I64_STORE32)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(0)
        v.add_arg3(destptr, v0, mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 8 {
            break
        }
        let destptr = v_0
        let mem = v_1
        v.reset(OP_WASM_I64_STORE)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(0)
        v.add_arg3(destptr, v0, mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 3 {
            break
        }
        let destptr = v_0
        let mem = v_1
        v.reset(OP_WASM_I64_STORE8)
        v.aux_int = int64_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I64_STORE16, types::type_mem)
        v1.add_arg3(destptr, v0, mem)
        v.add_arg3(destptr, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 5 {
            break
        }
        let destptr = v_0
        let mem = v_1
        v.reset(OP_WASM_I64_STORE8)
        v.aux_int = int64_to_aux_int(4)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I64_STORE32, types::type_mem)
        v1.add_arg3(destptr, v0, mem)
        v.add_arg3(destptr, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 6 {
            break
        }
        let destptr = v_0
        let mem = v_1
        v.reset(OP_WASM_I64_STORE16)
        v.aux_int = int64_to_aux_int(4)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I64_STORE32, types::type_mem)
        v1.add_arg3(destptr, v0, mem)
        v.add_arg3(destptr, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 7 {
            break
        }
        let destptr = v_0
        let mem = v_1
        v.reset(OP_WASM_I64_STORE32)
        v.aux_int = int64_to_aux_int(3)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I64_STORE32, types::type_mem)
        v1.add_arg3(destptr, v0, mem)
        v.add_arg3(destptr, v0, v1)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let destptr = v_0
        let mem = v_1
        if not (s % 8 != 0 and s > 8 and s < 32) {
            break
        }
        v.reset(OP_ZERO)
        v.aux_int = int64_to_aux_int(s - s % 8)
        let mutable v0 = b.new_value0(v.pos, OP_OFF_PTR, destptr.type)
        v0.aux_int = int64_to_aux_int(s % 8)
        v0.add_arg(destptr)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I64_STORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v2.aux_int = int64_to_aux_int(0)
        v1.add_arg3(destptr, v2, mem)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 16 {
            break
        }
        let destptr = v_0
        let mem = v_1
        v.reset(OP_WASM_I64_STORE)
        v.aux_int = int64_to_aux_int(8)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I64_STORE, types::type_mem)
        v1.add_arg3(destptr, v0, mem)
        v.add_arg3(destptr, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 24 {
            break
        }
        let destptr = v_0
        let mem = v_1
        v.reset(OP_WASM_I64_STORE)
        v.aux_int = int64_to_aux_int(16)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I64_STORE, types::type_mem)
        v1.aux_int = int64_to_aux_int(8)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_STORE, types::type_mem)
        v2.add_arg3(destptr, v0, mem)
        v1.add_arg3(destptr, v0, v2)
        v.add_arg3(destptr, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 32 {
            break
        }
        let destptr = v_0
        let mem = v_1
        v.reset(OP_WASM_I64_STORE)
        v.aux_int = int64_to_aux_int(24)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_WASM_I64_STORE, types::type_mem)
        v1.aux_int = int64_to_aux_int(16)
        let mutable v2 = b.new_value0(v.pos, OP_WASM_I64_STORE, types::type_mem)
        v2.aux_int = int64_to_aux_int(8)
        let mutable v3 = b.new_value0(v.pos, OP_WASM_I64_STORE, types::type_mem)
        v3.add_arg3(destptr, v0, mem)
        v2.add_arg3(destptr, v0, v3)
        v1.add_arg3(destptr, v0, v2)
        v.add_arg3(destptr, v0, v1)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let destptr = v_0
        let mem = v_1
        v.reset(OP_WASM_LOWERED_ZERO)
        v.aux_int = int64_to_aux_int(s)
        v.add_arg2(destptr, mem)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_zero_ext16to32 cmd/compile/internal/ssa.rewriteValueWasm_OpZeroExt16to32
function rewrite_value_wasm_op_zero_ext16to32(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if x.op != OP_WASM_I64_LOAD16_U {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        v.reset(OP_WASM_I64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(0xffff)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_zero_ext16to64 cmd/compile/internal/ssa.rewriteValueWasm_OpZeroExt16to64
function rewrite_value_wasm_op_zero_ext16to64(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if x.op != OP_WASM_I64_LOAD16_U {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        v.reset(OP_WASM_I64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(0xffff)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_zero_ext32to64 cmd/compile/internal/ssa.rewriteValueWasm_OpZeroExt32to64
function rewrite_value_wasm_op_zero_ext32to64(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if x.op != OP_WASM_I64_LOAD32_U {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        v.reset(OP_WASM_I64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(0xffffffff)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_zero_ext8to16 cmd/compile/internal/ssa.rewriteValueWasm_OpZeroExt8to16
function rewrite_value_wasm_op_zero_ext8to16(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if x.op != OP_WASM_I64_LOAD8_U {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        v.reset(OP_WASM_I64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(0xff)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_zero_ext8to32 cmd/compile/internal/ssa.rewriteValueWasm_OpZeroExt8to32
function rewrite_value_wasm_op_zero_ext8to32(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if x.op != OP_WASM_I64_LOAD8_U {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        v.reset(OP_WASM_I64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(0xff)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_zero_ext8to64 cmd/compile/internal/ssa.rewriteValueWasm_OpZeroExt8to64
function rewrite_value_wasm_op_zero_ext8to64(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if x.op != OP_WASM_I64_LOAD8_U {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        v.reset(OP_WASM_I64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_WASM_I64_CONST, typ.int64)
        v0.aux_int = int64_to_aux_int(0xff)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_wasm_op_zero_simd cmd/compile/internal/ssa.rewriteValueWasm_OpZeroSIMD
function rewrite_value_wasm_op_zero_simd(mutable v: &Value) -> boolean {
    loop {
        let t = v.type
        v.reset(OP_WASM_V128_ZERO)
        v.type = t
        return true
    }
}

//go:linkname rewrite_block_wasm cmd/compile/internal/ssa.rewriteBlockWasm
function rewrite_block_wasm(b: &Block) -> boolean {
    return false
}
