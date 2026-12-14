// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package tabwriter implements a write filter (tabwriter.Writer) that
// translates tabbed columns in input into properly aligned text.
//
// The package is using the Elastic Tabstops algorithm described at
// http://nickgravgaard.com/elastictabstops/index.html.
//
// The text/tabwriter package is frozen and is not accepting new features.

// Translated from go1.27.5 src/text/tabwriter/tabwriter.go
module tabwriter

import fmt
import io
import unicode.utf8

// A cell represents a segment of text terminated by tabs or line breaks.
// The text itself is stored in a separate buffer; cell only describes the
// segment's size in bytes, its width in characters, and whether it's an htab
// ('\t') terminated cell.
struct Cell {
    size: integer,
    width: integer,
    htab: boolean,
}

// A Writer is a filter that inserts padding around tab-delimited
// columns in its input to align them in the output.
// The Writer treats incoming bytes as UTF-8-encoded text consisting
// of cells terminated by horizontal ('\t') or vertical ('\v') tabs,
// and newline ('\n') or formfeed ('\f') characters; both newline and
// formfeed act as line breaks.
// Tab-terminated cells in contiguous lines constitute a column. The
// Writer inserts padding as needed to make all cells in a column have
// the same width, effectively aligning the columns. It assumes that
// all characters have the same width, except for tabs for which a
// tabwidth must be specified. Column cells must be tab-terminated, not
// tab-separated: non-tab terminated trailing text at the end of a line
// forms a cell but that cell is not part of an aligned column.
// For instance, in this example (where | stands for a horizontal tab):
// aaaa|bbb|d
// aa  |b  |dd
// a   |
// aa  |cccc|eee
// the b and c are in distinct columns (the b column is not contiguous
// all the way). The d and e are not in a column at all (there's no
// terminating tab, nor would the column be contiguous).
// The Writer assumes that all Unicode code points have the same width;
// this may not be true in some fonts or if the string contains combining
// characters.
// If `DISCARD_EMPTY_COLUMNS` is set, empty columns that are terminated
// entirely by vertical (or "soft") tabs are discarded. Columns
// terminated by horizontal (or "hard") tabs are not affected by
// this flag.
// If a Writer is configured to filter HTML, HTML tags and entities
// are passed through. The widths of tags and entities are
// assumed to be zero (tags) and one (entities) for formatting purposes.
// A segment of text may be escaped by bracketing it with `ESCAPE`
// characters. The tabwriter passes escaped text segments through
// unchanged. In particular, it does not interpret any tabs or line
// breaks within the segment. If the `STRIP_ESCAPE` flag is set, the
// Escape characters are stripped from the output; otherwise they
// are passed through as well. For the purpose of formatting, the
// width of the escaped text is always computed excluding the Escape
// characters.
// The formfeed character acts like a newline but it also terminates
// all columns in the current line (effectively calling `Writer.flush`). Tab-
// terminated cells in the next line start new columns. Unless found
// inside an HTML tag or inside an escaped text segment, formfeed
// characters appear as newlines in the output.
// The Writer must buffer input internally, because proper spacing
// of one line may depend on the cells in future lines. Clients must
// call Flush when done calling `Writer.write`.
export struct Writer {
    output: io::Writer,
    minwidth: integer,
    tabwidth: integer,
    padding: integer,
    padbytes: [byte; 8],
    flags: uint,
    buf: [byte],
    pos: integer,
    cell: Cell,
    end_char: byte,
    lines: [[Cell]],
    widths: [integer],
}

// Writer.add_line adds a new line.
// flushed is a hint indicating whether the underlying writer was just flushed.
// If so, the previous line is not likely to be a good indicator of the new line's cells.
function (mutable b: &Writer).add_line(flushed: boolean) {
    {
        let n = b.lines.length() + 1
        if n <= b.lines.capacity() {
            b.lines = b.lines[..<n]
            b.lines[n - 1] = b.lines[n - 1][..<0]
        } else {
            b.lines = b.lines.appending(nil)
        }
    }
    if not flushed {
        {
            let n = b.lines.length()
            if n >= 2 {
                {
                    let prev = b.lines[n - 2].length()
                    if prev > b.lines[n - 1].capacity() {
                        b.lines[n - 1] = ([Cell])::with_capacity(prev)
                    }
                }
            }
        }
    }
}

