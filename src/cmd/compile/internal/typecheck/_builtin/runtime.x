// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// NOTE: If you change this file you must run "go generate"
// in cmd/compile/internal/typecheck
// to update builtin.go. This is not done automatically
// to avoid depending on having a working compiler binary.
//go:build ignore

// Translated from go1.27.5 src/cmd/compile/internal/typecheck/_builtin/runtime.go
module runtime

import unsafe

extern function newobject(typ: &byte) -> &any

extern function mallocgc(size: uintptr, typ: &byte, needszero: boolean) -> unsafe::Pointer

extern function panicdivide()

extern function panicshift()

extern function panicmakeslicelen()

extern function panicmakeslicecap()

extern function throwinit()

extern function panicwrap()

extern function gopanic(_: any)

extern function gorecover() -> any

extern function goschedguarded()

//go:linkname go_panic_index cmd/compile/internal/typecheck/_builtin.goPanicIndex
// Note: these declarations are just for wasm port.
// Other ports call assembly stubs instead.
extern function go_panic_index(x: integer, y: integer)

//go:linkname go_panic_index_u cmd/compile/internal/typecheck/_builtin.goPanicIndexU
extern function go_panic_index_u(x: uint, y: integer)

//go:linkname go_panic_slice_alen cmd/compile/internal/typecheck/_builtin.goPanicSliceAlen
extern function go_panic_slice_alen(x: integer, y: integer)

//go:linkname go_panic_slice_alen_u cmd/compile/internal/typecheck/_builtin.goPanicSliceAlenU
extern function go_panic_slice_alen_u(x: uint, y: integer)

//go:linkname go_panic_slice_acap cmd/compile/internal/typecheck/_builtin.goPanicSliceAcap
extern function go_panic_slice_acap(x: integer, y: integer)

//go:linkname go_panic_slice_acap_u cmd/compile/internal/typecheck/_builtin.goPanicSliceAcapU
extern function go_panic_slice_acap_u(x: uint, y: integer)

//go:linkname go_panic_slice_b cmd/compile/internal/typecheck/_builtin.goPanicSliceB
extern function go_panic_slice_b(x: integer, y: integer)

//go:linkname go_panic_slice_bu cmd/compile/internal/typecheck/_builtin.goPanicSliceBU
extern function go_panic_slice_bu(x: uint, y: integer)

//go:linkname go_panic_slice3_alen cmd/compile/internal/typecheck/_builtin.goPanicSlice3Alen
extern function go_panic_slice3_alen(x: integer, y: integer)

//go:linkname go_panic_slice3_alen_u cmd/compile/internal/typecheck/_builtin.goPanicSlice3AlenU
extern function go_panic_slice3_alen_u(x: uint, y: integer)

//go:linkname go_panic_slice3_acap cmd/compile/internal/typecheck/_builtin.goPanicSlice3Acap
extern function go_panic_slice3_acap(x: integer, y: integer)

//go:linkname go_panic_slice3_acap_u cmd/compile/internal/typecheck/_builtin.goPanicSlice3AcapU
extern function go_panic_slice3_acap_u(x: uint, y: integer)

//go:linkname go_panic_slice3_b cmd/compile/internal/typecheck/_builtin.goPanicSlice3B
extern function go_panic_slice3_b(x: integer, y: integer)

//go:linkname go_panic_slice3_bu cmd/compile/internal/typecheck/_builtin.goPanicSlice3BU
extern function go_panic_slice3_bu(x: uint, y: integer)

//go:linkname go_panic_slice3_c cmd/compile/internal/typecheck/_builtin.goPanicSlice3C
extern function go_panic_slice3_c(x: integer, y: integer)

//go:linkname go_panic_slice3_cu cmd/compile/internal/typecheck/_builtin.goPanicSlice3CU
extern function go_panic_slice3_cu(x: uint, y: integer)

//go:linkname go_panic_slice_convert cmd/compile/internal/typecheck/_builtin.goPanicSliceConvert
extern function go_panic_slice_convert(x: integer, y: integer)

extern function printbool(_: boolean)

extern function printfloat64(_: float)

extern function printfloat32(_: float32)

extern function printint(_: int64)

extern function printhex(_: uint64)

extern function printuint(_: uint64)

extern function printcomplex128(_: complex64)

extern function printcomplex64(_: complex32)

extern function printstring(_: string)

