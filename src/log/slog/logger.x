// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/log/slog/logger.go
module slog

import bytes
import context
import log as log_pkg
import log.internal as loginternal
import log.slog.internal
import runtime
import sync.atomic
import time as time_pkg

let mutable default_logger: atomic::Pointer<Logger>

let mutable log_logger_level: LevelVar

// set_log_logger_level controls the level for the bridge to the [log] package.
// Before `set_default` is called, slog top-level logging functions call the default `log_pkg::Logger`.
// In that mode, SetLogLoggerLevel sets the minimum level for those calls.
// By default, the minimum level is Info, so calls to `debug`
// (as well as top-level logging calls at lower levels)
// will not be passed to the log.Logger. After calling
// slog.SetLogLoggerLevel(slog.LevelDebug)
// calls to `debug` will be passed to the log.Logger.
// After `set_default` is called, calls to the default `log_pkg::Logger` are passed to the
// slog default handler. In that mode,
// SetLogLoggerLevel sets the level at which those calls are logged.
// That is, after calling
// slog.SetLogLoggerLevel(slog.LevelDebug)
// A call to `log_pkg::printf` will result in output at level `LEVEL_DEBUG`.
// SetLogLoggerLevel returns the previous value.
export function set_log_logger_level(level: Level) -> Level {
    let mutable old_level: Level = 0
    old_level = log_logger_level.level()
    log_logger_level.set(level)
    return old_level
}

function init() {
    default_logger.store(new(new_default_handler(loginternal::default_output)))
}

// default returns the default `Logger`.
export function default() -> &Logger {
    return default_logger.load()
}

// set_default makes l the default `Logger`, which is used by
// the top-level functions `info`, `debug` and so on.
// After this call, output from the log package's default Logger
// (as with `log_pkg::print`, etc.) will be logged using l's Handler,
// at a level controlled by `set_log_logger_level`.
export function set_default(mutable l: &Logger) {
    default_logger.store(l)
    {
        let (_, ok) = try_as<&DefaultHandler>(l.handler())
        if not ok {
            let capture_pc = log_pkg::flags() & (log_pkg::LSHORTFILE | log_pkg::LLONGFILE) != 0
            log_pkg::set_output(&HandlerWriter { h: l.handler(), level: &log_logger_level, capture_pc: capture_pc })
            log_pkg::set_flags(0)
        }
    }
}

// HandlerWriter is an io.Writer that calls a Handler.
// It is used to link the default log.Logger to the default slog.Logger.
struct HandlerWriter {
    h: Handler,
    level: Leveler,
    capture_pc: boolean,
}

export function (w: &HandlerWriter).write(mutable buf: [byte]) -> (integer, Error) {
    let level = w.level.level()
    if not w.h.enabled(context::background(), level) {
        return (0, nil)
    }
    let mutable pc: uintptr = 0
    if not internal::ignore_pc and w.capture_pc {
        let pcs: [uintptr; 1] = ([uintptr; 1])::zero()
        runtime::callers(4, pcs[..])
        pc = pcs[0]
    }
    let orig_len = buf.length()
    buf = bytes::trim_suffix(buf, ['\n'])
    let r = new_record(time_pkg::now(), level, buf as string, pc)
    return (orig_len, w.h.handle(context::background(), r))
}

// A Logger records structured information about each call to its
// Log, Debug, Info, Warn, and Error methods.
// For each call, it creates a `Record` and passes it to a `Handler`.
// To create a new Logger, call `new` or a Logger method
// that begins "With".
export struct Logger {
    handler_field: Handler,
}

function (l: &Logger).clone() -> &Logger {
    let mutable c = *l
    return &c
}

// Logger.handler returns l's Handler.
export function (l: &Logger).handler() -> Handler {
    return l.handler_field
}

// Logger.with returns a Logger that includes the given attributes
// in each output operation. Arguments are converted to
// attributes as if by `Logger.log`.
export function (mutable l: &Logger).with(args: [any]...) -> &Logger {
    if args.length() == 0 {
        return l
    }
    let mutable c = l.clone()
    c.handler_field = l.handler_field.with_attrs(args_to_attr_slice(args))
    return c
}

