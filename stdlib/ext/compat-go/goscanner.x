// X standard library: Go source scanner (module goscanner)
//
// Implements the public surface of Go's go/scanner package on top of the
// gotoken token set: scanning UTF-8 Go source text into identifiers, numeric
// and string/char literals, comments and operators, tracking line/column
// positions and reporting syntax errors.  Mode ScanComments retains comments
// as tokens; without it comments are skipped.

module goscanner

import errors
import gotoken
import unicode

constant GOSCANNER_SCAN_COMMENTS = 1

record GoScanError {
    pos: integer,
    msg: string,
}

record GoScannerState {
    text: string,
    length: integer,
    offset: integer,
    line: integer,
    column: integer,
    scan_comments: boolean,
    error_count: integer,
    errors: [GoScanError],
    token: integer,
    literal: string,
    token_pos: integer,
}

function goscanner_new(text: string, scan_comments: boolean = false) -> GoScannerState {
    let mutable start = 0
    if text.length() > 0 and (text[0] as integer) == 65279 then {
        // skip UTF-8 BOM
        start = 1
    }
    return GoScannerState(text: text, length: text.length(), offset: start, line: 1, column: 1, scan_comments: scan_comments, error_count: 0, errors: [], token: 0, literal: "", token_pos: start)
}

function goscanner_peek(scanner: GoScannerState) -> character {
    if scanner.offset >= scanner.length then {
        return '\u0000'
    }
    return scanner.text[scanner.offset]
}

function goscanner_peek_at(scanner: GoScannerState, ahead: integer) -> character {
    if scanner.offset + ahead >= scanner.length then {
        return '\u0000'
    }
    return scanner.text[scanner.offset + ahead]
}

function goscanner_advance(mutable scanner: GoScannerState) -> character {
    if scanner.offset >= scanner.length then {
        return '\u0000'
    }
    let ch = scanner.text[scanner.offset]
    scanner.offset += 1
    if ch == '\n' then {
        scanner.line += 1
        scanner.column = 1
    } else {
        scanner.column += 1
    }
    return ch
}

function goscanner_add_error(mutable scanner: GoScannerState, pos: integer, msg: string) {
    scanner.error_count += 1
    scanner.errors.push(GoScanError(pos: pos, msg: msg))
}

function goscanner_is_letter(ch: character) -> boolean {
    return unicode.is_letter(ch)
}

function goscanner_is_digit(ch: character) -> boolean {
    let code = ch as integer
    return code >= 48 and code <= 57
}

function goscanner_is_ident_start(ch: character) -> boolean {
    return goscanner_is_letter(ch) or ch == '_'
}

function goscanner_is_ident_continue(ch: character) -> boolean {
    return goscanner_is_letter(ch) or goscanner_is_digit(ch) or ch == '_'
}

function goscanner_is_hex(ch: character) -> boolean {
    let code = ch as integer
    return (code >= 48 and code <= 57) or (code >= 65 and code <= 70) or (code >= 97 and code <= 102)
}

function goscanner_skip_space(mutable scanner: GoScannerState) {
    let mutable stop = false
    while not stop and scanner.offset < scanner.length {
        let ch = goscanner_peek(scanner)
        if ch == ' ' or ch == '\t' or ch == '\r' or ch == '\n' then {
            goscanner_advance(scanner)
        } else {
            stop = true
        }
    }
}