extern function printquoted(_: string)

extern function printpointer(_: any)

extern function printuintptr(_: uintptr)

extern function printiface(_: any)

extern function printeface(_: any)

extern function printslice(_: any)

extern function printnl()

extern function printsp()

extern function printlock()

extern function printunlock()

extern function concatstring2(_: &[byte; 32], _: string, _: string) -> string

extern function concatstring3(_: &[byte; 32], _: string, _: string, _: string) -> string

extern function concatstring4(_: &[byte; 32], _: string, _: string, _: string, _: string) -> string

extern function concatstring5(_: &[byte; 32], _: string, _: string, _: string, _: string, _: string) -> string

extern function concatstrings(_: &[byte; 32], _: [string]) -> string

extern function concatbyte2(_: &[byte; 32], _: string, _: string) -> [byte]

extern function concatbyte3(_: &[byte; 32], _: string, _: string, _: string) -> [byte]

extern function concatbyte4(_: &[byte; 32], _: string, _: string, _: string, _: string) -> [byte]

extern function concatbyte5(_: &[byte; 32], _: string, _: string, _: string, _: string, _: string) -> [byte]

extern function concatbytes(_: &[byte; 32], _: [string]) -> [byte]

extern function cmpstring(_: string, _: string) -> integer

extern function intstring(_: &[byte; 4], _: int64) -> string

extern function slicebytetostring(buf: &[byte; 32], ptr: &byte, n: integer) -> string

extern function slicebytetostringtmp(ptr: &byte, n: integer) -> string

extern function slicerunetostring(_: &[byte; 32], _: [character]) -> string

extern function stringtoslicebyte(_: &[byte; 32], _: string) -> [byte]

extern function stringtoslicerune(_: &[character; 32], _: string) -> [character]

extern function slicecopy(to_ptr: &any, to_len: integer, from_ptr: &any, from_len: integer, wid: uintptr) -> integer

extern function decoderune(_: string, _: integer) -> (character, integer)

extern function countrunes(_: string) -> integer

//go:linkname conv_t cmd/compile/internal/typecheck/_builtin.convT
// Convert non-interface type to the data word of a (empty or nonempty) interface.
extern function conv_t(typ: &byte, elem: &any) -> unsafe::Pointer

//go:linkname conv_tnoptr cmd/compile/internal/typecheck/_builtin.convTnoptr
// Same as convT, for types with no pointers in them.
extern function conv_tnoptr(typ: &byte, elem: &any) -> unsafe::Pointer

//go:linkname conv_t16 cmd/compile/internal/typecheck/_builtin.convT16
// Specialized versions of convT for specific types.
// These functions take concrete types in the runtime. But they may
// be used for a wider range of types, which have the same memory
// layout as the parameter type. The compiler converts the
// to-be-converted type to the parameter type before calling the
// runtime function. This way, the call is ABI-insensitive.
extern function conv_t16(val: uint16) -> unsafe::Pointer

//go:linkname conv_t32 cmd/compile/internal/typecheck/_builtin.convT32
extern function conv_t32(val: uint32) -> unsafe::Pointer

//go:linkname conv_t64 cmd/compile/internal/typecheck/_builtin.convT64
extern function conv_t64(val: uint64) -> unsafe::Pointer

//go:linkname conv_tstring cmd/compile/internal/typecheck/_builtin.convTstring
extern function conv_tstring(val: string) -> unsafe::Pointer

//go:linkname conv_tslice cmd/compile/internal/typecheck/_builtin.convTslice
extern function conv_tslice(val: [uint8]) -> unsafe::Pointer

//go:linkname assert_e2_i cmd/compile/internal/typecheck/_builtin.assertE2I
// interface type assertions x.(T)
extern function assert_e2_i(inter: &byte, typ: &byte) -> &byte

//go:linkname assert_e2_i2 cmd/compile/internal/typecheck/_builtin.assertE2I2
extern function assert_e2_i2(inter: &byte, typ: &byte) -> &byte

//go:linkname panicdottype_e cmd/compile/internal/typecheck/_builtin.panicdottypeE
extern function panicdottype_e(have: &byte, want: &byte, iface: &byte)

//go:linkname panicdottype_i cmd/compile/internal/typecheck/_builtin.panicdottypeI
extern function panicdottype_i(have: &byte, want: &byte, iface: &byte)