// Reset the current state.
function (mutable b: &Writer).reset() {
    b.buf = b.buf[..<0]
    b.pos = 0
    b.cell = Cell {}
    b.end_char = 0
    b.lines = b.lines[0..<0]
    b.widths = b.widths[0..<0]
    b.add_line(true)
}

// Ignore html tags and treat entities (starting with '&'
// and ending in ';') as single characters (width = 1).
export const FILTER_HTML: uint = 1

// Strip Escape characters bracketing escaped text segments
// instead of passing them through unchanged with the text.
export const STRIP_ESCAPE: uint = 2

// Force right-alignment of cell content.
// Default is left-alignment.
export const ALIGN_RIGHT: uint = 4

// Handle empty columns as if they were not present in
// the input in the first place.
export const DISCARD_EMPTY_COLUMNS: uint = 8

// Always use tabs for indentation columns (i.e., padding of
// leading empty cells on the left) independent of padchar.
export const TAB_INDENT: uint = 16

// Print a vertical bar ('|') between columns (after formatting).
// Discarded columns appear as zero-width columns ("||").
export const DEBUG: uint = 32

// A `Writer` must be initialized with a call to Init. The first parameter (output)
// specifies the filter output. The remaining parameters control the formatting:
// minwidth	minimal cell width including any padding
// tabwidth	width of tab characters (equivalent number of spaces)
// padding		padding added to a cell before computing its width
// padchar		ASCII char used for padding
// if padchar == '\t', the Writer will assume that the
// width of a '\t' in the formatted output is tabwidth,
// and cells are left-aligned independent of align_left
// (for correct-looking results, tabwidth must correspond
// to the tab width in the viewer displaying the result)
// flags		formatting control
export function (mutable b: &Writer).init(output: io::Writer, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, mutable flags: uint) -> &Writer {
    if minwidth < 0 or tabwidth < 0 or padding < 0 {
        panic("negative minwidth, tabwidth, or padding")
    }
    b.output = output
    b.minwidth = minwidth
    b.tabwidth = tabwidth
    b.padding = padding
    for i in 0..<b.padbytes.length() {
        b.padbytes[i] = padchar
    }
    if padchar == '\t' {
        flags &= ~(ALIGN_RIGHT as uint)
    }
    b.flags = flags
    b.reset()
    return b
}

// debugging support (keep code around)
function (b: &Writer).dump() {
    let mutable pos = 0
    for (i, line) in b.lines {
        print("(", i, ") ")
        for c in line {
            print("[", b.buf[pos..<pos + c.size] as string, "]")
            pos += c.size
        }
        print("\n")
    }
    print("\n")
}

// local error wrapper so we can distinguish errors we want to return
// as errors from genuine panics (which we don't want to return as errors)
struct OsError {
    err: Error,
}

function (b: &Writer).write0(buf: [byte]) {
    let (n, mutable err) = b.output.write(buf)
    if n != buf.length() and err == nil {
        err = io::err_short_write
    }
    if err != nil {
        panic(OsError { err: err })
    }
}

function (mutable b: &Writer).write_n(src: [byte], mutable n: integer) {
    while n > src.length() {
        b.write0(src)
        n -= src.length()
    }
    b.write0(src[0..<n])
}

let newline: [byte] = ['\n']

let tabs = "\t\t\t\t\t\t\t\t" as [byte]

function (mutable b: &Writer).write_padding(textw: integer, mutable cellw: integer, use_tabs: boolean) {
    if b.padbytes[0] == '\t' or use_tabs {
        if b.tabwidth == 0 {
            return
        }
        cellw = (cellw + b.tabwidth - 1) / b.tabwidth * b.tabwidth
        let n = cellw - textw
        if n < 0 {
            panic("internal error")
        }
        b.write_n(tabs, (n + b.tabwidth - 1) / b.tabwidth)
        return
    }
    b.write_n(b.padbytes[0..], cellw - textw)
}

