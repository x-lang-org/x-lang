// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !windows && !plan9

// Translated from go1.27.5 src/log/syslog/syslog.go
module syslog

import errors
import fmt
import log
import net
import os
import strings
import sync
import time

// The Priority is a combination of the syslog facility and
// severity. For example, `LOG_ALERT` | `LOG_FTP` sends an alert severity
// message from the FTP facility. The default severity is `LOG_EMERG`;
// the default facility is `LOG_KERN`.
export type Priority = integer

const SEVERITY_MASK = 0x07

const FACILITY_MASK = 0xf8

// From /usr/include/sys/syslog.h.
// These are the same on Linux, BSD, and OS X.
export const LOG_EMERG: Priority = 0

export const LOG_ALERT: Priority = 1

export const LOG_CRIT: Priority = 2

export const LOG_ERR: Priority = 3

export const LOG_WARNING: Priority = 4

export const LOG_NOTICE: Priority = 5

export const LOG_INFO: Priority = 6

export const LOG_DEBUG: Priority = 7

// From /usr/include/sys/syslog.h.
// These are the same up to LOG_FTP on Linux, BSD, and OS X.
export const LOG_KERN: Priority = 0

export const LOG_USER: Priority = 8

export const LOG_MAIL: Priority = 16

export const LOG_DAEMON: Priority = 24

export const LOG_AUTH: Priority = 32

export const LOG_SYSLOG: Priority = 40

export const LOG_LPR: Priority = 48

export const LOG_NEWS: Priority = 56

export const LOG_UUCP: Priority = 64

export const LOG_CRON: Priority = 72

export const LOG_AUTHPRIV: Priority = 80

export const LOG_FTP: Priority = 88

export const LOG_LOCAL0: Priority = 128

export const LOG_LOCAL1: Priority = 136

export const LOG_LOCAL2: Priority = 144

export const LOG_LOCAL3: Priority = 152

export const LOG_LOCAL4: Priority = 160

export const LOG_LOCAL5: Priority = 168

export const LOG_LOCAL6: Priority = 176

export const LOG_LOCAL7: Priority = 184

// A Writer is a connection to a syslog server.
export struct Writer {
    priority: Priority,
    tag: string,
    hostname: string,
    network: string,
    raddr: string,
    mu: sync::Mutex,
    conn: ServerConn,
}

// This interface and the separate syslog_unix.go file exist for
// Solaris support as implemented by gccgo. On Solaris you cannot
// simply open a TCP connection to the syslog daemon. The gccgo
// sources have a syslog_solaris.go file that implements unixSyslog to
// return a type that satisfies this interface and simply calls the C
// library syslog function.
interface ServerConn {
    private function write_string(p: Priority, hostname: string, tag: string, s: string, nl: string) -> Error
    private function close() -> Error
}

struct NetConn {
    local: boolean,
    conn: net::Conn,
}

// new establishes a new connection to the system log daemon. Each
// write to the returned writer sends a log message with the given
// priority (a combination of the syslog facility and severity) and
// prefix tag. If tag is empty, the `os::args`[0] is used.
export function new(priority: Priority, tag: string) -> (&Writer, Error) {
    return dial("", "", priority, tag)
}

// dial establishes a connection to a log daemon by connecting to
// address raddr on the specified network. Each write to the returned
// writer sends a log message with the facility and severity
// (from priority) and tag. If tag is empty, the `os::args`[0] is used.
// If network is empty, Dial will connect to the local syslog server.
// Otherwise, see the documentation for net.Dial for valid values
// of network and raddr.
export function dial(network: string, raddr: string, priority: Priority, mutable tag: string) -> (&Writer, Error) {
    if priority < 0 or priority > LOG_LOCAL7 | LOG_DEBUG {
        return (nil, errors::new("log/syslog: invalid priority"))
    }
    if tag == "" {
        tag = os::args[0]
    }
    let (hostname, _) = os::hostname()
    let mutable w = &Writer { priority: priority, tag: tag, hostname: hostname, network: network, raddr: raddr }
    w.mu.lock()
    defer w.mu.unlock()
    let err = w.connect()
    if err != nil {
        return (nil, err)
    }
    return (w, nil)
}

// Writer.connect makes a connection to the syslog server.
// It must be called with w.mu held.
function (mutable w: &Writer).connect() -> Error {
    let mutable err: Error = nil
    if w.conn != nil {
        w.conn.close()
        w.conn = nil
    }
    if w.network == "" {
        (w.conn, err) = unix_syslog()
        if w.hostname == "" {
            w.hostname = "localhost"
        }
    } else {
        let mutable c: net::Conn = nil
        (c, err) = net::dial(w.network, w.raddr)
        if err == nil {
            w.conn = &NetConn { conn: c, local: w.network == "unixgram" or w.network == "unix" }
            if w.hostname == "" {
                w.hostname = c.local_addr().string()
            }
        }
    }
    return err
}

