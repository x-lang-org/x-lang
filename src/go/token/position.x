// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/go/token/position.x
module token

import cmp
import fmt
import slices
import strconv
import sync
import sync.atomic

// If debug is set, invalid offset and position values cause a panic
// (go.dev/issue/57490).
const DEBUG = false

// Position describes an arbitrary source position
// including the file, line, and column location.
// A Position is valid if the line number is > 0.
export struct Position {
    export filename: string,
    export offset: integer,
    export line: integer,
    export column: integer,
}

// Position.is_valid reports whether the position is valid.
export function (pos: &Position).is_valid() -> boolean {
    return pos.line > 0
}

// Position.string returns a string in one of several forms:
// file:line:column    valid position with file name
// file:line           valid position with file name but no column (column == 0)
// line:column         valid position without file name
//line                valid position without file name and no column (column == 0)
// file                invalid position with file name
// -                   invalid position without file name
export function (mutable pos: Position).string() -> string {
    let mutable s = pos.filename
    if pos.is_valid() {
        if s != "" {
            s += ":"
        }
        s += strconv::itoa(pos.line)
        if pos.column != 0 {
            s += fmt::sprintf(":%d", pos.column)
        }
    }
    if s == "" {
        s = "-"
    }
    return s
}

// Pos is a compact encoding of a source position within a file set.
// It can be converted into a `Position` for a more convenient, but much
// larger, representation.
// The Pos value for a given file is a number in the range [base, base+size],
// where base and size are specified when a file is added to the file set.
// The difference between a Pos value and the corresponding file base
// corresponds to the byte offset of that position (represented by the Pos value)
// from the beginning of the file. Thus, the file base offset is the Pos value
// representing the first byte in the file.
// To create the Pos value for a specific source offset (measured in bytes),
// first add the respective file to the current file set using `FileSet.add_file`
// and then call [File.Pos](offset) for that file. Given a Pos value p
// for a specific file set fset, the corresponding `Position` value is
// obtained by calling fset.Position(p).
// Pos values can be compared directly with the usual comparison operators:
// If two Pos values p and q are in the same file, comparing p and q is
// equivalent to comparing the respective source file offsets. If p and q
// are in different files, p < q is true if the file implied by p was added
// to the respective file set before the file implied by q.
export type Pos = integer

// The zero value for `Pos` is NoPos; there is no file and line information
// associated with it, and NoPos.IsValid() is false. NoPos is always
// smaller than any other `Pos` value. The corresponding `Position` value
// for NoPos is the zero value for `Position`.
export const NO_POS: Pos = 0

// Pos.is_valid reports whether the position is valid.
export function (p: Pos).is_valid() -> boolean {
    return p != NO_POS
}

// A File is a handle for a file belonging to a `FileSet`.
// A File has a name, size, and line offset table.
// Use `FileSet.add_file` to create a File.
// A File may belong to more than one FileSet; see `FileSet.add_existing_files`.
export struct File {
    name_field: string,
    base_field: integer,
    size_field: integer,
    mutex: sync::Mutex,
    lines_field: [integer],
    infos: [LineInfo],
}

// File.string returns a brief description of the File.
export function (mutable f: &File).string() -> string {
    return fmt::sprintf("%s(%d-%d)", f.name(), f.base(), f.end())
}

// File.name returns the file name of file f as registered with AddFile.
export function (f: &File).name() -> string {
    return f.name_field
}

// File.base returns the base offset of file f as registered with AddFile.
export function (f: &File).base() -> integer {
    return f.base_field
}

// File.size returns the size of file f as registered with AddFile.
export function (f: &File).size() -> integer {
    return f.size_field
}

// File.end returns the end position of file f as registered with AddFile.
export function (f: &File).end() -> Pos {
    return (f.base_field + f.size_field) as Pos
}

// File.line_count returns the number of lines in file f.
export function (mutable f: &File).line_count() -> integer {
    f.mutex.lock()
    let n = f.lines_field.length()
    f.mutex.unlock()
    return n
}

// File.add_line adds the line offset for a new line.
// The line offset must be larger than the offset for the previous line
// and smaller than the file size; otherwise the line offset is ignored.
export function (mutable f: &File).add_line(offset: integer) {
    f.mutex.lock()
    {
        let i = f.lines_field.length()
        if (i == 0 or f.lines_field[i - 1] < offset) and offset < f.size_field {
            f.lines_field = f.lines_field.appending(offset)
        }
    }
    f.mutex.unlock()
}

