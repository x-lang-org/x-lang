// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/database/sql/fakedb_test.go
module sql

import bytes
import context
import database.sql.driver
import errors
import fmt
import io
import reflect
import slices
import strconv
import strings
import sync
import testing
import time

// FakeDriver is a fake database that implements Go's driver.Driver
// interface, just for testing.
// It speaks a query language that's semantically similar to but
// syntactically different and simpler than SQL.  The syntax is as
// follows:
// WIPE
// CREATE|<tablename>|<col>=<type>,<col>=<type>,...
// where types are: "string", [u]int{8,16,32,64}, "bool"
// INSERT|<tablename>|col=val,col2=val2,col3=?
// SELECT|<tablename>|projectcol1,projectcol2|filtercol=?,filtercol2=?
// SELECT|<tablename>|projectcol1,projectcol2|filtercol=?param1,filtercol2=?param2
// Any of these can be preceded by PANIC|<method>|, to cause the
// named method on fakeStmt to panic.
// Any of these can be proceeded by WAIT|<duration>|, to cause the
// named method on fakeStmt to sleep for the specified duration.
// Multiple of these can be combined when separated with a semicolon.
// When opening a fakeDriver's database, it starts empty with no
// tables. All tables and data are stored in memory only.
struct FakeDriver {
    mu: sync::Mutex,
    open_count: integer,
    close_count: integer,
    wait_ch: Channel<struct {}>,
    waiting_ch: Channel<struct {}>,
    dbs: {string: &FakeDB},
}

struct FakeConnector {
    name: string,
    waiter: (context::Context) -> unit,
    closed: boolean,
}

export function (c: &FakeConnector).connect(_: context::Context) -> (driver::Conn, Error) {
    let (conn, err) = fdriver.open(c.name)
    if err != nil {
        return (nil, err)
    }
    (assert_as<&FakeConn>(conn)).waiter = c.waiter
    return (conn, nil)
}

function get_fake_conn(c: driver::Conn) -> &FakeConn {
    return (assert_as<interface { function get_fake_conn() -> &FakeConn }>(c)).get_fake_conn()
}

function (c: &FakeConn).get_fake_conn() -> &FakeConn {
    return c
}

function get_rows_cursor(rs: &Rows) -> &RowsCursor {
    return (assert_as<interface { function get_rows_cursor() -> &RowsCursor }>(rs.rowsi)).get_rows_cursor()
}

function (rc: &RowsCursor).get_rows_cursor() -> &RowsCursor {
    return rc
}

export function (c: &FakeConnector).driver() -> driver::Driver {
    return fdriver
}

export function (mutable c: &FakeConnector).close() -> Error {
    if c.closed {
        return errors::new("fakedb: connector is closed")
    }
    c.closed = true
    return nil
}

struct FakeDriverCtx {
    fake_driver: FakeDriver,
}

export function (self_recv: &FakeDriverCtx).open(dsn: string) -> (driver::Conn, Error) {
    return self_recv.fake_driver.open(dsn)
}

function (self_recv: &FakeDriverCtx).get_db(name: string) -> &FakeDB {
    return self_recv.fake_driver.get_db(name)
}

export function (cc: &FakeDriverCtx).open_connector(name: string) -> (driver::Connector, Error) {
    return (&FakeConnector { name: name }, nil)
}

struct FakeDB {
    name: string,
    mu: sync::Mutex,
    tables: {string: &Table},
    bad_conn: boolean,
    allow_any: boolean,
}

struct FakeError {
    export message: string,
    export wrapped: Error,
}

export function (err: FakeError).error() -> string {
    return err.message
}

export function (err: FakeError).unwrap() -> Error {
    return err.wrapped
}

struct Table {
    mu: sync::Mutex,
    colname: [string],
    coltype: [string],
    rows: [&Row_inner],
}

function (t: &Table).column_index(name: string) -> integer {
    return slices::index(t.colname, name)
}

struct Row_inner {
    cols: [any],
}

interface MemToucher {
    function touch_mem()
}

struct FakeConn {
    db: &FakeDB,
    curr_tx: &FakeTx,
    line: int64,
    mu: sync::Mutex,
    stmts_made: integer,
    stmts_closed: integer,
    num_prepare: integer,
    bad: boolean,
    sticky_bad: boolean,
    skip_dirty_session: boolean,
    dirty_session: boolean,
    waiter: (context::Context) -> unit,
}

function (mutable c: &FakeConn).touch_mem() {
    c.line += 1
}

function (mutable c: &FakeConn).incr_stat(mutable v: &integer) {
    c.mu.lock()
    *v += 1
    c.mu.unlock()
}

struct FakeTx {
    c: &FakeConn,
}

struct BoundCol {
    export column: string,
    export placeholder: string,
    export ordinal: integer,
}

