// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/database/sql/sql_test.go
module sql

import bytes
import context
import database.sql.driver
import errors
import fmt
import internal.race
import internal.testenv
import math.rand
import reflect
import runtime
import slices
import strings
import sync
import sync.atomic
import testing
import testing.synctest
import time
import uuid

type RequireFeature = string

// test_database executes f in a synctest bubble.
// It executes several subtests, each with a database driver supporting
// a different set of optional interfaces (QueryerContext, etc.).
// Limit a test to drivers implementing a certain feature by passing
// a requireFeature option. For example:
// // testFunc only executes with drivers which implement Validator.
// testDatabase(t, testFunc, requireFeature("Validator"))
function test_database(mutable t: &testing::T, f: (&testing::T, &DB) -> unit, opts: [any]...) {
    let mutable require: [string] = nil
    for o in opts {
        when o is {
            RequireFeature as o => {
                require = require.appending(o as string)
            }
            _ => {
                t.common.fatalf("unrecognized option %T", o)
            }
        }
    }
    label 'test:
    for test in [struct { name: string, connector: driver::Connector, features: [string] } { name: "basic", connector: &BasicConnector { name: FAKE_DB_NAME } }, struct { name: string, connector: driver::Connector, features: [string] } { name: "default", connector: &FakeConnector { name: FAKE_DB_NAME }, features: ["ConnBeginTx", "NamedValue", "Validator"] }, struct { name: string, connector: driver::Connector, features: [string] } { name: "scancols", connector: &RowsColumnScannerConnector { name: FAKE_DB_NAME }, features: ["ConnBeginTx", "NamedValue", "Validator", "ScanColumn"] }] {
        for req in require {
            if not slices::contains(test.features, req) {
                continue 'test
            }
        }
        t.run(test.name, function(t: &testing::T) {
            synctest::test(t, function(mutable t: &testing::T) {
                let mutable db = open_db(test.connector)
                {
                    let (_, err) = db.exec("WIPE")
                    if err != nil {
                        t.common.fatalf("exec wipe: %v", err)
                    }
                }
                t.common.cleanup(function() {
                    close_db(t, db)
                })
                f(t, db)
            })
        })
    }
}

function init() {
    struct DbConn {
        db: &DB,
        c: &DriverConn,
    }
    let mutable freed_from = ({DbConn: string})::new()
    let mutable mu = sync::Mutex {}
    let get_freed_from = function(c: DbConn) -> string {
        mu.lock()
        defer mu.unlock()
        return freed_from[c]
    }
    let set_freed_from = function(c: DbConn, s: string) {
        mu.lock()
        defer mu.unlock()
        freed_from[c] = s
    }
    put_conn_hook = function(db: &DB, c: &DriverConn) {
        if slices::contains(db.free_conn, c) {
            println("double free of conn. conflicts are:\nA) " + get_freed_from(DbConn { db: db, c: c }) + "\n\nand\nB) " + stack())
            panic("double free of conn.")
        }
        set_freed_from(DbConn { db: db, c: c }, stack())
    }
}

const FAKE_DB_NAME = "foo"

let chris_birthday = time::unix(123456789, 0)

function new_test_db(t: testing::TB, name: string) -> &DB {
    return new_test_db_connector(t, &FakeConnector { name: FAKE_DB_NAME }, name)
}

function new_test_db_connector(t: testing::TB, mutable fc: &FakeConnector, name: string) -> &DB {
    fc.name = FAKE_DB_NAME
    let mutable db = open_db(fc)
    {
        let (_, err) = db.exec("WIPE")
        if err != nil {
            t.fatalf("exec wipe: %v", err)
        }
    }
    t.cleanup(function() {
        close_db(t, db)
    })
    if name != "" {
        populate(t, db, name)
    }
    return db
}

function populate(t: testing::TB, db: &DB, name: string) {
    t.helper()
    when name is {
        "people" => {
            exec(t, db, "CREATE|people|name=string,age=int32,photo=blob,dead=bool,bdate=datetime")
            exec(t, db, "INSERT|people|name=Alice,age=?,photo=APHOTO", 1)
            exec(t, db, "INSERT|people|name=Bob,age=?,photo=BPHOTO", 2)
            exec(t, db, "INSERT|people|name=Chris,age=?,photo=CPHOTO,bdate=?", 3, chris_birthday)
        }
        "magicquery" => {
            exec(t, db, "CREATE|magicquery|op=string,millis=int32")
            exec(t, db, "INSERT|magicquery|op=sleep,millis=10")
        }
        "tx_status" => {
            exec(t, db, "CREATE|tx_status|tx_status=string")
            exec(t, db, "INSERT|tx_status|tx_status=invalid")
        }
        _ => {
            t.fatalf("unknown database name %q", name)
        }
    }
}

// BasicConn implements only the bare minimum of the driver.Conn interface.
struct BasicConn {
    export conn: driver::Conn,
}

function (c: &BasicConn).get_fake_conn() -> &FakeConn {
    return assert_as<&FakeConn>(c.conn)
}

export function (c: &BasicConn).prepare(query: string) -> (driver::Stmt, Error) {
    let (stmt, err) = (assert_as<&FakeConn>(c.conn)).prepare_context(context::background(), query)
    if err != nil {
        return (nil, err)
    }
    return (&BasicStmt { fc: assert_as<&FakeConn>(c.conn), stmt: stmt }, nil)
}

export function (c: &BasicConn).begin() -> (driver::Tx, Error) {
    return (assert_as<&FakeConn>(c.conn)).begin()
}

export function (c: &BasicConn).close() -> Error {
    return (assert_as<&FakeConn>(c.conn)).close()
}

struct BasicStmt {
    fc: &FakeConn,
    export stmt: driver::Stmt,
}

export function (self_recv: BasicStmt).close() -> Error {
    return self_recv.stmt.close()
}

export function (self_recv: BasicStmt).num_input() -> integer {
    return self_recv.stmt.num_input()
}

function (s: &BasicStmt).values_to_named_values(args: [driver::Value]) -> ([driver::NamedValue], Error) {
    let mutable nv = ([driver::NamedValue])::with_length(args.length())
    for (i, arg) in args {
        let (val, err) = (assert_as<&FakeStmt>(s.stmt)).column_converter(i).convert_value(arg)
        if err != nil {
            return (nil, fmt::errorf("sql: converting argument $%v type: %w", i + 1, err))
        }
        nv[i] = driver::NamedValue { ordinal: i + 1, value: val }
    }
    return (nv, nil)
}

export function (mutable s: &BasicStmt).exec(args: [driver::Value]) -> (driver::Result, Error) {
    let (nvs, err) = s.values_to_named_values(args)
    if err != nil {
        return (nil, err)
    }
    return (assert_as<&FakeStmt>(s.stmt)).exec_context(context::background(), nvs)
}

export function (mutable s: &BasicStmt).query(args: [driver::Value]) -> (driver::Rows, Error) {
    let (nvs, err) = s.values_to_named_values(args)
    if err != nil {
        return (nil, err)
    }
    return (assert_as<&FakeStmt>(s.stmt)).query_context(context::background(), nvs)
}

struct BasicConnector {
    fake_connector: FakeConnector,
}

export function (self_recv: &BasicConnector).close() -> Error {
    return self_recv.fake_connector.close()
}

export function (self_recv: &BasicConnector).driver() -> driver::Driver {
    return self_recv.fake_connector.driver()
}

export function (mutable c: &BasicConnector).connect(ctx: context::Context) -> (driver::Conn, Error) {
    let (conn, err) = c.fake_connector.connect(ctx)
    if err != nil {
        return (nil, err)
    }
    let mutable fc = get_fake_conn(conn)
    fc.skip_dirty_session = true
    return (&BasicConn { conn: fc }, nil)
}

export function test_open_db(t: &testing::T) {
    synctest::test(t, test_open_db_inner)
}

function test_open_db_inner(mutable t: &testing::T) {
    let mutable db = open_db(DsnConnector { dsn: FAKE_DB_NAME, driver_field: fdriver })
    defer db.close()
    if db.driver() != fdriver {
        t.common.fatalf("OpenDB should return the driver of the Connector")
    }
}

export function test_driver_panic(t: &testing::T) {
    synctest::test(t, test_driver_panic_inner)
}

function test_driver_panic_inner(mutable t: &testing::T) {
    let (mutable db, err) = open("test", FAKE_DB_NAME)
    if err != nil {
        t.common.fatalf("Open: %v", err)
    }
    defer db.close()
    let expect_panic = function(name: string, f: () -> unit) {
        defer function() {
            let err = recover()
            if err == nil {
                t.common.fatalf("%s did not panic", name)
            }
        }()
        f()
    }
    expect_panic("Exec Exec", function() {
        db.exec("PANIC|Exec|WIPE")
    })
    exec(t, db, "WIPE")
    expect_panic("Exec NumInput", function() {
        db.exec("PANIC|NumInput|WIPE")
    })
    exec(t, db, "WIPE")
    expect_panic("Exec Close", function() {
        db.exec("PANIC|Close|WIPE")
    })
    exec(t, db, "WIPE")
    exec(t, db, "PANIC|Query|WIPE")
    exec(t, db, "WIPE")
    exec(t, db, "CREATE|people|name=string,age=int32,photo=blob,dead=bool,bdate=datetime")
    expect_panic("Query Query", function() {
        db.query("PANIC|Query|SELECT|people|age,name|")
    })
    expect_panic("Query NumInput", function() {
        db.query("PANIC|NumInput|SELECT|people|age,name|")
    })
    expect_panic("Query Close", function() {
        let (mutable rows, err) = db.query("PANIC|Close|SELECT|people|age,name|")
        if err != nil {
            t.common.fatal(err)
        }
        rows.close()
    })
    db.query("PANIC|Exec|SELECT|people|age,name|")
    exec(t, db, "WIPE")
}

function exec(t: testing::TB, mutable db: &DB, query: string, args: [any]...) {
    t.helper()
    let (_, err) = db.exec(query, args...)
    if err != nil {
        t.fatalf("Exec of %q: %v", query, err)
    }
}

function close_db(t: testing::TB, mutable db: &DB) {
    t.helper()
    {
        let e = recover()
        if e != nil {
            fmt::printf("Panic: %v\n", e)
            panic(e)
        }
    }
    defer set_hookpost_close_conn(nil)
    set_hookpost_close_conn(function(_: &FakeConn, err: Error) {
        if err != nil {
            t.errorf("Error closing fakeConn: %v", err)
        }
    })
    db.mu.lock()
    for (i, dc) in db.free_conn {
        {
            let n = dc.open_stmt.length()
            if n > 0 {
                t.errorf("while closing db, freeConn %d/%d had %d open stmts; want 0", i, db.free_conn.length(), n)
            }
        }
    }
    db.mu.unlock()
    let err = db.close()
    if err != nil {
        t.fatalf("error closing DB: %v", err)
    }
    let num_open_conns = function() -> integer {
        db.mu.lock()
        defer db.mu.unlock()
        return db.num_open
    }
    {
        let (_, ok) = try_as<&testing::B>(t)
        if ok {
            let deadline = time::now().add(5 * time::SECOND)
            while num_open_conns() > 0 and time::now().before(deadline) {
                time::sleep(1 * time::MILLISECOND)
            }
        } else {
            synctest::wait()
        }
    }
    {
        let num_open = num_open_conns()
        if num_open != 0 {
            t.fatalf("%d connections still open after closing DB", num_open)
        }
    }
}

// num_prepares assumes that db has exactly 1 idle conn and returns
// its count of calls to Prepare
function num_prepares(mutable t: &testing::T, db: &DB) -> integer {
    {
        let n = db.free_conn.length()
        if n != 1 {
            t.common.fatalf("free conns = %d; want 1", n)
        }
    }
    return get_fake_conn(db.free_conn[0].ci).num_prepare
}

function (mutable db: &DB).num_deps() -> integer {
    synctest::wait()
    db.mu.lock()
    defer db.mu.unlock()
    return db.dep.length()
}

function (mutable db: &DB).num_free_conns() -> integer {
    synctest::wait()
    db.mu.lock()
    defer db.mu.unlock()
    return db.free_conn.length()
}

// DB.clear_all_conns closes all connections in db.
function (mutable db: &DB).clear_all_conns(mutable t: &testing::T) {
    db.set_max_idle_conns(0)
    {
        let g = db.num_free_conns()
        let w = 0
        if g != w {
            t.common.errorf("free conns = %d; want %d", g, w)
        }
    }
    {
        let n = db.num_deps()
        if n > 0 {
            t.common.errorf("number of dependencies = %d; expected 0", n)
            db.dump_deps(t)
        }
    }
}

function (mutable db: &DB).dump_deps(t: &testing::T) {
    for fc in db.dep.keys() {
        db.dump_dep(t, 0, fc, ({FinalCloser: boolean})::new())
    }
}

function (mutable db: &DB).dump_dep(mutable t: &testing::T, depth: integer, dep: FinalCloser, mutable seen: {FinalCloser: boolean}) {
    seen[dep] = true
    let indent = strings::repeat("  ", depth)
    let ds = db.dep[dep]
    for k in ds.keys() {
        t.common.logf("%s%T (%p) waiting for -> %T (%p)", indent, dep, dep, k, k)
        {
            let (fc, ok) = try_as<FinalCloser>(k)
            if ok {
                if not seen[fc] {
                    db.dump_dep(t, depth + 1, fc, seen)
                }
            }
        }
    }
}

export function test_query(t: &testing::T) {
    test_database(t, test_query_inner)
}

function test_query_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let prepares0 = num_prepares(t, db)
    let (mutable rows, mutable err) = db.query("SELECT|people|age,name|")
    if err != nil {
        t.common.fatalf("Query: %v", err)
    }
    defer rows.close()
    struct Row {
        age: integer,
        name: string,
    }
    let mutable got = []
    while rows.next() {
        let mutable r = Row {}
        err = rows.scan(&r.age, &r.name)
        if err != nil {
            t.common.fatalf("Scan: %v", err)
        }
        got = got.appending(r)
    }
    err = rows.err()
    if err != nil {
        t.common.fatalf("Err: %v", err)
    }
    let want: [Row] = [Row { age: 1, name: "Alice" }, Row { age: 2, name: "Bob" }, Row { age: 3, name: "Chris" }]
    if not slices::equal(got, want) {
        t.common.errorf("mismatch.\n got: %#v\nwant: %#v", got, want)
    }
    {
        let n = db.num_free_conns()
        if n != 1 {
            t.common.fatalf("free conns after query hitting EOF = %d; want 1", n)
        }
    }
    {
        let prepares = num_prepares(t, db) - prepares0
        if prepares != 1 {
            t.common.errorf("executed %d Prepare statements; want 1", prepares)
        }
    }
}

// test_query_context tests canceling the context while scanning the rows.
export function test_query_context(t: &testing::T) {
    test_database(t, test_query_context_inner)
}

function test_query_context_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let prepares0 = num_prepares(t, db)
    let (ctx, cancel) = context::with_cancel(context::background())
    defer cancel()
    let (mutable rows, mutable err) = db.query_context(ctx, "SELECT|people|age,name|")
    if err != nil {
        t.common.fatalf("Query: %v", err)
    }
    struct Row {
        age: integer,
        name: string,
    }
    let mutable got = []
    let mutable index = 0
    while rows.next() {
        if index == 2 {
            cancel()
            wait_for_rows_close(t, rows)
        }
        let mutable r = Row {}
        err = rows.scan(&r.age, &r.name)
        if err != nil {
            if index == 2 {
                break
            }
            t.common.fatalf("Scan: %v", err)
        }
        if index == 2 and err != context::canceled {
            t.common.fatalf("Scan: %v; want context.Canceled", err)
        }
        got = got.appending(r)
        index += 1
    }
    wait race {
        ctx.done().receive() => {
            {
                let err = ctx.err()
                if err != context::canceled {
                    t.common.fatalf("context err = %v; want context.Canceled", err)
                }
            }
        }
        _ => {
            t.common.fatalf("context err = nil; want context.Canceled")
        }
    }
    let want: [Row] = [Row { age: 1, name: "Alice" }, Row { age: 2, name: "Bob" }]
    if not slices::equal(got, want) {
        t.common.errorf("mismatch.\n got: %#v\nwant: %#v", got, want)
    }
    wait_for_rows_close(t, rows)
    wait_for_free(t, db, 1)
    {
        let prepares = num_prepares(t, db) - prepares0
        if prepares != 1 {
            t.common.errorf("executed %d Prepare statements; want 1", prepares)
        }
    }
}

// wait_for_free checks db.numFreeConns until either it equals want or
// the maxWait time elapses.
function wait_for_free(mutable t: &testing::T, mutable db: &DB, want: integer) {
    synctest::wait()
    let num_free = db.num_free_conns()
    if num_free != want {
        t.common.fatalf("free conns after hitting EOF = %d; want %d", num_free, want)
    }
}

function wait_for_rows_close(mutable t: &testing::T, mutable rows: &Rows) {
    synctest::wait()
    rows.closemu.r_lock()
    defer rows.closemu.r_unlock()
    if not rows.closed {
        t.common.fatal("failed to close rows")
    }
}

// test_query_context_wait ensures that rows and all internal statements are closed when
// a query context is closed during execution.
export function test_query_context_wait(t: &testing::T) {
    test_database(t, test_query_context_wait_inner)
}

function test_query_context_wait_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let prepares0 = num_prepares(t, db)
    let (ctx, cancel) = context::with_cancel(context::background())
    defer cancel()
    let (mutable c, mutable err) = db.conn(ctx)
    if err != nil {
        t.common.fatal(err)
    }
    get_fake_conn(c.dc.ci).waiter = function(c: context::Context) {
        cancel()
        ctx.done().receive()
    }
    (_, err) = c.query_context(ctx, "SELECT|people|age,name|")
    c.close()
    if err != context::canceled {
        t.common.fatalf("expected QueryContext to error with context deadline exceeded but returned %v", err)
    }
    wait_for_free(t, db, 1)
    {
        let prepares = num_prepares(t, db) - prepares0
        if prepares != 1 {
            t.common.fatalf("executed %d Prepare statements; want 1", prepares)
        }
    }
}

// test_tx_context_wait tests the transaction behavior when the tx context is canceled
// during execution of the query.
export function test_tx_context_wait(t: &testing::T) {
    test_database(t, function(t: &testing::T, db: &DB) {
        test_context_wait(t, false, db)
    })
}

// test_tx_context_wait_no_discard is the same as TestTxContextWait, but should not discard
// the final connection.
export function test_tx_context_wait_no_discard(t: &testing::T) {
    test_database(t, function(t: &testing::T, db: &DB) {
        test_context_wait(t, true, db)
    })
}

function test_context_wait(mutable t: &testing::T, keep_conn_on_rollback: boolean, mutable db: &DB) {
    populate(t, db, "people")
    let (ctx, cancel) = context::with_cancel(context::background())
    let (mutable tx, mutable err) = db.begin_tx(ctx, nil)
    if err != nil {
        t.common.fatal(err)
    }
    tx.keep_conn_on_rollback = keep_conn_on_rollback
    get_fake_conn(tx.dc.ci).waiter = function(c: context::Context) {
        cancel()
        ctx.done().receive()
    }
    (_, err) = tx.query_context(ctx, "SELECT|people|age,name|")
    if err != context::canceled {
        t.common.fatalf("expected QueryContext to error with context canceled but returned %v", err)
    }
    if keep_conn_on_rollback {
        wait_for_free(t, db, 1)
    } else {
        wait_for_free(t, db, 0)
    }
}

// test_unsupported_options checks that the database fails when a driver that
// doesn't implement ConnBeginTx is used with non-default options and an
// un-cancellable context.
export function test_unsupported_options(t: &testing::T) {
    test_database(t, test_unsupported_options_inner)
}

function test_unsupported_options_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let (_, err) = db.begin_tx(context::background(), &TxOptions { isolation: LEVEL_SERIALIZABLE, read_only: true })
    if err == nil {
        t.common.fatal("expected error when using unsupported options, got nil")
    }
}

export function test_multi_result_set_query(t: &testing::T) {
    test_database(t, test_multi_result_set_query_inner)
}

function test_multi_result_set_query_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let prepares0 = num_prepares(t, db)
    let (mutable rows, mutable err) = db.query("SELECT|people|age,name|;SELECT|people|name|")
    if err != nil {
        t.common.fatalf("Query: %v", err)
    }
    struct Row1 {
        age: integer,
        name: string,
    }
    struct Row2 {
        name: string,
    }
    let mutable got1 = []
    while rows.next() {
        let mutable r = Row1 {}
        err = rows.scan(&r.age, &r.name)
        if err != nil {
            t.common.fatalf("Scan: %v", err)
        }
        got1 = got1.appending(r)
    }
    err = rows.err()
    if err != nil {
        t.common.fatalf("Err: %v", err)
    }
    let want1: [Row1] = [Row1 { age: 1, name: "Alice" }, Row1 { age: 2, name: "Bob" }, Row1 { age: 3, name: "Chris" }]
    if not slices::equal(got1, want1) {
        t.common.errorf("mismatch.\n got1: %#v\nwant: %#v", got1, want1)
    }
    if not rows.next_result_set() {
        t.common.errorf("expected another result set")
    }
    let mutable got2 = []
    while rows.next() {
        let mutable r = Row2 {}
        err = rows.scan(&r.name)
        if err != nil {
            t.common.fatalf("Scan: %v", err)
        }
        got2 = got2.appending(r)
    }
    err = rows.err()
    if err != nil {
        t.common.fatalf("Err: %v", err)
    }
    let want2: [Row2] = [Row2 { name: "Alice" }, Row2 { name: "Bob" }, Row2 { name: "Chris" }]
    if not slices::equal(got2, want2) {
        t.common.errorf("mismatch.\n got: %#v\nwant: %#v", got2, want2)
    }
    if rows.next_result_set() {
        t.common.errorf("expected no more result sets")
    }
    wait_for_free(t, db, 1)
    {
        let prepares = num_prepares(t, db) - prepares0
        if prepares != 1 {
            t.common.errorf("executed %d Prepare statements; want 1", prepares)
        }
    }
}

export function test_query_named_arg(t: &testing::T) {
    test_database(t, test_query_named_arg_inner, "NamedValue" as RequireFeature)
}

function test_query_named_arg_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let prepares0 = num_prepares(t, db)
    let (mutable rows, mutable err) = db.query("SELECT|people|age,name|name=?name,age=?age", named("age", 2), named("name", "Bob"))
    if err != nil {
        t.common.fatalf("Query: %v", err)
    }
    struct Row {
        age: integer,
        name: string,
    }
    let mutable got = []
    while rows.next() {
        let mutable r = Row {}
        err = rows.scan(&r.age, &r.name)
        if err != nil {
            t.common.fatalf("Scan: %v", err)
        }
        got = got.appending(r)
    }
    err = rows.err()
    if err != nil {
        t.common.fatalf("Err: %v", err)
    }
    let want: [Row] = [Row { age: 2, name: "Bob" }]
    if not slices::equal(got, want) {
        t.common.errorf("mismatch.\n got: %#v\nwant: %#v", got, want)
    }
    {
        let n = db.num_free_conns()
        if n != 1 {
            t.common.fatalf("free conns after query hitting EOF = %d; want 1", n)
        }
    }
    {
        let prepares = num_prepares(t, db) - prepares0
        if prepares != 1 {
            t.common.errorf("executed %d Prepare statements; want 1", prepares)
        }
    }
}

export function test_pool_exhaust_on_cancel(t: &testing::T) {
    synctest::test(t, test_pool_exhaust_on_cancel_inner)
}

