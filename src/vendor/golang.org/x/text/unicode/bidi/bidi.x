// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:generate go run gen.go gen_trieval.go gen_ranges.go
// Package bidi contains functionality for bidirectional text support.
//
// See https://www.unicode.org/reports/tr9.
//
// NOTE: UNDER CONSTRUCTION. This API may change in backwards incompatible ways
// and without notice.

// Translated from go1.27.5 src/vendor/golang.org/x/text/unicode/bidi/bidi.go
module bidi

import bytes

// A Direction indicates the overall flow of text.
export type Direction = integer

// LEFT_TO_RIGHT indicates the text contains no right-to-left characters and
// that either there are some left-to-right characters or the option
// DefaultDirection(LeftToRight) was passed.
export const LEFT_TO_RIGHT: Direction = 0

// RIGHT_TO_LEFT indicates the text contains no left-to-right characters and
// that either there are some right-to-left characters or the option
// DefaultDirection(RightToLeft) was passed.
export const RIGHT_TO_LEFT: Direction = 1

// MIXED indicates text contains both left-to-right and right-to-left
// characters.
export const MIXED: Direction = 2

// NEUTRAL means that text contains no left-to-right and right-to-left
// characters and that no default direction has been set.
export const NEUTRAL: Direction = 3

struct Options {
    default_direction: Direction,
}

// An Option is an option for Bidi processing.
export type Option = (&Options) -> unit

// default_direction sets the default direction for a Paragraph. The direction is
// overridden if the text contains directional characters.
export function default_direction(d: Direction) -> Option {
    return function(mutable opts: &Options) {
        opts.default_direction = d
    }
}

// A Paragraph holds a single Paragraph for Bidi processing.
export struct Paragraph {
    p: [byte],
    o: Ordering,
    opts: [Option],
    types: [Class],
    pair_types: [BracketType],
    pair_values: [character],
    runes: [character],
    options: Options,
}

// Initialize the p.pairTypes, p.pairValues and p.types from the input previously
// set by p.SetBytes() or p.SetString(). Also limit the input up to (and including) a paragraph
// separator (bidi class B).
// The function p.Order() needs these values to be set, so this preparation could be postponed.
// But since the SetBytes and SetStrings functions return the length of the input up to the paragraph
// separator, the whole input needs to be processed anyway and should not be done twice.
// The function has the same return values as SetBytes() / SetString()
function (mutable p: &Paragraph).prepare_input() -> (integer, Error) {
    p.runes = bytes::runes(p.p)
    let mutable bytecount = 0
    p.pair_types = nil
    p.pair_values = nil
    p.types = nil
    for r in p.runes {
        let (props, i) = lookup_rune(r)
        bytecount += i
        let cls = props.class()
        if cls == B {
            return (bytecount, nil)
        }
        p.types = p.types.appending(cls)
        if props.is_opening_bracket() {
            p.pair_types = p.pair_types.appending(BP_OPEN)
            p.pair_values = p.pair_values.appending(r)
        } else if props.is_bracket() {
            p.pair_types = p.pair_types.appending(BP_CLOSE)
            p.pair_values = p.pair_values.appending(r)
        } else {
            p.pair_types = p.pair_types.appending(BP_NONE)
            p.pair_values = p.pair_values.appending(0)
        }
    }
    return (bytecount, nil)
}

// Paragraph.set_bytes configures p for the given paragraph text. It replaces text
// previously set by SetBytes or SetString. If b contains a paragraph separator
// it will only process the first paragraph and report the number of bytes
// consumed from b including this separator. Error may be non-nil if options are
// given.
export function (mutable p: &Paragraph).set_bytes(b: [byte], opts: [Option]...) -> (integer, Error) {
    p.p = b
    p.opts = opts
    return p.prepare_input()
}

// Paragraph.set_string configures s for the given paragraph text. It replaces text
// previously set by SetBytes or SetString. If s contains a paragraph separator
// it will only process the first paragraph and report the number of bytes
// consumed from s including this separator. Error may be non-nil if options are
// given.
export function (mutable p: &Paragraph).set_string(s: string, opts: [Option]...) -> (integer, Error) {
    p.p = s as [byte]
    p.opts = opts
    return p.prepare_input()
}

// Paragraph.is_left_to_right reports whether the principle direction of rendering for this
// paragraphs is left-to-right. If this returns false, the principle direction
// of rendering is right-to-left.
export function (mutable p: &Paragraph).is_left_to_right() -> boolean {
    return p.direction() == LEFT_TO_RIGHT
}

// Paragraph.direction returns the direction of the text of this paragraph.
// The direction may be LeftToRight, RightToLeft, Mixed, or Neutral.
export function (mutable p: &Paragraph).direction() -> Direction {
    return p.o.direction()
}

// Paragraph.run_at reports the Run at the given position of the input text.
// This method can be used for computing line breaks on paragraphs.
export function (mutable p: &Paragraph).run_at(pos: integer) -> Run {
    let mutable c = 0
    let mutable run_number = 0
    for (i, r) in p.o.runes {
        c += r.length()
        if pos < c {
            run_number = i
        }
    }
    return p.o.run(run_number)
}