struct FakeStmt {
    mem_toucher: MemToucher,
    c: &FakeConn,
    q: string,
    cmd: string,
    table: string,
    panic: string,
    wait: time::Duration,
    next: &FakeStmt,
    closed: boolean,
    col_name: [string],
    col_type: [string],
    col_value: [any],
    placeholders: integer,
    where_col: [BoundCol],
    placeholder_converter: [driver::ValueConverter],
}

function (self_recv: FakeStmt).touch_mem() {
    self_recv.mem_toucher.touch_mem()
}

let fdriver: driver::Driver = &FakeDriver {}

function init() {
    register("test", fdriver)
}

export struct Dummy {
    export driver: driver::Driver,
}

export function (self_recv: Dummy).open(name: string) -> (driver::Conn, Error) {
    return self_recv.driver.open(name)
}

export function test_drivers(mutable t: &testing::T) {
    unregister_all_drivers()
    register("test", fdriver)
    register("invalid", Dummy {})
    let all = drivers()
    if all.length() < 2 or not slices::is_sorted(all) or not slices::contains(all, "test") or not slices::contains(all, "invalid") {
        t.common.fatalf("Drivers = %v, want sorted list with at least [invalid, test]", all)
    }
}

// hook to simulate connection failures
let mutable hook_open_err = struct { export mutex: sync::Mutex, fn: () -> Error } {}

function set_hook_open_err(fn: () -> Error) {
    hook_open_err.mutex.lock()
    defer hook_open_err.mutex.unlock()
    hook_open_err.fn = fn
}

// Supports dsn forms:
// <dbname>
// <dbname>;<opts>  (only currently supported option is `badConn`,
// which causes driver.ErrBadConn to be returned on
// every other conn.Begin())
export function (mutable d: &FakeDriver).open(dsn: string) -> (driver::Conn, Error) {
    hook_open_err.mutex.lock()
    let fn = hook_open_err.fn
    hook_open_err.mutex.unlock()
    if fn != nil {
        {
            let err = fn()
            if err != nil {
                return (nil, err)
            }
        }
    }
    let parts = strings::split(dsn, ";")
    if parts.length() < 1 {
        return (nil, errors::new("fakedb: no database name"))
    }
    let name = parts[0]
    let db = d.get_db(name)
    d.mu.lock()
    d.open_count += 1
    d.mu.unlock()
    let mutable conn = &FakeConn { db: db }
    if parts.length() >= 2 and parts[1] == "badConn" {
        conn.bad = true
    }
    if d.wait_ch != nil {
        d.waiting_ch.send(struct {})
        d.wait_ch.receive()
        d.wait_ch = nil
        d.waiting_ch = nil
    }
    return (conn, nil)
}

function (mutable d: &FakeDriver).get_db(name: string) -> &FakeDB {
    d.mu.lock()
    defer d.mu.unlock()
    if d.dbs == nil {
        d.dbs = ({string: &FakeDB})::new()
    }
    let (mutable db, ok) = d.dbs[name]
    if not ok {
        db = &FakeDB { name: name }
        d.dbs[name] = db
    }
    return db
}

function (mutable db: &FakeDB).wipe() {
    db.mu.lock()
    defer db.mu.unlock()
    db.tables = nil
}

function (mutable db: &FakeDB).create_table(name: string, column_names: [string], column_types: [string]) -> Error {
    db.mu.lock()
    defer db.mu.unlock()
    if db.tables == nil {
        db.tables = ({string: &Table})::new()
    }
    {
        let (_, exist) = db.tables[name]
        if exist {
            return fmt::errorf("fakedb: table %q already exists", name)
        }
    }
    if column_names.length() != column_types.length() {
        return fmt::errorf("fakedb: create table of %q len(names) != len(types): %d vs %d", name, column_names.length(), column_types.length())
    }
    db.tables[name] = &Table { colname: column_names, coltype: column_types }
    return nil
}

// must be called with db.mu lock held
function (db: &FakeDB).table(table: string) -> (&Table, boolean) {
    if db.tables == nil {
        return (nil, false)
    }
    let (t, ok) = db.tables[table]
    return (t, ok)
}

function (mutable db: &FakeDB).column_type(table: string, column: string) -> (string, boolean) {
    let typ: string = ""
    let mutable ok: boolean = false
    db.mu.lock()
    defer db.mu.unlock()
    let mutable t: &Table = nil
    (t, ok) = db.table(table)
    if not ok {
        return (typ, ok)
    }
    {
        let i = slices::index(t.colname, column)
        if i != -1 {
            return (t.coltype[i], true)
        }
    }
    return ("", false)
}

function (mutable c: &FakeConn).is_bad() -> boolean {
    if c.sticky_bad {
        return true
    } else if c.bad {
        if c.db == nil {
            return false
        }
        c.db.bad_conn = not c.db.bad_conn
        return c.db.bad_conn
    } else {
        return false
    }
}