function test_pool_exhaust_on_cancel_inner(mutable t: &testing::T) {
    let max = 3
    let mutable saturate = sync::WaitGroup {}
    let mutable saturate_done = sync::WaitGroup {}
    saturate.add(max)
    saturate_done.add(max)
    let done_ping = Channel<boolean>::new()
    let mutable state = 0
    let waiter = function(ctx: context::Context) {
        when state is {
            0 => {
            }
            1 => {
                saturate.done()
                wait race {
                    ctx.done().receive() => {
                    }
                    done_ping.receive() => {
                    }
                }
            }
            2 => {
            }
        }
    }
    let mutable db = new_test_db_connector(t, &FakeConnector { waiter: waiter }, "people")
    db.set_max_open_conns(max)
    state = 1
    {
        let mutable i = 0
        while i < max {
            concurrently { function() {
                let (mutable rows, err) = db.query("SELECT|people|name,photo|")
                if err != nil {
                    t.common.errorf("Query: %v", err)
                    return
                }
                rows.close()
                saturate_done.done()
            }() }
            i += 1
        }
    }
    saturate.wait()
    if t.common.failed() {
        t.common.fail_now()
    }
    state = 2
    let (ctx, cancel) = context::with_timeout(context::background(), 2 * time::SECOND)
    defer cancel()
    {
        let mutable i = 0
        while i < max {
            let (ctx_req, cancel_req) = context::with_cancel(ctx)
            concurrently { function() {
                time::sleep(100 * time::MILLISECOND)
                cancel_req()
            }() }
            let err = db.ping_context(ctx_req)
            if err != context::canceled {
                t.common.fatalf("PingContext (Exhaust): %v", err)
            }
            i += 1
        }
    }
    done_ping.close()
    saturate_done.wait()
    let err = db.ping_context(ctx)
    if err != nil {
        t.common.fatalf("PingContext (Normal): %v", err)
    }
}

export function test_rows_columns(t: &testing::T) {
    test_database(t, test_rows_columns_inner)
}

function test_rows_columns_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let (mutable rows, mutable err) = db.query("SELECT|people|age,name|")
    if err != nil {
        t.common.fatalf("Query: %v", err)
    }
    let mutable cols: [string] = nil
    (cols, err) = rows.columns()
    if err != nil {
        t.common.fatalf("Columns: %v", err)
    }
    let want = ["age", "name"]
    if not slices::equal(cols, want) {
        t.common.errorf("got %#v; want %#v", cols, want)
    }
    {
        let err = rows.close()
        if err != nil {
            t.common.errorf("error closing rows: %s", err)
        }
    }
}

export function test_rows_column_types(t: &testing::T) {
    test_database(t, test_rows_column_types_inner)
}

function test_rows_column_types_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let (mutable rows, mutable err) = db.query("SELECT|people|age,name|")
    if err != nil {
        t.common.fatalf("Query: %v", err)
    }
    let mutable tt: [&ColumnType] = nil
    (tt, err) = rows.column_types()
    if err != nil {
        t.common.fatalf("ColumnTypes: %v", err)
    }
    let mutable types = ([reflect::Type])::with_length(tt.length())
    for (i, tp) in tt {
        let st = tp.scan_type()
        if st == nil {
            t.common.errorf("scantype is null for column %q", tp.name())
            continue
        }
        types[i] = st
    }
    let mutable values = ([any])::with_length(tt.length())
    for i in 0..<values.length() {
        values[i] = reflect::new(types[i]).interface()
    }
    let mutable ct = 0
    while rows.next() {
        err = rows.scan(values...)
        if err != nil {
            t.common.fatalf("failed to scan values in %v", err)
        }
        if ct == 1 {
            {
                let age = *assert_as<&int32>(values[0])
                if age != 2 {
                    t.common.errorf("Expected 2, got %v", age)
                }
            }
            {
                let name = *assert_as<&string>(values[1])
                if name != "Bob" {
                    t.common.errorf("Expected Bob, got %v", name)
                }
            }
        }
        ct += 1
    }
    if ct != 3 {
        t.common.errorf("expected 3 rows, got %d", ct)
    }
    {
        let err = rows.close()
        if err != nil {
            t.common.errorf("error closing rows: %s", err)
        }
    }
}

export function test_query_row(t: &testing::T) {
    test_database(t, test_query_row_inner)
}

function test_query_row_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let mutable name: string = ""
    let mutable age: integer = 0
    let mutable birthday = time::Time {}
    let mutable err = db.query_row("SELECT|people|age,name|age=?", 3).scan(&age)
    if err == nil or not strings::contains(err.error(), "expected 2 destination arguments") {
        t.common.errorf("expected error from wrong number of arguments; actually got: %v", err)
    }
    err = db.query_row("SELECT|people|bdate|age=?", 3).scan(&birthday)
    if err != nil or not birthday.equal(chris_birthday) {
        t.common.errorf("chris birthday = %v, err = %v; want %v", birthday, err, chris_birthday)
    }
    err = db.query_row("SELECT|people|age,name|age=?", 2).scan(&age, &name)
    if err != nil {
        t.common.fatalf("age QueryRow+Scan: %v", err)
    }
    if name != "Bob" {
        t.common.errorf("expected name Bob, got %q", name)
    }
    if age != 2 {
        t.common.errorf("expected age 2, got %d", age)
    }
    err = db.query_row("SELECT|people|age,name|name=?", "Alice").scan(&age, &name)
    if err != nil {
        t.common.fatalf("name QueryRow+Scan: %v", err)
    }
    if name != "Alice" {
        t.common.errorf("expected name Alice, got %q", name)
    }
    if age != 1 {
        t.common.errorf("expected age 1, got %d", age)
    }
    let mutable photo: [byte] = nil
    err = db.query_row("SELECT|people|photo|name=?", "Alice").scan(&photo)
    if err != nil {
        t.common.fatalf("photo QueryRow+Scan: %v", err)
    }
    let want = "APHOTO" as [byte]
    if not slices::equal(photo, want) {
        t.common.errorf("photo = %q; want %q", photo, want)
    }
}

export function test_row_err(t: &testing::T) {
    test_database(t, test_row_err_inner)
}

function test_row_err_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let mutable row = db.query_row_context(context::background(), "SELECT|people|bdate|age=?", 3)
    {
        let err = row.err()
        if err != nil {
            t.common.errorf("Unexpected err = %v; want %v", err, nil)
        }
    }
    row.scan()
    let (ctx, cancel) = context::with_cancel(context::background())
    cancel()
    let err = db.query_row_context(ctx, "SELECT|people|bdate|age=?", 3).err()
    let exp = "context canceled"
    if err == nil or not strings::contains(err.error(), exp) {
        t.common.errorf("Expected err = %v; got %v", exp, err)
    }
}

export function test_tx_rollback_commit_err(t: &testing::T) {
    test_database(t, test_tx_rollback_commit_err_inner)
}

function test_tx_rollback_commit_err_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let (mutable tx, mutable err) = db.begin()
    if err != nil {
        t.common.fatal(err)
    }
    err = tx.rollback()
    if err != nil {
        t.common.errorf("expected nil error from Rollback; got %v", err)
    }
    err = tx.commit()
    if err != err_tx_done {
        t.common.errorf("expected %q from Commit; got %q", err_tx_done, err)
    }
    (tx, err) = db.begin()
    if err != nil {
        t.common.fatal(err)
    }
    err = tx.commit()
    if err != nil {
        t.common.errorf("expected nil error from Commit; got %v", err)
    }
    err = tx.rollback()
    if err != err_tx_done {
        t.common.errorf("expected %q from Rollback; got %q", err_tx_done, err)
    }
}

export function test_statement_error_after_close(t: &testing::T) {
    test_database(t, test_statement_error_after_close_inner)
}

function test_statement_error_after_close_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let (mutable stmt, mutable err) = db.prepare("SELECT|people|age|name=?")
    if err != nil {
        t.common.fatalf("Prepare: %v", err)
    }
    err = stmt.close()
    if err != nil {
        t.common.fatalf("Close: %v", err)
    }
    let mutable name: string = ""
    err = stmt.query_row("foo").scan(&name)
    if err == nil {
        t.common.errorf("expected error from QueryRow.Scan after Stmt.Close")
    }
}

export function test_statement_query_row(t: &testing::T) {
    test_database(t, test_statement_query_row_inner)
}

function test_statement_query_row_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let (mutable stmt, err) = db.prepare("SELECT|people|age|name=?")
    if err != nil {
        t.common.fatalf("Prepare: %v", err)
    }
    defer stmt.close()
    let mutable age: integer = 0
    for (n, tt) in [struct { name: string, want: integer } { name: "Alice", want: 1 }, struct { name: string, want: integer } { name: "Bob", want: 2 }, struct { name: string, want: integer } { name: "Chris", want: 3 }] {
        {
            let err = stmt.query_row(tt.name).scan(&age)
            if err != nil {
                t.common.errorf("%d: on %q, QueryRow/Scan: %v", n, tt.name, err)
            } else if age != tt.want {
                t.common.errorf("%d: age=%d, want %d", n, age, tt.want)
            }
        }
    }
}

struct StubDriverStmt {
    err: Error,
}

export function (s: StubDriverStmt).close() -> Error {
    return s.err
}

export function (s: StubDriverStmt).num_input() -> integer {
    return -1
}

export function (s: StubDriverStmt).exec(args: [driver::Value]) -> (driver::Result, Error) {
    return (nil, nil)
}

export function (s: StubDriverStmt).query(args: [driver::Value]) -> (driver::Rows, Error) {
    return (nil, nil)
}

// golang.org/issue/12798
export function test_statement_close(t: &testing::T) {
    synctest::test(t, test_statement_close_inner)
}

function test_statement_close_inner(mutable t: &testing::T) {
    let want = errors::new("STMT ERROR")
    let tests: [struct { stmt: &Stmt, msg: string }] = [struct { stmt: &Stmt, msg: string } { stmt: &Stmt { sticky_err: want }, msg: "stickyErr not propagated" }, struct { stmt: &Stmt, msg: string } { stmt: &Stmt { cg: &Tx {}, cgds: &DriverStmt { locker: &sync::Mutex {}, si: StubDriverStmt { err: want } } }, msg: "driverStmt.Close() error not propagated" }]
    for test in tests {
        {
            let err = test.stmt.close()
            if err != want {
                t.common.errorf("%s. Got stmt.Close() = %v, want = %v", test.msg, err, want)
            }
        }
    }
}

// golang.org/issue/3734
export function test_statement_query_row_concurrent(t: &testing::T) {
    test_database(t, test_statement_query_row_concurrent_inner)
}

function test_statement_query_row_concurrent_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let (mutable stmt, err) = db.prepare("SELECT|people|age|name=?")
    if err != nil {
        t.common.fatalf("Prepare: %v", err)
    }
    defer stmt.close()
    const N = 10
    let ch = Channel<Error>::new(N)
    {
        let mutable i = 0
        while i < N {
            concurrently { function() {
                let mutable age: integer = 0
                let mutable err = stmt.query_row("Alice").scan(&age)
                if err == nil and age != 1 {
                    err = fmt::errorf("unexpected age %d", age)
                }
                ch.send(err)
            }() }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < N {
            {
                let err = ch.receive()
                if err != nil {
                    t.common.error(err)
                }
            }
            i += 1
        }
    }
}

// just a test of fakedb itself
export function test_bogus_prebound_parameters(t: &testing::T) {
    test_database(t, test_bogus_prebound_parameters_inner)
}

function test_bogus_prebound_parameters_inner(mutable t: &testing::T, mutable db: &DB) {
    exec(t, db, "CREATE|t1|name=string,age=int32,dead=bool")
    let (_, err) = db.prepare("INSERT|t1|name=?,age=bogusconversion")
    if err == nil {
        t.common.fatalf("expected error")
    }
    if err.error() != "fakedb: invalid conversion to int32 from \"bogusconversion\"" {
        t.common.errorf("unexpected error: %v", err)
    }
}

export function test_exec(t: &testing::T) {
    test_database(t, test_exec_inner)
}

function test_exec_inner(mutable t: &testing::T, mutable db: &DB) {
    exec(t, db, "CREATE|t1|name=string,age=int32,dead=bool")
    let (mutable stmt, err) = db.prepare("INSERT|t1|name=?,age=?")
    if err != nil {
        t.common.errorf("Stmt, err = %v, %v", stmt, err)
    }
    defer stmt.close()
    struct ExecTest {
        args: [any],
        want_err: string,
    }
    let exec_tests: [ExecTest] = [
        ExecTest { args: ["Brad", 31], want_err: "" },
        ExecTest { args: ["Brad", 31 as int64], want_err: "" },
        ExecTest { args: ["Bob", "32"], want_err: "" }, ExecTest { args: [7, 9], want_err: "" },
        ExecTest { args: ["Brad", 0xFFFFFFFF as int64], want_err: "sql: converting argument $2 type: sql/driver: value 4294967295 overflows int32" },
        ExecTest { args: ["Brad", "strconv fail"], want_err: "sql: converting argument $2 type: sql/driver: value \"strconv fail\" can't be converted to int32" },
        ExecTest { args: [], want_err: "sql: expected 2 arguments, got 0" },
        ExecTest { args: [1, 2, 3], want_err: "sql: expected 2 arguments, got 3" }
    ]
    for (n, et) in exec_tests {
        let (_, err) = stmt.exec(et.args...)
        let mutable err_str = ""
        if err != nil {
            err_str = err.error()
        }
        if err_str != et.want_err {
            t.common.errorf("stmt.Execute #%d: for %v, got error %q, want error %q", n, et.args, err_str, et.want_err)
        }
    }
}

export function test_tx_prepare(t: &testing::T) {
    test_database(t, test_tx_prepare_inner)
}

function test_tx_prepare_inner(mutable t: &testing::T, mutable db: &DB) {
    exec(t, db, "CREATE|t1|name=string,age=int32,dead=bool")
    let (mutable tx, mutable err) = db.begin()
    if err != nil {
        t.common.fatalf("Begin = %v", err)
    }
    let mutable stmt: &Stmt = nil
    (stmt, err) = tx.prepare("INSERT|t1|name=?,age=?")
    if err != nil {
        t.common.fatalf("Stmt, err = %v, %v", stmt, err)
    }
    defer stmt.close()
    (_, err) = stmt.exec("Bobby", 7)
    if err != nil {
        t.common.fatalf("Exec = %v", err)
    }
    err = tx.commit()
    if err != nil {
        t.common.fatalf("Commit = %v", err)
    }
    if not stmt.closed {
        t.common.fatal("Stmt not closed after Commit")
    }
}

export function test_tx_stmt(t: &testing::T) {
    test_database(t, test_tx_stmt_inner)
}

function test_tx_stmt_inner(mutable t: &testing::T, mutable db: &DB) {
    exec(t, db, "CREATE|t1|name=string,age=int32,dead=bool")
    let (mutable stmt, mutable err) = db.prepare("INSERT|t1|name=?,age=?")
    if err != nil {
        t.common.fatalf("Stmt, err = %v, %v", stmt, err)
    }
    defer stmt.close()
    let mutable tx: &Tx = nil
    (tx, err) = db.begin()
    if err != nil {
        t.common.fatalf("Begin = %v", err)
    }
    let mutable txs = tx.stmt(stmt)
    defer txs.close()
    (_, err) = txs.exec("Bobby", 7)
    if err != nil {
        t.common.fatalf("Exec = %v", err)
    }
    err = tx.commit()
    if err != nil {
        t.common.fatalf("Commit = %v", err)
    }
    if not txs.closed {
        t.common.fatal("Stmt not closed after Commit")
    }
}

export function test_tx_stmt_prepared_once(t: &testing::T) {
    test_database(t, test_tx_stmt_prepared_once_inner)
}

function test_tx_stmt_prepared_once_inner(mutable t: &testing::T, mutable db: &DB) {
    exec(t, db, "CREATE|t1|name=string,age=int32")
    let prepares0 = num_prepares(t, db)
    let (mutable stmt, mutable err) = db.prepare("INSERT|t1|name=?,age=?")
    if err != nil {
        t.common.fatalf("Stmt, err = %v, %v", stmt, err)
    }
    defer stmt.close()
    let mutable tx: &Tx = nil
    (tx, err) = db.begin()
    if err != nil {
        t.common.fatalf("Begin = %v", err)
    }
    let mutable txs1 = tx.stmt(stmt)
    let mutable txs2 = tx.stmt(stmt)
    (_, err) = txs1.exec("Go", 7)
    if err != nil {
        t.common.fatalf("Exec = %v", err)
    }
    txs1.close()
    (_, err) = txs2.exec("Gopher", 8)
    if err != nil {
        t.common.fatalf("Exec = %v", err)
    }
    txs2.close()
    err = tx.commit()
    if err != nil {
        t.common.fatalf("Commit = %v", err)
    }
    {
        let prepares = num_prepares(t, db) - prepares0
        if prepares != 1 {
            t.common.errorf("executed %d Prepare statements; want 1", prepares)
        }
    }
}

export function test_tx_stmt_closed_re_prepares(t: &testing::T) {
    test_database(t, test_tx_stmt_closed_re_prepares_inner)
}

function test_tx_stmt_closed_re_prepares_inner(mutable t: &testing::T, mutable db: &DB) {
    exec(t, db, "CREATE|t1|name=string,age=int32")
    let prepares0 = num_prepares(t, db)
    let (mutable stmt, mutable err) = db.prepare("INSERT|t1|name=?,age=?")
    if err != nil {
        t.common.fatalf("Stmt, err = %v, %v", stmt, err)
    }
    let mutable tx: &Tx = nil
    (tx, err) = db.begin()
    if err != nil {
        t.common.fatalf("Begin = %v", err)
    }
    err = stmt.close()
    if err != nil {
        t.common.fatalf("stmt.Close() = %v", err)
    }
    let mutable txs = tx.stmt(stmt)
    if txs.sticky_err != nil {
        t.common.fatal(txs.sticky_err)
    }
    if txs.parent_stmt != nil {
        t.common.fatal("expected nil parentStmt")
    }
    (_, err) = txs.exec("Eric", 82)
    if err != nil {
        t.common.fatalf("txs.Exec = %v", err)
    }
    err = txs.close()
    if err != nil {
        t.common.fatalf("txs.Close = %v", err)
    }
    tx.rollback()
    {
        let prepares = num_prepares(t, db) - prepares0
        if prepares != 2 {
            t.common.errorf("executed %d Prepare statements; want 2", prepares)
        }
    }
}

export function test_parent_stmt_outlives_tx_stmt(t: &testing::T) {
    test_database(t, test_parent_stmt_outlives_tx_stmt_inner)
}

function test_parent_stmt_outlives_tx_stmt_inner(mutable t: &testing::T, mutable db: &DB) {
    exec(t, db, "CREATE|t1|name=string,age=int32")
    db.set_max_open_conns(1)
    let prepares0 = num_prepares(t, db)
    let (mutable stmt, mutable err) = db.prepare("INSERT|t1|name=?,age=?")
    if err != nil {
        t.common.fatalf("Stmt, err = %v, %v", stmt, err)
    }
    defer stmt.close()
    let mutable tx: &Tx = nil
    (tx, err) = db.begin()
    if err != nil {
        t.common.fatalf("Begin = %v", err)
    }
    let mutable txs = tx.stmt(stmt)
    if stmt.css.length() != 1 {
        t.common.fatalf("len(stmt.css) = %v; want 1", stmt.css.length())
    }
    err = txs.close()
    if err != nil {
        t.common.fatalf("txs.Close() = %v", err)
    }
    err = tx.rollback()
    if err != nil {
        t.common.fatalf("tx.Rollback() = %v", err)
    }
    (_, err) = txs.exec("Suzan", 30)
    if err == nil {
        t.common.fatalf("txs.Exec(), expected err")
    }
    (_, err) = stmt.exec("Janina", 25)
    if err != nil {
        t.common.fatalf("stmt.Exec() = %v", err)
    }
    {
        let prepares = num_prepares(t, db) - prepares0
        if prepares != 1 {
            t.common.errorf("executed %d Prepare statements; want 1", prepares)
        }
    }
}

// Test that tx.Stmt called with a statement already
// associated with tx as argument re-prepares the same
// statement again.
export function test_tx_stmt_from_tx_stmt_re_prepares(t: &testing::T) {
    test_database(t, test_tx_stmt_from_tx_stmt_re_prepares_inner)
}

function test_tx_stmt_from_tx_stmt_re_prepares_inner(mutable t: &testing::T, mutable db: &DB) {
    exec(t, db, "CREATE|t1|name=string,age=int32")
    let prepares0 = num_prepares(t, db)
    let (mutable stmt, mutable err) = db.prepare("INSERT|t1|name=?,age=?")
    if err != nil {
        t.common.fatalf("Stmt, err = %v, %v", stmt, err)
    }
    defer stmt.close()
    let mutable tx: &Tx = nil
    (tx, err) = db.begin()
    if err != nil {
        t.common.fatalf("Begin = %v", err)
    }
    let mutable txs1 = tx.stmt(stmt)
    let mutable txs2 = tx.stmt(txs1)
    if txs2.sticky_err != nil {
        t.common.fatal(txs2.sticky_err)
    }
    if txs2.parent_stmt != nil {
        t.common.fatal("expected nil parentStmt")
    }
    (_, err) = txs2.exec("Eric", 82)
    if err != nil {
        t.common.fatal(err)
    }
    err = txs1.close()
    if err != nil {
        t.common.fatalf("txs1.Close = %v", err)
    }
    err = txs2.close()
    if err != nil {
        t.common.fatalf("txs1.Close = %v", err)
    }
    err = tx.rollback()
    if err != nil {
        t.common.fatalf("tx.Rollback = %v", err)
    }
    {
        let prepares = num_prepares(t, db) - prepares0
        if prepares != 2 {
            t.common.errorf("executed %d Prepare statements; want 2", prepares)
        }
    }
}

// Issue: https://golang.org/issue/2784
// This test didn't fail before because we got lucky with the fakedb driver.
// It was failing, and now not, in github.com/bradfitz/go-sql-test
export function test_tx_query(t: &testing::T) {
    test_database(t, test_tx_query_inner)
}

function test_tx_query_inner(mutable t: &testing::T, mutable db: &DB) {
    exec(t, db, "CREATE|t1|name=string,age=int32,dead=bool")
    exec(t, db, "INSERT|t1|name=Alice")
    let (mutable tx, mutable err) = db.begin()
    if err != nil {
        t.common.fatal(err)
    }
    defer tx.rollback()
    let mutable r: &Rows = nil
    (r, err) = tx.query("SELECT|t1|name|")
    if err != nil {
        t.common.fatal(err)
    }
    defer r.close()
    if not r.next() {
        if r.err() != nil {
            t.common.fatal(r.err())
        }
        t.common.fatal("expected one row")
    }
    let mutable x: string = ""
    err = r.scan(&x)
    if err != nil {
        t.common.fatal(err)
    }
}

export function test_tx_query_invalid(t: &testing::T) {
    test_database(t, test_tx_query_invalid_inner)
}

function test_tx_query_invalid_inner(mutable t: &testing::T, mutable db: &DB) {
    defer close_db(t, db)
    let (mutable tx, mutable err) = db.begin()
    if err != nil {
        t.common.fatal(err)
    }
    defer tx.rollback()
    (_, err) = tx.query("SELECT|t1|name|")
    if err == nil {
        t.common.fatal("Error expected")
    }
}

// Tests fix for issue 4433, that retries in Begin happen when
// conn.Begin() returns ErrBadConn
export function test_tx_err_bad_conn(t: &testing::T) {
    synctest::test(t, test_tx_err_bad_conn_inner)
}

