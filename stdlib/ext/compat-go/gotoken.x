// X standard library: Go lexical tokens and source positions (module gotoken)
//
// This module implements the public surface of Go's go/token package: the
// numeric token constants, token spelling/predicate/precedence helpers,
// Position, File and FileSet line-table accounting, and the token/identifier
// predicates.  Token values match Go's iota sequence exactly (ILLEGAL = 0
// through TILDE = 88).

module gotoken

import bytes
import errors
import strings
import unicode

alias GoToken = integer
alias GoPos = integer

constant GOTOKEN_ILLEGAL = 0
constant GOTOKEN_EOF = 1
constant GOTOKEN_COMMENT = 2
constant GOTOKEN_IDENT = 4
constant GOTOKEN_INT = 5
constant GOTOKEN_FLOAT = 6
constant GOTOKEN_IMAG = 7
constant GOTOKEN_CHAR = 8
constant GOTOKEN_STRING = 9
constant GOTOKEN_ADD = 12
constant GOTOKEN_SUB = 13
constant GOTOKEN_MUL = 14
constant GOTOKEN_QUO = 15
constant GOTOKEN_REM = 16
constant GOTOKEN_AND = 17
constant GOTOKEN_OR = 18
constant GOTOKEN_XOR = 19
constant GOTOKEN_SHL = 20
constant GOTOKEN_SHR = 21
constant GOTOKEN_AND_NOT = 22
constant GOTOKEN_ADD_ASSIGN = 23
constant GOTOKEN_SUB_ASSIGN = 24
constant GOTOKEN_MUL_ASSIGN = 25
constant GOTOKEN_QUO_ASSIGN = 26
constant GOTOKEN_REM_ASSIGN = 27
constant GOTOKEN_AND_ASSIGN = 28
constant GOTOKEN_OR_ASSIGN = 29
constant GOTOKEN_XOR_ASSIGN = 30
constant GOTOKEN_SHL_ASSIGN = 31
constant GOTOKEN_SHR_ASSIGN = 32
constant GOTOKEN_AND_NOT_ASSIGN = 33
constant GOTOKEN_LAND = 34
constant GOTOKEN_LOR = 35
constant GOTOKEN_ARROW = 36
constant GOTOKEN_INC = 37
constant GOTOKEN_DEC = 38
constant GOTOKEN_EQL = 39
constant GOTOKEN_LSS = 40
constant GOTOKEN_GTR = 41
constant GOTOKEN_ASSIGN = 42
constant GOTOKEN_NOT = 43
constant GOTOKEN_NEQ = 44
constant GOTOKEN_LEQ = 45
constant GOTOKEN_GEQ = 46
constant GOTOKEN_DEFINE = 47
constant GOTOKEN_ELLIPSIS = 48
constant GOTOKEN_LPAREN = 49
constant GOTOKEN_LBRACK = 50
constant GOTOKEN_LBRACE = 51
constant GOTOKEN_COMMA = 52
constant GOTOKEN_PERIOD = 53
constant GOTOKEN_RPAREN = 54
constant GOTOKEN_RBRACK = 55
constant GOTOKEN_RBRACE = 56
constant GOTOKEN_SEMICOLON = 57
constant GOTOKEN_COLON = 58
constant GOTOKEN_BREAK = 61
constant GOTOKEN_CASE = 62
constant GOTOKEN_CHAN = 63
constant GOTOKEN_CONST = 64
constant GOTOKEN_CONTINUE = 65
constant GOTOKEN_DEFAULT = 66
constant GOTOKEN_DEFER = 67
constant GOTOKEN_ELSE = 68
constant GOTOKEN_FALLTHROUGH = 69
constant GOTOKEN_FOR = 70
constant GOTOKEN_FUNC = 71
constant GOTOKEN_GO = 72
constant GOTOKEN_GOTO = 73
constant GOTOKEN_IF = 74
constant GOTOKEN_IMPORT = 75
constant GOTOKEN_INTERFACE = 76
constant GOTOKEN_MAP = 77
constant GOTOKEN_PACKAGE = 78
constant GOTOKEN_RANGE = 79
constant GOTOKEN_RETURN = 80
constant GOTOKEN_SELECT = 81
constant GOTOKEN_STRUCT = 82
constant GOTOKEN_SWITCH = 83
constant GOTOKEN_TYPE = 84
constant GOTOKEN_VAR = 85
constant GOTOKEN_TILDE = 88
constant GOTOKEN_NO_POS = 0
constant GOTOKEN_LOWEST_PREC = 0
constant GOTOKEN_UNARY_PREC = 6
constant GOTOKEN_HIGHEST_PREC = 7

