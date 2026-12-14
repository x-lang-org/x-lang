// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package sql provides a generic interface around SQL (or SQL-like)
// databases.
//
// The sql package must be used in conjunction with a database driver.
// See https://golang.org/s/sqldrivers for a list of drivers.
//
// Drivers that do not support context cancellation will not return until
// after the query is completed.
//
// For usage examples, see the wiki page at
// https://golang.org/s/sqlwiki.

// Translated from go1.27.5 src/database/sql/sql.go
module sql

import context
import database.sql.driver
import database.sql.internal
import errors
import fmt
import io
import maps
import math.rand.v2 as rand
import reflect
import runtime
import slices
import strconv
import sync
import sync.atomic
import time
import unsafe as _

//go:linkname drivers_mu database/sql.driversMu
let mutable drivers_mu: sync::RWMutex

// drivers_inner should be an internal detail,
// but widely used packages access it using linkname.
// (It is extra wrong that they linkname drivers but not driversMu.)
// Notable members of the hall of shame include:
// - github.com/instana/go-sensor
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname drivers_inner database/sql.drivers
let mutable drivers_inner = ({string: driver::Driver})::new()

//go:linkname register database/sql.Register
// register makes a database driver available by the provided name.
// If Register is called twice with the same name or if driver is nil,
// it panics.
export function register(name: string, driver: driver::Driver) {
    drivers_mu.lock()
    defer drivers_mu.unlock()
    if driver == nil {
        panic("sql: Register driver is nil")
    }
    {
        let (_, dup) = drivers_inner[name]
        if dup {
            panic("sql: Register called twice for driver " + name)
        }
    }
    drivers_inner[name] = driver
}

//go:linkname unregister_all_drivers database/sql.unregisterAllDrivers
function unregister_all_drivers() {
    drivers_mu.lock()
    defer drivers_mu.unlock()
    drivers_inner = ({string: driver::Driver})::new()
}

//go:linkname drivers database/sql.Drivers
// drivers returns a sorted list of the names of the registered drivers.
export function drivers() -> [string] {
    drivers_mu.r_lock()
    defer drivers_mu.r_unlock()
    return slices::sorted(maps::keys(drivers_inner))
}

// A NamedArg is a named argument. NamedArg values may be used as
// arguments to `DB.query` or `DB.exec` and bind to the corresponding named
// parameter in the SQL statement.
// For a more concise way to create NamedArg values, see
// the `named` function.
export struct NamedArg {
    named_fields_required: struct {},
    export name: string,
    export value: any,
}

//go:linkname named database/sql.Named
// named provides a more concise way to create `NamedArg` values.
// Example usage:
// db.ExecContext(ctx, `
// delete from Invoice
// where
// TimeCreated < @end
// and TimeCreated >= @start;`,
// sql.Named("start", startTime),
// sql.Named("end", endTime),
// )
export function named(name: string, value: any) -> NamedArg {
    return NamedArg { name: name, value: value }
}

// IsolationLevel is the transaction isolation level used in `TxOptions`.
export type IsolationLevel = integer

export const LEVEL_DEFAULT: IsolationLevel = 0

export const LEVEL_READ_UNCOMMITTED: IsolationLevel = 1

export const LEVEL_READ_COMMITTED: IsolationLevel = 2

export const LEVEL_WRITE_COMMITTED: IsolationLevel = 3

export const LEVEL_REPEATABLE_READ: IsolationLevel = 4

export const LEVEL_SNAPSHOT: IsolationLevel = 5

export const LEVEL_SERIALIZABLE: IsolationLevel = 6

export const LEVEL_LINEARIZABLE: IsolationLevel = 7

// IsolationLevel.string returns the name of the transaction isolation level.
export function (i: IsolationLevel).string() -> string {
    when i is {
        LEVEL_DEFAULT => {
            return "Default"
        }
        LEVEL_READ_UNCOMMITTED => {
            return "Read Uncommitted"
        }
        LEVEL_READ_COMMITTED => {
            return "Read Committed"
        }
        LEVEL_WRITE_COMMITTED => {
            return "Write Committed"
        }
        LEVEL_REPEATABLE_READ => {
            return "Repeatable Read"
        }
        LEVEL_SNAPSHOT => {
            return "Snapshot"
        }
        LEVEL_SERIALIZABLE => {
            return "Serializable"
        }
        LEVEL_LINEARIZABLE => {
            return "Linearizable"
        }
        _ => {
            return "IsolationLevel(" + strconv::itoa(i as integer) + ")"
        }
    }
}

// TxOptions holds the transaction options to be used in `DB.begin_tx`.
export struct TxOptions {
    export isolation: IsolationLevel,
    export read_only: boolean,
}

// RawBytes is a byte slice that holds a reference to memory owned by
// the database itself. After a `Rows.scan` into a RawBytes, the slice is only
// valid until the next call to `Rows.next`, `Rows.scan`, or `Rows.close`.
export type RawBytes = [byte]

// NullString represents a string that may be null.
// NullString implements the `Scanner` interface so
// it can be used as a scan destination:
// var s NullString
// err := db.QueryRow("SELECT name FROM foo WHERE id=?", id).Scan(&s)
// ...
// if s.Valid {
// // use s.String
// } else {
// // NULL value
// }
export struct NullString {
    export string: string,
    export valid: boolean,
}

// NullString.scan implements the `Scanner` interface.
export function (mutable ns: &NullString).scan(value: any) -> Error {
    if value == nil {
        (ns.string, ns.valid) = ("", false)
        return nil
    }
    let err = convert_assign_inner(&ns.string, value)
    ns.valid = err == nil
    return err
}

// NullString.value implements the `driver::Valuer` interface.
export function (ns: NullString).value() -> (driver::Value, Error) {
    if not ns.valid {
        return (nil, nil)
    }
    return (ns.string, nil)
}

// NullInt64 represents an int64 that may be null.
// NullInt64 implements the `Scanner` interface so
// it can be used as a scan destination, similar to `NullString`.
export struct NullInt64 {
    export int64: int64,
    export valid: boolean,
}

// NullInt64.scan implements the `Scanner` interface.
export function (mutable n: &NullInt64).scan(value: any) -> Error {
    if value == nil {
        (n.int64, n.valid) = (0, false)
        return nil
    }
    let err = convert_assign_inner(&n.int64, value)
    n.valid = err == nil
    return err
}

// NullInt64.value implements the `driver::Valuer` interface.
export function (n: NullInt64).value() -> (driver::Value, Error) {
    if not n.valid {
        return (nil, nil)
    }
    return (n.int64, nil)
}

// NullInt32 represents an int32 that may be null.
// NullInt32 implements the `Scanner` interface so
// it can be used as a scan destination, similar to `NullString`.
export struct NullInt32 {
    export int32: int32,
    export valid: boolean,
}

// NullInt32.scan implements the `Scanner` interface.
export function (mutable n: &NullInt32).scan(value: any) -> Error {
    if value == nil {
        (n.int32, n.valid) = (0, false)
        return nil
    }
    let err = convert_assign_inner(&n.int32, value)
    n.valid = err == nil
    return err
}

// NullInt32.value implements the `driver::Valuer` interface.
export function (n: NullInt32).value() -> (driver::Value, Error) {
    if not n.valid {
        return (nil, nil)
    }
    return (n.int32 as int64, nil)
}

// NullInt16 represents an int16 that may be null.
// NullInt16 implements the `Scanner` interface so
// it can be used as a scan destination, similar to `NullString`.
export struct NullInt16 {
    export int16: int16,
    export valid: boolean,
}

// NullInt16.scan implements the `Scanner` interface.
export function (mutable n: &NullInt16).scan(value: any) -> Error {
    if value == nil {
        (n.int16, n.valid) = (0, false)
        return nil
    }
    let err = convert_assign_inner(&n.int16, value)
    n.valid = err == nil
    return err
}

// NullInt16.value implements the `driver::Valuer` interface.
export function (n: NullInt16).value() -> (driver::Value, Error) {
    if not n.valid {
        return (nil, nil)
    }
    return (n.int16 as int64, nil)
}

// NullByte represents a byte that may be null.
// NullByte implements the `Scanner` interface so
// it can be used as a scan destination, similar to `NullString`.
export struct NullByte {
    export byte: byte,
    export valid: boolean,
}

// NullByte.scan implements the `Scanner` interface.
export function (mutable n: &NullByte).scan(value: any) -> Error {
    if value == nil {
        (n.byte, n.valid) = (0, false)
        return nil
    }
    let err = convert_assign_inner(&n.byte, value)
    n.valid = err == nil
    return err
}

// NullByte.value implements the `driver::Valuer` interface.
export function (n: NullByte).value() -> (driver::Value, Error) {
    if not n.valid {
        return (nil, nil)
    }
    return (n.byte as int64, nil)
}

// NullFloat64 represents a float64 that may be null.
// NullFloat64 implements the `Scanner` interface so
// it can be used as a scan destination, similar to `NullString`.
export struct NullFloat64 {
    export float64: float,
    export valid: boolean,
}

// NullFloat64.scan implements the `Scanner` interface.
export function (mutable n: &NullFloat64).scan(value: any) -> Error {
    if value == nil {
        (n.float64, n.valid) = (0, false)
        return nil
    }
    let err = convert_assign_inner(&n.float64, value)
    n.valid = err == nil
    return err
}

// NullFloat64.value implements the `driver::Valuer` interface.
export function (n: NullFloat64).value() -> (driver::Value, Error) {
    if not n.valid {
        return (nil, nil)
    }
    return (n.float64, nil)
}

// NullBool represents a bool that may be null.
// NullBool implements the `Scanner` interface so
// it can be used as a scan destination, similar to `NullString`.
export struct NullBool {
    export bool: boolean,
    export valid: boolean,
}

// NullBool.scan implements the `Scanner` interface.
export function (mutable n: &NullBool).scan(value: any) -> Error {
    if value == nil {
        (n.bool, n.valid) = (false, false)
        return nil
    }
    let err = convert_assign_inner(&n.bool, value)
    n.valid = err == nil
    return err
}

// NullBool.value implements the `driver::Valuer` interface.
export function (n: NullBool).value() -> (driver::Value, Error) {
    if not n.valid {
        return (nil, nil)
    }
    return (n.bool, nil)
}

// NullTime represents a `time::Time` that may be null.
// NullTime implements the `Scanner` interface so
// it can be used as a scan destination, similar to `NullString`.
export struct NullTime {
    export time: time::Time,
    export valid: boolean,
}

// NullTime.scan implements the `Scanner` interface.
export function (mutable n: &NullTime).scan(value: any) -> Error {
    if value == nil {
        (n.time, n.valid) = (time::Time {}, false)
        return nil
    }
    let err = convert_assign_inner(&n.time, value)
    n.valid = err == nil
    return err
}

// NullTime.value implements the `driver::Valuer` interface.
export function (n: NullTime).value() -> (driver::Value, Error) {
    if not n.valid {
        return (nil, nil)
    }
    return (n.time, nil)
}

// Null represents a value that may be null.
// Null implements the `Scanner` interface so
// it can be used as a scan destination:
// var s Null[string]
// err := db.QueryRow("SELECT name FROM foo WHERE id=?", id).Scan(&s)
// ...
// if s.Valid {
// // use s.V
// } else {
// // NULL value
// }
// T should be one of the types accepted by `driver::Value`.
export struct Null<T> {
    export v: T,
    export valid: boolean,
}

export function (mutable n: &Null<T>).scan(value: any) -> Error {
    if value == nil {
        (n.v, n.valid) = (*(&T::zero()), false)
        return nil
    }
    let err = convert_assign_inner(&n.v, value)
    n.valid = err == nil
    return err
}

export function (n: Null<T>).value() -> (driver::Value, Error) {
    if not n.valid {
        return (nil, nil)
    }
    let mutable v = n.v as any
    {
        let (valuer, ok) = try_as<driver::Valuer>(v)
        if ok {
            let (val, err) = call_valuer_value(valuer)
            if err != nil {
                return (val, err)
            }
            v = val
        }
    }
    return driver::default_parameter_converter.convert_value(v)
}

// Scanner is an interface used by `Rows.scan`.
export interface Scanner {
    function scan(src: any) -> Error
}

// Out may be used to retrieve OUTPUT value parameters from stored procedures.
// Not all drivers and databases support OUTPUT value parameters.
// Example usage:
// var outArg string
// _, err := db.ExecContext(ctx, "ProcName", sql.Named("Arg1", sql.Out{Dest: &outArg}))
export struct Out {
    named_fields_required: struct {},
    export dest: any,
    export in: boolean,
}

//go:linkname err_no_rows database/sql.ErrNoRows
// err_no_rows is returned by `Row.scan` when `DB.query_row` doesn't return a
// row. In such a case, QueryRow returns a placeholder `&Row` value that
// defers this error until a Scan.
export let err_no_rows = errors::new("sql: no rows in result set")

// DB is a database handle representing a pool of zero or more
// underlying connections. It's safe for concurrent use by multiple
// tasks.
// The sql package creates and frees connections automatically; it
// also maintains a free pool of idle connections. If the database has
// a concept of per-connection state, such state can be reliably observed
// within a transaction (`Tx`) or connection (`Conn`). Once `DB.begin` is called, the
// returned `Tx` is bound to a single connection. Once `Tx.commit` or
// `Tx.rollback` is called on the transaction, that transaction's
// connection is returned to `DB`'s idle connection pool. The pool size
// can be controlled with `DB.set_max_idle_conns`.
export struct DB {
    wait_duration: atomic::Int64,
    connector: driver::Connector,
    num_closed: atomic::Uint64,
    mu: sync::Mutex,
    free_conn: [&DriverConn],
    conn_requests: ConnRequestSet,
    num_open: integer,
    opener_ch: Channel<struct {}>,
    closed: boolean,
    dep: {FinalCloser: DepSet},
    last_put: {&DriverConn: string},
    max_idle_count: integer,
    max_open: integer,
    max_lifetime: time::Duration,
    max_idle_time: time::Duration,
    cleaner_ch: Channel<struct {}>,
    wait_count: int64,
    max_idle_closed: int64,
    max_idle_time_closed: int64,
    max_lifetime_closed: int64,
    stop: () -> unit,
}

