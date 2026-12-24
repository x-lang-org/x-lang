// X standard library: error classification and joining helpers (module errorx)
//
// X errors are flat Error records (kind, message, code); there is no wrapped
// error chain.  These helpers provide equality-style matching on kind+code and
// multi-error joining.

module errorx

import errors
import strings

function errorx_is(problem: Error, target: Error) -> boolean {
    return errors.kind_code(problem.kind) == errors.kind_code(target.kind) and problem.code == target.code
}

function errorx_join(problems: [Error]) -> Error {
    if problems.length() == 0 then {
        return errors.new(kind: ErrorKind.other, message: "")
    }
    let mutable message = problems[0].message
    let mutable index = 1
    while index < problems.length() {
        message = message + "\n" + problems[index].message
        index += 1
    }
    return errors.new(kind: problems[0].kind, message: message, code: problems[0].code)
}

function errorx_unsupported() -> Error {
    return errors.new(kind: ErrorKind.unsupported, message: "unsupported operation")
}

function errorx_unwrap(problem: Error) -> Option<Error> {
    return Option.none
}

// Sentinel error values mirroring Go's package-level sentinel errors.  X
// errors are flat records, so each sentinel has a stable code in addition to
// the exact Go message text.
constant ERRORX_CODE_EOF = 1001
constant ERRORX_CODE_UNEXPECTED_EOF = 1002
constant ERRORX_CODE_CLOSED_PIPE = 1003
constant ERRORX_CODE_NO_PROGRESS = 1004
constant ERRORX_CODE_SHORT_BUFFER = 1005
constant ERRORX_CODE_SHORT_WRITE = 1006
constant ERRORX_CODE_TIMEOUT = 1007
constant ERRORX_CODE_DEADLINE_EXCEEDED = 1008
constant ERRORX_CODE_NO_DEADLINE = 1009
constant ERRORX_CODE_NO_HANDLE = 1010
constant ERRORX_CODE_PROCESS_DONE = 1011
constant ERRORX_CODE_EXEC_DOT = 1012
constant ERRORX_CODE_EXEC_WAIT_DELAY = 1013
constant ERRORX_CODE_BUFIO_UNREAD_BYTE = 1014
constant ERRORX_CODE_BUFIO_UNREAD_RUNE = 1015
constant ERRORX_CODE_BUFIO_BUFFER_FULL = 1016
constant ERRORX_CODE_BUFIO_NEGATIVE_COUNT = 1017
constant ERRORX_CODE_BUFIO_TOO_LONG = 1018
constant ERRORX_CODE_BUFIO_NEGATIVE_ADVANCE = 1019
constant ERRORX_CODE_BUFIO_ADVANCE_TOO_FAR = 1020
constant ERRORX_CODE_BUFIO_BAD_READ_COUNT = 1021
constant ERRORX_CODE_BUFIO_FINAL_TOKEN = 1022
constant ERRORX_CODE_FLAG_HELP = 1023
constant ERRORX_CODE_FS_SKIP_DIR = 1024
constant ERRORX_CODE_FS_SKIP_ALL = 1025
constant ERRORX_CODE_FILEPATH_SKIP_DIR = 1026
constant ERRORX_CODE_FILEPATH_SKIP_ALL = 1027
constant ERRORX_CODE_INVALID = 1028
constant ERRORX_CODE_PERMISSION = 1029
constant ERRORX_CODE_EXIST = 1030
constant ERRORX_CODE_NOT_EXIST = 1031
constant ERRORX_CODE_CLOSED = 1032

function errorx_sentinel(code: integer, message: string) -> Error {
    return errors.new(kind: ErrorKind.other, message: message, code: code)
}

