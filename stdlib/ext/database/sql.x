// X standard library: database/sql style database access (module sql)
//
// Implements a genuine in-memory database engine with a database/sql shaped
// surface: connections (SqlDB), prepared statements (SqlStmt), transactions
// with snapshot commit/rollback (SqlTx), result sets (SqlRows/SqlRow),
// nullable column types, and driver value helpers.  The built-in "mem"
// driver supports CREATE TABLE, DROP TABLE, INSERT, SELECT, UPDATE and DELETE
// with literal values and '?' parameter placeholders.

module sql

import bytes
import errors
import math
import parse
import strings

constant SQL_ERR_NO_ROWS = "sql: no rows in result set"
constant SQL_ERR_TX_DONE = "sql: transaction has already been committed or rolled back"
constant SQL_ERR_CONN_DONE = "sql: connection is already closed"

choice SqlValue {
    null_value,
    integer_value(value: integer),
    float_value(value: float),
    text_value(value: string),
    bytes_value(value: Bytes),
    boolean_value(value: boolean),
}

record SqlResult {
    last_insert_id: integer,
    rows_affected: integer,
}

record SqlNullString {
    string_value: string,
    valid: boolean,
}

record SqlNullInt64 {
    int64_value: integer,
    valid: boolean,
}

record SqlNullFloat64 {
    float64_value: float,
    valid: boolean,
}

record SqlNullBool {
    bool_value: boolean,
    valid: boolean,
}

record SqlNull {
    value: SqlValue,
    valid: boolean,
}

record SqlNullByte {
    byte_value: integer,
    valid: boolean,
}

record SqlNullInt16 {
    int16_value: integer,
    valid: boolean,
}

record SqlNullInt32 {
    int32_value: integer,
    valid: boolean,
}

record SqlNullTime {
    time_value: string,
    valid: boolean,
}

record SqlOut {
    dest: SqlValue,
    in: SqlValue,
}

record SqlTxOptions {
    isolation: integer,
    read_only: boolean,
}

record SqlColumnType {
    name: string,
    database_type_name: string,
    length: integer,
    has_length: boolean,
    decimal_precision: integer,
    decimal_scale: integer,
    has_decimal: boolean,
    nullable: boolean,
    has_nullable: boolean,
    scan_type: string,
}

record SqlConn {
    db: SqlDB,
    closed: boolean,
}

record SqlNamedValue {
    name: string,
    ordinal: integer,
    value: SqlValue,
}

record SqlTable {
    name: string,
    columns: [string],
    rows: [[SqlValue]],
}

record SqlDB {
    tables: [SqlTable],
    closed: boolean,
    last_insert_id: integer,
    max_open_conns: integer,
    max_idle_conns: integer,
    driver_name: string,
    conn_max_lifetime_ns: integer,
    conn_max_idle_time_ns: integer,
    opened_at_ns: integer,
    last_used_at_ns: integer,
}

record SqlDriver {
    name: string,
}

record SqlDriverEntry {
    name: string,
    opener: function(string) -> Result<SqlDB, Error>,
}

record SqlDriverRegistry {
    entries: [SqlDriverEntry],
}

constant SQL_DRIVER_REGISTRY = SqlDriverRegistry(entries: [])

record SqlScannerTarget {
    kind: string,
    text: string,
    integer_value: integer,
    float_value: float,
    boolean_value: boolean,
    valid: boolean,
}

interface SqlScanner {
    function scan(self, src: SqlValue) -> Result<unit, Error>,
}

record SqlDBStats {
    max_open_connections: integer,
    open_connections: integer,
    in_use: integer,
    idle: integer,
    wait_count: integer,
    wait_duration_ns: integer,
    max_idle_closed: integer,
    max_idle_time_closed: integer,
    max_lifetime_closed: integer,
}

record SqlRows {
    columns: [string],
    data: [[SqlValue]],
    cursor: integer,
    closed: boolean,
    has_error: boolean,
    error_message: string,
    rows_affected: integer,
}

record SqlRow {
    rows: SqlRows,
    has_error: boolean,
    error_message: string,
    scanned: boolean,
}

record SqlStmt {
    db: SqlDB,
    query: string,
    closed: boolean,
}

record SqlTx {
    db: SqlDB,
    tables: [SqlTable],
    last_insert_id: integer,
    done: boolean,
    read_only: boolean,
}

record SqlToken {
    kind: string,
    text: string,
}

record SqlParser {
    tokens: [SqlToken],
    index: integer,
    args: [SqlValue],
    arg_index: integer,
}

function sql_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function sql_null_value() -> SqlValue {
    return SqlValue.null_value
}

function sql_value_equal(first: SqlValue, second: SqlValue) -> boolean {
    let mutable result = false
    when first is {
        SqlValue.null_value => { return false }
        SqlValue.integer_value(value: a) => {
            when second is {
                SqlValue.integer_value(value: b) => { result = a == b }
                SqlValue.float_value(value: b) => { result = (a as float) == b }
            }
        }
        SqlValue.float_value(value: a) => {
            when second is {
                SqlValue.float_value(value: b) => { result = a == b }
                SqlValue.integer_value(value: b) => { result = a == (b as float) }
            }
        }
        SqlValue.text_value(value: a) => {
            when second is {
                SqlValue.text_value(value: b) => { result = a == b }
            }
        }
        SqlValue.bytes_value(value: a) => {
            when second is {
                SqlValue.bytes_value(value: b) => { result = bytes.equal(a, b) }
            }
        }
        SqlValue.boolean_value(value: a) => {
            when second is {
                SqlValue.boolean_value(value: b) => { result = a == b }
            }
        }
    }
    return result
}

// --------------------------------------------------------------- value helpers

function sql_null_scan(value: SqlValue) -> SqlNull {
    let mutable valid = true
    when value is {
        SqlValue.null_value => { valid = false }
    }
    return SqlNull(value: value, valid: valid)
}

function sql_null_value_of(null_value: SqlNull) -> SqlValue {
    if not null_value.valid then { return SqlValue.null_value }
    return null_value.value
}

function sql_null_string_scan(value: SqlValue) -> Result<SqlNullString, Error> {
    let mutable out = SqlNullString(string_value: "", valid: false)
    when value is {
        SqlValue.null_value => { out = SqlNullString(string_value: "", valid: false) }
        SqlValue.text_value(value: s) => { out = SqlNullString(string_value: s, valid: true) }
        SqlValue.bytes_value(value: b) => {
            let converted = bytes.to_string(b)
            when converted is {
                Result.ok(value: s) => { out = SqlNullString(string_value: s, valid: true) }
                Result.error(problem: e) => { return Result.error(problem: sql_error("sql: cannot convert bytes to string")) }
            }
        }
        SqlValue.integer_value(value: n) => { out = SqlNullString(string_value: string(n), valid: true) }
        SqlValue.boolean_value(value: flag) => {
            if flag then { out = SqlNullString(string_value: "true", valid: true) } else { out = SqlNullString(string_value: "false", valid: true) }
        }
    }
    return Result.ok(value: out)
}

function sql_null_string_value(null_value: SqlNullString) -> SqlValue {
    if not null_value.valid then { return SqlValue.null_value }
    return SqlValue.text_value(value: null_value.string_value)
}

function sql_null_int64_scan(value: SqlValue) -> Result<SqlNullInt64, Error> {
    when value is {
        SqlValue.null_value => { return Result.ok(value: SqlNullInt64(int64_value: 0, valid: false)) }
        SqlValue.integer_value(value: n) => { return Result.ok(value: SqlNullInt64(int64_value: n, valid: true)) }
        SqlValue.text_value(value: s) => {
            let parsed = parse.integer(s)
            when parsed is {
                Result.ok(value: n) => { return Result.ok(value: SqlNullInt64(int64_value: n, valid: true)) }
                Result.error(problem: e) => { return Result.error(problem: sql_error("sql: cannot convert text to integer")) }
            }
        }
    }
    return Result.error(problem: sql_error("sql: cannot convert value to integer"))
}

function sql_null_int64_value(null_value: SqlNullInt64) -> SqlValue {
    if not null_value.valid then { return SqlValue.null_value }
    return SqlValue.integer_value(value: null_value.int64_value)
}

function sql_null_float64_scan(value: SqlValue) -> Result<SqlNullFloat64, Error> {
    when value is {
        SqlValue.null_value => { return Result.ok(value: SqlNullFloat64(float64_value: 0.0, valid: false)) }
        SqlValue.float_value(value: f) => { return Result.ok(value: SqlNullFloat64(float64_value: f, valid: true)) }
        SqlValue.integer_value(value: n) => { return Result.ok(value: SqlNullFloat64(float64_value: n as float, valid: true)) }
        SqlValue.text_value(value: s) => {
            let parsed = parse.float(s)
            when parsed is {
                Result.ok(value: f) => { return Result.ok(value: SqlNullFloat64(float64_value: f, valid: true)) }
                Result.error(problem: e) => { return Result.error(problem: sql_error("sql: cannot convert text to float")) }
            }
        }
    }
    return Result.error(problem: sql_error("sql: cannot convert value to float"))
}

function sql_null_float64_value(null_value: SqlNullFloat64) -> SqlValue {
    if not null_value.valid then { return SqlValue.null_value }
    return SqlValue.float_value(value: null_value.float64_value)
}

function sql_null_bool_scan(value: SqlValue) -> Result<SqlNullBool, Error> {
    when value is {
        SqlValue.null_value => { return Result.ok(value: SqlNullBool(bool_value: false, valid: false)) }
        SqlValue.boolean_value(value: flag) => { return Result.ok(value: SqlNullBool(bool_value: flag, valid: true)) }
        SqlValue.integer_value(value: n) => {
            if n != 0 then { return Result.ok(value: SqlNullBool(bool_value: true, valid: true)) }
            return Result.ok(value: SqlNullBool(bool_value: false, valid: true))
        }
    }
    return Result.error(problem: sql_error("sql: cannot convert value to boolean"))
}