// ConnReuseStrategy determines how (*DB).conn returns database connections.
type ConnReuseStrategy = uint8

// ALWAYS_NEW_CONN forces a new connection to the database.
const ALWAYS_NEW_CONN: ConnReuseStrategy = 0

// CACHED_OR_NEW_CONN returns a cached connection, if available, else waits
// for one to become available (if MaxOpenConns has been reached) or
// creates a new database connection.
const CACHED_OR_NEW_CONN: ConnReuseStrategy = 1

// DriverConn wraps a driver.Conn with a mutex, to
// be held during all calls into the Conn. (including any calls onto
// interfaces returned via that Conn, such as calls on Tx, Stmt,
// Result, Rows)
struct DriverConn {
    db: &DB,
    created_at: time::Time,
    export mutex: sync::Mutex,
    ci: driver::Conn,
    need_reset: boolean,
    closed: boolean,
    final_closed: boolean,
    open_stmt: {&DriverStmt: boolean},
    in_use: boolean,
    dbmu_closed: boolean,
    returned_at: time::Time,
    on_put: [() -> unit],
}

export function (self_recv: &DriverConn).lock() {
    self_recv.mutex.lock()
}

export function (self_recv: &DriverConn).try_lock() -> boolean {
    return self_recv.mutex.try_lock()
}

export function (self_recv: &DriverConn).unlock() {
    self_recv.mutex.unlock()
}

function (mutable dc: &DriverConn).release_conn(err: Error) {
    dc.db.put_conn(dc, err, true)
}

function (mutable dc: &DriverConn).remove_open_stmt(ds: &DriverStmt) {
    dc.mutex.lock()
    defer dc.mutex.unlock()
    dc.open_stmt.remove(ds)
}

function (dc: &DriverConn).expired(timeout: time::Duration) -> boolean {
    if timeout <= 0 {
        return false
    }
    return dc.created_at.add(timeout).before(time::now())
}

// DriverConn.reset_session checks if the driver connection needs the
// session to be reset and if required, resets it.
function (mutable dc: &DriverConn).reset_session(ctx: context::Context) -> Error {
    dc.mutex.lock()
    defer dc.mutex.unlock()
    if not dc.need_reset {
        return nil
    }
    {
        let (cr, ok) = try_as<driver::SessionResetter>(dc.ci)
        if ok {
            return cr.reset_session(ctx)
        }
    }
    return nil
}

// DriverConn.validate_connection checks if the connection is valid and can
// still be used. It also marks the session for reset if required.
function (mutable dc: &DriverConn).validate_connection(needs_reset: boolean) -> boolean {
    dc.mutex.lock()
    defer dc.mutex.unlock()
    if needs_reset {
        dc.need_reset = true
    }
    {
        let (cv, ok) = try_as<driver::Validator>(dc.ci)
        if ok {
            return cv.is_valid()
        }
    }
    return true
}

// DriverConn.prepare_locked prepares the query on dc. When cg == nil the dc must keep track of
// the prepared statements in a pool.
function (mutable dc: &DriverConn).prepare_locked(ctx: context::Context, cg: StmtConnGrabber, query: string) -> (&DriverStmt, Error) {
    let (si, err) = ctx_driver_prepare(ctx, dc.ci, query)
    if err != nil {
        return (nil, err)
    }
    let ds = &DriverStmt { locker: dc, si: si }
    if cg != nil {
        return (ds, nil)
    }
    if dc.open_stmt == nil {
        dc.open_stmt = ({&DriverStmt: boolean})::new()
    }
    dc.open_stmt[ds] = true
    return (ds, nil)
}

// the dc.db's Mutex is held.
function (mutable dc: &DriverConn).close_db_locked() -> () -> Error {
    dc.mutex.lock()
    defer dc.mutex.unlock()
    if dc.closed {
        return function() -> Error {
            return errors::new("sql: duplicate driverConn close")
        }
    }
    dc.closed = true
    return dc.db.remove_dep_locked(dc, dc)
}

export function (mutable dc: &DriverConn).close() -> Error {
    dc.mutex.lock()
    if dc.closed {
        dc.mutex.unlock()
        return errors::new("sql: duplicate driverConn close")
    }
    dc.closed = true
    dc.mutex.unlock()
    dc.db.mu.lock()
    dc.dbmu_closed = true
    let fn = dc.db.remove_dep_locked(dc, dc)
    dc.db.mu.unlock()
    return fn()
}

function (mutable dc: &DriverConn).final_close() -> Error {
    let mutable err: Error = nil
    let mutable open_stmt: [&DriverStmt] = nil
    with_lock(dc, function() {
        open_stmt = ([&DriverStmt])::with_capacity(dc.open_stmt.length())
        for ds in dc.open_stmt.keys() {
            open_stmt = open_stmt.appending(ds)
        }
        dc.open_stmt = nil
    })
    for ds in open_stmt {
        ds.close()
    }
    with_lock(dc, function() {
        dc.final_closed = true
        err = dc.ci.close()
        dc.ci = nil
    })
    dc.db.mu.lock()
    dc.db.num_open -= 1
    dc.db.maybe_open_new_connections()
    dc.db.mu.unlock()
    dc.db.num_closed.add(1)
    return err
}

// DriverStmt associates a driver.Stmt with the
// *driverConn from which it came, so the driverConn's lock can be
// held during calls.
struct DriverStmt {
    export locker: sync::Locker,
    si: driver::Stmt,
    closed: boolean,
    close_err: Error,
}

export function (self_recv: DriverStmt).lock() {
    self_recv.locker.lock()
}

export function (self_recv: DriverStmt).unlock() {
    self_recv.locker.unlock()
}

// DriverStmt.close ensures driver.Stmt is only closed once and always returns the same
// result.
export function (mutable ds: &DriverStmt).close() -> Error {
    ds.locker.lock()
    defer ds.locker.unlock()
    if ds.closed {
        return ds.close_err
    }
    ds.closed = true
    ds.close_err = ds.si.close()
    return ds.close_err
}

// DepSet is a finalCloser's outstanding dependencies
type DepSet = {any: boolean}

// The finalCloser interface is used by (*DB).addDep and related
// dependency reference counting.
interface FinalCloser {
    private function final_close() -> Error
}

// DB.add_dep notes that x now depends on dep, and x's finalClose won't be
// called until all of x's dependencies are removed with removeDep.
function (mutable db: &DB).add_dep(x: FinalCloser, dep: any) {
    db.mu.lock()
    defer db.mu.unlock()
    db.add_dep_locked(x, dep)
}

function (mutable db: &DB).add_dep_locked(x: FinalCloser, dep: any) {
    if db.dep == nil {
        db.dep = ({FinalCloser: DepSet})::new()
    }
    let mutable xdep = db.dep[x]
    if xdep == nil {
        xdep = DepSet::new()
        db.dep[x] = xdep
    }
    xdep[dep] = true
}

// DB.remove_dep notes that x no longer depends on dep.
// If x still has dependencies, nil is returned.
// If x no longer has any dependencies, its finalClose method will be
// called and its error value will be returned.
function (mutable db: &DB).remove_dep(x: FinalCloser, dep: any) -> Error {
    db.mu.lock()
    let fn = db.remove_dep_locked(x, dep)
    db.mu.unlock()
    return fn()
}

function (db: &DB).remove_dep_locked(x: FinalCloser, dep: any) -> () -> Error {
    let (xdep, ok) = db.dep[x]
    if not ok {
        panic(fmt::sprintf("unpaired removeDep: no deps for %T", x))
    }
    let l0 = xdep.length()
    xdep.remove(dep)
    when xdep.length() is {
        l0 => {
            panic(fmt::sprintf("unpaired removeDep: no %T dep on %T", dep, x))
        }
        0 => {
            db.dep.remove(x)
            return x.final_close
        }
        _ => {
            return function() -> Error {
                return nil
            }
        }
    }
}

//go:linkname connection_request_queue_size database/sql.connectionRequestQueueSize
// This is the size of the connectionOpener request chan (DB.openerCh).
// This value should be larger than the maximum typical value
// used for DB.maxOpen. If maxOpen is significantly larger than
// connectionRequestQueueSize then it is possible for ALL calls into the *DB
// to block until the connectionOpener can satisfy the backlog of requests.
let connection_request_queue_size = 1000000

struct DsnConnector {
    dsn: string,
    driver_field: driver::Driver,
}

export function (t: DsnConnector).connect(_: context::Context) -> (driver::Conn, Error) {
    return t.driver_field.open(t.dsn)
}

export function (t: DsnConnector).driver() -> driver::Driver {
    return t.driver_field
}

//go:linkname open_db database/sql.OpenDB
// open_db opens a database using a `driver::Connector`, allowing drivers to
// bypass a string based data source name.
// Most users will open a database via a driver-specific connection
// helper function that returns a `&DB`. No database drivers are included
// in the Go standard library. See https://golang.org/s/sqldrivers for
// a list of third-party drivers.
// OpenDB may just validate its arguments without creating a connection
// to the database. To verify that the data source name is valid, call
// `DB.ping`.
// The returned `DB` is safe for concurrent use by multiple tasks
// and maintains its own pool of idle connections. Thus, the OpenDB
// function should be called just once. It is rarely necessary to
// close a `DB`.
export function open_db(c: driver::Connector) -> &DB {
    let (ctx, cancel) = context::with_cancel(context::background())
    let mutable db = &DB {
        connector: c,
        opener_ch: Channel<struct {}>::new(connection_request_queue_size),
        last_put: ({&DriverConn: string})::new(),
        stop: cancel,
    }
    concurrently { db.connection_opener(ctx) }
    return db
}

//go:linkname open database/sql.Open
// open opens a database specified by its database driver name and a
// driver-specific data source name, usually consisting of at least a
// database name and connection information.
// Most users will open a database via a driver-specific connection
// helper function that returns a `&DB`. No database drivers are included
// in the Go standard library. See https://golang.org/s/sqldrivers for
// a list of third-party drivers.
// Open may just validate its arguments without creating a connection
// to the database. To verify that the data source name is valid, call
// `DB.ping`.
// The returned `DB` is safe for concurrent use by multiple tasks
// and maintains its own pool of idle connections. Thus, the Open
// function should be called just once. It is rarely necessary to
// close a `DB`.
export function open(driver_name: string, data_source_name: string) -> (&DB, Error) {
    drivers_mu.r_lock()
    let (driveri, ok) = drivers_inner[driver_name]
    drivers_mu.r_unlock()
    if not ok {
        return (nil, fmt::errorf("sql: unknown driver %q (forgotten import?)", driver_name))
    }
    {
        let (driver_ctx, ok) = try_as<driver::DriverContext>(driveri)
        if ok {
            let (connector, err) = driver_ctx.open_connector(data_source_name)
            if err != nil {
                return (nil, err)
            }
            return (open_db(connector), nil)
        }
    }
    return (open_db(DsnConnector { dsn: data_source_name, driver_field: driveri }), nil)
}

function (db: &DB).ping_dc(ctx: context::Context, dc: &DriverConn, release: (Error) -> unit) -> Error {
    let mutable err: Error = nil
    {
        let (pinger, ok) = try_as<driver::Pinger>(dc.ci)
        if ok {
            with_lock(dc, function() {
                err = pinger.ping(ctx)
            })
        }
    }
    release(err)
    return err
}

// DB.ping_context verifies a connection to the database is still alive,
// establishing a connection if necessary.
export function (mutable db: &DB).ping_context(ctx: context::Context) -> Error {
    let mutable dc: &DriverConn = nil
    let mutable err: Error = nil
    err = db.retry(function(strategy: ConnReuseStrategy) -> Error {
        (dc, err) = db.conn_inner(ctx, strategy)
        return err
    })
    if err != nil {
        return err
    }
    return db.ping_dc(ctx, dc, dc.release_conn)
}

// DB.ping verifies a connection to the database is still alive,
// establishing a connection if necessary.
// Ping uses `context::background` internally; to specify the context, use
// `DB.ping_context`.
export function (mutable db: &DB).ping() -> Error {
    return db.ping_context(context::background())
}

// DB.close closes the database and prevents new queries from starting.
// Close then waits for all queries that have started processing on the server
// to finish.
// It is rare to Close a `DB`, as the `DB` handle is meant to be
// long-lived and shared between many tasks.
export function (mutable db: &DB).close() -> Error {
    db.mu.lock()
    if db.closed {
        db.mu.unlock()
        return nil
    }
    if db.cleaner_ch != nil {
        db.cleaner_ch.close()
    }
    let mutable err: Error = nil
    let mutable fns = ([() -> Error])::with_capacity(db.free_conn.length())
    for dc in db.free_conn {
        fns = fns.appending(dc.close_db_locked())
    }
    db.free_conn = nil
    db.closed = true
    db.conn_requests.close_and_remove_all()
    db.mu.unlock()
    for fn in fns {
        let err1 = fn()
        if err1 != nil {
            err = err1
        }
    }
    db.stop()
    {
        let (c, ok) = try_as<io::Closer>(db.connector)
        if ok {
            let err1 = c.close()
            if err1 != nil {
                err = err1
            }
        }
    }
    return err
}

