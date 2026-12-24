// X standard library: database/sql/driver interfaces and in-memory driver
// implementation (module sqldriver)
//
// Declares the database/sql/driver interfaces and value converters, and
// implements a concrete in-memory driver adapter over the sql module.

module sqldriver

import bytes
import errors
import parse
import sql

record DriverMem {
    name: string,
}

record DriverConnector {
    driver: DriverMem,
    dsn: string,
}

record DriverConn {
    db: SqlDB,
    closed: boolean,
}

record DriverStmt {
    conn: DriverConn,
    query: string,
    closed: boolean,
}

record DriverTx {
    tx: SqlTx,
}

record DriverRows {
    rows: SqlRows,
}

record DriverConverter {
    kind: integer,
}

record DriverNull {
    converter: DriverConverter,
}

record DriverNotNull {
    converter: DriverConverter,
}

record DriverTxOptions {
    isolation: integer,
    read_only: boolean,
}

record DriverScanContext {
    query_id: integer,
}

record DriverNoRows {
    marker: integer,
}

record DriverValuer {
    stored: SqlValue,
}

alias SqldriverIsolationLevel = integer

interface SqldriverDriver {
    function open(self, name: string) -> Result<DriverConn, Error>,
}

interface SqldriverDriverContext {
    function open_connector(self, name: string) -> Result<DriverConnector, Error>,
}

interface SqldriverConnector {
    function connect(self) -> Result<DriverConn, Error>,
    function driver(self) -> DriverMem,
}

interface SqldriverConn {
    function prepare(self, query: string) -> Result<DriverStmt, Error>,
    function close(self) -> Result<unit, Error>,
    function begin(self) -> Result<DriverTx, Error>,
}

interface SqldriverConnBeginTx {
    function begin_tx(self, options: DriverTxOptions) -> Result<DriverTx, Error>,
}

interface SqldriverConnPrepareContext {
    function prepare_context(self, query: string) -> Result<DriverStmt, Error>,
}

interface SqldriverPinger {
    function ping(self) -> Result<unit, Error>,
}

interface SqldriverExecer {
    function exec(self, query: string, args: [SqlValue]) -> Result<SqlResult, Error>,
}

interface SqldriverExecerContext {
    function exec_context(self, query: string, args: [SqlValue]) -> Result<SqlResult, Error>,
}

interface SqldriverQueryer {
    function query(self, query: string, args: [SqlValue]) -> Result<DriverRows, Error>,
}

interface SqldriverQueryerContext {
    function query_context(self, query: string, args: [SqlValue]) -> Result<DriverRows, Error>,
}

interface SqldriverSessionResetter {
    function reset_session(self) -> Result<unit, Error>,
}

interface SqldriverValidator {
    function is_valid(self) -> boolean,
}

interface SqldriverNamedValueChecker {
    function check_named_value(self, value: SqlNamedValue) -> Result<SqlNamedValue, Error>,
}

interface SqldriverStmt {
    function close(self) -> Result<unit, Error>,
    function num_input(self) -> integer,
    function exec(self, args: [SqlValue]) -> Result<SqlResult, Error>,
    function query(self, args: [SqlValue]) -> Result<DriverRows, Error>,
}

interface SqldriverStmtExecContext {
    function exec_context(self, args: [SqlValue]) -> Result<SqlResult, Error>,
}

interface SqldriverStmtQueryContext {
    function query_context(self, args: [SqlValue]) -> Result<DriverRows, Error>,
}

interface SqldriverTx {
    function commit(self) -> Result<unit, Error>,
    function rollback(self) -> Result<unit, Error>,
}

interface SqldriverRows {
    function columns(self) -> Result<[string], Error>,
    function close(self) -> Result<unit, Error>,
    function next(self) -> Result<Option<[SqlValue]>, Error>,
}

interface SqldriverRowsColumnScanner {
    function next_row(self) -> Result<boolean, Error>,
    function scan_column(self, context: DriverScanContext, index: integer) -> Result<SqlValue, Error>,
}

interface SqldriverRowsNextResultSet {
    function has_next_result_set(self) -> boolean,
    function next_result_set(self) -> Result<unit, Error>,
}

interface SqldriverRowsColumnTypeScanType {
    function column_type_scan_type(self, index: integer) -> string,
}