extern function panicnildottype(want: &byte)

//go:linkname type_assert cmd/compile/internal/typecheck/_builtin.typeAssert
extern function type_assert(s: &byte, typ: &byte) -> &byte

//go:linkname interface_switch cmd/compile/internal/typecheck/_builtin.interfaceSwitch
// interface switches
extern function interface_switch(s: &byte, t: &byte) -> (integer, &byte)

// interface equality. Type/itab pointers are already known to be equal, so
// we only need to pass one.
extern function ifaceeq(tab: &uintptr, x: unsafe::Pointer, y: unsafe::Pointer) -> boolean

extern function efaceeq(typ: &uintptr, x: unsafe::Pointer, y: unsafe::Pointer) -> boolean

// panic for various rangefunc iterator errors
extern function panicrangestate(state: integer)

// defer in range over func
extern function deferrangefunc() -> any

extern function rand() -> uint64

extern function rand32() -> uint32

// *byte is really *runtime.Type
extern function makemap64(map_type: &byte, hint: int64, mapbuf: &any) -> {any: any}

extern function makemap(map_type: &byte, hint: integer, mapbuf: &any) -> {any: any}

extern function makemap_small() -> {any: any}

extern function mapaccess1(map_type: &byte, hmap: {any: any}, key: &any) -> &any

extern function mapaccess1_fast32(map_type: &byte, hmap: {any: any}, key: uint32) -> &any

extern function mapaccess1_fast64(map_type: &byte, hmap: {any: any}, key: uint64) -> &any

extern function mapaccess1_faststr(map_type: &byte, hmap: {any: any}, key: string) -> &any

extern function mapaccess1_fat(map_type: &byte, hmap: {any: any}, key: &any, zero: &byte) -> &any

extern function mapaccess2(map_type: &byte, hmap: {any: any}, key: &any) -> (&any, boolean)

extern function mapaccess2_fast32(map_type: &byte, hmap: {any: any}, key: uint32) -> (&any, boolean)

extern function mapaccess2_fast64(map_type: &byte, hmap: {any: any}, key: uint64) -> (&any, boolean)

extern function mapaccess2_faststr(map_type: &byte, hmap: {any: any}, key: string) -> (&any, boolean)

extern function mapaccess2_fat(map_type: &byte, hmap: {any: any}, key: &any, zero: &byte) -> (&any, boolean)

extern function mapassign(map_type: &byte, hmap: {any: any}, key: &any) -> &any

extern function mapassign_fast32(map_type: &byte, hmap: {any: any}, key: uint32) -> &any

extern function mapassign_fast32ptr(map_type: &byte, hmap: {any: any}, key: unsafe::Pointer) -> &any

extern function mapassign_fast64(map_type: &byte, hmap: {any: any}, key: uint64) -> &any

extern function mapassign_fast64ptr(map_type: &byte, hmap: {any: any}, key: unsafe::Pointer) -> &any

extern function mapassign_faststr(map_type: &byte, hmap: {any: any}, key: string) -> &any

//go:linkname map_iter_start cmd/compile/internal/typecheck/_builtin.mapIterStart
extern function map_iter_start(map_type: &byte, hmap: {any: any}, hiter: &any)

extern function mapdelete(map_type: &byte, hmap: {any: any}, key: &any)

extern function mapdelete_fast32(map_type: &byte, hmap: {any: any}, key: uint32)

extern function mapdelete_fast64(map_type: &byte, hmap: {any: any}, key: uint64)

extern function mapdelete_faststr(map_type: &byte, hmap: {any: any}, key: string)

//go:linkname map_iter_next cmd/compile/internal/typecheck/_builtin.mapIterNext
extern function map_iter_next(hiter: &any)

extern function mapclear(map_type: &byte, hmap: {any: any})

// *byte is really *runtime.Type
extern function makechan64(chan_type: &byte, size: int64) -> Channel<any>

extern function makechan(chan_type: &byte, size: integer) -> Channel<any>

extern function chanrecv1(hchan: Channel<any>, elem: &any)

extern function chanrecv2(hchan: Channel<any>, elem: &any) -> boolean

extern function chansend1(hchan: Channel<any>, elem: &any)

extern function closechan(hchan: Channel<any>)

extern function chanlen(hchan: any) -> integer

extern function chancap(hchan: any) -> integer