const DEFAULT_MAX_IDLE_CONNS = 2

function (db: &DB).max_idle_conns_locked() -> integer {
    let n = db.max_idle_count
    when {
        n == 0 => {
            return DEFAULT_MAX_IDLE_CONNS
        }
        n < 0 => {
            return 0
        }
        _ => {
            return n
        }
    }
}

function (db: &DB).shortest_idle_time_locked() -> time::Duration {
    if db.max_idle_time <= 0 {
        return db.max_lifetime
    }
    if db.max_lifetime <= 0 {
        return db.max_idle_time
    }
    return min(db.max_idle_time, db.max_lifetime)
}

// DB.set_max_idle_conns sets the maximum number of connections in the idle
// connection pool.
// If MaxOpenConns is greater than 0 but less than the new MaxIdleConns,
// then the new MaxIdleConns will be reduced to match the MaxOpenConns limit.
// If n <= 0, no idle connections are retained.
// The default max idle connections is currently 2. This may change in
// a future release.
export function (mutable db: &DB).set_max_idle_conns(n: integer) {
    db.mu.lock()
    if n > 0 {
        db.max_idle_count = n
    } else {
        db.max_idle_count = -1
    }
    if db.max_open > 0 and db.max_idle_conns_locked() > db.max_open {
        db.max_idle_count = db.max_open
    }
    let mutable closing: [&DriverConn] = nil
    let idle_count = db.free_conn.length()
    let max_idle = db.max_idle_conns_locked()
    if idle_count > max_idle {
        closing = db.free_conn[max_idle..]
        db.free_conn = db.free_conn[..<max_idle]
    }
    db.max_idle_closed += closing.length() as int64
    db.mu.unlock()
    for c in closing {
        c.close()
    }
}

// DB.set_max_open_conns sets the maximum number of open connections to the database.
// If MaxIdleConns is greater than 0 and the new MaxOpenConns is less than
// MaxIdleConns, then MaxIdleConns will be reduced to match the new
// MaxOpenConns limit.
// If n <= 0, then there is no limit on the number of open connections.
// The default is 0 (unlimited).
export function (mutable db: &DB).set_max_open_conns(n: integer) {
    db.mu.lock()
    db.max_open = n
    if n < 0 {
        db.max_open = 0
    }
    let sync_max_idle = db.max_open > 0 and db.max_idle_conns_locked() > db.max_open
    db.mu.unlock()
    if sync_max_idle {
        db.set_max_idle_conns(n)
    }
}

// DB.set_conn_max_lifetime sets the maximum amount of time a connection may be reused.
// Expired connections may be closed lazily before reuse.
// If d <= 0, connections are not closed due to a connection's age.
export function (mutable db: &DB).set_conn_max_lifetime(mutable d: time::Duration) {
    if d < 0 {
        d = 0
    }
    db.mu.lock()
    if d > 0 and d < db.shortest_idle_time_locked() and db.cleaner_ch != nil {
        wait race {
            db.cleaner_ch.send(struct {}) => {
            }
            _ => {
            }
        }
    }
    db.max_lifetime = d
    db.start_cleaner_locked()
    db.mu.unlock()
}

// DB.set_conn_max_idle_time sets the maximum amount of time a connection may be idle.
// Expired connections may be closed lazily before reuse.
// If d <= 0, connections are not closed due to a connection's idle time.
export function (mutable db: &DB).set_conn_max_idle_time(mutable d: time::Duration) {
    if d < 0 {
        d = 0
    }
    db.mu.lock()
    defer db.mu.unlock()
    if d > 0 and d < db.shortest_idle_time_locked() and db.cleaner_ch != nil {
        wait race {
            db.cleaner_ch.send(struct {}) => {
            }
            _ => {
            }
        }
    }
    db.max_idle_time = d
    db.start_cleaner_locked()
}

// DB.start_cleaner_locked starts connectionCleaner if needed.
function (mutable db: &DB).start_cleaner_locked() {
    if (db.max_lifetime > 0 or db.max_idle_time > 0) and db.num_open > 0 and db.cleaner_ch == nil {
        db.cleaner_ch = Channel<struct {}>::new(1)
        concurrently { db.connection_cleaner(db.shortest_idle_time_locked()) }
    }
}

function (mutable db: &DB).connection_cleaner(mutable d: time::Duration) {
    const MIN_INTERVAL = time::SECOND
    if d < MIN_INTERVAL {
        d = MIN_INTERVAL
    }
    let mutable t = time::new_timer(d)
    loop {
        wait race {
            t.c.receive() => {
            }
            db.cleaner_ch.receive() => {
            }
        }
        db.mu.lock()
        d = db.shortest_idle_time_locked()
        if db.closed or db.num_open == 0 or d <= 0 {
            db.cleaner_ch = nil
            db.mu.unlock()
            return
        }
        let (mutable d, closing) = db.connection_cleaner_run_locked(d)
        db.mu.unlock()
        for c in closing {
            c.close()
        }
        if d < MIN_INTERVAL {
            d = MIN_INTERVAL
        }
        if not t.stop() {
            wait race {
                t.c.receive() => {
                }
                _ => {
                }
            }
        }
        t.reset(d)
    }
}

// DB.connection_cleaner_run_locked removes connections that should be closed from
// freeConn and returns them along side an updated duration to the next check
// if a quicker check is required to ensure connections are checked appropriately.
function (mutable db: &DB).connection_cleaner_run_locked(mutable d: time::Duration) -> (time::Duration, [&DriverConn]) {
    let mutable idle_closing: int64 = 0
    let mutable closing: [&DriverConn] = nil
    if db.max_idle_time > 0 {
        let idle_since = time::now().add(-db.max_idle_time)
        let last = db.free_conn.length() - 1
        {
            let mutable i = last
            while i >= 0 {
                let c = db.free_conn[i]
                if c.returned_at.before(idle_since) {
                    i += 1
                    closing = db.free_conn[..<i].clip()
                    db.free_conn = db.free_conn[i..]
                    idle_closing = closing.length() as int64
                    db.max_idle_time_closed += idle_closing
                    break
                }
                i -= 1
            }
        }
        if db.free_conn.length() > 0 {
            let c = db.free_conn[0]
            {
                let d2 = c.returned_at.sub(idle_since)
                if d2 < d {
                    d = d2
                }
            }
        }
    }
    if db.max_lifetime > 0 {
        let expired_since = time::now().add(-db.max_lifetime)
        {
            let mutable i = 0
            while i < db.free_conn.length() {
                let c = db.free_conn[i]
                if c.created_at.before(expired_since) {
                    closing = closing.appending(c)
                    let last = db.free_conn.length() - 1
                    db.free_conn[i..].copy_from(db.free_conn[i + 1..])
                    db.free_conn[last] = nil
                    db.free_conn = db.free_conn[..<last]
                    i -= 1
                } else {
                    {
                        let d2 = c.created_at.sub(expired_since)
                        if d2 < d {
                            d = d2
                        }
                    }
                }
                i += 1
            }
        }
        db.max_lifetime_closed += (closing.length() as int64) - idle_closing
    }
    return (d, closing)
}

// DBStats contains database statistics.
export struct DBStats {
    export max_open_connections: integer,
    export open_connections: integer,
    export in_use: integer,
    export idle: integer,
    export wait_count: int64,
    export wait_duration: time::Duration,
    export max_idle_closed: int64,
    export max_idle_time_closed: int64,
    export max_lifetime_closed: int64,
}

// DB.stats returns database statistics.
export function (mutable db: &DB).stats() -> DBStats {
    let wait = db.wait_duration.load()
    db.mu.lock()
    defer db.mu.unlock()
    let stats = DBStats {
        max_open_connections: db.max_open,
        idle: db.free_conn.length(),
        open_connections: db.num_open,
        in_use: db.num_open - db.free_conn.length(),
        wait_count: db.wait_count,
        wait_duration: wait as time::Duration,
        max_idle_closed: db.max_idle_closed,
        max_idle_time_closed: db.max_idle_time_closed,
        max_lifetime_closed: db.max_lifetime_closed,
    }
    return stats
}

// Assumes db.mu is locked.
// If there are connRequests and the connection limit hasn't been reached,
// then tell the connectionOpener to open new connections.
function (mutable db: &DB).maybe_open_new_connections() {
    let mutable num_requests = db.conn_requests.len()
    if db.max_open > 0 {
        let num_can_open = db.max_open - db.num_open
        if num_requests > num_can_open {
            num_requests = num_can_open
        }
    }
    while num_requests > 0 {
        db.num_open += 1
        num_requests -= 1
        if db.closed {
            return
        }
        db.opener_ch.send(struct {})
    }
}

// Runs in a separate task, opens new connections when requested.
function (mutable db: &DB).connection_opener(ctx: context::Context) {
    loop {
        wait race {
            ctx.done().receive() => {
                return
            }
            db.opener_ch.receive() => {
                db.open_new_connection(ctx)
            }
        }
    }
}

// Open one new connection
function (mutable db: &DB).open_new_connection(ctx: context::Context) {
    let (ci, err) = db.connector.connect(ctx)
    db.mu.lock()
    defer db.mu.unlock()
    if db.closed {
        if err == nil {
            ci.close()
        }
        db.num_open -= 1
        return
    }
    if err != nil {
        db.num_open -= 1
        db.put_conn_db_locked(nil, err)
        db.maybe_open_new_connections()
        return
    }
    let dc = &DriverConn { db: db, created_at: time::now(), returned_at: time::now(), ci: ci }
    if db.put_conn_db_locked(dc, err) {
        db.add_dep_locked(dc, dc)
    } else {
        db.num_open -= 1
        ci.close()
    }
}

// ConnRequest represents one request for a new connection
// When there are no idle connections available, DB.conn will create
// a new connRequest and put it on the db.connRequests list.
struct ConnRequest {
    conn: &DriverConn,
    err: Error,
}

//go:linkname err_db_closed database/sql.errDBClosed
let err_db_closed = errors::new("sql: database is closed")

// DB.conn_inner returns a newly-opened or cached *driverConn.
function (mutable db: &DB).conn_inner(ctx: context::Context, strategy: ConnReuseStrategy) -> (&DriverConn, Error) {
    db.mu.lock()
    if db.closed {
        db.mu.unlock()
        return (nil, err_db_closed)
    }
    wait race {
        _ => {
        }
        ctx.done().receive() => {
            db.mu.unlock()
            return (nil, ctx.err())
        }
    }
    let lifetime = db.max_lifetime
    let last = db.free_conn.length() - 1
    if strategy == CACHED_OR_NEW_CONN and last >= 0 {
        let mutable conn = db.free_conn[last]
        db.free_conn = db.free_conn[..<last]
        conn.in_use = true
        if conn.expired(lifetime) {
            db.max_lifetime_closed += 1
            db.mu.unlock()
            conn.close()
            return (nil, driver::err_bad_conn)
        }
        db.mu.unlock()
        {
            let err = conn.reset_session(ctx)
            if errors::is(err, driver::err_bad_conn) {
                conn.close()
                return (nil, err)
            }
        }
        return (conn, nil)
    }
    if db.max_open > 0 and db.num_open >= db.max_open {
        let req = Channel<ConnRequest>::new(1)
        let del_handle = db.conn_requests.add(req)
        db.wait_count += 1
        db.mu.unlock()
        let wait_start = time::now()
        wait race {
            ctx.done().receive() => {
                db.mu.lock()
                let deleted = db.conn_requests.delete(del_handle)
                db.mu.unlock()
                db.wait_duration.add(time::since(wait_start) as int64)
                if not deleted {
                    wait race {
                        _ => {
                        }
                        let (ret, ok) = req.receive() => {
                            if ok and ret.conn != nil {
                                db.put_conn(ret.conn, ret.err, false)
                            }
                        }
                    }
                }
                return (nil, ctx.err())
            }
            let (mutable ret, ok) = req.receive() => {
                db.wait_duration.add(time::since(wait_start) as int64)
                if not ok {
                    return (nil, err_db_closed)
                }
                if strategy == CACHED_OR_NEW_CONN and ret.err == nil and ret.conn.expired(lifetime) {
                    db.mu.lock()
                    db.max_lifetime_closed += 1
                    db.mu.unlock()
                    ret.conn.close()
                    return (nil, driver::err_bad_conn)
                }
                if ret.conn == nil {
                    return (nil, ret.err)
                }
                {
                    let err = ret.conn.reset_session(ctx)
                    if errors::is(err, driver::err_bad_conn) {
                        ret.conn.close()
                        return (nil, err)
                    }
                }
                return (ret.conn, ret.err)
            }
        }
    }
    db.num_open += 1
    db.mu.unlock()
    let (ci, err) = db.connector.connect(ctx)
    if err != nil {
        db.mu.lock()
        db.num_open -= 1
        db.maybe_open_new_connections()
        db.mu.unlock()
        return (nil, err)
    }
    db.mu.lock()
    let dc = &DriverConn { db: db, created_at: time::now(), returned_at: time::now(), ci: ci, in_use: true }
    db.add_dep_locked(dc, dc)
    db.mu.unlock()
    return (dc, nil)
}

//go:linkname put_conn_hook database/sql.putConnHook
// put_conn_hook is a hook for testing.
let mutable put_conn_hook: (&DB, &DriverConn) -> unit

