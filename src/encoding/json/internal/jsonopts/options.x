// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/internal/jsonopts/options.go
module jsonopts

import encoding.json.internal
import encoding.json.internal.jsonflags

// Options is the common options type shared across json packages.
export interface Options {
    function json_options(_: internal::NotForPublicUse)
}

// ExperimentalFormatTagSupporter is a special option method that allows
// [github.com/go-json-experiment/json.ExperimentalSupportFormatTag]
// to enable experimental `format` tag functionality at runtime.
interface ExperimentalFormatTagSupporter {
    function experimental_support_format_tag() -> boolean
}

// Struct is the combination of all options in struct form.
// This is efficient to pass down the call stack and to query.
export struct Struct {
    export flags: jsonflags::Flags,
    export coder_values: CoderValues,
    export arshal_values: ArshalValues,
}

export struct CoderValues {
    export indent: string,
    export indent_prefix: string,
    export byte_limit: int64,
    export depth_limit: integer,
}

export struct ArshalValues {
    export marshalers: any,
    export unmarshalers: any,
    export format: string,
}

// default_options_v2 is the set of all options that define default v2 behavior.
export let default_options_v2 = Struct { flags: jsonflags::Flags { presence: jsonflags::DEFAULT_V1_FLAGS as uint64, values: 0 as uint64 } }

// default_options_v1 is the set of all options that define default v1 behavior.
export let default_options_v1 = Struct { flags: jsonflags::Flags { presence: jsonflags::DEFAULT_V1_FLAGS as uint64, values: jsonflags::DEFAULT_V1_FLAGS as uint64 } }

export function (&Struct).json_options(_: internal::NotForPublicUse) {
}

// get_unknown_option is injected by the "json" package to handle Options
// declared in that package so that "jsonopts" can handle them.
export let get_unknown_option = function(_: Struct, _: Options) -> (any, boolean) {
    panic("unknown option")
}

export function get_option<T>(opts: Options, setter: (T) -> Options) -> (T, boolean) {
    let (mutable struct_opts, ok) = try_as<&Struct>(opts)
    if not ok {
        let mutable struct_opts2 = Struct {}
        struct_opts2.join(opts)
        struct_opts = &struct_opts2
    }
    let zero: T = T::zero()
    {
        let opt = setter(zero)
        when opt is {
            jsonflags::Bools as opt => {
                let v = struct_opts.flags.get(opt)
                let ok = struct_opts.flags.has(opt)
                if not ok and opt == jsonflags::STRINGIFY_NUMBERS and struct_opts.flags.get(jsonflags::STRING_TAG) {
                    return (assert_as<T>(true as any), true)
                }
                return (assert_as<T>(v as any), ok)
            }
            ExperimentalFormatTagSupporter => {
                let v = struct_opts.flags.get(jsonflags::FORMAT_TAG_SUPPORTED)
                let ok = struct_opts.flags.has(jsonflags::FORMAT_TAG_SUPPORTED)
                return (assert_as<T>(v as any), ok)
            }
            Indent => {
                if not struct_opts.flags.has(jsonflags::INDENT) {
                    return (zero, false)
                }
                return (assert_as<T>(struct_opts.coder_values.indent as any), true)
            }
            IndentPrefix => {
                if not struct_opts.flags.has(jsonflags::INDENT_PREFIX) {
                    return (zero, false)
                }
                return (assert_as<T>(struct_opts.coder_values.indent_prefix as any), true)
            }
            ByteLimit => {
                if not struct_opts.flags.has(jsonflags::BYTE_LIMIT) {
                    return (zero, false)
                }
                return (assert_as<T>(struct_opts.coder_values.byte_limit as any), true)
            }
            DepthLimit => {
                if not struct_opts.flags.has(jsonflags::DEPTH_LIMIT) {
                    return (zero, false)
                }
                return (assert_as<T>(struct_opts.coder_values.depth_limit as any), true)
            }
            _ => {
                let (v, ok) = get_unknown_option(*struct_opts, opt)
                return (assert_as<T>(v), ok)
            }
        }
    }
}

// join_unknown_option is injected by the "json" package to handle Options
// declared in that package so that "jsonopts" can handle them.
export let join_unknown_option = function(_: Struct, _: Options) -> Struct {
    panic("unknown option")
}

