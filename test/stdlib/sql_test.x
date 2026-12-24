import bytes
import sql
import testing

function sql_test_string(value: SqlValue) -> string {
    when value is {
        SqlValue.text_value(value: s) => { return s }
        SqlValue.integer_value(value: n) => { return string(n) }
        SqlValue.boolean_value(value: b) => {
            if b then { return "true" }
            return "false"
        }
        SqlValue.null_value => { return "<null>" }
    }
    return "<other>"
}

function sql_test_integer(value: SqlValue) -> integer {
    when value is {
        SqlValue.integer_value(value: n) => { return n }
    }
    return -999999
}

function main() {
    when sql.open("unknown", "") is {
        Result.ok(value: db) => { testing.fail("unknown driver accepted") }
        Result.error(problem: e) => { }
    }
    let open_result = sql.open("mem", "")
    let mutable db = SqlDB(tables: [], closed: false, last_insert_id: 0, max_open_conns: 1, max_idle_conns: 1, driver_name: "mem", conn_max_lifetime_ns: 0, conn_max_idle_time_ns: 0, opened_at_ns: 0, last_used_at_ns: 0)
    when open_result is {
        Result.error(problem: e) => { testing.fail(e.message) }
        Result.ok(value: opened) => { db = opened }
    }
    when sql.db_ping(db) is {
        Result.ok(value: u) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let no_args: [SqlValue] = []
    when sql.db_exec(db, "CREATE TABLE users (id INTEGER, name TEXT, active BOOLEAN)", no_args) is {
        Result.ok(value: r) => { testing.equal(r.rows_affected, 0, "create rows affected") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mutable mut_args: [SqlValue] = []
    mut_args.push(SqlValue.integer_value(value: 1))
    mut_args.push(SqlValue.text_value(value: "Alice"))
    mut_args.push(SqlValue.boolean_value(value: true))
    when sql.db_exec(db, "INSERT INTO users (id, name, active) VALUES (?, ?, ?)", mut_args) is {
        Result.ok(value: r) => {
            testing.equal(r.rows_affected, 1, "insert rows affected")
            when sql.result_last_insert_id(r) is {
                Result.ok(value: id) => { testing.equal(id, 1, "last insert id") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mutable mut_args2: [SqlValue] = []
    mut_args2.push(SqlValue.integer_value(value: 2))
    when sql.db_exec(db, "INSERT INTO users VALUES (?, 'Bob', false)", mut_args2) is {
        Result.ok(value: r) => { testing.equal(r.rows_affected, 1, "insert literal values") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mutable mut_args_short: [SqlValue] = []
    mut_args_short.push(SqlValue.integer_value(value: 6))
    mut_args_short.push(SqlValue.text_value(value: "Short"))
    when sql.db_exec(db, "INSERT INTO users (id, name, active) VALUES (?, ?, ?)", mut_args_short) is {
        Result.error(problem: e) => { testing.equal(e.message, "sql: not enough arguments", "missing args error") }
        Result.ok(value: r) => { testing.fail("missing arguments accepted") }
    }
    let mutable mut_args3: [SqlValue] = []
    mut_args3.push(SqlValue.integer_value(value: 3))
    mut_args3.push(SqlValue.null_value)
    mut_args3.push(SqlValue.boolean_value(value: false))
    when sql.db_exec(db, "INSERT INTO users (id, name, active) VALUES (?, ?, ?)", mut_args3) is {
        Result.error(problem: e) => { testing.fail(e.message) }
        Result.ok(value: r) => { }
    }
    let mutable mut_query_args: [SqlValue] = []
    mut_query_args.push(SqlValue.boolean_value(value: true))
    when sql.db_query(db, "SELECT id, name FROM users WHERE active = ?", mut_query_args) is {
        Result.error(problem: e) => { testing.fail(e.message) }
        Result.ok(value: rows_value) => {
            let mutable rows = rows_value
            when sql.rows_columns(rows) is {
                Result.ok(value: cols) => {
                    testing.equal(cols.length(), 2, "select columns count")
                    testing.equal(cols[0], "id", "select col id")
                    testing.equal(cols[1], "name", "select col name")
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            testing.is_true(sql.rows_next(rows), "select row 1 exists")
            when sql.rows_scan(rows) is {
                Result.ok(value: row) => {
                    testing.equal(sql_test_integer(row[0]), 1, "select row id")
                    testing.equal(sql_test_string(row[1]), "Alice", "select row name")
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            testing.is_false(sql.rows_next(rows), "select only one active row")
            let closed = sql.rows_close(rows)
        }
    }
    when sql.db_query(db, "SELECT * FROM users WHERE id = 3", no_args) is {
        Result.error(problem: e) => { testing.fail(e.message) }
        Result.ok(value: rows_value) => {
            let mutable rows = rows_value
            testing.is_true(sql.rows_next(rows), "select row 3 exists")
            when sql.rows_scan(rows) is {
                Result.ok(value: row) => {
                    let mutable null_string = SqlNullString(string_value: "x", valid: true)
                    when sql.null_string_scan(row[1]) is {
                        Result.ok(value: ns) => { null_string = ns }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    testing.is_false(null_string.valid, "null string invalid")
                    when sql.null_string_value(null_string) is {
                        SqlValue.null_value => { }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
    }
    // Prepared statements.
    when sql.db_prepare(db, "INSERT INTO users (id, name, active) VALUES (?, ?, true)") is {
        Result.error(problem: e) => { testing.fail(e.message) }
        Result.ok(value: stmt_value) => {
            let mutable stmt = stmt_value
            let mutable mut_prep_args: [SqlValue] = []
            mut_prep_args.push(SqlValue.integer_value(value: 4))
            mut_prep_args.push(SqlValue.text_value(value: "Carol"))
            when sql.stmt_exec(stmt, mut_prep_args) is {
                Result.error(problem: e) => { testing.fail(e.message) }
                Result.ok(value: r) => { testing.equal(r.rows_affected, 1, "stmt insert") }
            }
            let closed_stmt = sql.stmt_close(stmt)
            when sql.stmt_exec(stmt, mut_prep_args) is {
                Result.error(problem: e) => { }
                Result.ok(value: r) => { testing.fail("closed stmt accepted") }
            }
        }
    }
    when sql.db_prepare(db, "SELECT name FROM users WHERE id = 4") is {
        Result.error(problem: e) => { testing.fail(e.message) }
        Result.ok(value: stmt_value) => {
            let mutable stmt = stmt_value
            let empty_args: [SqlValue] = []
            let qr_value = sql.stmt_query_row(stmt, empty_args)
            let mutable row = qr_value
            when sql.row_scan(row) is {
                Result.ok(value: vals) => {
                    testing.equal(sql_test_string(vals[0]), "Carol", "stmt query row")
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
    }
    // QueryRow and ErrNoRows.
    let missing_row = sql.db_query_row(db, "SELECT name FROM users WHERE id = 99", no_args)
    let mutable missing = missing_row
    when sql.row_scan(missing) is {
        Result.ok(value: vals) => { testing.fail("missing row scanned") }
        Result.error(problem: e) => { testing.equal(e.message, sql.ERR_NO_ROWS, "no rows error") }
    }
    // Update and delete.
    when sql.db_exec(db, "UPDATE users SET name = 'Bobby' WHERE id = 2", no_args) is {
        Result.error(problem: e) => { testing.fail(e.message) }
        Result.ok(value: r) => { testing.equal(r.rows_affected, 1, "update rows affected") }
    }
    when sql.db_exec(db, "DELETE FROM users WHERE id = 4", no_args) is {
        Result.error(problem: e) => { testing.fail(e.message) }
        Result.ok(value: r) => { testing.equal(r.rows_affected, 1, "delete rows affected") }
    }
    // Transactions: rollback discards, commit persists, read-only rejects writes.
    when sql.db_begin(db) is {
        Result.error(problem: e) => { testing.fail(e.message) }
        Result.ok(value: tx_value) => {
            let mutable tx = tx_value
            when sql.tx_exec(tx, "INSERT INTO users (id, name, active) VALUES (5, 'Dave', true)", no_args) is {
                Result.error(problem: e) => { testing.fail(e.message) }
                Result.ok(value: r) => { testing.equal(r.rows_affected, 1, "tx insert") }
            }
            when sql.tx_query(tx, "SELECT id FROM users WHERE id = 5", no_args) is {
                Result.error(problem: e) => { testing.fail(e.message) }
                Result.ok(value: rows_value) => {
                    let mutable rows = rows_value
                    testing.is_true(sql.rows_next(rows), "tx sees own insert")
                }
            }
            when sql.tx_rollback(tx) is {
                Result.error(problem: e) => { testing.fail(e.message) }
                Result.ok(value: u) => { }
            }
        }
    }
    when sql.db_query(db, "SELECT id FROM users WHERE id = 5", no_args) is {
        Result.error(problem: e) => { testing.fail(e.message) }
        Result.ok(value: rows_value) => {
            let mutable rows = rows_value
            testing.is_false(sql.rows_next(rows), "rollback discarded row")
        }
    }
    when sql.db_begin(db) is {
        Result.error(problem: e) => { testing.fail(e.message) }
        Result.ok(value: tx_value) => {
            let mutable tx = tx_value
            when sql.tx_exec(tx, "INSERT INTO users (id, name, active) VALUES (5, 'Dave', true)", no_args) is {
                Result.error(problem: e) => { testing.fail(e.message) }
                Result.ok(value: r) => { }
            }
            when sql.tx_commit(tx) is {
                Result.error(problem: e) => { testing.fail(e.message) }
                Result.ok(value: u) => { }
            }
            when sql.tx_commit(tx) is {
                Result.error(problem: e) => { testing.equal(e.message, sql.ERR_TX_DONE, "tx done error") }
                Result.ok(value: u) => { testing.fail("double commit accepted") }
            }
        }
    }
    when sql.db_query(db, "SELECT id FROM users WHERE id = 5", no_args) is {
        Result.error(problem: e) => { testing.fail(e.message) }
        Result.ok(value: rows_value) => {
            let mutable rows = rows_value
            testing.is_true(sql.rows_next(rows), "commit persisted row")
        }
    }
    when sql.db_begin_tx(db, true) is {
        Result.error(problem: e) => { testing.fail(e.message) }
        Result.ok(value: tx_value) => {
            let mutable tx = tx_value
            when sql.tx_exec(tx, "DELETE FROM users", no_args) is {
                Result.error(problem: e) => { testing.is_true(e.message == "sql: transaction is read-only", "read-only tx rejects writes") }
                Result.ok(value: r) => { testing.fail("read-only tx allowed write") }
            }
            let rb = sql.tx_rollback(tx)
        }
    }
    // Stats and Close.
    sql.db_set_max_open_conns(db, 8)
    sql.db_set_max_idle_conns(db, 4)
    let stats = sql.db_stats(db)
    testing.equal(stats.max_open_connections, 8, "stats max open")
    testing.equal(stats.open_connections, 1, "stats open")
    let close_result = sql.db_close(db)
    when sql.db_ping(db) is {
        Result.ok(value: u) => { testing.fail("ping closed accepted") }
        Result.error(problem: e) => { testing.equal(e.message, sql.ERR_CONN_DONE, "ping closed fails") }
    }
    when sql.db_exec(db, "CREATE TABLE t (x INT)", no_args) is {
        Result.error(problem: e) => { testing.equal(e.message, sql.ERR_CONN_DONE, "closed db exec fails") }
        Result.ok(value: r) => { testing.fail("closed db accepted exec") }
    }
    print("sql ok")
}