function sql_null_bool_value(null_value: SqlNullBool) -> SqlValue {
    if not null_value.valid then { return SqlValue.null_value }
    return SqlValue.boolean_value(value: null_value.bool_value)
}

function sql_is_value(value: SqlValue) -> boolean {
    when value is {
        SqlValue.null_value => { return true }
        SqlValue.integer_value(value: _) => { return true }
        SqlValue.float_value(value: _) => { return true }
        SqlValue.text_value(value: _) => { return true }
        SqlValue.bytes_value(value: _) => { return true }
        SqlValue.boolean_value(value: _) => { return true }
    }
}

function sql_is_scan_value(value: SqlValue) -> boolean {
    when value is {
        SqlValue.null_value => { return true }
        SqlValue.integer_value(value: _) => { return true }
        SqlValue.float_value(value: _) => { return true }
        SqlValue.text_value(value: _) => { return true }
        SqlValue.bytes_value(value: _) => { return true }
        SqlValue.boolean_value(value: _) => { return true }
    }
}

function sql_named(name: string, value: SqlValue) -> SqlNamedValue {
    return SqlNamedValue(name: name, ordinal: 0, value: value)
}

// --------------------------------------------------------------- result/rows

function sql_result_last_insert_id(result: SqlResult) -> Result<integer, Error> {
    return Result.ok(value: result.last_insert_id)
}

function sql_result_rows_affected(result: SqlResult) -> Result<integer, Error> {
    return Result.ok(value: result.rows_affected)
}

function sql_rows_columns(rows: SqlRows) -> Result<[string], Error> {
    if rows.has_error then {
        return Result.error(problem: sql_error(rows.error_message))
    }
    return Result.ok(value: rows.columns)
}

function sql_rows_next(mutable rows: SqlRows) -> boolean {
    if rows.closed or rows.has_error then { return false }
    if rows.cursor < rows.data.length() then {
        rows.cursor += 1
        return true
    }
    return false
}

function sql_rows_scan(mutable rows: SqlRows) -> Result<[SqlValue], Error> {
    if rows.has_error then { return Result.error(problem: sql_error(rows.error_message)) }
    if rows.closed then { return Result.error(problem: sql_error("sql: Rows are closed")) }
    if rows.cursor <= 0 or rows.cursor > rows.data.length() then {
        return Result.error(problem: sql_error(SQL_ERR_NO_ROWS))
    }
    return Result.ok(value: rows.data[rows.cursor - 1])
}

function sql_rows_close(mutable rows: SqlRows) -> Result<unit, Error> {
    rows.closed = true
    return Result.ok(value: ())
}

function sql_rows_err(rows: SqlRows) -> Option<Error> {
    if rows.has_error then {
        return Option.some(value: sql_error(rows.error_message))
    }
    return Option.none
}

function sql_rows_next_result_set(mutable rows: SqlRows) -> boolean {
    return false
}

function sql_row_scan(mutable row: SqlRow) -> Result<[SqlValue], Error> {
    if row.has_error then { return Result.error(problem: sql_error(row.error_message)) }
    if row.scanned then { return Result.error(problem: sql_error(SQL_ERR_NO_ROWS)) }
    if row.rows.cursor != 1 or row.rows.data.length() == 0 then {
        return Result.error(problem: sql_error(SQL_ERR_NO_ROWS))
    }
    row.scanned = true
    return Result.ok(value: row.rows.data[0])
}

function sql_row_err(row: SqlRow) -> Option<Error> {
    if row.has_error then {
        return Option.some(value: sql_error(row.error_message))
    }
    return Option.none
}

// --------------------------------------------------------------- tokenizer/parser

function sql_is_ident_start(ch: character) -> boolean {
    let code = ch as integer
    if code >= 65 and code <= 90 then { return true }
    if code >= 97 and code <= 122 then { return true }
    return ch == '_'
}

function sql_is_ident_char(ch: character) -> boolean {
    if sql_is_ident_start(ch) then { return true }
    let code = ch as integer
    return code >= 48 and code <= 57
}

function sql_tokenize(query: string) -> Result<[SqlToken], Error> {
    let mutable tokens: [SqlToken] = []
    let mutable i = 0
    let total = query.length()
    while i < total {
        let ch = query[i]
        if ch == ' ' or ch == '\t' or ch == '\n' or ch == '\r' then {
            i += 1
        } else if sql_is_ident_start(ch) then {
            let mutable out = new_string_builder()
            while i < total and sql_is_ident_char(query[i]) {
                out.append_char(query[i])
                i += 1
            }
            tokens.push(SqlToken(kind: "id", text: out.to_string()))
        } else if (ch as integer) >= 48 and (ch as integer) <= 57 then {
            let mutable out = new_string_builder()
            let mutable seen_dot = false
            while i < total {
                let c = query[i]
                if (c as integer) >= 48 and (c as integer) <= 57 then {
                    out.append_char(c)
                    i += 1
                } else if c == '.' and not seen_dot then {
                    seen_dot = true
                    out.append_char(c)
                    i += 1
                } else {
                    break
                }
            }
            tokens.push(SqlToken(kind: "number", text: out.to_string()))
        } else if ch == '-' and i + 1 < total and (query[i + 1] as integer) >= 48 and (query[i + 1] as integer) <= 57 then {
            let mutable out = new_string_builder()
            out.append_char('-')
            i += 1
            let mutable seen_dot = false
            while i < total {
                let c = query[i]
                if (c as integer) >= 48 and (c as integer) <= 57 then {
                    out.append_char(c)
                    i += 1
                } else if c == '.' and not seen_dot then {
                    seen_dot = true
                    out.append_char(c)
                    i += 1
                } else {
                    break
                }
            }
            tokens.push(SqlToken(kind: "number", text: out.to_string()))
        } else if ch == '\'' then {
            i += 1
            let mutable out = new_string_builder()
            let mutable closed = false
            while i < total {
                let c = query[i]
                if c == '\'' then {
                    if i + 1 < total and query[i + 1] == '\'' then {
                        out.append_char('\'')
                        i += 2
                    } else {
                        closed = true
                        i += 1
                        break
                    }
                } else {
                    out.append_char(c)
                    i += 1
                }
            }
            if not closed then {
                return Result.error(problem: sql_error("sql: unterminated string literal"))
            }
            tokens.push(SqlToken(kind: "string", text: out.to_string()))
        } else if ch == '?' then {
            tokens.push(SqlToken(kind: "param", text: "?"))
            i += 1
        } else if ch == '*' or ch == '(' or ch == ')' or ch == ',' or ch == ';' or ch == '=' then {
            tokens.push(SqlToken(kind: "symbol", text: string(ch)))
            i += 1
        } else {
            return Result.error(problem: sql_error("sql: unexpected character in query"))
        }
    }
    return Result.ok(value: tokens)
}

function sql_parser_peek(parser: SqlParser) -> SqlToken {
    if parser.index >= parser.tokens.length() then {
        return SqlToken(kind: "eof", text: "")
    }
    return parser.tokens[parser.index]
}

function sql_parser_next(mutable parser: SqlParser) -> SqlToken {
    let token = sql_parser_peek(parser)
    if parser.index < parser.tokens.length() then {
        parser.index += 1
    }
    return token
}

function sql_parser_at_keyword(parser: SqlParser, keyword: string) -> boolean {
    let token = sql_parser_peek(parser)
    if token.kind != "id" then { return false }
    return strings.to_lower(token.text) == strings.to_lower(keyword)
}

function sql_parser_take_keyword(mutable parser: SqlParser, keyword: string) -> boolean {
    if sql_parser_at_keyword(parser, keyword) then {
        parser.index += 1
        return true
    }
    return false
}

function sql_parser_expect_keyword(mutable parser: SqlParser, keyword: string) -> Result<unit, Error> {
    if not sql_parser_take_keyword(parser, keyword) then {
        return Result.error(problem: sql_error("sql: expected " + keyword))
    }
    return Result.ok(value: ())
}

function sql_parser_at_symbol(parser: SqlParser, symbol: string) -> boolean {
    let token = sql_parser_peek(parser)
    return token.kind == "symbol" and token.text == symbol
}

function sql_parser_take_symbol(mutable parser: SqlParser, symbol: string) -> boolean {
    if sql_parser_at_symbol(parser, symbol) then {
        parser.index += 1
        return true
    }
    return false
}

function sql_parser_expect_symbol(mutable parser: SqlParser, symbol: string) -> Result<unit, Error> {
    if not sql_parser_take_symbol(parser, symbol) then {
        return Result.error(problem: sql_error("sql: expected '" + symbol + "'"))
    }
    return Result.ok(value: ())
}

function sql_parser_ident(mutable parser: SqlParser) -> Result<string, Error> {
    let token = sql_parser_peek(parser)
    if token.kind != "id" then {
        return Result.error(problem: sql_error("sql: expected identifier"))
    }
    parser.index += 1
    return Result.ok(value: token.text)
}

function sql_parser_value(mutable parser: SqlParser) -> Result<SqlValue, Error> {
    let token = sql_parser_next(parser)
    if token.kind == "number" then {
        if strings.contains(token.text, ".") then {
            let parsed = parse.float(token.text)
            when parsed is {
                Result.ok(value: f) => { return Result.ok(value: SqlValue.float_value(value: f)) }
                Result.error(problem: e) => { return Result.error(problem: sql_error("sql: invalid number")) }
            }
        } else {
            let parsed = parse.integer(token.text)
            when parsed is {
                Result.ok(value: n) => { return Result.ok(value: SqlValue.integer_value(value: n)) }
                Result.error(problem: e) => { return Result.error(problem: sql_error("sql: invalid integer")) }
            }
        }
    }
    if token.kind == "string" then {
        return Result.ok(value: SqlValue.text_value(value: token.text))
    }
    if token.kind == "param" then {
        if parser.arg_index >= parser.args.length() then {
            return Result.error(problem: sql_error("sql: not enough arguments"))
        }
        let value = parser.args[parser.arg_index]
        parser.arg_index += 1
        return Result.ok(value: value)
    }
    if token.kind == "id" then {
        let lower = strings.to_lower(token.text)
        if lower == "null" then { return Result.ok(value: SqlValue.null_value) }
        if lower == "true" then { return Result.ok(value: SqlValue.boolean_value(value: true)) }
        if lower == "false" then { return Result.ok(value: SqlValue.boolean_value(value: false)) }
    }
    return Result.error(problem: sql_error("sql: invalid literal"))
}

