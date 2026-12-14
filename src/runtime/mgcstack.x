// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Garbage collector: stack objects and stack tracing
// See the design doc at https://docs.google.com/document/d/1un-Jn47yByHL7I0aVIP_uVCMxjdM5mpelJhiKlIqxkE/edit?usp=sharing
// Also see issue 22350.
// Stack tracing solves the problem of determining which parts of the
// stack are live and should be scanned. It runs as part of scanning
// a single goroutine stack.
//
// Normally determining which parts of the stack are live is easy to
// do statically, as user code has explicit references (reads and
// writes) to stack variables. The compiler can do a simple dataflow
// analysis to determine liveness of stack variables at every point in
// the code. See cmd/compile/internal/gc/plive.go for that analysis.
//
// However, when we take the address of a stack variable, determining
// whether that variable is still live is less clear. We can still
// look for static accesses, but accesses through a pointer to the
// variable are difficult in general to track statically. That pointer
// can be passed among functions on the stack, conditionally retained,
// etc.
//
// Instead, we will track pointers to stack variables dynamically.
// All pointers to stack-allocated variables will themselves be on the
// stack somewhere (or in associated locations, like defer records), so
// we can find them all efficiently.
//
// Stack tracing is organized as a mini garbage collection tracing
// pass. The objects in this garbage collection are all the variables
// on the stack whose address is taken, and which themselves contain a
// pointer. We call these variables "stack objects".
//
// We begin by determining all the stack objects on the stack and all
// the statically live pointers that may point into the stack. We then
// process each pointer to see if it points to a stack object. If it
// does, we scan that stack object. It may contain pointers into the
// heap, in which case those pointers are passed to the main garbage
// collection. It may also contain pointers into the stack, in which
// case we add them to our set of stack pointers.
//
// Once we're done processing all the pointers (including the ones we
// added during processing), we've found all the stack objects that
// are live. Any dead stack objects are not scanned and their contents
// will not keep heap objects live. Unlike the main garbage
// collection, we can't sweep the dead stack objects; they live on in
// a moribund state until the stack frame that contains them is
// popped.
//
// A stack can look like this:
//
// +----------+
// | foo()    |
// | +------+ |
// | |  A   | | <---\
// | +------+ |     |
// |          |     |
// | +------+ |     |
// | |  B   | |     |
// | +------+ |     |
// |          |     |
// +----------+     |
// | bar()    |     |
// | +------+ |     |
// | |  C   | | <-\ |
// | +----|-+ |   | |
// |      |   |   | |
// | +----v-+ |   | |
// | |  D  ---------/
// | +------+ |   |
// |          |   |
// +----------+   |
// | baz()    |   |
// | +------+ |   |
// | |  E  -------/
// | +------+ |
// |      ^   |
// | F: --/   |
// |          |
// +----------+
//
// foo() calls bar() calls baz(). Each has a frame on the stack.
// foo() has stack objects A and B.
// bar() has stack objects C and D, with C pointing to D and D pointing to A.
// baz() has a stack object E pointing to C, and a local variable F pointing to E.
//
// Starting from the pointer in local variable F, we will eventually
// scan all of E, C, D, and A (in that order). B is never scanned
// because there is no live pointer to it. If B is also statically
// dead (meaning that foo() never accesses B again after it calls
// bar()), then B's pointers into the heap are not considered live.

// Translated from go1.27.5 src/runtime/mgcstack.go
module runtime

import internal.goarch
import internal.runtime.sys
import unsafe

const STACK_TRACE_DEBUG = false

// Buffer for pointers found during stack tracing.
// Must be smaller than or equal to workbuf.
struct StackWorkBuf {
    _not_in_heap: sys::NotInHeap,
    stack_work_buf_hdr: StackWorkBufHdr,
    obj: [uintptr; (WORKBUF_SIZE - unsafe::sizeof(StackWorkBufHdr {})) / goarch::PTR_SIZE],
}

// Header declaration must come after the buf declaration above, because of issue #14620.
struct StackWorkBufHdr {
    _not_in_heap: sys::NotInHeap,
    workbufhdr: Workbufhdr,
    next: &StackWorkBuf,
}

// Buffer for stack objects found on a task stack.
// Must be smaller than or equal to workbuf.
struct StackObjectBuf {
    _not_in_heap: sys::NotInHeap,
    stack_object_buf_hdr: StackObjectBufHdr,
    obj: [StackObject; (WORKBUF_SIZE - unsafe::sizeof(StackObjectBufHdr {})) / unsafe::sizeof(StackObject {})],
}

struct StackObjectBufHdr {
    _not_in_heap: sys::NotInHeap,
    workbufhdr: Workbufhdr,
    next: &StackObjectBuf,
}

function init() {
    if unsafe::sizeof(StackWorkBuf {}) > unsafe::sizeof(Workbuf {}) {
        panic("stackWorkBuf too big")
    }
    if unsafe::sizeof(StackObjectBuf {}) > unsafe::sizeof(Workbuf {}) {
        panic("stackObjectBuf too big")
    }
}

// A stackObject represents a variable on the stack that has had
// its address taken.
struct StackObject {
    _not_in_heap: sys::NotInHeap,
    off: uint32,
    size: uint32,
    r: &StackObjectRecord,
    left: &StackObject,
    right: &StackObject,
}

// obj.r = r, but with no write barrier.
//go:nowritebarrier
function (mutable obj: &StackObject).set_record(r: &StackObjectRecord) {
    *((&obj.r) as unsafe::Pointer as &uintptr) = r as unsafe::Pointer as uintptr
}