function test_tx_err_bad_conn_inner(mutable t: &testing::T) {
    let (mutable db, mutable err) = open("test", FAKE_DB_NAME + ";badConn")
    if err != nil {
        t.common.fatalf("Open: %v", err)
    }
    {
        let (_, err) = db.exec("WIPE")
        if err != nil {
            t.common.fatalf("exec wipe: %v", err)
        }
    }
    defer close_db(t, db)
    exec(t, db, "CREATE|t1|name=string,age=int32,dead=bool")
    let mutable stmt: &Stmt = nil
    (stmt, err) = db.prepare("INSERT|t1|name=?,age=?")
    if err != nil {
        t.common.fatalf("Stmt, err = %v, %v", stmt, err)
    }
    defer stmt.close()
    let mutable tx: &Tx = nil
    (tx, err) = db.begin()
    if err != nil {
        t.common.fatalf("Begin = %v", err)
    }
    let mutable txs = tx.stmt(stmt)
    defer txs.close()
    (_, err) = txs.exec("Bobby", 7)
    if err != nil {
        t.common.fatalf("Exec = %v", err)
    }
    err = tx.commit()
    if err != nil {
        t.common.fatalf("Commit = %v", err)
    }
}

export function test_conn_query(t: &testing::T) {
    test_database(t, test_conn_query_inner)
}

function test_conn_query_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let ctx = t.common.context()
    let (mutable conn, mutable err) = db.conn(ctx)
    if err != nil {
        t.common.fatal(err)
    }
    get_fake_conn(conn.dc.ci).skip_dirty_session = true
    defer conn.close()
    let mutable name: string = ""
    err = conn.query_row_context(ctx, "SELECT|people|name|age=?", 3).scan(&name)
    if err != nil {
        t.common.fatal(err)
    }
    if name != "Chris" {
        t.common.fatalf("unexpected result, got %q want Chris", name)
    }
    err = conn.ping_context(ctx)
    if err != nil {
        t.common.fatal(err)
    }
}

export function test_conn_raw(t: &testing::T) {
    test_database(t, test_conn_raw_inner)
}

function test_conn_raw_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let ctx = t.common.context()
    let (mutable conn, mutable err) = db.conn(ctx)
    if err != nil {
        t.common.fatal(err)
    }
    get_fake_conn(conn.dc.ci).skip_dirty_session = true
    defer conn.close()
    let mutable saw_func = false
    err = conn.raw(function(dc: any) -> Error {
        saw_func = true
        _ = get_fake_conn(assert_as<driver::Conn>(dc))
        return nil
    })
    if err != nil {
        t.common.fatal(err)
    }
    if not saw_func {
        t.common.fatal("Raw func not called")
    }
    function() {
        defer function() {
            let x = recover()
            if x == nil {
                t.common.fatal("expected panic")
            }
            conn.closemu.lock()
            let closed = conn.dc == nil
            conn.closemu.unlock()
            if not closed {
                t.common.fatal("expected connection to be closed after panic")
            }
        }()
        err = conn.raw(function(dc: any) -> Error {
            panic("Conn.Raw panic should return an error")
        })
        t.common.fatal("expected panic from Raw func")
    }()
}

export function test_cursor_fake(t: &testing::T) {
    test_database(t, test_cursor_fake_inner)
}

function test_cursor_fake_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let (ctx, cancel) = context::with_timeout(context::background(), time::SECOND * 30)
    defer cancel()
    exec(t, db, "CREATE|peoplecursor|list=table")
    exec(t, db, "INSERT|peoplecursor|list=people!name!age")
    let (mutable rows, mutable err) = db.query_context(ctx, "SELECT|peoplecursor|list|")
    if err != nil {
        t.common.fatal(err)
    }
    defer rows.close()
    if not rows.next() {
        t.common.fatal("no rows")
    }
    let mutable cursor = &Rows {}
    err = rows.scan(cursor)
    if err != nil {
        t.common.fatal(err)
    }
    defer cursor.close()
    const EXPECTED_ROWS = 3
    let mutable current_row: int64 = 0
    let mutable n: int64 = 0
    let mutable s: string = ""
    while cursor.next() {
        current_row += 1
        err = cursor.scan(&s, &n)
        if err != nil {
            t.common.fatal(err)
        }
        if n != current_row {
            t.common.errorf("expected number(Age)=%d, got %d", current_row, n)
        }
    }
    if current_row != EXPECTED_ROWS {
        t.common.errorf("expected %d rows, got %d rows", EXPECTED_ROWS, current_row)
    }
}

export function test_cursor_double_rows_pointer(t: &testing::T) {
    test_database(t, test_cursor_double_rows_pointer_inner)
}

function test_cursor_double_rows_pointer_inner(mutable t: &testing::T, mutable db: &DB) {
    exec(t, db, "CREATE|table1|col=string")
    exec(t, db, "INSERT|table1|col=value")
    exec(t, db, "CREATE|cursor|list=table")
    exec(t, db, "INSERT|cursor|list=table1!col")
    let (mutable rows, err) = db.query_context(t.common.context(), "SELECT|cursor|list|")
    if err != nil {
        t.common.fatal(err)
    }
    defer rows.close()
    if not rows.next() {
        t.common.fatal("no rows")
    }
    let mutable cursor: &Rows = nil
    {
        let err = rows.scan(&cursor)
        if err != nil {
            t.common.fatal(err)
        }
    }
    defer cursor.close()
    if not cursor.next() {
        t.common.fatal("no child rows")
    }
    let mutable col: string = ""
    {
        let err = cursor.scan(&col)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let got = col
        let want = "value"
        if got != want {
            t.common.errorf("read col=%q, want %q", got, want)
        }
    }
}

export function test_cursor_null(t: &testing::T) {
    test_database(t, test_cursor_null_inner)
}

function test_cursor_null_inner(mutable t: &testing::T, mutable db: &DB) {
    exec(t, db, "CREATE|cursor|list=nulltable")
    exec(t, db, "INSERT|cursor|list=?", nil)
    let (mutable rows, err) = db.query_context(t.common.context(), "SELECT|cursor|list|")
    if err != nil {
        t.common.fatal(err)
    }
    defer rows.close()
    if not rows.next() {
        t.common.fatal("no rows")
    }
    let mutable cursor: &Rows = nil
    {
        let err = rows.scan(&cursor)
        if err != nil {
            t.common.fatal(err)
        }
    }
    if cursor != nil {
        t.common.errorf("Scan returned cursor, expected nil")
    }
}

// test_cursor_cancel exercises calling Rows.Close at various places,
// including canceling a cursor (child Rows).
export function test_cursor_cancel(mutable t: &testing::T) {
    for test in [struct { name: string, cancel_on: string, want: [string] } { name: "no cancel", want: ["table1", "1.1", "1.2", "table2", "2.1", "2.2"] }, struct { name: string, cancel_on: string, want: [string] } { name: "outer cancel", cancel_on: "table2", want: ["table1", "1.1", "1.2", "table2"] }, struct { name: string, cancel_on: string, want: [string] } { name: "inner cancel", cancel_on: "1.1", want: ["table1", "1.1", "table2", "2.1", "2.2"] }] {
        t.run(test.name, function(t: &testing::T) {
            test_database(t, function(t: &testing::T, db: &DB) {
                test_cursor_cancel_inner(t, db, test.cancel_on, test.want)
            })
        })
    }
}

function test_cursor_cancel_inner(mutable t: &testing::T, mutable db: &DB, cancel_on: string, want: [string]) {
    exec(t, db, "CREATE|table1|col=string")
    exec(t, db, "INSERT|table1|col=1.1")
    exec(t, db, "INSERT|table1|col=1.2")
    exec(t, db, "CREATE|table2|col=string")
    exec(t, db, "INSERT|table2|col=2.1")
    exec(t, db, "INSERT|table2|col=2.2")
    exec(t, db, "CREATE|cursor|name=string,list=table")
    exec(t, db, "INSERT|cursor|name=table1,list=table1!col")
    exec(t, db, "INSERT|cursor|name=table2,list=table2!col")
    let (ctx, cancel) = context::with_timeout(context::background(), time::SECOND * 30)
    defer cancel()
    let (mutable rows, err) = db.query_context(ctx, "SELECT|cursor|name,list|")
    if err != nil {
        t.common.fatal(err)
    }
    defer rows.close()
    let mutable got: [string] = nil
    while rows.next() {
        let mutable name: string = ""
        let mutable cursor = &Rows {}
        {
            let err = rows.scan(&name, cursor)
            if err != nil {
                t.common.fatal(err)
            }
        }
        got = got.appending(name)
        if name == cancel_on {
            rows.close()
        }
        while cursor.next() {
            let mutable col: string = ""
            {
                let err = cursor.scan(&col)
                if err != nil {
                    t.common.fatal(err)
                }
            }
            got = got.appending(col)
            if col == cancel_on {
                cursor.close()
            }
        }
    }
    if not slices::equal(got, want) {
        t.common.errorf("cancel after reading %q:\ngot:  %v\nwant: %v", cancel_on, got, want)
    }
}

export function test_invalid_nil_values(t: &testing::T) {
    let mutable date1 = time::Time {}
    let mutable date2: integer = 0
    let tests: [struct { name: string, input: any, expected_error: string }] = [struct { name: string, input: any, expected_error: string } { name: "time.Time", input: &date1, expected_error: "sql: Scan error on column index 0, name \"bdate\": unsupported Scan, storing driver.Value type <nil> into type *time.Time" }, struct { name: string, input: any, expected_error: string } { name: "int", input: &date2, expected_error: "sql: Scan error on column index 0, name \"bdate\": converting NULL to int is unsupported" }]
    for tt in tests {
        synctest_subtest(t, tt.name, function(mutable t: &testing::T) {
            let mutable db = new_test_db(t, "people")
            defer close_db(t, db)
            let ctx = t.common.context()
            let (mutable conn, mutable err) = db.conn(ctx)
            if err != nil {
                t.common.fatal(err)
            }
            get_fake_conn(conn.dc.ci).skip_dirty_session = true
            defer conn.close()
            err = conn.query_row_context(ctx, "SELECT|people|bdate|age=?", 1).scan(tt.input)
            if err == nil {
                t.common.fatal("expected error when querying nil column, but succeeded")
            }
            if err.error() != tt.expected_error {
                t.common.fatalf("Expected error: %s\nReceived: %s", tt.expected_error, err.error())
            }
            err = conn.ping_context(ctx)
            if err != nil {
                t.common.fatal(err)
            }
        })
    }
}

export function test_conn_tx(t: &testing::T) {
    test_database(t, test_conn_tx_inner)
}

function test_conn_tx_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let ctx = t.common.context()
    let (mutable conn, mutable err) = db.conn(ctx)
    if err != nil {
        t.common.fatal(err)
    }
    get_fake_conn(conn.dc.ci).skip_dirty_session = true
    defer conn.close()
    let mutable tx: &Tx = nil
    (tx, err) = conn.begin_tx(ctx, nil)
    if err != nil {
        t.common.fatal(err)
    }
    let insert_name = "Nancy"
    let insert_age = 33
    (_, err) = tx.exec_context(ctx, "INSERT|people|name=?,age=?,photo=APHOTO", insert_name, insert_age)
    if err != nil {
        t.common.fatal(err)
    }
    err = tx.commit()
    if err != nil {
        t.common.fatal(err)
    }
    let mutable select_name: string = ""
    err = conn.query_row_context(ctx, "SELECT|people|name|age=?", insert_age).scan(&select_name)
    if err != nil {
        t.common.fatal(err)
    }
    if select_name != insert_name {
        t.common.fatalf("got %q want %q", select_name, insert_name)
    }
}

// test_conn_is_valid verifies that a database connection that should be discarded,
// is actually discarded and does not re-enter the connection pool.
// If the IsValid method from *fakeConn is removed, this test will fail.
export function test_conn_is_valid(t: &testing::T) {
    test_database(t, test_conn_is_valid_inner, "Validator" as RequireFeature)
}

function test_conn_is_valid_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    db.set_max_open_conns(1)
    let ctx = context::background()
    let (mutable c, mutable err) = db.conn(ctx)
    if err != nil {
        t.common.fatal(err)
    }
    err = c.raw(function(raw: any) -> Error {
        let mutable dc = get_fake_conn(assert_as<driver::Conn>(raw))
        dc.sticky_bad = true
        return nil
    })
    if err != nil {
        t.common.fatal(err)
    }
    c.close()
    if db.free_conn.length() > 0 and get_fake_conn(db.free_conn[0].ci).sticky_bad {
        t.common.fatal("bad connection returned to pool; expected bad connection to be discarded")
    }
}

// Tests fix for issue 2542, that we release a lock when querying on
// a closed connection.
export function test_issue2542_deadlock(t: &testing::T) {
    test_database(t, test_issue2542_deadlock_inner)
}

function test_issue2542_deadlock_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    close_db(t, db)
    {
        let mutable i = 0
        while i < 2 {
            let (_, err) = db.query("SELECT|people|age,name|")
            if err == nil {
                t.common.fatalf("expected error")
            }
            i += 1
        }
    }
}

// From golang.org/issue/3865
export function test_close_stmt_before_rows(t: &testing::T) {
    test_database(t, test_close_stmt_before_rows_inner)
}

function test_close_stmt_before_rows_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let (mutable s, mutable err) = db.prepare("SELECT|people|name|")
    if err != nil {
        t.common.fatal(err)
    }
    let mutable r: &Rows = nil
    (r, err) = s.query()
    if err != nil {
        s.close()
        t.common.fatal(err)
    }
    err = s.close()
    if err != nil {
        t.common.fatal(err)
    }
    r.close()
}

// Tests fix for issue 2788, that we bind nil to a [byte] if the
// value in the column is sql null
export function test_null_byte_slice(t: &testing::T) {
    test_database(t, test_null_byte_slice_inner)
}

function test_null_byte_slice_inner(mutable t: &testing::T, mutable db: &DB) {
    exec(t, db, "CREATE|t|id=int32,name=nullstring")
    exec(t, db, "INSERT|t|id=10,name=?", nil)
    let mutable name: [byte] = nil
    let mutable err = db.query_row("SELECT|t|name|id=?", 10).scan(&name)
    if err != nil {
        t.common.fatal(err)
    }
    if name != nil {
        t.common.fatalf("name []byte should be nil for null column value, got: %#v", name)
    }
    exec(t, db, "INSERT|t|id=11,name=?", "bob")
    err = db.query_row("SELECT|t|name|id=?", 11).scan(&name)
    if err != nil {
        t.common.fatal(err)
    }
    if name as string != "bob" {
        t.common.fatalf("name []byte should be bob, got: %q", name as string)
    }
}

export function test_pointer_params_and_scans(t: &testing::T) {
    test_database(t, test_pointer_params_and_scans_inner)
}

function test_pointer_params_and_scans_inner(mutable t: &testing::T, mutable db: &DB) {
    exec(t, db, "CREATE|t|id=int32,name=nullstring")
    let mutable bob = "bob"
    let mutable name: &string = nil
    name = &bob
    exec(t, db, "INSERT|t|id=10,name=?", name)
    name = nil
    exec(t, db, "INSERT|t|id=20,name=?", name)
    let mutable err = db.query_row("SELECT|t|name|id=?", 10).scan(&name)
    if err != nil {
        t.common.fatalf("querying id 10: %v", err)
    }
    if name == nil {
        t.common.errorf("id 10's name = nil; want bob")
    } else if *name != "bob" {
        t.common.errorf("id 10's name = %q; want bob", *name)
    }
    err = db.query_row("SELECT|t|name|id=?", 20).scan(&name)
    if err != nil {
        t.common.fatalf("querying id 20: %v", err)
    }
    if name != nil {
        t.common.errorf("id 20 = %q; want nil", *name)
    }
}

export function test_query_row_closing_stmt(t: &testing::T) {
    test_database(t, test_query_row_closing_stmt_inner)
}

function test_query_row_closing_stmt_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let mutable name: string = ""
    let mutable age: integer = 0
    let err = db.query_row("SELECT|people|age,name|age=?", 3).scan(&age, &name)
    if err != nil {
        t.common.fatal(err)
    }
    if db.free_conn.length() != 1 {
        t.common.fatalf("expected 1 free conn")
    }
    let fake_conn = get_fake_conn(db.free_conn[0].ci)
    {
        let made = fake_conn.stmts_made
        let closed = fake_conn.stmts_closed
        if made != closed {
            t.common.errorf("statement close mismatch: made %d, closed %d", made, closed)
        }
    }
}

let mutable atomic_rows_close_hook = atomic::Value {}

function init() {
    rows_close_hook = function() -> (&Rows, &Error) -> unit {
        let (fn, _) = try_as<(&Rows, &Error) -> unit>(atomic_rows_close_hook.load())
        return fn
    }
}

function set_rows_close_hook(mutable fn: (&Rows, &Error) -> unit) {
    if fn == nil {
        fn = function(_: &Rows, _: &Error) {
        }
    }
    atomic_rows_close_hook.store(fn)
}

// Test issue 6651
export function test_issue6651(t: &testing::T) {
    test_database(t, test_issue6651_inner)
}

function test_issue6651_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let mutable v: string = ""
    let mutable want = "error in rows.Next"
    rows_cursor_next_hook = function(dest: [driver::Value]) -> Error {
        return errors::new(want)
    }
    defer function() {
        rows_cursor_next_hook = nil
    }()
    let mutable err = db.query_row("SELECT|people|name|").scan(&v)
    if err == nil or err.error() != want {
        t.common.errorf("error = %q; want %q", err, want)
    }
    rows_cursor_next_hook = nil
    want = "error in rows.Close"
    set_rows_close_hook(function(rows: &Rows, mutable err: &Error) {
        *err = errors::new(want)
    })
    defer set_rows_close_hook(nil)
    err = db.query_row("SELECT|people|name|").scan(&v)
    if err == nil or err.error() != want {
        t.common.errorf("error = %q; want %q", err, want)
    }
}

struct NullTestRow {
    null_param: any,
    not_null_param: any,
    scan_null_val: any,
}

struct NullTestSpec {
    null_type: string,
    not_null_type: string,
    rows: [NullTestRow; 6],
}

export function test_null_string_param(t: &testing::T) {
    let spec = NullTestSpec { null_type: "nullstring", not_null_type: "string", rows: [
        NullTestRow { null_param: NullString { string: "aqua", valid: true }, not_null_param: "", scan_null_val: NullString { string: "aqua", valid: true } },
        NullTestRow { null_param: NullString { string: "brown", valid: false }, not_null_param: "", scan_null_val: NullString { string: "", valid: false } },
        NullTestRow { null_param: "chartreuse", not_null_param: "", scan_null_val: NullString { string: "chartreuse", valid: true } },
        NullTestRow { null_param: NullString { string: "darkred", valid: true }, not_null_param: "", scan_null_val: NullString { string: "darkred", valid: true } },
        NullTestRow { null_param: NullString { string: "eel", valid: false }, not_null_param: "", scan_null_val: NullString { string: "", valid: false } },
        NullTestRow { null_param: "foo", not_null_param: NullString { string: "black", valid: false }, scan_null_val: nil }
    ] }
    test_database(t, function(t: &testing::T, db: &DB) {
        null_test_run(t, spec, db)
    })
}

export function test_generic_null_string_param(t: &testing::T) {
    let spec = NullTestSpec { null_type: "nullstring", not_null_type: "string", rows: [
        NullTestRow { null_param: Null<string> { v: "aqua", valid: true }, not_null_param: "", scan_null_val: Null<string> { v: "aqua", valid: true } },
        NullTestRow { null_param: Null<string> { v: "brown", valid: false }, not_null_param: "", scan_null_val: Null<string> { v: "", valid: false } },
        NullTestRow { null_param: "chartreuse", not_null_param: "", scan_null_val: Null<string> { v: "chartreuse", valid: true } },
        NullTestRow { null_param: Null<string> { v: "darkred", valid: true }, not_null_param: "", scan_null_val: Null<string> { v: "darkred", valid: true } },
        NullTestRow { null_param: Null<string> { v: "eel", valid: false }, not_null_param: "", scan_null_val: Null<string> { v: "", valid: false } },
        NullTestRow { null_param: "foo", not_null_param: Null<string> { v: "black", valid: false }, scan_null_val: nil }
    ] }
    test_database(t, function(t: &testing::T, db: &DB) {
        null_test_run(t, spec, db)
    })
}

export function test_null_int64_param(t: &testing::T) {
    let spec = NullTestSpec { null_type: "nullint64", not_null_type: "int64", rows: [
        NullTestRow { null_param: NullInt64 { int64: 31, valid: true }, not_null_param: 1, scan_null_val: NullInt64 { int64: 31, valid: true } },
        NullTestRow { null_param: NullInt64 { int64: -22, valid: false }, not_null_param: 1, scan_null_val: NullInt64 { int64: 0, valid: false } },
        NullTestRow { null_param: 22, not_null_param: 1, scan_null_val: NullInt64 { int64: 22, valid: true } },
        NullTestRow { null_param: NullInt64 { int64: 33, valid: true }, not_null_param: 1, scan_null_val: NullInt64 { int64: 33, valid: true } },
        NullTestRow { null_param: NullInt64 { int64: 222, valid: false }, not_null_param: 1, scan_null_val: NullInt64 { int64: 0, valid: false } },
        NullTestRow { null_param: 0, not_null_param: NullInt64 { int64: 31, valid: false }, scan_null_val: nil }
    ] }
    test_database(t, function(t: &testing::T, db: &DB) {
        null_test_run(t, spec, db)
    })
}

export function test_null_int32_param(t: &testing::T) {
    let spec = NullTestSpec { null_type: "nullint32", not_null_type: "int32", rows: [
        NullTestRow { null_param: NullInt32 { int32: 31, valid: true }, not_null_param: 1, scan_null_val: NullInt32 { int32: 31, valid: true } },
        NullTestRow { null_param: NullInt32 { int32: -22, valid: false }, not_null_param: 1, scan_null_val: NullInt32 { int32: 0, valid: false } },
        NullTestRow { null_param: 22, not_null_param: 1, scan_null_val: NullInt32 { int32: 22, valid: true } },
        NullTestRow { null_param: NullInt32 { int32: 33, valid: true }, not_null_param: 1, scan_null_val: NullInt32 { int32: 33, valid: true } },
        NullTestRow { null_param: NullInt32 { int32: 222, valid: false }, not_null_param: 1, scan_null_val: NullInt32 { int32: 0, valid: false } },
        NullTestRow { null_param: 0, not_null_param: NullInt32 { int32: 31, valid: false }, scan_null_val: nil }
    ] }
    test_database(t, function(t: &testing::T, db: &DB) {
        null_test_run(t, spec, db)
    })
}

export function test_null_int16_param(t: &testing::T) {
    let spec = NullTestSpec { null_type: "nullint16", not_null_type: "int16", rows: [
        NullTestRow { null_param: NullInt16 { int16: 31, valid: true }, not_null_param: 1, scan_null_val: NullInt16 { int16: 31, valid: true } },
        NullTestRow { null_param: NullInt16 { int16: -22, valid: false }, not_null_param: 1, scan_null_val: NullInt16 { int16: 0, valid: false } },
        NullTestRow { null_param: 22, not_null_param: 1, scan_null_val: NullInt16 { int16: 22, valid: true } },
        NullTestRow { null_param: NullInt16 { int16: 33, valid: true }, not_null_param: 1, scan_null_val: NullInt16 { int16: 33, valid: true } },
        NullTestRow { null_param: NullInt16 { int16: 222, valid: false }, not_null_param: 1, scan_null_val: NullInt16 { int16: 0, valid: false } },
        NullTestRow { null_param: 0, not_null_param: NullInt16 { int16: 31, valid: false }, scan_null_val: nil }
    ] }
    test_database(t, function(t: &testing::T, db: &DB) {
        null_test_run(t, spec, db)
    })
}

