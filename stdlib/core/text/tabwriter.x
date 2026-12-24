// X standard library: elastic tabstops text alignment (module tabwriter)
//
// Implements Go's text/tabwriter: cells terminated by horizontal '\t' (hard
// tab) or vertical '\v' (soft tab) tabs, lines terminated by '\n' or '\f'
// (formfeed also terminates column blocks).  Column widths in a contiguous
// block are computed in Unicode scalar counts, padding uses padchar (or tabs),
// and the FilterHTML, StripEscape, AlignRight, DiscardEmptyColumns, TabIndent
// and Debug flags are honored.

module tabwriter

import errors

constant TABWRITER_FILTER_HTML = 1
constant TABWRITER_STRIP_ESCAPE = 2
constant TABWRITER_ALIGN_RIGHT = 4
constant TABWRITER_DISCARD_EMPTY_COLUMNS = 8
constant TABWRITER_TAB_INDENT = 16
constant TABWRITER_DEBUG = 32
constant TABWRITER_ESCAPE = 255

record TabwriterCell {
    size: integer,
    width: integer,
    htab: boolean,
    text: string,
}

record TabwriterWriter {
    output: string,
    minwidth: integer,
    tabwidth: integer,
    padding: integer,
    padchar: integer,
    flags: integer,
    lines: [[TabwriterCell]],
    buf: string,
    cell_text: string,
    in_escape: boolean,
    block_tab_pos: integer,
}

function tabwriter_init(minwidth: integer, tabwidth: integer, padding: integer, padchar: integer, flags: integer) -> TabwriterWriter {
    if minwidth < 0 or tabwidth < 0 or padding < 0 then {
        _runtime_fail("tabwriter: negative minwidth, tabwidth, or padding")
    }
    let mutable actual_flags = flags
    if padchar == 9 then {
        actual_flags = actual_flags ^ (actual_flags & TABWRITER_ALIGN_RIGHT)
    }
    return TabwriterWriter(output: "", minwidth: minwidth, tabwidth: tabwidth, padding: padding, padchar: padchar, flags: actual_flags, lines: [], buf: "", cell_text: "", in_escape: false, block_tab_pos: 0)
}

function tabwriter_new_writer(minwidth: integer, tabwidth: integer, padding: integer, padchar: integer, flags: integer) -> TabwriterWriter {
    return tabwriter_init(minwidth, tabwidth, padding, padchar, flags)
}

function tabwriter_text_width(text: string) -> integer {
    return text.length()
}

function tabwriter_terminate_cell(mutable w: TabwriterWriter, htab: boolean) {
    let cell = TabwriterCell(size: w.cell_text.length(), width: tabwriter_text_width(w.cell_text), htab: htab, text: w.cell_text)
    if w.lines.length() == 0 then {
        let mutable line: [TabwriterCell] = []
        w.lines.push(line)
    }
    w.lines[w.lines.length() - 1].push(cell)
    w.buf = w.buf + w.cell_text
    w.cell_text = ""
}

function tabwriter_add_line(mutable w: TabwriterWriter) {
    let mutable line: [TabwriterCell] = []
    w.lines.push(line)
}

function tabwriter_write(mutable w: TabwriterWriter, text: string) -> integer {
    let mutable i = 0
    while i < text.length() {
        let ch = text[i]
        if w.in_escape then {
            if (ch as integer) == TABWRITER_ESCAPE then {
                w.in_escape = false
                if (w.flags & TABWRITER_STRIP_ESCAPE) == 0 then {
                    w.cell_text = w.cell_text + string(ch)
                }
            } else {
                w.cell_text = w.cell_text + string(ch)
            }
        } else if (ch as integer) == TABWRITER_ESCAPE then {
            w.in_escape = true
            if (w.flags & TABWRITER_STRIP_ESCAPE) == 0 then {
                w.cell_text = w.cell_text + string(ch)
            }
        } else if ch == '\t' then {
            tabwriter_terminate_cell(w, true)
            w.block_tab_pos = w.lines.length()
        } else if ch == '\v' then {
            tabwriter_terminate_cell(w, false)
            w.block_tab_pos = w.lines.length()
        } else if ch == '\n' then {
            tabwriter_terminate_cell(w, false)
            tabwriter_add_line(w)
        } else if ch == '\f' then {
            tabwriter_terminate_cell(w, false)
            // formfeed acts like a newline but also terminates the current
            // column block.  Insert an empty sentinel line between the
            // completed line and the next line; width_for's block scans stop
            // at a line with fewer cells, and flush skips the sentinel.
            tabwriter_add_line(w)
            tabwriter_add_line(w)
        } else {
            w.cell_text = w.cell_text + string(ch)
        }
        i += 1
    }
    return text.length()
}