// --------------------------------------------------------------- tables

function sql_table_index(tables: [SqlTable], name: string) -> integer {
    let wanted = strings.to_lower(name)
    let mutable i = 0
    while i < tables.length() {
        if strings.to_lower(tables[i].name) == wanted then { return i }
        i += 1
    }
    return -1
}

function sql_column_index(table: SqlTable, name: string) -> integer {
    let wanted = strings.to_lower(name)
    let mutable i = 0
    while i < table.columns.length() {
        if strings.to_lower(table.columns[i]) == wanted then { return i }
        i += 1
    }
    return -1
}

function sql_clone_row(row: [SqlValue]) -> [SqlValue] {
    let mutable copy: [SqlValue] = []
    let mutable i = 0
    while i < row.length() {
        copy.push(row[i])
        i += 1
    }
    return copy
}

function sql_clone_rows(rows: [[SqlValue]]) -> [[SqlValue]] {
    let mutable copy: [[SqlValue]] = []
    let mutable i = 0
    while i < rows.length() {
        copy.push(sql_clone_row(rows[i]))
        i += 1
    }
    return copy
}

function sql_clone_tables(tables: [SqlTable]) -> [SqlTable] {
    let mutable copy: [SqlTable] = []
    let mutable i = 0
    while i < tables.length() {
        let table = tables[i]
        let mutable columns: [string] = []
        let mutable c = 0
        while c < table.columns.length() {
            columns.push(table.columns[c])
            c += 1
        }
        copy.push(SqlTable(name: table.name, columns: columns, rows: sql_clone_rows(table.rows)))
        i += 1
    }
    return copy
}

function sql_skip_type(mutable parser: SqlParser) -> Result<unit, Error> {
    let mutable depth = 0
    while true {
        let token = sql_parser_peek(parser)
        if token.kind == "eof" then {
            return Result.error(problem: sql_error("sql: unterminated column definition"))
        }
        if token.kind == "symbol" and token.text == "(" then {
            depth += 1
            parser.index += 1
        } else if token.kind == "symbol" and token.text == ")" then {
            if depth == 0 then { return Result.ok(value: ()) }
            depth -= 1
            parser.index += 1
        } else if token.kind == "symbol" and token.text == "," then {
            if depth == 0 then { return Result.ok(value: ()) }
            parser.index += 1
        } else {
            parser.index += 1
        }
    }
    return Result.ok(value: ())
}

function sql_skip_trailing(mutable parser: SqlParser) -> Result<unit, Error> {
    while sql_parser_take_symbol(parser, ";") { }
    if sql_parser_peek(parser).kind != "eof" then {
        return Result.error(problem: sql_error("sql: unexpected trailing tokens"))
    }
    return Result.ok(value: ())
}

function sql_table_row_matches(table: SqlTable, row: [SqlValue], where_col: integer, where_value: SqlValue) -> boolean {
    if where_col < 0 then { return true }
    if where_col >= row.length() then { return false }
    return sql_value_equal(row[where_col], where_value)
}

