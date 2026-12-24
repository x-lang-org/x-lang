// X standard library: C <signal.h> handler-registration sentinel (module
// csignal)
//
// X signal handling is a polling interface (signal.watch installs a runtime
// flag handler and returns Result<unit, Error>).  C's SIG_ERR is the sentinel
// returned by signal() when handler installation fails; csignal.sig_err()
// produces the corresponding X failure result, and SIG_ERR's sentinel value
// is recorded as CSIGNAL_SIG_ERR.  SIG_DFL/SIG_IGN map to signal.default and
// signal.ignore in the signal module.

module csignal

import errors

constant CSIGNAL_SIG_ERR = -1

// The failure sentinel returned when installing a signal handler fails.
function csignal_sig_err() -> Result<unit, Error> {
    return Result.error(problem: errors.new(
        kind: ErrorKind.io_failure,
        message: "csignal: signal handler registration failed"))
}