let vbar: [byte] = ['|']

function (mutable b: &Writer).write_lines(pos0: integer, line0: integer, line1: integer) -> integer {
    let mutable pos: integer = 0
    pos = pos0
    {
        let mutable i = line0
        while i < line1 {
            let line = b.lines[i]
            let mutable use_tabs = b.flags & TAB_INDENT != 0
            for (j, c) in line {
                if j > 0 and b.flags & DEBUG != 0 {
                    b.write0(vbar)
                }
                if c.size == 0 {
                    if j < b.widths.length() {
                        b.write_padding(c.width, b.widths[j], use_tabs)
                    }
                } else {
                    use_tabs = false
                    if b.flags & ALIGN_RIGHT == 0 {
                        b.write0(b.buf[pos..<pos + c.size])
                        pos += c.size
                        if j < b.widths.length() {
                            b.write_padding(c.width, b.widths[j], false)
                        }
                    } else {
                        if j < b.widths.length() {
                            b.write_padding(c.width, b.widths[j], false)
                        }
                        b.write0(b.buf[pos..<pos + c.size])
                        pos += c.size
                    }
                }
            }
            if i + 1 == b.lines.length() {
                b.write0(b.buf[pos..<pos + b.cell.size])
                pos += b.cell.size
            } else {
                b.write0(newline)
            }
            i += 1
        }
    }
    return pos
}

// Format the text between line0 and line1 (excluding line1); pos
// is the buffer position corresponding to the beginning of line0.
// Returns the buffer position corresponding to the beginning of
// line1 and an error, if any.
function (mutable b: &Writer).format(pos0: integer, mutable line0: integer, line1: integer) -> integer {
    let mutable pos: integer = 0
    pos = pos0
    let column = b.widths.length()
    {
        let mutable this = line0
        while this < line1 {
            let mutable line = b.lines[this]
            if column >= line.length() - 1 {
                this += 1
                continue
            }
            pos = b.write_lines(pos, line0, this)
            line0 = this
            let mutable width = b.minwidth
            let mutable discardable = true
            while this < line1 {
                line = b.lines[this]
                if column >= line.length() - 1 {
                    break
                }
                let c = line[column]
                {
                    let w = c.width + b.padding
                    if w > width {
                        width = w
                    }
                }
                if c.width > 0 or c.htab {
                    discardable = false
                }
                this += 1
            }
            if discardable and b.flags & DISCARD_EMPTY_COLUMNS != 0 {
                width = 0
            }
            b.widths = b.widths.appending(width)
            pos = b.format(pos, line0, this)
            b.widths = b.widths[0..<b.widths.length() - 1]
            line0 = this
            this += 1
        }
    }
    return b.write_lines(pos, line0, line1)
}

// Append text to current cell.
function (mutable b: &Writer).append(text: [byte]) {
    b.buf = b.buf.extend(text)
    b.cell.size += text.length()
}

// Update the cell width.
function (mutable b: &Writer).update_width() {
    b.cell.width += utf8::rune_count(b.buf[b.pos..])
    b.pos = b.buf.length()
}

// To escape a text segment, bracket it with Escape characters.
// For instance, the tab in this string "Ignore this tab: \xff\t\xff"
// does not terminate a cell and constitutes a single character of
// width one for formatting purposes.
// The value 0xff was chosen because it cannot appear in a valid UTF-8 sequence.
export const ESCAPE = '\xff'

// Start escaped mode.
function (mutable b: &Writer).start_escape(ch: byte) {
    when ch is {
        ESCAPE => {
            b.end_char = ESCAPE
        }
        '<' => {
            b.end_char = '>'
        }
        '&' => {
            b.end_char = ';'
        }
    }
}

// Terminate escaped mode. If the escaped text was an HTML tag, its width
// is assumed to be zero for formatting purposes; if it was an HTML entity,
// its width is assumed to be one. In all other cases, the width is the
// unicode width of the text.
function (mutable b: &Writer).end_escape() {
    when b.end_char is {
        ESCAPE => {
            b.update_width()
            if b.flags & STRIP_ESCAPE == 0 {
                b.cell.width -= 2
            }
        }
        '>' => {
        }
        ';' => {
            b.cell.width += 1
        }
    }
    b.pos = b.buf.length()
    b.end_char = 0
}