function sql_parse_where(mutable parser: SqlParser, table: SqlTable) -> Result<(integer, SqlValue), Error> {
    if not sql_parser_take_keyword(parser, "where") then {
        return Result.ok(value: (-1, SqlValue.null_value))
    }
    let column = sql_parser_ident(parser)
    let mutable col_name = ""
    when column is {
        Result.ok(value: name) => { col_name = name }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let col_index = sql_column_index(table, col_name)
    if col_index < 0 then {
        return Result.error(problem: sql_error("sql: no such column: " + col_name))
    }
    let equals = sql_parser_expect_symbol(parser, "=")
    when equals is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    let value = sql_parser_value(parser)
    let mutable where_value = SqlValue.null_value
    when value is {
        Result.ok(value: v) => { where_value = v }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.ok(value: (col_index, where_value))
}

// --------------------------------------------------------------- statements

function sql_engine_select(mutable parser: SqlParser, db: SqlDB) -> Result<SqlRows, Error> {
    let mutable requested: [string] = []
    if sql_parser_take_symbol(parser, "*") then {
        requested.push("*")
    } else {
        let first = sql_parser_ident(parser)
        when first is {
            Result.ok(value: name) => { requested.push(name) }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        while sql_parser_take_symbol(parser, ",") {
            let next = sql_parser_ident(parser)
            when next is {
                Result.ok(value: name) => { requested.push(name) }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
    }
    let from_kw = sql_parser_expect_keyword(parser, "from")
    when from_kw is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    let table_name = sql_parser_ident(parser)
    let mutable name = ""
    when table_name is {
        Result.ok(value: s) => { name = s }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let table_index = sql_table_index(db.tables, name)
    if table_index < 0 then {
        return Result.error(problem: sql_error("sql: no such table: " + name))
    }
    let table = db.tables[table_index]
    let mutable out_columns: [string] = []
    let mutable indices: [integer] = []
    if requested.length() == 1 and requested[0] == "*" then {
        let mutable c = 0
        while c < table.columns.length() {
            out_columns.push(table.columns[c])
            indices.push(c)
            c += 1
        }
    } else {
        let mutable i = 0
        while i < requested.length() {
            let idx = sql_column_index(table, requested[i])
            if idx < 0 then {
                return Result.error(problem: sql_error("sql: no such column: " + requested[i]))
            }
            out_columns.push(table.columns[idx])
            indices.push(idx)
            i += 1
        }
    }
    let where_result = sql_parse_where(parser, table)
    let mutable where_col = -1
    let mutable where_value = SqlValue.null_value
    when where_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: pair) => {
            let (col, value) = pair
            where_col = col
            where_value = value
        }
    }
    let trailing = sql_skip_trailing(parser)
    when trailing is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    let mutable data: [[SqlValue]] = []
    let mutable r = 0
    while r < table.rows.length() {
        let row = table.rows[r]
        if sql_table_row_matches(table, row, where_col, where_value) then {
            let mutable projected: [SqlValue] = []
            let mutable k = 0
            while k < indices.length() {
                projected.push(row[indices[k]])
                k += 1
            }
            data.push(projected)
        }
        r += 1
    }
    let mutable columns: [string] = []
    let mutable x = 0
    while x < out_columns.length() {
        columns.push(out_columns[x])
        x += 1
    }
    return Result.ok(value: SqlRows(columns: columns, data: data, cursor: 0, closed: false, has_error: false, error_message: "", rows_affected: 0))
}

function sql_engine_exec(mutable db: SqlDB, query: string, args: [SqlValue], allow_write: boolean) -> Result<SqlResult, Error> {
    let tokens_result = sql_tokenize(query)
    let mutable tokens: [SqlToken] = []
    when tokens_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: ts) => { tokens = ts }
    }
    let mutable parser = SqlParser(tokens: tokens, index: 0, args: args, arg_index: 0)
    if sql_parser_peek(parser).kind == "eof" then {
        return Result.error(problem: sql_error("sql: empty query"))
    }
    let mutable is_write = false
    let mutable statement = ""
    if sql_parser_at_keyword(parser, "select") then { statement = "select" }
    else if sql_parser_at_keyword(parser, "create") then { statement = "create"; is_write = true }
    else if sql_parser_at_keyword(parser, "drop") then { statement = "drop"; is_write = true }
    else if sql_parser_at_keyword(parser, "insert") then { statement = "insert"; is_write = true }
    else if sql_parser_at_keyword(parser, "update") then { statement = "update"; is_write = true }
    else if sql_parser_at_keyword(parser, "delete") then { statement = "delete"; is_write = true }
    else {
        return Result.error(problem: sql_error("sql: unsupported statement"))
    }
    if is_write and not allow_write then {
        return Result.error(problem: sql_error("sql: transaction is read-only"))
    }
    if statement == "select" then {
        parser.index += 1
        let rows = sql_engine_select(parser, db)
        when rows is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: _) => {
                return Result.ok(value: SqlResult(last_insert_id: db.last_insert_id, rows_affected: 0))
            }
        }
        return Result.error(problem: sql_error("sql: select execution failed"))
    }
    if statement == "create" then {
        let kw = sql_parser_expect_keyword(parser, "create")
        when kw is { Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: u) => { } }
        let table_kw = sql_parser_expect_keyword(parser, "table")
        when table_kw is { Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: u) => { } }
        let name_result = sql_parser_ident(parser)
        let mutable name = ""
        when name_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: s) => { name = s }
        }
        if sql_table_index(db.tables, name) >= 0 then {
            return Result.error(problem: sql_error("sql: table already exists: " + name))
        }
        let open = sql_parser_expect_symbol(parser, "(")
        when open is { Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: u) => { } }
        let mutable columns: [string] = []
        while not sql_parser_take_symbol(parser, ")") {
            let col_result = sql_parser_ident(parser)
            let mutable col_name = ""
            when col_result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: s) => { col_name = s }
            }
            if col_name.length() == 0 then {
                return Result.error(problem: sql_error("sql: empty column name"))
            }
            columns.push(col_name)
            let skipped = sql_skip_type(parser)
            when skipped is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: u) => { }
            }
            if sql_parser_take_symbol(parser, ",") then {
                // next column; reject a trailing comma before the closing paren
                if sql_parser_take_symbol(parser, ")") then {
                    return Result.error(problem: sql_error("sql: trailing comma in CREATE TABLE"))
                }
            } else if sql_parser_take_symbol(parser, ")") then {
                break
            } else {
                return Result.error(problem: sql_error("sql: malformed CREATE TABLE"))
            }
        }
        let trailing = sql_skip_trailing(parser)
        when trailing is { Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: u) => { } }
        let mutable empty_rows: [[SqlValue]] = []
        db.tables.push(SqlTable(name: name, columns: columns, rows: empty_rows))
        return Result.ok(value: SqlResult(last_insert_id: db.last_insert_id, rows_affected: 0))
    }
    if statement == "drop" then {
        parser.index += 1
        let kw = sql_parser_expect_keyword(parser, "table")
        when kw is { Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: u) => { } }
        let name_result = sql_parser_ident(parser)
        let mutable name = ""
        when name_result is { Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: s) => { name = s } }
        let idx = sql_table_index(db.tables, name)
        if idx < 0 then { return Result.error(problem: sql_error("sql: no such table: " + name)) }
        let trailing = sql_skip_trailing(parser)
        when trailing is { Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: u) => { } }
        let mutable kept: [SqlTable] = []
        let mutable i = 0
        while i < db.tables.length() {
            if i != idx then { kept.push(db.tables[i]) }
            i += 1
        }
        db.tables = kept
        return Result.ok(value: SqlResult(last_insert_id: db.last_insert_id, rows_affected: 0))
    }
    if statement == "insert" then {
        parser.index += 1
        let into_kw = sql_parser_expect_keyword(parser, "into")
        when into_kw is { Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: u) => { } }
        let name_result = sql_parser_ident(parser)
        let mutable name = ""
        when name_result is { Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: s) => { name = s } }
        let table_index = sql_table_index(db.tables, name)
        if table_index < 0 then { return Result.error(problem: sql_error("sql: no such table: " + name)) }
        let mutable table = db.tables[table_index]
        let mutable target_columns: [integer] = []
        let mutable has_columns = false
        if sql_parser_take_symbol(parser, "(") then {
            has_columns = true
            while true {
                let col_result = sql_parser_ident(parser)
                let mutable col_name = ""
                when col_result is { Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: s) => { col_name = s } }
                let idx = sql_column_index(table, col_name)
                if idx < 0 then { return Result.error(problem: sql_error("sql: no such column: " + col_name)) }
                target_columns.push(idx)
                if sql_parser_take_symbol(parser, ",") then {
                    // next
                } else if sql_parser_take_symbol(parser, ")") then {
                    break
                } else {
                    return Result.error(problem: sql_error("sql: malformed column list"))
                }
            }
        }
        let values_kw = sql_parser_expect_keyword(parser, "values")
        when values_kw is { Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: u) => { } }
        let open = sql_parser_expect_symbol(parser, "(")
        when open is { Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: u) => { } }
        let mutable values: [SqlValue] = []
        while true {
            let value_result = sql_parser_value(parser)
            when value_result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: v) => { values.push(v) }
            }
            if sql_parser_take_symbol(parser, ",") then {
                // next value
            } else if sql_parser_take_symbol(parser, ")") then {
                break
            } else {
                return Result.error(problem: sql_error("sql: malformed VALUES list"))
            }
        }
        let trailing = sql_skip_trailing(parser)
        when trailing is { Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: u) => { } }
        if has_columns and target_columns.length() != values.length() then {
            return Result.error(problem: sql_error("sql: column count does not match value count"))
        }
        if (not has_columns) and values.length() != table.columns.length() then {
            return Result.error(problem: sql_error("sql: column count does not match value count"))
        }
        let mutable row: [SqlValue] = []
        let mutable c = 0
        while c < table.columns.length() {
            row.push(SqlValue.null_value)
            c += 1
        }
        let mutable k = 0
        while k < values.length() {
            let mutable target = k
            if has_columns then { target = target_columns[k] }
            row[target] = values[k]
            k += 1
        }
        table.rows.push(row)
        db.tables[table_index] = table
        db.last_insert_id += 1
        return Result.ok(value: SqlResult(last_insert_id: db.last_insert_id, rows_affected: 1))
    }
    if statement == "delete" then {
        parser.index += 1
        let from_kw = sql_parser_expect_keyword(parser, "from")
        when from_kw is { Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: u) => { } }
        let name_result = sql_parser_ident(parser)
        let mutable name = ""
        when name_result is { Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: s) => { name = s } }
        let table_index = sql_table_index(db.tables, name)
        if table_index < 0 then { return Result.error(problem: sql_error("sql: no such table: " + name)) }
        let table = db.tables[table_index]
        let where_result = sql_parse_where(parser, table)
        let mutable where_col = -1
        let mutable where_value = SqlValue.null_value
        when where_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: pair) => { let (col, value) = pair; where_col = col; where_value = value }
        }
        let trailing = sql_skip_trailing(parser)
        when trailing is { Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: u) => { } }
        let mutable kept: [[SqlValue]] = []
        let mutable removed = 0
        let mutable i = 0
        while i < table.rows.length() {
            if sql_table_row_matches(table, table.rows[i], where_col, where_value) then {
                removed += 1
            } else {
                kept.push(table.rows[i])
            }
            i += 1
        }
        let updated_table = SqlTable(name: table.name, columns: table.columns, rows: kept)
        db.tables[table_index] = updated_table
        return Result.ok(value: SqlResult(last_insert_id: db.last_insert_id, rows_affected: removed))
    }
    if statement == "update" then {
        parser.index += 1
        let name_result = sql_parser_ident(parser)
        let mutable name = ""
        when name_result is { Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: s) => { name = s } }
        let table_index = sql_table_index(db.tables, name)
        if table_index < 0 then { return Result.error(problem: sql_error("sql: no such table: " + name)) }
        let mutable table = db.tables[table_index]
        let set_kw = sql_parser_expect_keyword(parser, "set")
        when set_kw is { Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: u) => { } }
        let mutable assign_cols: [integer] = []
        let mutable assign_values: [SqlValue] = []
        while true {
            let col_result = sql_parser_ident(parser)
            let mutable col_name = ""
            when col_result is { Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: s) => { col_name = s } }
            let col_index = sql_column_index(table, col_name)
            if col_index < 0 then { return Result.error(problem: sql_error("sql: no such column: " + col_name)) }
            let equals = sql_parser_expect_symbol(parser, "=")
            when equals is { Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: u) => { } }
            let value_result = sql_parser_value(parser)
            when value_result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: v) => { assign_cols.push(col_index); assign_values.push(v) }
            }
            if sql_parser_take_symbol(parser, ",") then { } else { break }
        }
        let where_result = sql_parse_where(parser, table)
        let mutable where_col = -1
        let mutable where_value = SqlValue.null_value
        when where_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: pair) => { let (col, value) = pair; where_col = col; where_value = value }
        }
        let trailing = sql_skip_trailing(parser)
        when trailing is { Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: u) => { } }
        let mutable affected = 0
        let mutable i = 0
        while i < table.rows.length() {
            let mutable row = table.rows[i]
            if sql_table_row_matches(table, row, where_col, where_value) then {
                let mutable k = 0
                while k < assign_cols.length() {
                    row[assign_cols[k]] = assign_values[k]
                    k += 1
                }
                table.rows[i] = row
                affected += 1
            }
            i += 1
        }
        db.tables[table_index] = table
        return Result.ok(value: SqlResult(last_insert_id: db.last_insert_id, rows_affected: affected))
    }
    return Result.error(problem: sql_error("sql: unsupported statement"))
}

// --------------------------------------------------------------- database API

function sql_registry_store(mutable registry: SqlDriverRegistry, entry: SqlDriverEntry) {
    let mutable entries = registry.entries
    entries.push(entry)
}

function sql_registry_find(name: string) -> Option<SqlDriverEntry> {
    let mutable i = 0
    while i < SQL_DRIVER_REGISTRY.entries.length() {
        if SQL_DRIVER_REGISTRY.entries[i].name == name then {
            return Option.some(value: SQL_DRIVER_REGISTRY.entries[i])
        }
        i += 1
    }
    return Option.none
}

function sql_register_driver(name: string, opener: function(string) -> Result<SqlDB, Error>) -> Result<unit, Error> {
    if name.length() == 0 then {
        return Result.error(problem: sql_error("sql: Register called with empty driver name"))
    }
    when sql_registry_find(name) is {
        Option.some(value: existing) => {
            return Result.error(problem: sql_error("sql: Register called twice for driver " + name))
        }
        Option.none => { }
    }
    sql_registry_store(SQL_DRIVER_REGISTRY, SqlDriverEntry(name: name, opener: opener))
    return Result.ok(value: ())
}

function sql_register(name: string, opener: function(string) -> Result<SqlDB, Error>) -> Result<unit, Error> {
    return sql_register_driver(name, opener)
}

function sql_open(driver_name: string, dsn: string) -> Result<SqlDB, Error> {
    when sql_registry_find(driver_name) is {
        Option.some(value: entry) => {
            let opener = entry.opener
            return opener(dsn)
        }
        Option.none => { }
    }
    let lower = strings.to_lower(driver_name)
    if lower != "mem" and lower != "memory" and lower != "sqlite-mem" then {
        return Result.error(problem: sql_error("sql: unknown driver " + driver_name))
    }
    let mutable tables: [SqlTable] = []
    let now = _runtime_time_monotonic_ns()
    return Result.ok(value: SqlDB(tables: tables, closed: false, last_insert_id: 0, max_open_conns: 1, max_idle_conns: 1, driver_name: lower, conn_max_lifetime_ns: 0, conn_max_idle_time_ns: 0, opened_at_ns: now, last_used_at_ns: now))
}

function sql_open_db(driver_name: string, dsn: string) -> Result<SqlDB, Error> {
    return sql_open(driver_name, dsn)
}