function (mutable c: &FakeConn).is_dirty_and_mark() -> boolean {
    if c.skip_dirty_session {
        return false
    }
    if c.curr_tx != nil {
        c.dirty_session = true
        return false
    }
    if c.dirty_session {
        return true
    }
    c.dirty_session = true
    return false
}

export function (mutable c: &FakeConn).begin() -> (driver::Tx, Error) {
    if c.is_bad() {
        return (nil, FakeError { wrapped: driver::err_bad_conn })
    }
    if c.curr_tx != nil {
        return (nil, errors::new("fakedb: already in a transaction"))
    }
    c.touch_mem()
    c.curr_tx = &FakeTx { c: c }
    return (c.curr_tx, nil)
}

let mutable hook_post_close_conn = struct { export mutex: sync::Mutex, fn: (&FakeConn, Error) -> unit } {}

function set_hookpost_close_conn(fn: (&FakeConn, Error) -> unit) {
    hook_post_close_conn.mutex.lock()
    defer hook_post_close_conn.mutex.unlock()
    hook_post_close_conn.fn = fn
}

let mutable test_strict_close: &testing::T = nil

// set_strict_fake_conn_close sets the t to Errorf on when fakeConn.Close
// fails to close. If nil, the check is disabled.
function set_strict_fake_conn_close(t: &testing::T) {
    test_strict_close = t
}

export function (mutable c: &FakeConn).reset_session(ctx: context::Context) -> Error {
    c.dirty_session = false
    c.curr_tx = nil
    if c.is_bad() {
        return FakeError { message: "Reset Session: bad conn", wrapped: driver::err_bad_conn }
    }
    return nil
}

export function (mutable c: &FakeConn).is_valid() -> boolean {
    return not c.is_bad()
}

export function (mutable c: &FakeConn).close() -> Error {
    let err: Error = nil
    let mutable drv = assert_as<&FakeDriver>(fdriver)
    defer function() {
        if err != nil and test_strict_close != nil {
            test_strict_close.common.errorf("failed to close a test fakeConn: %v", err)
        }
        hook_post_close_conn.mutex.lock()
        let fn = hook_post_close_conn.fn
        hook_post_close_conn.mutex.unlock()
        if fn != nil {
            fn(c, err)
        }
        if err == nil {
            drv.mu.lock()
            drv.close_count += 1
            drv.mu.unlock()
        }
    }()
    c.touch_mem()
    if c.curr_tx != nil {
        return errors::new("fakedb: can't close fakeConn; in a Transaction")
    }
    if c.db == nil {
        return errors::new("fakedb: can't close fakeConn; already closed")
    }
    if c.stmts_made > c.stmts_closed {
        return errors::new("fakedb: can't close; dangling statement(s)")
    }
    c.db = nil
    return nil
}

function check_subset_types(allow_any: boolean, args: [driver::NamedValue]) -> Error {
    for arg in args {
        when arg.value is {
            int64 | float | boolean | nil | [byte] | string | time::Time => {
            }
            _ => {
                if not allow_any {
                    return fmt::errorf("fakedb: invalid argument ordinal %[1]d: %[2]v, type %[2]T", arg.ordinal, arg.value)
                }
            }
        }
    }
    return nil
}

export function (c: &FakeConn).exec(query: string, args: [driver::Value]) -> (driver::Result, Error) {
    panic("ExecContext was not called.")
}

export function (c: &FakeConn).exec_context(ctx: context::Context, query: string, args: [driver::NamedValue]) -> (driver::Result, Error) {
    let err = check_subset_types(c.db.allow_any, args)
    if err != nil {
        return (nil, err)
    }
    return (nil, driver::err_skip)
}

export function (c: &FakeConn).query(query: string, args: [driver::Value]) -> (driver::Rows, Error) {
    panic("QueryContext was not called.")
}

export function (c: &FakeConn).query_context(ctx: context::Context, query: string, args: [driver::NamedValue]) -> (driver::Rows, Error) {
    let err = check_subset_types(c.db.allow_any, args)
    if err != nil {
        return (nil, err)
    }
    return (nil, driver::err_skip)
}

function errf(msg: string, args: [any]...) -> Error {
    return errors::new("fakedb: " + fmt::sprintf(msg, args...))
}

