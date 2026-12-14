// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/inline/inlheur/function_properties.go
module inlheur

// FuncProps describes a set of function or method properties that may
// be useful for inlining heuristics. Here 'Flags' are properties that
// we think apply to the entire function; 'RecvrParamFlags' are
// properties of specific function params (or the receiver), and
// 'ResultFlags' are things properties we think will apply to values
// of specific results. Note that 'ParamFlags' includes and entry for
// the receiver if applicable, and does include etries for blank
// params; for a function such as "func foo(_ int, b byte, _ float32)"
// the length of ParamFlags will be 3.
export struct FuncProps {
    export flags: FuncPropBits,
    export param_flags: [ParamPropBits],
    export result_flags: [ResultPropBits],
}

export type FuncPropBits = uint32

// Function always panics or invokes os.Exit() or a func that does
// likewise.
export const FUNC_PROP_NEVER_RETURNS: FuncPropBits = 1

export type ParamPropBits = uint32

// No info about this param
export const PARAM_NO_INFO: ParamPropBits = 0

// Parameter value feeds unmodified into a top-level interface
// call (this assumes the parameter is of interface type).
export const PARAM_FEEDS_INTERFACE_METHOD_CALL: ParamPropBits = 2

// Parameter value feeds unmodified into an interface call that
// may be conditional/nested and not always executed (this assumes
// the parameter is of interface type).
export const PARAM_MAY_FEED_INTERFACE_METHOD_CALL: ParamPropBits = 4

// Parameter value feeds unmodified into a top level indirect
// function call (assumes parameter is of function type).
export const PARAM_FEEDS_INDIRECT_CALL: ParamPropBits = 8

// Parameter value feeds unmodified into an indirect function call
// that is conditional/nested (not guaranteed to execute). Assumes
// parameter is of function type.
export const PARAM_MAY_FEED_INDIRECT_CALL: ParamPropBits = 16

// Parameter value feeds unmodified into a top level "switch"
// statement or "if" statement simple expressions (see more on
// "simple" expression classification below).
export const PARAM_FEEDS_IF_OR_SWITCH: ParamPropBits = 32

// Parameter value feeds unmodified into a "switch" or "if"
// statement simple expressions (see more on "simple" expression
// classification below), where the if/switch is
// conditional/nested.
export const PARAM_MAY_FEED_IF_OR_SWITCH: ParamPropBits = 64

export type ResultPropBits = uint32

// No info about this result
export const RESULT_NO_INFO: ResultPropBits = 0

// This result always contains allocated memory.
export const RESULT_IS_ALLOCATED_MEM: ResultPropBits = 2

// This result is always a single concrete type that is
// implicitly converted to interface.
export const RESULT_IS_CONCRETE_TYPE_CONVERTED_TO_INTERFACE: ResultPropBits = 4

// Result is always the same non-composite compile time constant.
export const RESULT_ALWAYS_SAME_CONSTANT: ResultPropBits = 8

// Result is always the same function or closure.
export const RESULT_ALWAYS_SAME_FUNC: ResultPropBits = 16

// Result is always the same (potentially) inlinable function or closure.
export const RESULT_ALWAYS_SAME_INLINABLE_FUNC: ResultPropBits = 32
