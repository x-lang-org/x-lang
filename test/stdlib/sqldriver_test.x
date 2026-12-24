import bytes
import sql
import sqldriver
import testing

function main() {
    let driver = sqldriver.mem_driver("mem")
    when sqldriver.driver_open(driver, "dsn") is {
        Result.error(problem: e) => { testing.fail(e.message) }
        Result.ok(value: conn) => {
            when sqldriver.conn_ping(conn) is {
                Result.ok(value: u) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let no_args: [SqlValue] = []
            when sqldriver.conn_exec(conn, "CREATE TABLE items (id INTEGER, name TEXT)", no_args) is {
                Result.error(problem: e) => { testing.fail(e.message) }
                Result.ok(value: r) => { testing.equal(r.rows_affected, 0, "driver create") }
            }
            let mutable args: [SqlValue] = []
            args.push(SqlValue.integer_value(value: 7))
            args.push(SqlValue.text_value(value: "seven"))
            when sqldriver.conn_exec_context(conn, "INSERT INTO items (id, name) VALUES (?, ?)", args) is {
                Result.error(problem: e) => { testing.fail(e.message) }
                Result.ok(value: r) => { testing.equal(r.rows_affected, 1, "driver insert") }
            }
            when sqldriver.conn_prepare(conn, "SELECT id, name FROM items") is {
                Result.error(problem: e) => { testing.fail(e.message) }
                Result.ok(value: stmt) => {
                    testing.equal(sqldriver.stmt_num_input(stmt), -1, "stmt num input")
                    when sqldriver.stmt_query(stmt, no_args) is {
                        Result.error(problem: e) => { testing.fail(e.message) }
                        Result.ok(value: rows) => {
                            when sqldriver.rows_columns(rows) is {
                                Result.ok(value: cols) => { testing.equal(cols.length(), 2, "rows columns") }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                            testing.equal(sqldriver.rows_column_type_database_type_name(rows, 0), "INTEGER", "col type db name")
                            when sqldriver.rows_next_row(rows) is {
                                Result.ok(value: has_row) => {
                                    testing.is_true(has_row, "next row")
                                    when sqldriver.rows_scan_column(rows, DriverScanContext(query_id: 1), 1) is {
                                        Result.ok(value: cell) => {
                                            when cell is {
                                                SqlValue.text_value(value: s) => { testing.equal(s, "seven", "scanned column") }
                                                SqlValue.integer_value(value: n) => { testing.fail("unexpected integer") }
                                                SqlValue.float_value(value: f) => { testing.fail("unexpected float") }
                                                SqlValue.bytes_value(value: b) => { testing.fail("unexpected bytes") }
                                                SqlValue.boolean_value(value: b) => { testing.fail("unexpected bool") }
                                                SqlValue.null_value => { testing.fail("unexpected null") }
                                            }
                                        }
                                        Result.error(problem: e) => { testing.fail(e.message) }
                                    }
                                }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                            when sqldriver.rows_next(rows) is {
                                Result.ok(value: nxt) => {
                                    when nxt is {
                                        Option.none => { }
                                        Option.some(value: row) => { testing.fail("expected EOF") }
                                    }
                                }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                            testing.is_false(sqldriver.rows_has_next_result_set(rows), "no next result set")
                            sqldriver.rows_close(rows)
                        }
                    }
                    sqldriver.stmt_close(stmt)
                }
            }
            when sqldriver.conn_begin(conn) is {
                Result.error(problem: e) => { testing.fail(e.message) }
                Result.ok(value: tx) => {
                    let mutable exec_args: [SqlValue] = []
                    let inserted = sql.tx_exec(tx.tx, "INSERT INTO items (id, name) VALUES (?, ?)", args)
                    when inserted is {
                        Result.ok(value: r) => { }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    when sqldriver.tx_rollback(tx) is {
                        Result.ok(value: u) => { }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
            }
            when sqldriver.connector_connect(DriverConnector(driver: driver, dsn: "x")) is {
                Result.ok(value: conn2) => {
                    testing.is_true(sqldriver.conn_is_valid(conn2), "conn valid")
                    sqldriver.conn_close(conn2)
                    testing.is_false(sqldriver.conn_is_valid(conn2), "closed conn invalid")
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            sqldriver.conn_close(conn)
            when sqldriver.conn_ping(conn) is {
                Result.ok(value: u) => { testing.fail("closed conn ping succeeded") }
                Result.error(problem: e) => { testing.equal(e.message, "driver: bad connection", "bad conn error") }
            }
        }
    }
    let bool_conv = sqldriver.bool_converter()
    when sqldriver.convert_value(bool_conv, SqlValue.integer_value(value: 1)) is {
        Result.ok(value: v) => {
            when v is {
                SqlValue.boolean_value(value: b) => { testing.is_true(b, "bool convert") }
                SqlValue.integer_value(value: n) => { testing.fail("expected bool") }
                SqlValue.float_value(value: f) => { testing.fail("expected bool") }
                SqlValue.text_value(value: s) => { testing.fail("expected bool") }
                SqlValue.bytes_value(value: b) => { testing.fail("expected bool") }
                SqlValue.null_value => { testing.fail("expected bool") }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when sqldriver.convert_value(sqldriver.int32_converter(), SqlValue.integer_value(value: 2147483648)) is {
        Result.ok(value: v) => { testing.fail("int32 overflow accepted") }
        Result.error(problem: e) => { }
    }
    let null_conv = DriverNull(converter: sqldriver.string_converter())
    when sqldriver.null_convert_value(null_conv, SqlValue.null_value) is {
        Result.ok(value: v) => {
            when v is {
                SqlValue.null_value => { }
                SqlValue.integer_value(value: n) => { testing.fail("expected null") }
                SqlValue.float_value(value: f) => { testing.fail("expected null") }
                SqlValue.text_value(value: s) => { testing.fail("expected null") }
                SqlValue.bytes_value(value: b) => { testing.fail("expected null") }
                SqlValue.boolean_value(value: b) => { testing.fail("expected null") }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let not_null = DriverNotNull(converter: sqldriver.string_converter())
    when sqldriver.not_null_convert_value(not_null, SqlValue.null_value) is {
        Result.ok(value: v) => { testing.fail("not-null accepted nil") }
        Result.error(problem: e) => { testing.equal(e.message, "nil value not allowed", "not null error") }
    }
    when sqldriver.not_null_convert_value(not_null, SqlValue.integer_value(value: 5)) is {
        Result.ok(value: v) => {
            when v is {
                SqlValue.text_value(value: s) => { testing.equal(s, "5", "not null string convert") }
                SqlValue.integer_value(value: n) => { testing.fail("expected text") }
                SqlValue.float_value(value: f) => { testing.fail("expected text") }
                SqlValue.bytes_value(value: b) => { testing.fail("expected text") }
                SqlValue.boolean_value(value: b) => { testing.fail("expected text") }
                SqlValue.null_value => { testing.fail("expected text") }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(sqldriver.err_skip().message, "driver: skip fast-path; continue as if unimplemented", "err skip")
    testing.equal(sqldriver.err_bad_conn().message, "driver: bad connection", "err bad conn")
    testing.equal(sqldriver.err_remove_argument().message, "driver: remove argument from query", "err remove argument")
    let no_rows = sqldriver.result_no_rows()
    when sqldriver.no_rows_rows_affected(no_rows) is {
        Result.ok(value: n) => { testing.fail("no rows affected succeeded") }
        Result.error(problem: e) => { }
    }
    print("sqldriver ok")
}