// parts are table|selectCol1,selectCol2|whereCol=?,whereCol2=?
// (note that where columns must always contain ? marks,
// just a limitation for fakedb)
function (mutable c: &FakeConn).prepare_select(mutable stmt: &FakeStmt, parts: [string]) -> (&FakeStmt, Error) {
    if parts.length() != 3 {
        stmt.close()
        return (nil, errf("invalid SELECT syntax with %d parts; want 3", parts.length()))
    }
    stmt.table = parts[0]
    stmt.col_name = strings::split(parts[1], ",")
    for (n, colspec) in strings::split(parts[2], ",") {
        if colspec == "" {
            continue
        }
        let name_val = strings::split(colspec, "=")
        if name_val.length() != 2 {
            stmt.close()
            return (nil, errf("SELECT on table %q has invalid column spec of %q (index %d)", stmt.table, colspec, n))
        }
        let column = name_val[0]
        let value = name_val[1]
        let (_, ok) = c.db.column_type(stmt.table, column)
        if not ok {
            stmt.close()
            return (nil, errf("SELECT on table %q references non-existent column %q", stmt.table, column))
        }
        if not strings::has_prefix(value, "?") {
            stmt.close()
            return (nil, errf("SELECT on table %q has pre-bound value for where column %q; need a question mark", stmt.table, column))
        }
        stmt.placeholders += 1
        stmt.where_col = stmt.where_col.appending(BoundCol { column: column, placeholder: value, ordinal: stmt.placeholders })
    }
    return (stmt, nil)
}

// parts are table|col=type,col2=type2
function (c: &FakeConn).prepare_create(mutable stmt: &FakeStmt, parts: [string]) -> (&FakeStmt, Error) {
    if parts.length() != 2 {
        stmt.close()
        return (nil, errf("invalid CREATE syntax with %d parts; want 2", parts.length()))
    }
    stmt.table = parts[0]
    for (n, colspec) in strings::split(parts[1], ",") {
        let name_type = strings::split(colspec, "=")
        if name_type.length() != 2 {
            stmt.close()
            return (nil, errf("CREATE table %q has invalid column spec of %q (index %d)", stmt.table, colspec, n))
        }
        stmt.col_name = stmt.col_name.appending(name_type[0])
        stmt.col_type = stmt.col_type.appending(name_type[1])
    }
    return (stmt, nil)
}

// parts are table|col=?,col2=val
function (mutable c: &FakeConn).prepare_insert(ctx: context::Context, mutable stmt: &FakeStmt, parts: [string]) -> (&FakeStmt, Error) {
    if parts.length() != 2 {
        stmt.close()
        return (nil, errf("invalid INSERT syntax with %d parts; want 2", parts.length()))
    }
    stmt.table = parts[0]
    for (n, colspec) in strings::split(parts[1], ",") {
        let name_val = strings::split(colspec, "=")
        if name_val.length() != 2 {
            stmt.close()
            return (nil, errf("INSERT table %q has invalid column spec of %q (index %d)", stmt.table, colspec, n))
        }
        let column = name_val[0]
        let value = name_val[1]
        let (ctype, ok) = c.db.column_type(stmt.table, column)
        if not ok {
            stmt.close()
            return (nil, errf("INSERT table %q references non-existent column %q", stmt.table, column))
        }
        stmt.col_name = stmt.col_name.appending(column)
        if not strings::has_prefix(value, "?") {
            let mutable subset_val: any = nil
            when ctype is {
                "string" => {
                    subset_val = value as [byte]
                }
                "blob" => {
                    subset_val = value as [byte]
                }
                "int32" => {
                    let (i, err) = strconv::atoi(value)
                    if err != nil {
                        stmt.close()
                        return (nil, errf("invalid conversion to int32 from %q", value))
                    }
                    subset_val = i as int64
                }
                "table" => {
                    c.skip_dirty_session = true
                    let vparts = strings::split(value, "!")
                    let (substmt, mutable err) = c.prepare_context(ctx, fmt::sprintf("SELECT|%s|%s|", vparts[0], strings::join(vparts[1..], ",")))
                    if err != nil {
                        return (nil, err)
                    }
                    let mutable cursor: driver::Rows = nil
                    (cursor, err) = (assert_as<driver::StmtQueryContext>(substmt)).query_context(ctx, [])
                    substmt.close()
                    if err != nil {
                        return (nil, err)
                    }
                    subset_val = cursor
                }
                _ => {
                    stmt.close()
                    return (nil, errf("unsupported conversion for pre-bound parameter %q to type %q", value, ctype))
                }
            }
            stmt.col_value = stmt.col_value.appending(subset_val)
        } else {
            stmt.placeholders += 1
            stmt.placeholder_converter = stmt.placeholder_converter.appending(converter_for_type(ctype))
            stmt.col_value = stmt.col_value.appending(value)
        }
    }
    return (stmt, nil)
}

// hook to simulate broken connections
let mutable hook_prepare_bad_conn: () -> boolean = nil

export function (c: &FakeConn).prepare(query: string) -> (driver::Stmt, Error) {
    panic("use PrepareContext")
}