interface SqldriverRowsColumnTypeDatabaseTypeName {
    function column_type_database_type_name(self, index: integer) -> string,
}

interface SqldriverRowsColumnTypeLength {
    function column_type_length(self, index: integer) -> Option<integer>,
}

interface SqldriverRowsColumnTypeNullable {
    function column_type_nullable(self, index: integer) -> Option<boolean>,
}

interface SqldriverRowsColumnTypePrecisionScale {
    function column_type_precision_scale(self, index: integer) -> Option<(integer, integer)>,
}

interface SqldriverValueConverter {
    function convert_value(self, value: SqlValue) -> Result<SqlValue, Error>,
}

interface SqldriverValuer {
    function value(self) -> Result<SqlValue, Error>,
}

interface SqldriverColumnConverter {
    function column_converter(self, index: integer) -> DriverConverter,
}

function sqldriver_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function sqldriver_err_skip() -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: "driver: skip fast-path; continue as if unimplemented")
}

function sqldriver_err_bad_conn() -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: "driver: bad connection")
}

function sqldriver_err_remove_argument() -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: "driver: remove argument from query")
}

function sqldriver_result_no_rows() -> DriverNoRows {
    return DriverNoRows(marker: 0)
}

function sqldriver_valuer_value(valuer: DriverValuer) -> Result<SqlValue, Error> {
    return Result.ok(value: valuer.stored)
}

function sqldriver_no_rows_last_insert_id(rows: DriverNoRows) -> Result<integer, Error> {
    return Result.error(problem: sqldriver_error("driver: no rows returned"))
}

function sqldriver_no_rows_rows_affected(rows: DriverNoRows) -> Result<integer, Error> {
    return Result.error(problem: sqldriver_error("driver: no rows returned"))
}

function sqldriver_mem_driver(name: string) -> DriverMem {
    return DriverMem(name: name)
}

function sqldriver_driver_open(driver: DriverMem, name: string) -> Result<DriverConn, Error> {
    let result = sql.open("mem", name)
    when result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: db) => {
            return Result.ok(value: DriverConn(db: db, closed: false))
        }
    }
    return Result.error(problem: sqldriver_error("driver: open failed"))
}

function sqldriver_driver_open_connector(driver: DriverMem, name: string) -> Result<DriverConnector, Error> {
    return Result.ok(value: DriverConnector(driver: driver, dsn: name))
}

function sqldriver_connector_connect(connector: DriverConnector) -> Result<DriverConn, Error> {
    return sqldriver_driver_open(connector.driver, connector.dsn)
}

function sqldriver_connector_driver(connector: DriverConnector) -> DriverMem {
    return connector.driver
}

function sqldriver_conn_check(conn: DriverConn) -> Result<unit, Error> {
    if conn.closed then {
        return Result.error(problem: sqldriver_err_bad_conn())
    }
    return Result.ok(value: ())
}

function sqldriver_conn_close(mutable conn: DriverConn) -> Result<unit, Error> {
    conn.closed = true
    return Result.ok(value: ())
}

function sqldriver_conn_prepare(conn: DriverConn, query: string) -> Result<DriverStmt, Error> {
    let check = sqldriver_conn_check(conn)
    when check is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    return Result.ok(value: DriverStmt(conn: conn, query: query, closed: false))
}

function sqldriver_conn_prepare_context(conn: DriverConn, query: string) -> Result<DriverStmt, Error> {
    return sqldriver_conn_prepare(conn, query)
}

function sqldriver_conn_begin(conn: DriverConn) -> Result<DriverTx, Error> {
    let check = sqldriver_conn_check(conn)
    when check is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    let mutable db = conn.db
    let result = sql.db_begin(db)
    when result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: tx) => { return Result.ok(value: DriverTx(tx: tx)) }
    }
    return Result.error(problem: sqldriver_error("driver: begin failed"))
}

function sqldriver_conn_begin_tx(conn: DriverConn, options: DriverTxOptions) -> Result<DriverTx, Error> {
    let check = sqldriver_conn_check(conn)
    when check is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    if options.isolation != 0 then {
        return Result.error(problem: sqldriver_error("driver: unsupported isolation level"))
    }
    let mutable db = conn.db
    let result = sql.db_begin_tx(db, options.read_only)
    when result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: tx) => { return Result.ok(value: DriverTx(tx: tx)) }
    }
    return Result.error(problem: sqldriver_error("driver: begin tx failed"))
}