function calculate_ordering(levels: [Level], runes: [character]) -> Ordering {
    let mutable cur_dir: Direction = 0
    let mutable prev_dir = NEUTRAL
    let mutable prev_i = 0
    let mutable o = Ordering {}
    for (i, lvl) in levels {
        if lvl % 2 == 0 {
            cur_dir = LEFT_TO_RIGHT
        } else {
            cur_dir = RIGHT_TO_LEFT
        }
        if cur_dir != prev_dir {
            if i > 0 {
                o.runes = o.runes.appending(runes[prev_i..<i])
                o.directions = o.directions.appending(prev_dir)
                o.startpos = o.startpos.appending(prev_i)
            }
            prev_i = i
            prev_dir = cur_dir
        }
    }
    o.runes = o.runes.appending(runes[prev_i..])
    o.directions = o.directions.appending(prev_dir)
    o.startpos = o.startpos.appending(prev_i)
    return o
}

// Paragraph.order computes the visual ordering of all the runs in a Paragraph.
export function (mutable p: &Paragraph).order() -> (Ordering, Error) {
    if p.types.length() == 0 {
        return (Ordering {}, nil)
    }
    for fn in p.opts {
        fn(&p.options)
    }
    let mutable lvl = (-1) as Level
    if p.options.default_direction == RIGHT_TO_LEFT {
        lvl = 1
    }
    let (mutable para, err) = new_paragraph(p.types, p.pair_types, p.pair_values, lvl)
    if err != nil {
        return (Ordering {}, err)
    }
    let levels = para.get_levels([p.types.length()])
    p.o = calculate_ordering(levels, p.runes)
    return (p.o, nil)
}

// Paragraph.line computes the visual ordering of runs for a single line starting and
// ending at the given positions in the original text.
export function (p: &Paragraph).line(start: integer, end: integer) -> (Ordering, Error) {
    let line_types = p.types[start..<end]
    let (mutable para, err) = new_paragraph(line_types, p.pair_types[start..<end], p.pair_values[start..<end], -1)
    if err != nil {
        return (Ordering {}, err)
    }
    let levels = para.get_levels([line_types.length()])
    let o = calculate_ordering(levels, p.runes[start..<end])
    return (o, nil)
}

// An Ordering holds the computed visual order of runs of a Paragraph. Calling
// SetBytes or SetString on the originating Paragraph invalidates an Ordering.
// The methods of an Ordering should only be called by one task at a time.
export struct Ordering {
    runes: [[character]],
    directions: [Direction],
    startpos: [integer],
}

// Ordering.direction reports the directionality of the runs.
// The direction may be LeftToRight, RightToLeft, Mixed, or Neutral.
export function (o: &Ordering).direction() -> Direction {
    return o.directions[0]
}

// Ordering.num_runs returns the number of runs.
export function (o: &Ordering).num_runs() -> integer {
    return o.runes.length()
}

// Ordering.run returns the ith run within the ordering.
export function (o: &Ordering).run(i: integer) -> Run {
    let r = Run { runes: o.runes[i], direction_field: o.directions[i], startpos: o.startpos[i] }
    return r
}

// A Run is a continuous sequence of characters of a single direction.
export struct Run {
    runes: [character],
    direction_field: Direction,
    startpos: integer,
}

// Run.string returns the text of the run in its original order.
export function (r: &Run).string() -> string {
    return r.runes as string
}

// Run.bytes returns the text of the run in its original order.
export function (mutable r: &Run).bytes() -> [byte] {
    return r.string() as [byte]
}

// Run.direction reports the direction of the run.
export function (r: &Run).direction() -> Direction {
    return r.direction_field
}

// Run.pos returns the position of the Run within the text passed to SetBytes or SetString of the
// originating Paragraph value.
export function (r: &Run).pos() -> (integer, integer) {
    return (r.startpos, r.startpos + r.runes.length() - 1)
}

// append_reverse reverses the order of characters of in, appends them to out,
// and returns the result. Modifiers will still follow the characters they modify.
// Brackets are replaced with their counterparts.
export function append_reverse(out: [byte], in: [byte]) -> [byte] {
    let ret = ([byte])::with_length(in.length() + out.length())
    ret.copy_from(out)
    let mutable in_runes = bytes::runes(in)
    for (i, r) in in_runes {
        let (prop, _) = lookup_rune(r)
        if prop.is_bracket() {
            in_runes[i] = prop.reverse_bracket(r)
        }
    }
    {
        let mutable i = 0
        let mutable j = in_runes.length() - 1
        while i < j {
            (in_runes[i], in_runes[j]) = (in_runes[j], in_runes[i])
            (i, j) = (i + 1, j - 1)
        }
    }
    ret[out.length()..].copy_from(in_runes as string)
    return ret
}

// reverse_string reverses the order of characters in s and returns a new string.
// Modifiers will still follow the characters they modify. Brackets are replaced with
// their counterparts.
export function reverse_string(s: string) -> string {
    let input = s as [character]
    let li = input.length()
    let mutable ret = ([character])::with_length(li)
    for (i, r) in input {
        let (prop, _) = lookup_rune(r)
        if prop.is_bracket() {
            ret[li - i - 1] = prop.reverse_bracket(r)
        } else {
            ret[li - i - 1] = r
        }
    }
    return ret as string
}