export function test_null_byte_param(t: &testing::T) {
    let spec = NullTestSpec { null_type: "nullbyte", not_null_type: "byte", rows: [
        NullTestRow { null_param: NullByte { byte: 31, valid: true }, not_null_param: 1, scan_null_val: NullByte { byte: 31, valid: true } },
        NullTestRow { null_param: NullByte { byte: 0, valid: false }, not_null_param: 1, scan_null_val: NullByte { byte: 0, valid: false } },
        NullTestRow { null_param: 22, not_null_param: 1, scan_null_val: NullByte { byte: 22, valid: true } },
        NullTestRow { null_param: NullByte { byte: 33, valid: true }, not_null_param: 1, scan_null_val: NullByte { byte: 33, valid: true } },
        NullTestRow { null_param: NullByte { byte: 222, valid: false }, not_null_param: 1, scan_null_val: NullByte { byte: 0, valid: false } },
        NullTestRow { null_param: 0, not_null_param: NullByte { byte: 31, valid: false }, scan_null_val: nil }
    ] }
    test_database(t, function(t: &testing::T, db: &DB) {
        null_test_run(t, spec, db)
    })
}

export function test_null_float64_param(t: &testing::T) {
    let spec = NullTestSpec { null_type: "nullfloat64", not_null_type: "float64", rows: [
        NullTestRow { null_param: NullFloat64 { float64: 31.2, valid: true }, not_null_param: 1, scan_null_val: NullFloat64 { float64: 31.2, valid: true } },
        NullTestRow { null_param: NullFloat64 { float64: 13.1, valid: false }, not_null_param: 1, scan_null_val: NullFloat64 { float64: 0, valid: false } },
        NullTestRow { null_param: -22.9, not_null_param: 1, scan_null_val: NullFloat64 { float64: -22.9, valid: true } },
        NullTestRow { null_param: NullFloat64 { float64: 33.81, valid: true }, not_null_param: 1, scan_null_val: NullFloat64 { float64: 33.81, valid: true } },
        NullTestRow { null_param: NullFloat64 { float64: 222, valid: false }, not_null_param: 1, scan_null_val: NullFloat64 { float64: 0, valid: false } },
        NullTestRow { null_param: 10, not_null_param: NullFloat64 { float64: 31.2, valid: false }, scan_null_val: nil }
    ] }
    test_database(t, function(t: &testing::T, db: &DB) {
        null_test_run(t, spec, db)
    })
}

export function test_null_bool_param(t: &testing::T) {
    let spec = NullTestSpec { null_type: "nullbool", not_null_type: "bool", rows: [
        NullTestRow { null_param: NullBool { bool: false, valid: true }, not_null_param: true, scan_null_val: NullBool { bool: false, valid: true } },
        NullTestRow { null_param: NullBool { bool: true, valid: false }, not_null_param: false, scan_null_val: NullBool { bool: false, valid: false } },
        NullTestRow { null_param: true, not_null_param: true, scan_null_val: NullBool { bool: true, valid: true } },
        NullTestRow { null_param: NullBool { bool: true, valid: true }, not_null_param: false, scan_null_val: NullBool { bool: true, valid: true } },
        NullTestRow { null_param: NullBool { bool: true, valid: false }, not_null_param: true, scan_null_val: NullBool { bool: false, valid: false } },
        NullTestRow { null_param: true, not_null_param: NullBool { bool: true, valid: false }, scan_null_val: nil }
    ] }
    test_database(t, function(t: &testing::T, db: &DB) {
        null_test_run(t, spec, db)
    })
}

export function test_null_time_param(t: &testing::T) {
    let t0 = time::Time {}
    let t1 = time::date(2000, 1, 1, 8, 9, 10, 11, time::utc)
    let t2 = time::date(2010, 1, 1, 8, 9, 10, 11, time::utc)
    let spec = NullTestSpec { null_type: "nulldatetime", not_null_type: "datetime", rows: [
        NullTestRow { null_param: NullTime { time: t1, valid: true }, not_null_param: t2, scan_null_val: NullTime { time: t1, valid: true } },
        NullTestRow { null_param: NullTime { time: t1, valid: false }, not_null_param: t2, scan_null_val: NullTime { time: t0, valid: false } },
        NullTestRow { null_param: t1, not_null_param: t2, scan_null_val: NullTime { time: t1, valid: true } },
        NullTestRow { null_param: NullTime { time: t1, valid: true }, not_null_param: t2, scan_null_val: NullTime { time: t1, valid: true } },
        NullTestRow { null_param: NullTime { time: t1, valid: false }, not_null_param: t2, scan_null_val: NullTime { time: t0, valid: false } },
        NullTestRow { null_param: t2, not_null_param: NullTime { time: t1, valid: false }, scan_null_val: nil }
    ] }
    test_database(t, function(t: &testing::T, db: &DB) {
        null_test_run(t, spec, db)
    })
}

export function test_null_uuid_param(t: &testing::T) {
    let u0 = uuid::UUID::zero()
    let u1 = uuid::must_parse("46cd2740-6081-4289-a659-03b61ebb92f7")
    let u2 = uuid::must_parse("46cd2740-6081-4289-a659-03b61ebb92f7")
    let spec = NullTestSpec { null_type: "nulluuid", not_null_type: "uuid", rows: [
        NullTestRow { null_param: Null<uuid::UUID> { v: u1, valid: true }, not_null_param: u2, scan_null_val: Null<uuid::UUID> { v: u1, valid: true } },
        NullTestRow { null_param: Null<uuid::UUID> { v: u1, valid: false }, not_null_param: u2, scan_null_val: Null<uuid::UUID> { v: u0, valid: false } },
        NullTestRow { null_param: u1, not_null_param: u2, scan_null_val: Null<uuid::UUID> { v: u1, valid: true } },
        NullTestRow { null_param: Null<uuid::UUID> { v: u1, valid: true }, not_null_param: u2, scan_null_val: Null<uuid::UUID> { v: u1, valid: true } },
        NullTestRow { null_param: Null<uuid::UUID> { v: u1, valid: false }, not_null_param: u2, scan_null_val: Null<uuid::UUID> { v: u0, valid: false } },
        NullTestRow { null_param: u2, not_null_param: Null<uuid::UUID> { v: u1, valid: false }, scan_null_val: nil }
    ] }
    test_database(t, function(t: &testing::T, db: &DB) {
        null_test_run(t, spec, db)
    })
}

function null_test_run(mutable t: &testing::T, spec: NullTestSpec, mutable db: &DB) {
    exec(t, db, fmt::sprintf("CREATE|t|id=int32,name=string,nullf=%s,notnullf=%s", spec.null_type, spec.not_null_type))
    exec(t, db, "INSERT|t|id=?,name=?,nullf=?,notnullf=?", 1, "alice", spec.rows[0].null_param, spec.rows[0].not_null_param)
    exec(t, db, "INSERT|t|id=?,name=?,nullf=?,notnullf=?", 2, "bob", spec.rows[1].null_param, spec.rows[1].not_null_param)
    let (mutable stmt, mutable err) = db.prepare("INSERT|t|id=?,name=?,nullf=?,notnullf=?")
    if err != nil {
        t.common.fatalf("prepare: %v", err)
    }
    defer stmt.close()
    {
        let (_, err) = stmt.exec(3, "chris", spec.rows[2].null_param, spec.rows[2].not_null_param)
        if err != nil {
            t.common.errorf("exec insert chris: %v", err)
        }
    }
    {
        let (_, err) = stmt.exec(4, "dave", spec.rows[3].null_param, spec.rows[3].not_null_param)
        if err != nil {
            t.common.errorf("exec insert dave: %v", err)
        }
    }
    {
        let (_, err) = stmt.exec(5, "eleanor", spec.rows[4].null_param, spec.rows[4].not_null_param)
        if err != nil {
            t.common.errorf("exec insert eleanor: %v", err)
        }
    }
    let row5 = spec.rows[5]
    {
        let (_, err) = stmt.exec(6, "bob", row5.null_param, row5.not_null_param)
        if err == nil {
            t.common.errorf("expected error inserting nil val with prepared statement Exec: NULL=%#v, NOT-NULL=%#v", row5.null_param, row5.not_null_param)
        }
    }
    (_, err) = db.exec("INSERT|t|id=?,name=?,nullf=?", 999, nil, nil)
    if err == nil {
    }
    let paramtype = reflect::type_of(spec.rows[0].null_param)
    let bind_val = reflect::new(paramtype).interface()
    {
        let mutable i = 0
        while i < 5 {
            let id = i + 1
            {
                let err = db.query_row("SELECT|t|nullf|id=?", id).scan(bind_val)
                if err != nil {
                    t.common.errorf("id=%d Scan: %v", id, err)
                }
            }
            let bind_val_deref = reflect::value_of(bind_val).elem().interface()
            if not reflect::deep_equal(bind_val_deref, spec.rows[i].scan_null_val) {
                t.common.errorf("id=%d got %#v, want %#v", id, bind_val_deref, spec.rows[i].scan_null_val)
            }
            i += 1
        }
    }
}

// golang.org/issue/4859
export function test_query_row_nil_scan_dest(t: &testing::T) {
    test_database(t, test_query_row_nil_scan_dest_inner)
}

function test_query_row_nil_scan_dest_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let name: &string = nil
    let err = db.query_row("SELECT|people|name|").scan(name)
    let want = "sql: Scan error on column index 0, name \"name\": destination pointer is nil"
    if err == nil or err.error() != want {
        t.common.errorf("error = %q; want %q", err.error(), want)
    }
}

export function test_issue4902(t: &testing::T) {
    test_database(t, test_issue4902_inner)
}

function test_issue4902_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let driver = assert_as<&FakeDriver>(db.driver())
    let opens0 = driver.open_count
    let mutable stmt: &Stmt = nil
    let mutable err: Error = nil
    {
        let mutable i = 0
        while i < 10 {
            (stmt, err) = db.prepare("SELECT|people|name|")
            if err != nil {
                t.common.fatal(err)
            }
            err = stmt.close()
            if err != nil {
                t.common.fatal(err)
            }
            i += 1
        }
    }
    let opens = driver.open_count - opens0
    if opens > 1 {
        t.common.errorf("opens = %d; want <= 1", opens)
        t.common.logf("db = %#v", db)
        t.common.logf("driver = %#v", driver)
        t.common.logf("stmt = %#v", stmt)
    }
}

// Issue 3857
// This used to deadlock.
export function test_simultaneous_queries(t: &testing::T) {
    test_database(t, test_simultaneous_queries_inner)
}

function test_simultaneous_queries_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let (mutable tx, mutable err) = db.begin()
    if err != nil {
        t.common.fatal(err)
    }
    defer tx.rollback()
    let mutable r1: &Rows = nil
    (r1, err) = tx.query("SELECT|people|name|")
    if err != nil {
        t.common.fatal(err)
    }
    defer r1.close()
    let mutable r2: &Rows = nil
    (r2, err) = tx.query("SELECT|people|name|")
    if err != nil {
        t.common.fatal(err)
    }
    defer r2.close()
}

export function test_max_idle_conns(t: &testing::T) {
    test_database(t, test_max_idle_conns_inner)
}

function test_max_idle_conns_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let (mutable tx, mutable err) = db.begin()
    if err != nil {
        t.common.fatal(err)
    }
    tx.commit()
    {
        let got = db.free_conn.length()
        if got != 1 {
            t.common.errorf("freeConns = %d; want 1", got)
        }
    }
    db.set_max_idle_conns(0)
    {
        let got = db.free_conn.length()
        if got != 0 {
            t.common.errorf("freeConns after set to zero = %d; want 0", got)
        }
    }
    (tx, err) = db.begin()
    if err != nil {
        t.common.fatal(err)
    }
    tx.commit()
    {
        let got = db.free_conn.length()
        if got != 0 {
            t.common.errorf("freeConns = %d; want 0", got)
        }
    }
}

export function test_max_open_conns(t: &testing::T) {
    test_database(t, test_max_open_conns_inner)
}

function test_max_open_conns_inner(mutable t: &testing::T, mutable db: &DB) {
    if testing::short() {
        t.common.skip("skipping in short mode")
    }
    defer set_hookpost_close_conn(nil)
    set_hookpost_close_conn(function(_: &FakeConn, err: Error) {
        if err != nil {
            t.common.errorf("Error closing fakeConn: %v", err)
        }
    })
    populate(t, db, "magicquery")
    let mutable driver = assert_as<&FakeDriver>(db.driver())
    db.clear_all_conns(t)
    driver.mu.lock()
    let opens0 = driver.open_count
    let closes0 = driver.close_count
    driver.mu.unlock()
    db.set_max_idle_conns(10)
    db.set_max_open_conns(10)
    let (mutable stmt, err) = db.prepare("SELECT|magicquery|op|op=?,millis=?")
    if err != nil {
        t.common.fatal(err)
    }
    const NQUERY = 50
    const SLEEP_MILLIS = 25
    const NBATCH = 2
    let mutable wg = sync::WaitGroup {}
    {
        let mutable batch = 0
        while batch < NBATCH {
            {
                let mutable i = 0
                while i < NQUERY {
                    wg.add(1)
                    concurrently { function() {
                        defer wg.done()
                        let mutable op: string = ""
                        {
                            let err = stmt.query_row("sleep", SLEEP_MILLIS).scan(&op)
                            if err != nil and err != err_no_rows {
                                t.common.error(err)
                            }
                        }
                    }() }
                    i += 1
                }
            }
            wg.wait()
            batch += 1
        }
    }
    {
        let g = db.num_free_conns()
        let w = 10
        if g != w {
            t.common.errorf("free conns = %d; want %d", g, w)
        }
    }
    {
        let n = db.num_deps()
        if n > 20 {
            t.common.errorf("number of dependencies = %d; expected <= 20", n)
            db.dump_deps(t)
        }
    }
    driver.mu.lock()
    let opens = driver.open_count - opens0
    let closes = driver.close_count - closes0
    driver.mu.unlock()
    if opens > 10 {
        t.common.logf("open calls = %d", opens)
        t.common.logf("close calls = %d", closes)
        t.common.errorf("db connections opened = %d; want <= 10", opens)
        db.dump_deps(t)
    }
    {
        let err = stmt.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let g = db.num_free_conns()
        let w = 10
        if g != w {
            t.common.errorf("free conns = %d; want %d", g, w)
        }
    }
    {
        let n = db.num_deps()
        if n > 10 {
            t.common.errorf("number of dependencies = %d; expected <= 10", n)
            db.dump_deps(t)
        }
    }
    db.set_max_open_conns(5)
    {
        let g = db.num_free_conns()
        let w = 5
        if g != w {
            t.common.errorf("free conns = %d; want %d", g, w)
        }
    }
    {
        let n = db.num_deps()
        if n > 5 {
            t.common.errorf("number of dependencies = %d; expected 0", n)
            db.dump_deps(t)
        }
    }
    db.set_max_open_conns(0)
    {
        let g = db.num_free_conns()
        let w = 5
        if g != w {
            t.common.errorf("free conns = %d; want %d", g, w)
        }
    }
    {
        let n = db.num_deps()
        if n > 5 {
            t.common.errorf("number of dependencies = %d; expected 0", n)
            db.dump_deps(t)
        }
    }
    db.clear_all_conns(t)
}

// Issue 9453: tests that SetMaxOpenConns can be lowered at runtime
// and affects the subsequent release of connections.
export function test_max_open_conns_on_busy(t: &testing::T) {
    test_database(t, test_max_open_conns_on_busy_inner)
}

function test_max_open_conns_on_busy_inner(mutable t: &testing::T, mutable db: &DB) {
    defer set_hookpost_close_conn(nil)
    set_hookpost_close_conn(function(_: &FakeConn, err: Error) {
        if err != nil {
            t.common.errorf("Error closing fakeConn: %v", err)
        }
    })
    populate(t, db, "magicquery")
    db.set_max_open_conns(3)
    let ctx = context::background()
    let (mutable conn0, mutable err) = db.conn_inner(ctx, CACHED_OR_NEW_CONN)
    if err != nil {
        t.common.fatalf("db open conn fail: %v", err)
    }
    let mutable conn1: &DriverConn = nil
    (conn1, err) = db.conn_inner(ctx, CACHED_OR_NEW_CONN)
    if err != nil {
        t.common.fatalf("db open conn fail: %v", err)
    }
    let mutable conn2: &DriverConn = nil
    (conn2, err) = db.conn_inner(ctx, CACHED_OR_NEW_CONN)
    if err != nil {
        t.common.fatalf("db open conn fail: %v", err)
    }
    {
        let g = db.num_open
        let w = 3
        if g != w {
            t.common.errorf("free conns = %d; want %d", g, w)
        }
    }
    db.set_max_open_conns(2)
    {
        let g = db.num_open
        let w = 3
        if g != w {
            t.common.errorf("free conns = %d; want %d", g, w)
        }
    }
    conn0.release_conn(nil)
    conn1.release_conn(nil)
    {
        let g = db.num_open
        let w = 2
        if g != w {
            t.common.errorf("free conns = %d; want %d", g, w)
        }
    }
    conn2.release_conn(nil)
    {
        let g = db.num_open
        let w = 2
        if g != w {
            t.common.errorf("free conns = %d; want %d", g, w)
        }
    }
}

// Issue 10886: tests that all connection attempts return when more than
// DB.maxOpen connections are in flight and the first DB.maxOpen fail.
export function test_pending_conns_after_err(t: &testing::T) {
    synctest::test(t, test_pending_conns_after_err_inner)
}

function test_pending_conns_after_err_inner(mutable t: &testing::T) {
    const MAX_OPEN = 2
    const TRY_OPEN = MAX_OPEN * 2 + 2
    let (mutable db, err) = open("test", FAKE_DB_NAME)
    if err != nil {
        t.common.fatalf("Open: %v", err)
    }
    defer close_db(t, db)
    defer function() {
        for (k, v) in db.last_put {
            t.common.logf("%p: %v", k, v)
        }
    }()
    db.set_max_open_conns(MAX_OPEN)
    db.set_max_idle_conns(0)
    let err_offline = errors::new("db offline")
    defer function() {
        set_hook_open_err(nil)
    }()
    let errs = Channel<Error>::new(TRY_OPEN)
    let mutable opening = sync::WaitGroup {}
    opening.add(TRY_OPEN)
    set_hook_open_err(function() -> Error {
        opening.wait()
        return err_offline
    })
    {
        let mutable i = 0
        while i < TRY_OPEN {
            concurrently { function() {
                opening.done()
                let (_, err) = db.exec("will never run")
                errs.send(err)
            }() }
            i += 1
        }
    }
    opening.wait()
    const TIMEOUT = 5 * time::SECOND
    let mutable to = time::new_timer(TIMEOUT)
    defer to.stop()
    {
        let mutable i = 0
        while i < TRY_OPEN {
            wait race {
                let err = errs.receive() => {
                    {
                        let got = err
                        let want = err_offline
                        if got != want {
                            t.common.errorf("unexpected err: got %v, want %v", got, want)
                        }
                    }
                }
                to.c.receive() => {
                    t.common.fatalf("orphaned connection request(s), still waiting after %v", TIMEOUT)
                }
            }
            i += 1
        }
    }
    let mutable tick = time::new_ticker(3 * time::MILLISECOND)
    defer tick.stop()
    loop {
        wait race {
            tick.c.receive() => {
                db.mu.lock()
                if db.num_open == 0 {
                    db.mu.unlock()
                    return
                }
                db.mu.unlock()
            }
            to.c.receive() => {
                return
            }
        }
    }
}

export function test_single_open_conn(t: &testing::T) {
    test_database(t, test_single_open_conn_inner)
}

function test_single_open_conn_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    db.set_max_open_conns(1)
    let (mutable rows, mutable err) = db.query("SELECT|people|name|")
    if err != nil {
        t.common.fatal(err)
    }
    {
        err = rows.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
    (rows, err) = db.query("SELECT|people|name|")
    if err != nil {
        t.common.fatal(err)
    }
    {
        err = rows.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
}

export function test_stats(t: &testing::T) {
    test_database(t, test_stats_inner)
}

function test_stats_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let mutable stats = db.stats()
    {
        let got = stats.open_connections
        if got != 1 {
            t.common.errorf("stats.OpenConnections = %d; want 1", got)
        }
    }
    let (mutable tx, err) = db.begin()
    if err != nil {
        t.common.fatal(err)
    }
    tx.commit()
    close_db(t, db)
    stats = db.stats()
    {
        let got = stats.open_connections
        if got != 0 {
            t.common.errorf("stats.OpenConnections = %d; want 0", got)
        }
    }
}

export function test_conn_max_lifetime(t: &testing::T) {
    test_database(t, test_conn_max_lifetime_inner)
}

function test_conn_max_lifetime_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "magicquery")
    let mutable driver = assert_as<&FakeDriver>(db.driver())
    db.clear_all_conns(t)
    driver.mu.lock()
    let opens0 = driver.open_count
    let closes0 = driver.close_count
    driver.mu.unlock()
    db.set_max_idle_conns(10)
    db.set_max_open_conns(10)
    let (mutable tx, mutable err) = db.begin()
    if err != nil {
        t.common.fatal(err)
    }
    synctest::sleep(1 * time::SECOND)
    let mutable tx2: &Tx = nil
    (tx2, err) = db.begin()
    if err != nil {
        t.common.fatal(err)
    }
    tx.commit()
    tx2.commit()
    driver.mu.lock()
    let mutable opens = driver.open_count - opens0
    let mutable closes = driver.close_count - closes0
    driver.mu.unlock()
    if opens != 2 {
        t.common.errorf("opens = %d; want 2", opens)
    }
    if closes != 0 {
        t.common.errorf("closes = %d; want 0", closes)
    }
    {
        let g = db.num_free_conns()
        let w = 2
        if g != w {
            t.common.errorf("free conns = %d; want %d", g, w)
        }
    }
    synctest::sleep(10 * time::SECOND)
    db.set_conn_max_lifetime(10 * time::SECOND)
    (tx, err) = db.begin()
    if err != nil {
        t.common.fatal(err)
    }
    (tx2, err) = db.begin()
    if err != nil {
        t.common.fatal(err)
    }
    tx.commit()
    tx2.commit()
    synctest::wait()
    driver.mu.lock()
    opens = driver.open_count - opens0
    closes = driver.close_count - closes0
    driver.mu.unlock()
    if opens != 3 {
        t.common.errorf("opens = %d; want 3", opens)
    }
    if closes != 1 {
        t.common.errorf("closes = %d; want 1", closes)
    }
    {
        let s = db.stats()
        if s.max_lifetime_closed != 1 {
            t.common.errorf("MaxLifetimeClosed = %d; want 1 %#v", s.max_lifetime_closed, s)
        }
    }
}

// golang.org/issue/5323
export function test_stmt_close_deps(t: &testing::T) {
    test_database(t, test_stmt_close_deps_inner)
}