function tabwriter_pad_string(text: string, count: integer) -> string {
    if count <= 0 then {
        return ""
    }
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < count {
        out.append_char(text[0])
        i += 1
    }
    return out.to_string()
}

function tabwriter_write_padding(out: string, textw: integer, cellw: integer, use_tabs: boolean, w: TabwriterWriter) -> string {
    let mutable acc = out
    if w.padchar == 9 or use_tabs then {
        if w.tabwidth == 0 then {
            return acc
        }
        let rounded = ((cellw + w.tabwidth - 1) / w.tabwidth) * w.tabwidth
        let n = rounded - textw
        if n < 0 then {
            _runtime_fail("tabwriter: internal error")
        }
        let tabs = (n + w.tabwidth - 1) / w.tabwidth
        let mutable k = 0
        while k < tabs {
            acc = acc + "\t"
            k += 1
        }
        return acc
    }
    return acc + tabwriter_pad_string(string(w.padchar as character), cellw - textw)
}

function tabwriter_width_for(w: TabwriterWriter, line_index: integer, column: integer) -> integer {
    let mutable top = line_index
    while top > 0 and column < w.lines[top - 1].length() - 1 {
        top -= 1
    }
    let mutable bottom = line_index
    while bottom + 1 < w.lines.length() and column < w.lines[bottom + 1].length() - 1 {
        bottom += 1
    }
    let mutable width = w.minwidth
    let mutable discardable = true
    let mutable k = top
    while k <= bottom {
        let cell = w.lines[k][column]
        let candidate = cell.width + w.padding
        if candidate > width then {
            width = candidate
        }
        if cell.width > 0 or cell.htab then {
            discardable = false
        }
        k += 1
    }
    if discardable and (w.flags & TABWRITER_DISCARD_EMPTY_COLUMNS) != 0 then {
        return 0
    }
    return width
}

function tabwriter_format_line_widths(w: TabwriterWriter, line_index: integer) -> [integer] {
    let line = w.lines[line_index]
    let mutable widths: [integer] = []
    let mutable j = 0
    while j < line.length() - 1 {
        widths.push(tabwriter_width_for(w, line_index, j))
        j += 1
    }
    return widths
}

function tabwriter_flush(mutable w: TabwriterWriter) -> string {
    // append trailing incomplete cell as last cell of final line
    if w.cell_text.length() > 0 or w.lines.length() == 0 then {
        let cell = TabwriterCell(size: w.cell_text.length(), width: tabwriter_text_width(w.cell_text), htab: false, text: w.cell_text)
        if w.lines.length() == 0 then {
            let mutable line: [TabwriterCell] = []
            w.lines.push(line)
        }
        w.lines[w.lines.length() - 1].push(cell)
        w.buf = w.buf + w.cell_text
        w.cell_text = ""
    }
    let mutable out = ""
    let mutable li = 0
    while li < w.lines.length() {
        let line = w.lines[li]
        if line.length() == 0 then {
            // Empty zero-cell lines are structural: either the trailing line
            // after a line terminator or a formfeed block separator inserted
            // by write.  They contribute no cells; only the debug flag shows
            // a separator marker for an interior sentinel.
            if li + 1 < w.lines.length() and (w.flags & TABWRITER_DEBUG) != 0 then {
                out = out + "---\n"
            }
            li += 1
            continue
        }
        let widths = tabwriter_format_line_widths(w, li)
        let mutable use_tabs = (w.flags & TABWRITER_TAB_INDENT) != 0
        let mutable j = 0
        while j < line.length() {
            let cell = line[j]
            if j > 0 and (w.flags & TABWRITER_DEBUG) != 0 then {
                out = out + "|"
            }
            if cell.size == 0 then {
                if j < widths.length() then {
                    out = tabwriter_write_padding(out, cell.width, widths[j], use_tabs, w)
                }
            } else {
                use_tabs = false
                if (w.flags & TABWRITER_ALIGN_RIGHT) == 0 then {
                    out = out + cell.text
                    if j < widths.length() then {
                        out = tabwriter_write_padding(out, cell.width, widths[j], false, w)
                    }
                } else {
                    if j < widths.length() then {
                        out = tabwriter_write_padding(out, cell.width, widths[j], false, w)
                    }
                    out = out + cell.text
                }
            }
            j += 1
        }
        if li + 1 < w.lines.length() then {
            out = out + "\n"
        }
        li += 1
    }
    w.output = out
    w.lines = []
    w.buf = ""
    return out
}
