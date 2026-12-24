import bigint
import bytes
import sql
import testing

function main() {
    testing.equal(sql.isolation_level_string(0), "Default", "iso default")
    testing.equal(sql.isolation_level_string(6), "Serializable", "iso serializable")
    testing.equal(sql.isolation_level_string(99), "IsolationLevel(99)", "iso unknown")
    when sql.null_byte_scan(SqlValue.integer_value(value: 255)) is {
        Result.ok(value: b) => { testing.is_true(b.valid, "null byte valid"); testing.equal(b.byte_value, 255, "null byte value") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sql.null_byte_scan(SqlValue.integer_value(value: 256)) is {
        Result.ok(value: b) => { testing.fail("byte overflow accepted") }
        Result.error(problem: e) => { }
    }
    when sql.null_int16_scan(SqlValue.text_value(value: "-32768")) is {
        Result.ok(value: v) => { testing.equal(v.int16_value, -32768, "null int16 min") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sql.null_int16_scan(SqlValue.integer_value(value: 40000)) is {
        Result.ok(value: v) => { testing.fail("int16 overflow accepted") }
        Result.error(problem: e) => { }
    }
    when sql.null_int32_scan(SqlValue.integer_value(value: 2147483647)) is {
        Result.ok(value: v) => { testing.equal(v.int32_value, 2147483647, "null int32 max") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sql.null_time_scan(SqlValue.text_value(value: "2026-01-02T03:04:05Z")) is {
        Result.ok(value: v) => { testing.equal(v.time_value, "2026-01-02T03:04:05Z", "null time scan") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sql.null_byte_value(SqlNullByte(byte_value: 7, valid: true)) is {
        SqlValue.integer_value(value: v) => { testing.equal(v, 7, "null byte value") }
        SqlValue.null_value => { testing.fail("unexpected null") }
        SqlValue.float_value(value: f) => { testing.fail("unexpected float") }
        SqlValue.text_value(value: s) => { testing.fail("unexpected text") }
        SqlValue.bytes_value(value: b) => { testing.fail("unexpected bytes") }
        SqlValue.boolean_value(value: b) => { testing.fail("unexpected bool") }
    }
    let drivers = sql.drivers()
    testing.is_true(drivers.length() >= 1, "drivers registered")
    when sql.open("mem", "") is {
        Result.ok(value: opened) => {
            let mutable db = opened
            let no_args: [SqlValue] = []
            when sql.db_exec(db, "CREATE TABLE t (id INTEGER, name TEXT)", no_args) is {
                Result.ok(value: r) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let mutable args: [SqlValue] = []
            args.push(SqlValue.integer_value(value: 1))
            args.push(SqlValue.text_value(value: "one"))
            when sql.db_exec(db, "INSERT INTO t (id, name) VALUES (?, ?)", args) is {
                Result.ok(value: r) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when sql.db_query(db, "SELECT id, name FROM t", no_args) is {
                Result.ok(value: rows) => {
                    let types = sql.rows_column_types(rows)
                    testing.equal(types.length(), 2, "column types count")
                    testing.equal(sql.column_type_name(types[0]), "id", "column type name")
                    testing.equal(sql.column_type_database_type_name(types[0]), "INTEGER", "database type name")
                    testing.equal(sql.column_type_scan_type(types[1]), "string", "scan type name")
                    when sql.column_type_length(types[0]) is {
                        Option.some(value: n) => { testing.fail("length unexpectedly known") }
                        none => { }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when sql.db_conn(db) is {
                Result.ok(value: conn_value) => {
                    let mutable conn = conn_value
                    when sql.conn_ping_context(conn) is {
                        Result.ok(value: u) => { }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    when sql.conn_query_context(conn, "SELECT id, name FROM t", no_args) is {
                        Result.ok(value: rows) => { testing.equal(rows.columns.length(), 2, "conn query columns") }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    let mutable raw_called = false
                    when sql.conn_raw(conn, function(database: SqlDB) -> Result<unit, Error> {
                        raw_called = true
                        return Result.ok(value: ())
                    }) is {
                        Result.ok(value: u) => { testing.is_true(raw_called, "conn raw callback invoked") }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    when sql.conn_begin_tx(conn, SqlTxOptions(isolation: 0, read_only: true)) is {
                        Result.ok(value: tx) => {
                            let mutable mtx = tx
                            when sql.tx_query(mtx, "SELECT id, name FROM t", no_args) is {
                                Result.ok(value: rows) => { testing.equal(rows.data.length(), 1, "tx read only query") }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                            when sql.tx_rollback(mtx) is {
                                Result.ok(value: u) => { }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    when sql.conn_begin_tx(conn, SqlTxOptions(isolation: 6, read_only: false)) is {
                        Result.ok(value: tx) => { testing.fail("unsupported isolation accepted") }
                        Result.error(problem: e) => { }
                    }
                    when sql.conn_close(conn) is {
                        Result.ok(value: u) => { }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    when sql.conn_ping_context(conn) is {
                        Result.ok(value: u) => { testing.fail("closed conn ping succeeded") }
                        Result.error(problem: e) => { }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when sql.db_prepare(db, "SELECT id, name FROM t") is {
                Result.ok(value: stmt) => {
                    let mutable mstmt = stmt
                    when sql.db_begin_tx(db, false) is {
                        Result.ok(value: tx) => {
                            let mutable mtx2 = tx
                            when sql.tx_stmt(mtx2, mstmt) is {
                                Result.ok(value: stmt2) => {
                                    let mutable ms2 = stmt2
                                    testing.equal(ms2.query, "SELECT id, name FROM t", "tx stmt query")
                                    sql.stmt_close(ms2)
                                }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                            sql.tx_rollback(mtx2)
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sql.convert_assign(SqlValue.text_value(value: ""), SqlValue.integer_value(value: 42)) is {
        Result.ok(value: v) => {
            when v is {
                SqlValue.text_value(value: s) => { testing.equal(s, "42", "convert int to text") }
                SqlValue.null_value => { testing.fail("unexpected null") }
                SqlValue.integer_value(value: n) => { testing.fail("unexpected integer") }
                SqlValue.float_value(value: f) => { testing.fail("unexpected float") }
                SqlValue.bytes_value(value: b) => { testing.fail("unexpected bytes") }
                SqlValue.boolean_value(value: b) => { testing.fail("unexpected bool") }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sql.convert_assign(SqlValue.integer_value(value: 0), SqlValue.text_value(value: "nope")) is {
        Result.ok(value: v) => { testing.fail("bad convert accepted") }
        Result.error(problem: e) => { }
    }
    let out = SqlOut(dest: SqlValue.null_value, in: SqlValue.integer_value(value: 1))
    when sql.result_rows_affected(SqlResult(last_insert_id: 0, rows_affected: 3)) is {
        Result.ok(value: n) => { testing.equal(n, 3, "rows affected sanity") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    print("sql more ok")
}
