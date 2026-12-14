// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/pkgbits/sync.go
module pkgbits

import fmt
import runtime
import strings

// fmt_frames formats a backtrace for reporting reader/writer desyncs.
function fmt_frames(pcs: [uintptr]...) -> [string] {
    let mutable res = ([string])::with_capacity(pcs.length())
    walk_frames(pcs, function(file: string, line: integer, mutable name: string, offset: uintptr) {
        name = strings::trim_prefix(name, "cmd/compile/internal/noder.")
        res = res.appending(fmt::sprintf("%s:%v: %s +0x%v", file, line, name, offset))
    })
    return res
}

type FrameVisitor = (string, integer, string, uintptr) -> unit

// walk_frames calls visit for each call frame represented by pcs.
// pcs should be a slice of PCs, as returned by runtime.Callers.
function walk_frames(pcs: [uintptr], visit: FrameVisitor) {
    if pcs.length() == 0 {
        return
    }
    let mutable frames = runtime::callers_frames(pcs)
    loop {
        let (frame, more) = frames.next()
        visit(frame.file, frame.line, frame.function, frame.pc - frame.entry)
        if not more {
            return
        }
    }
}

// SyncMarker is an enum type that represents markers that may be
// written to export data to ensure the reader and writer stay
// synchronized.
export type SyncMarker = integer

// Low-level coding markers.
export const SYNC_EOF: SyncMarker = 1

export const SYNC_BOOL: SyncMarker = 2

export const SYNC_INT64: SyncMarker = 3

export const SYNC_UINT64: SyncMarker = 4

export const SYNC_STRING: SyncMarker = 5

export const SYNC_VALUE: SyncMarker = 6

export const SYNC_VAL: SyncMarker = 7

export const SYNC_RELOCS: SyncMarker = 8

export const SYNC_RELOC: SyncMarker = 9

export const SYNC_USE_RELOC: SyncMarker = 10

// Higher-level object and type markers.
export const SYNC_PUBLIC: SyncMarker = 11

export const SYNC_POS: SyncMarker = 12

export const SYNC_POS_BASE: SyncMarker = 13

export const SYNC_OBJECT: SyncMarker = 14

export const SYNC_OBJECT1: SyncMarker = 15

export const SYNC_PKG: SyncMarker = 16

export const SYNC_PKG_DEF: SyncMarker = 17

export const SYNC_METHOD: SyncMarker = 18

export const SYNC_TYPE: SyncMarker = 19

export const SYNC_TYPE_IDX: SyncMarker = 20

export const SYNC_TYPE_PARAM_NAMES: SyncMarker = 21

export const SYNC_SIGNATURE: SyncMarker = 22

export const SYNC_PARAMS: SyncMarker = 23

export const SYNC_PARAM: SyncMarker = 24

export const SYNC_CODE_OBJ: SyncMarker = 25

export const SYNC_SYM: SyncMarker = 26

export const SYNC_LOCAL_IDENT: SyncMarker = 27

export const SYNC_SELECTOR: SyncMarker = 28

// Private markers (only known to cmd/compile).
export const SYNC_PRIVATE: SyncMarker = 29

export const SYNC_FUNC_EXT: SyncMarker = 30

export const SYNC_VAR_EXT: SyncMarker = 31

export const SYNC_TYPE_EXT: SyncMarker = 32

export const SYNC_PRAGMA: SyncMarker = 33

export const SYNC_EXPR_LIST: SyncMarker = 34

export const SYNC_EXPRS: SyncMarker = 35

export const SYNC_EXPR: SyncMarker = 36

export const SYNC_EXPR_TYPE: SyncMarker = 37

export const SYNC_ASSIGN: SyncMarker = 38

export const SYNC_OP: SyncMarker = 39

export const SYNC_FUNC_LIT: SyncMarker = 40

export const SYNC_COMP_LIT: SyncMarker = 41

export const SYNC_DECL: SyncMarker = 42

export const SYNC_FUNC_BODY: SyncMarker = 43

export const SYNC_OPEN_SCOPE: SyncMarker = 44

export const SYNC_CLOSE_SCOPE: SyncMarker = 45

export const SYNC_CLOSE_ANOTHER_SCOPE: SyncMarker = 46

export const SYNC_DECL_NAMES: SyncMarker = 47

export const SYNC_DECL_NAME: SyncMarker = 48

export const SYNC_STMTS: SyncMarker = 49

export const SYNC_BLOCK_STMT: SyncMarker = 50

export const SYNC_IF_STMT: SyncMarker = 51

export const SYNC_FOR_STMT: SyncMarker = 52

export const SYNC_SWITCH_STMT: SyncMarker = 53

export const SYNC_RANGE_STMT: SyncMarker = 54

export const SYNC_CASE_CLAUSE: SyncMarker = 55

export const SYNC_COMM_CLAUSE: SyncMarker = 56

export const SYNC_SELECT_STMT: SyncMarker = 57

export const SYNC_DECLS: SyncMarker = 58

export const SYNC_LABELED_STMT: SyncMarker = 59

export const SYNC_USE_OBJ_LOCAL: SyncMarker = 60

export const SYNC_ADD_LOCAL: SyncMarker = 61

export const SYNC_LINKNAME: SyncMarker = 62

export const SYNC_STMT1: SyncMarker = 63

export const SYNC_STMTS_END: SyncMarker = 64

export const SYNC_LABEL: SyncMarker = 65

export const SYNC_OPT_LABEL: SyncMarker = 66

export const SYNC_MULTI_EXPR: SyncMarker = 67

export const SYNC_R_TYPE: SyncMarker = 68

export const SYNC_CONV_RTTI: SyncMarker = 69
