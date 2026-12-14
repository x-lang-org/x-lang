// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2
// jsonflags implements all the optional boolean flags.
// These flags are shared across both "json", "jsontext", and "jsonopts".

// Translated from go1.27.5 src/encoding/json/internal/jsonflags/flags.go
module jsonflags

import encoding.json.internal

// Bools represents zero or more boolean flags, all set to true or false.
// The least-significant bit is the boolean value of all flags in the set.
// The remaining bits identify which particular flags.
// In common usage, this is OR'd with 0 or 1. For example:
// - (AllowInvalidUTF8 | 0) means "AllowInvalidUTF8 is false"
// - (Multiline | Indent | 1) means "Multiline and Indent are true"
export type Bools = uint64

export function (Bools).json_options(_: internal::NotForPublicUse) {
}

// ALL_FLAGS is the set of all flags.
export const ALL_FLAGS = ALL_CODER_FLAGS | ALL_ARSHAL_V2_FLAGS | ALL_ARSHAL_V1_FLAGS

// ALL_CODER_FLAGS is the set of all encoder/decoder flags.
export const ALL_CODER_FLAGS = MAX_CODER_FLAG - 1 - INIT_FLAG

// ALL_ARSHAL_V2_FLAGS is the set of all v2 marshal/unmarshal flags.
export const ALL_ARSHAL_V2_FLAGS = MAX_ARSHAL_V2_FLAG - 1 - (MAX_CODER_FLAG - 1)

// ALL_ARSHAL_V1_FLAGS is the set of all v1 marshal/unmarshal flags.
export const ALL_ARSHAL_V1_FLAGS = MAX_ARSHAL_V1_FLAG - 1 - (MAX_ARSHAL_V2_FLAG - 1)

// NON_BOOLEAN_FLAGS is the set of non-boolean flags,
// where the value is some other concrete Go type.
// The value of the flag is stored within jsonopts.Struct.
export const NON_BOOLEAN_FLAGS = 0 | INDENT | INDENT_PREFIX | BYTE_LIMIT | DEPTH_LIMIT | MARSHALERS | UNMARSHALERS | FORMAT_TAG

// DEFAULT_V1_FLAGS is the set of boolean flags that default to true under
// v1 semantics. None of the non-boolean flags differ between v1 and v2.
export const DEFAULT_V1_FLAGS = 0 | ALLOW_DUPLICATE_NAMES | ALLOW_INVALID_UTF8 | ESCAPE_FOR_HTML | ESCAPE_FOR_JS | PRESERVE_RAW_STRINGS | DETERMINISTIC | FORMAT_NIL_MAP_AS_NULL | FORMAT_NIL_SLICE_AS_NULL | MATCH_CASE_INSENSITIVE_NAMES | CALL_METHODS_WITH_LEGACY_SEMANTICS | FORMAT_BYTE_ARRAY_AS_ARRAY | FORMAT_BYTES_WITH_LEGACY_SEMANTICS | FORMAT_DURATION_AS_NANO | MATCH_CASE_SENSITIVE_DELIMITER | MERGE_WITH_LEGACY_SEMANTICS | OMIT_EMPTY_WITH_LEGACY_SEMANTICS | PARSE_BYTES_WITH_LOOSE_RFC4648 | PARSE_TIME_WITH_LOOSE_RFC3339 | REPORT_ERRORS_WITH_LEGACY_SEMANTICS | STRINGIFY_WITH_LEGACY_SEMANTICS | UNMARSHAL_ARRAY_FROM_ANY_LENGTH

// ANY_WHITESPACE reports whether the encoded output might have any whitespace.
export const ANY_WHITESPACE = MULTILINE | SPACE_AFTER_COLON | SPACE_AFTER_COMMA

// WHITESPACE_FLAGS is the set of flags related to whitespace formatting.
// In contrast to AnyWhitespace, this includes Indent and IndentPrefix
// as those settings take no effect if Multiline is false.
export const WHITESPACE_FLAGS = ANY_WHITESPACE | INDENT | INDENT_PREFIX

// ANY_ESCAPE is the set of flags related to escaping in a JSON string.
export const ANY_ESCAPE = ESCAPE_FOR_HTML | ESCAPE_FOR_JS

// CANONICALIZE_NUMBERS is the set of flags related to raw number canonicalization.
export const CANONICALIZE_NUMBERS = CANONICALIZE_RAW_INTS | CANONICALIZE_RAW_FLOATS

// TAG_FLAGS is the set of flags related to the presence of struct field tags.
// Tags have non-recursive effects, where the tag only applies to
// the top-level of the field value itself.
// Whenever descending into a JSON object or array, these flags are cleared.
export const TAG_FLAGS = STRING_TAG | FORMAT_TAG

const INIT_FLAG: Bools = 1

export const ALLOW_DUPLICATE_NAMES: Bools = 2

export const ALLOW_INVALID_UTF8: Bools = 4