export function (mutable c: &FakeConn).prepare_context(ctx: context::Context, query: string) -> (driver::Stmt, Error) {
    c.num_prepare += 1
    if c.db == nil {
        panic("nil c.db; conn = " + fmt::sprintf("%#v", c))
    }
    if c.sticky_bad or (hook_prepare_bad_conn != nil and hook_prepare_bad_conn()) {
        return (nil, FakeError { message: "Prepare: Sticky Bad", wrapped: driver::err_bad_conn })
    }
    c.touch_mem()
    let mutable first_stmt: &FakeStmt = nil
    let mutable prev: &FakeStmt = nil
    for query in strings::split(query, ";") {
        let mutable parts = strings::split(query, "|")
        if parts.length() < 1 {
            return (nil, errf("empty query"))
        }
        let mutable stmt = &FakeStmt { q: query, c: c, mem_toucher: c }
        if first_stmt == nil {
            first_stmt = stmt
        }
        if parts.length() >= 3 {
            when parts[0] is {
                "PANIC" => {
                    stmt.panic = parts[1]
                    parts = parts[2..]
                }
                "WAIT" => {
                    let (wait, err) = time::parse_duration(parts[1])
                    if err != nil {
                        return (nil, errf("expected section after WAIT to be a duration, got %q %v", parts[1], err))
                    }
                    parts = parts[2..]
                    stmt.wait = wait
                }
            }
        }
        let cmd = parts[0]
        stmt.cmd = cmd
        parts = parts[1..]
        if c.waiter != nil {
            c.waiter(ctx)
            {
                let err = ctx.err()
                if err != nil {
                    return (nil, err)
                }
            }
        }
        if stmt.wait > 0 {
            let mutable wait = time::new_timer(stmt.wait)
            wait race {
                wait.c.receive() => {
                }
                ctx.done().receive() => {
                    wait.stop()
                    return (nil, ctx.err())
                }
            }
        }
        c.incr_stat(&c.stmts_made)
        let mutable err: Error = nil
        when cmd is {
            "WIPE" => {
            }
            "SELECT" => {
                (stmt, err) = c.prepare_select(stmt, parts)
            }
            "CREATE" => {
                (stmt, err) = c.prepare_create(stmt, parts)
            }
            "INSERT" => {
                (stmt, err) = c.prepare_insert(ctx, stmt, parts)
            }
            "NOSERT" => {
                (stmt, err) = c.prepare_insert(ctx, stmt, parts)
            }
            _ => {
                stmt.close()
                return (nil, errf("unsupported command type %q", cmd))
            }
        }
        if err != nil {
            return (nil, err)
        }
        if prev != nil {
            prev.next = stmt
        }
        prev = stmt
    }
    return (first_stmt, nil)
}

export function (s: &FakeStmt).column_converter(idx: integer) -> driver::ValueConverter {
    if s.panic == "ColumnConverter" {
        panic(s.panic)
    }
    if s.placeholder_converter.length() == 0 {
        return driver::default_parameter_converter
    }
    return s.placeholder_converter[idx]
}

export function (mutable s: &FakeStmt).close() -> Error {
    if s.panic == "Close" {
        panic(s.panic)
    }
    if s.c == nil {
        panic("nil conn in fakeStmt.Close")
    }
    if s.c.db == nil {
        panic("in fakeStmt.Close, conn's db is nil (already closed)")
    }
    s.mem_toucher.touch_mem()
    if not s.closed {
        s.c.incr_stat(&s.c.stmts_closed)
        s.closed = true
    }
    if s.next != nil {
        s.next.close()
    }
    return nil
}

let err_closed = errors::new("fakedb: statement has been closed")

// hook to simulate broken connections
let mutable hook_exec_bad_conn: () -> boolean = nil

export function (s: &FakeStmt).exec(args: [driver::Value]) -> (driver::Result, Error) {
    panic("Using ExecContext")
}

let err_fake_conn_session_dirty = errors::new("fakedb: session is dirty")

export function (mutable s: &FakeStmt).exec_context(ctx: context::Context, args: [driver::NamedValue]) -> (driver::Result, Error) {
    if s.panic == "Exec" {
        panic(s.panic)
    }
    if s.closed {
        return (nil, err_closed)
    }
    if s.c.sticky_bad or (hook_exec_bad_conn != nil and hook_exec_bad_conn()) {
        return (nil, FakeError { message: "Exec: Sticky Bad", wrapped: driver::err_bad_conn })
    }
    if s.c.is_dirty_and_mark() {
        return (nil, err_fake_conn_session_dirty)
    }
    let err = check_subset_types(s.c.db.allow_any, args)
    if err != nil {
        return (nil, err)
    }
    s.mem_toucher.touch_mem()
    if s.wait > 0 {
        time::sleep(s.wait)
    }
    wait race {
        _ => {
        }
        ctx.done().receive() => {
            return (nil, ctx.err())
        }
    }
    let mutable db = s.c.db
    when s.cmd is {
        "WIPE" => {
            db.wipe()
            return (driver::result_no_rows, nil)
        }
        "CREATE" => {
            {
                let err = db.create_table(s.table, s.col_name, s.col_type)
                if err != nil {
                    return (nil, err)
                }
            }
            return (driver::result_no_rows, nil)
        }
        "INSERT" => {
            return s.exec_insert(args, true)
        }
        "NOSERT" => {
            return s.exec_insert(args, false)
        }
    }
    return (nil, fmt::errorf("fakedb: unimplemented statement Exec command type of %q", s.cmd))
}

