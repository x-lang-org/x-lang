// X standard library: text scanner (module goscan)
//
// Implements the public surface of Go's text/scanner package.  A GoScanner
// tokenizes UTF-8 text into identifiers, numbers, character literals, string
// literals, raw strings and comments according to a mode bitmask; other
// characters are returned as their Unicode scalar value.

module goscan

import errors
import unicode

constant GOSCAN_EOF = -1
constant GOSCAN_IDENT = -2
constant GOSCAN_INT = -3
constant GOSCAN_FLOAT = -4
constant GOSCAN_CHAR = -5
constant GOSCAN_STRING = -6
constant GOSCAN_RAW_STRING = -7
constant GOSCAN_COMMENT = -8
constant GOSCAN_SCAN_IDENTS = 4
constant GOSCAN_SCAN_INTS = 8
constant GOSCAN_SCAN_FLOATS = 16
constant GOSCAN_SCAN_CHARS = 32
constant GOSCAN_SCAN_STRINGS = 64
constant GOSCAN_SCAN_RAW_STRINGS = 128
constant GOSCAN_SCAN_COMMENTS = 256
constant GOSCAN_SKIP_COMMENTS = 512
constant GOSCAN_GO_TOKENS = 1012
constant GOSCAN_GO_WHITESPACE = 4294977024
constant GOSCAN_WHITESPACE_TAB = 512
constant GOSCAN_WHITESPACE_NEWLINE = 1024
constant GOSCAN_WHITESPACE_RETURN = 8192
constant GOSCAN_WHITESPACE_SPACE = 4294967296

record GoScanPosition {
    filename: string,
    offset: integer,
    line: integer,
    column: integer,
}

record GoScanner {
    text: string,
    length: integer,
    offset: integer,
    line: integer,
    column: integer,
    mode: integer,
    whitespace: integer,
    filename: string,
    error_count: integer,
    last_token: string,
    last_token_pos: integer,
    peek_char: integer,
    has_peek: boolean,
}

function goscan_position_is_valid(pos: GoScanPosition) -> boolean {
    return pos.line > 0
}

function goscan_position_string(pos: GoScanPosition) -> string {
    let mutable s = pos.filename
    if s.length() == 0 then {
        s = "<input>"
    }
    if pos.line > 0 then {
        s = s + ":" + string(pos.line) + ":" + string(pos.column)
    }
    return s
}

function goscan_token_string(tok: integer) -> string {
    if tok == GOSCAN_EOF then { return "GOSCAN_EOF" }
    if tok == GOSCAN_IDENT then { return "Ident" }
    if tok == GOSCAN_INT then { return "Int" }
    if tok == GOSCAN_FLOAT then { return "Float" }
    if tok == GOSCAN_CHAR then { return "Char" }
    if tok == GOSCAN_STRING then { return "String" }
    if tok == GOSCAN_RAW_STRING then { return "RawString" }
    if tok == GOSCAN_COMMENT then { return "Comment" }
    return "'" + string(tok as character) + "'"
}

function goscan_new(text: string, mode: integer = GOSCAN_GO_TOKENS) -> GoScanner {
    let mutable start = 0
    // discard a leading UTF-8 BOM encoded as scalar U+FEFF
    if text.length() > 0 and (text[0] as integer) == 65279 then {
        start = 1
    }
    let mutable scanner = GoScanner(text: text, length: text.length(), offset: start, line: 1, column: 1, mode: mode, whitespace: GOSCAN_GO_WHITESPACE, filename: "", error_count: 0, last_token: "", last_token_pos: start, peek_char: 0, has_peek: false)
    if start > 0 then {
        scanner.column = 0
    }
    return scanner
}

function goscan_error(mutable scanner: GoScanner, message: string) {
    scanner.error_count += 1
}

function goscan_peek(mutable scanner: GoScanner) -> integer {
    if scanner.has_peek then {
        return scanner.peek_char
    }
    if scanner.offset >= scanner.length then {
        return GOSCAN_EOF
    }
    scanner.peek_char = scanner.text[scanner.offset] as integer
    scanner.has_peek = true
    return scanner.peek_char
}

function goscan_next(mutable scanner: GoScanner) -> integer {
    let mutable ch = GOSCAN_EOF
    if scanner.has_peek then {
        ch = scanner.peek_char
        scanner.has_peek = false
    } else if scanner.offset < scanner.length then {
        ch = scanner.text[scanner.offset] as integer
    } else {
        return GOSCAN_EOF
    }
    let scalar = scanner.text[scanner.offset]
    scanner.offset += 1
    if scalar == '\n' then {
        scanner.line += 1
        scanner.column = 1
    } else {
        scanner.column += 1
    }
    return ch
}