function sql_db_driver(db: SqlDB) -> SqlDriver {
    return SqlDriver(name: db.driver_name)
}

constant SQL_INT64_MIN_FLOAT = -9223372036854775808.0
constant SQL_INT64_MAX_EXCLUSIVE_FLOAT = 9223372036854775808.0

function sql_float_to_int64(value: float) -> Option<integer> {
    if math.is_nan(value) or math.is_infinite(value) then { return Option.none }
    if value < SQL_INT64_MIN_FLOAT or value >= SQL_INT64_MAX_EXCLUSIVE_FLOAT then { return Option.none }
    return Option.some(value: value as integer)
}

function sql_parse_bool_text(text: string) -> Option<boolean> {
    if text == "1" or text == "t" or text == "T" or text == "true" or text == "TRUE" or text == "True" then {
        return Option.some(value: true)
    }
    if text == "0" or text == "f" or text == "F" or text == "false" or text == "FALSE" or text == "False" then {
        return Option.some(value: false)
    }
    return Option.none
}

function sql_db_touch(mutable db: SqlDB) {
    db.last_used_at_ns = _runtime_time_monotonic_ns()
}

function sql_scanner_scan(mutable target: SqlScannerTarget, src: SqlValue) -> Result<unit, Error> {
    when src is {
        SqlValue.null_value => {
            target.valid = false
            target.text = ""
            target.integer_value = 0
            target.float_value = 0.0
            target.boolean_value = false
            return Result.ok(value: ())
        }
        SqlValue.integer_value(value: v) => {
            when target.kind is {
                "int64" => { target.integer_value = v; target.valid = true; return Result.ok(value: ()) }
                "string" => {
                    let converted = sql_convert_assign(SqlValue.text_value(value: ""), src)
                    when converted is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: out) => {
                            when out is {
                                SqlValue.text_value(value: text) => { target.text = text; target.valid = true; return Result.ok(value: ()) }
                                SqlValue.null_value => { target.valid = false; return Result.ok(value: ()) }
                                SqlValue.integer_value(value: other) => { target.text = string(other); target.valid = true; return Result.ok(value: ()) }
                                SqlValue.float_value(value: other) => { target.text = string(other); target.valid = true; return Result.ok(value: ()) }
                                SqlValue.bytes_value(value: other) => { target.text = ""; target.valid = true; return Result.ok(value: ()) }
                                SqlValue.boolean_value(value: other) => { target.text = "true"; if not other then { target.text = "false" }; target.valid = true; return Result.ok(value: ()) }
                            }
                        }
                    }
                }
                "float64" => {
                    let converted = sql_convert_assign(SqlValue.float_value(value: 0.0), src)
                    when converted is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: out) => {
                            when out is {
                                SqlValue.float_value(value: f) => { target.float_value = f; target.valid = true; return Result.ok(value: ()) }
                                SqlValue.integer_value(value: i) => { target.float_value = i as float; target.valid = true; return Result.ok(value: ()) }
                                SqlValue.null_value => { target.valid = false; return Result.ok(value: ()) }
                                SqlValue.text_value(value: _) => { return Result.error(problem: sql_error("sql: Scan cannot convert to float64")) }
                                SqlValue.bytes_value(value: _) => { return Result.error(problem: sql_error("sql: Scan cannot convert to float64")) }
                                SqlValue.boolean_value(value: _) => { return Result.error(problem: sql_error("sql: Scan cannot convert to float64")) }
                            }
                        }
                    }
                }
                "bool" => {
                    let converted = sql_convert_assign(SqlValue.boolean_value(value: false), src)
                    when converted is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: out) => {
                            when out is {
                                SqlValue.boolean_value(value: b) => { target.boolean_value = b; target.valid = true; return Result.ok(value: ()) }
                                SqlValue.integer_value(value: i) => { target.boolean_value = i != 0; target.valid = true; return Result.ok(value: ()) }
                                SqlValue.null_value => { target.valid = false; return Result.ok(value: ()) }
                                SqlValue.text_value(value: _) => { return Result.error(problem: sql_error("sql: Scan cannot convert to bool")) }
                                SqlValue.bytes_value(value: _) => { return Result.error(problem: sql_error("sql: Scan cannot convert to bool")) }
                                SqlValue.float_value(value: _) => { return Result.error(problem: sql_error("sql: Scan cannot convert to bool")) }
                            }
                        }
                    }
                }
                _ => { return Result.error(problem: sql_error("sql: unsupported scan target kind " + target.kind)) }
            }
        }
        SqlValue.text_value(value: text) => {
            when target.kind is {
                "string" => { target.text = text; target.valid = true; return Result.ok(value: ()) }
                "int64" => {
                    let converted = sql_convert_assign(SqlValue.integer_value(value: 0), src)
                    when converted is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: out) => {
                            when out is {
                                SqlValue.integer_value(value: i) => { target.integer_value = i; target.valid = true; return Result.ok(value: ()) }
                                SqlValue.null_value => { target.valid = false; return Result.ok(value: ()) }
                                _ => { return Result.error(problem: sql_error("sql: Scan cannot convert to int64")) }
                            }
                        }
                    }
                }
                "float64" => {
                    let converted = sql_convert_assign(SqlValue.float_value(value: 0.0), src)
                    when converted is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: out) => {
                            when out is {
                                SqlValue.float_value(value: f) => { target.float_value = f; target.valid = true; return Result.ok(value: ()) }
                                SqlValue.null_value => { target.valid = false; return Result.ok(value: ()) }
                                _ => { return Result.error(problem: sql_error("sql: Scan cannot convert to float64")) }
                            }
                        }
                    }
                }
                "bool" => {
                    when sql_parse_bool_text(text) is {
                        Option.some(value: b) => {
                            target.boolean_value = b
                            target.valid = true
                            return Result.ok(value: ())
                        }
                        Option.none => {
                            return Result.error(problem: sql_error("sql: Scan cannot convert to bool"))
                        }
                    }
                }
                _ => { return Result.error(problem: sql_error("sql: unsupported scan target kind " + target.kind)) }
            }
        }
        SqlValue.float_value(value: f) => {
            when target.kind is {
                "float64" => { target.float_value = f; target.valid = true; return Result.ok(value: ()) }
                "string" => { target.text = string(f); target.valid = true; return Result.ok(value: ()) }
                "int64" => {
                    when sql_float_to_int64(f) is {
                        Option.some(value: converted) => {
                            target.integer_value = converted
                            target.valid = true
                            return Result.ok(value: ())
                        }
                        Option.none => {
                            return Result.error(problem: sql_error("sql: Scan cannot convert float64 to int64"))
                        }
                    }
                }
                _ => { return Result.error(problem: sql_error("sql: unsupported scan target kind " + target.kind)) }
            }
        }
        SqlValue.boolean_value(value: b) => {
            when target.kind is {
                "bool" => { target.boolean_value = b; target.valid = true; return Result.ok(value: ()) }
                "string" => { if b then { target.text = "true" } else { target.text = "false" }; target.valid = true; return Result.ok(value: ()) }
                _ => { return Result.error(problem: sql_error("sql: unsupported scan target kind " + target.kind)) }
            }
        }
        SqlValue.bytes_value(value: data) => {
            when target.kind is {
                "string" => {
                    when bytes.to_string(data) is {
                        Result.ok(value: text) => { target.text = text; target.valid = true; return Result.ok(value: ()) }
                        Result.error(problem: e) => { return Result.error(problem: e) }
                    }
                }
                _ => { return Result.error(problem: sql_error("sql: unsupported scan target kind " + target.kind)) }
            }
        }
    }
    return Result.error(problem: sql_error("sql: Scan failed"))
}

function sql_db_stats(db: SqlDB) -> SqlDBStats {
    let mutable open = 1
    let mutable idle = 1
    if db.closed then { open = 0; idle = 0 }
    return SqlDBStats(max_open_connections: db.max_open_conns, open_connections: open, in_use: 0, idle: idle, wait_count: 0, wait_duration_ns: 0, max_idle_closed: 0, max_idle_time_closed: 0, max_lifetime_closed: 0)
}

function sql_db_set_max_open_conns(mutable db: SqlDB, n: integer) {
    db.max_open_conns = n
}

function sql_db_set_max_idle_conns(mutable db: SqlDB, n: integer) {
    db.max_idle_conns = n
}

function sql_db_set_conn_max_idle_time(mutable db: SqlDB, duration_ns: integer) {
    let mutable value = duration_ns
    if value < 0 then { value = 0 }
    db.conn_max_idle_time_ns = value
}

function sql_db_set_conn_max_lifetime(mutable db: SqlDB, duration_ns: integer) {
    let mutable value = duration_ns
    if value < 0 then { value = 0 }
    db.conn_max_lifetime_ns = value
}

function sql_db_connection_expired(db: SqlDB) -> boolean {
    let now = _runtime_time_monotonic_ns()
    if db.conn_max_lifetime_ns > 0 and db.opened_at_ns > 0 then {
        if now - db.opened_at_ns >= db.conn_max_lifetime_ns then { return true }
    }
    let mutable idle_base = db.last_used_at_ns
    if idle_base <= 0 then { idle_base = db.opened_at_ns }
    if db.conn_max_idle_time_ns > 0 and idle_base > 0 then {
        if now - idle_base >= db.conn_max_idle_time_ns then { return true }
    }
    return false
}

function sql_db_expire_if_needed(mutable db: SqlDB) {
    if sql_db_connection_expired(db) then {
        // Replacement connection: both creation and last-use times reset.
        let now = _runtime_time_monotonic_ns()
        db.opened_at_ns = now
        db.last_used_at_ns = now
    }
}

function sql_db_close(mutable db: SqlDB) -> Result<unit, Error> {
    db.closed = true
    return Result.ok(value: ())
}