// DB.note_unused_driver_statement notes that ds is no longer used and should
// be closed whenever possible (when c is next not in use), unless c is
// already closed.
function (mutable db: &DB).note_unused_driver_statement(mutable c: &DriverConn, mutable ds: &DriverStmt) {
    db.mu.lock()
    defer db.mu.unlock()
    if c.in_use {
        c.on_put = c.on_put.appending(function() {
            ds.close()
        })
    } else {
        c.mutex.lock()
        let fc = c.final_closed
        c.mutex.unlock()
        if not fc {
            ds.close()
        }
    }
}

// DEBUG_GET_PUT determines whether getConn & putConn calls' stack traces
// are returned for more verbose crashes.
const DEBUG_GET_PUT = false

// DB.put_conn adds a connection to the db's free pool.
// err is optionally the last error that occurred on this connection.
function (mutable db: &DB).put_conn(mutable dc: &DriverConn, mutable err: Error, reset_session: boolean) {
    if not errors::is(err, driver::err_bad_conn) {
        if not dc.validate_connection(reset_session) {
            err = driver::err_bad_conn
        }
    }
    db.mu.lock()
    if not dc.in_use {
        db.mu.unlock()
        if DEBUG_GET_PUT {
            fmt::printf("putConn(%v) DUPLICATE was: %s\n\nPREVIOUS was: %s", dc, stack(), db.last_put[dc])
        }
        panic("sql: connection returned that was never out")
    }
    if not errors::is(err, driver::err_bad_conn) and dc.expired(db.max_lifetime) {
        db.max_lifetime_closed += 1
        err = driver::err_bad_conn
    }
    if DEBUG_GET_PUT {
        db.last_put[dc] = stack()
    }
    dc.in_use = false
    dc.returned_at = time::now()
    for fn in dc.on_put {
        fn()
    }
    dc.on_put = nil
    if errors::is(err, driver::err_bad_conn) {
        db.maybe_open_new_connections()
        db.mu.unlock()
        dc.close()
        return
    }
    if put_conn_hook != nil {
        put_conn_hook(db, dc)
    }
    let added = db.put_conn_db_locked(dc, nil)
    db.mu.unlock()
    if not added {
        dc.close()
        return
    }
}

// Satisfy a connRequest or put the driverConn in the idle pool and return true
// or return false.
// putConnDBLocked will satisfy a connRequest if there is one, or it will
// return the *driverConn to the freeConn list if err == nil and the idle
// connection limit will not be exceeded.
// If err != nil, the value of dc is ignored.
// If err == nil, then dc must not equal nil.
// If a connRequest was fulfilled or the *driverConn was placed in the
// freeConn list, then true is returned, otherwise false is returned.
function (mutable db: &DB).put_conn_db_locked(mutable dc: &DriverConn, err: Error) -> boolean {
    if db.closed {
        return false
    }
    if db.max_open > 0 and db.num_open > db.max_open {
        return false
    }
    {
        let (req, ok) = db.conn_requests.take_random()
        if ok {
            if err == nil {
                dc.in_use = true
            }
            req.send(ConnRequest { conn: dc, err: err })
            return true
        } else if err == nil and not db.closed {
            if db.max_idle_conns_locked() > db.free_conn.length() {
                db.free_conn = db.free_conn.appending(dc)
                db.start_cleaner_locked()
                return true
            }
            db.max_idle_closed += 1
        }
    }
    return false
}

// MAX_BAD_CONN_RETRIES is the number of maximum retries if the driver returns
// driver.ErrBadConn to signal a broken connection before forcing a new
// connection to be opened.
const MAX_BAD_CONN_RETRIES = 2

function (db: &DB).retry(fn: (ConnReuseStrategy) -> Error) -> Error {
    {
        let mutable i = 0 as int64
        while i < MAX_BAD_CONN_RETRIES {
            let err = fn(CACHED_OR_NEW_CONN)
            if err == nil or not errors::is(err, driver::err_bad_conn) {
                return err
            }
            i += 1
        }
    }
    return fn(ALWAYS_NEW_CONN)
}

// DB.prepare_context creates a prepared statement for later queries or executions.
// Multiple queries or executions may be run concurrently from the
// returned statement.
// The caller must call the statement's `&Stmt.close` method
// when the statement is no longer needed.
// The provided context is used for the preparation of the statement, not for the
// execution of the statement.
export function (mutable db: &DB).prepare_context(ctx: context::Context, query: string) -> (&Stmt, Error) {
    let mutable stmt: &Stmt = nil
    let mutable err: Error = nil
    err = db.retry(function(strategy: ConnReuseStrategy) -> Error {
        (stmt, err) = db.prepare_inner(ctx, query, strategy)
        return err
    })
    return (stmt, err)
}

// DB.prepare creates a prepared statement for later queries or executions.
// Multiple queries or executions may be run concurrently from the
// returned statement.
// The caller must call the statement's `&Stmt.close` method
// when the statement is no longer needed.
// Prepare uses `context::background` internally; to specify the context, use
// `DB.prepare_context`.
export function (mutable db: &DB).prepare(query: string) -> (&Stmt, Error) {
    return db.prepare_context(context::background(), query)
}

function (mutable db: &DB).prepare_inner(ctx: context::Context, query: string, strategy: ConnReuseStrategy) -> (&Stmt, Error) {
    let (dc, err) = db.conn_inner(ctx, strategy)
    if err != nil {
        return (nil, err)
    }
    return db.prepare_dc(ctx, dc, dc.release_conn, nil, query)
}

// DB.prepare_dc prepares a query on the driverConn and calls release before
// returning. When cg == nil it implies that a connection pool is used, and
// when cg != nil only a single driver connection is used.
function (mutable db: &DB).prepare_dc(ctx: context::Context, mutable dc: &DriverConn, release: (Error) -> unit, cg: StmtConnGrabber, query: string) -> (&Stmt, Error) {
    let mutable ds: &DriverStmt = nil
    let mutable err: Error = nil
    defer function() {
        release(err)
    }()
    with_lock(dc, function() {
        (ds, err) = dc.prepare_locked(ctx, cg, query)
    })
    if err != nil {
        return (nil, err)
    }
    let mutable stmt = &Stmt { db: db, query_field: query, cg: cg, cgds: ds }
    if cg == nil {
        stmt.css = [ConnStmt { dc: dc, ds: ds }]
        stmt.last_num_closed = db.num_closed.load()
        db.add_dep(stmt, stmt)
    }
    return (stmt, nil)
}

// DB.exec_context executes a query without returning any rows.
// The args are for any placeholder parameters in the query.
export function (mutable db: &DB).exec_context(ctx: context::Context, query: string, args: [any]...) -> (Result, Error) {
    let mutable res: Result = nil
    let mutable err: Error = nil
    err = db.retry(function(strategy: ConnReuseStrategy) -> Error {
        (res, err) = db.exec_inner(ctx, query, args, strategy)
        return err
    })
    return (res, err)
}

// DB.exec executes a query without returning any rows.
// The args are for any placeholder parameters in the query.
// Exec uses `context::background` internally; to specify the context, use
// `DB.exec_context`.
export function (mutable db: &DB).exec(query: string, args: [any]...) -> (Result, Error) {
    return db.exec_context(context::background(), query, args...)
}

function (mutable db: &DB).exec_inner(ctx: context::Context, query: string, args: [any], strategy: ConnReuseStrategy) -> (Result, Error) {
    let (dc, err) = db.conn_inner(ctx, strategy)
    if err != nil {
        return (nil, err)
    }
    return db.exec_dc(ctx, dc, dc.release_conn, query, args)
}

function (db: &DB).exec_dc(ctx: context::Context, dc: &DriverConn, release: (Error) -> unit, query: string, args: [any]) -> (Result, Error) {
    let mutable err: Error = nil
    defer function() {
        release(err)
    }()
    let (execer_ctx, mutable ok) = try_as<driver::ExecerContext>(dc.ci)
    let mutable execer: driver::Execer = nil
    if not ok {
        (execer, ok) = try_as<driver::Execer>(dc.ci)
    }
    if ok {
        let mutable nvdargs: [driver::NamedValue] = nil
        let mutable resi: driver::Result = nil
        with_lock(dc, function() {
            (nvdargs, err) = driver_args_conn_locked(dc.ci, nil, args)
            if err != nil {
                return
            }
            (resi, err) = ctx_driver_exec(ctx, execer_ctx, execer, query, nvdargs)
        })
        if err != driver::err_skip {
            if err != nil {
                return (nil, err)
            }
            return (DriverResult { locker: dc, resi: resi }, nil)
        }
    }
    let mutable si: driver::Stmt = nil
    with_lock(dc, function() {
        (si, err) = ctx_driver_prepare(ctx, dc.ci, query)
    })
    if err != nil {
        return (nil, err)
    }
    let mutable ds = &DriverStmt { locker: dc, si: si }
    defer ds.close()
    return result_from_statement(ctx, dc.ci, ds, args...)
}

// DB.query_context executes a query that returns rows, typically a SELECT.
// The args are for any placeholder parameters in the query.
export function (mutable db: &DB).query_context(ctx: context::Context, query: string, args: [any]...) -> (&Rows, Error) {
    let mutable rows: &Rows = nil
    let mutable err: Error = nil
    err = db.retry(function(strategy: ConnReuseStrategy) -> Error {
        (rows, err) = db.query_inner(ctx, query, args, strategy)
        return err
    })
    return (rows, err)
}

// DB.query executes a query that returns rows, typically a SELECT.
// The args are for any placeholder parameters in the query.
// Query uses `context::background` internally; to specify the context, use
// `DB.query_context`.
export function (mutable db: &DB).query(query: string, args: [any]...) -> (&Rows, Error) {
    return db.query_context(context::background(), query, args...)
}

function (mutable db: &DB).query_inner(ctx: context::Context, query: string, args: [any], strategy: ConnReuseStrategy) -> (&Rows, Error) {
    let (dc, err) = db.conn_inner(ctx, strategy)
    if err != nil {
        return (nil, err)
    }
    return db.query_dc(ctx, nil, dc, dc.release_conn, query, args)
}

// DB.query_dc executes a query on the given connection.
// The connection gets released by the releaseConn function.
// The ctx context is from a query method and the txctx context is from an
// optional transaction context.
function (db: &DB).query_dc(ctx: context::Context, txctx: context::Context, dc: &DriverConn, release_conn: (Error) -> unit, query: string, args: [any]) -> (&Rows, Error) {
    let (queryer_ctx, mutable ok) = try_as<driver::QueryerContext>(dc.ci)
    let mutable queryer: driver::Queryer = nil
    if not ok {
        (queryer, ok) = try_as<driver::Queryer>(dc.ci)
    }
    if ok {
        let mutable nvdargs: [driver::NamedValue] = nil
        let mutable rowsi: driver::Rows = nil
        let mutable err: Error = nil
        with_lock(dc, function() {
            (nvdargs, err) = driver_args_conn_locked(dc.ci, nil, args)
            if err != nil {
                return
            }
            (rowsi, err) = ctx_driver_query(ctx, queryer_ctx, queryer, query, nvdargs)
        })
        if err != driver::err_skip {
            if err != nil {
                release_conn(err)
                return (nil, err)
            }
            let mutable rows = &Rows { dc: dc, release_conn: release_conn, rowsi: rowsi }
            rows.init_context_close(ctx, txctx)
            return (rows, nil)
        }
    }
    let mutable si: driver::Stmt = nil
    let mutable err: Error = nil
    with_lock(dc, function() {
        (si, err) = ctx_driver_prepare(ctx, dc.ci, query)
    })
    if err != nil {
        release_conn(err)
        return (nil, err)
    }
    let mutable ds = &DriverStmt { locker: dc, si: si }
    let mutable rowsi: driver::Rows = nil
    (rowsi, err) = rowsi_from_statement(ctx, dc.ci, ds, args...)
    if err != nil {
        ds.close()
        release_conn(err)
        return (nil, err)
    }
    let mutable rows = &Rows { dc: dc, release_conn: release_conn, rowsi: rowsi, close_stmt: ds }
    rows.init_context_close(ctx, txctx)
    return (rows, nil)
}

// DB.query_row_context executes a query that is expected to return at most one row.
// QueryRowContext always returns a non-nil value. Errors are deferred until
// `Row`'s Scan method is called.
// If the query selects no rows, the `&Row.scan` will return `err_no_rows`.
// Otherwise, `&Row.scan` scans the first selected row and discards
// the rest.
export function (mutable db: &DB).query_row_context(ctx: context::Context, query: string, args: [any]...) -> &Row {
    let (rows, err) = db.query_context(ctx, query, args...)
    return &Row { rows: rows, err_field: err }
}

// DB.query_row executes a query that is expected to return at most one row.
// QueryRow always returns a non-nil value. Errors are deferred until
// `Row`'s Scan method is called.
// If the query selects no rows, the `&Row.scan` will return `err_no_rows`.
// Otherwise, `&Row.scan` scans the first selected row and discards
// the rest.
// QueryRow uses `context::background` internally; to specify the context, use
// `DB.query_row_context`.
export function (mutable db: &DB).query_row(query: string, args: [any]...) -> &Row {
    return db.query_row_context(context::background(), query, args...)
}

// DB.begin_tx starts a transaction.
// The provided context is used until the transaction is committed or rolled back.
// If the context is canceled, the sql package will roll back
// the transaction. `Tx.commit` will return an error if the context provided to
// BeginTx is canceled.
// The provided `TxOptions` is optional and may be nil if defaults should be used.
// If a non-default isolation level is used that the driver doesn't support,
// an error will be returned.
export function (mutable db: &DB).begin_tx(ctx: context::Context, opts: &TxOptions) -> (&Tx, Error) {
    let mutable tx: &Tx = nil
    let mutable err: Error = nil
    err = db.retry(function(strategy: ConnReuseStrategy) -> Error {
        (tx, err) = db.begin_inner(ctx, opts, strategy)
        return err
    })
    return (tx, err)
}