// File.merge_line merges a line with the following line. It is akin to replacing
// the newline character at the end of the line with a space (to not change the
// remaining offsets). To obtain the line number, consult e.g. `Position.line`.
// MergeLine will panic if given an invalid line number.
export function (mutable f: &File).merge_line(line: integer) {
    if line < 1 {
        panic(fmt::sprintf("invalid line number %d (should be >= 1)", line))
    }
    f.mutex.lock()
    defer f.mutex.unlock()
    if line >= f.lines_field.length() {
        panic(fmt::sprintf("invalid line number %d (should be < %d)", line, f.lines_field.length()))
    }
    f.lines_field[line..].copy_from(f.lines_field[line + 1..])
    f.lines_field = f.lines_field[..<f.lines_field.length() - 1]
}

// File.lines returns the effective line offset table of the form described by `File.set_lines`.
// Callers must not mutate the result.
export function (mutable f: &File).lines() -> [integer] {
    f.mutex.lock()
    let lines = f.lines_field
    f.mutex.unlock()
    return lines
}

// File.set_lines sets the line offsets for a file and reports whether it succeeded.
// The line offsets are the offsets of the first character of each line;
// for instance for the content "ab\nc\n" the line offsets are {0, 3}.
// An empty file has an empty line offset table.
// Each line offset must be larger than the offset for the previous line
// and smaller than the file size; otherwise SetLines fails and returns
// false.
// Callers must not mutate the provided slice after SetLines returns.
export function (mutable f: &File).set_lines(lines: [integer]) -> boolean {
    let size = f.size_field
    for (i, offset) in lines {
        if (i > 0 and offset <= lines[i - 1]) or size <= offset {
            return false
        }
    }
    f.mutex.lock()
    f.lines_field = lines
    f.mutex.unlock()
    return true
}

// File.set_lines_for_content sets the line offsets for the given file content.
// It ignores position-altering //line comments.
export function (mutable f: &File).set_lines_for_content(content: [byte]) {
    let mutable lines: [integer] = nil
    let mutable line = 0
    for (offset, b) in content {
        if line >= 0 {
            lines = lines.appending(line)
        }
        line = -1
        if b == '\n' {
            line = offset + 1
        }
    }
    f.mutex.lock()
    f.lines_field = lines
    f.mutex.unlock()
}

// File.line_start returns the `Pos` value of the start of the specified line.
// It ignores any alternative positions set using `File.add_line_column_info`.
// LineStart panics if the 1-based line number is invalid.
export function (mutable f: &File).line_start(line: integer) -> Pos {
    if line < 1 {
        panic(fmt::sprintf("invalid line number %d (should be >= 1)", line))
    }
    f.mutex.lock()
    defer f.mutex.unlock()
    if line > f.lines_field.length() {
        panic(fmt::sprintf("invalid line number %d (should be < %d)", line, f.lines_field.length()))
    }
    return (f.base_field + f.lines_field[line - 1]) as Pos
}

// A lineInfo object describes alternative file, line, and column
// number information (such as provided via a //line directive)
// for a given file offset.
struct LineInfo {
    export offset: integer,
    export filename: string,
    export line: integer,
    export column: integer,
}

// File.add_line_info is like `File.add_line_column_info` with a column = 1 argument.
// It is here for backward-compatibility for code prior to Go 1.11.
export function (mutable f: &File).add_line_info(offset: integer, filename: string, line: integer) {
    f.add_line_column_info(offset, filename, line, 1)
}

// File.add_line_column_info adds alternative file, line, and column number
// information for a given file offset. The offset must be larger
// than the offset for the previously added alternative line info
// and smaller than the file size; otherwise the information is
// ignored.
// AddLineColumnInfo is typically used to register alternative position
// information for line directives such as //line filename:line:column.
export function (mutable f: &File).add_line_column_info(offset: integer, filename: string, line: integer, column: integer) {
    f.mutex.lock()
    {
        let i = f.infos.length()
        if (i == 0 or f.infos[i - 1].offset < offset) and offset < f.size_field {
            f.infos = f.infos.appending(LineInfo { offset: offset, filename: filename, line: line, column: column })
        }
    }
    f.mutex.unlock()
}

// File.fix_offset fixes an out-of-bounds offset such that 0 <= offset <= f.size.
function (f: &File).fix_offset(offset: integer) -> integer {
    if DEBUG and not (0 <= offset and offset <= f.size_field) {
        panic(fmt::sprintf("offset %d out of bounds [%d, %d] (position %d out of bounds [%d, %d])", 0, offset, f.size_field, f.base_field + offset, f.base_field, f.base_field + f.size_field))
    }
    return max(min(f.size_field, offset), 0)
}

// File.pos returns the Pos value for the given file offset.
// If offset is negative, the result is the file's start
// position; if the offset is too large, the result is
// the file's end position (see also go.dev/issue/57490).
// The following invariant, though not true for Pos values
// in general, holds for the result p:
// f.Pos(f.Offset(p)) == p.
export function (mutable f: &File).pos(offset: integer) -> Pos {
    return (f.base_field + f.fix_offset(offset)) as Pos
}