function goscanner_scan(mutable scanner: GoScannerState) -> integer {
    scanner.literal = ""
    let mutable code = 0
    let mutable scanning = true
    while scanning {
        goscanner_skip_space(scanner)
        if scanner.offset >= scanner.length then {
            scanner.token = gotoken.EOF
            scanner.token_pos = scanner.offset
            return gotoken.EOF
        }
        let start = scanner.offset
        let start_line = scanner.line
        let start_column = scanner.column
        let ch = goscanner_peek(scanner)
        // comments
        if ch == '/' and goscanner_peek_at(scanner, 1) == '/' then {
            goscanner_advance(scanner)
            goscanner_advance(scanner)
            let mutable body = new_string_builder()
            body.append("//")
            let mutable comment_stop = false
            while not comment_stop and scanner.offset < scanner.length {
                let c = goscanner_peek(scanner)
                if c == '\n' then {
                    comment_stop = true
                } else {
                    body.append_char(goscanner_advance(scanner))
                }
            }
            scanner.literal = body.to_string()
            scanner.token_pos = start
            if scanner.scan_comments then {
                scanner.token = gotoken.COMMENT
                return gotoken.COMMENT
            }
            scanning = true
            continue
        }
        if ch == '/' and goscanner_peek_at(scanner, 1) == '*' then {
            goscanner_advance(scanner)
            goscanner_advance(scanner)
            let mutable body = new_string_builder()
            body.append("/*")
            let mutable closed = false
            while not closed {
                if scanner.offset >= scanner.length then {
                    goscanner_add_error(scanner, start, "comment not terminated")
                    closed = true
                } else {
                    let c = goscanner_advance(scanner)
                    body.append_char(c)
                    if c == '*' and goscanner_peek(scanner) == '/' then {
                        body.append_char(goscanner_advance(scanner))
                        closed = true
                    }
                }
            }
            scanner.literal = body.to_string()
            scanner.token_pos = start
            if scanner.scan_comments then {
                scanner.token = gotoken.COMMENT
                return gotoken.COMMENT
            }
            scanning = true
            continue
        }
        // identifier/keyword
        if goscanner_is_ident_start(ch) then {
            let mutable body = new_string_builder()
            body.append_char(goscanner_advance(scanner))
            let mutable ident_stop = false
            while not ident_stop and scanner.offset < scanner.length {
                let c = goscanner_peek(scanner)
                if goscanner_is_ident_continue(c) then {
                    body.append_char(goscanner_advance(scanner))
                } else {
                    ident_stop = true
                }
            }
            let text = body.to_string()
            scanner.literal = text
            scanner.token_pos = start
            scanner.token = gotoken.lookup(text)
            return scanner.token
        }
        // numbers
        if goscanner_is_digit(ch) or (ch == '.' and goscanner_is_digit(goscanner_peek_at(scanner, 1))) then {
            return goscanner_scan_number(scanner, start)
        }
        // string
        if ch == '"' then {
            return goscanner_scan_string(scanner, start, 34)
        }
        if ch == '`' then {
            return goscanner_scan_raw_string(scanner, start)
        }
        if ch == '\'' then {
            return goscanner_scan_char(scanner, start)
        }
        // operators and punctuation
        let mutable tok = goscanner_scan_operator(scanner)
        scanner.token_pos = start
        scanner.token = tok
        return tok
    }
    return gotoken.EOF
}

function goscanner_scan_operator(mutable scanner: GoScannerState) -> integer {
    let ch = goscanner_advance(scanner)
    let next = goscanner_peek(scanner)
    if ch == '+' then {
        if next == '+' then { goscanner_advance(scanner); return gotoken.INC }
        if next == '=' then { goscanner_advance(scanner); return gotoken.ADD_ASSIGN }
        return gotoken.ADD
    }
    if ch == '-' then {
        if next == '-' then { goscanner_advance(scanner); return gotoken.DEC }
        if next == '=' then { goscanner_advance(scanner); return gotoken.SUB_ASSIGN }
        return gotoken.SUB
    }
    if ch == '*' then {
        if next == '=' then { goscanner_advance(scanner); return gotoken.MUL_ASSIGN }
        return gotoken.MUL
    }
    if ch == '/' then {
        if next == '=' then { goscanner_advance(scanner); return gotoken.QUO_ASSIGN }
        return gotoken.QUO
    }
    if ch == '%' then {
        if next == '=' then { goscanner_advance(scanner); return gotoken.REM_ASSIGN }
        return gotoken.REM
    }
    if ch == '&' then {
        if next == '&' then { goscanner_advance(scanner); return gotoken.LAND }
        if next == '^' then {
            goscanner_advance(scanner)
            if goscanner_peek(scanner) == '=' then { goscanner_advance(scanner); return gotoken.AND_NOT_ASSIGN }
            return gotoken.AND_NOT
        }
        if next == '=' then { goscanner_advance(scanner); return gotoken.AND_ASSIGN }
        return gotoken.AND
    }
    if ch == '|' then {
        if next == '|' then { goscanner_advance(scanner); return gotoken.LOR }
        if next == '=' then { goscanner_advance(scanner); return gotoken.OR_ASSIGN }
        return gotoken.OR
    }
    if ch == '^' then {
        if next == '=' then { goscanner_advance(scanner); return gotoken.XOR_ASSIGN }
        return gotoken.XOR
    }
    if ch == '<' then {
        if next == '<' then {
            goscanner_advance(scanner)
            if goscanner_peek(scanner) == '=' then { goscanner_advance(scanner); return gotoken.SHL_ASSIGN }
            return gotoken.SHL
        }
        if next == '-' then { goscanner_advance(scanner); return gotoken.ARROW }
        if next == '=' then { goscanner_advance(scanner); return gotoken.LEQ }
        return gotoken.LSS
    }
    if ch == '>' then {
        if next == '>' then {
            goscanner_advance(scanner)
            if goscanner_peek(scanner) == '=' then { goscanner_advance(scanner); return gotoken.SHR_ASSIGN }
            return gotoken.SHR
        }
        if next == '=' then { goscanner_advance(scanner); return gotoken.GEQ }
        return gotoken.GTR
    }
    if ch == '=' then {
        if next == '=' then { goscanner_advance(scanner); return gotoken.EQL }
        return gotoken.ASSIGN
    }
    if ch == '!' then {
        if next == '=' then { goscanner_advance(scanner); return gotoken.NEQ }
        return gotoken.NOT
    }
    if ch == ':' then {
        if next == '=' then { goscanner_advance(scanner); return gotoken.DEFINE }
        return gotoken.COLON
    }
    if ch == '.' then {
        if next == '.' and goscanner_peek_at(scanner, 1) == '.' then {
            goscanner_advance(scanner)
            goscanner_advance(scanner)
            return gotoken.ELLIPSIS
        }
        return gotoken.PERIOD
    }
    if ch == '(' then { return gotoken.LPAREN }
    if ch == ')' then { return gotoken.RPAREN }
    if ch == '[' then { return gotoken.LBRACK }
    if ch == ']' then { return gotoken.RBRACK }
    if ch == '{' then { return gotoken.LBRACE }
    if ch == '}' then { return gotoken.RBRACE }
    if ch == ',' then { return gotoken.COMMA }
    if ch == ';' then { return gotoken.SEMICOLON }
    if ch == '~' then { return gotoken.TILDE }
    return gotoken.ILLEGAL
}

