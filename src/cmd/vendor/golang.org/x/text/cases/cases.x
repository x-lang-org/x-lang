// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:generate go run gen.go gen_trieval.go
// Package cases provides general and language-specific case mappers.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/text/cases/cases.go
module cases

import "golang.org/x/text/language"
import "golang.org/x/text/transform"

// A Caser transforms given input to a certain case. It implements
// transform.Transformer.
// A Caser may be stateful and should therefore not be shared between
// tasks.
export struct Caser {
    t: transform::SpanningTransformer,
}

// Caser.bytes returns a new byte slice with the result of converting b to the case
// form implemented by c.
export function (c: Caser).bytes(mutable b: [byte]) -> [byte] {
    (b, _, _) = transform::bytes(c.t, b)
    return b
}

// Caser.string returns a string with the result of transforming s to the case form
// implemented by c.
export function (c: Caser).string(mutable s: string) -> string {
    (s, _, _) = transform::string_val(c.t, s)
    return s
}

// Caser.reset resets the Caser to be reused for new input after a previous call to
// Transform.
export function (c: Caser).reset() {
    c.t.reset()
}

// Caser.transform implements the transform.Transformer interface and transforms the
// given input to the case form implemented by c.
export function (c: Caser).transform(dst: [byte], src: [byte], at_eof: boolean) -> (integer, integer, Error) {
    return c.t.transform(dst, src, at_eof)
}

// Caser.span implements the transform.SpanningTransformer interface.
export function (c: Caser).span(src: [byte], at_eof: boolean) -> (integer, Error) {
    return c.t.span(src, at_eof)
}

// upper returns a Caser for language-specific uppercasing.
export function upper(t: language::Tag, opts: [Option]...) -> Caser {
    return Caser { t: make_upper(t, get_opts(opts...)) }
}

// lower returns a Caser for language-specific lowercasing.
export function lower(t: language::Tag, opts: [Option]...) -> Caser {
    return Caser { t: make_lower(t, get_opts(opts...)) }
}

// title returns a Caser for language-specific title casing. It uses an
// approximation of the default Unicode Word Break algorithm.
export function title(t: language::Tag, opts: [Option]...) -> Caser {
    return Caser { t: make_title(t, get_opts(opts...)) }
}

// fold returns a Caser that implements Unicode case folding. The returned Caser
// is stateless and safe to use concurrently by multiple tasks.
// Case folding does not normalize the input and may not preserve a normal form.
// Use the collate or search package for more convenient and linguistically
// sound comparisons. Use golang.org/x/text/secure/precis for string comparisons
// where security aspects are a concern.
export function fold(opts: [Option]...) -> Caser {
    return Caser { t: make_fold(get_opts(opts...)) }
}

// An Option is used to modify the behavior of a Caser.
export type Option = (Options) -> Options

// no_lower disables the lowercasing of non-leading letters for a title
// caser.
export let no_lower: Option = no_lower_inner

// compact omits mappings in case folding for characters that would grow the
// input. (Unimplemented.)
export let compact: Option = compact_inner

struct Options {
    no_lower: boolean,
    simple: boolean,
    ignore_final_sigma: boolean,
}

function get_opts(o: [Option]...) -> Options {
    let mutable res = Options {}
    for f in o {
        res = f(res)
    }
    return res
}

function no_lower_inner(mutable o: Options) -> Options {
    o.no_lower = true
    return o
}

function compact_inner(mutable o: Options) -> Options {
    o.simple = true
    return o
}

// handle_final_sigma specifies whether the special handling of Greek final sigma
// should be enabled. Unicode prescribes handling the Greek final sigma for all
// locales, but standards like IDNA and PRECIS override this default.
export function handle_final_sigma(enable: boolean) -> Option {
    if enable {
        return handle_final_sigma_inner
    }
    return ignore_final_sigma
}

function ignore_final_sigma(mutable o: Options) -> Options {
    o.ignore_final_sigma = true
    return o
}

function handle_final_sigma_inner(mutable o: Options) -> Options {
    o.ignore_final_sigma = false
    return o
}