function test_stmt_close_deps_inner(mutable t: &testing::T, mutable db: &DB) {
    if testing::short() {
        t.common.skip("skipping in short mode")
    }
    defer set_hookpost_close_conn(nil)
    set_hookpost_close_conn(function(_: &FakeConn, err: Error) {
        if err != nil {
            t.common.errorf("Error closing fakeConn: %v", err)
        }
    })
    populate(t, db, "magicquery")
    let mutable driver = assert_as<&FakeDriver>(db.driver())
    driver.mu.lock()
    let opens0 = driver.open_count
    let closes0 = driver.close_count
    driver.mu.unlock()
    let open_delta0 = opens0 - closes0
    let (mutable stmt, err) = db.prepare("SELECT|magicquery|op|op=?,millis=?")
    if err != nil {
        t.common.fatal(err)
    }
    const NQUERY = 50
    const SLEEP_MILLIS = 25
    const NBATCH = 2
    let mutable wg = sync::WaitGroup {}
    {
        let mutable batch = 0
        while batch < NBATCH {
            {
                let mutable i = 0
                while i < NQUERY {
                    wg.add(1)
                    concurrently { function() {
                        defer wg.done()
                        let mutable op: string = ""
                        {
                            let err = stmt.query_row("sleep", SLEEP_MILLIS).scan(&op)
                            if err != nil and err != err_no_rows {
                                t.common.error(err)
                            }
                        }
                    }() }
                    i += 1
                }
            }
            wg.wait()
            batch += 1
        }
    }
    {
        let g = db.num_free_conns()
        let w = 2
        if g != w {
            t.common.errorf("free conns = %d; want %d", g, w)
        }
    }
    {
        let n = db.num_deps()
        if n > 4 {
            t.common.errorf("number of dependencies = %d; expected <= 4", n)
            db.dump_deps(t)
        }
    }
    driver.mu.lock()
    let opens = driver.open_count - opens0
    let closes = driver.close_count - closes0
    let open_delta = driver.open_count - driver.close_count - open_delta0
    driver.mu.unlock()
    if open_delta > 2 {
        t.common.logf("open calls = %d", opens)
        t.common.logf("close calls = %d", closes)
        t.common.logf("open delta = %d", open_delta)
        t.common.errorf("db connections opened = %d; want <= 2", open_delta)
        db.dump_deps(t)
    }
    synctest::wait()
    if stmt.css.length() > NQUERY {
        t.common.errorf("len(stmt.css) = %d; want <= %d", stmt.css.length(), NQUERY)
    }
    {
        let err = stmt.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let g = db.num_free_conns()
        let w = 2
        if g != w {
            t.common.errorf("free conns = %d; want %d", g, w)
        }
    }
    {
        let n = db.num_deps()
        if n > 2 {
            t.common.errorf("number of dependencies = %d; expected <= 2", n)
            db.dump_deps(t)
        }
    }
    db.clear_all_conns(t)
}

// golang.org/issue/5046
export function test_close_conn_before_stmts(t: &testing::T) {
    test_database(t, test_close_conn_before_stmts_inner)
}

function test_close_conn_before_stmts_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    defer set_hookpost_close_conn(nil)
    set_hookpost_close_conn(function(_: &FakeConn, err: Error) {
        if err != nil {
            t.common.errorf("Error closing fakeConn: %v; from %s", err, stack())
            db.dump_deps(t)
            t.common.errorf("DB = %#v", db)
        }
    })
    let (mutable stmt, mutable err) = db.prepare("SELECT|people|name|")
    if err != nil {
        t.common.fatal(err)
    }
    if db.free_conn.length() != 1 {
        t.common.fatalf("expected 1 freeConn; got %d", db.free_conn.length())
    }
    let dc = db.free_conn[0]
    if dc.closed {
        t.common.errorf("conn shouldn't be closed")
    }
    {
        let n = dc.open_stmt.length()
        if n != 1 {
            t.common.errorf("driverConn num openStmt = %d; want 1", n)
        }
    }
    err = db.close()
    if err != nil {
        t.common.errorf("db Close = %v", err)
    }
    if not dc.closed {
        t.common.errorf("after db.Close, driverConn should be closed")
    }
    {
        let n = dc.open_stmt.length()
        if n != 0 {
            t.common.errorf("driverConn num openStmt = %d; want 0", n)
        }
    }
    err = stmt.close()
    if err != nil {
        t.common.errorf("Stmt close = %v", err)
    }
    if not dc.closed {
        t.common.errorf("conn should be closed")
    }
    if dc.ci != nil {
        t.common.errorf("after Stmt Close, driverConn's Conn interface should be nil")
    }
}

// golang.org/issue/5283: don't release the Rows' connection in Close
// before calling Stmt.Close.
export function test_rows_close_order(t: &testing::T) {
    test_database(t, test_rows_close_order_inner)
}

function test_rows_close_order_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    db.set_max_idle_conns(0)
    set_strict_fake_conn_close(t)
    defer set_strict_fake_conn_close(nil)
    let (mutable rows, mutable err) = db.query("SELECT|people|age,name|")
    if err != nil {
        t.common.fatal(err)
    }
    err = rows.close()
    if err != nil {
        t.common.fatal(err)
    }
}

export function test_rows_implicit_close(t: &testing::T) {
    test_database(t, test_rows_implicit_close_inner)
}

function test_rows_implicit_close_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let (mutable rows, err) = db.query("SELECT|people|age,name|")
    if err != nil {
        t.common.fatal(err)
    }
    let want = 2
    let fail = errors::new("fail")
    let mutable r = get_rows_cursor(rows)
    (r.err_pos, r.err) = (want, fail)
    let mutable got = 0
    while rows.next() {
        got += 1
    }
    if got != want {
        t.common.errorf("got %d rows, want %d", got, want)
    }
    {
        let err = rows.err()
        if err != fail {
            t.common.errorf("got error %v, want %v", err, fail)
        }
    }
    if not r.closed {
        t.common.errorf("r.closed is false, want true")
    }
}

export function test_rows_close_error(t: &testing::T) {
    test_database(t, test_rows_close_error_inner)
}

function test_rows_close_error_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let (mutable rows, mutable err) = db.query("SELECT|people|age,name|")
    if err != nil {
        t.common.fatalf("Query: %v", err)
    }
    struct Row {
        age: integer,
        name: string,
    }
    let mutable got = []
    let mutable rc = get_rows_cursor(rows)
    rc.close_err = errors::new("rowsCursor: failed to close")
    while rows.next() {
        let mutable r = Row {}
        err = rows.scan(&r.age, &r.name)
        if err != nil {
            t.common.fatalf("Scan: %v", err)
        }
        got = got.appending(r)
    }
    err = rows.err()
    if err != rc.close_err {
        t.common.fatalf("unexpected err: got %v, want %v", err, rc.close_err)
    }
}

export function test_stmt_close_order(t: &testing::T) {
    test_database(t, test_stmt_close_order_inner)
}

function test_stmt_close_order_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    db.set_max_idle_conns(0)
    set_strict_fake_conn_close(t)
    defer set_strict_fake_conn_close(nil)
    let (_, err) = db.query("SELECT|non_existent|name|")
    if err == nil {
        t.common.fatal("Querying non-existent table should fail")
    }
}

// Test cases where there's more than maxBadConnRetries bad connections in the
// pool (issue 8834)
export function test_many_err_bad_conn(t: &testing::T) {
    synctest::test(t, test_many_err_bad_conn_inner)
}

function test_many_err_bad_conn_inner(mutable t: &testing::T) {
    let many_err_bad_conn_setup = function(first: [(&DB) -> unit]...) -> &DB {
        let mutable db = new_test_db(t, "people")
        for f in first {
            f(db)
        }
        let nconn = MAX_BAD_CONN_RETRIES + 1
        db.set_max_idle_conns(nconn)
        db.set_max_open_conns(nconn)
        function() {
            {
                let mutable i = 0
                while i < nconn {
                    let (mutable rows, err) = db.query("SELECT|people|age,name|")
                    if err != nil {
                        t.common.fatal(err)
                    }
                    defer rows.close()
                    i += 1
                }
            }
        }()
        db.mu.lock()
        defer db.mu.unlock()
        if db.num_open != nconn {
            t.common.fatalf("unexpected numOpen %d (was expecting %d)", db.num_open, nconn)
        } else if db.free_conn.length() != nconn {
            t.common.fatalf("unexpected len(db.freeConn) %d (was expecting %d)", db.free_conn.length(), nconn)
        }
        for conn in db.free_conn {
            conn.mutex.lock()
            get_fake_conn(conn.ci).sticky_bad = true
            conn.mutex.unlock()
        }
        return db
    }
    let mutable db = many_err_bad_conn_setup()
    defer close_db(t, db)
    let (mutable rows, mutable err) = db.query("SELECT|people|age,name|")
    if err != nil {
        t.common.fatal(err)
    }
    {
        err = rows.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
    db = many_err_bad_conn_setup()
    defer close_db(t, db)
    (_, err) = db.exec("INSERT|people|name=Julia,age=19")
    if err != nil {
        t.common.fatal(err)
    }
    db = many_err_bad_conn_setup()
    defer close_db(t, db)
    let mutable tx: &Tx = nil
    (tx, err) = db.begin()
    if err != nil {
        t.common.fatal(err)
    }
    {
        err = tx.rollback()
        if err != nil {
            t.common.fatal(err)
        }
    }
    db = many_err_bad_conn_setup()
    defer close_db(t, db)
    let mutable stmt: &Stmt = nil
    (stmt, err) = db.prepare("SELECT|people|age,name|")
    if err != nil {
        t.common.fatal(err)
    }
    {
        err = stmt.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
    db = many_err_bad_conn_setup(function(mutable db: &DB) {
        (stmt, err) = db.prepare("INSERT|people|name=Julia,age=19")
        if err != nil {
            t.common.fatal(err)
        }
    })
    defer close_db(t, db)
    (_, err) = stmt.exec()
    if err != nil {
        t.common.fatal(err)
    }
    {
        err = stmt.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
    db = many_err_bad_conn_setup(function(mutable db: &DB) {
        (stmt, err) = db.prepare("SELECT|people|age,name|")
        if err != nil {
            t.common.fatal(err)
        }
    })
    defer close_db(t, db)
    (rows, err) = stmt.query()
    if err != nil {
        t.common.fatal(err)
    }
    {
        err = rows.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        err = stmt.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
    db = many_err_bad_conn_setup()
    defer close_db(t, db)
    let ctx = t.common.context()
    let mutable conn: &Conn = nil
    (conn, err) = db.conn(ctx)
    if err != nil {
        t.common.fatal(err)
    }
    get_fake_conn(conn.dc.ci).skip_dirty_session = true
    err = conn.close()
    if err != nil {
        t.common.fatal(err)
    }
    db = many_err_bad_conn_setup()
    defer close_db(t, db)
    err = db.ping_context(ctx)
    if err != nil {
        t.common.fatal(err)
    }
}

// Issue 34775: Ensure that a Tx cannot commit after a rollback.
export function test_tx_cannot_commit_after_rollback(t: &testing::T) {
    test_database(t, test_tx_cannot_commit_after_rollback_inner)
}

function test_tx_cannot_commit_after_rollback_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "tx_status")
    let mutable tx_status: string = ""
    let mutable err = db.query_row("SELECT|tx_status|tx_status|").scan(&tx_status)
    if err != nil {
        t.common.fatal(err)
    }
    {
        let g = tx_status
        let w = "autocommit"
        if g != w {
            t.common.fatalf("tx_status=%q, wanted %q", g, w)
        }
    }
    let (ctx, cancel) = context::with_cancel(context::background())
    defer cancel()
    let mutable tx: &Tx = nil
    (tx, err) = db.begin_tx(ctx, nil)
    if err != nil {
        t.common.fatal(err)
    }
    (assert_as<&FakeTx>(tx.txi)).c.skip_dirty_session = true
    defer tx.rollback()
    err = tx.query_row("SELECT|tx_status|tx_status|").scan(&tx_status)
    if err != nil {
        t.common.fatal(err)
    }
    {
        let g = tx_status
        let w = "transaction"
        if g != w {
            t.common.fatalf("tx_status=%q, wanted %q", g, w)
        }
    }
    let send_query = Channel<struct {}>::new()
    bypass_rows_await_done = true
    hook_tx_grab_conn = function() {
        cancel()
        send_query.receive()
    }
    rollback_hook = function() {
        send_query.close()
    }
    defer function() {
        hook_tx_grab_conn = nil
        rollback_hook = nil
        bypass_rows_await_done = false
    }()
    err = tx.query_row("SELECT|tx_status|tx_status|").scan(&tx_status)
    if err != nil {
        t.common.fatal(err)
    }
    {
        let g = tx_status
        let w = "transaction"
        if g != w {
            t.common.fatalf("tx_status=%q, wanted %q", g, w)
        }
    }
}

// Issue 40985 transaction statement deadlock while context cancel.
export function test_tx_stmt_deadlock(t: &testing::T) {
    test_database(t, test_tx_stmt_deadlock_inner)
}

function test_tx_stmt_deadlock_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let (ctx, cancel) = context::with_cancel(context::background())
    defer cancel()
    let (mutable tx, mutable err) = db.begin_tx(ctx, nil)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable stmt: &Stmt = nil
    (stmt, err) = tx.prepare("SELECT|people|name,age|age=?")
    if err != nil {
        t.common.fatal(err)
    }
    cancel()
    {
        let mutable i = 0
        while i < 1e3 {
            (_, err) = stmt.query(1)
            if err != nil {
                break
            }
            i += 1
        }
    }
    _ = tx.rollback()
}

function synctest_subtest(mutable t: &testing::T, name: string, f: (&testing::T) -> unit) {
    t.run(name, function(t: &testing::T) {
        synctest::test(t, f)
    })
}

// Issue32530 encounters an issue where a connection may
// expire right after it comes out of a used connection pool
// even when a new connection is requested.
export function test_conn_expires_fresh_out_of_pool(t: &testing::T) {
    let exec_cases: [struct { expired: boolean, bad_reset: boolean }] = [struct { expired: boolean, bad_reset: boolean } { expired: false, bad_reset: false }, struct { expired: boolean, bad_reset: boolean } { expired: true, bad_reset: false }, struct { expired: boolean, bad_reset: boolean } { expired: false, bad_reset: true }]
    for ec in exec_cases {
        let name = fmt::sprintf("expired=%t,badReset=%t", ec.expired, ec.bad_reset)
        synctest_subtest(t, name, function(mutable t: &testing::T) {
            let ctx = t.common.context()
            let mutable db = new_test_db(t, "magicquery")
            db.set_max_open_conns(1)
            db.clear_all_conns(t)
            db.set_max_idle_conns(1)
            db.set_conn_max_lifetime(10 * time::SECOND)
            let (conn, err) = db.conn_inner(ctx, ALWAYS_NEW_CONN)
            if err != nil {
                t.common.fatal(err)
            }
            let after_put_conn = Channel<struct {}>::new()
            concurrently { function() {
                defer after_put_conn.close()
                let (conn, err) = db.conn_inner(ctx, ALWAYS_NEW_CONN)
                if err == nil {
                    db.put_conn(conn, err, false)
                } else {
                    t.common.errorf("db.conn: %v", err)
                }
            }() }
            synctest::wait()
            if t.common.failed() {
                return
            }
            synctest::sleep(11 * time::SECOND)
            get_fake_conn(conn.ci).sticky_bad = ec.bad_reset
            db.put_conn(conn, err, true)
            after_put_conn.receive()
        })
    }
}

// test_issue20575 ensures the Rows from query does not block
// closing a transaction. Ensure Rows is closed while closing a transaction.
export function test_issue20575(t: &testing::T) {
    test_database(t, test_issue20575_inner)
}

function test_issue20575_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let (mutable tx, mutable err) = db.begin()
    if err != nil {
        t.common.fatal(err)
    }
    let (ctx, cancel) = context::with_timeout(context::background(), 3 * time::SECOND)
    defer cancel()
    (_, err) = tx.query_context(ctx, "SELECT|people|age,name|")
    if err != nil {
        t.common.fatal(err)
    }
    err = tx.rollback()
    if err != nil {
        t.common.fatal(err)
    }
    wait race {
        _ => {
        }
        ctx.done().receive() => {
            t.common.fatal("timeout: failed to rollback query without closing rows:", ctx.err())
        }
    }
}

// test_issue20622 tests closing the transaction before rows is closed, requires
// the race detector to fail.
export function test_issue20622(t: &testing::T) {
    test_database(t, test_issue20622_inner)
}

function test_issue20622_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let (ctx, cancel) = context::with_cancel(context::background())
    defer cancel()
    let (mutable tx, mutable err) = db.begin_tx(ctx, nil)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable rows: &Rows = nil
    (rows, err) = tx.query("SELECT|people|age,name|")
    if err != nil {
        t.common.fatal(err)
    }
    let mutable count = 0
    while rows.next() {
        count += 1
        let mutable age: integer = 0
        let mutable name: string = ""
        {
            let err = rows.scan(&age, &name)
            if err != nil {
                t.common.fatal("scan failed", err)
            }
        }
        if count == 1 {
            cancel()
        }
        time::sleep(100 * time::MILLISECOND)
    }
    rows.close()
    tx.commit()
}

// golang.org/issue/5718
export function test_err_bad_conn_reconnect(t: &testing::T) {
    test_database(t, test_err_bad_conn_reconnect_inner)
}

function test_err_bad_conn_reconnect_inner(mutable t: &testing::T, mutable db: &DB) {
    exec(t, db, "CREATE|t1|name=string,age=int32,dead=bool")
    let simulate_bad_conn = function(name: string, mutable hook: &() -> boolean, op: () -> Error) {
        let mutable broken = false
        let mutable retried = false
        let mutable num_open = db.num_open
        *hook = function() -> boolean {
            if not broken {
                broken = true
                return true
            }
            retried = true
            return false
        }
        {
            let err = op()
            if err != nil {
                t.common.errorf(name + ": %v", err)
                return
            }
        }
        if not broken or not retried {
            t.common.error(name + ": Failed to simulate broken connection")
        }
        *hook = nil
        if num_open != db.num_open {
            t.common.errorf(name + ": leaked %d connection(s)!", db.num_open - num_open)
            num_open = db.num_open
        }
    }
    let db_exec = function() -> Error {
        let (_, err) = db.exec("INSERT|t1|name=?,age=?,dead=?", "Gordon", 3, true)
        return err
    }
    simulate_bad_conn("db.Exec prepare", &hook_prepare_bad_conn, db_exec)
    simulate_bad_conn("db.Exec exec", &hook_exec_bad_conn, db_exec)
    let db_query = function() -> Error {
        let (mutable rows, mutable err) = db.query("SELECT|t1|age,name|")
        if err == nil {
            err = rows.close()
        }
        return err
    }
    simulate_bad_conn("db.Query prepare", &hook_prepare_bad_conn, db_query)
    simulate_bad_conn("db.Query query", &hook_query_bad_conn, db_query)
    simulate_bad_conn("db.Prepare", &hook_prepare_bad_conn, function() -> Error {
        let (mutable stmt, err) = db.prepare("INSERT|t1|name=?,age=?,dead=?")
        if err != nil {
            return err
        }
        stmt.close()
        return nil
    })
    let force_prepare = function(mutable stmt: &Stmt) {
        stmt.css = nil
    }
    let (mutable stmt1, mutable err) = db.prepare("INSERT|t1|name=?,age=?,dead=?")
    if err != nil {
        t.common.fatalf("prepare: %v", err)
    }
    defer stmt1.close()
    force_prepare(stmt1)
    let stmt_exec = function() -> Error {
        let (_, err) = stmt1.exec("Gopher", 3, false)
        return err
    }
    simulate_bad_conn("stmt.Exec prepare", &hook_prepare_bad_conn, stmt_exec)
    simulate_bad_conn("stmt.Exec exec", &hook_exec_bad_conn, stmt_exec)
    let mutable stmt2: &Stmt = nil
    (stmt2, err) = db.prepare("SELECT|t1|age,name|")
    if err != nil {
        t.common.fatalf("prepare: %v", err)
    }
    defer stmt2.close()
    force_prepare(stmt2)
    let stmt_query = function() -> Error {
        let (mutable rows, mutable err) = stmt2.query()
        if err == nil {
            err = rows.close()
        }
        return err
    }
    simulate_bad_conn("stmt.Query prepare", &hook_prepare_bad_conn, stmt_query)
    simulate_bad_conn("stmt.Query exec", &hook_query_bad_conn, stmt_query)
}

// golang.org/issue/11264
export function test_tx_end_bad_conn(t: &testing::T) {
    test_database(t, test_tx_end_bad_conn_inner)
}

function test_tx_end_bad_conn_inner(mutable t: &testing::T, mutable db: &DB) {
    db.set_max_idle_conns(0)
    exec(t, db, "CREATE|t1|name=string,age=int32,dead=bool")
    db.set_max_idle_conns(1)
    let simulate_bad_conn = function(name: string, mutable hook: &() -> boolean, op: () -> Error) {
        let mutable broken = false
        let num_open = db.num_open
        *hook = function() -> boolean {
            if not broken {
                broken = true
            }
            return broken
        }
        {
            let err = op()
            if not errors::is(err, driver::err_bad_conn) {
                t.common.errorf(name + ": %v", err)
                return
            }
        }
        if not broken {
            t.common.error(name + ": Failed to simulate broken connection")
        }
        *hook = nil
        if num_open != db.num_open {
            t.common.errorf(name + ": leaked %d connection(s)!", db.num_open - num_open)
        }
    }
    let db_exec = function(end_tx: (&Tx) -> Error) -> () -> Error {
        return function() -> Error {
            let (mutable tx, mutable err) = db.begin()
            if err != nil {
                return err
            }
            (_, err) = tx.exec("INSERT|t1|name=?,age=?,dead=?", "Gordon", 3, true)
            if err != nil {
                return err
            }
            return end_tx(tx)
        }
    }
    simulate_bad_conn("db.Tx.Exec commit", &hook_commit_bad_conn, db_exec(&Tx::commit))
    simulate_bad_conn("db.Tx.Exec rollback", &hook_rollback_bad_conn, db_exec(&Tx::rollback))
    let db_query = function(end_tx: (&Tx) -> Error) -> () -> Error {
        return function() -> Error {
            let (mutable tx, mutable err) = db.begin()
            if err != nil {
                return err
            }
            let mutable rows: &Rows = nil
            (rows, err) = tx.query("SELECT|t1|age,name|")
            if err == nil {
                err = rows.close()
            } else {
                return err
            }
            return end_tx(tx)
        }
    }
    simulate_bad_conn("db.Tx.Query commit", &hook_commit_bad_conn, db_query(&Tx::commit))
    simulate_bad_conn("db.Tx.Query rollback", &hook_rollback_bad_conn, db_query(&Tx::rollback))
}

interface ConcurrentTest {
    function init(t: testing::TB, db: &DB)
    function finish(t: testing::TB)
    function test(t: testing::TB) -> Error
}

struct ConcurrentDBQueryTest {
    db: &DB,
}

function (mutable c: &ConcurrentDBQueryTest).init(t: testing::TB, db: &DB) {
    c.db = db
}

function (mutable c: &ConcurrentDBQueryTest).finish(t: testing::TB) {
    c.db = nil
}

function (mutable c: &ConcurrentDBQueryTest).test(t: testing::TB) -> Error {
    let (mutable rows, err) = c.db.query("SELECT|people|name|")
    if err != nil {
        t.error(err)
        return err
    }
    let mutable name: string = ""
    while rows.next() {
        rows.scan(&name)
    }
    rows.close()
    return nil
}

struct ConcurrentDBExecTest {
    db: &DB,
}

function (mutable c: &ConcurrentDBExecTest).init(t: testing::TB, db: &DB) {
    c.db = db
}

function (mutable c: &ConcurrentDBExecTest).finish(t: testing::TB) {
    c.db = nil
}

function (mutable c: &ConcurrentDBExecTest).test(t: testing::TB) -> Error {
    let (_, err) = c.db.exec("NOSERT|people|name=Chris,age=?,photo=CPHOTO,bdate=?", 3, chris_birthday)
    if err != nil {
        t.error(err)
        return err
    }
    return nil
}