function sqldriver_conn_ping(conn: DriverConn) -> Result<unit, Error> {
    let check = sqldriver_conn_check(conn)
    when check is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    let mutable db = conn.db
    return sql.db_ping(db)
}

function sqldriver_conn_exec(conn: DriverConn, query: string, args: [SqlValue]) -> Result<SqlResult, Error> {
    let check = sqldriver_conn_check(conn)
    when check is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    let mutable db = conn.db
    return sql.db_exec(db, query, args)
}

function sqldriver_conn_exec_context(conn: DriverConn, query: string, args: [SqlValue]) -> Result<SqlResult, Error> {
    return sqldriver_conn_exec(conn, query, args)
}

function sqldriver_conn_query(conn: DriverConn, query: string, args: [SqlValue]) -> Result<DriverRows, Error> {
    let check = sqldriver_conn_check(conn)
    when check is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    let mutable db = conn.db
    let result = sql.db_query(db, query, args)
    when result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: rows) => { return Result.ok(value: DriverRows(rows: rows)) }
    }
    return Result.error(problem: sqldriver_error("driver: query failed"))
}

function sqldriver_conn_query_context(conn: DriverConn, query: string, args: [SqlValue]) -> Result<DriverRows, Error> {
    return sqldriver_conn_query(conn, query, args)
}

function sqldriver_conn_reset_session(conn: DriverConn) -> Result<unit, Error> {
    return sqldriver_conn_check(conn)
}

function sqldriver_conn_is_valid(conn: DriverConn) -> boolean {
    return not conn.closed
}

function sqldriver_conn_check_named_value(conn: DriverConn, value: SqlNamedValue) -> Result<SqlNamedValue, Error> {
    let check = sqldriver_conn_check(conn)
    when check is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    return Result.ok(value: value)
}

function sqldriver_stmt_check(stmt: DriverStmt) -> Result<unit, Error> {
    if stmt.closed then {
        return Result.error(problem: sqldriver_error("driver: statement is closed"))
    }
    return Result.ok(value: ())
}

function sqldriver_stmt_close(mutable stmt: DriverStmt) -> Result<unit, Error> {
    stmt.closed = true
    return Result.ok(value: ())
}

function sqldriver_stmt_num_input(stmt: DriverStmt) -> integer {
    return -1
}

function sqldriver_stmt_exec(stmt: DriverStmt, args: [SqlValue]) -> Result<SqlResult, Error> {
    let check = sqldriver_stmt_check(stmt)
    when check is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    return sqldriver_conn_exec(stmt.conn, stmt.query, args)
}

function sqldriver_stmt_exec_context(stmt: DriverStmt, args: [SqlValue]) -> Result<SqlResult, Error> {
    return sqldriver_stmt_exec(stmt, args)
}

function sqldriver_stmt_query(stmt: DriverStmt, args: [SqlValue]) -> Result<DriverRows, Error> {
    let check = sqldriver_stmt_check(stmt)
    when check is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: u) => { }
    }
    return sqldriver_conn_query(stmt.conn, stmt.query, args)
}

function sqldriver_stmt_query_context(stmt: DriverStmt, args: [SqlValue]) -> Result<DriverRows, Error> {
    return sqldriver_stmt_query(stmt, args)
}

function sqldriver_tx_commit(mutable tx: DriverTx) -> Result<unit, Error> {
    let mutable inner = tx.tx
    let result = sql.tx_commit(inner)
    tx.tx = inner
    return result
}

function sqldriver_tx_rollback(mutable tx: DriverTx) -> Result<unit, Error> {
    let mutable inner = tx.tx
    let result = sql.tx_rollback(inner)
    tx.tx = inner
    return result
}

function sqldriver_rows_columns(rows: DriverRows) -> Result<[string], Error> {
    return sql.rows_columns(rows.rows)
}

function sqldriver_rows_close(mutable rows: DriverRows) -> Result<unit, Error> {
    let mutable inner = rows.rows
    let result = sql.rows_close(inner)
    rows.rows = inner
    return result
}

function sqldriver_rows_next(mutable rows: DriverRows) -> Result<Option<[SqlValue]>, Error> {
    let mutable inner = rows.rows
    if sql.rows_next(inner) then {
        rows.rows = inner
        let scanned = sql.rows_scan(inner)
        when scanned is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: row) => { return Result.ok(value: Option.some(value: row)) }
        }
    }
    rows.rows = inner
    return Result.ok(value: Option.none)
}