// Terminate the current cell by adding it to the list of cells of the
// current line. Returns the number of cells in that line.
function (mutable b: &Writer).terminate_cell(htab: boolean) -> integer {
    b.cell.htab = htab
    let mutable line = &b.lines[b.lines.length() - 1]
    *line = (*line).appending(b.cell)
    b.cell = Cell {}
    return (*line).length()
}

function (mutable b: &Writer).handle_panic(mutable err: &Error, op: string) {
    {
        let e = recover()
        if e != nil {
            if op == "Flush" {
                b.reset()
            }
            {
                let (nerr, ok) = try_as<OsError>(e)
                if ok {
                    *err = nerr.err
                    return
                }
            }
            panic(fmt::sprintf("tabwriter: panic during %s (%v)", op, e))
        }
    }
}

// Writer.flush should be called after the last call to `Writer.write` to ensure
// that any data buffered in the `Writer` is written to output. Any
// incomplete escape sequence at the end is considered
// complete for formatting purposes.
export function (mutable b: &Writer).flush() -> Error {
    return b.flush_inner()
}

// Writer.flush_inner is the internal version of Flush, with a named return value which we
// don't want to expose.
function (mutable b: &Writer).flush_inner() -> Error {
    let mutable err: Error = nil
    defer b.handle_panic(&err, "Flush")
    b.flush_no_defers()
    return nil
}

// Writer.flush_no_defers is like flush, but without a deferred handlePanic call. This
// can be called from other methods which already have their own deferred
// handlePanic calls, such as Write, and avoid the extra defer work.
function (mutable b: &Writer).flush_no_defers() {
    if b.cell.size > 0 {
        if b.end_char != 0 {
            b.end_escape()
        }
        b.terminate_cell(false)
    }
    b.format(0, 0, b.lines.length())
    b.reset()
}

let hbar = "---\n" as [byte]

// Writer.write writes buf to the writer b.
// The only errors returned are ones encountered
// while writing to the underlying output stream.
export function (mutable b: &Writer).write(buf: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    defer b.handle_panic(&err, "Write")
    n = 0
    for (i, ch) in buf {
        if b.end_char == 0 {
            when ch is {
                '\t' | '\v' | '\n' | '\f' => {
                    b.append(buf[n..<i])
                    b.update_width()
                    n = i + 1
                    let ncells = b.terminate_cell(ch == '\t')
                    if ch == '\n' or ch == '\f' {
                        b.add_line(ch == '\f')
                        if ch == '\f' or ncells == 1 {
                            b.flush_no_defers()
                            if ch == '\f' and b.flags & DEBUG != 0 {
                                b.write0(hbar)
                            }
                        }
                    }
                }
                ESCAPE => {
                    b.append(buf[n..<i])
                    b.update_width()
                    n = i
                    if b.flags & STRIP_ESCAPE != 0 {
                        n += 1
                    }
                    b.start_escape(ESCAPE)
                }
                '<' | '&' => {
                    if b.flags & FILTER_HTML != 0 {
                        b.append(buf[n..<i])
                        b.update_width()
                        n = i
                        b.start_escape(ch)
                    }
                }
            }
        } else {
            if ch == b.end_char {
                let mutable j = i + 1
                if ch == ESCAPE and b.flags & STRIP_ESCAPE != 0 {
                    j = i
                }
                b.append(buf[n..<j])
                n = i + 1
                b.end_escape()
            }
        }
    }
    b.append(buf[n..])
    n = buf.length()
    return (n, err)
}

// new_writer allocates and initializes a new `Writer`.
// The parameters are the same as for the Init function.
export function new_writer(output: io::Writer, minwidth: integer, tabwidth: integer, padding: integer, padchar: byte, flags: uint) -> &Writer {
    return (&Writer {}).init(output, minwidth, tabwidth, padding, padchar, flags)
}