// File.offset returns the offset for the given file position p.
// If p is before the file's start position (or if p is NoPos),
// the result is 0; if p is past the file's end position,
// the result is the file size (see also go.dev/issue/57490).
// The following invariant, though not true for offset values
// in general, holds for the result offset:
// f.Offset(f.Pos(offset)) == offset
export function (mutable f: &File).offset(p: Pos) -> integer {
    return f.fix_offset((p as integer) - f.base_field)
}

// File.line returns the line number for the given file position p;
// p must be a `Pos` value in that file or `NO_POS`.
export function (mutable f: &File).line(p: Pos) -> integer {
    return f.position(p).line
}

function search_line_infos(a: [LineInfo], x: integer) -> integer {
    let (mutable i, found) = slices::binary_search_func(a, x, function(a: LineInfo, x: integer) -> integer {
        return cmp::compare(a.offset, x)
    })
    if not found {
        i -= 1
    }
    return i
}

// File.unpack returns the filename and line and column number for a file offset.
// If adjusted is set, unpack will return the filename and line information
// possibly adjusted by //line comments; otherwise those comments are ignored.
function (mutable f: &File).unpack(offset: integer, adjusted: boolean) -> (string, integer, integer) {
    let mutable filename: string = ""
    let mutable line: integer = 0
    let mutable column: integer = 0
    f.mutex.lock()
    filename = f.name_field
    {
        let i = search_ints_inner(f.lines_field, offset)
        if i >= 0 {
            (line, column) = (i + 1, offset - f.lines_field[i] + 1)
        }
    }
    if adjusted and f.infos.length() > 0 {
        {
            let i = search_line_infos(f.infos, offset)
            if i >= 0 {
                let alt = &f.infos[i]
                filename = alt.filename
                {
                    let i = search_ints_inner(f.lines_field, alt.offset)
                    if i >= 0 {
                        let d = line - (i + 1)
                        line = alt.line + d
                        if alt.column == 0 {
                            column = 0
                        } else if d == 0 {
                            column = alt.column + (offset - alt.offset)
                        }
                    }
                }
            }
        }
    }
    f.mutex.unlock()
    return (filename, line, column)
}

function (mutable f: &File).position_inner(p: Pos, adjusted: boolean) -> Position {
    let mutable pos = Position {}
    let offset = f.fix_offset((p as integer) - f.base_field)
    pos.offset = offset
    (pos.filename, pos.line, pos.column) = f.unpack(offset, adjusted)
    return pos
}

// File.position_for returns the Position value for the given file position p.
// If p is out of bounds, it is adjusted to match the File.Offset behavior.
// If adjusted is set, the position may be adjusted by position-altering
// //line comments; otherwise those comments are ignored.
// p must be a Pos value in f or NoPos.
export function (mutable f: &File).position_for(p: Pos, adjusted: boolean) -> Position {
    let mutable pos = Position {}
    if p != NO_POS {
        pos = f.position_inner(p, adjusted)
    }
    return pos
}

// File.position returns the Position value for the given file position p.
// If p is out of bounds, it is adjusted to match the File.Offset behavior.
// Calling f.Position(p) is equivalent to calling f.PositionFor(p, true).
export function (mutable f: &File).position(p: Pos) -> Position {
    return f.position_for(p, true)
}

// A FileSet represents a set of source files.
// Methods of file sets are synchronized; multiple tasks
// may invoke them concurrently.
// The byte offsets for each file in a file set are mapped into
// distinct (integer) intervals, one interval [base, base+size]
// per file. `FileSet.base` represents the first byte in the file, and size
// is the corresponding file size. A `Pos` value is a value in such
// an interval. By determining the interval a `Pos` value belongs
// to, the file, its file base, and thus the byte offset (position)
// the `Pos` value is representing can be computed.
// When adding a new file, a file base must be provided. That can
// be any integer value that is past the end of any interval of any
// file already in the file set. For convenience, `FileSet.base` provides
// such a value, which is simply the end of the Pos interval of the most
// recently added file, plus one. Unless there is a need to extend an
// interval later, using the `FileSet.base` should be used as argument
// for `FileSet.add_file`.
// A `File` may be removed from a FileSet when it is no longer needed.
// This may reduce memory usage in a long-running application.
export struct FileSet {
    mutex: sync::RWMutex,
    base_field: integer,
    tree: Tree,
    last: atomic::Pointer<File>,
}

// new_file_set creates a new file set.
export function new_file_set() -> &FileSet {
    return &FileSet { base_field: 1 }
}

// FileSet.base returns the minimum base offset that must be provided to
// `FileSet.add_file` when adding the next file.
export function (mutable s: &FileSet).base() -> integer {
    s.mutex.r_lock()
    let b = s.base_field
    s.mutex.r_unlock()
    return b
}