function goscan_is_whitespace(scanner: GoScanner, code: integer) -> boolean {
    if code < 0 or code >= 63 then {
        return false
    }
    let bit = 1 << code
    return (scanner.whitespace & bit) != 0
}

function goscan_is_ident_start(code: integer) -> boolean {
    if code == '_' then { return true }
    if code < 128 then {
        return (code >= 65 and code <= 90) or (code >= 97 and code <= 122)
    }
    return unicode.is_letter(code as character)
}

function goscan_is_ident_continue(code: integer) -> boolean {
    if code == '_' then { return true }
    if code < 128 then {
        return (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or (code >= 48 and code <= 57)
    }
    return unicode.is_letter(code as character) or unicode.is_decimal_digit(code as character)
}

function goscan_is_decimal(code: integer) -> boolean {
    return code >= 48 and code <= 57
}

function goscan_is_hex(code: integer) -> boolean {
    return (code >= 48 and code <= 57) or (code >= 65 and code <= 70) or (code >= 97 and code <= 102)
}

function goscan_scan(mutable scanner: GoScanner) -> integer {
    let mutable code = goscan_next(scanner)
    while code != GOSCAN_EOF and goscan_is_whitespace(scanner, code) {
        code = goscan_next(scanner)
    }
    let start = scanner.offset - 1
    if code == GOSCAN_EOF then {
        scanner.last_token = ""
        scanner.last_token_pos = start
        return GOSCAN_EOF
    }
    // comments
    if code == 47 then {
        let next = goscan_peek(scanner)
        if next == 47 then {
            goscan_next(scanner)
            let mutable stop = false
            while not stop {
                let c = goscan_peek(scanner)
                if c == GOSCAN_EOF then {
                    stop = true
                } else {
                    goscan_next(scanner)
                    if c == 10 then {
                        stop = true
                    }
                }
            }
            scanner.last_token = scanner.text[from start until scanner.offset - 1]
            scanner.last_token_pos = start
            if (scanner.mode & GOSCAN_SKIP_COMMENTS) != 0 then {
                return goscan_scan(scanner)
            }
            if (scanner.mode & GOSCAN_SCAN_COMMENTS) != 0 then {
                return GOSCAN_COMMENT
            }
            scanner.last_token = ""
            scanner.last_token_pos = start
            return goscan_scan(scanner)
        }
        if next == 42 then {
            goscan_next(scanner)
            let mutable closed = false
            while not closed {
                let c = goscan_next(scanner)
                if c == GOSCAN_EOF then {
                    goscan_error(scanner, "comment not terminated")
                    closed = true
                } else if c == 42 and goscan_peek(scanner) == 47 then {
                    goscan_next(scanner)
                    closed = true
                }
            }
            scanner.last_token = scanner.text[from start until scanner.offset - 1]
            scanner.last_token_pos = start
            if (scanner.mode & GOSCAN_SKIP_COMMENTS) != 0 then {
                return goscan_scan(scanner)
            }
            if (scanner.mode & GOSCAN_SCAN_COMMENTS) != 0 then {
                return GOSCAN_COMMENT
            }
            scanner.last_token = ""
            return goscan_scan(scanner)
        }
    }
    // identifiers (with mode bit ScanIdents)
    if (scanner.mode & GOSCAN_SCAN_IDENTS) != 0 and goscan_is_ident_start(code) then {
        let mutable stop = false
        while not stop {
            let c = goscan_peek(scanner)
            if c != GOSCAN_EOF and goscan_is_ident_continue(c) then {
                goscan_next(scanner)
            } else {
                stop = true
            }
        }
        scanner.last_token = scanner.text[from start until scanner.offset]
        scanner.last_token_pos = start
        return GOSCAN_IDENT
    }
    // numbers
    if (scanner.mode & GOSCAN_SCAN_FLOATS) != 0 or (scanner.mode & GOSCAN_SCAN_INTS) != 0 then {
        if goscan_is_decimal(code) or (code == 46 and goscan_is_decimal(goscan_peek(scanner))) then {
            return goscan_scan_number(scanner, start, code)
        }
    }
    // string literal
    if code == 34 and (scanner.mode & GOSCAN_SCAN_STRINGS) != 0 then {
        let mutable closed = false
        while not closed {
            let c = goscan_next(scanner)
            if c == GOSCAN_EOF or c == 10 then {
                goscan_error(scanner, "string not terminated")
                closed = true
            } else if c == '\\' then {
                goscan_next(scanner)
            } else if c == 34 then {
                closed = true
            }
        }
        scanner.last_token = scanner.text[from start until scanner.offset]
        scanner.last_token_pos = start
        return GOSCAN_STRING
    }
    // raw string literal
    if code == 96 and (scanner.mode & GOSCAN_SCAN_RAW_STRINGS) != 0 then {
        let mutable closed = false
        while not closed {
            let c = goscan_next(scanner)
            if c == GOSCAN_EOF then {
                goscan_error(scanner, "raw string not terminated")
                closed = true
            } else if c == 96 then {
                closed = true
            }
        }
        scanner.last_token = scanner.text[from start until scanner.offset]
        scanner.last_token_pos = start
        return GOSCAN_RAW_STRING
    }
    // character literal
    if code == 39 and (scanner.mode & GOSCAN_SCAN_CHARS) != 0 then {
        let mutable closed = false
        while not closed {
            let c = goscan_next(scanner)
            if c == GOSCAN_EOF or c == 10 then {
                goscan_error(scanner, "char literal not terminated")
                closed = true
            } else if c == '\\' then {
                goscan_next(scanner)
            } else if c == 39 then {
                closed = true
            }
        }
        scanner.last_token = scanner.text[from start until scanner.offset]
        scanner.last_token_pos = start
        return GOSCAN_CHAR
    }
    scanner.last_token = string(code as character)
    scanner.last_token_pos = start
    return code
}

function goscan_scan_number(mutable scanner: GoScanner, start: integer, first: integer) -> integer {
    let mutable is_float = false
    let enable_floats = (scanner.mode & GOSCAN_SCAN_FLOATS) != 0
    let mutable code = first
    if code == 48 then {
        let next = goscan_peek(scanner)
        if next == 120 or next == 88 then {
            goscan_next(scanner)
            let mutable digits = 0
            while goscan_is_hex(goscan_peek(scanner)) {
                goscan_next(scanner)
                digits += 1
            }
            if digits == 0 then {
                goscan_error(scanner, "hexadecimal literal has no digits")
            }
            let mutable hex_float = false
            if enable_floats and goscan_peek(scanner) == 46 then {
                hex_float = true
                goscan_next(scanner)
                while goscan_is_hex(goscan_peek(scanner)) {
                    goscan_next(scanner)
                }
            }
            if enable_floats and (goscan_peek(scanner) == 112 or goscan_peek(scanner) == 80) then {
                hex_float = true
                goscan_next(scanner)
                if goscan_peek(scanner) == 43 or goscan_peek(scanner) == 45 then {
                    goscan_next(scanner)
                }
                while goscan_is_decimal(goscan_peek(scanner)) {
                    goscan_next(scanner)
                }
            }
            scanner.last_token = scanner.text[from start until scanner.offset]
            scanner.last_token_pos = start
            if hex_float then { return GOSCAN_FLOAT }
            return GOSCAN_INT
        }
        if next == 98 or next == 66 then {
            goscan_next(scanner)
            while goscan_peek(scanner) == 48 or goscan_peek(scanner) == 49 {
                goscan_next(scanner)
            }
            scanner.last_token = scanner.text[from start until scanner.offset]
            scanner.last_token_pos = start
            return GOSCAN_INT
        }
        if next == 111 or next == 79 then {
            goscan_next(scanner)
            while goscan_peek(scanner) >= 48 and goscan_peek(scanner) <= 55 {
                goscan_next(scanner)
            }
            scanner.last_token = scanner.text[from start until scanner.offset]
            scanner.last_token_pos = start
            return GOSCAN_INT
        }
    }
    let mutable stop = false
    while not stop {
        let c = goscan_peek(scanner)
        if goscan_is_decimal(c) or c == 95 then {
            goscan_next(scanner)
        } else if enable_floats and c == 46 then {
            is_float = true
            goscan_next(scanner)
        } else if enable_floats and (c == 101 or c == 69) then {
            is_float = true
            goscan_next(scanner)
            let sign = goscan_peek(scanner)
            if sign == 43 or sign == 45 then {
                goscan_next(scanner)
            }
        } else {
            stop = true
        }
    }
    scanner.last_token = scanner.text[from start until scanner.offset]
    scanner.last_token_pos = start
    if enable_floats and is_float then { return GOSCAN_FLOAT }
    return GOSCAN_INT
}

function goscan_token_text(scanner: GoScanner) -> string {
    return scanner.last_token
}

function goscan_position(scanner: GoScanner) -> GoScanPosition {
    return GoScanPosition(filename: scanner.filename, offset: scanner.offset, line: scanner.line, column: scanner.column)
}

function goscan_is_valid(scanner: GoScanner) -> boolean {
    return scanner.line > 0
}