record GoPosition {
    filename: string,
    offset: integer,
    line: integer,
    column: integer,
}

record GoLineInfo {
    offset: integer,
    filename: string,
    line: integer,
    column: integer,
}

record GoFile {
    name: string,
    base: integer,
    size: integer,
    lines: [integer],
    infos: [GoLineInfo],
}

record GoFileSet {
    base: integer,
    files: [GoFile],
}

function gotoken_token_string(tok: GoToken) -> string {
    if tok < 0 or tok >= 89 then {
        return "token(" + string(tok) + ")"
    }
    let names: [string] = [
        "ILLEGAL", "EOF", "COMMENT", "", "IDENT", "INT", "FLOAT", "IMAG",
        "CHAR", "STRING", "", "", "+", "-", "*", "/",
        "%", "&", "|", "^", "<<", ">>", "&^", "+=",
        "-=", "*=", "/=", "%=", "&=", "|=", "^=", "<<=",
        ">>=", "&^=", "&&", "||", "<-", "++", "--", "==",
        "<", ">", "=", "!", "!=", "<=", ">=", ":=",
        "...", "(", "[", "{{", ",", ".", ")", "]",
        "}}", ";", ":", "", "", "break", "case", "chan",
        "const", "continue", "default", "defer", "else", "fallthrough", "for", "func",
        "go", "goto", "if", "import", "interface", "map", "package", "range",
        "return", "select", "struct", "switch", "type", "var", "", "",
        "~",
    ]
    let name = names[tok]
    if name.length() == 0 then {
        return "token(" + string(tok) + ")"
    }
    return name
}

function gotoken_token_is_literal(tok: GoToken) -> boolean {
    return tok > GOTOKEN_IDENT - 1 and tok < 10
}

function gotoken_token_is_operator(tok: GoToken) -> boolean {
    return (tok > 11 and tok < 59) or tok == GOTOKEN_TILDE
}

function gotoken_token_is_keyword(tok: GoToken) -> boolean {
    return tok > 60 and tok < 86
}

function gotoken_token_precedence(tok: GoToken) -> integer {
    if tok == GOTOKEN_LOR then { return 1 }
    if tok == GOTOKEN_LAND then { return 2 }
    if tok == GOTOKEN_EQL or tok == GOTOKEN_NEQ or tok == GOTOKEN_LSS or tok == GOTOKEN_LEQ or tok == GOTOKEN_GTR or tok == GOTOKEN_GEQ then { return 3 }
    if tok == GOTOKEN_ADD or tok == GOTOKEN_SUB or tok == GOTOKEN_OR or tok == GOTOKEN_XOR then { return 4 }
    if tok == GOTOKEN_MUL or tok == GOTOKEN_QUO or tok == GOTOKEN_REM or tok == GOTOKEN_SHL or tok == GOTOKEN_SHR or tok == GOTOKEN_AND or tok == GOTOKEN_AND_NOT then { return 5 }
    return GOTOKEN_LOWEST_PREC
}