// A stackScanState keeps track of the state used during the GC walk
// of a task.
struct StackScanState {
    stack: Stack,
    conservative: boolean,
    buf: &StackWorkBuf,
    free_buf: &StackWorkBuf,
    cbuf: &StackWorkBuf,
    head: &StackObjectBuf,
    tail: &StackObjectBuf,
    nobjs: integer,
    root: &StackObject,
}

// Add p as a potential pointer to a stack object.
// p must be a stack address.
function (mutable s: &StackScanState).put_ptr(p: uintptr, conservative: boolean) {
    if p < s.stack.lo or p >= s.stack.hi {
        throw("address not a stack address")
    }
    let mutable head = &s.buf
    if conservative {
        head = &s.cbuf
    }
    let mutable buf = *head
    if buf == nil {
        buf = getempty() as unsafe::Pointer as &StackWorkBuf
        buf.stack_work_buf_hdr.workbufhdr.nobj = 0
        buf.stack_work_buf_hdr.next = nil
        *head = buf
    } else if buf.stack_work_buf_hdr.workbufhdr.nobj == buf.obj.length() {
        if s.free_buf != nil {
            buf = s.free_buf
            s.free_buf = nil
        } else {
            buf = getempty() as unsafe::Pointer as &StackWorkBuf
        }
        buf.stack_work_buf_hdr.workbufhdr.nobj = 0
        buf.stack_work_buf_hdr.next = *head
        *head = buf
    }
    buf.obj[buf.stack_work_buf_hdr.workbufhdr.nobj] = p
    buf.stack_work_buf_hdr.workbufhdr.nobj += 1
}

// Remove and return a potential pointer to a stack object.
// Returns 0 if there are no more pointers available.
// This prefers non-conservative pointers so we scan stack objects
// precisely if there are any non-conservative pointers to them.
function (mutable s: &StackScanState).get_ptr() -> (uintptr, boolean) {
    for head in [&s.buf, &s.cbuf] {
        let mutable buf = *head
        if buf == nil {
            continue
        }
        if buf.stack_work_buf_hdr.workbufhdr.nobj == 0 {
            if s.free_buf != nil {
                putempty(s.free_buf as unsafe::Pointer as &Workbuf)
            }
            s.free_buf = buf
            buf = buf.stack_work_buf_hdr.next
            *head = buf
            if buf == nil {
                continue
            }
        }
        buf.stack_work_buf_hdr.workbufhdr.nobj -= 1
        return (buf.obj[buf.stack_work_buf_hdr.workbufhdr.nobj], head == &s.cbuf)
    }
    if s.free_buf != nil {
        putempty(s.free_buf as unsafe::Pointer as &Workbuf)
        s.free_buf = nil
    }
    return (0, false)
}

// StackScanState.add_object adds a stack object at addr of type typ to the set of stack objects.
function (mutable s: &StackScanState).add_object(addr: uintptr, r: &StackObjectRecord) {
    let mutable x = s.tail
    if x == nil {
        x = getempty() as unsafe::Pointer as &StackObjectBuf
        x.stack_object_buf_hdr.next = nil
        s.head = x
        s.tail = x
    }
    if x.stack_object_buf_hdr.workbufhdr.nobj > 0 and (addr - s.stack.lo) as uint32 < x.obj[x.stack_object_buf_hdr.workbufhdr.nobj - 1].off + x.obj[x.stack_object_buf_hdr.workbufhdr.nobj - 1].size {
        throw("objects added out of order or overlapping")
    }
    if x.stack_object_buf_hdr.workbufhdr.nobj == x.obj.length() {
        let mutable y = getempty() as unsafe::Pointer as &StackObjectBuf
        y.stack_object_buf_hdr.next = nil
        x.stack_object_buf_hdr.next = y
        s.tail = y
        x = y
    }
    let mutable obj = &x.obj[x.stack_object_buf_hdr.workbufhdr.nobj]
    x.stack_object_buf_hdr.workbufhdr.nobj += 1
    obj.off = (addr - s.stack.lo) as uint32
    obj.size = r.size as uint32
    obj.set_record(r)
    s.nobjs += 1
}

// StackScanState.build_index initializes s.root to a binary search tree.
// It should be called after all addObject calls but before
// any call of findObject.
function (mutable s: &StackScanState).build_index() {
    (s.root, _, _) = binary_search_tree(s.head, 0, s.nobjs)
}

//go:linkname binary_search_tree runtime.binarySearchTree
// Build a binary search tree with the n objects in the list
// x.obj[idx], x.obj[idx+1], ..., x.next.obj[0], ...
// Returns the root of that tree, and the buf+idx of the nth object after x.obj[idx].
// (The first object that was not included in the binary search tree.)
// If n == 0, returns nil, x.
function binary_search_tree(mutable x: &StackObjectBuf, mutable idx: integer, n: integer) -> (&StackObject, &StackObjectBuf, integer) {
    let mutable root: &StackObject = nil
    if n == 0 {
        return (nil, x, idx)
    }
    let mutable left: &StackObject = nil
    let mutable right: &StackObject = nil
    (left, x, idx) = binary_search_tree(x, idx, n / 2)
    root = &x.obj[idx]
    idx += 1
    if idx == x.obj.length() {
        x = x.stack_object_buf_hdr.next
        idx = 0
    }
    (right, x, idx) = binary_search_tree(x, idx, n - n / 2 - 1)
    root.left = left
    root.right = right
    return (root, x, idx)
}

// StackScanState.find_object returns the stack object containing address a, if any.
// Must have called buildIndex previously.
function (s: &StackScanState).find_object(a: uintptr) -> &StackObject {
    let off = (a - s.stack.lo) as uint32
    let mutable obj = s.root
    loop {
        if obj == nil {
            return nil
        }
        if off < obj.off {
            obj = obj.left
            continue
        }
        if off >= obj.off + obj.size {
            obj = obj.right
            continue
        }
        return obj
    }
}
