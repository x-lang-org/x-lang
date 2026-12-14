// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/signal_dragonfly.go
module runtime

let mutable sigtable: [SigTabT; 33] = [
    SigTabT { flags: 0, name: "SIGNONE: no trap" },
    SigTabT { flags: SIG_NOTIFY + SIG_KILL, name: "SIGHUP: terminal line hangup" },
    SigTabT { flags: SIG_NOTIFY + SIG_KILL, name: "SIGINT: interrupt" },
    SigTabT { flags: SIG_NOTIFY + SIG_THROW, name: "SIGQUIT: quit" },
    SigTabT { flags: SIG_THROW + SIG_UNBLOCK_inner, name: "SIGILL: illegal instruction" },
    SigTabT { flags: SIG_THROW + SIG_UNBLOCK_inner, name: "SIGTRAP: trace trap" },
    SigTabT { flags: SIG_NOTIFY + SIG_THROW, name: "SIGABRT: abort" },
    SigTabT { flags: SIG_THROW, name: "SIGEMT: emulate instruction executed" },
    SigTabT { flags: SIG_PANIC + SIG_UNBLOCK_inner, name: "SIGFPE: floating-point exception" },
    SigTabT { flags: 0, name: "SIGKILL: kill" },
    SigTabT { flags: SIG_PANIC + SIG_UNBLOCK_inner, name: "SIGBUS: bus error" },
    SigTabT { flags: SIG_PANIC + SIG_UNBLOCK_inner, name: "SIGSEGV: segmentation violation" },
    SigTabT { flags: SIG_THROW, name: "SIGSYS: bad system call" },
    SigTabT { flags: SIG_NOTIFY, name: "SIGPIPE: write to broken pipe" },
    SigTabT { flags: SIG_NOTIFY, name: "SIGALRM: alarm clock" },
    SigTabT { flags: SIG_NOTIFY + SIG_KILL, name: "SIGTERM: termination" },
    SigTabT { flags: SIG_NOTIFY + SIG_IGN_inner, name: "SIGURG: urgent condition on socket" },
    SigTabT { flags: 0, name: "SIGSTOP: stop" },
    SigTabT { flags: SIG_NOTIFY + SIG_DEFAULT + SIG_IGN_inner, name: "SIGTSTP: keyboard stop" },
    SigTabT { flags: SIG_NOTIFY + SIG_DEFAULT + SIG_IGN_inner, name: "SIGCONT: continue after stop" },
    SigTabT { flags: SIG_NOTIFY + SIG_UNBLOCK_inner + SIG_IGN_inner, name: "SIGCHLD: child status has changed" },
    SigTabT { flags: SIG_NOTIFY + SIG_DEFAULT + SIG_IGN_inner, name: "SIGTTIN: background read from tty" },
    SigTabT { flags: SIG_NOTIFY + SIG_DEFAULT + SIG_IGN_inner, name: "SIGTTOU: background write to tty" },
    SigTabT { flags: SIG_NOTIFY + SIG_IGN_inner, name: "SIGIO: i/o now possible" },
    SigTabT { flags: SIG_NOTIFY, name: "SIGXCPU: cpu limit exceeded" },
    SigTabT { flags: SIG_NOTIFY, name: "SIGXFSZ: file size limit exceeded" },
    SigTabT { flags: SIG_NOTIFY, name: "SIGVTALRM: virtual alarm clock" },
    SigTabT { flags: SIG_NOTIFY + SIG_UNBLOCK_inner, name: "SIGPROF: profiling alarm clock" },
    SigTabT { flags: SIG_NOTIFY + SIG_IGN_inner, name: "SIGWINCH: window size change" },
    SigTabT { flags: SIG_NOTIFY + SIG_IGN_inner, name: "SIGINFO: status request from keyboard" },
    SigTabT { flags: SIG_NOTIFY, name: "SIGUSR1: user-defined signal 1" },
    SigTabT { flags: SIG_NOTIFY, name: "SIGUSR2: user-defined signal 2" },
    SigTabT { flags: SIG_NOTIFY, name: "SIGTHR: reserved" }
]