struct ConcurrentStmtQueryTest {
    db: &DB,
    stmt: &Stmt,
}

function (mutable c: &ConcurrentStmtQueryTest).init(t: testing::TB, mutable db: &DB) {
    c.db = db
    let mutable err: Error = nil
    (c.stmt, err) = db.prepare("SELECT|people|name|")
    if err != nil {
        t.fatal(err)
    }
}

function (mutable c: &ConcurrentStmtQueryTest).finish(t: testing::TB) {
    if c.stmt != nil {
        c.stmt.close()
        c.stmt = nil
    }
    c.db = nil
}

function (mutable c: &ConcurrentStmtQueryTest).test(t: testing::TB) -> Error {
    let (mutable rows, err) = c.stmt.query()
    if err != nil {
        t.errorf("error on query:  %v", err)
        return err
    }
    let mutable name: string = ""
    while rows.next() {
        rows.scan(&name)
    }
    rows.close()
    return nil
}

struct ConcurrentStmtExecTest {
    db: &DB,
    stmt: &Stmt,
}

function (mutable c: &ConcurrentStmtExecTest).init(t: testing::TB, mutable db: &DB) {
    c.db = db
    let mutable err: Error = nil
    (c.stmt, err) = db.prepare("NOSERT|people|name=Chris,age=?,photo=CPHOTO,bdate=?")
    if err != nil {
        t.fatal(err)
    }
}

function (mutable c: &ConcurrentStmtExecTest).finish(t: testing::TB) {
    if c.stmt != nil {
        c.stmt.close()
        c.stmt = nil
    }
    c.db = nil
}

function (mutable c: &ConcurrentStmtExecTest).test(t: testing::TB) -> Error {
    let (_, err) = c.stmt.exec(3, chris_birthday)
    if err != nil {
        t.errorf("error on exec:  %v", err)
        return err
    }
    return nil
}

struct ConcurrentTxQueryTest {
    db: &DB,
    tx: &Tx,
}

function (mutable c: &ConcurrentTxQueryTest).init(t: testing::TB, db: &DB) {
    c.db = db
    let mutable err: Error = nil
    (c.tx, err) = c.db.begin()
    if err != nil {
        t.fatal(err)
    }
}

function (mutable c: &ConcurrentTxQueryTest).finish(t: testing::TB) {
    if c.tx != nil {
        c.tx.rollback()
        c.tx = nil
    }
    c.db = nil
}

function (mutable c: &ConcurrentTxQueryTest).test(t: testing::TB) -> Error {
    let (mutable rows, err) = c.db.query("SELECT|people|name|")
    if err != nil {
        t.error(err)
        return err
    }
    let mutable name: string = ""
    while rows.next() {
        rows.scan(&name)
    }
    rows.close()
    return nil
}

struct ConcurrentTxExecTest {
    db: &DB,
    tx: &Tx,
}

function (mutable c: &ConcurrentTxExecTest).init(t: testing::TB, db: &DB) {
    c.db = db
    let mutable err: Error = nil
    (c.tx, err) = c.db.begin()
    if err != nil {
        t.fatal(err)
    }
}

function (mutable c: &ConcurrentTxExecTest).finish(t: testing::TB) {
    if c.tx != nil {
        c.tx.rollback()
        c.tx = nil
    }
    c.db = nil
}

function (mutable c: &ConcurrentTxExecTest).test(t: testing::TB) -> Error {
    let (_, err) = c.tx.exec("NOSERT|people|name=Chris,age=?,photo=CPHOTO,bdate=?", 3, chris_birthday)
    if err != nil {
        t.error(err)
        return err
    }
    return nil
}

struct ConcurrentTxStmtQueryTest {
    db: &DB,
    tx: &Tx,
    stmt: &Stmt,
}

function (mutable c: &ConcurrentTxStmtQueryTest).init(t: testing::TB, db: &DB) {
    c.db = db
    let mutable err: Error = nil
    (c.tx, err) = c.db.begin()
    if err != nil {
        t.fatal(err)
    }
    (c.stmt, err) = c.tx.prepare("SELECT|people|name|")
    if err != nil {
        t.fatal(err)
    }
}

function (mutable c: &ConcurrentTxStmtQueryTest).finish(t: testing::TB) {
    if c.stmt != nil {
        c.stmt.close()
        c.stmt = nil
    }
    if c.tx != nil {
        c.tx.rollback()
        c.tx = nil
    }
    c.db = nil
}

function (mutable c: &ConcurrentTxStmtQueryTest).test(t: testing::TB) -> Error {
    let (mutable rows, err) = c.stmt.query()
    if err != nil {
        t.errorf("error on query:  %v", err)
        return err
    }
    let mutable name: string = ""
    while rows.next() {
        rows.scan(&name)
    }
    rows.close()
    return nil
}

struct ConcurrentTxStmtExecTest {
    db: &DB,
    tx: &Tx,
    stmt: &Stmt,
}

function (mutable c: &ConcurrentTxStmtExecTest).init(t: testing::TB, db: &DB) {
    c.db = db
    let mutable err: Error = nil
    (c.tx, err) = c.db.begin()
    if err != nil {
        t.fatal(err)
    }
    (c.stmt, err) = c.tx.prepare("NOSERT|people|name=Chris,age=?,photo=CPHOTO,bdate=?")
    if err != nil {
        t.fatal(err)
    }
}

function (mutable c: &ConcurrentTxStmtExecTest).finish(t: testing::TB) {
    if c.stmt != nil {
        c.stmt.close()
        c.stmt = nil
    }
    if c.tx != nil {
        c.tx.rollback()
        c.tx = nil
    }
    c.db = nil
}

function (mutable c: &ConcurrentTxStmtExecTest).test(t: testing::TB) -> Error {
    let (_, err) = c.stmt.exec(3, chris_birthday)
    if err != nil {
        t.errorf("error on exec:  %v", err)
        return err
    }
    return nil
}

struct ConcurrentRandomTest {
    tests: [ConcurrentTest],
}

function (mutable c: &ConcurrentRandomTest).init(t: testing::TB, db: &DB) {
    c.tests = [
        &ConcurrentDBQueryTest {}, &ConcurrentDBExecTest {}, &ConcurrentStmtQueryTest {},
        &ConcurrentStmtExecTest {}, &ConcurrentTxQueryTest {}, &ConcurrentTxExecTest {},
        &ConcurrentTxStmtQueryTest {}, &ConcurrentTxStmtExecTest {}
    ]
    for ct in c.tests {
        ct.init(t, db)
    }
}

function (c: &ConcurrentRandomTest).finish(t: testing::TB) {
    for ct in c.tests {
        ct.finish(t)
    }
}

function (c: &ConcurrentRandomTest).test(t: testing::TB) -> Error {
    let ct = c.tests[rand::intn(c.tests.length())]
    return ct.test(t)
}

function do_concurrent_test(t: testing::TB, ct: ConcurrentTest) {
    let mutable max_procs = 1
    let mutable num_reqs = 500
    if testing::short() {
        (max_procs, num_reqs) = (4, 50)
    }
    defer runtime::gomaxprocs(runtime::gomaxprocs(max_procs))
    let db = new_test_db(t, "people")
    defer close_db(t, db)
    ct.init(t, db)
    defer ct.finish(t)
    let mutable wg = sync::WaitGroup {}
    wg.add(num_reqs)
    let reqs = Channel<boolean>::new()
    defer reqs.close()
    {
        let mutable i = 0
        while i < max_procs * 2 {
            concurrently { function() {
                for _ in reqs {
                    let err = ct.test(t)
                    if err != nil {
                        wg.done()
                        continue
                    }
                    wg.done()
                }
            }() }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < num_reqs {
            reqs.send(true)
            i += 1
        }
    }
    wg.wait()
}

export function test_issue6081(t: &testing::T) {
    test_database(t, test_issue6081_inner)
}

function test_issue6081_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let mutable drv = assert_as<&FakeDriver>(db.driver())
    drv.mu.lock()
    let opens0 = drv.open_count
    let closes0 = drv.close_count
    drv.mu.unlock()
    let (mutable stmt, err) = db.prepare("SELECT|people|name|")
    if err != nil {
        t.common.fatal(err)
    }
    set_rows_close_hook(function(rows: &Rows, mutable err: &Error) {
        *err = driver::err_bad_conn
    })
    defer set_rows_close_hook(nil)
    {
        let mutable i = 0
        while i < 10 {
            let (mutable rows, err) = stmt.query()
            if err != nil {
                t.common.fatal(err)
            }
            rows.close()
            i += 1
        }
    }
    {
        let n = stmt.css.length()
        if n > 1 {
            t.common.errorf("len(css slice) = %d; want <= 1", n)
        }
    }
    stmt.close()
    {
        let n = stmt.css.length()
        if n != 0 {
            t.common.errorf("len(css slice) after Close = %d; want 0", n)
        }
    }
    drv.mu.lock()
    let opens = drv.open_count - opens0
    let closes = drv.close_count - closes0
    drv.mu.unlock()
    if opens < 9 {
        t.common.errorf("opens = %d; want >= 9", opens)
    }
    if closes < 9 {
        t.common.errorf("closes = %d; want >= 9", closes)
    }
}

// test_issue18429 attempts to stress rolling back the transaction from a
// context cancel while simultaneously calling Tx.Rollback. Rolling back from a
// context happens concurrently so tx.rollback and tx.Commit must guard against
// double entry.
// In the test, a context is canceled while the query is in process so
// the internal rollback will run concurrently with the explicitly called
// Tx.Rollback.
// The addition of calling rows.Next also tests
// Issue 21117.
export function test_issue18429(t: &testing::T) {
    test_database(t, test_issue18429_inner)
}

function test_issue18429_inner(t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let ctx = context::background()
    let sem = Channel<boolean>::new(20)
    let mutable wg = sync::WaitGroup {}
    const MILLI_WAIT = 30
    {
        let mutable i = 0
        while i < 100 {
            sem.send(true)
            wg.add(1)
            concurrently { function() {
                defer function() {
                    sem.receive()
                    wg.done()
                }()
                let qwait = ((rand::intn(MILLI_WAIT) as time::Duration) * time::MILLISECOND).string()
                let (ctx, cancel) = context::with_timeout(ctx, (rand::intn(MILLI_WAIT) as time::Duration) * time::MILLISECOND)
                defer cancel()
                let (mutable tx, err) = db.begin_tx(ctx, nil)
                if err != nil {
                    return
                }
                let (mutable rows, _) = tx.query_context(ctx, "WAIT|" + qwait + "|SELECT|people|name|")
                if rows != nil {
                    let mutable name: string = ""
                    while rows.next() {
                        rows.scan(&name)
                    }
                    rows.close()
                }
                tx.rollback()
            }() }
            i += 1
        }
    }
    wg.wait()
}

// test_issue20160 attempts to test a short context life on a stmt Query.
export function test_issue20160(t: &testing::T) {
    test_database(t, test_issue20160_inner)
}

function test_issue20160_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let ctx = context::background()
    let sem = Channel<boolean>::new(20)
    let mutable wg = sync::WaitGroup {}
    const MILLI_WAIT = 30
    let (mutable stmt, err) = db.prepare_context(ctx, "SELECT|people|name|")
    if err != nil {
        t.common.fatal(err)
    }
    defer stmt.close()
    {
        let mutable i = 0
        while i < 100 {
            sem.send(true)
            wg.add(1)
            concurrently { function() {
                defer function() {
                    sem.receive()
                    wg.done()
                }()
                let (ctx, cancel) = context::with_timeout(ctx, (rand::intn(MILLI_WAIT) as time::Duration) * time::MILLISECOND)
                defer cancel()
                let (mutable rows, _) = stmt.query_context(ctx)
                if rows != nil {
                    rows.close()
                }
            }() }
            i += 1
        }
    }
    wg.wait()
}

// test_issue18719 closes the context right before use. The sql.driverConn
// will nil out the ci on close in a lock, but if another process uses it right after
// it will panic with on the nil ref.
// See https://golang.org/cl/35550 .
export function test_issue18719(t: &testing::T) {
    test_database(t, test_issue18719_inner, "BeginTx" as RequireFeature)
}

function test_issue18719_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let (ctx, cancel) = context::with_cancel(context::background())
    defer cancel()
    let (mutable tx, mutable err) = db.begin_tx(ctx, nil)
    if err != nil {
        t.common.fatal(err)
    }
    hook_tx_grab_conn = function() {
        cancel()
        synctest::wait()
        if not tx.is_done() {
            t.common.errorf("tx is not done")
        }
    }
    defer function() {
        hook_tx_grab_conn = nil
    }()
    (_, err) = tx.query_context(ctx, "SELECT|people|name|")
    if err != nil {
        t.common.fatalf("expected error %v but got %v", nil, err)
    }
    cancel()
}

export function test_issue20647(t: &testing::T) {
    test_database(t, test_issue20647_inner)
}

function test_issue20647_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let ctx = t.common.context()
    let (mutable conn, mutable err) = db.conn(ctx)
    if err != nil {
        t.common.fatal(err)
    }
    get_fake_conn(conn.dc.ci).skip_dirty_session = true
    defer conn.close()
    let mutable stmt: &Stmt = nil
    (stmt, err) = conn.prepare_context(ctx, "SELECT|people|name|")
    if err != nil {
        t.common.fatal(err)
    }
    defer stmt.close()
    let mutable rows1: &Rows = nil
    (rows1, err) = stmt.query_context(ctx)
    if err != nil {
        t.common.fatal("rows1", err)
    }
    defer rows1.close()
    let mutable rows2: &Rows = nil
    (rows2, err) = stmt.query_context(ctx)
    if err != nil {
        t.common.fatal("rows2", err)
    }
    defer rows2.close()
    if rows1.dc != rows2.dc {
        t.common.fatal("stmt prepared on Conn does not use same connection")
    }
}

export function test_concurrency(t: &testing::T) {
    let list: [struct { name: string, ct: ConcurrentTest }] = [
        struct { name: string, ct: ConcurrentTest } { name: "Query", ct: &ConcurrentDBQueryTest {} },
        struct { name: string, ct: ConcurrentTest } { name: "Exec", ct: &ConcurrentDBExecTest {} },
        struct { name: string, ct: ConcurrentTest } { name: "StmtQuery", ct: &ConcurrentStmtQueryTest {} },
        struct { name: string, ct: ConcurrentTest } { name: "StmtExec", ct: &ConcurrentStmtExecTest {} },
        struct { name: string, ct: ConcurrentTest } { name: "TxQuery", ct: &ConcurrentTxQueryTest {} },
        struct { name: string, ct: ConcurrentTest } { name: "TxExec", ct: &ConcurrentTxExecTest {} },
        struct { name: string, ct: ConcurrentTest } { name: "TxStmtQuery", ct: &ConcurrentTxStmtQueryTest {} },
        struct { name: string, ct: ConcurrentTest } { name: "TxStmtExec", ct: &ConcurrentTxStmtExecTest {} },
        struct { name: string, ct: ConcurrentTest } { name: "Random", ct: &ConcurrentRandomTest {} }
    ]
    for item in list {
        synctest_subtest(t, item.name, function(t: &testing::T) {
            do_concurrent_test(t, item.ct)
        })
    }
}

export function test_connection_leak(t: &testing::T) {
    test_database(t, test_connection_leak_inner)
}

function test_connection_leak_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let mutable rows = ([&Rows])::with_length(DEFAULT_MAX_IDLE_CONNS)
    db.set_max_open_conns(rows.length() + 1)
    for ii in 0..<rows.length() {
        let (mutable r, err) = db.query("SELECT|people|name|")
        if err != nil {
            t.common.fatal(err)
        }
        r.next()
        {
            let err = r.err()
            if err != nil {
                t.common.fatal(err)
            }
        }
        rows[ii] = r
    }
    let mutable drv = assert_as<&FakeDriver>(db.driver())
    drv.wait_ch = Channel<struct {}>::new(1)
    drv.waiting_ch = Channel<struct {}>::new(1)
    let mutable wg = sync::WaitGroup {}
    wg.add(1)
    concurrently { function() {
        let (mutable r, err) = db.query("SELECT|people|name|")
        if err != nil {
            t.common.error(err)
            return
        }
        r.close()
        wg.done()
    }() }
    drv.waiting_ch.receive()
    for v in rows {
        v.close()
    }
    drv.wait_ch.send(struct {})
    wg.wait()
}

export function test_stats_max_idle_closed_zero(t: &testing::T) {
    test_database(t, test_stats_max_idle_closed_zero_inner)
}

function test_stats_max_idle_closed_zero_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    db.set_max_open_conns(1)
    db.set_max_idle_conns(1)
    db.set_conn_max_lifetime(0)
    let pre_max_idle_closed = db.stats().max_idle_closed
    {
        let mutable i = 0
        while i < 10 {
            let (mutable rows, err) = db.query("SELECT|people|name|")
            if err != nil {
                t.common.fatal(err)
            }
            rows.close()
            i += 1
        }
    }
    let st = db.stats()
    let max_idle_closed = st.max_idle_closed - pre_max_idle_closed
    t.common.logf("MaxIdleClosed: %d", max_idle_closed)
    if max_idle_closed != 0 {
        t.common.fatal("expected 0 max idle closed conns, got: ", max_idle_closed)
    }
}

export function test_stats_max_idle_closed_ten(t: &testing::T) {
    test_database(t, test_stats_max_idle_closed_ten_inner)
}

function test_stats_max_idle_closed_ten_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    db.set_max_open_conns(1)
    db.set_max_idle_conns(0)
    db.set_conn_max_lifetime(0)
    let pre_max_idle_closed = db.stats().max_idle_closed
    {
        let mutable i = 0
        while i < 10 {
            let (mutable rows, err) = db.query("SELECT|people|name|")
            if err != nil {
                t.common.fatal(err)
            }
            rows.close()
            i += 1
        }
    }
    let st = db.stats()
    let max_idle_closed = st.max_idle_closed - pre_max_idle_closed
    t.common.logf("MaxIdleClosed: %d", max_idle_closed)
    if max_idle_closed != 10 {
        t.common.fatal("expected 0 max idle closed conns, got: ", max_idle_closed)
    }
}

// test_use_conns uses count concurrent connections with 1 nanosecond apart.
function test_use_conns(mutable t: &testing::T, count: integer, mutable db: &DB) {
    let mutable conns = ([&Conn])::with_length(count)
    let ctx = context::background()
    for i in 0..<conns.length() {
        time::sleep(1 * time::NANOSECOND)
        let (c, err) = db.conn(ctx)
        if err != nil {
            t.common.error(err)
        }
        conns[i] = c
    }
    {
        let mutable i = conns.length() - 1
        while i >= 0 {
            time::sleep(1 * time::NANOSECOND)
            {
                let err = conns[i].close()
                if err != nil {
                    t.common.error(err)
                }
            }
            i -= 1
        }
    }
}

export function test_max_idle_time(t: &testing::T) {
    let used_conns = 5
    let reused_conns = 2
    let list: [struct { want_max_idle_time: time::Duration, want_max_lifetime: time::Duration, want_next_check: time::Duration, want_idle_closed: int64, want_max_idle_closed: int64, time_offset: time::Duration, second_time_offset: time::Duration }] = [struct { want_max_idle_time: time::Duration, want_max_lifetime: time::Duration, want_next_check: time::Duration, want_idle_closed: int64, want_max_idle_closed: int64, time_offset: time::Duration, second_time_offset: time::Duration } {
        want_max_idle_time: time::MILLISECOND,
        want_max_lifetime: 0,
        want_next_check: time::MILLISECOND - time::NANOSECOND,
        want_idle_closed: (used_conns - reused_conns) as int64,
        want_max_idle_closed: (used_conns - reused_conns) as int64,
        time_offset: 10 * time::MILLISECOND,
        second_time_offset: 0,
    }, struct { want_max_idle_time: time::Duration, want_max_lifetime: time::Duration, want_next_check: time::Duration, want_idle_closed: int64, want_max_idle_closed: int64, time_offset: time::Duration, second_time_offset: time::Duration } {
        want_max_idle_time: time::MILLISECOND,
        want_max_lifetime: 10 * time::MILLISECOND + 100 * time::NANOSECOND + 3 * time::NANOSECOND,
        want_next_check: time::NANOSECOND,
        want_idle_closed: (used_conns - reused_conns + 1) as int64,
        want_max_idle_closed: (used_conns - reused_conns) as int64,
        time_offset: 10 * time::MILLISECOND,
        second_time_offset: 100 * time::NANOSECOND,
    }, struct { want_max_idle_time: time::Duration, want_max_lifetime: time::Duration, want_next_check: time::Duration, want_idle_closed: int64, want_max_idle_closed: int64, time_offset: time::Duration, second_time_offset: time::Duration } {
        want_max_idle_time: time::HOUR,
        want_max_lifetime: 0,
        want_next_check: time::SECOND,
        want_idle_closed: 0,
        want_max_idle_closed: 0,
        time_offset: 10 * time::MILLISECOND,
        second_time_offset: 0,
    }]
    for item in list {
        synctest_subtest(t, fmt::sprintf("%v", item.want_max_idle_time), function(mutable t: &testing::T) {
            let start_time = time::now()
            let mutable db = new_test_db(t, "people")
            defer close_db(t, db)
            db.set_max_open_conns(used_conns)
            db.set_max_idle_conns(used_conns)
            db.set_conn_max_idle_time(item.want_max_idle_time)
            db.set_conn_max_lifetime(item.want_max_lifetime)
            let pre_max_idle_closed = db.stats().max_idle_time_closed
            test_use_conns(t, used_conns, db)
            time::sleep(time::until(start_time.add(item.time_offset)))
            test_use_conns(t, reused_conns, db)
            time::sleep(item.second_time_offset)
            db.mu.lock()
            let (nc, closing) = db.connection_cleaner_run_locked(time::SECOND)
            if nc != item.want_next_check {
                t.common.errorf("got %v; want %v next check duration", nc, item.want_next_check)
            }
            let mutable last = time::Time {}
            for c in db.free_conn {
                if last.after(c.returned_at) {
                    t.common.error("freeConn is not ordered by returnedAt")
                    break
                }
                last = c.returned_at
            }
            db.mu.unlock()
            for c in closing {
                c.close()
            }
            {
                let g = closing.length() as int64
                let w = item.want_idle_closed
                if g != w {
                    t.common.errorf("got: %d; want %d closed conns", g, w)
                }
            }
            let st = db.stats()
            let max_idle_closed = st.max_idle_time_closed - pre_max_idle_closed
            {
                let g = max_idle_closed
                let w = item.want_max_idle_closed
                if g != w {
                    t.common.errorf("got: %d; want %d max idle closed conns", g, w)
                }
            }
        })
    }
}

struct NvcDriver {
    fake_driver: FakeDriver,
    skip_named_value_check: boolean,
}

function (self_recv: &NvcDriver).get_db(name: string) -> &FakeDB {
    return self_recv.fake_driver.get_db(name)
}

export function (mutable d: &NvcDriver).open(dsn: string) -> (driver::Conn, Error) {
    let (c, err) = d.fake_driver.open(dsn)
    let mutable fc = get_fake_conn(c)
    fc.db.allow_any = true
    return (&NvcConn { fake_conn: fc, skip_named_value_check: d.skip_named_value_check }, err)
}

struct NvcConn {
    fake_conn: &FakeConn,
    skip_named_value_check: boolean,
}

export function (self_recv: NvcConn).begin() -> (driver::Tx, Error) {
    return self_recv.fake_conn.begin()
}

export function (self_recv: NvcConn).close() -> Error {
    return self_recv.fake_conn.close()
}

export function (self_recv: NvcConn).exec(query: string, args: [driver::Value]) -> (driver::Result, Error) {
    return self_recv.fake_conn.exec(query, args)
}

