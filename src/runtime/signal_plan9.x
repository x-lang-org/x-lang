// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/signal_plan9.go
module runtime

struct SigTabT {
    flags: integer,
    name: string,
}

// Incoming notes are compared against this table using strncmp, so the
// order matters: longer patterns must appear before their prefixes.
// There are _SIG constants in os2_plan9.go for the table index of some
// of these.
// If you add entries to this table, you must respect the prefix ordering
// and also update the constant values is os2_plan9.go.
let sigtable: [SigTabT; 15] = [
    SigTabT { flags: SIG_THROW, name: "sys: trap: debug exception" },
    SigTabT { flags: SIG_THROW, name: "sys: trap: invalid opcode" },
    SigTabT { flags: SIG_PANIC, name: "sys: trap: fault read" },
    SigTabT { flags: SIG_PANIC, name: "sys: trap: fault write" },
    SigTabT { flags: SIG_PANIC, name: "sys: trap: divide error" },
    SigTabT { flags: SIG_PANIC, name: "sys: fp:" },
    SigTabT { flags: SIG_PANIC, name: "sys: trap:" },
    SigTabT { flags: SIG_NOTIFY, name: "sys: write on closed pipe" },
    SigTabT { flags: SIG_THROW, name: "sys:" },
    SigTabT { flags: SIG_GO_EXIT, name: "go: exit " },
    SigTabT { flags: SIG_KILL, name: "kill" },
    SigTabT { flags: SIG_NOTIFY + SIG_KILL, name: "interrupt" },
    SigTabT { flags: SIG_NOTIFY + SIG_KILL, name: "hangup" },
    SigTabT { flags: SIG_NOTIFY, name: "alarm" },
    SigTabT { flags: SIG_NOTIFY + SIG_THROW, name: "abort" }
]