function sql_db_ping(mutable db: SqlDB) -> Result<unit, Error> {
    if db.closed then { return Result.error(problem: sql_error(SQL_ERR_CONN_DONE)) }
    sql_db_touch(db)
    return Result.ok(value: ())
}

function sql_db_ping_context(db: SqlDB) -> Result<unit, Error> {
    return sql_db_ping(db)
}

function sql_db_exec(mutable db: SqlDB, query: string, args: [SqlValue]) -> Result<SqlResult, Error> {
    if db.closed then { return Result.error(problem: sql_error(SQL_ERR_CONN_DONE)) }
    sql_db_touch(db)
    return sql_engine_exec(db, query, args, true)
}

function sql_db_exec_context(mutable db: SqlDB, query: string, args: [SqlValue]) -> Result<SqlResult, Error> {
    return sql_db_exec(db, query, args)
}

function sql_db_query(mutable db: SqlDB, query: string, args: [SqlValue]) -> Result<SqlRows, Error> {
    if db.closed then { return Result.error(problem: sql_error(SQL_ERR_CONN_DONE)) }
    sql_db_touch(db)
    let tokens_result = sql_tokenize(query)
    let mutable tokens: [SqlToken] = []
    when tokens_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: ts) => { tokens = ts }
    }
    let mutable parser = SqlParser(tokens: tokens, index: 0, args: args, arg_index: 0)
    if not sql_parser_take_keyword(parser, "select") then {
        return Result.error(problem: sql_error("sql: query must be a SELECT statement"))
    }
    return sql_engine_select(parser, db)
}

function sql_db_query_context(mutable db: SqlDB, query: string, args: [SqlValue]) -> Result<SqlRows, Error> {
    return sql_db_query(db, query, args)
}

function sql_empty_rows() -> SqlRows {
    let mutable columns: [string] = []
    let mutable data: [[SqlValue]] = []
    return SqlRows(columns: columns, data: data, cursor: 0, closed: false, has_error: true, error_message: SQL_ERR_NO_ROWS, rows_affected: 0)
}

function sql_db_query_row(mutable db: SqlDB, query: string, args: [SqlValue]) -> SqlRow {
    let result = sql_db_query(db, query, args)
    when result is {
        Result.error(problem: e) => {
            return SqlRow(rows: sql_empty_rows(), has_error: true, error_message: e.message, scanned: false)
        }
        Result.ok(value: rows_value) => {
            let mutable rows = rows_value
            if sql_rows_next(rows) then {
                return SqlRow(rows: rows, has_error: false, error_message: "", scanned: false)
            }
            return SqlRow(rows: rows, has_error: true, error_message: SQL_ERR_NO_ROWS, scanned: false)
        }
    }
}

function sql_db_query_row_context(mutable db: SqlDB, query: string, args: [SqlValue]) -> SqlRow {
    return sql_db_query_row(db, query, args)
}

function sql_db_prepare(mutable db: SqlDB, query: string) -> Result<SqlStmt, Error> {
    if db.closed then { return Result.error(problem: sql_error(SQL_ERR_CONN_DONE)) }
    sql_db_touch(db)
    return Result.ok(value: SqlStmt(db: db, query: query, closed: false))
}

function sql_db_prepare_context(mutable db: SqlDB, query: string) -> Result<SqlStmt, Error> {
    return sql_db_prepare(db, query)
}

function sql_db_begin(mutable db: SqlDB) -> Result<SqlTx, Error> {
    if db.closed then { return Result.error(problem: sql_error(SQL_ERR_CONN_DONE)) }
    sql_db_touch(db)
    return Result.ok(value: SqlTx(db: db, tables: sql_clone_tables(db.tables), last_insert_id: db.last_insert_id, done: false, read_only: false))
}

function sql_db_begin_tx(mutable db: SqlDB, read_only: boolean) -> Result<SqlTx, Error> {
    if db.closed then { return Result.error(problem: sql_error(SQL_ERR_CONN_DONE)) }
    sql_db_touch(db)
    return Result.ok(value: SqlTx(db: db, tables: sql_clone_tables(db.tables), last_insert_id: db.last_insert_id, done: false, read_only: read_only))
}

// --------------------------------------------------------------- statement API

function sql_stmt_close(mutable stmt: SqlStmt) -> Result<unit, Error> {
    stmt.closed = true
    return Result.ok(value: ())
}

function sql_tx_temp(tx: SqlTx) -> SqlDB {
    return SqlDB(tables: tx.tables, closed: false, last_insert_id: tx.last_insert_id, max_open_conns: 1, max_idle_conns: 1, driver_name: tx.db.driver_name, conn_max_lifetime_ns: tx.db.conn_max_lifetime_ns, conn_max_idle_time_ns: tx.db.conn_max_idle_time_ns, opened_at_ns: tx.db.opened_at_ns, last_used_at_ns: tx.db.last_used_at_ns)
}

function sql_stmt_exec(mutable stmt: SqlStmt, args: [SqlValue]) -> Result<SqlResult, Error> {
    if stmt.closed then { return Result.error(problem: sql_error("sql: statement is closed")) }
    return sql_db_exec(stmt.db, stmt.query, args)
}

function sql_stmt_exec_context(mutable stmt: SqlStmt, args: [SqlValue]) -> Result<SqlResult, Error> {
    return sql_stmt_exec(stmt, args)
}

function sql_stmt_query(mutable stmt: SqlStmt, args: [SqlValue]) -> Result<SqlRows, Error> {
    if stmt.closed then { return Result.error(problem: sql_error("sql: statement is closed")) }
    return sql_db_query(stmt.db, stmt.query, args)
}

function sql_stmt_query_context(mutable stmt: SqlStmt, args: [SqlValue]) -> Result<SqlRows, Error> {
    return sql_stmt_query(stmt, args)
}

function sql_stmt_query_row(mutable stmt: SqlStmt, args: [SqlValue]) -> SqlRow {
    let result = sql_stmt_query(stmt, args)
    when result is {
        Result.error(problem: e) => {
            return SqlRow(rows: sql_empty_rows(), has_error: true, error_message: e.message, scanned: false)
        }
        Result.ok(value: rows_value) => {
            let mutable rows = rows_value
            if sql_rows_next(rows) then {
                return SqlRow(rows: rows, has_error: false, error_message: "", scanned: false)
            }
            return SqlRow(rows: rows, has_error: true, error_message: SQL_ERR_NO_ROWS, scanned: false)
        }
    }
}

function sql_stmt_query_row_context(mutable stmt: SqlStmt, args: [SqlValue]) -> SqlRow {
    return sql_stmt_query_row(stmt, args)
}

// --------------------------------------------------------------- transaction API

function sql_tx_check(tx: SqlTx) -> Result<unit, Error> {
    if tx.done then { return Result.error(problem: sql_error(SQL_ERR_TX_DONE)) }
    return Result.ok(value: ())
}

function sql_tx_commit(mutable tx: SqlTx) -> Result<unit, Error> {
    let check = sql_tx_check(tx)
    when check is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    tx.db.tables = tx.tables
    tx.db.last_insert_id = tx.last_insert_id
    tx.done = true
    return Result.ok(value: ())
}

function sql_tx_rollback(mutable tx: SqlTx) -> Result<unit, Error> {
    let check = sql_tx_check(tx)
    when check is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    tx.done = true
    return Result.ok(value: ())
}

function sql_tx_exec(mutable tx: SqlTx, query: string, args: [SqlValue]) -> Result<SqlResult, Error> {
    let check = sql_tx_check(tx)
    when check is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    let mutable temp = sql_tx_temp(tx)
    let result = sql_engine_exec(temp, query, args, not tx.read_only)
    when result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: r) => {
            tx.tables = temp.tables
            tx.last_insert_id = temp.last_insert_id
            return Result.ok(value: r)
        }
    }
}

function sql_tx_exec_context(mutable tx: SqlTx, query: string, args: [SqlValue]) -> Result<SqlResult, Error> {
    return sql_tx_exec(tx, query, args)
}

function sql_tx_query(mutable tx: SqlTx, query: string, args: [SqlValue]) -> Result<SqlRows, Error> {
    let check = sql_tx_check(tx)
    when check is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    let tokens_result = sql_tokenize(query)
    let mutable tokens: [SqlToken] = []
    when tokens_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: ts) => { tokens = ts }
    }
    let mutable parser = SqlParser(tokens: tokens, index: 0, args: args, arg_index: 0)
    if not sql_parser_take_keyword(parser, "select") then {
        return Result.error(problem: sql_error("sql: query must be a SELECT statement"))
    }
    let temp = sql_tx_temp(tx)
    return sql_engine_select(parser, temp)
}

function sql_tx_query_context(mutable tx: SqlTx, query: string, args: [SqlValue]) -> Result<SqlRows, Error> {
    return sql_tx_query(tx, query, args)
}

function sql_tx_query_row(mutable tx: SqlTx, query: string, args: [SqlValue]) -> SqlRow {
    let result = sql_tx_query(tx, query, args)
    when result is {
        Result.error(problem: e) => {
            return SqlRow(rows: sql_empty_rows(), has_error: true, error_message: e.message, scanned: false)
        }
        Result.ok(value: rows_value) => {
            let mutable rows = rows_value
            if sql_rows_next(rows) then {
                return SqlRow(rows: rows, has_error: false, error_message: "", scanned: false)
            }
            return SqlRow(rows: rows, has_error: true, error_message: SQL_ERR_NO_ROWS, scanned: false)
        }
    }
}

function sql_tx_query_row_context(mutable tx: SqlTx, query: string, args: [SqlValue]) -> SqlRow {
    return sql_tx_query_row(tx, query, args)
}

function sql_tx_prepare(tx: SqlTx, query: string) -> Result<SqlStmt, Error> {
    let check = sql_tx_check(tx)
    when check is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    return Result.ok(value: SqlStmt(db: tx.db, query: query, closed: false))
}