function gotoken_lookup(ident: string) -> GoToken {
    if ident == "break" then { return GOTOKEN_BREAK }
    if ident == "case" then { return GOTOKEN_CASE }
    if ident == "chan" then { return GOTOKEN_CHAN }
    if ident == "const" then { return GOTOKEN_CONST }
    if ident == "continue" then { return GOTOKEN_CONTINUE }
    if ident == "default" then { return GOTOKEN_DEFAULT }
    if ident == "defer" then { return GOTOKEN_DEFER }
    if ident == "else" then { return GOTOKEN_ELSE }
    if ident == "fallthrough" then { return GOTOKEN_FALLTHROUGH }
    if ident == "for" then { return GOTOKEN_FOR }
    if ident == "func" then { return GOTOKEN_FUNC }
    if ident == "go" then { return GOTOKEN_GO }
    if ident == "goto" then { return GOTOKEN_GOTO }
    if ident == "if" then { return GOTOKEN_IF }
    if ident == "import" then { return GOTOKEN_IMPORT }
    if ident == "interface" then { return GOTOKEN_INTERFACE }
    if ident == "map" then { return GOTOKEN_MAP }
    if ident == "package" then { return GOTOKEN_PACKAGE }
    if ident == "range" then { return GOTOKEN_RANGE }
    if ident == "return" then { return GOTOKEN_RETURN }
    if ident == "select" then { return GOTOKEN_SELECT }
    if ident == "struct" then { return GOTOKEN_STRUCT }
    if ident == "switch" then { return GOTOKEN_SWITCH }
    if ident == "type" then { return GOTOKEN_TYPE }
    if ident == "var" then { return GOTOKEN_VAR }
    return GOTOKEN_IDENT
}

function gotoken_is_keyword_name(name: string) -> boolean {
    return gotoken_lookup(name) != GOTOKEN_IDENT
}

function gotoken_is_exported(name: string) -> boolean {
    if name.length() == 0 then {
        return false
    }
    return unicode.is_upper(name[0])
}

function gotoken_is_identifier(name: string) -> boolean {
    if name.length() == 0 or gotoken_is_keyword_name(name) then {
        return false
    }
    let mutable index = 0
    while index < name.length() {
        let ch = name[index]
        if unicode.is_letter(ch) or ch == '_' then {
            index += 1
        } else if index > 0 and unicode.is_decimal_digit(ch) then {
            index += 1
        } else {
            return false
        }
    }
    return true
}

function gotoken_pos_is_valid(p: GoPos) -> boolean {
    return p != GOTOKEN_NO_POS
}

// --- Position ---

function gotoken_position_is_valid(pos: GoPosition) -> boolean {
    return pos.line > 0
}

function gotoken_position_string(pos: GoPosition) -> string {
    let mutable text = pos.filename
    if pos.line > 0 then {
        if text.length() > 0 then {
            text = text + ":"
        }
        text = text + string(pos.line)
        if pos.column != 0 then {
            text = text + ":" + string(pos.column)
        }
    }
    if text.length() == 0 then {
        text = "-"
    }
    return text
}

// --- File line tables ---

function gotoken_search_ints(lines: [integer], x: integer) -> integer {
    let mutable low = 0
    let mutable high = lines.length()
    while low < high {
        let middle = low + (high - low) / 2
        if lines[middle] <= x then {
            low = middle + 1
        } else {
            high = middle
        }
    }
    return low - 1
}

function gotoken_search_line_infos(infos: [GoLineInfo], x: integer) -> integer {
    let mutable low = 0
    let mutable high = infos.length()
    while low < high {
        let middle = low + (high - low) / 2
        if infos[middle].offset <= x then {
            low = middle + 1
        } else {
            high = middle
        }
    }
    return low - 1
}

function gotoken_file_fix_offset(file: GoFile, offset: integer) -> integer {
    if offset < 0 then { return 0 }
    if offset > file.size then { return file.size }
    return offset
}

function gotoken_file_pos(file: GoFile, offset: integer) -> GoPos {
    return file.base + gotoken_file_fix_offset(file, offset)
}

function gotoken_file_offset(file: GoFile, p: GoPos) -> integer {
    return gotoken_file_fix_offset(file, p - file.base)
}

function gotoken_file_unpack(file: GoFile, offset: integer, adjusted: boolean) -> GoPosition {
    let mutable filename = file.name
    let mutable line = 0
    let mutable column = 0
    let i = gotoken_search_ints(file.lines, offset)
    if i >= 0 then {
        line = i + 1
        column = offset - file.lines[i] + 1
    }
    if adjusted and file.infos.length() > 0 then {
        let j = gotoken_search_line_infos(file.infos, offset)
        if j >= 0 then {
            let alt = file.infos[j]
            filename = alt.filename
            let k = gotoken_search_ints(file.lines, alt.offset)
            if k >= 0 then {
                let distance = line - (k + 1)
                line = alt.line + distance
                if alt.column == 0 then {
                    column = 0
                } else if distance == 0 then {
                    column = alt.column + (offset - alt.offset)
                }
            }
        }
    }
    return GoPosition(filename: filename, offset: offset, line: line, column: column)
}