function value_from_placeholder_name(args: [driver::NamedValue], name: string) -> driver::Value {
    for i in 0..<args.length() {
        if args[i].name == name {
            return args[i].value
        }
    }
    return nil
}

// When doInsert is true, add the row to the table.
// When doInsert is false do prep-work and error checking, but don't
// actually add the row to the table.
function (s: &FakeStmt).exec_insert(args: [driver::NamedValue], do_insert: boolean) -> (driver::Result, Error) {
    let mutable db = s.c.db
    if args.length() != s.placeholders {
        panic("error in pkg db; should only get here if size is correct")
    }
    db.mu.lock()
    let (mutable t, ok) = db.table(s.table)
    db.mu.unlock()
    if not ok {
        return (nil, fmt::errorf("fakedb: table %q doesn't exist", s.table))
    }
    t.mu.lock()
    defer t.mu.unlock()
    let mutable cols: [any] = nil
    if do_insert {
        cols = ([any])::with_length(t.colname.length())
    }
    let mutable arg_pos = 0
    for (n, colname) in s.col_name {
        let colidx = t.column_index(colname)
        if colidx == -1 {
            return (nil, fmt::errorf("fakedb: column %q doesn't exist or dropped since prepared statement was created", colname))
        }
        let mutable val: any = nil
        {
            let (strvalue, ok) = try_as<string>(s.col_value[n])
            if ok and strings::has_prefix(strvalue, "?") {
                if strvalue == "?" {
                    val = args[arg_pos].value
                } else {
                    {
                        let v = value_from_placeholder_name(args, strvalue[1..])
                        if v != nil {
                            val = v
                        }
                    }
                }
                arg_pos += 1
            } else {
                val = s.col_value[n]
            }
        }
        if do_insert {
            cols[colidx] = val
        }
    }
    if do_insert {
        t.rows = t.rows.appending(&Row_inner { cols: cols })
    }
    return (1 as driver::RowsAffected, nil)
}

// hook to simulate broken connections
let mutable hook_query_bad_conn: () -> boolean = nil

export function (s: &FakeStmt).query(args: [driver::Value]) -> (driver::Rows, Error) {
    panic("Use QueryContext")
}