// Writer.write sends a log message to the syslog daemon.
export function (mutable w: &Writer).write(b: [byte]) -> (integer, Error) {
    return w.write_and_retry(w.priority, b as string)
}

// Writer.close closes a connection to the syslog daemon.
export function (mutable w: &Writer).close() -> Error {
    w.mu.lock()
    defer w.mu.unlock()
    if w.conn != nil {
        let err = w.conn.close()
        w.conn = nil
        return err
    }
    return nil
}

// Writer.emerg logs a message with severity `LOG_EMERG`, ignoring the severity
// passed to New.
export function (mutable w: &Writer).emerg(m: string) -> Error {
    let (_, err) = w.write_and_retry(LOG_EMERG, m)
    return err
}

// Writer.alert logs a message with severity `LOG_ALERT`, ignoring the severity
// passed to New.
export function (mutable w: &Writer).alert(m: string) -> Error {
    let (_, err) = w.write_and_retry(LOG_ALERT, m)
    return err
}

// Writer.crit logs a message with severity `LOG_CRIT`, ignoring the severity
// passed to New.
export function (mutable w: &Writer).crit(m: string) -> Error {
    let (_, err) = w.write_and_retry(LOG_CRIT, m)
    return err
}

// Writer.err logs a message with severity `LOG_ERR`, ignoring the severity
// passed to New.
export function (mutable w: &Writer).err(m: string) -> Error {
    let (_, err) = w.write_and_retry(LOG_ERR, m)
    return err
}

// Writer.warning logs a message with severity `LOG_WARNING`, ignoring the
// severity passed to New.
export function (mutable w: &Writer).warning(m: string) -> Error {
    let (_, err) = w.write_and_retry(LOG_WARNING, m)
    return err
}

// Writer.notice logs a message with severity `LOG_NOTICE`, ignoring the
// severity passed to New.
export function (mutable w: &Writer).notice(m: string) -> Error {
    let (_, err) = w.write_and_retry(LOG_NOTICE, m)
    return err
}

// Writer.info logs a message with severity `LOG_INFO`, ignoring the severity
// passed to New.
export function (mutable w: &Writer).info(m: string) -> Error {
    let (_, err) = w.write_and_retry(LOG_INFO, m)
    return err
}

// Writer.debug logs a message with severity `LOG_DEBUG`, ignoring the severity
// passed to New.
export function (mutable w: &Writer).debug(m: string) -> Error {
    let (_, err) = w.write_and_retry(LOG_DEBUG, m)
    return err
}

function (mutable w: &Writer).write_and_retry(p: Priority, s: string) -> (integer, Error) {
    let pr = (w.priority & FACILITY_MASK) | (p & SEVERITY_MASK)
    w.mu.lock()
    defer w.mu.unlock()
    if w.conn != nil {
        {
            let (n, err) = w.write_inner(pr, s)
            if err == nil {
                return (n, nil)
            }
        }
    }
    {
        let err = w.connect()
        if err != nil {
            return (0, err)
        }
    }
    return w.write_inner(pr, s)
}

// Writer.write_inner generates and writes a syslog formatted string. The
// format is as follows: <PRI>TIMESTAMP HOSTNAME TAG[PID]: MSG
function (w: &Writer).write_inner(p: Priority, msg: string) -> (integer, Error) {
    let mutable nl = ""
    if not strings::has_suffix(msg, "\n") {
        nl = "\n"
    }
    let err = w.conn.write_string(p, w.hostname, w.tag, msg, nl)
    if err != nil {
        return (0, err)
    }
    return (msg.length(), nil)
}

function (n: &NetConn).write_string(p: Priority, hostname: string, tag: string, msg: string, nl: string) -> Error {
    if n.local {
        let timestamp = time::now().format(time::STAMP)
        let (_, err) = fmt::fprintf(n.conn, "<%d>%s %s[%d]: %s%s", p, timestamp, tag, os::getpid(), msg, nl)
        return err
    }
    let timestamp = time::now().format(time::RFC3339)
    let (_, err) = fmt::fprintf(n.conn, "<%d>%s %s %s[%d]: %s%s", p, timestamp, hostname, tag, os::getpid(), msg, nl)
    return err
}

function (n: &NetConn).close() -> Error {
    return n.conn.close()
}

// new_logger creates a `log::Logger` whose output is written to the
// system log service with the specified priority, a combination of
// the syslog facility and severity. The logFlag argument is the flag
// set passed through to `log::new` to create the Logger.
export function new_logger(p: Priority, log_flag: integer) -> (&log::Logger, Error) {
    let (s, err) = new(p, "")
    if err != nil {
        return (nil, err)
    }
    return (log::new(s, "", log_flag), nil)
}