function gotoken_file_position_for(file: GoFile, p: GoPos, adjusted: boolean) -> GoPosition {
    let offset = gotoken_file_fix_offset(file, p - file.base)
    return gotoken_file_unpack(file, offset, adjusted)
}

function gotoken_file_position(file: GoFile, p: GoPos) -> GoPosition {
    return gotoken_file_position_for(file, p, true)
}

function gotoken_file_line(file: GoFile, p: GoPos) -> integer {
    return gotoken_file_position(file, p).line
}

function gotoken_file_name(file: GoFile) -> string {
    return file.name
}

function gotoken_file_base(file: GoFile) -> integer {
    return file.base
}

function gotoken_file_size(file: GoFile) -> integer {
    return file.size
}

function gotoken_file_end(file: GoFile) -> GoPos {
    return file.base + file.size
}

function gotoken_file_string(file: GoFile) -> string {
    return file.name + "(" + string(file.base) + "-" + string(file.base + file.size) + ")"
}

function gotoken_file_line_count(file: GoFile) -> integer {
    return file.lines.length()
}

function gotoken_file_lines(file: GoFile) -> [integer] {
    let mutable result: [integer] = []
    let mutable index = 0
    while index < file.lines.length() {
        result.push(file.lines[index])
        index += 1
    }
    return result
}

function gotoken_file_add_line(mutable file: GoFile, offset: integer) {
    let count = file.lines.length()
    if (count == 0 or file.lines[count - 1] < offset) and offset < file.size then {
        file.lines.push(offset)
    }
}

function gotoken_file_merge_line(mutable file: GoFile, line: integer) {
    if line < 1 then {
        _runtime_fail("gotoken: invalid line number (should be >= 1)")
    }
    if line >= file.lines.length() then {
        _runtime_fail("gotoken: invalid line number (should be < line count)")
    }
    let mutable index = line
    while index < file.lines.length() - 1 {
        file.lines[index] = file.lines[index + 1]
        index += 1
    }
    file.lines.pop()
}

function gotoken_file_set_lines(mutable file: GoFile, lines: [integer]) -> boolean {
    let mutable index = 0
    while index < lines.length() {
        if (index > 0 and lines[index] <= lines[index - 1]) or file.size <= lines[index] then {
            return false
        }
        index += 1
    }
    let mutable copy: [integer] = []
    index = 0
    while index < lines.length() {
        copy.push(lines[index])
        index += 1
    }
    file.lines = copy
    return true
}

function gotoken_file_set_lines_for_content(mutable file: GoFile, content: Bytes) {
    let mutable lines: [integer] = []
    let mutable line = 0
    let mutable offset = 0
    while offset < _runtime_bytes_length(content) {
        if line >= 0 then {
            lines.push(line)
        }
        line = -1
        if _runtime_bytes_get(content, offset) == 10 then {
            line = offset + 1
        }
        offset += 1
    }
    file.lines = lines
}

function gotoken_file_line_start(file: GoFile, line: integer) -> GoPos {
    if line < 1 then {
        _runtime_fail("gotoken: invalid line number (should be >= 1)")
    }
    if line > file.lines.length() then {
        _runtime_fail("gotoken: invalid line number (should be < line count)")
    }
    return file.base + file.lines[line - 1]
}

function gotoken_file_add_line_column_info(mutable file: GoFile, offset: integer, filename: string, line: integer, column: integer) {
    let count = file.infos.length()
    if (count == 0 or file.infos[count - 1].offset < offset) and offset < file.size then {
        file.infos.push(GoLineInfo(offset: offset, filename: filename, line: line, column: column))
    }
}

function gotoken_file_add_line_info(mutable file: GoFile, offset: integer, filename: string, line: integer) {
    gotoken_file_add_line_column_info(file, offset, filename, line, 1)
}

// --- FileSet ---

function gotoken_new_file_set() -> GoFileSet {
    return GoFileSet(base: 1, files: [])
}

