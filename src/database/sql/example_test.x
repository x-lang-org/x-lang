// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/database/sql/example_test.go
module sql_test

import context
import database.sql
import fmt
import log
import strings
import time

let mutable ctx: context::Context = nil

let mutable db: &sql::DB = nil

export function example_db_query_context() {
    let age = 27
    let (mutable rows, err) = db.query_context(ctx, "SELECT name FROM users WHERE age=?", age)
    if err != nil {
        log::fatal(err)
    }
    defer rows.close()
    let mutable names = ([string])::with_length(0)
    while rows.next() {
        let mutable name: string = ""
        {
            let err = rows.scan(&name)
            if err != nil {
                log::fatal(err)
            }
        }
        names = names.appending(name)
    }
    let rerr = rows.close()
    if rerr != nil {
        log::fatal(rerr)
    }
    {
        let err = rows.err()
        if err != nil {
            log::fatal(err)
        }
    }
    fmt::printf("%s are %d years old", strings::join(names, ", "), age)
}

export function example_db_query_row_context() {
    let id = 123
    let mutable username: string = ""
    let mutable created = time::Time {}
    let err = db.query_row_context(ctx, "SELECT username, created_at FROM users WHERE id=?", id).scan(&username, &created)
    when {
        err == sql::err_no_rows => {
            log::printf("no user with id %d\n", id)
        }
        err != nil => {
            log::fatalf("query error: %v\n", err)
        }
        _ => {
            log::printf("username is %q, account created on %s\n", username, created)
        }
    }
}

export function example_db_exec_context() {
    let id = 47
    let (result, mutable err) = db.exec_context(ctx, "UPDATE balances SET balance = balance + 10 WHERE user_id = ?", id)
    if err != nil {
        log::fatal(err)
    }
    let mutable rows: int64 = 0
    (rows, err) = result.rows_affected()
    if err != nil {
        log::fatal(err)
    }
    if rows != 1 {
        log::fatalf("expected to affect 1 row, affected %d", rows)
    }
}

export function example_db_query_multiple_result_sets() {
    let age = 27
    let q = "\ncreate temp table uid (id bigint); -- Create temp table for queries.\ninsert into uid\nselect id from users where age < ?; -- Populate temp table.\n\n-- First result set.\nselect\n\tusers.id, name\nfrom\n\tusers\n\tjoin uid on users.id = uid.id\n;\n\n-- Second result set.\nselect \n\tur.user, ur.role\nfrom\n\tuser_roles as ur\n\tjoin uid on uid.id = ur.user\n;\n\t"
    let (mutable rows, err) = db.query(q, age)
    if err != nil {
        log::fatal(err)
    }
    defer rows.close()
    while rows.next() {
        let mutable id: int64 = 0
        let mutable name: string = ""
        {
            let err = rows.scan(&id, &name)
            if err != nil {
                log::fatal(err)
            }
        }
        log::printf("id %d name is %s\n", id, name)
    }
    if not rows.next_result_set() {
        log::fatalf("expected more result sets: %v", rows.err())
    }
    let role_map = { 1: "user", 2: "admin", 3: "gopher" }
    while rows.next() {
        let mutable id: int64 = 0
        let mutable role: int64 = 0
        {
            let err = rows.scan(&id, &role)
            if err != nil {
                log::fatal(err)
            }
        }
        log::printf("id %d has role %s\n", id, role_map[role])
    }
    {
        let err = rows.err()
        if err != nil {
            log::fatal(err)
        }
    }
}

export function example_db_ping_context() {
    let (ctx, cancel) = context::with_timeout(ctx, 1 * time::SECOND)
    defer cancel()
    let mutable status = "up"
    {
        let err = db.ping_context(ctx)
        if err != nil {
            status = "down"
        }
    }
    log::println(status)
}

export function example_db_prepare() {
    let projects: [struct { mascot: string, release: integer }] = [struct { mascot: string, release: integer } { mascot: "tux", release: 1991 }, struct { mascot: string, release: integer } { mascot: "duke", release: 1996 }, struct { mascot: string, release: integer } { mascot: "gopher", release: 2009 }, struct { mascot: string, release: integer } { mascot: "moby dock", release: 2013 }]
    let (mutable stmt, err) = db.prepare("INSERT INTO projects(id, mascot, release, category) VALUES( ?, ?, ?, ? )")
    if err != nil {
        log::fatal(err)
    }
    defer stmt.close()
    for (id, project) in projects {
        {
            let (_, err) = stmt.exec(id + 1, project.mascot, project.release, "open source")
            if err != nil {
                log::fatal(err)
            }
        }
    }
}

export function example_tx_prepare() {
    let projects: [struct { mascot: string, release: integer }] = [struct { mascot: string, release: integer } { mascot: "tux", release: 1991 }, struct { mascot: string, release: integer } { mascot: "duke", release: 1996 }, struct { mascot: string, release: integer } { mascot: "gopher", release: 2009 }, struct { mascot: string, release: integer } { mascot: "moby dock", release: 2013 }]
    let (mutable tx, mutable err) = db.begin()
    if err != nil {
        log::fatal(err)
    }
    defer tx.rollback()
    let mutable stmt: &sql::Stmt = nil
    (stmt, err) = tx.prepare("INSERT INTO projects(id, mascot, release, category) VALUES( ?, ?, ?, ? )")
    if err != nil {
        log::fatal(err)
    }
    defer stmt.close()
    for (id, project) in projects {
        {
            let (_, err) = stmt.exec(id + 1, project.mascot, project.release, "open source")
            if err != nil {
                log::fatal(err)
            }
        }
    }
    {
        let err = tx.commit()
        if err != nil {
            log::fatal(err)
        }
    }
}

