// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/database/sql/ctxutil.go
module sql

import context
import database.sql.driver
import errors

function ctx_driver_prepare(ctx: context::Context, ci: driver::Conn, query: string) -> (driver::Stmt, Error) {
    {
        let (ci_ctx, is) = try_as<driver::ConnPrepareContext>(ci)
        if is {
            return ci_ctx.prepare_context(ctx, query)
        }
    }
    let (si, err) = ci.prepare(query)
    if err == nil {
        wait race {
            _ => {
            }
            ctx.done().receive() => {
                si.close()
                return (nil, ctx.err())
            }
        }
    }
    return (si, err)
}

function ctx_driver_exec(ctx: context::Context, execer_ctx: driver::ExecerContext, execer: driver::Execer, query: string, nvdargs: [driver::NamedValue]) -> (driver::Result, Error) {
    if execer_ctx != nil {
        return execer_ctx.exec_context(ctx, query, nvdargs)
    }
    let (dargs, err) = named_value_to_value(nvdargs)
    if err != nil {
        return (nil, err)
    }
    wait race {
        _ => {
        }
        ctx.done().receive() => {
            return (nil, ctx.err())
        }
    }
    return execer.exec(query, dargs)
}

function ctx_driver_query(ctx: context::Context, queryer_ctx: driver::QueryerContext, queryer: driver::Queryer, query: string, nvdargs: [driver::NamedValue]) -> (driver::Rows, Error) {
    if queryer_ctx != nil {
        return queryer_ctx.query_context(ctx, query, nvdargs)
    }
    let (dargs, err) = named_value_to_value(nvdargs)
    if err != nil {
        return (nil, err)
    }
    wait race {
        _ => {
        }
        ctx.done().receive() => {
            return (nil, ctx.err())
        }
    }
    return queryer.query(query, dargs)
}

function ctx_driver_stmt_exec(ctx: context::Context, si: driver::Stmt, nvdargs: [driver::NamedValue]) -> (driver::Result, Error) {
    {
        let (si_ctx, is) = try_as<driver::StmtExecContext>(si)
        if is {
            return si_ctx.exec_context(ctx, nvdargs)
        }
    }
    let (dargs, err) = named_value_to_value(nvdargs)
    if err != nil {
        return (nil, err)
    }
    wait race {
        _ => {
        }
        ctx.done().receive() => {
            return (nil, ctx.err())
        }
    }
    return si.exec(dargs)
}

function ctx_driver_stmt_query(ctx: context::Context, si: driver::Stmt, nvdargs: [driver::NamedValue]) -> (driver::Rows, Error) {
    {
        let (si_ctx, is) = try_as<driver::StmtQueryContext>(si)
        if is {
            return si_ctx.query_context(ctx, nvdargs)
        }
    }
    let (dargs, err) = named_value_to_value(nvdargs)
    if err != nil {
        return (nil, err)
    }
    wait race {
        _ => {
        }
        ctx.done().receive() => {
            return (nil, ctx.err())
        }
    }
    return si.query(dargs)
}

function ctx_driver_begin(ctx: context::Context, opts: &TxOptions, ci: driver::Conn) -> (driver::Tx, Error) {
    {
        let (ci_ctx, is) = try_as<driver::ConnBeginTx>(ci)
        if is {
            let mutable dopts = driver::TxOptions {}
            if opts != nil {
                dopts.isolation = opts.isolation as driver::IsolationLevel
                dopts.read_only = opts.read_only
            }
            return ci_ctx.begin_tx(ctx, dopts)
        }
    }
    if opts != nil {
        if opts.isolation != LEVEL_DEFAULT {
            return (nil, errors::new("sql: driver does not support non-default isolation level"))
        }
        if opts.read_only {
            return (nil, errors::new("sql: driver does not support read-only transactions"))
        }
    }
    if ctx.done() == nil {
        return ci.begin()
    }
    let (txi, err) = ci.begin()
    if err == nil {
        wait race {
            _ => {
            }
            ctx.done().receive() => {
                txi.rollback()
                return (nil, ctx.err())
            }
        }
    }
    return (txi, err)
}

function named_value_to_value(named: [driver::NamedValue]) -> ([driver::Value], Error) {
    let mutable dargs = ([driver::Value])::with_length(named.length())
    for (n, param) in named {
        if param.name.length() > 0 {
            return (nil, errors::new("sql: driver does not support the use of Named Parameters"))
        }
        dargs[n] = param.value
    }
    return (dargs, nil)
}