function sqldriver_rows_next_row(mutable rows: DriverRows) -> Result<boolean, Error> {
    let mutable inner = rows.rows
    let advanced = sql.rows_next(inner)
    rows.rows = inner
    return Result.ok(value: advanced)
}

function sqldriver_rows_scan_column(rows: DriverRows, context: DriverScanContext, index: integer) -> Result<SqlValue, Error> {
    let mutable inner = rows.rows
    let scanned = sql.rows_scan(inner)
    when scanned is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: row) => {
            if index < 0 or index >= row.length() then {
                return Result.error(problem: sqldriver_error("driver: column index out of range"))
            }
            return Result.ok(value: row[index])
        }
    }
    return Result.error(problem: sqldriver_error("driver: scan column failed"))
}

function sqldriver_rows_has_next_result_set(rows: DriverRows) -> boolean {
    return false
}

function sqldriver_rows_next_result_set(rows: DriverRows) -> Result<unit, Error> {
    return Result.error(problem: sqldriver_error("driver: no next result set"))
}

function sqldriver_rows_column_type_scan_type(rows: DriverRows, index: integer) -> string {
    let types = sql.rows_column_types(rows.rows)
    if index >= 0 and index < types.length() then {
        return sql.column_type_scan_type(types[index])
    }
    return "any"
}

function sqldriver_rows_column_type_database_type_name(rows: DriverRows, index: integer) -> string {
    let types = sql.rows_column_types(rows.rows)
    if index >= 0 and index < types.length() then {
        return sql.column_type_database_type_name(types[index])
    }
    return ""
}

function sqldriver_rows_column_type_length(rows: DriverRows, index: integer) -> Option<integer> {
    let types = sql.rows_column_types(rows.rows)
    if index >= 0 and index < types.length() then {
        return sql.column_type_length(types[index])
    }
    return Option.none
}

function sqldriver_rows_column_type_nullable(rows: DriverRows, index: integer) -> Option<boolean> {
    let types = sql.rows_column_types(rows.rows)
    if index >= 0 and index < types.length() then {
        return sql.column_type_nullable(types[index])
    }
    return Option.none
}

function sqldriver_rows_column_type_precision_scale(rows: DriverRows, index: integer) -> Option<(integer, integer)> {
    let types = sql.rows_column_types(rows.rows)
    if index >= 0 and index < types.length() then {
        return sql.column_type_decimal_size(types[index])
    }
    return Option.none
}

function sqldriver_rows_column_converter(rows: DriverRows, index: integer) -> DriverConverter {
    return DriverConverter(kind: 0)
}

function sqldriver_bool_converter() -> DriverConverter {
    return DriverConverter(kind: 1)
}

function sqldriver_int32_converter() -> DriverConverter {
    return DriverConverter(kind: 2)
}

function sqldriver_string_converter() -> DriverConverter {
    return DriverConverter(kind: 3)
}

function sqldriver_default_parameter_converter() -> DriverConverter {
    return DriverConverter(kind: 0)
}