// FileSet.add_file adds a new file with a given filename, base offset, and file size
// to the file set s and returns the file. Multiple files may have the same
// name. The base offset must not be smaller than the `FileSet.base`, and
// size must not be negative. As a special case, if a negative base is provided,
// the current value of the `FileSet.base` is used instead.
// Adding the file will set the file set's `FileSet.base` value to base + size + 1
// as the minimum base value for the next file. The following relationship
// exists between a `Pos` value p for a given file offset offs:
// int(p) = base + offs
// with offs in the range [0, size] and thus p in the range [base, base+size].
// For convenience, `File.pos` may be used to create file-specific position
// values from a file offset.
export function (mutable s: &FileSet).add_file(filename: string, mutable base: integer, size: integer) -> &File {
    let mutable f = &File { name_field: filename, size_field: size, lines_field: [0] }
    s.mutex.lock()
    defer s.mutex.unlock()
    if base < 0 {
        base = s.base_field
    }
    if base < s.base_field {
        panic(fmt::sprintf("invalid base %d (should be >= %d)", base, s.base_field))
    }
    f.base_field = base
    if size < 0 {
        panic(fmt::sprintf("invalid size %d (should be >= 0)", size))
    }
    base += size + 1
    if base < 0 {
        panic("token.Pos offset overflow (> 2G of source code in file set)")
    }
    s.base_field = base
    s.tree.add(f)
    s.last.store(f)
    return f
}

// FileSet.add_existing_files adds the specified files to the
// FileSet if they are not already present.
// The caller must ensure that no pair of Files that
// would appear in the resulting FileSet overlap.
export function (mutable s: &FileSet).add_existing_files(files: [&File]...) {
    s.mutex.lock()
    defer s.mutex.unlock()
    for f in files {
        s.tree.add(f)
        s.base_field = max(s.base_field, f.base() + f.size() + 1)
    }
}

// FileSet.remove_file removes a file from the `FileSet` so that subsequent
// queries for its `Pos` interval yield a negative result.
// This reduces the memory usage of a long-lived `FileSet` that
// encounters an unbounded stream of files.
// Removing a file that does not belong to the set has no effect.
export function (mutable s: &FileSet).remove_file(mutable file: &File) {
    s.mutex.lock()
    defer s.mutex.unlock()
    s.last.compare_and_swap(file, nil)
    let (pn, _) = s.tree.locate(file.key())
    if *pn != nil and (*pn).file == file {
        s.tree.delete(pn)
    }
}

// FileSet.iterate calls yield for the files in the file set in ascending Base
// order until yield returns false.
export function (mutable s: &FileSet).iterate(yield: (&File) -> boolean) {
    s.mutex.r_lock()
    defer s.mutex.r_unlock()
    s.tree.all()(function(f: &File) -> boolean {
        s.mutex.r_unlock()
        defer s.mutex.r_lock()
        return yield(f)
    })
}

function (mutable s: &FileSet).file_inner(p: Pos) -> &File {
    {
        let f = s.last.load()
        if f != nil and f.base_field <= p as integer and p as integer <= f.base_field + f.size_field {
            return f
        }
    }
    s.mutex.r_lock()
    defer s.mutex.r_unlock()
    let (pn, _) = s.tree.locate(Key { start: p as integer, end: p as integer })
    {
        let n = *pn
        if n != nil {
            s.last.store(n.file)
            return n.file
        }
    }
    return nil
}

// FileSet.file returns the file that contains the position p.
// If no such file is found (for instance for p == `NO_POS`),
// the result is nil.
export function (mutable s: &FileSet).file(p: Pos) -> &File {
    let mutable f: &File = nil
    if p != NO_POS {
        f = s.file_inner(p)
    }
    return f
}

// FileSet.position_for converts a `Pos` p in the fileset into a `Position` value.
// If adjusted is set, the position may be adjusted by position-altering
// //line comments; otherwise those comments are ignored.
// p must be a `Pos` value in s or `NO_POS`.
export function (mutable s: &FileSet).position_for(p: Pos, adjusted: boolean) -> Position {
    let pos = Position {}
    if p != NO_POS {
        {
            let mutable f = s.file_inner(p)
            if f != nil {
                return f.position_inner(p, adjusted)
            }
        }
    }
    return pos
}

// FileSet.position converts a `Pos` p in the fileset into a Position value.
// Calling s.Position(p) is equivalent to calling s.PositionFor(p, true).
export function (mutable s: &FileSet).position(p: Pos) -> Position {
    return s.position_for(p, true)
}

function search_ints_inner(a: [integer], x: integer) -> integer {
    let mutable i = 0
    let mutable j = a.length()
    while i < j {
        let h = (((i + j) as uint) >> 1) as integer
        if a[h] <= x {
            i = h + 1
        } else {
            j = h
        }
    }
    return i - 1
}
