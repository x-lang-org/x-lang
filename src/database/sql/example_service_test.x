// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/database/sql/example_service_test.go
module sql_test

import context
import database.sql
import encoding.json
import fmt
import io
import log
import net.http
import time

export function example_open_db_service() {
    let (mutable db, err) = sql::open("driver-name", "database=test1")
    if err != nil {
        log::fatal(err)
    }
    db.set_conn_max_lifetime(0)
    db.set_max_idle_conns(50)
    db.set_max_open_conns(50)
    let s = &Service { db: db }
    http::listen_and_serve(":8080", s)
}

export struct Service {
    db: &sql::DB,
}

export function (mutable s: &Service).serve_http(w: http::ResponseWriter, mutable r: &http::Request) {
    let mutable db = s.db
    when r.url.path is {
        "/healthz" => {
            let (ctx, cancel) = context::with_timeout(r.context(), 1 * time::SECOND)
            defer cancel()
            let err = s.db.ping_context(ctx)
            if err != nil {
                http::error_val(w, fmt::sprintf("db down: %v", err), http::STATUS_FAILED_DEPENDENCY)
                return
            }
            w.write_header(http::STATUS_OK)
            return
        }
        "/quick-action" => {
            let (ctx, cancel) = context::with_timeout(r.context(), 3 * time::SECOND)
            defer cancel()
            let id = 5
            let org = 10
            let mutable name: string = ""
            let err = db.query_row_context(ctx, "\nselect\n\tp.name\nfrom\n\tpeople as p\n\tjoin organization as o on p.organization = o.id\nwhere\n\tp.id = :id\n\tand o.id = :org\n;", sql::named("id", id), sql::named("org", org)).scan(&name)
            if err != nil {
                if err == sql::err_no_rows {
                    http::error_val(w, "not found", http::STATUS_NOT_FOUND)
                    return
                }
                http::error_val(w, err.error(), http::STATUS_INTERNAL_SERVER_ERROR)
                return
            }
            io::write_string(w, name)
            return
        }
        "/long-action" => {
            let (ctx, cancel) = context::with_timeout(r.context(), 60 * time::SECOND)
            defer cancel()
            let mutable names: [string] = nil
            let (mutable rows, mutable err) = db.query_context(ctx, "select p.name from people as p where p.active = true;")
            if err != nil {
                http::error_val(w, err.error(), http::STATUS_INTERNAL_SERVER_ERROR)
                return
            }
            while rows.next() {
                let mutable name: string = ""
                err = rows.scan(&name)
                if err != nil {
                    break
                }
                names = names.appending(name)
            }
            {
                let close_err = rows.close()
                if close_err != nil {
                    http::error_val(w, close_err.error(), http::STATUS_INTERNAL_SERVER_ERROR)
                    return
                }
            }
            if err != nil {
                http::error_val(w, err.error(), http::STATUS_INTERNAL_SERVER_ERROR)
                return
            }
            {
                err = rows.err()
                if err != nil {
                    http::error_val(w, err.error(), http::STATUS_INTERNAL_SERVER_ERROR)
                    return
                }
            }
            json::new_encoder(w).encode(names)
            return
        }
        "/async-action" => {
            let (ctx, cancel) = context::with_timeout(context::background(), 10 * time::SECOND)
            defer cancel()
            let order_ref = "ABC123"
            let (mutable tx, mutable err) = db.begin_tx(ctx, &sql::TxOptions { isolation: sql::LEVEL_SERIALIZABLE })
            if err != nil {
                http::error_val(w, err.error(), http::STATUS_INTERNAL_SERVER_ERROR)
                return
            }
            (_, err) = tx.exec_context(ctx, "stored_proc_name", order_ref)
            if err != nil {
                tx.rollback()
                http::error_val(w, err.error(), http::STATUS_INTERNAL_SERVER_ERROR)
                return
            }
            err = tx.commit()
            if err != nil {
                http::error_val(w, "action in unknown state, check state before attempting again", http::STATUS_INTERNAL_SERVER_ERROR)
                return
            }
            w.write_header(http::STATUS_OK)
            return
        }
        _ => {
            http::error_val(w, "not found", http::STATUS_NOT_FOUND)
            return
        }
    }
}