function sqldriver_convert_value(converter: DriverConverter, value: SqlValue) -> Result<SqlValue, Error> {
    if converter.kind == 1 then {
        when value is {
            SqlValue.boolean_value(value: b) => { return Result.ok(value: value) }
            SqlValue.integer_value(value: n) => {
                if n == 0 then { return Result.ok(value: SqlValue.boolean_value(value: false)) }
                if n == 1 then { return Result.ok(value: SqlValue.boolean_value(value: true)) }
                return Result.error(problem: sqldriver_error("sql/driver: couldn't convert integer into type bool"))
            }
            SqlValue.text_value(value: s) => {
                let parsed = parse.boolean(s)
                when parsed is {
                    Result.ok(value: b) => { return Result.ok(value: SqlValue.boolean_value(value: b)) }
                    Result.error(problem: e) => { return Result.error(problem: sqldriver_error("sql/driver: couldn't convert string into type bool")) }
                }
            }
            SqlValue.bytes_value(value: b) => {
                let text = bytes.to_string(b)
                when text is {
                    Result.ok(value: s) => {
                        let parsed = parse.boolean(s)
                        when parsed is {
                            Result.ok(value: flag) => { return Result.ok(value: SqlValue.boolean_value(value: flag)) }
                            Result.error(problem: e) => { return Result.error(problem: sqldriver_error("sql/driver: couldn't convert bytes into type bool")) }
                        }
                    }
                    Result.error(problem: e) => { return Result.error(problem: sqldriver_error("sql/driver: couldn't convert bytes into type bool")) }
                }
            }
            SqlValue.null_value => { return Result.error(problem: sqldriver_error("sql/driver: couldn't convert nil into type bool")) }
            SqlValue.float_value(value: f) => { return Result.error(problem: sqldriver_error("sql/driver: couldn't convert float into type bool")) }
        }
    }
    if converter.kind == 2 then {
        when value is {
            SqlValue.integer_value(value: n) => {
                if n < -2147483648 or n > 2147483647 then {
                    return Result.error(problem: sqldriver_error("sql/driver: value overflows int32"))
                }
                return Result.ok(value: value)
            }
            SqlValue.text_value(value: s) => {
                let parsed = parse.integer(s)
                when parsed is {
                    Result.ok(value: n) => {
                        if n < -2147483648 or n > 2147483647 then { return Result.error(problem: sqldriver_error("sql/driver: value overflows int32")) }
                        return Result.ok(value: SqlValue.integer_value(value: n))
                    }
                    Result.error(problem: e) => { return Result.error(problem: sqldriver_error("sql/driver: value can't be converted to int32")) }
                }
            }
            SqlValue.null_value => { return Result.error(problem: sqldriver_error("sql/driver: unsupported value converting to int32")) }
            SqlValue.float_value(value: f) => { return Result.error(problem: sqldriver_error("sql/driver: unsupported value converting to int32")) }
            SqlValue.bytes_value(value: b) => { return Result.error(problem: sqldriver_error("sql/driver: unsupported value converting to int32")) }
            SqlValue.boolean_value(value: b) => { return Result.error(problem: sqldriver_error("sql/driver: unsupported value converting to int32")) }
        }
    }
    if converter.kind == 3 then {
        when value is {
            SqlValue.text_value(value: s) => { return Result.ok(value: value) }
            SqlValue.bytes_value(value: b) => {
                when bytes.to_string(b) is {
                    Result.ok(value: s) => { return Result.ok(value: SqlValue.text_value(value: s)) }
                    Result.error(problem: e) => { return Result.error(problem: sqldriver_error("sql/driver: couldn't convert bytes into type string")) }
                }
            }
            SqlValue.null_value => { return Result.ok(value: SqlValue.text_value(value: "<nil>")) }
            SqlValue.integer_value(value: n) => { return Result.ok(value: SqlValue.text_value(value: string(n))) }
            SqlValue.float_value(value: f) => { return Result.ok(value: SqlValue.text_value(value: string(f))) }
            SqlValue.boolean_value(value: b) => {
                if b then { return Result.ok(value: SqlValue.text_value(value: "true")) }
                return Result.ok(value: SqlValue.text_value(value: "false"))
            }
        }
    }
    // DefaultParameterConverter accepts all driver.Value types unchanged.
    return Result.ok(value: value)
}

function sqldriver_null_convert_value(null_value: DriverNull, value: SqlValue) -> Result<SqlValue, Error> {
    when value is {
        SqlValue.null_value => { return Result.ok(value: SqlValue.null_value) }
        SqlValue.integer_value(value: v) => { }
        SqlValue.float_value(value: v) => { }
        SqlValue.text_value(value: v) => { }
        SqlValue.bytes_value(value: v) => { }
        SqlValue.boolean_value(value: v) => { }
    }
    return sqldriver_convert_value(null_value.converter, value)
}

function sqldriver_not_null_convert_value(not_null: DriverNotNull, value: SqlValue) -> Result<SqlValue, Error> {
    when value is {
        SqlValue.null_value => { return Result.error(problem: sqldriver_error("nil value not allowed")) }
        SqlValue.integer_value(value: v) => { }
        SqlValue.float_value(value: v) => { }
        SqlValue.text_value(value: v) => { }
        SqlValue.bytes_value(value: v) => { }
        SqlValue.boolean_value(value: v) => { }
    }
    return sqldriver_convert_value(not_null.converter, value)
}