export function (self_recv: NvcConn).exec_context(ctx: context::Context, query: string, args: [driver::NamedValue]) -> (driver::Result, Error) {
    return self_recv.fake_conn.exec_context(ctx, query, args)
}

export function (self_recv: NvcConn).is_valid() -> boolean {
    return self_recv.fake_conn.is_valid()
}

export function (self_recv: NvcConn).prepare(query: string) -> (driver::Stmt, Error) {
    return self_recv.fake_conn.prepare(query)
}

export function (self_recv: NvcConn).prepare_context(ctx: context::Context, query: string) -> (driver::Stmt, Error) {
    return self_recv.fake_conn.prepare_context(ctx, query)
}

export function (self_recv: NvcConn).query(query: string, args: [driver::Value]) -> (driver::Rows, Error) {
    return self_recv.fake_conn.query(query, args)
}

export function (self_recv: NvcConn).query_context(ctx: context::Context, query: string, args: [driver::NamedValue]) -> (driver::Rows, Error) {
    return self_recv.fake_conn.query_context(ctx, query, args)
}

export function (self_recv: NvcConn).reset_session(ctx: context::Context) -> Error {
    return self_recv.fake_conn.reset_session(ctx)
}

function (self_recv: NvcConn).get_fake_conn() -> &FakeConn {
    return self_recv.fake_conn.get_fake_conn()
}

function (self_recv: NvcConn).incr_stat(v: &integer) {
    self_recv.fake_conn.incr_stat(v)
}

function (self_recv: NvcConn).is_bad() -> boolean {
    return self_recv.fake_conn.is_bad()
}

function (self_recv: NvcConn).is_dirty_and_mark() -> boolean {
    return self_recv.fake_conn.is_dirty_and_mark()
}

function (self_recv: NvcConn).prepare_create(stmt: &FakeStmt, parts: [string]) -> (&FakeStmt, Error) {
    return self_recv.fake_conn.prepare_create(stmt, parts)
}

function (self_recv: NvcConn).prepare_insert(ctx: context::Context, stmt: &FakeStmt, parts: [string]) -> (&FakeStmt, Error) {
    return self_recv.fake_conn.prepare_insert(ctx, stmt, parts)
}

function (self_recv: NvcConn).prepare_select(stmt: &FakeStmt, parts: [string]) -> (&FakeStmt, Error) {
    return self_recv.fake_conn.prepare_select(stmt, parts)
}

function (self_recv: NvcConn).touch_mem() {
    self_recv.fake_conn.touch_mem()
}

struct DecimalInt {
    value: integer,
}

struct DoNotInclude {}

export function (c: &NvcConn).check_named_value(mutable nv: &driver::NamedValue) -> Error {
    if c.skip_named_value_check {
        return driver::err_skip
    }
    when nv.value is {
        _ => {
            return driver::err_skip
        }
        Out as v => {
            when v.dest is {
                _ => {
                    return errors::new("unknown NameValueCheck OUTPUT type")
                }
                &string as ov => {
                    *ov = "from-server"
                    nv.value = "OUT:*string"
                }
            }
            return nil
        }
        DecimalInt | [int64] => {
            return nil
        }
        DoNotInclude => {
            return driver::err_remove_argument
        }
    }
}

export function test_named_value_checker(t: &testing::T) {
    synctest::test(t, test_named_value_checker_inner)
}

function test_named_value_checker_inner(mutable t: &testing::T) {
    register("NamedValueCheck", &NvcDriver {})
    let (mutable db, mutable err) = open("NamedValueCheck", "")
    if err != nil {
        t.common.fatal(err)
    }
    defer db.close()
    let ctx = t.common.context()
    (_, err) = db.exec_context(ctx, "WIPE")
    if err != nil {
        t.common.fatal("exec wipe", err)
    }
    (_, err) = db.exec_context(ctx, "CREATE|keys|dec1=any,str1=string,out1=string,array1=any")
    if err != nil {
        t.common.fatal("exec create", err)
    }
    let mutable o1 = ""
    (_, err) = db.exec_context(ctx, "INSERT|keys|dec1=?A,str1=?,out1=?O1,array1=?", named("A", DecimalInt { value: 123 }), "hello", named("O1", Out { dest: &o1 }), [42, 128, 707], DoNotInclude {})
    if err != nil {
        t.common.fatal("exec insert", err)
    }
    let mutable str1: string = ""
    let mutable dec1 = DecimalInt {}
    let mutable arr1: [int64] = nil
    err = db.query_row_context(ctx, "SELECT|keys|dec1,str1,array1|").scan(&dec1, &str1, &arr1)
    if err != nil {
        t.common.fatal("select", err)
    }
    let list: [struct { got: any, want: any }] = [struct { got: any, want: any } { got: o1, want: "from-server" }, struct { got: any, want: any } { got: dec1, want: DecimalInt { value: 123 } }, struct { got: any, want: any } { got: str1, want: "hello" }, struct { got: any, want: any } { got: arr1, want: [42, 128, 707] }]
    for (index, item) in list {
        if not reflect::deep_equal(item.got, item.want) {
            t.common.errorf("got %#v wanted %#v for index %d", item.got, item.want, index)
        }
    }
}

export function test_named_value_checker_skip(t: &testing::T) {
    synctest::test(t, test_named_value_checker_skip_inner)
}

function test_named_value_checker_skip_inner(mutable t: &testing::T) {
    register("NamedValueCheckSkip", &NvcDriver { skip_named_value_check: true })
    let (mutable db, mutable err) = open("NamedValueCheckSkip", "")
    if err != nil {
        t.common.fatal(err)
    }
    defer db.close()
    let ctx = t.common.context()
    (_, err) = db.exec_context(ctx, "WIPE")
    if err != nil {
        t.common.fatal("exec wipe", err)
    }
    (_, err) = db.exec_context(ctx, "CREATE|keys|dec1=any")
    if err != nil {
        t.common.fatal("exec create", err)
    }
    (_, err) = db.exec_context(ctx, "INSERT|keys|dec1=?A", named("A", DecimalInt { value: 123 }))
    if err == nil {
        t.common.fatalf("expected error with bad argument, got %v", err)
    }
}

export function test_open_connector(t: &testing::T) {
    synctest::test(t, test_open_connector_inner)
}

function test_open_connector_inner(mutable t: &testing::T) {
    register("testctx", &FakeDriverCtx {})
    let (mutable db, err) = open("testctx", "people")
    if err != nil {
        t.common.fatal(err)
    }
    defer db.close()
    let (c, ok) = try_as<&FakeConnector>(db.connector)
    if not ok {
        t.common.fatal("not using *fakeConnector")
    }
    {
        let err = db.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
    if not c.closed {
        t.common.fatal("connector is not closed")
    }
}

struct CtxOnlyDriver {
    fake_driver: FakeDriver,
}

function (self_recv: &CtxOnlyDriver).get_db(name: string) -> &FakeDB {
    return self_recv.fake_driver.get_db(name)
}

export function (mutable d: &CtxOnlyDriver).open(dsn: string) -> (driver::Conn, Error) {
    let (conn, err) = d.fake_driver.open(dsn)
    if err != nil {
        return (nil, err)
    }
    return (&CtxOnlyConn { fc: get_fake_conn(conn) }, nil)
}

struct CtxOnlyConn {
    fc: &FakeConn,
    query_ctx_called: boolean,
    exec_ctx_called: boolean,
}

export function (mutable c: &CtxOnlyConn).begin() -> (driver::Tx, Error) {
    return c.fc.begin()
}

export function (mutable c: &CtxOnlyConn).close() -> Error {
    return c.fc.close()
}

// CtxOnlyConn.prepare is still part of the Conn interface, so while it isn't used
// must be defined for compatibility.
export function (c: &CtxOnlyConn).prepare(q: string) -> (driver::Stmt, Error) {
    panic("not used")
}

export function (mutable c: &CtxOnlyConn).prepare_context(ctx: context::Context, q: string) -> (driver::Stmt, Error) {
    return c.fc.prepare_context(ctx, q)
}

export function (mutable c: &CtxOnlyConn).query_context(ctx: context::Context, q: string, args: [driver::NamedValue]) -> (driver::Rows, Error) {
    c.query_ctx_called = true
    return c.fc.query_context(ctx, q, args)
}

export function (mutable c: &CtxOnlyConn).exec_context(ctx: context::Context, q: string, args: [driver::NamedValue]) -> (driver::Result, Error) {
    c.exec_ctx_called = true
    return c.fc.exec_context(ctx, q, args)
}

// test_query_exec_context_only ensures drivers only need to implement QueryContext
// and ExecContext methods.
export function test_query_exec_context_only(t: &testing::T) {
    synctest::test(t, test_query_exec_context_only_inner)
}

function test_query_exec_context_only_inner(mutable t: &testing::T) {
    let conn_type: driver::Conn = &CtxOnlyConn {}
    {
        let (_, ok) = try_as<driver::Execer>(conn_type)
        if ok {
            t.common.fatalf("%T must not implement driver.Execer", conn_type)
        }
    }
    {
        let (_, ok) = try_as<driver::Queryer>(conn_type)
        if ok {
            t.common.fatalf("%T must not implement driver.Queryer", conn_type)
        }
    }
    register("ContextOnly", &CtxOnlyDriver {})
    let (mutable db, mutable err) = open("ContextOnly", "")
    if err != nil {
        t.common.fatal(err)
    }
    defer db.close()
    let ctx = t.common.context()
    let mutable conn: &Conn = nil
    (conn, err) = db.conn(ctx)
    if err != nil {
        t.common.fatal("db.Conn", err)
    }
    defer conn.close()
    let mutable coc = assert_as<&CtxOnlyConn>(conn.dc.ci)
    coc.fc.skip_dirty_session = true
    (_, err) = conn.exec_context(ctx, "WIPE")
    if err != nil {
        t.common.fatal("exec wipe", err)
    }
    (_, err) = conn.exec_context(ctx, "CREATE|keys|v1=string")
    if err != nil {
        t.common.fatal("exec create", err)
    }
    let expected_value = "value1"
    (_, err) = conn.exec_context(ctx, "INSERT|keys|v1=?", expected_value)
    if err != nil {
        t.common.fatal("exec insert", err)
    }
    let mutable rows: &Rows = nil
    (rows, err) = conn.query_context(ctx, "SELECT|keys|v1|")
    if err != nil {
        t.common.fatal("query select", err)
    }
    let mutable v1 = ""
    while rows.next() {
        err = rows.scan(&v1)
        if err != nil {
            t.common.fatal("rows scan", err)
        }
    }
    rows.close()
    if v1 != expected_value {
        t.common.fatalf("expected %q, got %q", expected_value, v1)
    }
    if not coc.exec_ctx_called {
        t.common.error("ExecContext not called")
    }
    if not coc.query_ctx_called {
        t.common.error("QueryContext not called")
    }
}

struct AlwaysErrScanner {}

let err_test_scan_wrap = errors::new("errTestScanWrap")

export function (AlwaysErrScanner).scan(_: any) -> Error {
    return err_test_scan_wrap
}

// Issue 38099: Ensure that Rows.Scan properly wraps underlying errors.
export function test_rows_scan_properly_wraps_errors(t: &testing::T) {
    test_database(t, test_rows_scan_properly_wraps_errors_inner)
}

function test_rows_scan_properly_wraps_errors_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let (mutable rows, mutable err) = db.query("SELECT|people|age|")
    if err != nil {
        t.common.fatalf("Query: %v", err)
    }
    let mutable res = AlwaysErrScanner {}
    while rows.next() {
        err = rows.scan(&res)
        if err == nil {
            t.common.fatal("expecting back an error")
        }
        if not errors::is(err, err_test_scan_wrap) {
            t.common.fatalf("errors.Is mismatch\n%v\nWant: %v", err, err_test_scan_wrap)
        }
        if not strings::contains(err.error(), err_test_scan_wrap.error()) {
            t.common.fatalf("Error %v does not contain %v", err, err_test_scan_wrap)
        }
    }
}

struct AlwaysErrValuer {}

// err_empty is returned when an empty value is found
let err_empty = errors::new("empty value")

export function (v: AlwaysErrValuer).value() -> (driver::Value, Error) {
    return (nil, err_empty)
}

// Issue 64707: Ensure that Stmt.Exec and Stmt.Query properly wraps underlying errors.
export function test_driver_args_wraps_errors(t: &testing::T) {
    synctest_subtest(t, "exec", function(mutable t: &testing::T) {
        let mutable db = new_test_db(t, "people")
        defer close_db(t, db)
        let (_, err) = db.exec("INSERT|keys|dec1=?", AlwaysErrValuer {})
        if err == nil {
            t.common.fatal("expecting back an error")
        }
        if not errors::is(err, err_empty) {
            t.common.fatalf("errors.Is mismatch\n%v\nWant: %v", err, err_empty)
        }
        if not strings::contains(err.error(), err_empty.error()) {
            t.common.fatalf("Error %v does not contain %v", err, err_empty)
        }
    })
    synctest_subtest(t, "query", function(mutable t: &testing::T) {
        let mutable db = new_test_db(t, "people")
        defer close_db(t, db)
        let (_, err) = db.query("INSERT|keys|dec1=?", AlwaysErrValuer {})
        if err == nil {
            t.common.fatal("expecting back an error")
        }
        if not errors::is(err, err_empty) {
            t.common.fatalf("errors.Is mismatch\n%v\nWant: %v", err, err_empty)
        }
        if not strings::contains(err.error(), err_empty.error()) {
            t.common.fatalf("Error %v does not contain %v", err, err_empty)
        }
    })
}

export function test_context_cancel_during_raw_bytes_scan(t: &testing::T) {
    for mode in ["nocancel", "top", "bottom", "go"] {
        synctest_subtest(t, mode, function(t: &testing::T) {
            test_context_cancel_during_raw_bytes_scan_inner(t, mode)
        })
    }
}

// From go.dev/issue/60304
function test_context_cancel_during_raw_bytes_scan_inner(mutable t: &testing::T, mode: string) {
    let mutable db = new_test_db(t, "people")
    defer close_db(t, db)
    let (ctx, cancel) = context::with_cancel(context::background())
    defer cancel()
    let (mutable r, mutable err) = db.query_context(ctx, "SELECT|people|name|")
    if err != nil {
        t.common.fatal(err)
    }
    let mutable num_rows = 0
    let mutable sink: byte = 0
    while r.next() {
        if mode == "top" and num_rows == 2 {
            cancel()
            synctest::wait()
        }
        num_rows += 1
        let mutable s: RawBytes = nil
        err = r.scan(&s)
        if num_rows == 3 and err == context::canceled {
            if r.closemu_scan_hold {
                t.common.errorf("expected closemu NOT to be held")
            }
            break
        }
        if not r.closemu_scan_hold {
            t.common.errorf("expected closemu to be held")
        }
        if err != nil {
            t.common.fatal(err)
        }
        t.common.logf("read %q", s)
        if mode == "bottom" and num_rows == 2 {
            cancel()
            synctest::wait()
        }
        if mode == "go" and num_rows == 2 {
            concurrently { cancel() }
        }
        for b in s {
            sink += b
        }
        (_, _) = r.columns()
    }
    if r.closemu_scan_hold {
        t.common.errorf("closemu held; should not be")
    }
    when num_rows is {
        0 | 1 => {
            t.common.errorf("got %d rows; want 2+", num_rows)
        }
        2 => {
            {
                let err = r.err()
                if err != context::canceled {
                    t.common.errorf("unexpected error: %v (%T)", err, err)
                }
            }
        }
        _ => {
        }
    }
    {
        let err = r.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
}

export function test_context_cancel_between_next_and_err(t: &testing::T) {
    test_database(t, test_context_cancel_between_next_and_err_inner)
}

function test_context_cancel_between_next_and_err_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let (ctx, cancel) = context::with_cancel(context::background())
    defer cancel()
    let (mutable r, err) = db.query_context(ctx, "SELECT|people|name|")
    if err != nil {
        t.common.fatal(err)
    }
    while r.next() {
    }
    cancel()
    synctest::wait()
    {
        let err = r.err()
        if err != nil {
            t.common.fatal(err)
        }
    }
}

struct TestScanner {
    scanf: (any) -> Error,
}

export function (ts: TestScanner).scan(src: any) -> Error {
    return ts.scanf(src)
}

export function test_context_cancel_during_scan(t: &testing::T) {
    test_database(t, test_context_cancel_during_scan_inner)
}

function test_context_cancel_during_scan_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let (ctx, cancel) = context::with_cancel(context::background())
    defer cancel()
    let scan_start = Channel<any>::new()
    let scan_end = Channel<Error>::new()
    let scanner = &TestScanner { scanf: function(src: any) -> Error {
        scan_start.send(src)
        return scan_end.receive()
    } }
    let want = "Alice" as [byte]
    let (mutable r, err) = db.query_context(ctx, "SELECT|people|name|name=?", want as string)
    if err != nil {
        t.common.fatal(err)
    }
    if not r.next() {
        t.common.fatalf("r.Next() = false, want true")
    }
    concurrently { function() {
        r.scan(scanner)
    }() }
    let got = scan_start.receive()
    defer scan_end.close()
    let (got_bytes, ok) = try_as<[byte]>(got)
    if not ok {
        t.common.fatalf("r.Scan returned %T, want []byte", got)
    }
    if not bytes::equal(got_bytes, want) {
        t.common.fatalf("before cancel: r.Scan returned %q, want %q", got_bytes, want)
    }
    cancel()
    synctest::wait()
    if not bytes::equal(got_bytes, want) {
        t.common.fatalf("after cancel: r.Scan result is now %q, want %q", got_bytes, want)
    }
}

export function test_nil_error_after_close(t: &testing::T) {
    test_database(t, test_nil_error_after_close_inner)
}

function test_nil_error_after_close_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let (ctx, cancel) = context::with_cancel(context::background())
    defer cancel()
    let (mutable r, err) = db.query_context(ctx, "SELECT|people|name|")
    if err != nil {
        t.common.fatal(err)
    }
    {
        let err = r.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
    synctest::wait()
    {
        let err = r.err()
        if err != nil {
            t.common.fatal(err)
        }
    }
}

// Issue #65201.
// If a RawBytes is reused across multiple queries,
// subsequent queries shouldn't overwrite driver-owned memory from previous queries.
export function test_raw_bytes_reuse(t: &testing::T) {
    test_database(t, test_raw_bytes_reuse_inner)
}

function test_raw_bytes_reuse_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let mutable raw: RawBytes = nil
    let (mutable rows, mutable err) = db.query("SELECT|people|name|")
    if err != nil {
        t.common.fatal(err)
    }
    rows.next()
    rows.scan(&raw)
    let name1 = raw as string
    rows.close()
    (rows, err) = db.query("SELECT|people|age|")
    if err != nil {
        t.common.fatal(err)
    }
    rows.next()
    rows.scan(&raw)
    rows.close()
    (rows, err) = db.query("SELECT|people|name|")
    if err != nil {
        t.common.fatal(err)
    }
    rows.next()
    rows.scan(&raw)
    let name2 = raw as string
    rows.close()
    if name1 != name2 {
        t.common.fatalf("Scan read name %q, want %q", name2, name1)
    }
}

// BadConn implements a bad driver.Conn, for TestBadDriver.
// The Exec method panics.
struct BadConn {}

export function (bc: BadConn).prepare(query: string) -> (driver::Stmt, Error) {
    return (nil, errors::new("badConn Prepare"))
}

export function (bc: BadConn).close() -> Error {
    return nil
}

export function (bc: BadConn).begin() -> (driver::Tx, Error) {
    return (nil, errors::new("badConn Begin"))
}

export function (bc: BadConn).exec(query: string, args: [driver::Value]) -> (driver::Result, Error) {
    panic("badConn.Exec")
}

// BadDriver is a driver.Driver that uses badConn.
struct BadDriver {}

export function (bd: BadDriver).open(name: string) -> (driver::Conn, Error) {
    return (BadConn {}, nil)
}

// Issue 15901.
export function test_bad_driver(t: &testing::T) {
    synctest::test(t, test_bad_driver_inner)
}

function test_bad_driver_inner(mutable t: &testing::T) {
    register("bad", BadDriver {})
    let (mutable db, err) = open("bad", "ignored")
    if err != nil {
        t.common.fatal(err)
    }
    defer function() {
        {
            let r = recover()
            if r == nil {
                t.common.error("expected panic")
            } else {
                {
                    let want = "badConn.Exec"
                    if assert_as<string>(r) != want {
                        t.common.errorf("panic was %v, expected %v", r, want)
                    }
                }
            }
        }
    }()
    defer db.close()
    db.exec("ignored")
}

struct PingDriver {
    fails: boolean,
}

struct PingConn {
    bad_conn: BadConn,
    driver: &PingDriver,
}

export function (self_recv: PingConn).begin() -> (driver::Tx, Error) {
    return self_recv.bad_conn.begin()
}

export function (self_recv: PingConn).close() -> Error {
    return self_recv.bad_conn.close()
}

export function (self_recv: PingConn).exec(query: string, args: [driver::Value]) -> (driver::Result, Error) {
    return self_recv.bad_conn.exec(query, args)
}

export function (self_recv: PingConn).prepare(query: string) -> (driver::Stmt, Error) {
    return self_recv.bad_conn.prepare(query)
}

let ping_error = errors::new("Ping failed")

export function (pc: PingConn).ping(ctx: context::Context) -> Error {
    if pc.driver.fails {
        return ping_error
    }
    return nil
}

export function (pd: &PingDriver).open(name: string) -> (driver::Conn, Error) {
    return (PingConn { driver: pd }, nil)
}

export function test_ping(t: &testing::T) {
    synctest::test(t, test_ping_inner)
}

function test_ping_inner(mutable t: &testing::T) {
    let mutable driver = &PingDriver {}
    register("ping", driver)
    let (mutable db, err) = open("ping", "ignored")
    if err != nil {
        t.common.fatal(err)
    }
    defer db.close()
    {
        let err = db.ping()
        if err != nil {
            t.common.errorf("err was %#v, expected nil", err)
            return
        }
    }
    driver.fails = true
    {
        let err = db.ping()
        if err != ping_error {
            t.common.errorf("err was %#v, expected pingError", err)
        }
    }
}

// Issue 18101.
export function test_typed_string(t: &testing::T) {
    test_database(t, test_typed_string_inner)
}

function test_typed_string_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    type Str = string
    let mutable scanned: Str = ""
    let err = db.query_row("SELECT|people|name|name=?", "Alice").scan(&scanned)
    if err != nil {
        t.common.fatal(err)
    }
    let expected = "Alice" as Str
    if scanned != expected {
        t.common.errorf("expected %+v, got %+v", expected, scanned)
    }
}

export function benchmark_concurrent_db_exec(mutable b: &testing::B) {
    b.report_allocs()
    let ct = &ConcurrentDBExecTest {}
    {
        let mutable i = 0
        while i < b.n {
            do_concurrent_test(b, ct)
            i += 1
        }
    }
}

export function benchmark_concurrent_stmt_query(mutable b: &testing::B) {
    b.report_allocs()
    let ct = &ConcurrentStmtQueryTest {}
    {
        let mutable i = 0
        while i < b.n {
            do_concurrent_test(b, ct)
            i += 1
        }
    }
}

export function benchmark_concurrent_stmt_exec(mutable b: &testing::B) {
    b.report_allocs()
    let ct = &ConcurrentStmtExecTest {}
    {
        let mutable i = 0
        while i < b.n {
            do_concurrent_test(b, ct)
            i += 1
        }
    }
}