export function (mutable s: &FakeStmt).query_context(ctx: context::Context, args: [driver::NamedValue]) -> (driver::Rows, Error) {
    if s.panic == "Query" {
        panic(s.panic)
    }
    if s.closed {
        return (nil, err_closed)
    }
    if s.c.sticky_bad or (hook_query_bad_conn != nil and hook_query_bad_conn()) {
        return (nil, FakeError { message: "Query: Sticky Bad", wrapped: driver::err_bad_conn })
    }
    if s.c.is_dirty_and_mark() {
        return (nil, err_fake_conn_session_dirty)
    }
    let err = check_subset_types(s.c.db.allow_any, args)
    if err != nil {
        return (nil, err)
    }
    s.mem_toucher.touch_mem()
    let mutable db = s.c.db
    if args.length() != s.placeholders {
        panic("error in pkg db; should only get here if size is correct")
    }
    let mutable set_m_rows = ([[&Row_inner]])::with_capacity(1)
    let mutable set_columns = ([[string]])::with_capacity(1)
    let mutable set_col_type = ([[string]])::with_capacity(1)
    loop {
        db.mu.lock()
        let (mutable t, ok) = db.table(s.table)
        db.mu.unlock()
        if not ok {
            return (nil, fmt::errorf("fakedb: table %q doesn't exist", s.table))
        }
        if s.table == "magicquery" {
            if s.where_col.length() == 2 and s.where_col[0].column == "op" and s.where_col[1].column == "millis" {
                if args[0].value == "sleep" {
                    time::sleep((assert_as<int64>(args[1].value) as time::Duration) * time::MILLISECOND)
                }
            }
        }
        if s.table == "tx_status" and s.col_name[0] == "tx_status" {
            let mutable tx_status = "autocommit"
            if s.c.curr_tx != nil {
                tx_status = "transaction"
            }
            let cursor = &RowsCursor {
                db: s.c.db,
                parent_mem: s.c,
                pos_row: -1,
                rows: [[&Row_inner { [tx_status] }]],
                cols: [["tx_status"]],
                col_type: [["string"]],
                err_pos: -1,
            }
            return (cursor, nil)
        }
        t.mu.lock()
        let mutable col_idx = ({string: integer})::new()
        for name in s.col_name {
            let idx = t.column_index(name)
            if idx == -1 {
                t.mu.unlock()
                return (nil, fmt::errorf("fakedb: unknown column name %q", name))
            }
            col_idx[name] = idx
        }
        let mutable mrows = []
        label 'rows:
        for trow in t.rows {
            for wcol in s.where_col {
                let idx = t.column_index(wcol.column)
                if idx == -1 {
                    t.mu.unlock()
                    return (nil, fmt::errorf("fakedb: invalid where clause column %v", wcol))
                }
                let mutable tcol = trow.cols[idx]
                {
                    let (bs, ok) = try_as<[byte]>(tcol)
                    if ok {
                        tcol = bs as string
                    }
                }
                let mutable arg_value: any = nil
                if wcol.placeholder == "?" {
                    arg_value = args[wcol.ordinal - 1].value
                } else {
                    {
                        let v = value_from_placeholder_name(args, wcol.placeholder[1..])
                        if v != nil {
                            arg_value = v
                        }
                    }
                }
                if fmt::sprintf("%v", tcol) != fmt::sprintf("%v", arg_value) {
                    continue 'rows
                }
            }
            let mutable mrow = &Row_inner { cols: ([any])::with_length(s.col_name.length()) }
            for (seli, name) in s.col_name {
                mrow.cols[seli] = trow.cols[col_idx[name]]
            }
            mrows = mrows.appending(mrow)
        }
        let mutable col_type: [string] = nil
        for column in s.col_name {
            col_type = col_type.appending(t.coltype[t.column_index(column)])
        }
        t.mu.unlock()
        set_m_rows = set_m_rows.appending(mrows)
        set_columns = set_columns.appending(s.col_name)
        set_col_type = set_col_type.appending(col_type)
        if s.next == nil {
            break
        }
        s = s.next
    }
    let cursor = &RowsCursor {
        db: s.c.db,
        parent_mem: s.c,
        pos_row: -1,
        rows: set_m_rows,
        cols: set_columns,
        col_type: set_col_type,
        err_pos: -1,
    }
    return (cursor, nil)
}

export function (s: &FakeStmt).num_input() -> integer {
    if s.panic == "NumInput" {
        panic(s.panic)
    }
    return s.placeholders
}

// hook to simulate broken connections
let mutable hook_commit_bad_conn: () -> boolean = nil

export function (mutable tx: &FakeTx).commit() -> Error {
    tx.c.curr_tx = nil
    if hook_commit_bad_conn != nil and hook_commit_bad_conn() {
        return FakeError { message: "Commit: Hook Bad Conn", wrapped: driver::err_bad_conn }
    }
    tx.c.touch_mem()
    return nil
}

// hook to simulate broken connections
let mutable hook_rollback_bad_conn: () -> boolean = nil

export function (mutable tx: &FakeTx).rollback() -> Error {
    tx.c.curr_tx = nil
    if hook_rollback_bad_conn != nil and hook_rollback_bad_conn() {
        return FakeError { message: "Rollback: Hook Bad Conn", wrapped: driver::err_bad_conn }
    }
    tx.c.touch_mem()
    return nil
}

struct RowsCursor {
    db: &FakeDB,
    parent_mem: MemToucher,
    cols: [[string]],
    col_type: [[string]],
    pos_set: integer,
    pos_row: integer,
    rows: [[&Row_inner]],
    closed: boolean,
    err_pos: integer,
    err: Error,
    driver_owned_memory: [[byte]],
    line: int64,
    close_err: Error,
}

function (mutable rc: &RowsCursor).touch_mem() {
    rc.parent_mem.touch_mem()
    rc.line += 1
}

function (mutable rc: &RowsCursor).invalidate_driver_owned_memory() {
    for buf in rc.driver_owned_memory {
        for i in 0..<buf.length() {
            buf[i] = 'x'
        }
    }
    rc.driver_owned_memory = nil
}

export function (mutable rc: &RowsCursor).close() -> Error {
    rc.touch_mem()
    rc.parent_mem.touch_mem()
    rc.invalidate_driver_owned_memory()
    rc.closed = true
    return rc.close_err
}

export function (rc: &RowsCursor).columns() -> [string] {
    return rc.cols[rc.pos_set]
}

export function (rc: &RowsCursor).column_type_scan_type(index: integer) -> reflect::Type {
    return col_type_to_reflect_type(rc.col_type[rc.pos_set][index])
}

let mutable rows_cursor_next_hook: ([driver::Value]) -> Error = nil