function sql_tx_prepare_context(tx: SqlTx, query: string) -> Result<SqlStmt, Error> {
    return sql_tx_prepare(tx, query)
}


// --------------------------------------------------------------- modern database/sql additions

constant SQL_LEVEL_DEFAULT = 0
constant SQL_LEVEL_READ_UNCOMMITTED = 1
constant SQL_LEVEL_READ_COMMITTED = 2
constant SQL_LEVEL_WRITE_COMMITTED = 3
constant SQL_LEVEL_REPEATABLE_READ = 4
constant SQL_LEVEL_SNAPSHOT = 5
constant SQL_LEVEL_SERIALIZABLE = 6
constant SQL_LEVEL_LINEARIZABLE = 7

alias SqlIsolationLevel = integer

function sql_isolation_level_string(level: integer) -> string {
    if level == 0 then { return "Default" }
    if level == 1 then { return "Read Uncommitted" }
    if level == 2 then { return "Read Committed" }
    if level == 3 then { return "Write Committed" }
    if level == 4 then { return "Repeatable Read" }
    if level == 5 then { return "Snapshot" }
    if level == 6 then { return "Serializable" }
    if level == 7 then { return "Linearizable" }
    return "IsolationLevel(" + string(level) + ")"
}

function sql_null_byte_scan(value: SqlValue) -> Result<SqlNullByte, Error> {
    when value is {
        SqlValue.null_value => { return Result.ok(value: SqlNullByte(byte_value: 0, valid: false)) }
        SqlValue.integer_value(value: v) => {
            if v < 0 or v > 255 then {
                return Result.error(problem: sql_error("sql: converting value to uint8: out of range"))
            }
            return Result.ok(value: SqlNullByte(byte_value: v, valid: true))
        }
        SqlValue.text_value(value: text) => {
            let parsed = parse.integer(text)
            when parsed is {
                Result.ok(value: n) => {
                    if n < 0 or n > 255 then { return Result.error(problem: sql_error("sql: converting value to uint8: out of range")) }
                    return Result.ok(value: SqlNullByte(byte_value: n, valid: true))
                }
                Result.error(problem: e) => { return Result.error(problem: sql_error("sql: converting value to uint8 failed")) }
            }
        }
        SqlValue.float_value(value: f) => { return Result.error(problem: sql_error("sql: converting value to uint8 failed")) }
        SqlValue.bytes_value(value: b) => { return Result.error(problem: sql_error("sql: converting value to uint8 failed")) }
        SqlValue.boolean_value(value: b) => { return Result.error(problem: sql_error("sql: converting value to uint8 failed")) }
    }
    return Result.error(problem: sql_error("sql: converting value to uint8 failed"))
}

function sql_null_byte_value(null_value: SqlNullByte) -> SqlValue {
    if null_value.valid then { return SqlValue.integer_value(value: null_value.byte_value) }
    return SqlValue.null_value
}

function sql_null_int16_scan(value: SqlValue) -> Result<SqlNullInt16, Error> {
    when value is {
        SqlValue.null_value => { return Result.ok(value: SqlNullInt16(int16_value: 0, valid: false)) }
        SqlValue.integer_value(value: v) => {
            if v < -32768 or v > 32767 then {
                return Result.error(problem: sql_error("sql: converting value to int16: out of range"))
            }
            return Result.ok(value: SqlNullInt16(int16_value: v, valid: true))
        }
        SqlValue.text_value(value: text) => {
            let parsed = parse.integer(text)
            when parsed is {
                Result.ok(value: n) => {
                    if n < -32768 or n > 32767 then { return Result.error(problem: sql_error("sql: converting value to int16: out of range")) }
                    return Result.ok(value: SqlNullInt16(int16_value: n, valid: true))
                }
                Result.error(problem: e) => { return Result.error(problem: sql_error("sql: converting value to int16 failed")) }
            }
        }
        SqlValue.float_value(value: f) => { return Result.error(problem: sql_error("sql: converting value to int16 failed")) }
        SqlValue.bytes_value(value: b) => { return Result.error(problem: sql_error("sql: converting value to int16 failed")) }
        SqlValue.boolean_value(value: b) => { return Result.error(problem: sql_error("sql: converting value to int16 failed")) }
    }
    return Result.error(problem: sql_error("sql: converting value to int16 failed"))
}

function sql_null_int16_value(null_value: SqlNullInt16) -> SqlValue {
    if null_value.valid then { return SqlValue.integer_value(value: null_value.int16_value) }
    return SqlValue.null_value
}

function sql_null_int32_scan(value: SqlValue) -> Result<SqlNullInt32, Error> {
    when value is {
        SqlValue.null_value => { return Result.ok(value: SqlNullInt32(int32_value: 0, valid: false)) }
        SqlValue.integer_value(value: v) => {
            if v < -2147483648 or v > 2147483647 then {
                return Result.error(problem: sql_error("sql: converting value to int32: out of range"))
            }
            return Result.ok(value: SqlNullInt32(int32_value: v, valid: true))
        }
        SqlValue.text_value(value: text) => {
            let parsed = parse.integer(text)
            when parsed is {
                Result.ok(value: n) => {
                    if n < -2147483648 or n > 2147483647 then { return Result.error(problem: sql_error("sql: converting value to int32: out of range")) }
                    return Result.ok(value: SqlNullInt32(int32_value: n, valid: true))
                }
                Result.error(problem: e) => { return Result.error(problem: sql_error("sql: converting value to int32 failed")) }
            }
        }
        SqlValue.float_value(value: f) => { return Result.error(problem: sql_error("sql: converting value to int32 failed")) }
        SqlValue.bytes_value(value: b) => { return Result.error(problem: sql_error("sql: converting value to int32 failed")) }
        SqlValue.boolean_value(value: b) => { return Result.error(problem: sql_error("sql: converting value to int32 failed")) }
    }
    return Result.error(problem: sql_error("sql: converting value to int32 failed"))
}

function sql_null_int32_value(null_value: SqlNullInt32) -> SqlValue {
    if null_value.valid then { return SqlValue.integer_value(value: null_value.int32_value) }
    return SqlValue.null_value
}

function sql_null_time_scan(value: SqlValue) -> Result<SqlNullTime, Error> {
    when value is {
        SqlValue.null_value => { return Result.ok(value: SqlNullTime(time_value: "", valid: false)) }
        SqlValue.text_value(value: text) => { return Result.ok(value: SqlNullTime(time_value: text, valid: true)) }
        SqlValue.integer_value(value: v) => { return Result.error(problem: sql_error("sql: unsupported Scan, storing driver.Value type int64 into type *time.Time")) }
        SqlValue.float_value(value: f) => { return Result.error(problem: sql_error("sql: unsupported Scan into type *time.Time")) }
        SqlValue.bytes_value(value: b) => { return Result.error(problem: sql_error("sql: unsupported Scan into type *time.Time")) }
        SqlValue.boolean_value(value: b) => { return Result.error(problem: sql_error("sql: unsupported Scan into type *time.Time")) }
    }
    return Result.error(problem: sql_error("sql: unsupported Scan into type *time.Time"))
}

function sql_null_time_value(null_value: SqlNullTime) -> SqlValue {
    if null_value.valid then { return SqlValue.text_value(value: null_value.time_value) }
    return SqlValue.null_value
}

function sql_drivers() -> [string] {
    return sql_db_drivers()
}

function sql_db_drivers() -> [string] {
    let mutable names: [string] = []
    let mutable i = 0
    while i < SQL_DRIVER_REGISTRY.entries.length() {
        names.push(SQL_DRIVER_REGISTRY.entries[i].name)
        i += 1
    }
    names.push("mem")
    names.push("memory")
    names.push("sqlite-mem")
    return names
}

function sql_db_conn(mutable db: SqlDB) -> Result<SqlConn, Error> {
    if db.closed then { return Result.error(problem: sql_error(SQL_ERR_CONN_DONE)) }
    return Result.ok(value: SqlConn(db: db, closed: false))
}

function sql_conn_check(conn: SqlConn) -> Result<unit, Error> {
    if conn.closed or conn.db.closed then { return Result.error(problem: sql_error(SQL_ERR_CONN_DONE)) }
    return Result.ok(value: ())
}

function sql_conn_close(mutable conn: SqlConn) -> Result<unit, Error> {
    conn.closed = true
    return Result.ok(value: ())
}

function sql_conn_begin_tx(mutable conn: SqlConn, options: SqlTxOptions) -> Result<SqlTx, Error> {
    let check = sql_conn_check(conn)
    when check is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    if options.isolation != 0 then {
        return Result.error(problem: sql_error("sql: driver does not support isolation level " + sql_isolation_level_string(options.isolation)))
    }
    return sql_db_begin_tx(conn.db, options.read_only)
}

function sql_conn_exec_context(mutable conn: SqlConn, query: string, args: [SqlValue]) -> Result<SqlResult, Error> {
    let check = sql_conn_check(conn)
    when check is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    return sql_db_exec(conn.db, query, args)
}

function sql_conn_query_context(mutable conn: SqlConn, query: string, args: [SqlValue]) -> Result<SqlRows, Error> {
    let check = sql_conn_check(conn)
    when check is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    return sql_db_query(conn.db, query, args)
}

function sql_conn_query_row_context(mutable conn: SqlConn, query: string, args: [SqlValue]) -> SqlRow {
    let result = sql_conn_query_context(conn, query, args)
    when result is {
        Result.error(problem: e) => {
            return SqlRow(rows: sql_empty_rows(), has_error: true, error_message: e.message, scanned: false)
        }
        Result.ok(value: rows_value) => {
            let mutable rows = rows_value
            if sql_rows_next(rows) then {
                return SqlRow(rows: rows, has_error: false, error_message: "", scanned: false)
            }
            return SqlRow(rows: rows, has_error: true, error_message: SQL_ERR_NO_ROWS, scanned: false)
        }
    }
}