//go:linkname write_barrier cmd/compile/internal/typecheck/_builtin.writeBarrier
let mutable write_barrier: struct { enabled: boolean, pad: [byte; 3], cgo: boolean, alignme: uint64 }

// *byte is really *runtime.Type
extern function typedmemmove(typ: &byte, dst: &any, src: &any)

extern function typedmemclr(typ: &byte, dst: &any)

extern function typedslicecopy(typ: &byte, dst_ptr: &any, dst_len: integer, src_ptr: &any, src_len: integer) -> integer

extern function selectnbsend(hchan: Channel<any>, elem: &any) -> boolean

extern function selectnbrecv(elem: &any, hchan: Channel<any>) -> (boolean, boolean)

extern function selectsetpc(pc: &uintptr)

extern function selectgo(cas0: &byte, order0: &byte, pc0: &uintptr, nsends: integer, nrecvs: integer, block: boolean) -> (integer, boolean)

extern function block()

extern function makeslice(typ: &byte, len: integer, cap: integer) -> unsafe::Pointer

extern function makeslice64(typ: &byte, len: int64, cap: int64) -> unsafe::Pointer

extern function makeslicecopy(typ: &byte, tolen: integer, fromlen: integer, from: unsafe::Pointer) -> unsafe::Pointer

extern function growslice(old_ptr: &any, new_len: integer, old_cap: integer, num: integer, et: &byte) -> [any]

//go:linkname growslice_buf cmd/compile/internal/typecheck/_builtin.growsliceBuf
extern function growslice_buf(old_ptr: &any, new_len: integer, old_cap: integer, num: integer, et: &byte, buf: &any, buf_len: integer) -> [any]

//go:linkname growslice_buf_no_alias cmd/compile/internal/typecheck/_builtin.growsliceBufNoAlias
extern function growslice_buf_no_alias(old_ptr: &any, new_len: integer, old_cap: integer, num: integer, et: &byte, buf: &any, buf_len: integer) -> [any]

//go:linkname growslice_no_alias cmd/compile/internal/typecheck/_builtin.growsliceNoAlias
extern function growslice_no_alias(old_ptr: &any, new_len: integer, old_cap: integer, num: integer, et: &byte) -> [any]

extern function unsafeslicecheckptr(typ: &byte, ptr: unsafe::Pointer, len: int64)

extern function panicunsafeslicelen()

extern function panicunsafeslicenilptr()

extern function unsafestringcheckptr(ptr: unsafe::Pointer, len: int64)

extern function panicunsafestringlen()

extern function panicunsafestringnilptr()

//go:linkname move_slice cmd/compile/internal/typecheck/_builtin.moveSlice
extern function move_slice(typ: &byte, old: &byte, len: integer, cap: integer) -> (&byte, integer, integer)

//go:linkname move_slice_no_scan cmd/compile/internal/typecheck/_builtin.moveSliceNoScan
extern function move_slice_no_scan(elem_size: uintptr, old: &byte, len: integer, cap: integer) -> (&byte, integer, integer)

//go:linkname move_slice_no_cap cmd/compile/internal/typecheck/_builtin.moveSliceNoCap
extern function move_slice_no_cap(typ: &byte, old: &byte, len: integer) -> (&byte, integer, integer)

//go:linkname move_slice_no_cap_no_scan cmd/compile/internal/typecheck/_builtin.moveSliceNoCapNoScan
extern function move_slice_no_cap_no_scan(elem_size: uintptr, old: &byte, len: integer) -> (&byte, integer, integer)

extern function memmove(to: &any, frm: &any, length: uintptr)

//go:linkname memclr_no_heap_pointers cmd/compile/internal/typecheck/_builtin.memclrNoHeapPointers
extern function memclr_no_heap_pointers(ptr: unsafe::Pointer, n: uintptr)

//go:linkname memclr_has_pointers cmd/compile/internal/typecheck/_builtin.memclrHasPointers
extern function memclr_has_pointers(ptr: unsafe::Pointer, n: uintptr)

extern function memequal(x: unsafe::Pointer, y: unsafe::Pointer, size: uintptr) -> boolean

extern function memequal0(x: unsafe::Pointer, y: unsafe::Pointer) -> boolean

extern function memequal8(x: unsafe::Pointer, y: unsafe::Pointer) -> boolean

extern function memequal16(x: unsafe::Pointer, y: unsafe::Pointer) -> boolean