export const WITHIN_ARSHAL_CALL: Bools = 8

export const OMIT_TOP_LEVEL_NEWLINE: Bools = 16

export const PRESERVE_RAW_STRINGS: Bools = 32

export const CANONICALIZE_RAW_INTS: Bools = 64

export const CANONICALIZE_RAW_FLOATS: Bools = 128

export const REORDER_RAW_OBJECTS: Bools = 256

export const ESCAPE_FOR_HTML: Bools = 512

export const ESCAPE_FOR_JS: Bools = 1024

export const MULTILINE: Bools = 2048

export const SPACE_AFTER_COLON: Bools = 4096

export const SPACE_AFTER_COMMA: Bools = 8192

export const INDENT: Bools = 16384

export const INDENT_PREFIX: Bools = 32768

export const BYTE_LIMIT: Bools = 65536

export const DEPTH_LIMIT: Bools = 131072

const MAX_CODER_FLAG: Bools = 262144

export const STRINGIFY_NUMBERS: Bools = 262144

export const DETERMINISTIC: Bools = 524288

export const FORMAT_NIL_MAP_AS_NULL: Bools = 1048576

export const FORMAT_NIL_SLICE_AS_NULL: Bools = 2097152

export const OMIT_ZERO_STRUCT_FIELDS: Bools = 4194304

export const MATCH_CASE_INSENSITIVE_NAMES: Bools = 8388608

export const REJECT_UNKNOWN_MEMBERS: Bools = 16777216

export const MARSHALERS: Bools = 33554432

export const UNMARSHALERS: Bools = 67108864

export const STRING_TAG: Bools = 134217728

export const FORMAT_TAG: Bools = 268435456

export const FORMAT_TAG_SUPPORTED: Bools = 536870912

const MAX_ARSHAL_V2_FLAG: Bools = 1073741824

export const CALL_METHODS_WITH_LEGACY_SEMANTICS: Bools = 1073741824

export const FORMAT_BYTE_ARRAY_AS_ARRAY: Bools = 2147483648

export const FORMAT_BYTES_WITH_LEGACY_SEMANTICS: Bools = 4294967296

export const FORMAT_DURATION_AS_NANO: Bools = 8589934592

export const MATCH_CASE_SENSITIVE_DELIMITER: Bools = 17179869184

export const MERGE_WITH_LEGACY_SEMANTICS: Bools = 34359738368

export const OMIT_EMPTY_WITH_LEGACY_SEMANTICS: Bools = 68719476736

export const PARSE_BYTES_WITH_LOOSE_RFC4648: Bools = 137438953472

export const PARSE_TIME_WITH_LOOSE_RFC3339: Bools = 274877906944

export const REPORT_ERRORS_WITH_LEGACY_SEMANTICS: Bools = 549755813888

export const STRINGIFY_WITH_LEGACY_SEMANTICS: Bools = 1099511627776

export const UNMARSHAL_ANY_WITH_RAW_NUMBER: Bools = 2199023255552

export const UNMARSHAL_ARRAY_FROM_ANY_LENGTH: Bools = 4398046511104

const MAX_ARSHAL_V1_FLAG: Bools = 8796093022208

// BITS_USED is the number of bits used in the 64-bit boolean flags
const BITS_USED = 43

// Flags is a set of boolean flags.
// If the presence bit is zero, then the value bit must also be zero.
// The least-significant bit of both fields is always zero.
// Unlike Bools, which can represent a set of bools that are all true or false,
// Flags represents a set of bools, each individually may be true or false.
export struct Flags {
    export presence: uint64,
    export values: uint64,
}

// Flags.join joins two sets of flags such that the latter takes precedence.
export function (mutable dst: &Flags).join(src: Flags) {
    dst.presence |= src.presence
    dst.values &= ~src.presence
    dst.values |= src.values
}

// Flags.set sets both the presence and value for the provided bool (or set of bools).
export function (mutable fs: &Flags).set(f: Bools) {
    let id = (f as uint64) & ~(1 as uint64 as uint64)
    fs.presence |= id
    fs.values &= ~id
    fs.values |= ((f & 1) as uint64) * id
}

// Flags.get reports whether the bool (or any of the bools) is true.
// This is generally only used with a singular bool.
// The value bit of f (i.e., the LSB) is ignored.
export function (fs: Flags).get(f: Bools) -> boolean {
    return fs.values & (f as uint64) > 0
}

// Flags.has reports whether the bool (or any of the bools) is set.
// The value bit of f (i.e., the LSB) is ignored.
export function (fs: Flags).has(f: Bools) -> boolean {
    return fs.presence & (f as uint64) > 0
}

// Flags.clear clears both the presence and value for the provided bool or bools.
// The value bit of f (i.e., the LSB) is ignored.
export function (mutable fs: &Flags).clear(f: Bools) {
    let mask = (~f) as uint64
    fs.presence &= mask
    fs.values &= mask
}