export function (mutable rc: &RowsCursor).next(mutable dest: [driver::Value]) -> Error {
    if rows_cursor_next_hook != nil {
        return rows_cursor_next_hook(dest)
    }
    if rc.closed {
        return errors::new("fakedb: cursor is closed")
    }
    rc.touch_mem()
    rc.pos_row += 1
    if rc.pos_row == rc.err_pos {
        return rc.err
    }
    if rc.pos_row >= rc.rows[rc.pos_set].length() {
        return io::eof
    }
    rc.invalidate_driver_owned_memory()
    for (i, v) in rc.rows[rc.pos_set][rc.pos_row].cols {
        {
            let (mutable bs, ok) = try_as<[byte]>(v)
            if ok {
                bs = bytes::clone(bs)
                rc.driver_owned_memory = rc.driver_owned_memory.appending(bs)
                v = bs
            }
        }
        dest[i] = v
    }
    return nil
}

export function (mutable rc: &RowsCursor).has_next_result_set() -> boolean {
    rc.touch_mem()
    return rc.pos_set < rc.rows.length() - 1
}

export function (mutable rc: &RowsCursor).next_result_set() -> Error {
    rc.touch_mem()
    if rc.has_next_result_set() {
        rc.pos_set += 1
        rc.pos_row = -1
        return nil
    }
    return io::eof
}

// FakeDriverString is like driver.String, but indirects pointers like
// DefaultValueConverter.
// This could be surprising behavior to retroactively apply to
// driver.String now that Go1 is out, but this is convenient for
// our TestPointerParamsAndScans.
struct FakeDriverString {}

export function (FakeDriverString).convert_value(v: any) -> (driver::Value, Error) {
    when v is {
        string | [byte] => {
            return (v, nil)
        }
        &string as c => {
            if c == nil {
                return (nil, nil)
            }
            return (*c, nil)
        }
    }
    return (fmt::sprintf("%v", v), nil)
}

struct AnyTypeConverter {}

export function (AnyTypeConverter).convert_value(v: any) -> (driver::Value, Error) {
    return (v, nil)
}

function converter_for_type(typ: string) -> driver::ValueConverter {
    when typ is {
        "bool" => {
            return driver::bool
        }
        "nullbool" => {
            return driver::Null { converter: driver::bool }
        }
        "byte" | "int16" => {
            return driver::NotNull { converter: driver::default_parameter_converter }
        }
        "int32" => {
            return driver::int32
        }
        "nullbyte" | "nullint32" | "nullint16" => {
            return driver::Null { converter: driver::default_parameter_converter }
        }
        "string" => {
            return driver::NotNull { converter: FakeDriverString {} }
        }
        "nullstring" => {
            return driver::Null { converter: FakeDriverString {} }
        }
        "int64" => {
            return driver::NotNull { converter: driver::default_parameter_converter }
        }
        "nullint64" => {
            return driver::Null { converter: driver::default_parameter_converter }
        }
        "float64" => {
            return driver::NotNull { converter: driver::default_parameter_converter }
        }
        "nullfloat64" => {
            return driver::Null { converter: driver::default_parameter_converter }
        }
        "datetime" => {
            return driver::NotNull { converter: driver::default_parameter_converter }
        }
        "nulldatetime" => {
            return driver::Null { converter: driver::default_parameter_converter }
        }
        "uuid" => {
            return driver::NotNull { converter: driver::default_parameter_converter }
        }
        "nulluuid" => {
            return driver::Null { converter: driver::default_parameter_converter }
        }
        "nulltable" => {
            return driver::Null { converter: driver::default_parameter_converter }
        }
        "any" => {
            return AnyTypeConverter {}
        }
    }
    panic("invalid fakedb column type of " + typ)
}

function col_type_to_reflect_type(typ: string) -> reflect::Type {
    when typ is {
        "bool" => {
            return reflect::type_for<boolean>()
        }
        "nullbool" => {
            return reflect::type_for<NullBool>()
        }
        "int16" => {
            return reflect::type_for<int16>()
        }
        "nullint16" => {
            return reflect::type_for<NullInt16>()
        }
        "int32" => {
            return reflect::type_for<int32>()
        }
        "nullint32" => {
            return reflect::type_for<NullInt32>()
        }
        "string" => {
            return reflect::type_for<string>()
        }
        "nullstring" => {
            return reflect::type_for<NullString>()
        }
        "int64" => {
            return reflect::type_for<int64>()
        }
        "nullint64" => {
            return reflect::type_for<NullInt64>()
        }
        "float64" => {
            return reflect::type_for<float>()
        }
        "nullfloat64" => {
            return reflect::type_for<NullFloat64>()
        }
        "datetime" => {
            return reflect::type_for<time::Time>()
        }
        "any" => {
            return reflect::type_for<any>()
        }
    }
    panic("invalid fakedb column type of " + typ)
}