extern function memequal32(x: unsafe::Pointer, y: unsafe::Pointer) -> boolean

extern function memequal64(x: unsafe::Pointer, y: unsafe::Pointer) -> boolean

extern function memequal128(x: unsafe::Pointer, y: unsafe::Pointer) -> boolean

extern function f32equal(p: unsafe::Pointer, q: unsafe::Pointer) -> boolean

extern function f64equal(p: unsafe::Pointer, q: unsafe::Pointer) -> boolean

extern function c64equal(p: unsafe::Pointer, q: unsafe::Pointer) -> boolean

extern function c128equal(p: unsafe::Pointer, q: unsafe::Pointer) -> boolean

extern function strequal(p: unsafe::Pointer, q: unsafe::Pointer) -> boolean

extern function interequal(p: unsafe::Pointer, q: unsafe::Pointer) -> boolean

extern function nilinterequal(p: unsafe::Pointer, q: unsafe::Pointer) -> boolean

extern function memhash(x: unsafe::Pointer, h: uintptr, size: uintptr) -> uintptr

extern function memhash0(p: unsafe::Pointer, h: uintptr) -> uintptr

extern function memhash8(p: unsafe::Pointer, h: uintptr) -> uintptr

extern function memhash16(p: unsafe::Pointer, h: uintptr) -> uintptr

extern function memhash32(p: unsafe::Pointer, h: uintptr) -> uintptr

extern function memhash64(p: unsafe::Pointer, h: uintptr) -> uintptr

extern function memhash128(p: unsafe::Pointer, h: uintptr) -> uintptr

extern function f32hash(p: unsafe::Pointer, h: uintptr) -> uintptr

extern function f64hash(p: unsafe::Pointer, h: uintptr) -> uintptr

extern function c64hash(p: unsafe::Pointer, h: uintptr) -> uintptr

extern function c128hash(p: unsafe::Pointer, h: uintptr) -> uintptr

extern function strhash(a: unsafe::Pointer, h: uintptr) -> uintptr

extern function interhash(p: unsafe::Pointer, h: uintptr) -> uintptr

extern function nilinterhash(p: unsafe::Pointer, h: uintptr) -> uintptr

// only used on 32-bit
extern function int64div(_: int64, _: int64) -> int64

extern function uint64div(_: uint64, _: uint64) -> uint64

extern function int64mod(_: int64, _: int64) -> int64

extern function uint64mod(_: uint64, _: uint64) -> uint64

extern function float64toint64(_: float) -> int64

extern function float64touint64(_: float) -> uint64

extern function float64touint32(_: float) -> uint32

extern function int64tofloat64(_: int64) -> float

extern function int64tofloat32(_: int64) -> float32

extern function uint64tofloat64(_: uint64) -> float

extern function uint64tofloat32(_: uint64) -> float32

extern function uint32tofloat64(_: uint32) -> float

extern function complex128div(num: complex64, den: complex64) -> complex64

// race detection
extern function racefuncenter(_: uintptr)

extern function racefuncexit()

extern function raceread(_: uintptr)

extern function racewrite(_: uintptr)

extern function racereadrange(addr: uintptr, size: uintptr)

extern function racewriterange(addr: uintptr, size: uintptr)

// memory sanitizer
extern function msanread(addr: uintptr, size: uintptr)

extern function msanwrite(addr: uintptr, size: uintptr)

extern function msanmove(dst: uintptr, src: uintptr, size: uintptr)

// address sanitizer
extern function asanread(addr: uintptr, size: uintptr)

extern function asanwrite(addr: uintptr, size: uintptr)

//go:linkname checkptr_alignment cmd/compile/internal/typecheck/_builtin.checkptrAlignment
extern function checkptr_alignment(_: unsafe::Pointer, _: &byte, _: uintptr)

//go:linkname checkptr_arithmetic cmd/compile/internal/typecheck/_builtin.checkptrArithmetic
extern function checkptr_arithmetic(_: unsafe::Pointer, _: [unsafe::Pointer])

//go:linkname libfuzzer_trace_cmp1 cmd/compile/internal/typecheck/_builtin.libfuzzerTraceCmp1
extern function libfuzzer_trace_cmp1(_: uint8, _: uint8, _: uint)

