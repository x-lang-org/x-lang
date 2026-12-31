// X standard library: C23 <setjmp.h> non-local jumps (module csetjmp)
//
// setjmp/longjmp are implemented as exception (throw)-based non-local exits:
// a JmpBuf records the jump target identity, thread and whether it is active.
// csetjmp.setjmp fills the buffer, then runs a body function; calling
// csetjmp.longjmp with that buffer from anywhere inside the body unwinds back
// to setjmp, which returns the provided value (never 0: zero is replaced by 1,
// matching C's setjmp contract).  If the body returns normally, setjmp
// returns 0.  Cross-thread longjmp is rejected because the jump signal carries
// the originating thread id.

module csetjmp

import errors
import thread

alias JmpBufAlias = JmpBuf

record JmpBuf {
    id: integer,
    thread_id: integer,
    active: boolean,
}

choice JmpSignal {
    jmp_long(value: integer, target: integer, thread_id: integer),
}

// The last allocated jump buffer id, so nested setjmp frames get distinct
// identities.
record JmpCounter {
    next_id: integer,
}

constant CSETJMP_IDS: [JmpCounter] = [JmpCounter(next_id: 0)]

function csetjmp_next_id() -> integer {
    let mutable counter = CSETJMP_IDS[0]
    counter.next_id = counter.next_id + 1
    return counter.next_id
}

// setjmp: initialises buf as a jump target and invokes body.  Returns 0 when
// body completes normally, or the non-zero value passed to longjmp.
function csetjmp_setjmp(mutable buf: JmpBuf, body: function() -> unit) -> integer {
    let id = csetjmp_next_id()
    buf.id = id
    buf.thread_id = thread.current_id()
    buf.active = true
    try {
        body()
    } catch problem {
        when problem is {
            JmpSignal.jmp_long(value: v, target: target_id, thread_id: other) => {
                if target_id != id then {
                    throw problem
                }
                if other != buf.thread_id then {
                    throw problem
                }
                buf.active = false
                if v == 0 then {
                    return 1
                }
                return v
            }
            _ => { throw problem }
        }
    }
    buf.active = false
    return 0
}

// longjmp: launches the non-local jump to buf's active setjmp frame.
function csetjmp_longjmp(buf: JmpBuf, value: integer) {
    if not buf.active then {
        errors.panic("csetjmp.longjmp: jump buffer is not active")
    }
    throw JmpSignal.jmp_long(value: value, target: buf.id, thread_id: buf.thread_id)
}