export function benchmark_concurrent_tx_query(mutable b: &testing::B) {
    b.report_allocs()
    let ct = &ConcurrentTxQueryTest {}
    {
        let mutable i = 0
        while i < b.n {
            do_concurrent_test(b, ct)
            i += 1
        }
    }
}

export function benchmark_concurrent_tx_exec(mutable b: &testing::B) {
    b.report_allocs()
    let ct = &ConcurrentTxExecTest {}
    {
        let mutable i = 0
        while i < b.n {
            do_concurrent_test(b, ct)
            i += 1
        }
    }
}

export function benchmark_concurrent_tx_stmt_query(mutable b: &testing::B) {
    b.report_allocs()
    let ct = &ConcurrentTxStmtQueryTest {}
    {
        let mutable i = 0
        while i < b.n {
            do_concurrent_test(b, ct)
            i += 1
        }
    }
}

export function benchmark_concurrent_tx_stmt_exec(mutable b: &testing::B) {
    b.report_allocs()
    let ct = &ConcurrentTxStmtExecTest {}
    {
        let mutable i = 0
        while i < b.n {
            do_concurrent_test(b, ct)
            i += 1
        }
    }
}

export function benchmark_concurrent_random(mutable b: &testing::B) {
    b.report_allocs()
    let ct = &ConcurrentRandomTest {}
    {
        let mutable i = 0
        while i < b.n {
            do_concurrent_test(b, ct)
            i += 1
        }
    }
}

export function benchmark_many_concurrent_queries(mutable b: &testing::B) {
    b.report_allocs()
    // To see lock contention in Go 1.4, 16~ cores and 128~ tasks are required.
    const PARALLELISM = 16
    let mutable db = new_test_db(b, "magicquery")
    defer close_db(b, db)
    db.set_max_idle_conns(runtime::gomaxprocs(0) * PARALLELISM)
    let (mutable stmt, err) = db.prepare("SELECT|magicquery|op|op=?,millis=?")
    if err != nil {
        b.common.fatal(err)
    }
    defer stmt.close()
    b.set_parallelism(PARALLELISM)
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            let (mutable rows, err) = stmt.query("sleep", 1)
            if err != nil {
                b.common.error(err)
                return
            }
            rows.close()
        }
    })
}

export function test_grab_conn_allocs(t: &testing::T) {
    synctest::test(t, test_grab_conn_allocs_inner)
}

function test_grab_conn_allocs_inner(mutable t: &testing::T) {
    testenv::skip_if_optimization_off(t)
    if race::ENABLED {
        t.common.skip("skipping allocation test when using race detector")
    }
    let mutable c = &Conn {}
    let ctx = context::background()
    let n = testing::allocs_per_run(1000, function() {
        let (_, release, err) = c.grab_conn(ctx)
        if err != nil {
            t.common.fatal(err)
        }
        release(nil)
    }) as integer
    if n > 0 {
        t.common.fatalf("Conn.grabConn allocated %v objects; want 0", n)
    }
}

export function benchmark_grab_conn(mutable b: &testing::B) {
    b.report_allocs()
    let mutable c = &Conn {}
    let ctx = context::background()
    {
        let mutable i = 0
        while i < b.n {
            let (_, release, err) = c.grab_conn(ctx)
            if err != nil {
                b.common.fatal(err)
            }
            release(nil)
            i += 1
        }
    }
}

export function test_conn_request_set(mutable t: &testing::T) {
    let mutable s = ConnRequestSet {}
    let want_len = function(want: integer) {
        t.common.helper()
        {
            let got = s.len()
            if got != want {
                t.common.errorf("Len = %d; want %d", got, want)
            }
        }
        if want == 0 and not t.common.failed() {
            {
                let (_, ok) = s.take_random()
                if ok {
                    t.common.fatalf("TakeRandom returned result when empty")
                }
            }
        }
    }
    let reset = function() {
        s = ConnRequestSet {}
    }
    t.run("add-delete", function(mutable t: &testing::T) {
        reset()
        want_len(0)
        let dh = s.add(nil)
        want_len(1)
        if not s.delete(dh) {
            t.common.fatal("failed to delete")
        }
        want_len(0)
        if s.delete(dh) {
            t.common.error("delete worked twice")
        }
        want_len(0)
    })
    t.run("take-before-delete", function(mutable t: &testing::T) {
        reset()
        let ch1 = Channel<ConnRequest>::new()
        let dh = s.add(ch1)
        want_len(1)
        {
            let (got, ok) = s.take_random()
            if not ok or got != ch1 {
                t.common.fatalf("wrong take; ok=%v", ok)
            }
        }
        want_len(0)
        if s.delete(dh) {
            t.common.error("unexpected delete after take")
        }
    })
    t.run("get-take-many", function(mutable t: &testing::T) {
        reset()
        let mutable m = ({Channel<ConnRequest>: boolean})::new()
        const N = 100
        let mutable in_order: [Channel<ConnRequest>] = nil
        let mutable back_out: [Channel<ConnRequest>] = nil
        for _ in 0..<N {
            let c = Channel<ConnRequest>::new()
            m[c] = true
            s.add(c)
            in_order = in_order.appending(c)
        }
        if s.len() != N {
            t.common.fatalf("Len = %v; want %v", s.len(), N)
        }
        while s.len() > 0 {
            let (c, ok) = s.take_random()
            if not ok {
                t.common.fatal("failed to take when non-empty")
            }
            if not m[c] {
                t.common.fatal("returned item not in remaining set")
            }
            m.remove(c)
            back_out = back_out.appending(c)
        }
        if m.length() > 0 {
            t.common.error("items remain in expected map")
        }
        if slices::equal(in_order, back_out) {
            t.common.error("wasn't random")
        }
    })
    t.run("close-delete", function(mutable t: &testing::T) {
        reset()
        let ch = Channel<ConnRequest>::new()
        let dh = s.add(ch)
        want_len(1)
        s.close_and_remove_all()
        want_len(0)
        if s.delete(dh) {
            t.common.error("unexpected delete after CloseAndRemoveAll")
        }
    })
}

export function benchmark_conn_request_set(mutable b: &testing::B) {
    let mutable s = ConnRequestSet {}
    for _ in 0..<b.n {
        for _ in 0..<16 {
            s.add(nil)
        }
        for _ in 0..<8 {
            {
                let (_, ok) = s.take_random()
                if not ok {
                    b.common.fatal("want ok")
                }
            }
        }
        for _ in 0..<8 {
            s.add(nil)
        }
        for _ in 0..<16 {
            {
                let (_, ok) = s.take_random()
                if not ok {
                    b.common.fatal("want ok")
                }
            }
        }
        {
            let (_, ok) = s.take_random()
            if ok {
                b.common.fatal("unexpected ok")
            }
        }
    }
}

export function test_issue69837(mutable t: &testing::T) {
    let u = Null<uint> { v: 1, valid: true }
    let (val, err) = driver::default_parameter_converter.convert_value(u)
    if err != nil {
        t.common.errorf("ConvertValue() error = %v, want nil", err)
    }
    {
        let (v, ok) = try_as<int64>(val)
        if not ok {
            t.common.errorf("val.(type): got %T, expected int64", val)
        } else if v != 1 {
            t.common.errorf("val: got %d, expected 1", v)
        }
    }
}

struct Issue69728Type {
    export id: integer,
    export name: string,
}

export function (t: Issue69728Type).value() -> (driver::Value, Error) {
    return (fmt::sprintf("%d, %s", t.id, t.name) as [byte], nil)
}

export function test_issue69728(mutable t: &testing::T) {
    let for_value = Null<Issue69728Type> { valid: true, v: Issue69728Type { id: 42, name: "foobar" } }
    let (v1, mutable err) = for_value.value()
    if err != nil {
        t.common.errorf("forValue.Value() error = %v, want nil", err)
    }
    let mutable v2: driver::Value = nil
    (v2, err) = for_value.v.value()
    if err != nil {
        t.common.errorf("forValue.V.Value() error = %v, want nil", err)
    }
    if not reflect::deep_equal(v1, v2) {
        t.common.errorf("not equal; v1 = %v, v2 = %v", v1, v2)
    }
}

export function test_column_converter_with_unknown_input_count(mutable t: &testing::T) {
    let mutable db = open_db(&UnknownInputsConnector {})
    let (mutable stmt, mutable err) = db.prepare("SELECT ?")
    if err != nil {
        t.common.fatal(err)
    }
    (_, err) = stmt.exec(1)
    if err != nil {
        t.common.fatal(err)
    }
}

struct UnknownInputsConnector {}

export function (UnknownInputsConnector).connect(_: context::Context) -> (driver::Conn, Error) {
    return (UnknownInputsConn {}, nil)
}

export function (UnknownInputsConnector).driver() -> driver::Driver {
    return nil
}

struct UnknownInputsConn {}

export function (UnknownInputsConn).prepare(_: string) -> (driver::Stmt, Error) {
    return (UnknownInputsStmt {}, nil)
}

export function (UnknownInputsConn).close() -> Error {
    return nil
}

export function (UnknownInputsConn).begin() -> (driver::Tx, Error) {
    return (nil, nil)
}

struct UnknownInputsStmt {}

export function (UnknownInputsStmt).close() -> Error {
    return nil
}

export function (UnknownInputsStmt).num_input() -> integer {
    return -1
}

export function (UnknownInputsStmt).exec(args: [driver::Value]) -> (driver::Result, Error) {
    {
        let (_, ok) = try_as<string>(args[0])
        if not ok {
            return (nil, fmt::errorf("Expected string, got %T", args[0]))
        }
    }
    return (nil, nil)
}

export function (UnknownInputsStmt).query(_: [driver::Value]) -> (driver::Rows, Error) {
    return (nil, nil)
}

export function (UnknownInputsStmt).column_converter(idx: integer) -> driver::ValueConverter {
    return UnknownInputsValueConverter {}
}

struct UnknownInputsValueConverter {}

export function (UnknownInputsValueConverter).convert_value(v: any) -> (driver::Value, Error) {
    return ("string", nil)
}

export function test_null_type_scan_error_consistency(mutable t: &testing::T) {
    let tests: [struct { name: string, scanner: Scanner, input: any, want_err: boolean }] = [struct { name: string, scanner: Scanner, input: any, want_err: boolean } {
        name: "NullInt32 with invalid input",
        scanner: &NullInt32 {},
        input: "not_a_number" as [byte],
        want_err: true,
    }, struct { name: string, scanner: Scanner, input: any, want_err: boolean } {
        name: "NullInt64 with invalid input",
        scanner: &NullInt64 {},
        input: "not_a_number" as [byte],
        want_err: true,
    }, struct { name: string, scanner: Scanner, input: any, want_err: boolean } {
        name: "NullFloat64 with invalid input",
        scanner: &NullFloat64 {},
        input: "not_a_float" as [byte],
        want_err: true,
    }, struct { name: string, scanner: Scanner, input: any, want_err: boolean } {
        name: "NullBool with invalid input",
        scanner: &NullBool {},
        input: "not_a_bool" as [byte],
        want_err: true,
    }, struct { name: string, scanner: Scanner, input: any, want_err: boolean } {
        name: "NullInt32 with valid input",
        scanner: &NullInt32 {},
        input: 42 as int64,
        want_err: false,
    }, struct { name: string, scanner: Scanner, input: any, want_err: boolean } {
        name: "NullInt64 with valid input",
        scanner: &NullInt64 {},
        input: 42 as int64,
        want_err: false,
    }, struct { name: string, scanner: Scanner, input: any, want_err: boolean } {
        name: "NullFloat64 with valid input",
        scanner: &NullFloat64 {},
        input: 3.14 as float,
        want_err: false,
    }, struct { name: string, scanner: Scanner, input: any, want_err: boolean } {
        name: "NullBool with valid input",
        scanner: &NullBool {},
        input: true,
        want_err: false,
    }, struct { name: string, scanner: Scanner, input: any, want_err: boolean } {
        name: "NullString with valid input",
        scanner: &NullString {},
        input: "hello",
        want_err: false,
    }]
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            let err = tt.scanner.scan(tt.input)
            if (err != nil) != tt.want_err {
                t.common.errorf("Scan() error = %v, wantErr %v", err, tt.want_err)
            }
            let mutable valid: boolean = false
            when tt.scanner is {
                &NullInt32 as s => {
                    valid = s.valid
                }
                &NullInt64 as s => {
                    valid = s.valid
                }
                &NullFloat64 as s => {
                    valid = s.valid
                }
                &NullBool as s => {
                    valid = s.valid
                }
                &NullString as s => {
                    valid = s.valid
                }
                &NullTime as s => {
                    valid = s.valid
                }
            }
            if err != nil and valid {
                t.common.errorf("Scan() returned error but Valid=true; want Valid=false when err!=nil")
            }
            if err == nil and not valid {
                t.common.errorf("Scan() returned nil error but Valid=false; want Valid=true when err==nil")
            }
        })
    }
}

// test_null_type_scan_nil verifies that scanning nil sets Valid=false without error.
export function test_null_type_scan_nil(mutable t: &testing::T) {
    let tests: [struct { name: string, scanner: Scanner }] = [
        struct { name: string, scanner: Scanner } { name: "NullString", scanner: &NullString { string: "preset", valid: true } },
        struct { name: string, scanner: Scanner } { name: "NullInt64", scanner: &NullInt64 { int64: 42, valid: true } },
        struct { name: string, scanner: Scanner } { name: "NullInt32", scanner: &NullInt32 { int32: 42, valid: true } },
        struct { name: string, scanner: Scanner } { name: "NullFloat64", scanner: &NullFloat64 { float64: 3.14, valid: true } },
        struct { name: string, scanner: Scanner } { name: "NullBool", scanner: &NullBool { bool: true, valid: true } },
        struct { name: string, scanner: Scanner } { name: "NullTime", scanner: &NullTime { time: time::now(), valid: true } }
    ]
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            let err = tt.scanner.scan(nil)
            if err != nil {
                t.common.errorf("Scan(nil) error = %v; want nil", err)
            }
            let mutable valid: boolean = false
            when tt.scanner is {
                &NullString as s => {
                    valid = s.valid
                }
                &NullInt64 as s => {
                    valid = s.valid
                }
                &NullInt32 as s => {
                    valid = s.valid
                }
                &NullFloat64 as s => {
                    valid = s.valid
                }
                &NullBool as s => {
                    valid = s.valid
                }
                &NullTime as s => {
                    valid = s.valid
                }
            }
            if valid {
                t.common.errorf("Scan(nil) left Valid=true; want Valid=false")
            }
        })
    }
}

struct TestStringType {
    s: string,
}

export function test_query_rows_scanner(t: &testing::T) {
    test_database(t, test_query_rows_scanner_inner, "ScanColumn" as RequireFeature)
}

function test_query_rows_scanner_inner(mutable t: &testing::T, mutable db: &DB) {
    populate(t, db, "people")
    let (mutable rows, mutable err) = db.query("SELECT|people|age,name|")
    if err != nil {
        t.common.fatalf("Query: %v", err)
    }
    defer rows.close()
    struct Row {
        age: integer,
        name: TestStringType,
    }
    let mutable got = []
    while rows.next() {
        let mutable r = Row {}
        err = rows.scan(&r.age, &r.name)
        if err != nil {
            t.common.fatalf("Scan: %v", err)
        }
        got = got.appending(r)
    }
    err = rows.err()
    if err != nil {
        t.common.fatalf("Err: %v", err)
    }
    let want: [Row] = [Row { age: 1, name: TestStringType { s: "Alice" } }, Row { age: 2, name: TestStringType { s: "Bob" } }, Row { age: 3, name: TestStringType { s: "Chris" } }]
    if not slices::equal(got, want) {
        t.common.errorf("mismatch.\n got: %#v\nwant: %#v", got, want)
    }
}

struct RowsColumnScannerConnector {
    fake_connector: FakeConnector,
}

export function (self_recv: &RowsColumnScannerConnector).close() -> Error {
    return self_recv.fake_connector.close()
}

export function (self_recv: &RowsColumnScannerConnector).driver() -> driver::Driver {
    return self_recv.fake_connector.driver()
}

export function (mutable c: &RowsColumnScannerConnector).connect(ctx: context::Context) -> (driver::Conn, Error) {
    let (conn, err) = c.fake_connector.connect(ctx)
    let fc = get_fake_conn(conn)
    return (&RowsColumnScannerConn { fake_conn: fc }, err)
}

// RowsColumnScannerConn is a Conn with rows that implement RowsColumnScanner.
struct RowsColumnScannerConn {
    fake_conn: &FakeConn,
}

export function (self_recv: RowsColumnScannerConn).begin() -> (driver::Tx, Error) {
    return self_recv.fake_conn.begin()
}

export function (self_recv: RowsColumnScannerConn).close() -> Error {
    return self_recv.fake_conn.close()
}

export function (self_recv: RowsColumnScannerConn).exec(query: string, args: [driver::Value]) -> (driver::Result, Error) {
    return self_recv.fake_conn.exec(query, args)
}

export function (self_recv: RowsColumnScannerConn).exec_context(ctx: context::Context, query: string, args: [driver::NamedValue]) -> (driver::Result, Error) {
    return self_recv.fake_conn.exec_context(ctx, query, args)
}

export function (self_recv: RowsColumnScannerConn).is_valid() -> boolean {
    return self_recv.fake_conn.is_valid()
}

export function (self_recv: RowsColumnScannerConn).prepare(query: string) -> (driver::Stmt, Error) {
    return self_recv.fake_conn.prepare(query)
}

export function (self_recv: RowsColumnScannerConn).query(query: string, args: [driver::Value]) -> (driver::Rows, Error) {
    return self_recv.fake_conn.query(query, args)
}

export function (self_recv: RowsColumnScannerConn).query_context(ctx: context::Context, query: string, args: [driver::NamedValue]) -> (driver::Rows, Error) {
    return self_recv.fake_conn.query_context(ctx, query, args)
}

export function (self_recv: RowsColumnScannerConn).reset_session(ctx: context::Context) -> Error {
    return self_recv.fake_conn.reset_session(ctx)
}

function (self_recv: RowsColumnScannerConn).get_fake_conn() -> &FakeConn {
    return self_recv.fake_conn.get_fake_conn()
}

function (self_recv: RowsColumnScannerConn).incr_stat(v: &integer) {
    self_recv.fake_conn.incr_stat(v)
}

function (self_recv: RowsColumnScannerConn).is_bad() -> boolean {
    return self_recv.fake_conn.is_bad()
}

function (self_recv: RowsColumnScannerConn).is_dirty_and_mark() -> boolean {
    return self_recv.fake_conn.is_dirty_and_mark()
}

function (self_recv: RowsColumnScannerConn).prepare_create(stmt: &FakeStmt, parts: [string]) -> (&FakeStmt, Error) {
    return self_recv.fake_conn.prepare_create(stmt, parts)
}

function (self_recv: RowsColumnScannerConn).prepare_insert(ctx: context::Context, stmt: &FakeStmt, parts: [string]) -> (&FakeStmt, Error) {
    return self_recv.fake_conn.prepare_insert(ctx, stmt, parts)
}

function (self_recv: RowsColumnScannerConn).prepare_select(stmt: &FakeStmt, parts: [string]) -> (&FakeStmt, Error) {
    return self_recv.fake_conn.prepare_select(stmt, parts)
}

function (self_recv: RowsColumnScannerConn).touch_mem() {
    self_recv.fake_conn.touch_mem()
}

export function (mutable s: &RowsColumnScannerConn).prepare_context(ctx: context::Context, query: string) -> (driver::Stmt, Error) {
    let (stmt, err) = s.fake_conn.prepare_context(ctx, query)
    if err != nil {
        return (nil, err)
    }
    return (&RowsColumnScannerStmt { fake_stmt: assert_as<&FakeStmt>(stmt) }, nil)
}

struct RowsColumnScannerStmt {
    fake_stmt: &FakeStmt,
}

export function (self_recv: RowsColumnScannerStmt).close() -> Error {
    return self_recv.fake_stmt.close()
}

export function (self_recv: RowsColumnScannerStmt).column_converter(idx: integer) -> driver::ValueConverter {
    return self_recv.fake_stmt.column_converter(idx)
}

export function (self_recv: RowsColumnScannerStmt).exec(args: [driver::Value]) -> (driver::Result, Error) {
    return self_recv.fake_stmt.exec(args)
}

export function (self_recv: RowsColumnScannerStmt).exec_context(ctx: context::Context, args: [driver::NamedValue]) -> (driver::Result, Error) {
    return self_recv.fake_stmt.exec_context(ctx, args)
}

export function (self_recv: RowsColumnScannerStmt).num_input() -> integer {
    return self_recv.fake_stmt.num_input()
}

export function (self_recv: RowsColumnScannerStmt).query(args: [driver::Value]) -> (driver::Rows, Error) {
    return self_recv.fake_stmt.query(args)
}

function (self_recv: RowsColumnScannerStmt).exec_insert(args: [driver::NamedValue], do_insert: boolean) -> (driver::Result, Error) {
    return self_recv.fake_stmt.exec_insert(args, do_insert)
}

function (self_recv: RowsColumnScannerStmt).touch_mem() {
    self_recv.fake_stmt.mem_toucher.touch_mem()
}

export function (mutable s: &RowsColumnScannerStmt).query_context(ctx: context::Context, args: [driver::NamedValue]) -> (driver::Rows, Error) {
    let (rows, err) = s.fake_stmt.query_context(ctx, args)
    if err != nil {
        return (nil, err)
    }
    return (&RowsColumnScannerRows { rows_cursor: assert_as<&RowsCursor>(rows) }, nil)
}

struct RowsColumnScannerRows {
    rows_cursor: &RowsCursor,
    row: [driver::Value],
}

export function (self_recv: RowsColumnScannerRows).close() -> Error {
    return self_recv.rows_cursor.close()
}

export function (self_recv: RowsColumnScannerRows).column_type_scan_type(index: integer) -> reflect::Type {
    return self_recv.rows_cursor.column_type_scan_type(index)
}

export function (self_recv: RowsColumnScannerRows).columns() -> [string] {
    return self_recv.rows_cursor.columns()
}

export function (self_recv: RowsColumnScannerRows).has_next_result_set() -> boolean {
    return self_recv.rows_cursor.has_next_result_set()
}

export function (self_recv: RowsColumnScannerRows).next(dest: [driver::Value]) -> Error {
    return self_recv.rows_cursor.next(dest)
}

function (self_recv: RowsColumnScannerRows).get_rows_cursor() -> &RowsCursor {
    return self_recv.rows_cursor.get_rows_cursor()
}

function (self_recv: RowsColumnScannerRows).invalidate_driver_owned_memory() {
    self_recv.rows_cursor.invalidate_driver_owned_memory()
}

function (self_recv: RowsColumnScannerRows).touch_mem() {
    self_recv.rows_cursor.touch_mem()
}

export function (mutable c: &RowsColumnScannerRows).next_row() -> Error {
    if c.row == nil {
        c.row = ([driver::Value])::with_length(c.rows_cursor.columns().length())
    }
    return c.rows_cursor.next(c.row)
}

export function (mutable c: &RowsColumnScannerRows).next_result_set() -> Error {
    c.row = nil
    return c.rows_cursor.next_result_set()
}

export function (c: &RowsColumnScannerRows).scan_column(ctx: driver::ScanContext, index: integer, dest: any) -> Error {
    if index < 0 or index >= c.row.length() {
        return fmt::errorf("index %v out of range", index)
    }
    when dest is {
        &TestStringType as d => {
            when c.row[index] is {
                string as s => {
                    d.s = s
                    return nil
                }
                [byte] as s => {
                    d.s = s as string
                    return nil
                }
            }
        }
    }
    return convert_assign(ctx, dest, c.row[index])
}
