// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/database/sql/example_cli_test.go
module sql_test

import context
import database.sql
import flag
import log
import os
import os.signal
import time

let mutable pool: &sql::DB

export function example_open_dbcli() {
    let id = flag::int64_val("id", 0, "person ID to find")
    let dsn = flag::string_val("dsn", os::getenv("DSN"), "connection data source name")
    flag::parse()
    if (*dsn).length() == 0 {
        log::fatal("missing dsn flag")
    }
    if *id == 0 {
        log::fatal("missing person ID")
    }
    let mutable err: Error = nil
    (pool, err) = sql::open("driver-name", *dsn)
    if err != nil {
        log::fatal("unable to use data source name", err)
    }
    defer pool.close()
    pool.set_conn_max_lifetime(0)
    pool.set_max_idle_conns(3)
    pool.set_max_open_conns(3)
    let (ctx, stop) = context::with_cancel(context::background())
    defer stop()
    let app_signal = Channel<os::Signal>::new(3)
    signal::notify(app_signal, os::interrupt)
    concurrently { function() {
        app_signal.receive()
        stop()
    }() }
    ping(ctx)
    query(ctx, *id)
}

// ping the database to verify DSN provided by the user is valid and the
// server accessible. If the ping fails exit the program with an error.
export function ping(mutable ctx: context::Context) {
    let mutable cancel: context::CancelFunc = nil
    (ctx, cancel) = context::with_timeout(ctx, 1 * time::SECOND)
    defer cancel()
    {
        let err = pool.ping_context(ctx)
        if err != nil {
            log::fatalf("unable to connect to database: %v", err)
        }
    }
}

// query the database for the information requested and prints the results.
// If the query fails exit the program with an error.
export function query(mutable ctx: context::Context, id: int64) {
    let mutable cancel: context::CancelFunc = nil
    (ctx, cancel) = context::with_timeout(ctx, 5 * time::SECOND)
    defer cancel()
    let mutable name: string = ""
    let err = pool.query_row_context(ctx, "select p.name from people as p where p.id = :id;", sql::named("id", id)).scan(&name)
    if err != nil {
        log::fatal("unable to execute search query", err)
    }
    log::println("name=", name)
}