export function (mutable dst: &Struct).join(srcs: [Options]...) {
    for src in srcs {
        {
            let src = src
            when src is {
                nil => {
                    continue
                }
                jsonflags::Bools as src => {
                    dst.flags.set(src)
                }
                ExperimentalFormatTagSupporter as src => {
                    if src.experimental_support_format_tag() {
                        dst.flags.set(jsonflags::FORMAT_TAG_SUPPORTED | 1)
                    } else {
                        dst.flags.set(jsonflags::FORMAT_TAG_SUPPORTED | 0)
                    }
                }
                Indent as src => {
                    dst.flags.set(jsonflags::MULTILINE | jsonflags::INDENT | 1)
                    dst.coder_values.indent = src as string
                }
                IndentPrefix as src => {
                    dst.flags.set(jsonflags::MULTILINE | jsonflags::INDENT_PREFIX | 1)
                    dst.coder_values.indent_prefix = src as string
                }
                ByteLimit as src => {
                    dst.flags.set(jsonflags::BYTE_LIMIT | 1)
                    dst.coder_values.byte_limit = src as int64
                }
                DepthLimit as src => {
                    dst.flags.set(jsonflags::DEPTH_LIMIT | 1)
                    dst.coder_values.depth_limit = src as integer
                }
                &Struct as src => {
                    dst.flags.join(src.flags)
                    if src.flags.has(jsonflags::NON_BOOLEAN_FLAGS) {
                        if src.flags.has(jsonflags::INDENT) {
                            dst.coder_values.indent = src.coder_values.indent
                        }
                        if src.flags.has(jsonflags::INDENT_PREFIX) {
                            dst.coder_values.indent_prefix = src.coder_values.indent_prefix
                        }
                        if src.flags.has(jsonflags::BYTE_LIMIT) {
                            dst.coder_values.byte_limit = src.coder_values.byte_limit
                        }
                        if src.flags.has(jsonflags::DEPTH_LIMIT) {
                            dst.coder_values.depth_limit = src.coder_values.depth_limit
                        }
                        if src.flags.has(jsonflags::MARSHALERS) {
                            dst.arshal_values.marshalers = src.arshal_values.marshalers
                        }
                        if src.flags.has(jsonflags::UNMARSHALERS) {
                            dst.arshal_values.unmarshalers = src.arshal_values.unmarshalers
                        }
                        if src.flags.has(jsonflags::FORMAT_TAG) {
                            dst.arshal_values.format = src.arshal_values.format
                        }
                    }
                }
                _ => {
                    *dst = join_unknown_option(*dst, src)
                }
            }
        }
    }
}

// Struct.initialize_multiline sets default options implied by Multiline.
export function (mutable s: &Struct).initialize_multiline() {
    if not s.flags.has(jsonflags::SPACE_AFTER_COLON) {
        s.flags.set(jsonflags::SPACE_AFTER_COLON | 1)
    }
    if not s.flags.has(jsonflags::SPACE_AFTER_COMMA) {
        s.flags.set(jsonflags::SPACE_AFTER_COMMA | 0)
    }
    if not s.flags.has(jsonflags::INDENT) {
        s.flags.set(jsonflags::INDENT | 1)
        s.coder_values.indent = "\t"
    }
}

// changed_whitespace reports whether whitespace values have changed.
export function changed_whitespace(s1: Struct, s2: Struct) -> boolean {
    return s1.flags.get(jsonflags::MULTILINE) != s2.flags.get(jsonflags::MULTILINE) or s1.flags.get(jsonflags::SPACE_AFTER_COLON) != s2.flags.get(jsonflags::SPACE_AFTER_COLON) or s1.flags.get(jsonflags::SPACE_AFTER_COMMA) != s2.flags.get(jsonflags::SPACE_AFTER_COMMA) or (s2.flags.get(jsonflags::MULTILINE) and (s1.coder_values.indent != s2.coder_values.indent or s1.coder_values.indent_prefix != s2.coder_values.indent_prefix))
}

export type Indent = string

export type IndentPrefix = string

export type ByteLimit = int64

export type DepthLimit = integer

export function (Indent).json_options(_: internal::NotForPublicUse) {
}

export function (IndentPrefix).json_options(_: internal::NotForPublicUse) {
}

export function (ByteLimit).json_options(_: internal::NotForPublicUse) {
}

export function (DepthLimit).json_options(_: internal::NotForPublicUse) {
}