function errorx_io_eof() -> Error { return errorx_sentinel(ERRORX_CODE_EOF, "EOF") }
function errorx_io_unexpected_eof() -> Error { return errorx_sentinel(ERRORX_CODE_UNEXPECTED_EOF, "unexpected EOF") }
function errorx_io_err_closed_pipe() -> Error { return errorx_sentinel(ERRORX_CODE_CLOSED_PIPE, "io: read/write on closed pipe") }
function errorx_io_err_no_progress() -> Error { return errorx_sentinel(ERRORX_CODE_NO_PROGRESS, "multiple Read calls return no data or error") }
function errorx_io_err_short_buffer() -> Error { return errorx_sentinel(ERRORX_CODE_SHORT_BUFFER, "short buffer") }
function errorx_io_err_short_write() -> Error { return errorx_sentinel(ERRORX_CODE_SHORT_WRITE, "short write") }
function errorx_io_timeout() -> Error { return errorx_sentinel(ERRORX_CODE_TIMEOUT, "timeout") }
function errorx_os_err_deadline_exceeded() -> Error { return errorx_sentinel(ERRORX_CODE_DEADLINE_EXCEEDED, "i/o timeout") }
function errorx_os_err_no_deadline() -> Error { return errorx_sentinel(ERRORX_CODE_NO_DEADLINE, "file type does not support deadline") }
function errorx_os_err_no_handle() -> Error { return errorx_sentinel(ERRORX_CODE_NO_HANDLE, "os: process handle unavailable") }
function errorx_os_err_process_done() -> Error { return errorx_sentinel(ERRORX_CODE_PROCESS_DONE, "os: process already finished") }
function errorx_exec_err_dot() -> Error { return errorx_sentinel(ERRORX_CODE_EXEC_DOT, "cannot run executable found relative to current directory") }
function errorx_exec_err_wait_delay() -> Error { return errorx_sentinel(ERRORX_CODE_EXEC_WAIT_DELAY, "exec: WaitDelay expired before I/O complete") }
function errorx_bufio_err_invalid_unread_byte() -> Error { return errorx_sentinel(ERRORX_CODE_BUFIO_UNREAD_BYTE, "bufio: invalid use of UnreadByte") }
function errorx_bufio_err_invalid_unread_rune() -> Error { return errorx_sentinel(ERRORX_CODE_BUFIO_UNREAD_RUNE, "bufio: invalid use of UnreadRune") }
function errorx_bufio_err_buffer_full() -> Error { return errorx_sentinel(ERRORX_CODE_BUFIO_BUFFER_FULL, "bufio: buffer full") }
function errorx_bufio_err_negative_count() -> Error { return errorx_sentinel(ERRORX_CODE_BUFIO_NEGATIVE_COUNT, "bufio: negative count") }
function errorx_bufio_err_too_long() -> Error { return errorx_sentinel(ERRORX_CODE_BUFIO_TOO_LONG, "bufio.Scanner: token too long") }
function errorx_bufio_err_negative_advance() -> Error { return errorx_sentinel(ERRORX_CODE_BUFIO_NEGATIVE_ADVANCE, "bufio.Scanner: SplitFunc returns negative advance count") }
function errorx_bufio_err_advance_too_far() -> Error { return errorx_sentinel(ERRORX_CODE_BUFIO_ADVANCE_TOO_FAR, "bufio.Scanner: SplitFunc returns advance count beyond input") }
function errorx_bufio_err_bad_read_count() -> Error { return errorx_sentinel(ERRORX_CODE_BUFIO_BAD_READ_COUNT, "bufio.Scanner: Read returned impossible count") }
function errorx_bufio_err_final_token() -> Error { return errorx_sentinel(ERRORX_CODE_BUFIO_FINAL_TOKEN, "final token") }
function errorx_flag_err_help() -> Error { return errorx_sentinel(ERRORX_CODE_FLAG_HELP, "flag: help requested") }
function errorx_fs_skip_dir() -> Error { return errorx_sentinel(ERRORX_CODE_FS_SKIP_DIR, "skip this directory") }
function errorx_fs_skip_all() -> Error { return errorx_sentinel(ERRORX_CODE_FS_SKIP_ALL, "skip everything and stop the walk") }
function errorx_filepath_skip_dir() -> Error { return errorx_fs_skip_dir() }
function errorx_filepath_skip_all() -> Error { return errorx_fs_skip_all() }
function errorx_err_invalid() -> Error { return errorx_sentinel(ERRORX_CODE_INVALID, "invalid argument") }
function errorx_err_permission() -> Error { return errorx_sentinel(ERRORX_CODE_PERMISSION, "permission denied") }
function errorx_err_exist() -> Error { return errorx_sentinel(ERRORX_CODE_EXIST, "file already exists") }
function errorx_err_not_exist() -> Error { return errorx_sentinel(ERRORX_CODE_NOT_EXIST, "file does not exist") }
function errorx_err_closed() -> Error { return errorx_sentinel(ERRORX_CODE_CLOSED, "file already closed") }

function errorx_is_sentinel(problem: Error, code: integer) -> boolean {
    return problem.code == code
}

function errorx_is_timeout(problem: Error) -> boolean {
    let code = problem.code
    if code == ERRORX_CODE_TIMEOUT or code == ERRORX_CODE_DEADLINE_EXCEEDED then {
        return true
    }
    if code == 1460 or code == 258 or code == 110 or code == 10060 then {
        return true
    }
    let lower = strings.to_lower(problem.message)
    return strings.contains(lower, "timeout") or strings.contains(lower, "timed out") or strings.contains(lower, "deadline exceeded")
}

// ---- errors.As / errors.AsType ----
//
// X errors are flat Error records with no wrapped chain and no runtime type
// reflection, so every error value has exactly the Error record type.  As
// therefore matches when the target is an Error (the only error type in X);
// AsType returns the error itself with found=true.

function errorx_as(problem: Error, target: any) -> boolean {
    let _ = problem
    if target is Error then {
        return true
    }
    return false
}

function errorx_as_type(problem: Error) -> (Error, boolean) {
    return (problem, true)
}

function errorx_as_matching(problem: Error, predicate: function(Error) -> boolean) -> boolean {
    let check = predicate
    return check(problem)
}

constant ERRORX_CODE_HEX_ODD_LENGTH = 1033

function errorx_hex_err_length() -> Error {
    return errorx_sentinel(ERRORX_CODE_HEX_ODD_LENGTH, "encoding/hex: odd length hex string")
}
