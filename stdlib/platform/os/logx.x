// X standard library: log package flag constants and panic helper (module logx)
//
// Defines the standard Go log flag bit values and a panic helper that logs
// the message through a Logger and then throws, mirroring log.Panic.

module logx

import logging

constant LOGX_LDATE = 1
constant LOGX_LTIME = 2
constant LOGX_LMICROSECONDS = 4
constant LOGX_LLONGFILE = 8
constant LOGX_LSHORTFILE = 16
constant LOGX_LUTC = 32
constant LOGX_LMSGPREFIX = 64
constant LOGX_LSTDFLAGS = 3

function logx_panic(logger: Logger, message: string) {
    let logged = logging.error(logger, message)
    throw message
}