//go:linkname libfuzzer_trace_cmp2 cmd/compile/internal/typecheck/_builtin.libfuzzerTraceCmp2
extern function libfuzzer_trace_cmp2(_: uint16, _: uint16, _: uint)

//go:linkname libfuzzer_trace_cmp4 cmd/compile/internal/typecheck/_builtin.libfuzzerTraceCmp4
extern function libfuzzer_trace_cmp4(_: uint32, _: uint32, _: uint)

//go:linkname libfuzzer_trace_cmp8 cmd/compile/internal/typecheck/_builtin.libfuzzerTraceCmp8
extern function libfuzzer_trace_cmp8(_: uint64, _: uint64, _: uint)

//go:linkname libfuzzer_trace_const_cmp1 cmd/compile/internal/typecheck/_builtin.libfuzzerTraceConstCmp1
extern function libfuzzer_trace_const_cmp1(_: uint8, _: uint8, _: uint)

//go:linkname libfuzzer_trace_const_cmp2 cmd/compile/internal/typecheck/_builtin.libfuzzerTraceConstCmp2
extern function libfuzzer_trace_const_cmp2(_: uint16, _: uint16, _: uint)

//go:linkname libfuzzer_trace_const_cmp4 cmd/compile/internal/typecheck/_builtin.libfuzzerTraceConstCmp4
extern function libfuzzer_trace_const_cmp4(_: uint32, _: uint32, _: uint)

//go:linkname libfuzzer_trace_const_cmp8 cmd/compile/internal/typecheck/_builtin.libfuzzerTraceConstCmp8
extern function libfuzzer_trace_const_cmp8(_: uint64, _: uint64, _: uint)

//go:linkname libfuzzer_hook_str_cmp cmd/compile/internal/typecheck/_builtin.libfuzzerHookStrCmp
extern function libfuzzer_hook_str_cmp(_: string, _: string, _: uint)

//go:linkname libfuzzer_hook_equal_fold cmd/compile/internal/typecheck/_builtin.libfuzzerHookEqualFold
extern function libfuzzer_hook_equal_fold(_: string, _: string, _: uint)

//go:linkname add_cov_meta cmd/compile/internal/typecheck/_builtin.addCovMeta
extern function add_cov_meta(p: unsafe::Pointer, len: uint32, hash: [byte; 16], pkpath: string, pkg_id: integer, cmode: uint8, cgran: uint8) -> uint32

//go:linkname x86_has_avx cmd/compile/internal/typecheck/_builtin.x86HasAVX
// architecture variants
let mutable x86_has_avx: boolean

//go:linkname x86_has_fma cmd/compile/internal/typecheck/_builtin.x86HasFMA
let mutable x86_has_fma: boolean

//go:linkname x86_has_popcnt cmd/compile/internal/typecheck/_builtin.x86HasPOPCNT
let mutable x86_has_popcnt: boolean

//go:linkname x86_has_sse41 cmd/compile/internal/typecheck/_builtin.x86HasSSE41
let mutable x86_has_sse41: boolean

//go:linkname arm_has_vf_pv4 cmd/compile/internal/typecheck/_builtin.armHasVFPv4
let mutable arm_has_vf_pv4: boolean

//go:linkname arm64_has_atomics cmd/compile/internal/typecheck/_builtin.arm64HasATOMICS
let mutable arm64_has_atomics: boolean

//go:linkname loong64_has_lamcas cmd/compile/internal/typecheck/_builtin.loong64HasLAMCAS
let mutable loong64_has_lamcas: boolean

//go:linkname loong64_has_lam_bh cmd/compile/internal/typecheck/_builtin.loong64HasLAM_BH
let mutable loong64_has_lam_bh: boolean

//go:linkname loong64_has_dbar_hints cmd/compile/internal/typecheck/_builtin.loong64HasDBAR_HINTS
let mutable loong64_has_dbar_hints: boolean

//go:linkname loong64_has_lsx cmd/compile/internal/typecheck/_builtin.loong64HasLSX
let mutable loong64_has_lsx: boolean

//go:linkname riscv64_has_zbb cmd/compile/internal/typecheck/_builtin.riscv64HasZbb
let mutable riscv64_has_zbb: boolean

extern function asanregisterglobals(_: unsafe::Pointer, _: uintptr)

//go:linkname keep_alive cmd/compile/internal/typecheck/_builtin.KeepAlive
// used by testing.B.Loop
export extern function keep_alive(_: any)
