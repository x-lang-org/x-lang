import sql
import testing

function main() {
    let opener = function(dsn: string) -> Result<SqlDB, Error> {
        let mutable tables: [SqlTable] = []
        return Result.ok(value: SqlDB(tables: tables, closed: false, last_insert_id: 0, max_open_conns: 1, max_idle_conns: 1, driver_name: "custom", conn_max_lifetime_ns: 0, conn_max_idle_time_ns: 0, opened_at_ns: 0, last_used_at_ns: 0))
    }
    when sql.register_driver("custom-test-driver", opener) is {
        Result.error(problem: e) => { testing.fail("register: " + e.message) }
        Result.ok(value: _) => { }
    }
    let dup = sql.register_driver("custom-test-driver", opener)
    let mutable dup_error = false
    when dup is {
        Result.error(problem: _) => { dup_error = true }
        Result.ok(value: _) => { }
    }
    testing.is_true(dup_error, "duplicate driver registration rejected")
    let empty = sql.register_driver("", opener)
    let mutable empty_error = false
    when empty is {
        Result.error(problem: _) => { empty_error = true }
        Result.ok(value: _) => { }
    }
    testing.is_true(empty_error, "empty driver name rejected")
    when sql.open("custom-test-driver", "dsn") is {
        Result.error(problem: e) => { testing.fail("open custom: " + e.message) }
        Result.ok(value: db) => {
            let drv = sql.db_driver(db)
            testing.equal(drv.name, "custom", "DB.Driver driver name")
        }
    }
    when sql.open("mem", "") is {
        Result.error(problem: e) => { testing.fail("open mem: " + e.message) }
        Result.ok(value: db) => {
            let drv = sql.db_driver(db)
            testing.equal(drv.name, "mem", "builtin driver name")
        }
    }
    let names = sql.drivers()
    let mutable found_custom = false
    let mutable i = 0
    while i < names.length() {
        if names[i] == "custom-test-driver" then { found_custom = true }
        i += 1
    }
    testing.is_true(found_custom, "registered driver listed")

    let mutable target = SqlScannerTarget(kind: "int64", text: "", integer_value: 0, float_value: 0.0, boolean_value: false, valid: false)
    when sql.scanner_scan(target, SqlValue.text_value(value: "42")) is {
        Result.error(problem: e) => { testing.fail("scan int: " + e.message) }
        Result.ok(value: _) => {
            testing.equal(target.integer_value, 42, "scan text to int64")
            testing.is_true(target.valid, "scan int valid")
        }
    }
    when sql.scanner_scan(target, SqlValue.null_value) is {
        Result.ok(value: _) => { testing.is_true(not target.valid, "scan null clears valid") }
        Result.error(problem: e) => { testing.fail("scan null: " + e.message) }
    }
    let mutable string_target = SqlScannerTarget(kind: "string", text: "", integer_value: 0, float_value: 0.0, boolean_value: false, valid: false)
    when sql.scanner_scan(string_target, SqlValue.integer_value(value: 7)) is {
        Result.ok(value: _) => { testing.equal(string_target.text, "7", "scan int to string") }
        Result.error(problem: e) => { testing.fail("scan string: " + e.message) }
    }
    let mutable float_target = SqlScannerTarget(kind: "float64", text: "", integer_value: 0, float_value: 0.0, boolean_value: false, valid: false)
    when sql.scanner_scan(float_target, SqlValue.text_value(value: "3.5")) is {
        Result.ok(value: _) => { testing.equal(float_target.float_value, 3.5, "scan text to float64") }
        Result.error(problem: e) => { testing.fail("scan float: " + e.message) }
    }
    let mutable bool_target = SqlScannerTarget(kind: "bool", text: "", integer_value: 0, float_value: 0.0, boolean_value: false, valid: false)
    when sql.scanner_scan(bool_target, SqlValue.text_value(value: "true")) is {
        Result.ok(value: _) => { testing.equal(bool_target.boolean_value, true, "scan text to bool") }
        Result.error(problem: e) => { testing.fail("scan bool: " + e.message) }
    }
    let bad = sql.scanner_scan(bool_target, SqlValue.text_value(value: "maybe"))
    let mutable bad_error = false
    when bad is {
        Result.error(problem: _) => { bad_error = true }
        Result.ok(value: _) => { }
    }
    testing.is_true(bad_error, "scan rejects invalid bool")
    print("sql extra ok")
}