// Logger.with_group returns a Logger that starts a group, if name is non-empty.
// The keys of all attributes added to the Logger will be qualified by the given
// name. (How that qualification happens depends on the `Handler.with_group`
// method of the Logger's Handler.)
// If name is empty, WithGroup returns the receiver.
export function (mutable l: &Logger).with_group(name: string) -> &Logger {
    if name == "" {
        return l
    }
    let mutable c = l.clone()
    c.handler_field = l.handler_field.with_group(name)
    return c
}

// new creates a new Logger with the given non-nil Handler.
export function new(h: Handler) -> &Logger {
    if h == nil {
        panic("nil Handler")
    }
    return &Logger { handler_field: h }
}

// with_val calls `Logger.with` on the default logger.
export function with_val(args: [any]...) -> &Logger {
    return default().with(args...)
}

// Logger.enabled reports whether l emits log records at the given context and level.
export function (mutable l: &Logger).enabled(mutable ctx: context::Context, level: Level) -> boolean {
    if ctx == nil {
        ctx = context::background()
    }
    return l.handler().enabled(ctx, level)
}

// new_log_logger returns a new `log_pkg::Logger` such that each call to its Output method
// dispatches a Record to the specified handler. The logger acts as a bridge from
// the older log API to newer structured logging handlers.
export function new_log_logger(h: Handler, level: Level) -> &log_pkg::Logger {
    return log_pkg::new(&HandlerWriter { h: h, level: level, capture_pc: true }, "", 0)
}

// Logger.log emits a log record with the current time and the given level and message.
// The Record's Attrs consist of the Logger's attributes followed by
// the Attrs specified by args.
// The attribute arguments are processed as follows:
// - If an argument is an Attr, it is used as is.
// - If an argument is a string and this is not the last argument,
// the following argument is treated as the value and the two are combined
// into an Attr.
// - Otherwise, the argument is treated as a value with key "!BADKEY".
export function (mutable l: &Logger).log(ctx: context::Context, level: Level, msg: string, args: [any]...) {
    l.log_inner(ctx, level, msg, args...)
}

// Logger.log_attrs is a more efficient version of `Logger.log` that accepts only Attrs.
export function (mutable l: &Logger).log_attrs(ctx: context::Context, level: Level, msg: string, attrs: [Attr]...) {
    l.log_attrs_inner(ctx, level, msg, attrs...)
}

// Logger.debug logs at `LEVEL_DEBUG`.
// It uses `context::background` internally; to specify the context, use
// `Logger.debug_context`.
export function (mutable l: &Logger).debug(msg: string, args: [any]...) {
    l.log_inner(context::background(), LEVEL_DEBUG, msg, args...)
}

// Logger.debug_context logs at `LEVEL_DEBUG` with the given context.
export function (mutable l: &Logger).debug_context(ctx: context::Context, msg: string, args: [any]...) {
    l.log_inner(ctx, LEVEL_DEBUG, msg, args...)
}

// Logger.info logs at `LEVEL_INFO`.
// It uses `context::background` internally; to specify the context, use
// `Logger.info_context`.
export function (mutable l: &Logger).info(msg: string, args: [any]...) {
    l.log_inner(context::background(), LEVEL_INFO, msg, args...)
}

// Logger.info_context logs at `LEVEL_INFO` with the given context.
export function (mutable l: &Logger).info_context(ctx: context::Context, msg: string, args: [any]...) {
    l.log_inner(ctx, LEVEL_INFO, msg, args...)
}

// Logger.warn logs at `LEVEL_WARN`.
// It uses `context::background` internally; to specify the context, use
// `Logger.warn_context`.
export function (mutable l: &Logger).warn(msg: string, args: [any]...) {
    l.log_inner(context::background(), LEVEL_WARN, msg, args...)
}

// Logger.warn_context logs at `LEVEL_WARN` with the given context.
export function (mutable l: &Logger).warn_context(ctx: context::Context, msg: string, args: [any]...) {
    l.log_inner(ctx, LEVEL_WARN, msg, args...)
}

// Logger.error logs at `LEVEL_ERROR`.
// It uses `context::background` internally; to specify the context, use
// `Logger.error_context`.
export function (mutable l: &Logger).error(msg: string, args: [any]...) {
    l.log_inner(context::background(), LEVEL_ERROR, msg, args...)
}