function gotoken_fileset_base(fileset: GoFileSet) -> integer {
    return fileset.base
}

function gotoken_fileset_add_file(mutable fileset: GoFileSet, filename: string, base: integer, size: integer) -> GoFile {
    let mutable actual_base = base
    if actual_base < 0 then {
        actual_base = fileset.base
    }
    if actual_base < fileset.base then {
        _runtime_fail("gotoken: invalid base (should be >= file set base)")
    }
    if size < 0 then {
        _runtime_fail("gotoken: invalid size (should be >= 0)")
    }
    let file = GoFile(name: filename, base: actual_base, size: size, lines: [0], infos: [])
    fileset.files.push(file)
    fileset.base = actual_base + size + 1
    return file
}

function gotoken_fileset_add_existing_files(mutable fileset: GoFileSet, files: [GoFile]) {
    let mutable index = 0
    while index < files.length() {
        let file = files[index]
        let mutable present = false
        let mutable j = 0
        while j < fileset.files.length() {
            if fileset.files[j].base == file.base and fileset.files[j].name == file.name and fileset.files[j].size == file.size then {
                present = true
            }
            j += 1
        }
        if not present then {
            fileset.files.push(file)
        }
        if file.base + file.size + 1 > fileset.base then {
            fileset.base = file.base + file.size + 1
        }
        index += 1
    }
}

function gotoken_fileset_remove_file(mutable fileset: GoFileSet, file: GoFile) {
    let mutable index = 0
    while index < fileset.files.length() {
        if fileset.files[index].base == file.base and fileset.files[index].name == file.name and fileset.files[index].size == file.size then {
            let mutable j = index
            while j < fileset.files.length() - 1 {
                fileset.files[j] = fileset.files[j + 1]
                j += 1
            }
            fileset.files.pop()
            return
        }
        index += 1
    }
}

function gotoken_fileset_file(fileset: GoFileSet, p: GoPos) -> Option<GoFile> {
    if p == 0 then {
        return Option.none
    }
    let mutable index = 0
    while index < fileset.files.length() {
        let file = fileset.files[index]
        if file.base <= p and p <= file.base + file.size then {
            return Option.some(value: file)
        }
        index += 1
    }
    return Option.none
}

function gotoken_fileset_position_for(fileset: GoFileSet, p: GoPos, adjusted: boolean) -> GoPosition {
    if p != 0 then {
        when gotoken_fileset_file(fileset, p) is {
            Option.some(value: file) => { return gotoken_file_position_for(file, p, adjusted) }
            Option.none => { }
        }
    }
    return GoPosition(filename: "", offset: 0, line: 0, column: 0)
}

function gotoken_fileset_position(fileset: GoFileSet, p: GoPos) -> GoPosition {
    return gotoken_fileset_position_for(fileset, p, true)
}

function gotoken_fileset_iterate(fileset: GoFileSet, yield: function(GoFile) -> boolean) {
    let mutable sorted: [GoFile] = []
    let mutable index = 0
    while index < fileset.files.length() {
        sorted.push(fileset.files[index])
        index += 1
    }
    // insertion sort by base (ascending)
    let mutable i = 1
    while i < sorted.length() {
        let value = sorted[i]
        let mutable j = i
        while j > 0 and value.base < sorted[j - 1].base {
            sorted[j] = sorted[j - 1]
            j -= 1
        }
        sorted[j] = value
        i += 1
    }
    index = 0
    let mutable keep_going = true
    while index < sorted.length() and keep_going {
        keep_going = yield(sorted[index])
        index += 1
    }
}

// ---- FileSet serialization (io.Writer/io.Reader byte buffers) ----

function gotoken_append_u32_be(out: Bytes, value: integer) {
    bytes.append(out, (value >> 24) & 255)
    bytes.append(out, (value >> 16) & 255)
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, value & 255)
}

function gotoken_read_u32_be(data: Bytes, offset: integer) -> integer {
    return ((_runtime_bytes_get(data, offset) & 255) << 24) | ((_runtime_bytes_get(data, offset + 1) & 255) << 16) | ((_runtime_bytes_get(data, offset + 2) & 255) << 8) | (_runtime_bytes_get(data, offset + 3) & 255)
}