// DB.begin starts a transaction. The default isolation level is dependent on
// the driver.
// Begin uses `context::background` internally; to specify the context, use
// `DB.begin_tx`.
export function (mutable db: &DB).begin() -> (&Tx, Error) {
    return db.begin_tx(context::background(), nil)
}

function (mutable db: &DB).begin_inner(ctx: context::Context, opts: &TxOptions, strategy: ConnReuseStrategy) -> (&Tx, Error) {
    let mutable err: Error = nil
    let mutable dc: &DriverConn = nil
    (dc, err) = db.conn_inner(ctx, strategy)
    if err != nil {
        return (nil, err)
    }
    return db.begin_dc(ctx, dc, dc.release_conn, opts)
}

// DB.begin_dc starts a transaction. The provided dc must be valid and ready to use.
function (db: &DB).begin_dc(mutable ctx: context::Context, dc: &DriverConn, release: (Error) -> unit, opts: &TxOptions) -> (&Tx, Error) {
    let mutable tx: &Tx = nil
    let mutable err: Error = nil
    let mutable txi: driver::Tx = nil
    let mutable keep_conn_on_rollback = false
    with_lock(dc, function() {
        let (_, has_session_resetter) = try_as<driver::SessionResetter>(dc.ci)
        let (_, has_connection_validator) = try_as<driver::Validator>(dc.ci)
        keep_conn_on_rollback = has_session_resetter and has_connection_validator
        (txi, err) = ctx_driver_begin(ctx, opts, dc.ci)
    })
    if err != nil {
        release(err)
        return (nil, err)
    }
    let mutable cancel: context::CancelFunc = nil
    (ctx, cancel) = context::with_cancel(ctx)
    tx = &Tx {
        db: db,
        dc: dc,
        release_conn: release,
        txi: txi,
        cancel: cancel,
        keep_conn_on_rollback: keep_conn_on_rollback,
        ctx: ctx,
    }
    concurrently { tx.await_done() }
    return (tx, nil)
}

// DB.driver returns the database's underlying driver.
export function (db: &DB).driver() -> driver::Driver {
    return db.connector.driver()
}

//go:linkname err_conn_done database/sql.ErrConnDone
// err_conn_done is returned by any operation that is performed on a connection
// that has already been returned to the connection pool.
export let err_conn_done = errors::new("sql: connection is already closed")

// DB.conn returns a single connection by either opening a new connection
// or returning an existing connection from the connection pool. Conn will
// block until either a connection is returned or ctx is canceled.
// Queries run on the same Conn will be run in the same database session.
// Every Conn must be returned to the database pool after use by
// calling `Conn.close`.
export function (mutable db: &DB).conn(ctx: context::Context) -> (&Conn, Error) {
    let mutable dc: &DriverConn = nil
    let mutable err: Error = nil
    err = db.retry(function(strategy: ConnReuseStrategy) -> Error {
        (dc, err) = db.conn_inner(ctx, strategy)
        return err
    })
    if err != nil {
        return (nil, err)
    }
    let conn = &Conn { db: db, dc: dc }
    return (conn, nil)
}

type ReleaseConn = (Error) -> unit

// Conn represents a single database connection rather than a pool of database
// connections. Prefer running queries from `DB` unless there is a specific
// need for a continuous single database connection.
// A Conn must call `Conn.close` to return the connection to the database pool
// and may do so concurrently with a running query.
// After a call to `Conn.close`, all operations on the
// connection fail with `err_conn_done`.
export struct Conn {
    db: &DB,
    closemu: ClosingMutex,
    dc: &DriverConn,
    done: atomic::Bool,
    release_conn_once: sync::Once,
    release_conn_cache: ReleaseConn,
}

// Conn.grab_conn takes a context to implement stmtConnGrabber
// but the context is not used.
function (mutable c: &Conn).grab_conn(_: context::Context) -> (&DriverConn, ReleaseConn, Error) {
    if c.done.load() {
        return (nil, nil, err_conn_done)
    }
    c.release_conn_once.do(function() {
        c.release_conn_cache = c.closemu_r_unlock_cond_release_conn
    })
    c.closemu.r_lock()
    return (c.dc, c.release_conn_cache, nil)
}

// Conn.ping_context verifies the connection to the database is still alive.
export function (mutable c: &Conn).ping_context(ctx: context::Context) -> Error {
    let (dc, release, err) = c.grab_conn(ctx)
    if err != nil {
        return err
    }
    return c.db.ping_dc(ctx, dc, release)
}

// Conn.exec_context executes a query without returning any rows.
// The args are for any placeholder parameters in the query.
export function (mutable c: &Conn).exec_context(ctx: context::Context, query: string, args: [any]...) -> (Result, Error) {
    let (dc, release, err) = c.grab_conn(ctx)
    if err != nil {
        return (nil, err)
    }
    return c.db.exec_dc(ctx, dc, release, query, args)
}

// Conn.query_context executes a query that returns rows, typically a SELECT.
// The args are for any placeholder parameters in the query.
export function (mutable c: &Conn).query_context(ctx: context::Context, query: string, args: [any]...) -> (&Rows, Error) {
    let (dc, release, err) = c.grab_conn(ctx)
    if err != nil {
        return (nil, err)
    }
    return c.db.query_dc(ctx, nil, dc, release, query, args)
}

// Conn.query_row_context executes a query that is expected to return at most one row.
// QueryRowContext always returns a non-nil value. Errors are deferred until
// the `&Row.scan` method is called.
// If the query selects no rows, the `&Row.scan` will return `err_no_rows`.
// Otherwise, the `&Row.scan` scans the first selected row and discards
// the rest.
export function (mutable c: &Conn).query_row_context(ctx: context::Context, query: string, args: [any]...) -> &Row {
    let (rows, err) = c.query_context(ctx, query, args...)
    return &Row { rows: rows, err_field: err }
}

// Conn.prepare_context creates a prepared statement for later queries or executions.
// Multiple queries or executions may be run concurrently from the
// returned statement.
// The caller must call the statement's `&Stmt.close` method
// when the statement is no longer needed.
// The provided context is used for the preparation of the statement, not for the
// execution of the statement.
export function (mutable c: &Conn).prepare_context(ctx: context::Context, query: string) -> (&Stmt, Error) {
    let (dc, release, err) = c.grab_conn(ctx)
    if err != nil {
        return (nil, err)
    }
    return c.db.prepare_dc(ctx, dc, release, c, query)
}

// Conn.raw executes f exposing the underlying driver connection for the
// duration of f. The driverConn must not be used outside of f.
// Once f returns and err is not `driver::err_bad_conn`, the `Conn` will continue to be usable
// until `Conn.close` is called.
export function (mutable c: &Conn).raw(f: (any) -> Error) -> Error {
    let mutable err: Error = nil
    let mutable dc: &DriverConn = nil
    let mutable release: ReleaseConn = nil
    (dc, release, err) = c.grab_conn(nil)
    if err != nil {
        return err
    }
    let mutable f_panic = true
    dc.mutex.lock()
    defer function() {
        dc.mutex.unlock()
        if f_panic {
            err = driver::err_bad_conn
        }
        release(err)
    }()
    err = f(dc.ci)
    f_panic = false
    return err
}

// Conn.begin_tx starts a transaction.
// The provided context is used until the transaction is committed or rolled back.
// If the context is canceled, the sql package will roll back
// the transaction. `Tx.commit` will return an error if the context provided to
// BeginTx is canceled.
// The provided `TxOptions` is optional and may be nil if defaults should be used.
// If a non-default isolation level is used that the driver doesn't support,
// an error will be returned.
export function (mutable c: &Conn).begin_tx(ctx: context::Context, opts: &TxOptions) -> (&Tx, Error) {
    let (dc, release, err) = c.grab_conn(ctx)
    if err != nil {
        return (nil, err)
    }
    return c.db.begin_dc(ctx, dc, release, opts)
}

// Conn.closemu_r_unlock_cond_release_conn read unlocks closemu
// as the sql operation is done with the dc.
function (mutable c: &Conn).closemu_r_unlock_cond_release_conn(err: Error) {
    c.closemu.r_unlock()
    if errors::is(err, driver::err_bad_conn) {
        c.close_inner(err)
    }
}

function (c: &Conn).tx_ctx() -> context::Context {
    return nil
}

function (mutable c: &Conn).close_inner(err: Error) -> Error {
    if not c.done.compare_and_swap(false, true) {
        return err_conn_done
    }
    c.closemu.lock()
    defer c.closemu.unlock()
    c.dc.release_conn(err)
    c.dc = nil
    c.db = nil
    return err
}

// Conn.close returns the connection to the connection pool.
// All operations after a Close will return with `err_conn_done`.
// Close is safe to call concurrently with other operations and will
// block until all other operations finish. It may be useful to first
// cancel any used context and then call close directly after.
export function (mutable c: &Conn).close() -> Error {
    return c.close_inner(nil)
}

// Tx is an in-progress database transaction.
// A transaction must end with a call to `Tx.commit` or `Tx.rollback`.
// After a call to `Tx.commit` or `Tx.rollback`, all operations on the
// transaction fail with `err_tx_done`.
// The statements prepared for a transaction by calling
// the transaction's `Tx.prepare` or `Tx.stmt` methods are closed
// by the call to `Tx.commit` or `Tx.rollback`.
export struct Tx {
    db: &DB,
    closemu: ClosingMutex,
    dc: &DriverConn,
    txi: driver::Tx,
    release_conn: (Error) -> unit,
    done: atomic::Bool,
    keep_conn_on_rollback: boolean,
    stmts: struct { export mutex: sync::Mutex, v: [&Stmt] },
    cancel: () -> unit,
    ctx: context::Context,
}

// Tx.await_done blocks until the context in Tx is canceled and rolls back
// the transaction if it's not already done.
function (mutable tx: &Tx).await_done() {
    tx.ctx.done().receive()
    let discard_connection = not tx.keep_conn_on_rollback
    tx.rollback_inner(discard_connection)
}

function (mutable tx: &Tx).is_done() -> boolean {
    return tx.done.load()
}

//go:linkname err_tx_done database/sql.ErrTxDone
// err_tx_done is returned by any operation that is performed on a transaction
// that has already been committed or rolled back.
export let err_tx_done = errors::new("sql: transaction has already been committed or rolled back")

// Tx.close returns the connection to the pool and
// must only be called by Tx.rollback or Tx.Commit while
// tx is already canceled and won't be executed concurrently.
function (mutable tx: &Tx).close(err: Error) {
    tx.release_conn(err)
    tx.dc = nil
    tx.txi = nil
}

//go:linkname hook_tx_grab_conn database/sql.hookTxGrabConn
// hook_tx_grab_conn specifies an optional hook to be called on
// a successful call to (*Tx).grabConn. For tests.
let mutable hook_tx_grab_conn: () -> unit

function (mutable tx: &Tx).grab_conn(ctx: context::Context) -> (&DriverConn, ReleaseConn, Error) {
    wait race {
        _ => {
        }
        ctx.done().receive() => {
            return (nil, nil, ctx.err())
        }
    }
    tx.closemu.r_lock()
    if tx.is_done() {
        tx.closemu.r_unlock()
        return (nil, nil, err_tx_done)
    }
    if hook_tx_grab_conn != nil {
        hook_tx_grab_conn()
    }
    return (tx.dc, tx.closemu_r_unlock_release, nil)
}

function (tx: &Tx).tx_ctx() -> context::Context {
    return tx.ctx
}

// Tx.closemu_r_unlock_release is used as a func(error) method value in
// `DB.exec_context` and `DB.query_context`. Unlocking in the releaseConn keeps
// the driver conn from being returned to the connection pool until
// the Rows has been closed.
function (mutable tx: &Tx).closemu_r_unlock_release(_: Error) {
    tx.closemu.r_unlock()
}

// Closes all Stmts prepared for this transaction.
function (mutable tx: &Tx).close_prepared() {
    tx.stmts.mutex.lock()
    defer tx.stmts.mutex.unlock()
    for stmt in tx.stmts.v {
        stmt.close()
    }
}

// Tx.commit commits the transaction.
export function (mutable tx: &Tx).commit() -> Error {
    wait race {
        _ => {
        }
        tx.ctx.done().receive() => {
            if tx.done.load() {
                return err_tx_done
            }
            return tx.ctx.err()
        }
    }
    if not tx.done.compare_and_swap(false, true) {
        return err_tx_done
    }
    tx.cancel()
    tx.closemu.lock()
    tx.closemu.unlock()
    let mutable err: Error = nil
    with_lock(tx.dc, function() {
        err = tx.txi.commit()
    })
    if not errors::is(err, driver::err_bad_conn) {
        tx.close_prepared()
    }
    tx.close(err)
    return err
}

//go:linkname rollback_hook database/sql.rollbackHook
let mutable rollback_hook: () -> unit

// Tx.rollback_inner aborts the transaction and optionally forces the pool to discard
// the connection.
function (mutable tx: &Tx).rollback_inner(discard_conn: boolean) -> Error {
    if not tx.done.compare_and_swap(false, true) {
        return err_tx_done
    }
    if rollback_hook != nil {
        rollback_hook()
    }
    tx.cancel()
    tx.closemu.lock()
    tx.closemu.unlock()
    let mutable err: Error = nil
    with_lock(tx.dc, function() {
        err = tx.txi.rollback()
    })
    if not errors::is(err, driver::err_bad_conn) {
        tx.close_prepared()
    }
    if discard_conn {
        err = driver::err_bad_conn
    }
    tx.close(err)
    return err
}