// Logger.error_context logs at `LEVEL_ERROR` with the given context.
export function (mutable l: &Logger).error_context(ctx: context::Context, msg: string, args: [any]...) {
    l.log_inner(ctx, LEVEL_ERROR, msg, args...)
}

// Logger.log_inner is the low-level logging method for methods that take ...any.
// It must always be called directly by an exported logging method
// or function, because it uses a fixed call depth to obtain the pc.
function (mutable l: &Logger).log_inner(mutable ctx: context::Context, level: Level, msg: string, args: [any]...) {
    if ctx == nil {
        ctx = context::background()
    }
    if not l.enabled(ctx, level) {
        return
    }
    let mutable pc: uintptr = 0
    if not internal::ignore_pc {
        let pcs: [uintptr; 1] = ([uintptr; 1])::zero()
        runtime::callers(3, pcs[..])
        pc = pcs[0]
    }
    let mutable r = new_record(time_pkg::now(), level, msg, pc)
    r.add(args...)
    _ = l.handler().handle(ctx, r)
}

// Logger.log_attrs_inner is like `Logger.log`, but for methods that take ...Attr.
function (mutable l: &Logger).log_attrs_inner(mutable ctx: context::Context, level: Level, msg: string, attrs: [Attr]...) {
    if ctx == nil {
        ctx = context::background()
    }
    if not l.enabled(ctx, level) {
        return
    }
    let mutable pc: uintptr = 0
    if not internal::ignore_pc {
        let pcs: [uintptr; 1] = ([uintptr; 1])::zero()
        runtime::callers(3, pcs[..])
        pc = pcs[0]
    }
    let mutable r = new_record(time_pkg::now(), level, msg, pc)
    r.add_attrs(attrs...)
    _ = l.handler().handle(ctx, r)
}

// debug calls `Logger.debug` on the default logger.
// It uses `context::background` internally; to specify the context, use
// `debug_context`.
export function debug(msg: string, args: [any]...) {
    default().log_inner(context::background(), LEVEL_DEBUG, msg, args...)
}

// debug_context calls `Logger.debug_context` on the default logger.
export function debug_context(ctx: context::Context, msg: string, args: [any]...) {
    default().log_inner(ctx, LEVEL_DEBUG, msg, args...)
}

// info calls `Logger.info` on the default logger.
// It uses `context::background` internally; to specify the context, use
// `info_context`.
export function info(msg: string, args: [any]...) {
    default().log_inner(context::background(), LEVEL_INFO, msg, args...)
}

// info_context calls `Logger.info_context` on the default logger.
export function info_context(ctx: context::Context, msg: string, args: [any]...) {
    default().log_inner(ctx, LEVEL_INFO, msg, args...)
}

// warn calls `Logger.warn` on the default logger.
// It uses `context::background` internally; to specify the context, use
// `warn_context`.
export function warn(msg: string, args: [any]...) {
    default().log_inner(context::background(), LEVEL_WARN, msg, args...)
}

// warn_context calls `Logger.warn_context` on the default logger.
export function warn_context(ctx: context::Context, msg: string, args: [any]...) {
    default().log_inner(ctx, LEVEL_WARN, msg, args...)
}

// error_val calls `Logger.error` on the default logger.
// It uses `context::background` internally; to specify the context, use
// `error_context`.
export function error_val(msg: string, args: [any]...) {
    default().log_inner(context::background(), LEVEL_ERROR, msg, args...)
}

// error_context calls `Logger.error_context` on the default logger.
export function error_context(ctx: context::Context, msg: string, args: [any]...) {
    default().log_inner(ctx, LEVEL_ERROR, msg, args...)
}

// log calls `Logger.log` on the default logger.
export function log(ctx: context::Context, level: Level, msg: string, args: [any]...) {
    default().log_inner(ctx, level, msg, args...)
}

// log_attrs calls `Logger.log_attrs` on the default logger.
export function log_attrs(ctx: context::Context, level: Level, msg: string, attrs: [Attr]...) {
    default().log_attrs_inner(ctx, level, msg, attrs...)
}