export function example_db_begin_tx() {
    let (mutable tx, err) = db.begin_tx(ctx, &sql::TxOptions { isolation: sql::LEVEL_SERIALIZABLE })
    if err != nil {
        log::fatal(err)
    }
    let id = 37
    let (_, exec_err) = tx.exec("UPDATE users SET status = ? WHERE id = ?", "paid", id)
    if exec_err != nil {
        _ = tx.rollback()
        log::fatal(exec_err)
    }
    {
        let err = tx.commit()
        if err != nil {
            log::fatal(err)
        }
    }
}

export function example_conn_exec_context() {
    let (mutable conn, mutable err) = db.conn(ctx)
    if err != nil {
        log::fatal(err)
    }
    defer conn.close()
    let id = 41
    let mutable result: sql::Result = nil
    (result, err) = conn.exec_context(ctx, "UPDATE balances SET balance = balance + 10 WHERE user_id = ?;", id)
    if err != nil {
        log::fatal(err)
    }
    let mutable rows: int64 = 0
    (rows, err) = result.rows_affected()
    if err != nil {
        log::fatal(err)
    }
    if rows != 1 {
        log::fatalf("expected single row affected, got %d rows affected", rows)
    }
}

export function example_tx_exec_context() {
    let (mutable tx, err) = db.begin_tx(ctx, &sql::TxOptions { isolation: sql::LEVEL_SERIALIZABLE })
    if err != nil {
        log::fatal(err)
    }
    let id = 37
    let (_, exec_err) = tx.exec_context(ctx, "UPDATE users SET status = ? WHERE id = ?", "paid", id)
    if exec_err != nil {
        {
            let rollback_err = tx.rollback()
            if rollback_err != nil {
                log::fatalf("update failed: %v, unable to rollback: %v\n", exec_err, rollback_err)
            }
        }
        log::fatalf("update failed: %v", exec_err)
    }
    {
        let err = tx.commit()
        if err != nil {
            log::fatal(err)
        }
    }
}

export function example_tx_rollback() {
    let (mutable tx, mutable err) = db.begin_tx(ctx, &sql::TxOptions { isolation: sql::LEVEL_SERIALIZABLE })
    if err != nil {
        log::fatal(err)
    }
    let id = 53
    (_, err) = tx.exec_context(ctx, "UPDATE drivers SET status = ? WHERE id = ?;", "assigned", id)
    if err != nil {
        {
            let rollback_err = tx.rollback()
            if rollback_err != nil {
                log::fatalf("update drivers: unable to rollback: %v", rollback_err)
            }
        }
        log::fatal(err)
    }
    (_, err) = tx.exec_context(ctx, "UPDATE pickups SET driver_id = $1;", id)
    if err != nil {
        {
            let rollback_err = tx.rollback()
            if rollback_err != nil {
                log::fatalf("update failed: %v, unable to back: %v", err, rollback_err)
            }
        }
        log::fatal(err)
    }
    {
        let err = tx.commit()
        if err != nil {
            log::fatal(err)
        }
    }
}

export function example_stmt() {
    let (mutable stmt, mutable err) = db.prepare_context(ctx, "SELECT username FROM users WHERE id = ?")
    if err != nil {
        log::fatal(err)
    }
    defer stmt.close()
    let id = 43
    let mutable username: string = ""
    err = stmt.query_row_context(ctx, id).scan(&username)
    when {
        err == sql::err_no_rows => {
            log::fatalf("no user with id %d", id)
        }
        err != nil => {
            log::fatal(err)
        }
        _ => {
            log::printf("username is %s\n", username)
        }
    }
}

export function example_stmt_query_row_context() {
    let (mutable stmt, mutable err) = db.prepare_context(ctx, "SELECT username FROM users WHERE id = ?")
    if err != nil {
        log::fatal(err)
    }
    defer stmt.close()
    let id = 43
    let mutable username: string = ""
    err = stmt.query_row_context(ctx, id).scan(&username)
    when {
        err == sql::err_no_rows => {
            log::fatalf("no user with id %d", id)
        }
        err != nil => {
            log::fatal(err)
        }
        _ => {
            log::printf("username is %s\n", username)
        }
    }
}

export function example_rows() {
    let age = 27
    let (mutable rows, err) = db.query_context(ctx, "SELECT name FROM users WHERE age=?", age)
    if err != nil {
        log::fatal(err)
    }
    defer rows.close()
    let mutable names = ([string])::with_length(0)
    while rows.next() {
        let mutable name: string = ""
        {
            let err = rows.scan(&name)
            if err != nil {
                log::fatal(err)
            }
        }
        names = names.appending(name)
    }
    {
        let err = rows.err()
        if err != nil {
            log::fatal(err)
        }
    }
    log::printf("%s are %d years old", strings::join(names, ", "), age)
}