// Tx.rollback aborts the transaction.
export function (mutable tx: &Tx).rollback() -> Error {
    return tx.rollback_inner(false)
}

// Tx.prepare_context creates a prepared statement for use within a transaction.
// The returned statement operates within the transaction and will be closed
// when the transaction has been committed or rolled back.
// To use an existing prepared statement on this transaction, see `Tx.stmt`.
// The provided context will be used for the preparation of the context, not
// for the execution of the returned statement. The returned statement
// will run in the transaction context.
export function (mutable tx: &Tx).prepare_context(ctx: context::Context, query: string) -> (&Stmt, Error) {
    let (dc, release, mutable err) = tx.grab_conn(ctx)
    if err != nil {
        return (nil, err)
    }
    let mutable stmt: &Stmt = nil
    (stmt, err) = tx.db.prepare_dc(ctx, dc, release, tx, query)
    if err != nil {
        return (nil, err)
    }
    tx.stmts.mutex.lock()
    tx.stmts.v = tx.stmts.v.appending(stmt)
    tx.stmts.mutex.unlock()
    return (stmt, nil)
}

// Tx.prepare creates a prepared statement for use within a transaction.
// The returned statement operates within the transaction and will be closed
// when the transaction has been committed or rolled back.
// To use an existing prepared statement on this transaction, see `Tx.stmt`.
// Prepare uses `context::background` internally; to specify the context, use
// `Tx.prepare_context`.
export function (mutable tx: &Tx).prepare(query: string) -> (&Stmt, Error) {
    return tx.prepare_context(context::background(), query)
}

// Tx.stmt_context returns a transaction-specific prepared statement from
// an existing statement.
// Example:
// updateMoney, err := db.Prepare("UPDATE balance SET money=money+? WHERE id=?")
// ...
// tx, err := db.Begin()
// ...
// res, err := tx.StmtContext(ctx, updateMoney).Exec(123.45, 98293203)
// The provided context is used for the preparation of the statement, not for the
// execution of the statement.
// The returned statement operates within the transaction and will be closed
// when the transaction has been committed or rolled back.
export function (mutable tx: &Tx).stmt_context(ctx: context::Context, mutable stmt: &Stmt) -> &Stmt {
    let (dc, release, mutable err) = tx.grab_conn(ctx)
    if err != nil {
        return &Stmt { sticky_err: err }
    }
    defer release(nil)
    if tx.db != stmt.db {
        return &Stmt { sticky_err: errors::new("sql: Tx.Stmt: statement from different database used") }
    }
    let mutable si: driver::Stmt = nil
    let mutable parent_stmt: &Stmt = nil
    stmt.mu.lock()
    if stmt.closed or stmt.cg != nil {
        stmt.mu.unlock()
        with_lock(dc, function() {
            (si, err) = ctx_driver_prepare(ctx, dc.ci, stmt.query_field)
        })
        if err != nil {
            return &Stmt { sticky_err: err }
        }
    } else {
        stmt.remove_closed_stmt_locked()
        for v in stmt.css {
            if v.dc == dc {
                si = v.ds.si
                break
            }
        }
        stmt.mu.unlock()
        if si == nil {
            let mutable ds: &DriverStmt = nil
            with_lock(dc, function() {
                (ds, err) = stmt.prepare_on_conn_locked(ctx, dc)
            })
            if err != nil {
                return &Stmt { sticky_err: err }
            }
            si = ds.si
        }
        parent_stmt = stmt
    }
    let txs = &Stmt {
        db: tx.db,
        cg: tx,
        cgds: &DriverStmt { locker: dc, si: si },
        parent_stmt: parent_stmt,
        query_field: stmt.query_field,
    }
    if parent_stmt != nil {
        tx.db.add_dep(parent_stmt, txs)
    }
    tx.stmts.mutex.lock()
    tx.stmts.v = tx.stmts.v.appending(txs)
    tx.stmts.mutex.unlock()
    return txs
}

// Tx.stmt returns a transaction-specific prepared statement from
// an existing statement.
// Example:
// updateMoney, err := db.Prepare("UPDATE balance SET money=money+? WHERE id=?")
// ...
// tx, err := db.Begin()
// ...
// res, err := tx.Stmt(updateMoney).Exec(123.45, 98293203)
// The returned statement operates within the transaction and will be closed
// when the transaction has been committed or rolled back.
// Stmt uses `context::background` internally; to specify the context, use
// `Tx.stmt_context`.
export function (mutable tx: &Tx).stmt(stmt: &Stmt) -> &Stmt {
    return tx.stmt_context(context::background(), stmt)
}

// Tx.exec_context executes a query that doesn't return rows.
// For example: an INSERT and UPDATE.
export function (mutable tx: &Tx).exec_context(ctx: context::Context, query: string, args: [any]...) -> (Result, Error) {
    let (dc, release, err) = tx.grab_conn(ctx)
    if err != nil {
        return (nil, err)
    }
    return tx.db.exec_dc(ctx, dc, release, query, args)
}

// Tx.exec executes a query that doesn't return rows.
// For example: an INSERT and UPDATE.
// Exec uses `context::background` internally; to specify the context, use
// `Tx.exec_context`.
export function (mutable tx: &Tx).exec(query: string, args: [any]...) -> (Result, Error) {
    return tx.exec_context(context::background(), query, args...)
}

// Tx.query_context executes a query that returns rows, typically a SELECT.
export function (mutable tx: &Tx).query_context(ctx: context::Context, query: string, args: [any]...) -> (&Rows, Error) {
    let (dc, release, err) = tx.grab_conn(ctx)
    if err != nil {
        return (nil, err)
    }
    return tx.db.query_dc(ctx, tx.ctx, dc, release, query, args)
}

// Tx.query executes a query that returns rows, typically a SELECT.
// Query uses `context::background` internally; to specify the context, use
// `Tx.query_context`.
export function (mutable tx: &Tx).query(query: string, args: [any]...) -> (&Rows, Error) {
    return tx.query_context(context::background(), query, args...)
}

// Tx.query_row_context executes a query that is expected to return at most one row.
// QueryRowContext always returns a non-nil value. Errors are deferred until
// `Row`'s Scan method is called.
// If the query selects no rows, the `&Row.scan` will return `err_no_rows`.
// Otherwise, the `&Row.scan` scans the first selected row and discards
// the rest.
export function (mutable tx: &Tx).query_row_context(ctx: context::Context, query: string, args: [any]...) -> &Row {
    let (rows, err) = tx.query_context(ctx, query, args...)
    return &Row { rows: rows, err_field: err }
}

// Tx.query_row executes a query that is expected to return at most one row.
// QueryRow always returns a non-nil value. Errors are deferred until
// `Row`'s Scan method is called.
// If the query selects no rows, the `&Row.scan` will return `err_no_rows`.
// Otherwise, the `&Row.scan` scans the first selected row and discards
// the rest.
// QueryRow uses `context::background` internally; to specify the context, use
// `Tx.query_row_context`.
export function (mutable tx: &Tx).query_row(query: string, args: [any]...) -> &Row {
    return tx.query_row_context(context::background(), query, args...)
}

// ConnStmt is a prepared statement on a particular connection.
struct ConnStmt {
    dc: &DriverConn,
    ds: &DriverStmt,
}

// StmtConnGrabber represents a Tx or Conn that will return the underlying
// driverConn and release function.
interface StmtConnGrabber {
    private function grab_conn(_: context::Context) -> (&DriverConn, ReleaseConn, Error)
    private function tx_ctx() -> context::Context
}

// Stmt is a prepared statement.
// A Stmt is safe for concurrent use by multiple tasks.
// If a Stmt is prepared on a `Tx` or `Conn`, it will be bound to a single
// underlying connection forever. If the `Tx` or `Conn` closes, the Stmt will
// become unusable and all operations will return an error.
// If a Stmt is prepared on a `DB`, it will remain usable for the lifetime of the
// `DB`. When the Stmt needs to execute on a new underlying connection, it will
// prepare itself on the new connection automatically.
export struct Stmt {
    db: &DB,
    query_field: string,
    sticky_err: Error,
    closemu: ClosingMutex,
    cg: StmtConnGrabber,
    cgds: &DriverStmt,
    parent_stmt: &Stmt,
    mu: sync::Mutex,
    closed: boolean,
    css: [ConnStmt],
    last_num_closed: uint64,
}

// Stmt.exec_context executes a prepared statement with the given arguments and
// returns a `Result` summarizing the effect of the statement.
export function (mutable s: &Stmt).exec_context(ctx: context::Context, args: [any]...) -> (Result, Error) {
    s.closemu.r_lock()
    defer s.closemu.r_unlock()
    let mutable res: Result = nil
    let err = s.db.retry(function(strategy: ConnReuseStrategy) -> Error {
        let (dc, release_conn, ds, mutable err) = s.conn_stmt(ctx, strategy)
        if err != nil {
            return err
        }
        (res, err) = result_from_statement(ctx, dc.ci, ds, args...)
        release_conn(err)
        return err
    })
    return (res, err)
}

// Stmt.exec executes a prepared statement with the given arguments and
// returns a `Result` summarizing the effect of the statement.
// Exec uses `context::background` internally; to specify the context, use
// `Stmt.exec_context`.
export function (mutable s: &Stmt).exec(args: [any]...) -> (Result, Error) {
    return s.exec_context(context::background(), args...)
}

//go:linkname result_from_statement database/sql.resultFromStatement
function result_from_statement(ctx: context::Context, ci: driver::Conn, ds: &DriverStmt, args: [any]...) -> (Result, Error) {
    ds.locker.lock()
    defer ds.locker.unlock()
    let (dargs, mutable err) = driver_args_conn_locked(ci, ds, args)
    if err != nil {
        return (nil, err)
    }
    let mutable resi: driver::Result = nil
    (resi, err) = ctx_driver_stmt_exec(ctx, ds.si, dargs)
    if err != nil {
        return (nil, err)
    }
    return (DriverResult { locker: ds.locker, resi: resi }, nil)
}

// Stmt.remove_closed_stmt_locked removes closed conns in s.css.
// To avoid lock contention on DB.mu, we do it only when
// s.db.numClosed - s.lastNum is large enough.
function (mutable s: &Stmt).remove_closed_stmt_locked() {
    let mutable t = s.css.length() / 2 + 1
    if t > 10 {
        t = 10
    }
    let db_closed = s.db.num_closed.load()
    if db_closed - s.last_num_closed < t as uint64 {
        return
    }
    s.db.mu.lock()
    {
        let mutable i = 0
        while i < s.css.length() {
            if s.css[i].dc.dbmu_closed {
                s.css[i] = s.css[s.css.length() - 1]
                s.css[s.css.length() - 1] = ConnStmt {}
                s.css = s.css[..<s.css.length() - 1]
                i -= 1
            }
            i += 1
        }
    }
    s.db.mu.unlock()
    s.last_num_closed = db_closed
}

// Stmt.conn_stmt returns a free driver connection on which to execute the
// statement, a function to call to release the connection, and a
// statement bound to that connection.
function (mutable s: &Stmt).conn_stmt(ctx: context::Context, strategy: ConnReuseStrategy) -> (&DriverConn, (Error) -> unit, &DriverStmt, Error) {
    let mutable dc: &DriverConn = nil
    let mutable release_conn: (Error) -> unit = nil
    let mutable ds: &DriverStmt = nil
    let mutable err: Error = nil
    {
        err = s.sticky_err
        if err != nil {
            return (dc, release_conn, ds, err)
        }
    }
    s.mu.lock()
    if s.closed {
        s.mu.unlock()
        err = errors::new("sql: statement is closed")
        return (dc, release_conn, ds, err)
    }
    if s.cg != nil {
        s.mu.unlock()
        (dc, release_conn, err) = s.cg.grab_conn(ctx)
        if err != nil {
            return (dc, release_conn, ds, err)
        }
        return (dc, release_conn, s.cgds, nil)
    }
    s.remove_closed_stmt_locked()
    s.mu.unlock()
    (dc, err) = s.db.conn_inner(ctx, strategy)
    if err != nil {
        return (nil, nil, nil, err)
    }
    s.mu.lock()
    for v in s.css {
        if v.dc == dc {
            s.mu.unlock()
            return (dc, dc.release_conn, v.ds, nil)
        }
    }
    s.mu.unlock()
    with_lock(dc, function() {
        (ds, err) = s.prepare_on_conn_locked(ctx, dc)
    })
    if err != nil {
        dc.release_conn(err)
        return (nil, nil, nil, err)
    }
    return (dc, dc.release_conn, ds, nil)
}

// Stmt.prepare_on_conn_locked prepares the query in Stmt s on dc and adds it to the list of
// open connStmt on the statement. It assumes the caller is holding the lock on dc.
function (mutable s: &Stmt).prepare_on_conn_locked(ctx: context::Context, mutable dc: &DriverConn) -> (&DriverStmt, Error) {
    let (si, err) = dc.prepare_locked(ctx, s.cg, s.query_field)
    if err != nil {
        return (nil, err)
    }
    let cs = ConnStmt { dc: dc, ds: si }
    s.mu.lock()
    s.css = s.css.appending(cs)
    s.mu.unlock()
    return (cs.ds, nil)
}