function goscanner_scan_number(mutable scanner: GoScannerState, start: integer) -> integer {
    let mutable is_float = false
    let mutable body = new_string_builder()
    body.append_char(goscanner_advance(scanner))
    let first = body.to_string()[0]
    // digit separators underscores are part of literals
    let mutable stop = false
    if first == '0' then {
        let n = goscanner_peek(scanner)
        if n == 'x' or n == 'X' then {
            body.append_char(goscanner_advance(scanner))
            while goscanner_is_hex(goscanner_peek(scanner)) or goscanner_peek(scanner) == '_' {
                body.append_char(goscanner_advance(scanner))
            }
            if goscanner_peek(scanner) == '.' then {
                is_float = true
                body.append_char(goscanner_advance(scanner))
                while goscanner_is_hex(goscanner_peek(scanner)) or goscanner_peek(scanner) == '_' {
                    body.append_char(goscanner_advance(scanner))
                }
            }
            if goscanner_peek(scanner) == 'p' or goscanner_peek(scanner) == 'P' then {
                is_float = true
                body.append_char(goscanner_advance(scanner))
                if goscanner_peek(scanner) == '+' or goscanner_peek(scanner) == '-' then {
                    body.append_char(goscanner_advance(scanner))
                }
                while goscanner_is_digit(goscanner_peek(scanner)) {
                    body.append_char(goscanner_advance(scanner))
                }
            }
            scanner.literal = body.to_string()
            scanner.token_pos = start
            if is_float then { return gotoken.FLOAT }
            return gotoken.INT
        }
        if n == 'b' or n == 'B' then {
            body.append_char(goscanner_advance(scanner))
            while goscanner_peek(scanner) == '0' or goscanner_peek(scanner) == '1' or goscanner_peek(scanner) == '_' {
                body.append_char(goscanner_advance(scanner))
            }
            scanner.literal = body.to_string()
            scanner.token_pos = start
            return gotoken.INT
        }
        if n == 'o' or n == 'O' then {
            body.append_char(goscanner_advance(scanner))
            while (goscanner_peek(scanner) >= '0' and goscanner_peek(scanner) <= '7') or goscanner_peek(scanner) == '_' {
                body.append_char(goscanner_advance(scanner))
            }
            scanner.literal = body.to_string()
            scanner.token_pos = start
            return gotoken.INT
        }
    }
    let mutable loop_stop = false
    while not loop_stop and scanner.offset < scanner.length {
        let c = goscanner_peek(scanner)
        if goscanner_is_digit(c) or c == '_' then {
            body.append_char(goscanner_advance(scanner))
        } else if c == '.' and not is_float then {
            is_float = true
            body.append_char(goscanner_advance(scanner))
        } else if c == 'e' or c == 'E' then {
            is_float = true
            body.append_char(goscanner_advance(scanner))
            let sign = goscanner_peek(scanner)
            if sign == '+' or sign == '-' then { body.append_char(goscanner_advance(scanner)) }
            while goscanner_is_digit(goscanner_peek(scanner)) {
                body.append_char(goscanner_advance(scanner))
            }
        } else {
            loop_stop = true
        }
    }
    let mutable suffix = goscanner_peek(scanner)
    if suffix == 'i' then {
        // imaginary literal
        body.append_char(goscanner_advance(scanner))
        scanner.literal = body.to_string()
        scanner.token_pos = start
        return gotoken.IMAG
    }
    scanner.literal = body.to_string()
    scanner.token_pos = start
    if is_float then { return gotoken.FLOAT }
    return gotoken.INT
}