function sql_conn_prepare_context(mutable conn: SqlConn, query: string) -> Result<SqlStmt, Error> {
    let check = sql_conn_check(conn)
    when check is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    return sql_db_prepare(conn.db, query)
}

function sql_conn_ping_context(conn: SqlConn) -> Result<unit, Error> {
    let check = sql_conn_check(conn)
    when check is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    return sql_db_ping(conn.db)
}

function sql_conn_raw(conn: SqlConn, callback: function(SqlDB) -> Result<unit, Error>) -> Result<unit, Error> {
    let check = sql_conn_check(conn)
    when check is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    return callback(conn.db)
}

function sql_tx_stmt(tx: SqlTx, stmt: SqlStmt) -> Result<SqlStmt, Error> {
    let check = sql_tx_check(tx)
    when check is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    if stmt.closed then { return Result.error(problem: sql_error("sql: statement is closed")) }
    return Result.ok(value: SqlStmt(db: sql_tx_temp(tx), query: stmt.query, closed: false))
}

function sql_tx_stmt_context(tx: SqlTx, stmt: SqlStmt) -> Result<SqlStmt, Error> {
    return sql_tx_stmt(tx, stmt)
}

function sql_database_type_name(value: SqlValue) -> string {
    when value is {
        SqlValue.null_value => { return "" }
        SqlValue.integer_value(value: v) => { return "INTEGER" }
        SqlValue.float_value(value: f) => { return "REAL" }
        SqlValue.text_value(value: s) => { return "TEXT" }
        SqlValue.bytes_value(value: b) => { return "BLOB" }
        SqlValue.boolean_value(value: b) => { return "BOOLEAN" }
    }
    return ""
}

function sql_scan_type_name(value: SqlValue) -> string {
    when value is {
        SqlValue.null_value => { return "any" }
        SqlValue.integer_value(value: v) => { return "int64" }
        SqlValue.float_value(value: f) => { return "float64" }
        SqlValue.text_value(value: s) => { return "string" }
        SqlValue.bytes_value(value: b) => { return "[]uint8" }
        SqlValue.boolean_value(value: b) => { return "bool" }
    }
    return "any"
}

function sql_rows_column_types(rows: SqlRows) -> [SqlColumnType] {
    let mutable types: [SqlColumnType] = []
    let mutable c = 0
    while c < rows.columns.length() {
        let mutable sample = SqlValue.null_value
        let mutable found = false
        let mutable nullable = false
        let mutable r = 0
        while r < rows.data.length() {
            if c < rows.data[r].length() then {
                let value = rows.data[r][c]
                when value is {
                    SqlValue.null_value => { nullable = true }
                    SqlValue.integer_value(value: v) => { if not found then { sample = value }; found = true }
                    SqlValue.float_value(value: f) => { if not found then { sample = value }; found = true }
                    SqlValue.text_value(value: s) => { if not found then { sample = value }; found = true }
                    SqlValue.bytes_value(value: b) => { if not found then { sample = value }; found = true }
                    SqlValue.boolean_value(value: b) => { if not found then { sample = value }; found = true }
                }
            }
            r += 1
        }
        types.push(SqlColumnType(
            name: rows.columns[c],
            database_type_name: sql_database_type_name(sample),
            length: -1,
            has_length: false,
            decimal_precision: 0,
            decimal_scale: 0,
            has_decimal: false,
            nullable: nullable,
            has_nullable: true,
            scan_type: sql_scan_type_name(sample)))
        c += 1
    }
    return types
}

function sql_column_type_name(column: SqlColumnType) -> string { return column.name }
function sql_column_type_database_type_name(column: SqlColumnType) -> string { return column.database_type_name }
function sql_column_type_length(column: SqlColumnType) -> Option<integer> {
    if column.has_length then { return Option.some(value: column.length) }
    return none
}
function sql_column_type_decimal_size(column: SqlColumnType) -> Option<(integer, integer)> {
    if column.has_decimal then { return Option.some(value: (column.decimal_precision, column.decimal_scale)) }
    return none
}
function sql_column_type_nullable(column: SqlColumnType) -> Option<boolean> {
    if column.has_nullable then { return Option.some(value: column.nullable) }
    return none
}
function sql_column_type_scan_type(column: SqlColumnType) -> string {
    return column.scan_type
}

function sql_convert_assign(dest: SqlValue, src: SqlValue) -> Result<SqlValue, Error> {
    when dest is {
        SqlValue.null_value => { return Result.ok(value: src) }
        SqlValue.text_value(value: text) => {
            when src is {
                SqlValue.null_value => { return Result.ok(value: SqlValue.null_value) }
                SqlValue.bytes_value(value: b) => {
                    let s = bytes.to_string(b)
                    when s is {
                        Result.ok(value: t) => { return Result.ok(value: SqlValue.text_value(value: t)) }
                        Result.error(problem: e) => { return Result.error(problem: sql_error("sql: cannot convert bytes to string")) }
                    }
                }
                SqlValue.text_value(value: s) => { return Result.ok(value: src) }
                SqlValue.integer_value(value: v) => { return Result.ok(value: SqlValue.text_value(value: string(v))) }
                SqlValue.float_value(value: f) => { return Result.ok(value: SqlValue.text_value(value: string(f))) }
                SqlValue.boolean_value(value: b) => {
                    if b then { return Result.ok(value: SqlValue.text_value(value: "true")) }
                    return Result.ok(value: SqlValue.text_value(value: "false"))
                }
            }
        }
        SqlValue.integer_value(value: n) => {
            when src is {
                SqlValue.null_value => { return Result.ok(value: SqlValue.null_value) }
                SqlValue.integer_value(value: v) => { return Result.ok(value: src) }
                SqlValue.float_value(value: f) => {
                    when sql_float_to_int64(f) is {
                        Option.some(value: converted) => { return Result.ok(value: SqlValue.integer_value(value: converted)) }
                        Option.none => { return Result.error(problem: sql_error("sql: cannot convert float to integer")) }
                    }
                }
                SqlValue.boolean_value(value: b) => {
                    if b then { return Result.ok(value: SqlValue.integer_value(value: 1)) }
                    return Result.ok(value: SqlValue.integer_value(value: 0))
                }
                SqlValue.text_value(value: s) => {
                    let parsed = parse.integer(s)
                    when parsed is {
                        Result.ok(value: v) => { return Result.ok(value: SqlValue.integer_value(value: v)) }
                        Result.error(problem: e) => { return Result.error(problem: sql_error("sql: converting string to integer failed")) }
                    }
                }
                SqlValue.bytes_value(value: b) => { return Result.error(problem: sql_error("sql: unsupported Scan, storing driver.Value type []uint8 into type *int64")) }
            }
        }
        SqlValue.bytes_value(value: b) => {
            when src is {
                SqlValue.null_value => { return Result.ok(value: SqlValue.null_value) }
                SqlValue.bytes_value(value: v) => { return Result.ok(value: SqlValue.bytes_value(value: bytes.copy(v))) }
                SqlValue.text_value(value: s) => { return Result.ok(value: SqlValue.bytes_value(value: bytes.from_string(s))) }
                SqlValue.integer_value(value: v) => { return Result.ok(value: SqlValue.bytes_value(value: bytes.from_string(string(v)))) }
                SqlValue.float_value(value: f) => { return Result.ok(value: SqlValue.bytes_value(value: bytes.from_string(string(f)))) }
                SqlValue.boolean_value(value: v) => {
                    if v then { return Result.ok(value: SqlValue.bytes_value(value: bytes.from_string("true"))) }
                    return Result.ok(value: SqlValue.bytes_value(value: bytes.from_string("false")))
                }
            }
        }
        SqlValue.float_value(value: f) => {
            when src is {
                SqlValue.null_value => { return Result.ok(value: SqlValue.null_value) }
                SqlValue.float_value(value: v) => { return Result.ok(value: src) }
                SqlValue.integer_value(value: v) => { return Result.ok(value: SqlValue.float_value(value: v as float)) }
                SqlValue.text_value(value: s) => {
                    let parsed = parse.float(s)
                    when parsed is {
                        Result.ok(value: v) => { return Result.ok(value: SqlValue.float_value(value: v)) }
                        Result.error(problem: e) => { return Result.error(problem: sql_error("sql: converting string to float failed")) }
                    }
                }
                SqlValue.bytes_value(value: b) => { return Result.error(problem: sql_error("sql: unsupported Scan into type *float64")) }
                SqlValue.boolean_value(value: b) => { return Result.error(problem: sql_error("sql: unsupported Scan into type *float64")) }
            }
        }
        SqlValue.boolean_value(value: b) => {
            when src is {
                SqlValue.null_value => { return Result.ok(value: SqlValue.null_value) }
                SqlValue.boolean_value(value: v) => { return Result.ok(value: src) }
                SqlValue.integer_value(value: v) => {
                    if v == 0 then { return Result.ok(value: SqlValue.boolean_value(value: false)) }
                    if v == 1 then { return Result.ok(value: SqlValue.boolean_value(value: true)) }
                    return Result.error(problem: sql_error("sql: cannot convert integer to bool"))
                }
                SqlValue.text_value(value: s) => {
                    when sql_parse_bool_text(s) is {
                        Option.some(value: parsed_bool) => { return Result.ok(value: SqlValue.boolean_value(value: parsed_bool)) }
                        Option.none => { return Result.error(problem: sql_error("sql: cannot convert string to bool")) }
                    }
                }
                SqlValue.bytes_value(value: v) => { return Result.error(problem: sql_error("sql: unsupported Scan into type *bool")) }
                SqlValue.float_value(value: v) => { return Result.error(problem: sql_error("sql: unsupported Scan into type *bool")) }
            }
        }
    }
    return Result.ok(value: src)
}