// Stmt.query_context executes a prepared query statement with the given arguments
// and returns the query results as a `&Rows`.
export function (mutable s: &Stmt).query_context(ctx: context::Context, args: [any]...) -> (&Rows, Error) {
    s.closemu.r_lock()
    defer s.closemu.r_unlock()
    let mutable rowsi: driver::Rows = nil
    let mutable rows: &Rows = nil
    let err = s.db.retry(function(strategy: ConnReuseStrategy) -> Error {
        let (dc, release_conn, ds, mutable err) = s.conn_stmt(ctx, strategy)
        if err != nil {
            return err
        }
        (rowsi, err) = rowsi_from_statement(ctx, dc.ci, ds, args...)
        if err == nil {
            rows = &Rows { dc: dc, rowsi: rowsi }
            s.db.add_dep(s, rows)
            rows.release_conn = function(err: Error) {
                release_conn(err)
                s.db.remove_dep(s, rows)
            }
            let mutable txctx: context::Context = nil
            if s.cg != nil {
                txctx = s.cg.tx_ctx()
            }
            rows.init_context_close(ctx, txctx)
            return nil
        }
        release_conn(err)
        return err
    })
    return (rows, err)
}

// Stmt.query executes a prepared query statement with the given arguments
// and returns the query results as a *Rows.
// Query uses `context::background` internally; to specify the context, use
// `Stmt.query_context`.
export function (mutable s: &Stmt).query(args: [any]...) -> (&Rows, Error) {
    return s.query_context(context::background(), args...)
}

//go:linkname rowsi_from_statement database/sql.rowsiFromStatement
function rowsi_from_statement(ctx: context::Context, ci: driver::Conn, ds: &DriverStmt, args: [any]...) -> (driver::Rows, Error) {
    ds.locker.lock()
    defer ds.locker.unlock()
    let (dargs, err) = driver_args_conn_locked(ci, ds, args)
    if err != nil {
        return (nil, err)
    }
    return ctx_driver_stmt_query(ctx, ds.si, dargs)
}

// Stmt.query_row_context executes a prepared query statement with the given arguments.
// If an error occurs during the execution of the statement, that error will
// be returned by a call to Scan on the returned `&Row`, which is always non-nil.
// If the query selects no rows, the `&Row.scan` will return `err_no_rows`.
// Otherwise, the `&Row.scan` scans the first selected row and discards
// the rest.
export function (mutable s: &Stmt).query_row_context(ctx: context::Context, args: [any]...) -> &Row {
    let (rows, err) = s.query_context(ctx, args...)
    if err != nil {
        return &Row { err_field: err }
    }
    return &Row { rows: rows }
}

// Stmt.query_row executes a prepared query statement with the given arguments.
// If an error occurs during the execution of the statement, that error will
// be returned by a call to Scan on the returned `&Row`, which is always non-nil.
// If the query selects no rows, the `&Row.scan` will return `err_no_rows`.
// Otherwise, the `&Row.scan` scans the first selected row and discards
// the rest.
// Example usage:
// var name string
// err := nameByUseridStmt.QueryRow(id).Scan(&name)
// QueryRow uses `context::background` internally; to specify the context, use
// `Stmt.query_row_context`.
export function (mutable s: &Stmt).query_row(args: [any]...) -> &Row {
    return s.query_row_context(context::background(), args...)
}

// Stmt.close closes the statement.
export function (mutable s: &Stmt).close() -> Error {
    s.closemu.lock()
    defer s.closemu.unlock()
    if s.sticky_err != nil {
        return s.sticky_err
    }
    s.mu.lock()
    if s.closed {
        s.mu.unlock()
        return nil
    }
    s.closed = true
    let mutable txds = s.cgds
    s.cgds = nil
    s.mu.unlock()
    if s.cg == nil {
        return s.db.remove_dep(s, s)
    }
    if s.parent_stmt != nil {
        return s.db.remove_dep(s.parent_stmt, s)
    }
    return txds.close()
}

function (mutable s: &Stmt).final_close() -> Error {
    s.mu.lock()
    defer s.mu.unlock()
    if s.css != nil {
        for v in s.css {
            s.db.note_unused_driver_statement(v.dc, v.ds)
            v.dc.remove_open_stmt(v.ds)
        }
        s.css = nil
    }
    return nil
}

// Rows is the result of a query. Its cursor starts before the first row
// of the result set. Use `Rows.next` to advance from row to row.
export struct Rows {
    dc: &DriverConn,
    release_conn: (Error) -> unit,
    rowsi: driver::Rows,
    cancel: () -> unit,
    close_stmt: &DriverStmt,
    context_done: atomic::Pointer<Error>,
    closemu: ClosingMutex,
    lasterr: Error,
    closed: boolean,
    closemu_scan_hold: boolean,
    hit_eof: boolean,
    next_called: boolean,
    lastcols: [driver::Value],
    num_cols: integer,
    raw: [byte],
}

// Rows.lasterr_or_err_locked returns either lasterr or the provided err.
// rs.closemu must be read-locked.
function (rs: &Rows).lasterr_or_err_locked(err: Error) -> Error {
    if rs.lasterr != nil and rs.lasterr != io::eof {
        return rs.lasterr
    }
    return err
}

//go:linkname bypass_rows_await_done database/sql.bypassRowsAwaitDone
// bypass_rows_await_done is only used for testing.
// If true, it will not close the Rows automatically from the context.
let bypass_rows_await_done = false

function (mutable rs: &Rows).init_context_close(ctx: context::Context, txctx: context::Context) {
    if ctx.done() == nil and (txctx == nil or txctx.done() == nil) {
        return
    }
    if bypass_rows_await_done {
        return
    }
    let (closectx, cancel) = context::with_cancel(ctx)
    rs.cancel = cancel
    concurrently { rs.await_done(ctx, txctx, closectx) }
}

// Rows.await_done blocks until ctx, txctx, or closectx is canceled.
// The ctx is provided from the query context.
// If the query was issued in a transaction, the transaction's context
// is also provided in txctx, to ensure Rows is closed if the Tx is closed.
// The closectx is closed by an explicit call to rs.Close.
function (mutable rs: &Rows).await_done(ctx: context::Context, txctx: context::Context, closectx: context::Context) {
    let mutable txctx_done: Channel<struct {}> = nil
    if txctx != nil {
        txctx_done = txctx.done()
    }
    wait race {
        ctx.done().receive() => {
            let mutable err = ctx.err()
            rs.context_done.store(&err)
        }
        txctx_done.receive() => {
            let mutable err = txctx.err()
            rs.context_done.store(&err)
        }
        closectx.done().receive() => {
        }
    }
    rs.close_inner(ctx.err())
}

// Rows.next prepares the next result row for reading with the `Rows.scan` method. It
// returns true on success, or false if there is no next result row or an error
// happened while preparing it. `Rows.err` should be consulted to distinguish between
// the two cases.
// Every call to `Rows.scan`, even the first one, must be preceded by a call to `Rows.next`.
export function (mutable rs: &Rows).next() -> boolean {
    rs.closemu_r_unlock_if_held_by_scan()
    if rs.context_done.load() != nil {
        return false
    }
    let mutable do_close: boolean = false
    let mutable ok: boolean = false
    function() {
        rs.closemu.r_lock()
        defer rs.closemu.r_unlock()
        (do_close, ok) = rs.next_locked()
    }()
    if do_close {
        rs.close()
    }
    if do_close and not ok {
        rs.hit_eof = true
    }
    return ok
}

function (mutable rs: &Rows).next_locked() -> (boolean, boolean) {
    let mutable do_close: boolean = false
    if rs.closed {
        return (false, false)
    }
    rs.dc.mutex.lock()
    defer rs.dc.mutex.unlock()
    if not rs.next_called {
        rs.num_cols = rs.rowsi.columns().length()
        rs.next_called = true
    }
    {
        let (rscan, ok) = try_as<driver::RowsColumnScanner>(rs.rowsi)
        if ok {
            rs.lasterr = rscan.next_row()
        } else {
            if rs.lastcols == nil {
                rs.lastcols = ([driver::Value])::with_length(rs.num_cols)
            }
            rs.lasterr = rs.rowsi.next(rs.lastcols)
        }
    }
    if rs.lasterr != nil {
        if rs.lasterr != io::eof {
            return (true, false)
        }
        let (next_result_set, ok) = try_as<driver::RowsNextResultSet>(rs.rowsi)
        if not ok {
            return (true, false)
        }
        if not next_result_set.has_next_result_set() {
            do_close = true
        }
        return (do_close, false)
    }
    return (false, true)
}

// Rows.next_result_set prepares the next result set for reading. It reports whether
// there is further result sets, or false if there is no further result set
// or if there is an error advancing to it. The `Rows.err` method should be consulted
// to distinguish between the two cases.
// After calling NextResultSet, the `Rows.next` method should always be called before
// scanning. If there are further result sets they may not have rows in the result
// set.
export function (mutable rs: &Rows).next_result_set() -> boolean {
    rs.closemu_r_unlock_if_held_by_scan()
    let mutable do_close: boolean = false
    defer function() {
        if do_close {
            rs.close()
        }
    }()
    rs.closemu.r_lock()
    defer rs.closemu.r_unlock()
    if rs.closed {
        return false
    }
    rs.next_called = false
    rs.lastcols = nil
    let (next_result_set, ok) = try_as<driver::RowsNextResultSet>(rs.rowsi)
    if not ok {
        do_close = true
        return false
    }
    rs.dc.mutex.lock()
    defer rs.dc.mutex.unlock()
    rs.lasterr = next_result_set.next_result_set()
    if rs.lasterr != nil {
        do_close = true
        return false
    }
    return true
}

// Rows.err returns the error, if any, that was encountered during iteration.
// Err may be called after an explicit or implicit `Rows.close`.
export function (mutable rs: &Rows).err() -> Error {
    if not rs.hit_eof {
        {
            let errp = rs.context_done.load()
            if errp != nil {
                return *errp
            }
        }
    }
    rs.closemu.r_lock()
    defer rs.closemu.r_unlock()
    return rs.lasterr_or_err_locked(nil)
}

// Rows.rawbuf returns the buffer to append RawBytes values to.
// This buffer is reused across calls to Rows.Scan.
// Usage:
// rawBytes = rows.setrawbuf(append(rows.rawbuf(), value...))
function (rs: &Rows).rawbuf() -> [byte] {
    if rs == nil {
        return nil
    }
    return rs.raw
}

// Rows.setrawbuf updates the RawBytes buffer with the result of appending a new value to it.
// It returns the new value.
function (mutable rs: &Rows).setrawbuf(b: [byte]) -> RawBytes {
    if rs == nil {
        return b as RawBytes
    }
    let off = rs.raw.length()
    rs.raw = b
    return rs.raw[off..] as RawBytes
}

//go:linkname err_rows_closed database/sql.errRowsClosed
let err_rows_closed = errors::new("sql: Rows are closed")

//go:linkname err_no_rows_inner database/sql.errNoRows
let err_no_rows_inner = errors::new("sql: no Rows available")

// Rows.columns returns the column names.
// Columns returns an error if the rows are closed.
export function (mutable rs: &Rows).columns() -> ([string], Error) {
    rs.closemu.r_lock()
    defer rs.closemu.r_unlock()
    if rs.closed {
        return (nil, rs.lasterr_or_err_locked(err_rows_closed))
    }
    if rs.rowsi == nil {
        return (nil, rs.lasterr_or_err_locked(err_no_rows_inner))
    }
    rs.dc.mutex.lock()
    defer rs.dc.mutex.unlock()
    return (rs.rowsi.columns(), nil)
}

// Rows.column_types returns column information such as column type, length,
// and nullable. Some information may not be available from some drivers.
export function (mutable rs: &Rows).column_types() -> ([&ColumnType], Error) {
    rs.closemu.r_lock()
    defer rs.closemu.r_unlock()
    if rs.closed {
        return (nil, rs.lasterr_or_err_locked(err_rows_closed))
    }
    if rs.rowsi == nil {
        return (nil, rs.lasterr_or_err_locked(err_no_rows_inner))
    }
    rs.dc.mutex.lock()
    defer rs.dc.mutex.unlock()
    return (rows_column_info_setup_conn_locked(rs.rowsi), nil)
}

// ColumnType contains the name and type of a column.
export struct ColumnType {
    name_field: string,
    has_nullable: boolean,
    has_length: boolean,
    has_precision_scale: boolean,
    nullable_field: boolean,
    length_field: int64,
    database_type: string,
    precision: int64,
    scale: int64,
    scan_type_field: reflect::Type,
}

// ColumnType.name returns the name or alias of the column.
export function (ci: &ColumnType).name() -> string {
    return ci.name_field
}

// ColumnType.length returns the column type length for variable length column types such
// as text and binary field types. If the type length is unbounded the value will
// be [math.MaxInt64] (any database limits will still apply).
// If the column type is not variable length, such as an int, or if not supported
// by the driver ok is false.
export function (ci: &ColumnType).length() -> (int64, boolean) {
    return (ci.length_field, ci.has_length)
}

// ColumnType.decimal_size returns the scale and precision of a decimal type.
// If not applicable or if not supported ok is false.
export function (ci: &ColumnType).decimal_size() -> (int64, int64, boolean) {
    return (ci.precision, ci.scale, ci.has_precision_scale)
}

// ColumnType.scan_type returns a Go type suitable for scanning into using `Rows.scan`.
// If a driver does not support this property ScanType will return
// the type of an empty interface.
export function (ci: &ColumnType).scan_type() -> reflect::Type {
    return ci.scan_type_field
}

// ColumnType.nullable reports whether the column may be null.
// If a driver does not support this property ok will be false.
export function (ci: &ColumnType).nullable() -> (boolean, boolean) {
    return (ci.nullable_field, ci.has_nullable)
}