function goscanner_scan_string(mutable scanner: GoScannerState, start: integer, quote_code: integer) -> integer {
    let mutable body = new_string_builder()
    body.append_char(goscanner_advance(scanner))
    let mutable closed = false
    while not closed {
        if scanner.offset >= scanner.length then {
            goscanner_add_error(scanner, start, "string not terminated")
            closed = true
        } else {
            let c = goscanner_advance(scanner)
            body.append_char(c)
            if c == '\\' and scanner.offset < scanner.length then {
                body.append_char(goscanner_advance(scanner))
            } else if (c as integer) == quote_code then {
                closed = true
            }
        }
    }
    scanner.literal = body.to_string()
    scanner.token_pos = start
    if quote_code == 34 then { return gotoken.STRING }
    return gotoken.CHAR
}

function goscanner_scan_char(mutable scanner: GoScannerState, start: integer) -> integer {
    return goscanner_scan_string(scanner, start, 39)
}

function goscanner_scan_raw_string(mutable scanner: GoScannerState, start: integer) -> integer {
    let mutable body = new_string_builder()
    body.append_char(goscanner_advance(scanner))
    let mutable closed = false
    while not closed {
        if scanner.offset >= scanner.length then {
            goscanner_add_error(scanner, start, "raw string literal not terminated")
            closed = true
        } else {
            let c = goscanner_advance(scanner)
            body.append_char(c)
            if c == '`' then { closed = true }
        }
    }
    scanner.literal = body.to_string()
    scanner.token_pos = start
    return gotoken.STRING
}

function goscanner_error_count(scanner: GoScannerState) -> integer {
    return scanner.error_count
}

record GoScannerErrorList {
    items: [GoScanError],
}

function goscanner_error_string(e: GoScanError) -> string {
    return "scanner: " + e.msg
}

function goscanner_error_list_add(mutable list: GoScannerErrorList, err: GoScanError) {
    list.items.push(err)
}

function goscanner_error_list_error(list: GoScannerErrorList) -> string {
    if list.items.length() == 0 then { return "" }
    let mutable out = list.items[0].msg
    let mutable i = 1
    while i < list.items.length() {
        out = out + "\n" + list.items[i].msg
        i += 1
    }
    return out
}

function goscanner_error_list_len(list: GoScannerErrorList) -> integer {
    return list.items.length()
}

function goscanner_error_list_reset(mutable list: GoScannerErrorList) {
    let mutable empty: [GoScanError] = []
    list.items = empty
}

function goscanner_error_list_remove_multiples(mutable list: GoScannerErrorList) {
    let mutable out: [GoScanError] = []
    let mutable seen: [string] = []
    let mutable i = 0
    while i < list.items.length() {
        let key = list.items[i].msg
        let mutable known = false
        let mutable j = 0
        while j < seen.length() {
            if seen[j] == key then { known = true }
            j += 1
        }
        if not known then {
            seen.push(key)
            out.push(list.items[i])
        }
        i += 1
    }
    list.items = out
}

function goscanner_error_list_sort(mutable list: GoScannerErrorList) {
    let mutable i = 1
    while i < list.items.length() {
        let value = list.items[i]
        let mutable j = i
        while j > 0 and value.pos < list.items[j - 1].pos {
            list.items[j] = list.items[j - 1]
            j -= 1
        }
        list.items[j] = value
        i += 1
    }
}

function goscanner_print_error(e: GoScanError) -> string {
    return goscanner_error_string(e)
}

function goscanner_scanner_init(text: string, scan_comments: boolean) -> GoScannerState {
    return goscanner_new(text, scan_comments)
}

function goscanner_scanner_end(scanner: GoScannerState) -> integer {
    return scanner.token_pos
}

function goscanner_error_list_less(list: GoScannerErrorList, i: integer, j: integer) -> boolean {
    if list.items[i].pos != list.items[j].pos then {
        return list.items[i].pos < list.items[j].pos
    }
    return list.items[i].msg < list.items[j].msg
}

function goscanner_error_list_swap(mutable list: GoScannerErrorList, i: integer, j: integer) {
    let temp = list.items[i]
    list.items[i] = list.items[j]
    list.items[j] = temp
}