// FileSet.Write encodes the file set as big-endian fields into a Bytes buffer:
// version(1), base, file count, then per file: name, base, size, line count,
// line offsets, info count, and per info: offset, filename, line, column.
function gotoken_fileset_write(fileset: GoFileSet) -> Bytes {
    let out = bytes.new()
    bytes.append(out, 1)
    gotoken_append_u32_be(out, fileset.base)
    gotoken_append_u32_be(out, fileset.files.length())
    let mutable i = 0
    while i < fileset.files.length() {
        let file = fileset.files[i]
        let name_bytes = bytes.from_string(file.name)
        gotoken_append_u32_be(out, bytes.length(name_bytes))
        bytes.append_bytes(out, name_bytes)
        gotoken_append_u32_be(out, file.base)
        gotoken_append_u32_be(out, file.size)
        gotoken_append_u32_be(out, file.lines.length())
        let mutable l = 0
        while l < file.lines.length() {
            gotoken_append_u32_be(out, file.lines[l])
            l += 1
        }
        gotoken_append_u32_be(out, file.infos.length())
        let mutable k = 0
        while k < file.infos.length() {
            let info = file.infos[k]
            gotoken_append_u32_be(out, info.offset)
            let info_name = bytes.from_string(info.filename)
            gotoken_append_u32_be(out, bytes.length(info_name))
            bytes.append_bytes(out, info_name)
            gotoken_append_u32_be(out, info.line)
            gotoken_append_u32_be(out, info.column)
            k += 1
        }
        i += 1
    }
    return out
}

function gotoken_fileset_read(data: Bytes) -> Result<GoFileSet, Error> {
    if bytes.length(data) < 9 or (_runtime_bytes_get(data, 0) & 255) != 1 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "token: invalid FileSet encoding"))
    }
    let mutable pos = 1
    let base = gotoken_read_u32_be(data, pos)
    pos += 4
    let count = gotoken_read_u32_be(data, pos)
    pos += 4
    let mutable files: [GoFile] = []
    let mutable i = 0
    while i < count {
        let name_len = gotoken_read_u32_be(data, pos)
        pos += 4
        if pos + name_len > bytes.length(data) then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "token: truncated FileSet"))
        }
        let name_bytes = bytes.slice(data, pos, pos + name_len)
        pos += name_len
        let mutable name = ""
        when bytes.to_string(name_bytes) is {
            Result.ok(value: text) => { name = text }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        let file_base = gotoken_read_u32_be(data, pos)
        pos += 4
        let file_size = gotoken_read_u32_be(data, pos)
        pos += 4
        let line_count = gotoken_read_u32_be(data, pos)
        pos += 4
        if pos + line_count * 4 > bytes.length(data) then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "token: truncated FileSet lines"))
        }
        let mutable lines: [integer] = []
        let mutable l = 0
        while l < line_count {
            lines.push(gotoken_read_u32_be(data, pos))
            pos += 4
            l += 1
        }
        let info_count = gotoken_read_u32_be(data, pos)
        pos += 4
        let mutable infos: [GoLineInfo] = []
        let mutable k = 0
        while k < info_count {
            let offset = gotoken_read_u32_be(data, pos)
            pos += 4
            let info_name_len = gotoken_read_u32_be(data, pos)
            pos += 4
            if pos + info_name_len + 8 > bytes.length(data) then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "token: truncated FileSet infos"))
            }
            let info_name_bytes = bytes.slice(data, pos, pos + info_name_len)
            pos += info_name_len
            let mutable info_name = ""
            when bytes.to_string(info_name_bytes) is {
                Result.ok(value: text) => { info_name = text }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            let line = gotoken_read_u32_be(data, pos)
            pos += 4
            let column = gotoken_read_u32_be(data, pos)
            pos += 4
            infos.push(GoLineInfo(offset: offset, filename: info_name, line: line, column: column))
            k += 1
        }
        files.push(GoFile(name: name, base: file_base, size: file_size, lines: lines, infos: infos))
        i += 1
    }
    return Result.ok(value: GoFileSet(base: base, files: files))
}