// ColumnType.database_type_name returns the database system name of the column type. If an empty
// string is returned, then the driver type name is not supported.
// Consult your driver documentation for a list of driver data types. `ColumnType.length` specifiers
// are not included.
// Common type names include "VARCHAR", "TEXT", "NVARCHAR", "DECIMAL", "BOOL",
// "INT", and "BIGINT".
export function (ci: &ColumnType).database_type_name() -> string {
    return ci.database_type
}

//go:linkname rows_column_info_setup_conn_locked database/sql.rowsColumnInfoSetupConnLocked
function rows_column_info_setup_conn_locked(rowsi: driver::Rows) -> [&ColumnType] {
    let names = rowsi.columns()
    let mutable list = ([&ColumnType])::with_length(names.length())
    for i in 0..<list.length() {
        let mutable ci = &ColumnType { name_field: names[i] }
        list[i] = ci
        {
            let (prop, ok) = try_as<driver::RowsColumnTypeScanType>(rowsi)
            if ok {
                ci.scan_type_field = prop.column_type_scan_type(i)
            } else {
                ci.scan_type_field = reflect::type_for<any>()
            }
        }
        {
            let (prop, ok) = try_as<driver::RowsColumnTypeDatabaseTypeName>(rowsi)
            if ok {
                ci.database_type = prop.column_type_database_type_name(i)
            }
        }
        {
            let (prop, ok) = try_as<driver::RowsColumnTypeLength>(rowsi)
            if ok {
                (ci.length_field, ci.has_length) = prop.column_type_length(i)
            }
        }
        {
            let (prop, ok) = try_as<driver::RowsColumnTypeNullable>(rowsi)
            if ok {
                (ci.nullable_field, ci.has_nullable) = prop.column_type_nullable(i)
            }
        }
        {
            let (prop, ok) = try_as<driver::RowsColumnTypePrecisionScale>(rowsi)
            if ok {
                (ci.precision, ci.scale, ci.has_precision_scale) = prop.column_type_precision_scale(i)
            }
        }
    }
    return list
}

// Rows.scan copies the columns in the current row into the values pointed
// at by dest. The number of values in dest must be the same as the
// number of columns in `Rows`.
// Scan converts columns read from the database into the following
// common Go types and special types provided by the sql package:
// *string
// *[byte]
// *int, *int8, *int16, *int32, *int64
// *uint, *uint8, *uint16, *uint32, *uint64
// *bool
// *float32, *float64
// *any
// *RawBytes
// *Rows (cursor value)
// *time.Time
// *uuid.UUID
// any type implementing Scanner (see Scanner docs)
// In the most simple case, if the type of the value from the source
// column is an integer, bool or string type T and dest is of type *T,
// Scan simply assigns the value through the pointer.
// Scan also converts between string and numeric types, as long as no
// information would be lost. While Scan stringifies all numbers
// scanned from numeric database columns into *string, scans into
// numeric types are checked for overflow. For example, a float64 with
// value 300 or a string with value "300" can scan into a uint16, but
// not into a uint8, though float64(255) or "255" can scan into a
// uint8. One exception is that scans of some float64 numbers to
// strings may lose information when stringifying. In general, scan
// floating point columns into *float64.
// If a dest argument has type *[byte], Scan saves in that argument a
// copy of the corresponding data. The copy is owned by the caller and
// can be modified and held indefinitely. The copy can be avoided by
// using an argument of type `&RawBytes` instead; see the documentation
// for `RawBytes` for restrictions on its use.
// If an argument has type *any, Scan copies the value
// provided by the underlying driver without conversion. When scanning
// from a source value of type [byte] to *interface{}, a copy of the
// slice is made and the caller owns the result.
// Source values of type `time::Time` may be scanned into values of type
// *time.Time, *interface{}, *string, or *[byte]. When converting to
// the latter two, `time::RFC3339_NANO` is used.
// Source values of type string and byte may be scanned into
// values of type `&uuid::UUID`. The source may contain the string
// representation of a UUID, or a 16-byte [byte].
// Source values of type bool may be scanned into types *bool,
// *interface{}, *string, *[byte], or `&RawBytes`.
// For scanning into *bool, the source may be true, false, 1, 0, or
// string inputs parseable by `strconv::parse_bool`.
// Scan can also convert a cursor returned from a query, such as
// "select cursor(select * from my_table) from dual", into a
// `&Rows` value that can itself be scanned from. The parent
// select query will close any cursor `&Rows` if the parent `&Rows` is closed.
// If any of the first arguments implementing `Scanner` returns an error,
// that error will be wrapped in the returned error.
export function (mutable rs: &Rows).scan(dest: [any]...) -> Error {
    if rs.closemu_scan_hold {
        return fmt::errorf("sql: Scan called without calling Next (closemuScanHold)")
    }
    rs.closemu.r_lock()
    rs.raw = rs.raw[..<0]
    let err = rs.scan_locked(dest...)
    if err == nil and scan_args_contain_raw_bytes(dest) {
        rs.closemu_scan_hold = true
    } else {
        rs.closemu.r_unlock()
    }
    return err
}

// RowsScanContext is used to pass a *Rows through ScanColumn into ConvertAssign.
struct RowsScanContext {
    rs: &Rows,
}

function (mutable rs: &Rows).scan_locked(dest: [any]...) -> Error {
    if rs.lasterr != nil and rs.lasterr != io::eof {
        return rs.lasterr
    }
    if rs.closed {
        return rs.lasterr_or_err_locked(err_rows_closed)
    }
    if not rs.next_called {
        return errors::new("sql: Scan called without calling Next")
    }
    if dest.length() != rs.num_cols {
        return fmt::errorf("sql: expected %d destination arguments in Scan, not %d", rs.num_cols, dest.length())
    }
    {
        let (rscan, ok) = try_as<driver::RowsColumnScanner>(rs.rowsi)
        if ok {
            rs.dc.mutex.lock()
            defer rs.dc.mutex.unlock()
            for (i, d) in dest {
                let scan_ctx = internal::new_scan_context(rs) as driver::ScanContext
                {
                    let err = rscan.scan_column(scan_ctx, i, d)
                    if err != nil {
                        return fmt::errorf("sql: Scan error on column index %d, name %q: %w", i, rs.rowsi.columns()[i], err)
                    }
                }
            }
            return nil
        }
    }
    for (i, sv) in rs.lastcols {
        let err = convert_assign_rows(dest[i], sv, rs)
        if err != nil {
            return fmt::errorf("sql: Scan error on column index %d, name %q: %w", i, rs.rowsi.columns()[i], err)
        }
    }
    return nil
}

// Rows.closemu_r_unlock_if_held_by_scan releases any closemu.RLock held open by a previous
// call to Scan with *RawBytes.
function (mutable rs: &Rows).closemu_r_unlock_if_held_by_scan() {
    if rs.closemu_scan_hold {
        rs.closemu_scan_hold = false
        rs.closemu.r_unlock()
    }
}

//go:linkname scan_args_contain_raw_bytes database/sql.scanArgsContainRawBytes
function scan_args_contain_raw_bytes(args: [any]) -> boolean {
    for a in args {
        {
            let (_, ok) = try_as<&RawBytes>(a)
            if ok {
                return true
            }
        }
    }
    return false
}

//go:linkname rows_close_hook database/sql.rowsCloseHook
// rows_close_hook returns a function so tests may install the
// hook through a test only mutex.
let rows_close_hook = function() -> (&Rows, &Error) -> unit {
    return nil
}

// Rows.close closes the `Rows`, preventing further enumeration. If `Rows.next` is called
// and returns false and there are no further result sets,
// the `Rows` are closed automatically and it will suffice to check the
// result of `Rows.err`. Close is idempotent and does not affect the result of `Rows.err`.
export function (mutable rs: &Rows).close() -> Error {
    rs.closemu_r_unlock_if_held_by_scan()
    return rs.close_inner(nil)
}

function (mutable rs: &Rows).close_inner(mutable err: Error) -> Error {
    rs.closemu.lock()
    defer rs.closemu.unlock()
    if rs.closed {
        return nil
    }
    rs.closed = true
    if rs.lasterr == nil {
        rs.lasterr = err
    }
    with_lock(rs.dc, function() {
        err = rs.rowsi.close()
    })
    {
        let fn = rows_close_hook()
        if fn != nil {
            fn(rs, &err)
        }
    }
    if rs.cancel != nil {
        rs.cancel()
    }
    if rs.close_stmt != nil {
        rs.close_stmt.close()
    }
    rs.release_conn(err)
    rs.lasterr = rs.lasterr_or_err_locked(err)
    return err
}

// Row is the result of calling `DB.query_row` to select a single row.
export struct Row {
    err_field: Error,
    rows: &Rows,
}

// Row.scan copies the columns from the matched row into the values
// pointed at by dest. See the documentation on `Rows.scan` for details.
// If more than one row matches the query,
// Scan uses the first row and discards the rest. If no row matches
// the query, Scan returns `err_no_rows`.
export function (mutable r: &Row).scan(dest: [any]...) -> Error {
    if r.err_field != nil {
        return r.err_field
    }
    defer r.rows.close()
    if scan_args_contain_raw_bytes(dest) {
        return errors::new("sql: RawBytes isn't allowed on Row.Scan")
    }
    if not r.rows.next() {
        {
            let err = r.rows.err()
            if err != nil {
                return err
            }
        }
        return err_no_rows
    }
    let err = r.rows.scan(dest...)
    if err != nil {
        return err
    }
    return r.rows.close()
}

// Row.err provides a way for wrapping packages to check for
// query errors without calling `Row.scan`.
// Err returns the error, if any, that was encountered while running the query.
// If this error is not nil, this error will also be returned from `Row.scan`.
export function (r: &Row).err() -> Error {
    return r.err_field
}

// A Result summarizes an executed SQL command.
export interface Result {
    function last_insert_id() -> (int64, Error)
    function rows_affected() -> (int64, Error)
}

struct DriverResult {
    export locker: sync::Locker,
    resi: driver::Result,
}

export function (self_recv: DriverResult).lock() {
    self_recv.locker.lock()
}

export function (self_recv: DriverResult).unlock() {
    self_recv.locker.unlock()
}

export function (dr: DriverResult).last_insert_id() -> (int64, Error) {
    dr.locker.lock()
    defer dr.locker.unlock()
    return dr.resi.last_insert_id()
}

export function (dr: DriverResult).rows_affected() -> (int64, Error) {
    dr.locker.lock()
    defer dr.locker.unlock()
    return dr.resi.rows_affected()
}

function stack() -> string {
    let buf: [byte; 2 << 10] = ([byte; 2048])::zero()
    return buf[..<runtime::stack(buf[..], false)] as string
}

//go:linkname with_lock database/sql.withLock
// with_lock runs while holding lk.
function with_lock(lk: sync::Locker, fn: () -> unit) {
    lk.lock()
    defer lk.unlock()
    fn()
}

// ConnRequestSet is a set of chan connRequest that's
// optimized for:
// - adding an element
// - removing an element (only by the caller who added it)
// - taking (get + delete) a random element
// We previously used a map for this but the take of a random element
// was expensive, making mapiters. This type avoids a map entirely
// and just uses a slice.
struct ConnRequestSet {
    s: [ConnRequestAndIndex],
}

struct ConnRequestAndIndex {
    req: Channel<ConnRequest>,
    cur_idx: &integer,
}

// ConnRequestSet.close_and_remove_all closes all channels in the set
// and clears the set.
export function (mutable s: &ConnRequestSet).close_and_remove_all() {
    for v in s.s {
        *v.cur_idx = -1
        v.req.close()
    }
    s.s = nil
}

// ConnRequestSet.len returns the length of the set.
export function (s: &ConnRequestSet).len() -> integer {
    return s.s.length()
}

// ConnRequestDelHandle is an opaque handle to delete an
// item from calling Add.
struct ConnRequestDelHandle {
    idx: &integer,
}

// ConnRequestSet.add adds v to the set of waiting requests.
// The returned connRequestDelHandle can be used to remove the item from
// the set.
export function (mutable s: &ConnRequestSet).add(v: Channel<ConnRequest>) -> ConnRequestDelHandle {
    let mutable idx = s.s.length()
    let idx_ptr = &idx
    s.s = s.s.appending(ConnRequestAndIndex { req: v, cur_idx: idx_ptr })
    return ConnRequestDelHandle { idx: idx_ptr }
}

// ConnRequestSet.delete removes an element from the set.
// It reports whether the element was deleted. (It can return false if a caller
// of TakeRandom took it meanwhile, or upon the second call to Delete)
export function (mutable s: &ConnRequestSet).delete(h: ConnRequestDelHandle) -> boolean {
    let idx = *h.idx
    if idx < 0 {
        return false
    }
    s.delete_index(idx)
    return true
}

function (mutable s: &ConnRequestSet).delete_index(idx: integer) {
    *s.s[idx].cur_idx = -1
    if idx < s.s.length() - 1 {
        let mutable last = s.s[s.s.length() - 1]
        *last.cur_idx = idx
        s.s[idx] = last
    }
    s.s[s.s.length() - 1] = ConnRequestAndIndex {}
    s.s = s.s[..<s.s.length() - 1]
}

// ConnRequestSet.take_random returns and removes a random element from s
// and reports whether there was one to take. (It returns ok=false
// if the set is empty.)
export function (mutable s: &ConnRequestSet).take_random() -> (Channel<ConnRequest>, boolean) {
    if s.s.length() == 0 {
        return (nil, false)
    }
    let pick = rand::int_n(s.s.length())
    let e = s.s[pick]
    s.delete_index(pick)
    return (e.req, true)
}
