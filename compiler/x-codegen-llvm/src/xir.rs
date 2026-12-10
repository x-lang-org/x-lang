//! XIR → LLVM IR text emitter (Tier1 backend consuming XIR directly).
//!
//! Emits LLVM IR text for the scalar subset the XIR reference executor
//! supports. Control flow prefers the relooper tree (direct branches);
//! unprovable shapes fall back to the dispatch state machine. Values
//! live in allocas (slots and SSA results); `%XValue` is a
//! tagged struct `{ tag, int, float, bool, str }` with conversion/print
//! helpers in the preamble. String constants become private globals.
//!
//! No `lli`/`clang` is assumed at runtime: the CLI `--emit llvm-xir` path
//! prints the `.ll` text, and conformance execution is deferred until an
//! LLVM driver is available in the environment. Anything outside the
//! subset is a hard [`EmitError`], never a guess.

use std::collections::{HashMap, HashSet};
use std::fmt;
use x_xir::{
    reloop_region, structure_region, AttrValue, Block, BlockId, Context, Edge, Module, Operation,
    Reloop, StructuredFlow, Transition, Type, ValueId, DIALECT_CORE, DIALECT_TARGET,
};

/// Why emission failed.
#[derive(Clone, Debug, PartialEq)]
pub enum EmitError {
    /// Region could not be structured.
    Structure(x_xir::StructureError),
    /// Operation outside the emitter subset.
    UnsupportedOp(String),
    /// Call to a callee outside the subset.
    UnsupportedCallee(String),
    /// Wrong operand count for a known operation.
    OperandCount {
        /// Operation name.
        op: String,
        /// Expected operand count.
        expected: usize,
    },
}

impl fmt::Display for EmitError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Structure(error) => write!(f, "cannot structure region: {error}"),
            Self::UnsupportedOp(op) => write!(f, "unsupported operation `{op}`"),
            Self::UnsupportedCallee(name) => write!(f, "unsupported callee `{name}`"),
            Self::OperandCount { op, expected } => {
                write!(f, "`{op}` needs {expected} operand(s)")
            }
        }
    }
}

impl std::error::Error for EmitError {}

impl From<x_xir::StructureError> for EmitError {
    fn from(error: x_xir::StructureError) -> Self {
        Self::Structure(error)
    }
}

type Result<T> = std::result::Result<T, EmitError>;

/// `%XValue` layout: tag 0=int, 1=float, 2=bool, 3=str, 4=unit,
/// 5=list, 6=map, 7=char, 8=aggregate pointer (list/map payloads point
/// at `%XList`/`%XMap` headers; tag 8's int payload is the struct
/// declaration index and its ptr payload the heap block — see the
/// runtime helpers and the generated `@__x_print_ptr`; layout mirrors
/// the Native XIR emitter's abstract layout).
const XVALUE_TY: &str = "%XValue";

/// Named type definitions, emitted before any global that uses them
/// (LLVM requires named types to be defined before first use).
const TYPE_DEFS: &str = r#"
%XValue = type { i32, i64, double, i1, ptr }
%XList = type { i64, i64, ptr }
%XMap = type { i64, i64, ptr }
%XMapEntry = type { %XValue, %XValue }
"#;

/// Fixed runtime declarations/helpers (string globals are generated).
const RUNTIME: &str = r#"

declare i32 @printf(ptr, ...)
declare i32 @sprintf(ptr, ...)
declare i32 @puts(ptr)
declare i64 @write(i32, ptr, i64)
declare i32 @putchar(i32)
declare i64 @strlen(ptr)
declare ptr @malloc(i64)
declare ptr @realloc(ptr, i64)
declare ptr @strcpy(ptr, ptr)
declare ptr @strcat(ptr, ptr)
declare ptr @memcpy(ptr, ptr, i64)
declare ptr @memset(ptr, i32, i64)
declare i32 @strcmp(ptr, ptr)
declare void @exit(i32)
declare double @llvm.sqrt.f64(double)
declare double @llvm.floor.f64(double)
declare double @llvm.ceil.f64(double)
declare double @llvm.fabs.f64(double)
declare double @llvm.pow.f64(double, double)
declare i64 @llvm.smax.i64(i64, i64)
declare i64 @llvm.smin.i64(i64, i64)

define private void @__x_fail(ptr %msg) {
entry:
  %len = call i64 @strlen(ptr %msg)
  %wr = call i64 @write(i32 2, ptr %msg, i64 %len)
  call void @exit(i32 1)
  unreachable
}

define private %XValue @__x_from_int(i64 %v) {
entry:
  %1 = insertvalue %XValue zeroinitializer, i32 0, 0
  %2 = insertvalue %XValue %1, i64 %v, 1
  ret %XValue %2
}

define private %XValue @__x_from_float(double %v) {
entry:
  %1 = insertvalue %XValue zeroinitializer, i32 1, 0
  %2 = insertvalue %XValue %1, double %v, 2
  ret %XValue %2
}

define private %XValue @__x_from_bool(i1 %v) {
entry:
  %1 = insertvalue %XValue zeroinitializer, i32 2, 0
  %2 = insertvalue %XValue %1, i1 %v, 3
  ret %XValue %2
}

define private %XValue @__x_from_str(ptr %v) {
entry:
  %1 = insertvalue %XValue zeroinitializer, i32 3, 0
  %2 = insertvalue %XValue %1, ptr %v, 4
  ret %XValue %2
}

define private %XValue @__x_from_char(i64 %v) {
entry:
  %1 = insertvalue %XValue zeroinitializer, i32 7, 0
  %2 = insertvalue %XValue %1, i64 %v, 1
  ret %XValue %2
}

define private i64 @__x_as_int(%XValue %v) {
entry:
  %tag = extractvalue %XValue %v, 0
  %i = extractvalue %XValue %v, 1
  %f = extractvalue %XValue %v, 2
  %b = extractvalue %XValue %v, 3
  %fi = fptosi double %f to i64
  %bi = zext i1 %b to i64
  %cf = icmp eq i32 %tag, 1
  %r1 = select i1 %cf, i64 %fi, i64 %i
  %cb = icmp eq i32 %tag, 2
  %r2 = select i1 %cb, i64 %bi, i64 %r1
  ret i64 %r2
}

define private double @__x_as_float(%XValue %v) {
entry:
  %tag = extractvalue %XValue %v, 0
  %i = extractvalue %XValue %v, 1
  %f = extractvalue %XValue %v, 2
  %b = extractvalue %XValue %v, 3
  %bi = zext i1 %b to i64
  %if = sitofp i64 %i to double
  %bf = sitofp i64 %bi to double
  %cf = icmp eq i32 %tag, 1
  %r1 = select i1 %cf, double %f, double %if
  %cb = icmp eq i32 %tag, 2
  %r2 = select i1 %cb, double %bf, double %r1
  ret double %r2
}

define private i1 @__x_as_bool(%XValue %v) {
entry:
  %tag = extractvalue %XValue %v, 0
  %i = extractvalue %XValue %v, 1
  %f = extractvalue %XValue %v, 2
  %b = extractvalue %XValue %v, 3
  %iz = icmp ne i64 %i, 0
  %fz = fcmp one double %f, 0.000000e+00
  %c1 = icmp eq i32 %tag, 0
  %c7 = icmp eq i32 %tag, 7
  %c17 = or i1 %c1, %c7
  %r1 = select i1 %c17, i1 %iz, i1 %b
  %c2 = icmp eq i32 %tag, 1
  %r2 = select i1 %c2, i1 %fz, i1 %r1
  ret i1 %r2
}

define private ptr @__x_as_str(%XValue %v) {
entry:
  %tag = extractvalue %XValue %v, 0
  %i = extractvalue %XValue %v, 1
  %f = extractvalue %XValue %v, 2
  %b = extractvalue %XValue %v, 3
  %p = extractvalue %XValue %v, 4
  %c3 = icmp eq i32 %tag, 3
  br i1 %c3, label %strcase, label %chkchar
strcase:
  %pn = icmp eq ptr %p, null
  %r = select i1 %pn, ptr @__x_empty, ptr %p
  ret ptr %r
chkchar:
  %c7 = icmp eq i32 %tag, 7
  br i1 %c7, label %charcase, label %chkint
charcase:
  %pn2 = icmp eq ptr %p, null
  br i1 %pn2, label %charbuild, label %chardone
chardone:
  ret ptr %p
charbuild:
  %buf = call ptr @malloc(i64 8)
  %null = icmp eq ptr %buf, null
  br i1 %null, label %oom, label %charstore
oom:
  call void @__x_fail(ptr @__x_oom_msg)
  unreachable
charstore:
  %byte = trunc i64 %i to i8
  store i8 %byte, ptr %buf
  %endp = getelementptr i8, ptr %buf, i64 1
  store i8 0, ptr %endp
  ret ptr %buf
chkint:
  %c0 = icmp eq i32 %tag, 0
  br i1 %c0, label %intcase, label %chkfloat
intcase:
  %buf2 = call ptr @malloc(i64 32)
  %null2 = icmp eq ptr %buf2, null
  br i1 %null2, label %oom, label %intsprintf
intsprintf:
  %r2 = call i32 (ptr, ...) @sprintf(ptr %buf2, ptr @__x_fmt_lld_nl, i64 %i)
  ret ptr %buf2
chkfloat:
  %c1 = icmp eq i32 %tag, 1
  br i1 %c1, label %floatcase, label %chkbool
floatcase:
  br label %fcheck
fcheck:
  %fl = call double @llvm.floor.f64(double %f)
  %eq = fcmp oeq double %f, %fl
  %fb = call ptr @malloc(i64 64)
  %null3 = icmp eq ptr %fb, null
  br i1 %null3, label %oom, label %fsel
fsel:
  %fmt = select i1 %eq, ptr @__x_fmt_f1_nl, ptr @__x_fmt_fg_nl
  %r3 = call i32 (ptr, ...) @sprintf(ptr %fb, ptr %fmt, double %f)
  ret ptr %fb
chkbool:
  %c2 = icmp eq i32 %tag, 2
  br i1 %c2, label %boolcase, label %other
boolcase:
  %s = select i1 %b, ptr @__x_true, ptr @__x_false
  ret ptr %s
other:
  %c4 = icmp eq i32 %tag, 4
  %u = select i1 %c4, ptr @__x_unit_str, ptr @__x_empty
  ret ptr %u
}

define private %XValue @__x_list_new() {
entry:
  %hdr = call ptr @malloc(i64 24)
  %null = icmp eq ptr %hdr, null
  br i1 %null, label %oom, label %allocdata
oom:
  call void @__x_fail(ptr @__x_oom_msg)
  unreachable
allocdata:
  %data = call ptr @malloc(i64 640)
  %null2 = icmp eq ptr %data, null
  br i1 %null2, label %oom, label %init
init:
  %p0 = getelementptr inbounds %XList, ptr %hdr, i32 0, i32 0
  store i64 0, ptr %p0
  %p1 = getelementptr inbounds %XList, ptr %hdr, i32 0, i32 1
  store i64 16, ptr %p1
  %p2 = getelementptr inbounds %XList, ptr %hdr, i32 0, i32 2
  store ptr %data, ptr %p2
  %1 = insertvalue %XValue zeroinitializer, i32 5, 0
  %2 = insertvalue %XValue %1, ptr %hdr, 4
  ret %XValue %2
}

define private void @__x_list_push(%XValue %list, %XValue %item) {
entry:
  %tag = extractvalue %XValue %list, 0
  %ct = icmp eq i32 %tag, 5
  br i1 %ct, label %chk, label %done
chk:
  %hdr = extractvalue %XValue %list, 4
  %null = icmp eq ptr %hdr, null
  br i1 %null, label %done, label %load
load:
  %lenp = getelementptr inbounds %XList, ptr %hdr, i32 0, i32 0
  %len = load i64, ptr %lenp
  %capp = getelementptr inbounds %XList, ptr %hdr, i32 0, i32 1
  %cap = load i64, ptr %capp
  %full = icmp sge i64 %len, %cap
  br i1 %full, label %grow, label %append
grow:
  %cz = icmp eq i64 %cap, 0
  %cap2 = mul i64 %cap, 2
  %newcap = select i1 %cz, i64 16, i64 %cap2
  %sz = mul i64 %newcap, 40
  %datap = getelementptr inbounds %XList, ptr %hdr, i32 0, i32 2
  %data = load ptr, ptr %datap
  %nd = call ptr @realloc(ptr %data, i64 %sz)
  %null2 = icmp eq ptr %nd, null
  br i1 %null2, label %oom, label %storecap
oom:
  call void @__x_fail(ptr @__x_oom_msg)
  unreachable
storecap:
  store ptr %nd, ptr %datap
  store i64 %newcap, ptr %capp
  br label %append
append:
  %len2p = getelementptr inbounds %XList, ptr %hdr, i32 0, i32 0
  %len2 = load i64, ptr %len2p
  %datap2 = getelementptr inbounds %XList, ptr %hdr, i32 0, i32 2
  %data2 = load ptr, ptr %datap2
  %ep = getelementptr inbounds %XValue, ptr %data2, i64 %len2
  store %XValue %item, ptr %ep
  %next = add i64 %len2, 1
  store i64 %next, ptr %len2p
  br label %done
done:
  ret void
}

define private i64 @__x_list_len(%XValue %v) {
entry:
  %tag = extractvalue %XValue %v, 0
  %c5 = icmp eq i32 %tag, 5
  %c6 = icmp eq i32 %tag, 6
  %c = or i1 %c5, %c6
  br i1 %c, label %chk, label %zero
zero:
  ret i64 0
chk:
  %hdr = extractvalue %XValue %v, 4
  %null = icmp eq ptr %hdr, null
  br i1 %null, label %zero, label %have
have:
  %lenp = getelementptr inbounds %XList, ptr %hdr, i32 0, i32 0
  %len = load i64, ptr %lenp
  ret i64 %len
}

define private %XValue @__x_list_get(%XValue %list, i64 %idx) {
entry:
  %tag = extractvalue %XValue %list, 0
  %ct = icmp eq i32 %tag, 5
  br i1 %ct, label %chk, label %zero
chk:
  %hdr = extractvalue %XValue %list, 4
  %null = icmp eq ptr %hdr, null
  br i1 %null, label %zero, label %bounds
bounds:
  %lenp = getelementptr inbounds %XList, ptr %hdr, i32 0, i32 0
  %len = load i64, ptr %lenp
  %neg = icmp slt i64 %idx, 0
  %oob = icmp sge i64 %idx, %len
  %bad = or i1 %neg, %oob
  br i1 %bad, label %zero, label %elem
elem:
  %datap = getelementptr inbounds %XList, ptr %hdr, i32 0, i32 2
  %data = load ptr, ptr %datap
  %ep = getelementptr inbounds %XValue, ptr %data, i64 %idx
  %e = load %XValue, ptr %ep
  ret %XValue %e
zero:
  %r = call %XValue @__x_from_int(i64 0)
  ret %XValue %r
}

define private %XValue @__x_index_str(ptr %s, i64 %idx) {
entry:
  %null = icmp eq ptr %s, null
  br i1 %null, label %empty, label %have_len
have_len:
  %len = call i64 @strlen(ptr %s)
  %neg = icmp slt i64 %idx, 0
  %oob = icmp sge i64 %idx, %len
  %bad = or i1 %neg, %oob
  br i1 %bad, label %empty, label %loadch
empty:
  %r0 = call %XValue @__x_from_str(ptr @__x_empty)
  ret %XValue %r0
loadch:
  %cp = getelementptr inbounds i8, ptr %s, i64 %idx
  %b = load i8, ptr %cp
  %code = zext i8 %b to i64
  %buf = call ptr @malloc(i64 8)
  %null2 = icmp eq ptr %buf, null
  br i1 %null2, label %oom, label %build
oom:
  call void @__x_fail(ptr @__x_oom_msg)
  unreachable
build:
  store i8 %b, ptr %buf
  %endp = getelementptr inbounds i8, ptr %buf, i64 1
  store i8 0, ptr %endp
  %1 = insertvalue %XValue zeroinitializer, i32 7, 0
  %2 = insertvalue %XValue %1, i64 %code, 1
  %3 = insertvalue %XValue %2, ptr %buf, 4
  ret %XValue %3
}

define private %XValue @__x_map_new() {
entry:
  %hdr = call ptr @malloc(i64 24)
  %null = icmp eq ptr %hdr, null
  br i1 %null, label %oom, label %allocents
oom:
  call void @__x_fail(ptr @__x_oom_msg)
  unreachable
allocents:
  %ents = call ptr @malloc(i64 640)
  %null2 = icmp eq ptr %ents, null
  br i1 %null2, label %oom, label %init
init:
  %p0 = getelementptr inbounds %XMap, ptr %hdr, i32 0, i32 0
  store i64 0, ptr %p0
  %p1 = getelementptr inbounds %XMap, ptr %hdr, i32 0, i32 1
  store i64 8, ptr %p1
  %p2 = getelementptr inbounds %XMap, ptr %hdr, i32 0, i32 2
  store ptr %ents, ptr %p2
  %1 = insertvalue %XValue zeroinitializer, i32 6, 0
  %2 = insertvalue %XValue %1, ptr %hdr, 4
  ret %XValue %2
}

define private void @__x_map_put(%XValue %m, %XValue %k, %XValue %v) {
entry:
  %tag = extractvalue %XValue %m, 0
  %ct = icmp eq i32 %tag, 6
  br i1 %ct, label %chk, label %done
chk:
  %hdr = extractvalue %XValue %m, 4
  %null = icmp eq ptr %hdr, null
  br i1 %null, label %done, label %scaninit
scaninit:
  br label %scan
scan:
  %i = phi i64 [ 0, %scaninit ], [ %inext, %next ]
  %lenp = getelementptr inbounds %XMap, ptr %hdr, i32 0, i32 0
  %len = load i64, ptr %lenp
  %end = icmp sge i64 %i, %len
  br i1 %end, label %grow, label %cmpentry
cmpentry:
  %entp = getelementptr inbounds %XMap, ptr %hdr, i32 0, i32 2
  %ents = load ptr, ptr %entp
  %ep = getelementptr inbounds %XMapEntry, ptr %ents, i64 %i
  %keyp = getelementptr inbounds %XMapEntry, ptr %ep, i32 0, i32 0
  %key = load %XValue, ptr %keyp
  %c = call i32 @__x_value_cmp(%XValue %key, %XValue %k)
  %eq = icmp eq i32 %c, 0
  br i1 %eq, label %replace, label %next
replace:
  %valp = getelementptr inbounds %XMapEntry, ptr %ep, i32 0, i32 1
  store %XValue %v, ptr %valp
  br label %done
next:
  %inext = add i64 %i, 1
  br label %scan
grow:
  %capp = getelementptr inbounds %XMap, ptr %hdr, i32 0, i32 1
  %cap = load i64, ptr %capp
  %lenp2 = getelementptr inbounds %XMap, ptr %hdr, i32 0, i32 0
  %len2 = load i64, ptr %lenp2
  %full = icmp sge i64 %len2, %cap
  br i1 %full, label %realloc, label %append
realloc:
  %cz = icmp eq i64 %cap, 0
  %cap2 = mul i64 %cap, 2
  %newcap = select i1 %cz, i64 8, i64 %cap2
  %sz = mul i64 %newcap, 80
  %entp2 = getelementptr inbounds %XMap, ptr %hdr, i32 0, i32 2
  %ents2 = load ptr, ptr %entp2
  %ne = call ptr @realloc(ptr %ents2, i64 %sz)
  %null2 = icmp eq ptr %ne, null
  br i1 %null2, label %oom, label %storecap
oom:
  call void @__x_fail(ptr @__x_oom_msg)
  unreachable
storecap:
  store ptr %ne, ptr %entp2
  store i64 %newcap, ptr %capp
  br label %append
append:
  %lenp3 = getelementptr inbounds %XMap, ptr %hdr, i32 0, i32 0
  %len3 = load i64, ptr %lenp3
  %entp3 = getelementptr inbounds %XMap, ptr %hdr, i32 0, i32 2
  %ents3 = load ptr, ptr %entp3
  %ep3 = getelementptr inbounds %XMapEntry, ptr %ents3, i64 %len3
  %kp = getelementptr inbounds %XMapEntry, ptr %ep3, i32 0, i32 0
  store %XValue %k, ptr %kp
  %vp = getelementptr inbounds %XMapEntry, ptr %ep3, i32 0, i32 1
  store %XValue %v, ptr %vp
  %nextlen = add i64 %len3, 1
  store i64 %nextlen, ptr %lenp3
  br label %done
done:
  ret void
}

define private %XValue @__x_map_get(%XValue %m, %XValue %k) {
entry:
  %tag = extractvalue %XValue %m, 0
  %ct = icmp eq i32 %tag, 6
  br i1 %ct, label %chk, label %miss
chk:
  %hdr = extractvalue %XValue %m, 4
  %null = icmp eq ptr %hdr, null
  br i1 %null, label %miss, label %scaninit
scaninit:
  br label %scan
scan:
  %i = phi i64 [ 0, %scaninit ], [ %inext, %next ]
  %lenp = getelementptr inbounds %XMap, ptr %hdr, i32 0, i32 0
  %len = load i64, ptr %lenp
  %end = icmp sge i64 %i, %len
  br i1 %end, label %miss, label %cmpentry
cmpentry:
  %entp = getelementptr inbounds %XMap, ptr %hdr, i32 0, i32 2
  %ents = load ptr, ptr %entp
  %ep = getelementptr inbounds %XMapEntry, ptr %ents, i64 %i
  %keyp = getelementptr inbounds %XMapEntry, ptr %ep, i32 0, i32 0
  %key = load %XValue, ptr %keyp
  %c = call i32 @__x_value_cmp(%XValue %key, %XValue %k)
  %eq = icmp eq i32 %c, 0
  br i1 %eq, label %found, label %next
found:
  %valp = getelementptr inbounds %XMapEntry, ptr %ep, i32 0, i32 1
  %val = load %XValue, ptr %valp
  ret %XValue %val
next:
  %inext = add i64 %i, 1
  br label %scan
miss:
  %1 = insertvalue %XValue zeroinitializer, i32 4, 0
  ret %XValue %1
}

define private %XValue @__x_index(%XValue %c, %XValue %k) {
entry:
  %tag = extractvalue %XValue %c, 0
  switch i32 %tag, label %def [
    i32 5, label %listcase
    i32 3, label %strcase
    i32 6, label %mapcase
  ]
listcase:
  %ki = call i64 @__x_as_int(%XValue %k)
  %r1 = call %XValue @__x_list_get(%XValue %c, i64 %ki)
  ret %XValue %r1
strcase:
  %p = call ptr @__x_as_str(%XValue %c)
  %ki2 = call i64 @__x_as_int(%XValue %k)
  %r2 = call %XValue @__x_index_str(ptr %p, i64 %ki2)
  ret %XValue %r2
mapcase:
  %r3 = call %XValue @__x_map_get(%XValue %c, %XValue %k)
  ret %XValue %r3
def:
  %r4 = call %XValue @__x_from_int(i64 0)
  ret %XValue %r4
}

define private void @__x_print_int(i64 %v) {
entry:
  %r = call i32 (ptr, ...) @printf(ptr @__x_fmt_int, i64 %v)
  ret void
}

define private void @__x_print_float(double %v) {
entry:
  %fl = call double @llvm.floor.f64(double %v)
  %eq = fcmp oeq double %v, %fl
  br i1 %eq, label %intfmt, label %genfmt
intfmt:
  %r1 = call i32 (ptr, ...) @printf(ptr @__x_fmt_f1, double %v)
  br label %done
genfmt:
  %r2 = call i32 (ptr, ...) @printf(ptr @__x_fmt_fg, double %v)
  br label %done
done:
  ret void
}

define private void @__x_print_bool(i1 %v) {
entry:
  %s = select i1 %v, ptr @__x_true, ptr @__x_false
  %r = call i32 @puts(ptr %s)
  ret void
}

define private void @__x_print_str(ptr %v) {
entry:
  %r = call i32 @puts(ptr %v)
  ret void
}

define private void @__x_print_list(%XValue %v) {
entry:
  %hdr = extractvalue %XValue %v, 4
  %null = icmp eq ptr %hdr, null
  br i1 %null, label %empty, label %have
empty:
  %r0 = call i32 (ptr, ...) @printf(ptr @__x_fmt_s, ptr @__x_lb_str)
  %r1 = call i32 (ptr, ...) @printf(ptr @__x_fmt_s, ptr @__x_rb_str)
  ret void
have:
  %lenp = getelementptr inbounds %XList, ptr %hdr, i32 0, i32 0
  %len = load i64, ptr %lenp
  %datap = getelementptr inbounds %XList, ptr %hdr, i32 0, i32 2
  %data = load ptr, ptr %datap
  %r2 = call i32 (ptr, ...) @printf(ptr @__x_fmt_s, ptr @__x_lb_str)
  br label %loop
loop:
  %i = phi i64 [ 0, %have ], [ %inext, %elem ]
  %done = icmp sge i64 %i, %len
  br i1 %done, label %end, label %body
body:
  %ne = icmp ne i64 %i, 0
  br i1 %ne, label %sep, label %elem
sep:
  %r3 = call i32 (ptr, ...) @printf(ptr @__x_fmt_s, ptr @__x_comma_str)
  br label %elem
elem:
  %ep = getelementptr inbounds %XValue, ptr %data, i64 %i
  %e = load %XValue, ptr %ep
  call void @__x_print_value_inline(%XValue %e)
  %inext = add i64 %i, 1
  br label %loop
end:
  %r4 = call i32 (ptr, ...) @printf(ptr @__x_fmt_s, ptr @__x_rb_str)
  ret void
}

define private void @__x_print_map(%XValue %v) {
entry:
  %hdr = extractvalue %XValue %v, 4
  %null = icmp eq ptr %hdr, null
  br i1 %null, label %empty, label %have
empty:
  %r0 = call i32 (ptr, ...) @printf(ptr @__x_fmt_s, ptr @__x_lbrace_str)
  %r1 = call i32 (ptr, ...) @printf(ptr @__x_fmt_s, ptr @__x_rbrace_str)
  ret void
have:
  %lenp = getelementptr inbounds %XMap, ptr %hdr, i32 0, i32 0
  %len = load i64, ptr %lenp
  %entp = getelementptr inbounds %XMap, ptr %hdr, i32 0, i32 2
  %ents = load ptr, ptr %entp
  %r2 = call i32 (ptr, ...) @printf(ptr @__x_fmt_s, ptr @__x_lbrace_str)
  br label %loop
loop:
  %i = phi i64 [ 0, %have ], [ %inext, %elem ]
  %done = icmp sge i64 %i, %len
  br i1 %done, label %end, label %body
body:
  %ne = icmp ne i64 %i, 0
  br i1 %ne, label %sep, label %elem
sep:
  %r3 = call i32 (ptr, ...) @printf(ptr @__x_fmt_s, ptr @__x_comma_str)
  br label %elem
elem:
  %ep = getelementptr inbounds %XMapEntry, ptr %ents, i64 %i
  %keyp = getelementptr inbounds %XMapEntry, ptr %ep, i32 0, i32 0
  %key = load %XValue, ptr %keyp
  call void @__x_print_value_inline(%XValue %key)
  %r4 = call i32 (ptr, ...) @printf(ptr @__x_fmt_s, ptr @__x_colon_str)
  %valp = getelementptr inbounds %XMapEntry, ptr %ep, i32 0, i32 1
  %val = load %XValue, ptr %valp
  call void @__x_print_value_inline(%XValue %val)
  %inext = add i64 %i, 1
  br label %loop
end:
  %r5 = call i32 (ptr, ...) @printf(ptr @__x_fmt_s, ptr @__x_rbrace_str)
  ret void
}

define private void @__x_print_value_inline(%XValue %v) {
entry:
  %tag = extractvalue %XValue %v, 0
  switch i32 %tag, label %pother [
    i32 0, label %pint
    i32 1, label %pfloat
    i32 2, label %pbool
    i32 3, label %pstr
    i32 5, label %plist
    i32 6, label %pmap
    i32 7, label %pchar
    i32 8, label %pptr
  ]
pint:
  %i = extractvalue %XValue %v, 1
  %r1 = call i32 (ptr, ...) @printf(ptr @__x_fmt_lld_nl, i64 %i)
  br label %done
pfloat:
  %f = extractvalue %XValue %v, 2
  %fl = call double @llvm.floor.f64(double %f)
  %eq = fcmp oeq double %f, %fl
  br i1 %eq, label %pf1, label %pfg
pf1:
  %r2 = call i32 (ptr, ...) @printf(ptr @__x_fmt_f1_nl, double %f)
  br label %done
pfg:
  %r3 = call i32 (ptr, ...) @printf(ptr @__x_fmt_fg_nl, double %f)
  br label %done
pbool:
  %b = extractvalue %XValue %v, 3
  %s = select i1 %b, ptr @__x_true, ptr @__x_false
  %r4 = call i32 (ptr, ...) @printf(ptr @__x_fmt_s, ptr %s)
  br label %done
pstr:
  %p = extractvalue %XValue %v, 4
  %pn = icmp eq ptr %p, null
  %ps = select i1 %pn, ptr @__x_empty, ptr %p
  %r5 = call i32 (ptr, ...) @printf(ptr @__x_fmt_s, ptr %ps)
  br label %done
plist:
  call void @__x_print_list(%XValue %v)
  br label %done
pmap:
  call void @__x_print_map(%XValue %v)
  br label %done
pchar:
  %c = extractvalue %XValue %v, 1
  %ci = trunc i64 %c to i32
  %r6 = call i32 @putchar(i32 %ci)
  br label %done
pptr:
  %tid = extractvalue %XValue %v, 1
  %bp = extractvalue %XValue %v, 4
  call void @__x_print_ptr(ptr %bp, i64 %tid)
  br label %done
pother:
  %r7 = call i32 (ptr, ...) @printf(ptr @__x_fmt_s, ptr @__x_unit_str)
  br label %done
done:
  ret void
}

define private void @__x_print_value(%XValue %v) {
entry:
  call void @__x_print_value_inline(%XValue %v)
  %r = call i32 @putchar(i32 10)
  ret void
}

define private ptr @__x_str_concat(ptr %a, ptr %b) {
entry:
  %la = call i64 @strlen(ptr %a)
  %lb = call i64 @strlen(ptr %b)
  %n = add i64 %la, %lb
  %sz = add i64 %n, 1
  %buf = call ptr @malloc(i64 %sz)
  %null = icmp eq ptr %buf, null
  br i1 %null, label %oom, label %copy
oom:
  call void @__x_fail(ptr @__x_oom_msg)
  unreachable
copy:
  %1 = call ptr @strcpy(ptr %buf, ptr %a)
  %2 = call ptr @strcat(ptr %buf, ptr %b)
  ret ptr %buf
}

define private i32 @__x_value_cmp(%XValue %a, %XValue %b) {
entry:
  %ta = extractvalue %XValue %a, 0
  %tb = extractvalue %XValue %b, 0
  %cf = icmp eq i32 %tb, 1
  br i1 %cf, label %floatcmp, label %chkstr
chkstr:
  %cs = icmp eq i32 %ta, 3
  br i1 %cs, label %strcmpcmp, label %intcmp
floatcmp:
  %fa = call double @__x_as_float(%XValue %a)
  %fb = call double @__x_as_float(%XValue %b)
  %l = fcmp olt double %fa, %fb
  %g = fcmp ogt double %fa, %fb
  %r1 = select i1 %l, i32 -1, i32 0
  %r = select i1 %g, i32 1, i32 %r1
  ret i32 %r
strcmpcmp:
  %pa = call ptr @__x_as_str(%XValue %a)
  %pb = call ptr @__x_as_str(%XValue %b)
  %c = call i32 @strcmp(ptr %pa, ptr %pb)
  ret i32 %c
intcmp:
  %ia = call i64 @__x_as_int(%XValue %a)
  %ib = call i64 @__x_as_int(%XValue %b)
  %l2 = icmp slt i64 %ia, %ib
  %g2 = icmp sgt i64 %ia, %ib
  %r3 = select i1 %l2, i32 -1, i32 0
  %r4 = select i1 %g2, i32 1, i32 %r3
  ret i32 %r4
}

define private ptr @__x_substring(ptr %s, i64 %start, i64 %end) {
entry:
  %len = call i64 @strlen(ptr %s)
  %z1 = call i64 @llvm.smax.i64(i64 %start, i64 0)
  %lo = call i64 @llvm.smin.i64(i64 %z1, i64 %len)
  %z2 = call i64 @llvm.smax.i64(i64 %end, i64 0)
  %hi = call i64 @llvm.smin.i64(i64 %z2, i64 %len)
  %cnt = sub i64 %hi, %lo
  %neg = icmp slt i64 %cnt, 0
  br i1 %neg, label %empty, label %alloc
empty:
  ret ptr @__x_empty
alloc:
  %sz = add i64 %cnt, 1
  %buf = call ptr @malloc(i64 %sz)
  %null = icmp eq ptr %buf, null
  br i1 %null, label %oom, label %copy
oom:
  call void @__x_fail(ptr @__x_oom_msg)
  unreachable
copy:
  %src = getelementptr i8, ptr %s, i64 %lo
  %1 = call ptr @memcpy(ptr %buf, ptr %src, i64 %cnt)
  %endp = getelementptr i8, ptr %buf, i64 %cnt
  store i8 0, ptr %endp
  ret ptr %buf
}

define private i64 @__x_abs_i64(i64 %v) {
entry:
  %neg = icmp slt i64 %v, 0
  %n = sub i64 0, %v
  %r = select i1 %neg, i64 %n, i64 %v
  ret i64 %r
}

define private ptr @__x_alloc(i64 %size, i64 %tid) {
entry:
  %buf = call ptr @malloc(i64 %size)
  %null = icmp eq ptr %buf, null
  br i1 %null, label %oom, label %zero
oom:
  call void @__x_fail(ptr @__x_oom_msg)
  unreachable
zero:
  %1 = call ptr @memset(ptr %buf, i32 0, i64 %size)
  %head = getelementptr inbounds i8, ptr %buf, i64 0
  store i64 %tid, ptr %head
  ret ptr %buf
}
"#;

/// Emits a whole XIR module as LLVM IR text.
///
/// # Errors
///
/// Returns [`EmitError`] for unstructurable regions and operations outside
/// the emitter subset.
pub fn emit_module(context: &mut Context, module: &Module) -> Result<String> {
    let defined: HashSet<String> = module
        .ops
        .iter()
        .filter(|op| !op.regions.is_empty())
        .filter_map(|op| attr_symbol(context, op, "sym").map(str::to_string))
        .collect();

    let mut strings: Vec<(String, String)> = Vec::new();
    let mut string_names: HashMap<String, String> = HashMap::new();
    // Module-level mutable globals (`x.core.global` definitions):
    // `@g_<name> = global <decl_ty> <init>`; function bodies read/write
    // them through effective-type redirection (see FnEmitter::ty/place).
    let unknown_sym = context.intern("unknown");
    let mut globals_decl: HashMap<String, String> = HashMap::new();
    let mut global_classes: HashMap<String, Class> = HashMap::new();
    let mut global_decl_tys: HashMap<String, Type> = HashMap::new();
    let mut globals_text = String::new();
    for op in &module.ops {
        let dialect = context.resolve(op.name.dialect).unwrap_or("");
        let op_name = context.resolve(op.name.op).unwrap_or("");
        if dialect != DIALECT_CORE || op_name != "global" {
            continue;
        }
        let Some(name) = attr_symbol(context, op, "name") else {
            continue;
        };
        let decl_type: Type = match attr_value(context, op, "type") {
            Some(AttrValue::Type(type_id)) => context
                .types
                .get(*type_id)
                .cloned()
                .unwrap_or_else(|| Type::Opaque(unknown_sym)),
            _ => Type::Opaque(unknown_sym),
        };
        let decl_ty = llvm_type_of(context, &decl_type);
        if decl_ty == "void" {
            continue;
        }
        let unsupported =
            || EmitError::UnsupportedOp("x.core.global (unsupported init)".to_string());
        let init: String = match attr_value(context, op, "init") {
            None | Some(AttrValue::Unit) => "zeroinitializer".to_string(),
            Some(AttrValue::Integer(number)) => {
                if decl_ty == XVALUE_TY {
                    format!(
                        "{{ i32 0, i64 {number}, double {}, i1 false, ptr null }}",
                        float_literal(0.0)
                    )
                } else if decl_ty == "double" || decl_ty == "float" {
                    float_literal(*number as f64)
                } else if decl_ty == "ptr" || decl_ty == "i1" {
                    return Err(unsupported());
                } else {
                    number.to_string()
                }
            }
            Some(AttrValue::Bool(flag)) => {
                if decl_ty == XVALUE_TY {
                    format!(
                        "{{ i32 2, i64 0, double {}, i1 {flag}, ptr null }}",
                        float_literal(0.0)
                    )
                } else if decl_ty == "i1" {
                    flag.to_string()
                } else {
                    return Err(unsupported());
                }
            }
            Some(AttrValue::Float(number)) => {
                if decl_ty == XVALUE_TY {
                    format!(
                        "{{ i32 1, i64 0, double {}, i1 false, ptr null }}",
                        float_literal(*number)
                    )
                } else if decl_ty == "double" || decl_ty == "float" {
                    float_literal(*number)
                } else {
                    return Err(unsupported());
                }
            }
            Some(AttrValue::String(text)) => {
                let text = text.clone();
                let sname = register_string(&mut strings, &mut string_names, &text);
                if decl_ty == XVALUE_TY {
                    format!(
                        "{{ i32 3, i64 0, double {}, i1 false, ptr {sname} }}",
                        float_literal(0.0)
                    )
                } else if decl_ty == "ptr" {
                    sname
                } else {
                    return Err(unsupported());
                }
            }
            Some(_) => return Err(unsupported()),
        };
        globals_decl.insert(name.to_string(), decl_ty.clone());
        global_classes.insert(name.to_string(), decl_class_of_type(context, &decl_type));
        global_decl_tys.insert(name.to_string(), decl_type);
        globals_text.push_str(&format!(
            "{} = global {} {}\n",
            global_var_name(name),
            decl_ty,
            init
        ));
    }
    // `x.core.struct` declaration table (module order = type-id index;
    // alloc/field layouts and the generated aggregate printer source).
    let mut structs: Vec<LlvmStructDecl> = Vec::new();
    for op in &module.ops {
        if context.resolve(op.name.dialect) != Some(DIALECT_CORE)
            || context.resolve(op.name.op) != Some("struct")
        {
            continue;
        }
        if let Some(decl) = parse_struct_decl(context, op, &structs) {
            structs.push(decl);
        }
    }
    let mut signatures: HashMap<String, (Vec<(String, Class)>, String)> = HashMap::new();
    for op in &module.ops {
        let Some(region) = op.regions.first() else {
            continue;
        };
        let Some(name) = attr_symbol(context, op, "sym") else {
            continue;
        };
        let empty_floats: HashSet<ValueId> = HashSet::new();
        let params: Vec<(String, Class)> = region
            .blocks
            .first()
            .map(|block| {
                block
                    .args
                    .iter()
                    .map(|&arg| {
                        (
                            llvm_type(context, arg),
                            classify(context, &empty_floats, arg),
                        )
                    })
                    .collect()
            })
            .unwrap_or_default();
        let fn_refs = collect_global_refs(context, &region.blocks, &globals_decl);
        signatures.insert(
            name.to_string(),
            (
                params,
                fn_return_type(context, &region.blocks, &fn_refs, &globals_decl),
            ),
        );
    }

    let mut bodies = String::new();
    let mut main_return: Option<String> = None;
    for op in &module.ops {
        let Some(name) = attr_symbol(context, op, "sym") else {
            continue;
        };
        let name = name.to_string();
        let Some(region) = op.regions.first() else {
            continue;
        };
        let flow = structure_region(context, region)?;
        if name == "main" {
            let fn_refs = collect_global_refs(context, &region.blocks, &globals_decl);
            main_return = Some(fn_return_type(
                context,
                &region.blocks,
                &fn_refs,
                &globals_decl,
            ));
        }
        let mut emitter = FnEmitter::new(
            context,
            &defined,
            &signatures,
            &mut strings,
            &mut string_names,
            &globals_decl,
            &global_classes,
            &global_decl_tys,
            &structs,
            Type::Opaque(unknown_sym),
        );
        bodies.push_str(&emitter.emit_function(&name, region.blocks.as_slice(), &flow)?);
        bodies.push('\n');
    }

    let print_text = print_ptr_text(context, &structs, &mut strings, &mut string_names);
    let mut out = String::from("; generated from XIR by x-codegen-llvm\n");
    out.push_str(TYPE_DEFS);
    out.push_str(&string_globals(&strings));
    out.push_str(&globals_text);
    out.push_str(RUNTIME);
    out.push_str(&print_text);
    out.push_str(&bodies);
    if let Some(return_type) = main_return {
        out.push_str("define i32 @main() {\nentry:\n");
        match return_type.as_str() {
            "void" => {
                out.push_str("  call void @__x_main()\n  ret i32 0\n");
            }
            "i64" => {
                out.push_str(
                    "  %r = call i64 @__x_main()\n  %c = trunc i64 %r to i32\n  ret i32 %c\n",
                );
            }
            "%XValue" => {
                out.push_str("  %v = call %XValue @__x_main()\n  %r = call i64 @__x_as_int(%XValue %v)\n  %c = trunc i64 %r to i32\n  ret i32 %c\n");
            }
            other => {
                out.push_str(&format!(
                    "  %r = call {other} @__x_main()\n  %w = sext {other} %r to i64\n  %c = trunc i64 %w to i32\n  ret i32 %c\n"
                ));
            }
        }
        out.push_str("}\n");
    }
    Ok(out)
}

/// [`x_codegen::Backend`] adapter (Tier1), mirroring the TS/Zig adapters.
#[derive(Clone, Copy, Debug, Default)]
pub struct LlvmXirBackend;

impl x_codegen::Backend for LlvmXirBackend {
    type Config = ();

    fn capabilities(&self) -> x_codegen::BackendCapabilities {
        x_codegen::BackendCapabilities {
            tier: x_codegen::Tier::Tier1,
            ..x_codegen::BackendCapabilities::default()
        }
    }

    fn legalize(
        &self,
        context: &mut Context,
        module: &mut Module,
        target: &x_abi::TargetSpec,
    ) -> std::result::Result<(), x_codegen::BackendError> {
        x_xir::legalize_for_target(context, module, target).map_err(|error| {
            x_codegen::BackendError::Legalize {
                message: error.to_string(),
            }
        })?;
        x_xir::select_target_intrinsics(context, module, target).map_err(|error| {
            x_codegen::BackendError::Legalize {
                message: error.to_string(),
            }
        })?;
        x_xir::select_target_casts(context, module, target).map_err(|error| {
            x_codegen::BackendError::Legalize {
                message: error.to_string(),
            }
        })?;
        x_xir::select_target_cmps(context, module, target).map_err(|error| {
            x_codegen::BackendError::Legalize {
                message: error.to_string(),
            }
        })?;
        Ok(())
    }

    fn emit(
        &mut self,
        context: &Context,
        module: &Module,
        out: &mut dyn std::io::Write,
    ) -> std::result::Result<x_codegen::EmitOutput, x_codegen::BackendError> {
        let mut context = context.clone();
        let text =
            emit_module(&mut context, module).map_err(|error| x_codegen::BackendError::Emit {
                message: error.to_string(),
            })?;
        out.write_all(text.as_bytes())
            .map_err(|error| x_codegen::BackendError::io(&error))?;
        Ok(x_codegen::EmitOutput {
            primary: Some(x_codegen::Artifact::source("main.ll", &text)),
            ..x_codegen::EmitOutput::default()
        })
    }

    fn link(
        &self,
        _inputs: &[x_codegen::Artifact],
        _out: &std::path::Path,
        _options: &x_codegen::LinkOptions,
    ) -> std::result::Result<(), x_codegen::BackendError> {
        Err(x_codegen::BackendError::Unsupported {
            feature: "linking (LLVM IR text backend; assemble/link with clang/lld externally)"
                .to_string(),
        })
    }
}

fn attr_symbol<'c>(context: &'c Context, op: &Operation, key: &str) -> Option<&'c str> {
    for (symbol, value) in op.attrs.iter() {
        if context.resolve(symbol) == Some(key) {
            if let AttrValue::Symbol(sym) = value {
                return context.resolve(*sym);
            }
        }
    }
    None
}

fn attr_value<'c>(context: &Context, op: &'c Operation, key: &str) -> Option<&'c AttrValue> {
    for (symbol, value) in op.attrs.iter() {
        if context.resolve(symbol) == Some(key) {
            return Some(value);
        }
    }
    None
}

fn type_of(context: &Context, value: ValueId) -> Option<Type> {
    context
        .value_type(value)
        .and_then(|ty| context.types.get(ty).cloned())
}

fn llvm_type_of(context: &Context, ty: &Type) -> String {
    match ty {
        Type::Unit => "void".to_string(),
        Type::Bool => "i1".to_string(),
        Type::Int(bits) => {
            if *bits == 0 {
                "i64".to_string()
            } else {
                format!("i{bits}")
            }
        }
        Type::Float(bits) => {
            if *bits == 32 {
                "float".to_string()
            } else {
                "double".to_string()
            }
        }
        Type::Opaque(sym) if context.resolve(*sym) == Some("string") => "ptr".to_string(),
        // `*struct T` (T ≠ XValue) is a raw heap-block pointer; `*struct XValue`
        // keeps the XValue-by-value convention (list/map handles).
        Type::Pointer(inner) if matches!(context.types.get(*inner), Some(Type::Struct { name, .. }) if context.resolve(*name) != Some("XValue")) => {
            "ptr".to_string()
        }
        _ => XVALUE_TY.to_string(),
    }
}

fn llvm_type(context: &Context, value: ValueId) -> String {
    match type_of(context, value) {
        Some(ty) => llvm_type_of(context, &ty),
        None => XVALUE_TY.to_string(),
    }
}

/// LLVM global variable name (`@g_<sanitized>`; mirrors the Zig `g_` prefix).
fn global_var_name(name: &str) -> String {
    let mut out = String::from("@g_");
    for ch in name.chars() {
        if ch.is_ascii_alphanumeric() || ch == '_' {
            out.push(ch);
        } else {
            out.push('_');
        }
    }
    out
}

/// Collect in-function `x.core.global` references: value -> global name
/// (only declared module globals).
fn collect_global_refs(
    context: &Context,
    blocks: &[Block],
    decls: &HashMap<String, String>,
) -> HashMap<ValueId, String> {
    let mut refs: HashMap<ValueId, String> = HashMap::new();
    for block in blocks {
        for op in &block.ops {
            if context.resolve(op.name.dialect) == Some(DIALECT_CORE)
                && context.resolve(op.name.op) == Some("global")
            {
                if let (Some(result), Some(name)) =
                    (op.results.first(), attr_symbol(context, op, "name"))
                {
                    if decls.contains_key(name) {
                        refs.insert(*result, name.to_string());
                    }
                }
            }
        }
    }
    refs
}

/// Register a string global (deduplicated); returns its `@.str` name.
fn register_string(
    strings: &mut Vec<(String, String)>,
    string_names: &mut HashMap<String, String>,
    text: &str,
) -> String {
    if let Some(name) = string_names.get(text) {
        return name.clone();
    }
    let name = format!("@.str{}", strings.len());
    strings.push((name.clone(), text.to_string()));
    string_names.insert(text.to_string(), name.clone());
    name
}

fn fn_return_type(
    context: &Context,
    blocks: &[Block],
    refs: &HashMap<ValueId, String>,
    decls: &HashMap<String, String>,
) -> String {
    for block in blocks {
        if let Some(term) = &block.terminator {
            if context.resolve(term.name.op) == Some("ret") {
                return term
                    .operands
                    .first()
                    .map(|&value| match refs.get(&value).and_then(|n| decls.get(n)) {
                        Some(decl_ty) => decl_ty.clone(),
                        None => llvm_type(context, value),
                    })
                    .unwrap_or_else(|| "void".to_string());
            }
        }
    }
    "void".to_string()
}

fn fn_name(name: &str) -> String {
    if name == "main" {
        "__x_main".to_string()
    } else {
        format!("\"{}\"", name.replace('\\', "\\\\").replace('"', "\\\""))
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Class {
    Void,
    Bool,
    Int,
    Float,
    Str,
    XValue,
    /// `*struct T` aggregate heap pointer (LLVM type `ptr`, distinct from
    /// string pointers by class; boxed as XValue tag 8 at dynamic seams).
    Ptr,
}

/// `*struct XValue` is the MIR list/map handle type (XValue by value),
/// not an aggregate heap pointer.
fn is_xvalue_ptr(context: &Context, inner: x_xir::TypeId) -> bool {
    matches!(
        context.types.get(inner),
        Some(Type::Struct { name, .. }) if context.resolve(*name) == Some("XValue")
    )
}

/// Declared type → class (module globals; mirrors `classify` on a type).
fn decl_class_of_type(context: &Context, ty: &Type) -> Class {
    match ty {
        Type::Unit => Class::Void,
        Type::Bool => Class::Bool,
        Type::Int(_) => Class::Int,
        Type::Float(_) => Class::Float,
        Type::Opaque(sym) if context.resolve(*sym) == Some("string") => Class::Str,
        Type::Opaque(_) => Class::XValue,
        Type::Pointer(inner)
            if matches!(context.types.get(*inner), Some(Type::Struct { .. }))
                && !is_xvalue_ptr(context, *inner) =>
        {
            Class::Ptr
        }
        _ => Class::XValue,
    }
}

/// Value class of a declared global's LLVM type string.
fn class_of_llvm_ty(ty: &str) -> Class {
    match ty {
        "void" => Class::Void,
        "i1" => Class::Bool,
        "double" | "float" => Class::Float,
        "ptr" => Class::Str,
        XVALUE_TY => Class::XValue,
        _ => Class::Int,
    }
}

fn classify(context: &Context, float_values: &HashSet<ValueId>, value: ValueId) -> Class {
    match type_of(context, value) {
        Some(Type::Unit) => Class::Void,
        Some(Type::Bool) => Class::Bool,
        Some(Type::Int(_)) => Class::Int,
        Some(Type::Float(_)) => Class::Float,
        Some(Type::Opaque(sym)) if context.resolve(sym) == Some("string") => Class::Str,
        Some(Type::Struct { .. }) => Class::XValue,
        Some(Type::Opaque(_)) => Class::XValue,
        // Only `*struct T` (T ≠ XValue) is a raw heap pointer; other pointers
        // keep the XValue fallback.
        Some(Type::Pointer(inner))
            if matches!(context.types.get(inner), Some(Type::Struct { .. }))
                && !is_xvalue_ptr(context, inner) =>
        {
            Class::Ptr
        }
        _ => {
            if float_values.contains(&value) {
                Class::Float
            } else {
                Class::XValue
            }
        }
    }
}

/// One `x.core.struct` field layout row (8-byte aligned offsets, matching
/// the Native emitter so layouts agree across backends).
#[derive(Clone, Debug)]
struct LlvmField {
    name: String,
    offset: i64,
    width: i64,
    ty: String,
    class: Class,
    xir_ty: Type,
}

/// Module struct declaration (`x.core.struct` op): heap-block layout for
/// `x.rc.alloc`/`set_field`/`field` and the generated `@__x_print_ptr`.
/// Declaration order in the module is the type-id index (tag-8 payload).
#[derive(Clone, Debug)]
struct LlvmStructDecl {
    name: String,
    fields: Vec<LlvmField>,
    variants: Vec<String>,
    size: i64,
}

fn attr_string_array(context: &Context, op: &Operation, key: &str) -> Vec<String> {
    match attr_value(context, op, key) {
        Some(AttrValue::StringArray(items)) => items.clone(),
        _ => Vec::new(),
    }
}

/// Field (LLVM type, class, width) for a declared XIR field type.
fn llvm_field_layout(
    context: &Context,
    ty: &Type,
    decls: &[LlvmStructDecl],
) -> (String, Class, i64) {
    match ty {
        Type::Unit => ("void".to_string(), Class::Void, 0),
        Type::Bool => ("i1".to_string(), Class::Bool, 8),
        Type::Int(_) => ("i64".to_string(), Class::Int, 8),
        Type::Float(_) => ("double".to_string(), Class::Float, 8),
        Type::Opaque(sym) if context.resolve(*sym) == Some("string") => {
            ("ptr".to_string(), Class::Str, 8)
        }
        Type::Opaque(_) => ("i64".to_string(), Class::Int, 8),
        Type::Pointer(inner)
            if matches!(context.types.get(*inner), Some(Type::Struct { .. }))
                && !is_xvalue_ptr(context, *inner) =>
        {
            ("ptr".to_string(), Class::Ptr, 8)
        }
        Type::Struct { name, .. } => {
            let resolved = context.resolve(*name).unwrap_or("");
            if resolved == "XValue" {
                (XVALUE_TY.to_string(), Class::XValue, 40)
            } else {
                let width = decls
                    .iter()
                    .find(|d| d.name == resolved)
                    .map(|d| d.size)
                    .unwrap_or(40);
                (XVALUE_TY.to_string(), Class::XValue, width)
            }
        }
        _ => ("i64".to_string(), Class::Int, 8),
    }
}

/// Parse one `x.core.struct` module op; nested sizes resolve from already
/// parsed declarations (module order), falling back to 40.
fn parse_struct_decl(
    context: &Context,
    op: &Operation,
    decls: &[LlvmStructDecl],
) -> Option<LlvmStructDecl> {
    let name = attr_symbol(context, op, "name")?.to_string();
    let field_names = attr_string_array(context, op, "field_names");
    // `fields` attribute is `Type(Tuple(field_tys))` (x-xir lower_struct).
    let field_type_ids = match attr_value(context, op, "fields") {
        Some(AttrValue::Type(tid)) => match context.types.get(*tid) {
            Some(Type::Tuple(ids)) => ids.clone(),
            _ => Vec::new(),
        },
        _ => Vec::new(),
    };
    let variants = attr_string_array(context, op, "variants");
    let mut fields = Vec::new();
    let mut offset: i64 = 0;
    for (i, &fid) in field_type_ids.iter().enumerate() {
        let xir_ty = context.types.get(fid).cloned().unwrap_or(Type::Unit);
        let (ty, class, width) = llvm_field_layout(context, &xir_ty, decls);
        offset = (offset + 7) & !7;
        fields.push(LlvmField {
            name: field_names.get(i).cloned().unwrap_or_default(),
            offset,
            width,
            ty,
            class,
            xir_ty,
        });
        offset += width;
    }
    let size = (offset + 7) & !7;
    Some(LlvmStructDecl {
        name,
        fields,
        variants,
        size,
    })
}

/// Declaration index for an XIR type (`struct T` / `*struct T` name match).
fn decl_index_of_type(context: &Context, ty: &Type, decls: &[LlvmStructDecl]) -> Option<usize> {
    let name = match ty {
        Type::Pointer(inner) => match context.types.get(*inner) {
            Some(Type::Struct { name, .. }) => context.resolve(*name)?,
            _ => return None,
        },
        Type::Struct { name, .. } => context.resolve(*name)?,
        _ => return None,
    };
    decls.iter().position(|d| d.name == name)
}

fn pp_fresh(counter: &mut usize) -> String {
    let name = format!("%pp{counter}");
    *counter += 1;
    name
}

/// Generates `@__x_print_ptr(ptr, i64)` — the tag-8 aggregate printer
/// (enum `T.V(payloads)` / class `T{f: v, ...}` shapes, mirroring the
/// interpreter/Native formats). Scalar fields are boxed and routed
/// through `@__x_print_value_inline`.
fn print_ptr_text(
    context: &Context,
    decls: &[LlvmStructDecl],
    strings: &mut Vec<(String, String)>,
    string_names: &mut HashMap<String, String>,
) -> String {
    let mut out =
        String::from("define private void @__x_print_ptr(ptr %base, i64 %tid) {\nentry:\n");
    out.push_str("  switch i64 %tid, label %ppdef [\n");
    for i in 0..decls.len() {
        out.push_str(&format!("    i64 {i}, label %ppa{i}\n"));
    }
    out.push_str("  ]\n");
    let mut counter = 0usize;
    // `printf("%s", s)` with a fresh result temp.
    let push_str = |out: &mut String, counter: &mut usize, s: &str| {
        let t = pp_fresh(counter);
        out.push_str(&format!(
            "  {t} = call i32 (ptr, ...) @printf(ptr @__x_fmt_s, ptr {s})\n"
        ));
    };
    // Field print snippet lines: load at offset, box by class, recurse.
    let print_field = |lines: &mut Vec<String>, field: &LlvmField, counter: &mut usize| {
        if field.class == Class::Void || field.width == 0 {
            let t = pp_fresh(counter);
            lines.push(format!(
                "  {t} = call i32 (ptr, ...) @printf(ptr @__x_fmt_s, ptr @__x_unit_str)"
            ));
            return;
        }
        let fp = pp_fresh(counter);
        let v = pp_fresh(counter);
        lines.push(format!(
            "  {fp} = getelementptr inbounds i8, ptr %base, i64 {}",
            field.offset
        ));
        lines.push(format!("  {v} = load {}, ptr {fp}", field.ty));
        let call_inline = |lines: &mut Vec<String>, value: &str| {
            lines.push(format!(
                "  call void @__x_print_value_inline({XVALUE_TY} {value})"
            ));
        };
        match field.class {
            Class::XValue => call_inline(lines, &v),
            Class::Int => {
                let b = pp_fresh(counter);
                lines.push(format!("  {b} = call {XVALUE_TY} @__x_from_int(i64 {v})"));
                call_inline(lines, &b);
            }
            Class::Float => {
                let b = pp_fresh(counter);
                lines.push(format!(
                    "  {b} = call {XVALUE_TY} @__x_from_float(double {v})"
                ));
                call_inline(lines, &b);
            }
            Class::Bool => {
                let b = pp_fresh(counter);
                lines.push(format!("  {b} = call {XVALUE_TY} @__x_from_bool(i1 {v})"));
                call_inline(lines, &b);
            }
            Class::Str => {
                let b = pp_fresh(counter);
                lines.push(format!("  {b} = call {XVALUE_TY} @__x_from_str(ptr {v})"));
                call_inline(lines, &b);
            }
            Class::Ptr => {
                let tid = decl_index_of_type(context, &field.xir_ty, decls).map_or(0, |i| i as i64);
                let b1 = pp_fresh(counter);
                let b2 = pp_fresh(counter);
                let b3 = pp_fresh(counter);
                lines.push(format!(
                    "  {b1} = insertvalue {XVALUE_TY} zeroinitializer, ptr {v}, 4"
                ));
                lines.push(format!(
                    "  {b2} = insertvalue {XVALUE_TY} {b1}, i64 {tid}, 1"
                ));
                lines.push(format!("  {b3} = insertvalue {XVALUE_TY} {b2}, i32 8, 0"));
                call_inline(lines, &b3);
            }
            Class::Void => unreachable!("void handled above"),
        }
    };
    let unknown = register_string(strings, string_names, "<ptr>");
    out.push_str("ppdef:\n");
    push_str(&mut out, &mut counter, &unknown);
    out.push_str("  ret void\n");
    let mut lines: Vec<String> = Vec::new();
    for (di, decl) in decls.iter().enumerate() {
        if decl.variants.is_empty() {
            // Class shape: `T{f1: v1, f2: v2}`.
            out.push_str(&format!("ppa{di}:\n"));
            let head = register_string(strings, string_names, &format!("{}{}", decl.name, "{"));
            push_str(&mut out, &mut counter, &head);
            for (j, field) in decl.fields.iter().enumerate() {
                if j > 0 {
                    push_str(&mut out, &mut counter, "@__x_comma_str");
                }
                let fname = register_string(strings, string_names, &format!("{}: ", field.name));
                push_str(&mut out, &mut counter, &fname);
                lines.clear();
                print_field(&mut lines, field, &mut counter);
                for line in &lines {
                    out.push_str(line);
                    out.push('\n');
                }
            }
            push_str(&mut out, &mut counter, "@__x_rbrace_str");
            out.push_str("  br label %ppdone\n");
        } else {
            // Enum shape: `T.V` / `T.V(p1, p2)`; payloads are fields[1..],
            // printed only when some payload is present (XValue payloads
            // with the unit tag count as absent — mirrors Native printer).
            out.push_str(&format!("ppa{di}:\n"));
            let head = register_string(strings, string_names, &format!("{}.", decl.name));
            push_str(&mut out, &mut counter, &head);
            let tagp = pp_fresh(&mut counter);
            let tag = pp_fresh(&mut counter);
            out.push_str(&format!(
                "  {tagp} = getelementptr inbounds i8, ptr %base, i64 0\n  {tag} = load i64, ptr {tagp}\n"
            ));
            out.push_str(&format!("  switch i64 {tag}, label %pp{di}vunk [\n"));
            for v in 0..decl.variants.len() {
                out.push_str(&format!("    i64 {v}, label %pp{di}v{v}\n"));
            }
            out.push_str("  ]\n");
            for (v, variant) in decl.variants.iter().enumerate() {
                let vname = register_string(strings, string_names, variant);
                out.push_str(&format!("pp{di}v{v}:\n"));
                push_str(&mut out, &mut counter, &vname);
                out.push_str(&format!("  br label %pp{di}join\n"));
            }
            let question = register_string(strings, string_names, "?");
            out.push_str(&format!("pp{di}vunk:\n"));
            push_str(&mut out, &mut counter, &question);
            out.push_str(&format!("  br label %pp{di}join\n"));
            out.push_str(&format!("pp{di}join:\n"));
            let payloads: Vec<&LlvmField> = decl.fields.iter().skip(1).collect();
            if payloads.is_empty() {
                out.push_str("  br label %ppdone\n");
                continue;
            }
            let any_scalar = payloads.iter().any(|f| f.class != Class::XValue);
            if any_scalar {
                out.push_str(&format!("  br label %pp{di}args\n"));
            } else {
                // All payloads XValue: present iff some payload tag != unit(4).
                let mut prev: Option<String> = None;
                for field in &payloads {
                    let fp = pp_fresh(&mut counter);
                    let fv = pp_fresh(&mut counter);
                    let ft = pp_fresh(&mut counter);
                    let ne = pp_fresh(&mut counter);
                    out.push_str(&format!(
                        "  {fp} = getelementptr inbounds i8, ptr %base, i64 {}\n  {fv} = load {XVALUE_TY}, ptr {fp}\n  {ft} = extractvalue {XVALUE_TY} {fv}, 0\n  {ne} = icmp ne i32 {ft}, 4\n",
                        field.offset
                    ));
                    prev = Some(match prev {
                        None => ne,
                        Some(p) => {
                            let joined = pp_fresh(&mut counter);
                            out.push_str(&format!("  {joined} = or i1 {p}, {ne}\n"));
                            joined
                        }
                    });
                }
                out.push_str(&format!(
                    "  br i1 {}, label %pp{di}args, label %ppdone\n",
                    prev.unwrap_or_else(|| "false".to_string())
                ));
            }
            let paren = register_string(strings, string_names, "(");
            out.push_str(&format!("pp{di}args:\n"));
            push_str(&mut out, &mut counter, &paren);
            out.push_str(&format!("  br label %pp{di}p1\n"));
            // Payload chain: a `started` phi threads through the blocks;
            // XValue payloads with the unit tag skip (started unchanged).
            let mut incoming: Vec<(String, String)> =
                vec![("false".to_string(), format!("pp{di}args"))];
            for (j, field) in payloads.iter().enumerate() {
                let idx = j + 1;
                let st = pp_fresh(&mut counter);
                let phi_parts: Vec<String> = incoming
                    .iter()
                    .map(|(v, l)| format!("[ {v}, %{l} ]"))
                    .collect();
                out.push_str(&format!(
                    "pp{di}p{idx}:\n  {st} = phi i1 {}\n",
                    phi_parts.join(", ")
                ));
                let is_xv = field.class == Class::XValue;
                if is_xv {
                    let fp = pp_fresh(&mut counter);
                    let fv = pp_fresh(&mut counter);
                    let ft = pp_fresh(&mut counter);
                    let isunit = pp_fresh(&mut counter);
                    out.push_str(&format!(
                        "  {fp} = getelementptr inbounds i8, ptr %base, i64 {}\n  {fv} = load {XVALUE_TY}, ptr {fp}\n  {ft} = extractvalue {XVALUE_TY} {fv}, 0\n  {isunit} = icmp eq i32 {ft}, 4\n",
                        field.offset
                    ));
                    out.push_str(&format!(
                        "  br i1 {isunit}, label %pp{di}s{idx}, label %pp{di}pr{idx}\npp{di}pr{idx}:\n"
                    ));
                }
                let needsep = pp_fresh(&mut counter);
                out.push_str(&format!("  {needsep} = icmp ne i1 {st}, false\n"));
                out.push_str(&format!(
                    "  br i1 {needsep}, label %pp{di}sep{idx}, label %pp{di}print{idx}\npp{di}sep{idx}:\n"
                ));
                push_str(&mut out, &mut counter, "@__x_comma_str");
                out.push_str(&format!(
                    "  br label %pp{di}print{idx}\npp{di}print{idx}:\n"
                ));
                lines.clear();
                print_field(&mut lines, field, &mut counter);
                for line in &lines {
                    out.push_str(line);
                    out.push('\n');
                }
                let next = if idx < payloads.len() {
                    format!("pp{di}p{}", idx + 1)
                } else {
                    format!("pp{di}close")
                };
                out.push_str(&format!("  br label %{next}\n"));
                let mut next_incoming = vec![("true".to_string(), format!("pp{di}print{idx}"))];
                if is_xv {
                    out.push_str(&format!("pp{di}s{idx}:\n  br label %{next}\n"));
                    next_incoming.push((st, format!("pp{di}s{idx}")));
                }
                incoming = next_incoming;
            }
            out.push_str(&format!("pp{di}close:\n"));
            let rparen = register_string(strings, string_names, ")");
            push_str(&mut out, &mut counter, &rparen);
            out.push_str("  br label %ppdone\n");
        }
    }
    out.push_str("ppdone:\n  ret void\n}\n");
    out
}
fn slot_name(slot: ValueId) -> String {
    format!("%s{}", slot.raw())
}

fn value_name(value: ValueId) -> String {
    format!("%v{}", value.raw())
}

// ─── Relooper-tree emission ─────────────────────────────────────────────
// When `reloop_region` proves the CFG structured, emit direct
// branches: rotated loops (header ops before the check block, bottom
// re-evaluation branching back to it), `continue` = edge assignments +
// header ops + branch to check, `break` = branch to the exit block.
// Shapes the walker cannot express return `None`; the caller restores
// the line/temp/label snapshots and falls back to dispatch for the
// whole function — never approximated.

#[derive(Clone, Copy, PartialEq, Eq)]
enum TreeEdgeControl {
    /// Continue in the same basic block.
    Fallthrough,
    /// Re-run loop header ops, then branch to the check block.
    ContinueHeader { depth: usize },
    /// Branch out of the labelled loop to its exit block.
    BreakLoop { depth: usize },
}

struct TreeLoopInfo {
    header: BlockId,
    exit: BlockId,
    check_label: String,
    exit_label: String,
}

/// How a node sequence ends: the current block is still open (no
/// terminator emitted), or every path already terminated it.
#[derive(Clone, Copy, PartialEq, Eq)]
enum TreeEnd {
    Fallthrough,
    Terminated,
}

/// Classify an edge target against the enclosing loops (innermost last).
/// `None` means the dispatch fallback is required.
fn tree_edge_control(
    target: BlockId,
    loops: &[TreeLoopInfo],
    branch_nonempty: bool,
) -> Option<TreeEdgeControl> {
    let innermost = loops.len().saturating_sub(1);
    for (depth, info) in loops.iter().enumerate() {
        let is_header = target == info.header;
        let is_exit = target == info.exit;
        if is_header || is_exit {
            if depth != innermost || branch_nonempty {
                return None;
            }
            return Some(if is_header {
                TreeEdgeControl::ContinueHeader { depth }
            } else {
                TreeEdgeControl::BreakLoop { depth }
            });
        }
    }
    Some(TreeEdgeControl::Fallthrough)
}

impl<'c> FnEmitter<'c> {
    fn emit_tree_block_ops(&mut self, blocks: &[Block], block: BlockId) -> Result<()> {
        for op in &blocks[block.index()].ops {
            self.emit_op(op)?;
        }
        Ok(())
    }

    /// Edge assignments with parallel phi semantics: every RHS is loaded
    /// (and adapted) before any store lands.
    fn emit_tree_assignments(&mut self, edge: &Edge) {
        let mut stores: Vec<(String, String, String)> = Vec::new();
        for assignment in &edge.assignments {
            let slot_ty = self.ty(assignment.slot);
            if slot_ty == "void" {
                continue;
            }
            let (name, ty) = self.load(assignment.value);
            let tid = self.tid_of_value(assignment.value);
            let name = self.convert(
                name,
                &ty,
                self.eff_class(assignment.value),
                &slot_ty,
                self.eff_class(assignment.slot),
                tid,
            );
            stores.push((slot_ty, name, slot_name(assignment.slot)));
        }
        for (slot_ty, name, slot) in stores {
            self.lines
                .push(format!("  store {slot_ty} {name}, ptr {slot}"));
        }
    }

    /// Edge assignments plus loop control; `None` = dispatch fallback.
    /// Fallthrough leaves the current block open (no terminator).
    fn emit_tree_edge(
        &mut self,
        blocks: &[Block],
        loops: &[TreeLoopInfo],
        edge: &Edge,
        branch_nonempty: bool,
    ) -> Result<Option<TreeEdgeControl>> {
        let Some(control) = tree_edge_control(edge.target, loops, branch_nonempty) else {
            return Ok(None);
        };
        self.emit_tree_assignments(edge);
        match control {
            TreeEdgeControl::Fallthrough => {}
            TreeEdgeControl::BreakLoop { depth } => {
                let label = loops[depth].exit_label.clone();
                self.lines.push(format!("  br label %{label}"));
            }
            TreeEdgeControl::ContinueHeader { depth } => {
                let header = loops[depth].header;
                let check = loops[depth].check_label.clone();
                self.emit_tree_block_ops(blocks, header)?;
                self.lines.push(format!("  br label %{check}"));
            }
        }
        Ok(Some(control))
    }

    fn emit_tree_define(&mut self, label: &str) {
        self.lines.push(format!("{label}:"));
    }

    fn emit_tree_nodes(
        &mut self,
        blocks: &[Block],
        nodes: &[Reloop],
        loops: &mut Vec<TreeLoopInfo>,
    ) -> Result<Option<TreeEnd>> {
        for node in nodes {
            let node_end = match node {
                Reloop::Step { block, edge } => {
                    self.emit_tree_block_ops(blocks, *block)?;
                    match self.emit_tree_edge(blocks, loops, edge, false)? {
                        Some(TreeEdgeControl::Fallthrough) => TreeEnd::Fallthrough,
                        Some(_) => TreeEnd::Terminated,
                        None => return Ok(None),
                    }
                }
                Reloop::If {
                    block,
                    condition,
                    then_edge,
                    then_branch,
                    else_edge,
                    else_branch,
                } => {
                    self.emit_tree_block_ops(blocks, *block)?;
                    let (name, _) = self.load(*condition);
                    let then_label = self.next_label("then");
                    let else_label = self.next_label("else");
                    let merge_label = self.next_label("merge");
                    self.lines.push(format!(
                        "  br i1 {name}, label %{then_label}, label %{else_label}"
                    ));
                    self.emit_tree_define(&then_label);
                    let then_control = match self.emit_tree_edge(
                        blocks,
                        loops,
                        then_edge,
                        !then_branch.is_empty(),
                    )? {
                        Some(c) => c,
                        None => return Ok(None),
                    };
                    let then_end = match self.emit_tree_nodes(blocks, then_branch, loops)? {
                        Some(end) => end,
                        None => return Ok(None),
                    };
                    let then_fall = then_control == TreeEdgeControl::Fallthrough
                        && then_end == TreeEnd::Fallthrough;
                    if then_fall {
                        self.lines.push(format!("  br label %{merge_label}"));
                    }
                    self.emit_tree_define(&else_label);
                    let else_control = match self.emit_tree_edge(
                        blocks,
                        loops,
                        else_edge,
                        !else_branch.is_empty(),
                    )? {
                        Some(c) => c,
                        None => return Ok(None),
                    };
                    let else_end = match self.emit_tree_nodes(blocks, else_branch, loops)? {
                        Some(end) => end,
                        None => return Ok(None),
                    };
                    let else_fall = else_control == TreeEdgeControl::Fallthrough
                        && else_end == TreeEnd::Fallthrough;
                    if else_fall {
                        self.lines.push(format!("  br label %{merge_label}"));
                    }
                    if then_fall || else_fall {
                        self.emit_tree_define(&merge_label);
                        TreeEnd::Fallthrough
                    } else {
                        TreeEnd::Terminated
                    }
                }
                Reloop::Loop {
                    header,
                    condition,
                    body_edge,
                    body,
                    exit_edge,
                } => {
                    let head_label = self.next_label("head");
                    let check_label = self.next_label("check");
                    let body_label = self.next_label("body");
                    let exit_label = self.next_label("exit");
                    self.lines.push(format!("  br label %{head_label}"));
                    self.emit_tree_define(&head_label);
                    self.emit_tree_block_ops(blocks, *header)?;
                    self.lines.push(format!("  br label %{check_label}"));
                    self.emit_tree_define(&check_label);
                    let (name, _) = self.load(*condition);
                    self.lines.push(format!(
                        "  br i1 {name}, label %{body_label}, label %{exit_label}"
                    ));
                    self.emit_tree_define(&body_label);
                    self.emit_tree_assignments(body_edge);
                    loops.push(TreeLoopInfo {
                        header: *header,
                        exit: exit_edge.target,
                        check_label: check_label.clone(),
                        exit_label: exit_label.clone(),
                    });
                    let body_result = self.emit_tree_nodes(blocks, body, loops);
                    loops.pop();
                    let body_end = match body_result? {
                        Some(end) => end,
                        None => return Ok(None),
                    };
                    if body_end == TreeEnd::Fallthrough {
                        // Rotated loop: re-evaluate the header at the
                        // bottom and branch back to the check block.
                        self.emit_tree_block_ops(blocks, *header)?;
                        self.lines.push(format!("  br label %{check_label}"));
                    }
                    self.emit_tree_define(&exit_label);
                    match self.emit_tree_edge(blocks, loops, exit_edge, false)? {
                        Some(TreeEdgeControl::Fallthrough) => TreeEnd::Fallthrough,
                        Some(_) => TreeEnd::Terminated,
                        None => return Ok(None),
                    }
                }
                Reloop::Switch {
                    block,
                    value,
                    cases,
                    default,
                } => {
                    self.emit_tree_block_ops(blocks, *block)?;
                    let (name, ty) = self.load(*value);
                    let merge_label = self.next_label("swmerge");
                    let default_label = self.next_label("swdef");
                    let mut case_labels: Vec<(i64, String)> = Vec::new();
                    for (label, _, _) in cases {
                        let case_label = self.next_label("case");
                        case_labels.push((*label, case_label));
                    }
                    self.lines
                        .push(format!("  switch {ty} {name}, label %{default_label} ["));
                    for (label, case_label) in &case_labels {
                        self.lines
                            .push(format!("    {ty} {label}, label %{case_label}"));
                    }
                    self.lines.push("  ]".to_string());
                    let mut arms: Vec<(String, &Edge, &Vec<Reloop>)> = case_labels
                        .iter()
                        .zip(cases.iter())
                        .map(|((_, case_label), (_, edge, branch))| {
                            (case_label.clone(), edge, branch)
                        })
                        .collect();
                    arms.push((default_label.clone(), &default.0, &default.1));
                    let mut any_fall = false;
                    for (label, edge, branch) in &arms {
                        self.emit_tree_define(label);
                        let control =
                            match self.emit_tree_edge(blocks, loops, edge, !branch.is_empty())? {
                                Some(c) => c,
                                None => return Ok(None),
                            };
                        let branch_end = match self.emit_tree_nodes(blocks, branch, loops)? {
                            Some(end) => end,
                            None => return Ok(None),
                        };
                        if control == TreeEdgeControl::Fallthrough
                            && branch_end == TreeEnd::Fallthrough
                        {
                            any_fall = true;
                            self.lines.push(format!("  br label %{merge_label}"));
                        }
                    }
                    if any_fall {
                        self.emit_tree_define(&merge_label);
                        TreeEnd::Fallthrough
                    } else {
                        TreeEnd::Terminated
                    }
                }
                Reloop::Return { block, value } => {
                    self.emit_tree_block_ops(blocks, *block)?;
                    match value {
                        Some(v) if self.return_type != "void" => {
                            let (name, ty) = self.load(*v);
                            let ret_ty = self.return_type.clone();
                            let name = self.adapt(name, &ty, &ret_ty);
                            self.lines.push(format!("  ret {ret_ty} {name}"));
                        }
                        _ => self.lines.push("  ret void".to_string()),
                    }
                    TreeEnd::Terminated
                }
                Reloop::Unreachable { block } => {
                    self.emit_tree_block_ops(blocks, *block)?;
                    self.lines
                        .push("  call void @__x_fail(ptr @__x_unreach_msg)".to_string());
                    self.lines.push("  unreachable".to_string());
                    TreeEnd::Terminated
                }
            };
            if node_end == TreeEnd::Terminated {
                // Remaining nodes are unreachable in this sequence.
                return Ok(Some(TreeEnd::Terminated));
            }
        }
        Ok(Some(TreeEnd::Fallthrough))
    }
}

struct FnEmitter<'c> {
    context: &'c Context,
    defined: &'c HashSet<String>,
    signatures: &'c HashMap<String, (Vec<(String, Class)>, String)>,
    strings: &'c mut Vec<(String, String)>,
    string_names: &'c mut HashMap<String, String>,
    /// Module globals: name -> declared LLVM type.
    globals: &'c HashMap<String, String>,
    /// Module globals: name -> declared class (effective type source).
    global_classes: &'c HashMap<String, Class>,
    /// Module globals: name -> declared XIR type (layout fallback source).
    global_decl_tys: &'c HashMap<String, Type>,
    /// Module struct declarations (heap-block layout; order = type id).
    structs: &'c [LlvmStructDecl],
    /// Fallback declared type for globals missing from the table.
    unknown_type: Type,
    /// In-function global references:
    /// value -> (`@g_<name>`, declared LLVM type, declared class, declared XIR type).
    global_refs: HashMap<ValueId, (String, String, Class, Type)>,
    arg_slots: HashMap<ValueId, String>,
    float_values: HashSet<ValueId>,
    lines: Vec<String>,
    temp: usize,
    label: usize,
    return_type: String,
}

impl<'c> FnEmitter<'c> {
    #[allow(clippy::too_many_arguments)]
    fn new(
        context: &'c Context,
        defined: &'c HashSet<String>,
        signatures: &'c HashMap<String, (Vec<(String, Class)>, String)>,
        strings: &'c mut Vec<(String, String)>,
        string_names: &'c mut HashMap<String, String>,
        globals: &'c HashMap<String, String>,
        global_classes: &'c HashMap<String, Class>,
        global_decl_tys: &'c HashMap<String, Type>,
        structs: &'c [LlvmStructDecl],
        unknown_type: Type,
    ) -> Self {
        Self {
            context,
            defined,
            signatures,
            strings,
            string_names,
            globals,
            global_classes,
            global_decl_tys,
            structs,
            unknown_type,
            global_refs: HashMap::new(),
            arg_slots: HashMap::new(),
            float_values: HashSet::new(),
            lines: Vec::new(),
            temp: 0,
            label: 0,
            return_type: "void".to_string(),
        }
    }

    fn next_temp(&mut self) -> String {
        let name = format!("%t{}", self.temp);
        self.temp += 1;
        name
    }

    fn next_label(&mut self, prefix: &str) -> String {
        let name = format!("{prefix}{}", self.label);
        self.label += 1;
        name
    }

    /// Effective LLVM type: a global reference's declared type wins over
    /// its opaque-global XIR type.
    fn ty(&self, value: ValueId) -> String {
        match self.global_refs.get(&value) {
            Some((_, decl_ty, _, _)) => decl_ty.clone(),
            None => llvm_type(self.context, value),
        }
    }

    /// Storage place: global references live in `@g_<name>`; everything
    /// else in its alloca slot.
    fn place(&self, value: ValueId) -> String {
        match self.global_refs.get(&value) {
            Some((name, _, _, _)) => name.clone(),
            None => self
                .arg_slots
                .get(&value)
                .cloned()
                .unwrap_or_else(|| value_name(value)),
        }
    }

    /// Effective class: global references by declared class, else `classify`.
    fn eff_class(&self, value: ValueId) -> Class {
        match self.global_refs.get(&value) {
            Some((_, _, class, _)) => *class,
            None => classify(self.context, &self.float_values, value),
        }
    }

    /// Declaration index for a base value: value type first, falling back
    /// to the declared type of a global reference (its own XIR type is
    /// opaque-global). `None` for non-aggregates.
    fn base_decl_index(&self, base: ValueId) -> Option<usize> {
        if let Some(ty) = type_of(self.context, base) {
            if let Some(idx) = decl_index_of_type(self.context, &ty, self.structs) {
                return Some(idx);
            }
        }
        match self.global_refs.get(&base) {
            Some((_, _, _, decl_ty)) => decl_index_of_type(self.context, decl_ty, self.structs),
            None => None,
        }
    }

    /// Aggregate declaration for a base value (alloc/set_field/field base).
    fn base_decl(&self, base: ValueId) -> Result<(usize, LlvmStructDecl)> {
        let idx = self
            .base_decl_index(base)
            .ok_or_else(|| EmitError::UnsupportedOp("field access on non-aggregate".to_string()))?;
        Ok((idx, self.structs[idx].clone()))
    }

    /// Declared type id of a pointer value (tag-8 int payload; 0 if unknown).
    fn tid_of_value(&self, value: ValueId) -> i64 {
        self.base_decl_index(value).map_or(0, |i| i as i64)
    }

    /// Boxes a heap pointer as a tag-8 `%XValue`.
    fn box_ptr(&mut self, name: &str, tid: i64) -> String {
        let t1 = self.next_temp();
        let t2 = self.next_temp();
        let t3 = self.next_temp();
        self.lines.push(format!(
            "  {t1} = insertvalue {XVALUE_TY} zeroinitializer, ptr {name}, 4"
        ));
        self.lines.push(format!(
            "  {t2} = insertvalue {XVALUE_TY} {t1}, i64 {tid}, 1"
        ));
        self.lines
            .push(format!("  {t3} = insertvalue {XVALUE_TY} {t2}, i32 8, 0"));
        t3
    }

    /// Extracts the heap pointer from a tag-8 `%XValue`.
    fn unbox_ptr(&mut self, name: &str) -> String {
        let t = self.next_temp();
        self.lines
            .push(format!("  {t} = extractvalue {XVALUE_TY} {name}, 4"));
        t
    }

    /// Class-aware conversion at aggregate seams: XValue→Ptr unboxes,
    /// Ptr→XValue boxes (tag 8); everything else delegates to `adapt`.
    fn convert(
        &mut self,
        name: String,
        from_ty: &str,
        from_class: Class,
        to_ty: &str,
        to_class: Class,
        ptr_tid: i64,
    ) -> String {
        if from_ty == to_ty {
            return name;
        }
        if to_class == Class::Ptr && from_class == Class::XValue {
            return self.unbox_ptr(&name);
        }
        if to_class == Class::XValue && from_class == Class::Ptr {
            return self.box_ptr(&name, ptr_tid);
        }
        self.adapt(name, from_ty, to_ty)
    }

    /// Loads an aggregate base and yields its raw heap pointer
    /// (unboxing first when the base is held as a tag-8 XValue).
    fn base_ptr_of(&mut self, base: ValueId) -> Result<String> {
        let (name, ty) = self.load(base);
        if ty == XVALUE_TY {
            Ok(self.unbox_ptr(&name))
        } else {
            Ok(name)
        }
    }

    /// Loads `value` into a fresh temp; returns (temp name, llvm type).
    fn load(&mut self, value: ValueId) -> (String, String) {
        let ty = self.ty(value);
        if ty == "void" {
            // Unit values have no slot (see alloca skip in emit_function);
            // they carry no data, so loads are a no-op zeroinitializer.
            return ("zeroinitializer".to_string(), ty);
        }
        let temp = self.next_temp();
        self.lines
            .push(format!("  {temp} = load {ty}, ptr {}", self.place(value)));
        (temp, ty)
    }

    fn store(&mut self, value: ValueId, ty: &str, name: &str) {
        if ty == "void" {
            return;
        }
        self.lines
            .push(format!("  store {ty} {name}, ptr {}", self.place(value)));
    }

    fn string_global(&mut self, text: &str) -> String {
        register_string(self.strings, self.string_names, text)
    }

    fn emit_function(
        &mut self,
        name: &str,
        blocks: &[Block],
        flow: &StructuredFlow,
    ) -> Result<String> {
        let name_refs = collect_global_refs(self.context, blocks, self.globals);
        self.global_refs = name_refs
            .iter()
            .map(|(&value, name)| {
                let decl_ty = self
                    .globals
                    .get(name)
                    .cloned()
                    .unwrap_or_else(|| XVALUE_TY.to_string());
                let class = self
                    .global_classes
                    .get(name)
                    .copied()
                    .unwrap_or(Class::XValue);
                let decl_type = self
                    .global_decl_tys
                    .get(name)
                    .cloned()
                    .unwrap_or_else(|| self.unknown_type.clone());
                (value, (global_var_name(name), decl_ty, class, decl_type))
            })
            .collect();
        self.return_type = fn_return_type(self.context, blocks, &name_refs, self.globals);
        let mut slot_arg: HashMap<ValueId, ValueId> = HashMap::new();
        for (block, state) in blocks.iter().zip(flow.states.iter()) {
            for (&arg, slot) in block.args.iter().zip(state.args.iter()) {
                self.arg_slots.insert(arg, slot_name(*slot));
                slot_arg.insert(*slot, arg);
            }
        }
        self.float_values = compute_float_values(self.context, blocks, flow, &slot_arg);

        let params: Vec<String> = (0..flow.params.len())
            .map(|index| format!("{} %a{index}", self.ty(flow.params[index])))
            .collect();
        let mut out = String::new();
        out.push_str(&format!(
            "define private {} @{}({}) {{\n",
            self.return_type,
            fn_name(name),
            params.join(", ")
        ));
        out.push_str("entry:\n");
        // Allocas for slots, results and state; zero-init everything.
        let mut allocas: Vec<(String, String)> = Vec::new();
        for slot in flow.states.iter().flat_map(|state| state.args.iter()) {
            allocas.push((slot_name(*slot), self.ty(*slot)));
        }
        for block in blocks {
            for op in &block.ops {
                for result in &op.results {
                    allocas.push((value_name(*result), self.ty(*result)));
                }
            }
        }
        allocas.sort();
        allocas.dedup();
        for (var, ty) in &allocas {
            if ty == "void" {
                continue;
            }
            out.push_str(&format!("  {var} = alloca {ty}\n"));
            out.push_str(&format!("  store {ty} zeroinitializer, ptr {var}\n"));
        }
        out.push_str("  %state = alloca i32\n");
        out.push_str("  store i32 0, ptr %state\n");
        for (index, slot) in flow.params.iter().enumerate() {
            let ty = self.ty(*slot);
            if ty != "void" {
                out.push_str(&format!(
                    "  store {ty} %a{index}, ptr {}\n",
                    slot_name(*slot)
                ));
            }
        }
        // Prefer the relooper tree when the CFG shape is provable;
        // snapshot lines/counters and restore for the dispatch fallback.
        self.lines.clear();
        let (temp_snap, label_snap) = (self.temp, self.label);
        let mut tree_ok = false;
        if let Some(tree) = reloop_region(flow) {
            let mut loops: Vec<TreeLoopInfo> = Vec::new();
            match self.emit_tree_nodes(blocks, &tree, &mut loops)? {
                Some(end) => {
                    if end == TreeEnd::Fallthrough {
                        self.lines.push("  unreachable".to_string());
                    }
                    tree_ok = true;
                }
                None => {
                    self.lines.clear();
                    self.temp = temp_snap;
                    self.label = label_snap;
                }
            }
        }
        if tree_ok {
            for line in &self.lines {
                out.push_str(line);
                out.push('\n');
            }
            out.push_str("}\n");
            return Ok(out);
        }

        out.push_str("  br label %dispatch\n");
        out.push_str("dispatch:\n");
        out.push_str("  %st = load i32, ptr %state\n");
        out.push_str("  switch i32 %st, label %dispatch [\n");
        for index in 0..flow.states.len() {
            out.push_str(&format!("    i32 {index}, label %bb{index}\n"));
        }
        out.push_str("  ]\n");

        for (index, state) in flow.states.iter().enumerate() {
            out.push_str(&format!("bb{index}:\n"));
            self.lines.clear();
            for op in &blocks[index].ops {
                self.emit_op(op)?;
            }
            self.emit_transition(state)?;
            for line in &self.lines {
                out.push_str(line);
                out.push('\n');
            }
        }
        out.push_str("}\n");
        Ok(out)
    }

    fn emit_edge(&mut self, edge: &Edge) {
        for assignment in &edge.assignments {
            let slot_ty = self.ty(assignment.slot);
            if slot_ty == "void" {
                continue;
            }
            let (name, ty) = self.load(assignment.value);
            let tid = self.tid_of_value(assignment.value);
            let name = self.convert(
                name,
                &ty,
                self.eff_class(assignment.value),
                &slot_ty,
                self.eff_class(assignment.slot),
                tid,
            );
            self.lines.push(
                format!(
                    "  store {slot_ty} {name}, ptr {}\n",
                    slot_name(assignment.slot)
                )
                .trim_end()
                .to_string(),
            );
        }
    }

    fn goto_dispatch(&mut self, target: usize) {
        self.lines.push(format!("  store i32 {target}, ptr %state"));
        self.lines.push("  br label %dispatch".to_string());
    }

    fn emit_transition(&mut self, state: &x_xir::StructuredState) -> Result<()> {
        match &state.transition {
            Transition::Goto(edge) => {
                self.emit_edge(edge);
                self.goto_dispatch(edge.target.index());
            }
            Transition::CondBranch {
                condition,
                then_edge,
                else_edge,
            } => {
                let (name, _) = self.load(*condition);
                let then_label = self.next_label("then");
                let else_label = self.next_label("else");
                self.lines.push(format!(
                    "  br i1 {name}, label %{then_label}, label %{else_label}"
                ));
                self.lines.push(format!("{then_label}:"));
                self.emit_edge(then_edge);
                self.goto_dispatch(then_edge.target.index());
                self.lines.push(format!("{else_label}:"));
                self.emit_edge(else_edge);
                self.goto_dispatch(else_edge.target.index());
            }
            Transition::Switch {
                value,
                cases,
                default,
            } => {
                let (name, ty) = self.load(*value);
                let default_label = self.next_label("sdef");
                let mut case_labels: Vec<(i64, String)> = Vec::new();
                let mut blocks: Vec<(String, &Edge)> = Vec::new();
                for (label, edge) in cases {
                    let case_label = self.next_label("case");
                    case_labels.push((*label, case_label.clone()));
                    blocks.push((case_label, edge));
                }
                blocks.push((default_label.clone(), default));
                self.lines
                    .push(format!("  switch {ty} {name}, label %{default_label} ["));
                for (label, case_label) in &case_labels {
                    self.lines
                        .push(format!("    {ty} {label}, label %{case_label}"));
                }
                self.lines.push("  ]".to_string());
                for (label, edge) in blocks {
                    self.lines.push(format!("{label}:"));
                    self.emit_edge(edge);
                    self.goto_dispatch(edge.target.index());
                }
            }
            Transition::Return { value } => match value {
                Some(v) if self.return_type != "void" => {
                    let (name, ty) = self.load(*v);
                    let from_class = self.eff_class(*v);
                    let to_class = if self.return_type == "ptr" {
                        if from_class == Class::Ptr {
                            Class::Ptr
                        } else {
                            Class::Str
                        }
                    } else {
                        class_of_llvm_ty(&self.return_type)
                    };
                    let tid = self.tid_of_value(*v);
                    let ret_ty = self.return_type.clone();
                    let name = self.convert(name, &ty, from_class, &ret_ty, to_class, tid);
                    self.lines
                        .push(format!("  ret {} {name}", self.return_type));
                }
                _ => self.lines.push("  ret void".to_string()),
            },
            Transition::Unreachable => {
                self.lines
                    .push("  call void @__x_fail(ptr @__x_unreach_msg)".to_string());
                self.lines.push("  unreachable".to_string());
            }
        }
        Ok(())
    }

    /// Converts a computed value between LLVM types at boundaries.
    fn adapt(&mut self, name: String, from: &str, to: &str) -> String {
        if from == to {
            return name;
        }
        let temp = self.next_temp();
        let emit = |lines: &mut Vec<String>, instr: String| lines.push(instr);
        if to == XVALUE_TY {
            let helper = match from {
                "i64" => Some(("__x_from_int", "i64")),
                "double" => Some(("__x_from_float", "double")),
                "i1" => Some(("__x_from_bool", "i1")),
                "ptr" => Some(("__x_from_str", "ptr")),
                _ => None,
            };
            if let Some((helper, param_ty)) = helper {
                self.lines.push(format!(
                    "  {temp} = call {XVALUE_TY} @{helper}({param_ty} {name})"
                ));
                return temp;
            }
            if is_int_ty(from) {
                let widened = self.adapt(name, from, "i64");
                self.lines.push(format!(
                    "  {temp} = call {XVALUE_TY} @__x_from_int(i64 {widened})"
                ));
                return temp;
            }
            return name;
        }
        if from == XVALUE_TY {
            let helper = match to {
                "double" | "float" => Some("__x_as_float"),
                "i1" => Some("__x_as_bool"),
                "ptr" => Some("__x_as_str"),
                _ => None,
            };
            if let Some(helper) = helper {
                let ret = match to {
                    "double" => "double",
                    "float" => "float",
                    "i1" => "i1",
                    _ => "ptr",
                };
                self.lines.push(format!(
                    "  {temp} = call {ret} @{helper}({XVALUE_TY} {name})"
                ));
                if to == "float" {
                    let out = self.next_temp();
                    self.lines
                        .push(format!("  {out} = fptrunc double {temp} to float"));
                    return out;
                }
                return temp;
            }
            let as_int = self.next_temp();
            self.lines.push(format!(
                "  {as_int} = call i64 @__x_as_int({XVALUE_TY} {name})"
            ));
            if to == "i64" {
                return as_int;
            }
            return self.adapt(as_int, "i64", to);
        }
        if is_int_ty(to) && is_int_ty(from) {
            let op = if from == "i1" || to_width(to) > to_width(from) {
                if from.starts_with('u') {
                    "zext"
                } else {
                    "sext"
                }
            } else {
                "trunc"
            };
            emit(
                &mut self.lines,
                format!("  {temp} = {op} {from} {name} to {to}"),
            );
            return temp;
        }
        if to == "double" && is_int_ty(from) {
            self.lines
                .push(format!("  {temp} = sitofp {from} {name} to double"));
            return temp;
        }
        if is_int_ty(to) && from == "double" {
            self.lines
                .push(format!("  {temp} = fptosi double {name} to {to}"));
            return temp;
        }
        if from == "double" && to == "float" {
            self.lines
                .push(format!("  {temp} = fptrunc double {name} to float"));
            return temp;
        }
        if from == "float" && to == "double" {
            self.lines
                .push(format!("  {temp} = fpext float {name} to double"));
            return temp;
        }
        name
    }

    fn float_operand(&mut self, value: ValueId) -> (String, String) {
        let (name, ty) = self.load(value);
        if ty == "double" || ty == "float" {
            (name, ty)
        } else if ty == XVALUE_TY {
            let adapted = self.adapt(name, &ty, "double");
            (adapted, "double".to_string())
        } else if is_int_ty(&ty) {
            let temp = self.next_temp();
            self.lines
                .push(format!("  {temp} = sitofp {ty} {name} to double"));
            (temp, "double".to_string())
        } else {
            (name, ty)
        }
    }

    fn emit_op(&mut self, op: &Operation) -> Result<()> {
        let dialect = self.context.resolve(op.name.dialect).unwrap_or("");
        let name = self.context.resolve(op.name.op).unwrap_or("");
        if dialect == "x.mir" && name == "drop" {
            return Ok(());
        }
        // `x.mir.dup`: Perceus copy — plain value copy (list/map handles
        // alias, matching the executor/TS/Native emitters).
        if dialect == "x.mir" && name == "dup" {
            let value = operand_at(op, 0)?;
            let (loaded, ty) = self.load(value);
            if let Some(result) = op.results.first() {
                let rty = self.ty(*result);
                let tid = self.tid_of_value(value);
                let adapted = self.convert(
                    loaded,
                    &ty,
                    self.eff_class(value),
                    &rty,
                    self.eff_class(*result),
                    tid,
                );
                self.store(*result, &rty, &adapted);
            }
            return Ok(());
        }
        // `x.rc.alloc`: heap aggregate block (see `emit_alloc`).
        if dialect == "x.rc" && name == "alloc" {
            return self.emit_alloc(op);
        }
        // Legalized `x.target.<arch>.<intrinsic>` ops reuse intrinsic arms.
        let is_target = dialect == DIALECT_TARGET;
        let name = if is_target {
            name.rsplit('.').next().unwrap_or(name)
        } else {
            name
        };
        if !is_target && dialect != DIALECT_CORE {
            return Err(EmitError::UnsupportedOp(format!("{dialect}.{name}")));
        }
        match name {
            "const" => self.emit_const(op),
            "assign" => {
                let value = operand_at(op, 0)?;
                let (loaded, ty) = self.load(value);
                if let Some(result) = op.results.first() {
                    let rty = self.ty(*result);
                    let tid = self.tid_of_value(value);
                    let adapted = self.convert(
                        loaded,
                        &ty,
                        self.eff_class(value),
                        &rty,
                        self.eff_class(*result),
                        tid,
                    );
                    self.store(*result, &rty, &adapted);
                }
                Ok(())
            }
            // Global references need no instruction: loads/stores are
            // redirected to `@g_<name>` by `place`/`ty`.
            "global" => {
                let result =
                    op.results
                        .first()
                        .copied()
                        .ok_or_else(|| EmitError::OperandCount {
                            op: "x.core.global".to_string(),
                            expected: 1,
                        })?;
                if self.global_refs.contains_key(&result) {
                    Ok(())
                } else {
                    Err(EmitError::UnsupportedOp(
                        "x.core.global (undeclared global)".to_string(),
                    ))
                }
            }
            "store" => {
                let reference = operand_at(op, 0)?;
                let value = operand_at(op, 1)?;
                let Some((_, decl_ty, decl_class, _)) = self.global_refs.get(&reference).cloned()
                else {
                    return Err(EmitError::UnsupportedOp(
                        "x.core.store (non-global target)".to_string(),
                    ));
                };
                let (loaded, ty) = self.load(value);
                let tid = self.tid_of_value(value);
                let adapted = self.convert(
                    loaded,
                    &ty,
                    self.eff_class(value),
                    &decl_ty,
                    decl_class,
                    tid,
                );
                self.store(reference, &decl_ty, &adapted);
                Ok(())
            }
            "set_field" => self.emit_set_field(op),
            "field" => self.emit_field(op),
            "add" | "sub" | "mul" | "div" | "rem" => self.emit_arith(op, name),
            "bitand" | "bitor" | "xor" => {
                let a = self.load(operand_at(op, 0)?);
                let b = self.load(operand_at(op, 1)?);
                let operator = match name {
                    "bitand" => "and",
                    "bitor" => "or",
                    _ => "xor",
                };
                let temp = self.next_temp();
                self.lines
                    .push(format!("  {temp} = {operator} {} {}, {}", a.1, a.0, b.0));
                self.store_result(op, &temp, &a.1);
                Ok(())
            }
            "shl" | "shr" => {
                let a = self.load(operand_at(op, 0)?);
                let b = self.load(operand_at(op, 1)?);
                let masked = self.next_temp();
                self.lines.push(format!("  {masked} = and i64 {}, 63", b.0));
                let adjusted = if b.1 == "i64" {
                    masked
                } else {
                    self.adapt(masked, "i64", &b.1)
                };
                let operator = if name == "shl" { "shl" } else { "ashr" };
                let temp = self.next_temp();
                self.lines.push(format!(
                    "  {temp} = {operator} {} {}, {}",
                    a.1, a.0, adjusted
                ));
                self.store_result(op, &temp, &a.1);
                Ok(())
            }
            "and" | "or" => {
                let a = self.load(operand_at(op, 0)?);
                let b = self.load(operand_at(op, 1)?);
                let operator = if name == "and" { "and" } else { "or" };
                let temp = self.next_temp();
                self.lines
                    .push(format!("  {temp} = {operator} i1 {}, {}", a.0, b.0));
                self.store_result(op, &temp, "i1");
                Ok(())
            }
            "cmp" => self.emit_cmp(op),
            "neg" => {
                let (loaded, ty) = self.load(operand_at(op, 0)?);
                let temp = self.next_temp();
                if ty == "double" || ty == "float" {
                    self.lines.push(format!("  {temp} = fneg {ty} {loaded}"));
                } else {
                    self.lines.push(format!("  {temp} = sub {ty} 0, {loaded}"));
                }
                self.store_result(op, &temp, &ty);
                Ok(())
            }
            "not" => {
                let (loaded, ty) = self.load(operand_at(op, 0)?);
                let temp = self.next_temp();
                self.lines.push(format!(
                    "  {temp} = xor {ty} {loaded}, {}",
                    if ty == "i1" { "true" } else { "-1" }
                ));
                self.store_result(op, &temp, &ty);
                Ok(())
            }
            "bitnot" => {
                let (loaded, ty) = self.load(operand_at(op, 0)?);
                let temp = self.next_temp();
                self.lines.push(format!("  {temp} = xor {ty} {loaded}, -1"));
                self.store_result(op, &temp, &ty);
                Ok(())
            }
            "cast" | "trunc8" | "trunc16" | "trunc32" => {
                // `trunc*` is the selected form of cast (legalize::select_target_casts);
                // it keeps the `to` attribute, so this body applies as-is.
                if name != "cast" && !is_target {
                    return Err(EmitError::UnsupportedOp(format!("x.core.{name}")));
                }
                let to_type = match attr_value(self.context, op, "to") {
                    Some(AttrValue::Type(type_id)) => self.context.types.get(*type_id).cloned(),
                    _ => None,
                }
                .ok_or_else(|| EmitError::UnsupportedOp("x.core.cast (missing to)".to_string()))?;
                let to_ty = llvm_type_of(self.context, &to_type);
                if to_ty == "void" {
                    return Ok(());
                }
                let operand = operand_at(op, 0)?;
                let (loaded, ty) = self.load(operand);
                let tid = self.tid_of_value(operand);
                let adapted = self.convert(
                    loaded,
                    &ty,
                    self.eff_class(operand),
                    &to_ty,
                    decl_class_of_type(self.context, &to_type),
                    tid,
                );
                if let Some(result) = op.results.first() {
                    self.store(*result, &to_ty, &adapted);
                }
                Ok(())
            }
            "sqrt" | "floor" | "ceil" | "fabs" | "pow" | "abs" if is_target => {
                self.emit_intrinsic(op, name)
            }
            "call" => self.emit_call(op),
            other => Err(EmitError::UnsupportedOp(format!("x.core.{other}"))),
        }
    }

    /// `x.rc.alloc {type, size}`: zeroed heap block via `@__x_alloc`
    /// (malloc + memset + type-id head word); layout from the module
    /// declaration table (the `size` attribute does not match it).
    fn emit_alloc(&mut self, op: &Operation) -> Result<()> {
        let Some(result) = op.results.first().copied() else {
            return Ok(());
        };
        if self.ty(result) == "void" {
            return Ok(());
        }
        let (tid, size) = match attr_value(self.context, op, "type") {
            Some(AttrValue::Type(type_id)) => self
                .context
                .types
                .get(*type_id)
                .and_then(|ty| decl_index_of_type(self.context, ty, self.structs))
                .map_or((0, 8), |i| (i as i64, self.structs[i].size.max(8))),
            _ => (0, 8),
        };
        let temp = self.next_temp();
        self.lines.push(format!(
            "  {temp} = call ptr @__x_alloc(i64 {size}, i64 {tid})"
        ));
        self.store_result(op, &temp, "ptr");
        Ok(())
    }

    /// `x.core.set_field base value {field}`: typed store into the
    /// heap block at the declared offset (value converted to the
    /// field class — XValue↔Ptr seams box/unbox).
    fn emit_set_field(&mut self, op: &Operation) -> Result<()> {
        let base = operand_at(op, 0)?;
        let value = operand_at(op, 1)?;
        let fname = attr_symbol(self.context, op, "field")
            .ok_or_else(|| {
                EmitError::UnsupportedOp("x.core.set_field (missing field)".to_string())
            })?
            .to_string();
        let (_, decl) = self.base_decl(base)?;
        let field = decl
            .fields
            .iter()
            .find(|f| f.name == fname)
            .cloned()
            .ok_or_else(|| {
                EmitError::UnsupportedOp(format!("x.core.set_field (unknown field {fname})"))
            })?;
        if field.class == Class::Void || field.width == 0 {
            return Ok(());
        }
        let (loaded, ty) = self.load(value);
        let ftid =
            decl_index_of_type(self.context, &field.xir_ty, self.structs).map_or(0, |i| i as i64);
        let converted = self.convert(
            loaded,
            &ty,
            self.eff_class(value),
            &field.ty,
            field.class,
            ftid,
        );
        let bp = self.base_ptr_of(base)?;
        let fp = self.next_temp();
        self.lines.push(format!(
            "  {fp} = getelementptr inbounds i8, ptr {bp}, i64 {}",
            field.offset
        ));
        self.lines
            .push(format!("  store {} {converted}, ptr {fp}", field.ty));
        Ok(())
    }

    /// `x.core.field base {field}`: typed load from the heap block,
    /// converted to the result class.
    fn emit_field(&mut self, op: &Operation) -> Result<()> {
        let base = operand_at(op, 0)?;
        let Some(result) = op.results.first().copied() else {
            return Ok(());
        };
        let fname = attr_symbol(self.context, op, "field")
            .ok_or_else(|| EmitError::UnsupportedOp("x.core.field (missing field)".to_string()))?
            .to_string();
        let (_, decl) = self.base_decl(base)?;
        let field = decl
            .fields
            .iter()
            .find(|f| f.name == fname)
            .cloned()
            .ok_or_else(|| {
                EmitError::UnsupportedOp(format!("x.core.field (unknown field {fname})"))
            })?;
        let rty = self.ty(result);
        if rty == "void" {
            return Ok(());
        }
        if field.class == Class::Void || field.width == 0 {
            let expr = if rty == XVALUE_TY {
                format!(
                    "{{ i32 4, i64 0, double {}, i1 false, ptr null }}",
                    float_literal(0.0)
                )
            } else {
                "zeroinitializer".to_string()
            };
            self.lines
                .push(format!("  store {rty} {expr}, ptr {}", value_name(result)));
            return Ok(());
        }
        let bp = self.base_ptr_of(base)?;
        let fp = self.next_temp();
        let loaded = self.next_temp();
        self.lines.push(format!(
            "  {fp} = getelementptr inbounds i8, ptr {bp}, i64 {}",
            field.offset
        ));
        self.lines
            .push(format!("  {loaded} = load {}, ptr {fp}", field.ty));
        let ftid =
            decl_index_of_type(self.context, &field.xir_ty, self.structs).map_or(0, |i| i as i64);
        let converted = self.convert(
            loaded,
            &field.ty,
            field.class,
            &rty,
            self.eff_class(result),
            ftid,
        );
        self.store_result(op, &converted, &rty);
        Ok(())
    }

    fn store_result(&mut self, op: &Operation, name: &str, from_ty: &str) {
        if let Some(result) = op.results.first() {
            let to_ty = self.ty(*result);
            if to_ty == "void" {
                return;
            }
            // XValue→Ptr unboxes; the reverse (Ptr→XValue) is handled at the
            // producing op (x_from_ptr/cast) where the declaration is known.
            let adapted = if from_ty == XVALUE_TY && self.eff_class(*result) == Class::Ptr {
                self.unbox_ptr(name)
            } else {
                self.adapt(name.to_string(), from_ty, &to_ty)
            };
            self.lines.push(format!(
                "  store {to_ty} {adapted}, ptr {}",
                value_name(*result)
            ));
        }
    }

    fn emit_const(&mut self, op: &Operation) -> Result<()> {
        let Some(result) = op.results.first().copied() else {
            return Ok(());
        };
        let ty = self.ty(result);
        // XValue-typed slots must hold a boxed aggregate constant — a raw
        // scalar store would produce invalid IR and misread payloads
        // (mirrors the Native emitter's const boxing).
        let boxed = ty == XVALUE_TY;
        let zero = float_literal(0.0);
        let expr: String = match attr_value(self.context, op, "value") {
            Some(AttrValue::Integer(number)) => {
                if boxed {
                    format!("{{ i32 0, i64 {number}, double {zero}, i1 false, ptr null }}")
                } else {
                    number.to_string()
                }
            }
            Some(AttrValue::Bool(flag)) => {
                if boxed {
                    format!("{{ i32 2, i64 0, double {zero}, i1 {flag}, ptr null }}")
                } else {
                    flag.to_string()
                }
            }
            Some(AttrValue::Float(number)) => {
                if boxed {
                    format!(
                        "{{ i32 1, i64 0, double {}, i1 false, ptr null }}",
                        float_literal(*number)
                    )
                } else {
                    float_literal(*number)
                }
            }
            Some(AttrValue::String(text)) => {
                let sname = self.string_global(text);
                if boxed {
                    format!("{{ i32 3, i64 0, double {zero}, i1 false, ptr {sname} }}")
                } else {
                    sname
                }
            }
            Some(AttrValue::Unit) => {
                if boxed {
                    format!("{{ i32 4, i64 0, double {zero}, i1 false, ptr null }}")
                } else {
                    return Ok(());
                }
            }
            _ => {
                return Err(EmitError::UnsupportedOp(
                    "x.core.const (unsupported value)".to_string(),
                ));
            }
        };
        if ty != "void" {
            self.lines
                .push(format!("  store {ty} {expr}, ptr {}", value_name(result)));
        }
        Ok(())
    }

    fn emit_arith(&mut self, op: &Operation, name: &str) -> Result<()> {
        let left_v = operand_at(op, 0)?;
        let right_v = operand_at(op, 1)?;
        let float_op =
            self.eff_class(left_v) == Class::Float || self.eff_class(right_v) == Class::Float;
        if float_op {
            let (a, _) = self.float_operand(left_v);
            let (b, _) = self.float_operand(right_v);
            let operator = match name {
                "add" => "fadd",
                "sub" => "fsub",
                "mul" => "fmul",
                "div" => "fdiv",
                _ => "frem",
            };
            let temp = self.next_temp();
            self.lines
                .push(format!("  {temp} = {operator} double {a}, {b}"));
            self.store_result(op, &temp, "double");
            return Ok(());
        }
        let (a, a_ty) = self.load(left_v);
        let (b, b_ty) = self.load(right_v);
        // Unannotated (opaque/XValue) operands — e.g. lifted closure params —
        // must be unboxed to i64 before integer arithmetic; the op's result
        // type is integral here (float ops took the branch above).
        let (a, a_ty) = if a_ty == XVALUE_TY {
            (self.adapt(a.clone(), &a_ty, "i64"), "i64".to_string())
        } else {
            (a, a_ty)
        };
        // Integer types should agree after lowering; adapt the right side.
        let b_name = if a_ty == b_ty {
            b.clone()
        } else {
            self.adapt(b.clone(), &b_ty, &a_ty)
        };
        if name == "div" || name == "rem" {
            let zero_check = self.next_temp();
            let fail_label = self.next_label("divzero");
            let ok_label = self.next_label("divok");
            let msg = if name == "div" {
                "@__x_div0_msg"
            } else {
                "@__x_mod0_msg"
            };
            self.lines
                .push(format!("  {zero_check} = icmp eq {a_ty} {b_name}, 0"));
            self.lines.push(format!(
                "  br i1 {zero_check}, label %{fail_label}, label %{ok_label}"
            ));
            self.lines.push(format!("{fail_label}:"));
            self.lines.push(format!("  call void @__x_fail(ptr {msg})"));
            self.lines.push("  unreachable".to_string());
            self.lines.push(format!("{ok_label}:"));
        }
        let operator = match name {
            "add" => "add",
            "sub" => "sub",
            "mul" => "mul",
            "div" => "sdiv",
            _ => "srem",
        };
        let temp = self.next_temp();
        self.lines
            .push(format!("  {temp} = {operator} {a_ty} {a}, {b_name}"));
        self.store_result(op, &temp, &a_ty);
        Ok(())
    }

    fn emit_cmp(&mut self, op: &Operation) -> Result<()> {
        let left_v = operand_at(op, 0)?;
        let right_v = operand_at(op, 1)?;
        let predicate = attr_symbol(self.context, op, "predicate").unwrap_or("eq");
        if !matches!(predicate, "eq" | "ne" | "lt" | "le" | "gt" | "ge") {
            return Err(EmitError::UnsupportedOp(format!("x.core.cmp {predicate}")));
        }
        let (a, a_ty) = self.load(left_v);
        let (b, b_ty) = self.load(right_v);
        let _ = b_ty;
        let temp = self.next_temp();
        if self.ty(left_v) == "ptr" && self.ty(right_v) == "ptr" {
            let cmp = self.next_temp();
            self.lines
                .push(format!("  {cmp} = call i32 @strcmp(ptr {a}, ptr {b})"));
            let operator = match predicate {
                "eq" => "eq",
                "ne" => "ne",
                "lt" => "slt",
                "le" => "sle",
                "gt" => "sgt",
                _ => "sge",
            };
            self.lines
                .push(format!("  {temp} = icmp {operator} i32 {cmp}, 0"));
        } else if self.ty(left_v) == XVALUE_TY && self.ty(right_v) == XVALUE_TY {
            let cmp = self.next_temp();
            self.lines.push(format!(
                "  {cmp} = call i32 @__x_value_cmp({XVALUE_TY} {a}, {XVALUE_TY} {b})"
            ));
            let operator = match predicate {
                "eq" => "eq",
                "ne" => "ne",
                "lt" => "slt",
                "le" => "sle",
                "gt" => "sgt",
                _ => "sge",
            };
            self.lines
                .push(format!("  {temp} = icmp {operator} i32 {cmp}, 0"));
        } else if self.eff_class(left_v) == Class::Float || self.eff_class(right_v) == Class::Float
        {
            let fa = self.adapt(a.clone(), &a_ty, "double");
            let fb = self.adapt(b.clone(), &b_ty, "double");
            let operator = match predicate {
                "eq" => "oeq",
                "ne" => "one",
                "lt" => "olt",
                "le" => "ole",
                "gt" => "ogt",
                _ => "oge",
            };
            self.lines
                .push(format!("  {temp} = fcmp {operator} double {fa}, {fb}"));
        } else if (a_ty == "ptr") != (b_ty == "ptr") && (a_ty == XVALUE_TY || b_ty == XVALUE_TY) {
            // Dynamic (XValue) vs static string: unbox to ptr, strcmp.
            let pa = if a_ty == "ptr" {
                a
            } else {
                self.adapt(a.clone(), &a_ty, "ptr")
            };
            let pb = if b_ty == "ptr" {
                b
            } else {
                self.adapt(b.clone(), &b_ty, "ptr")
            };
            let cmp = self.next_temp();
            self.lines
                .push(format!("  {cmp} = call i32 @strcmp(ptr {pa}, ptr {pb})"));
            let operator = match predicate {
                "eq" => "eq",
                "ne" => "ne",
                "lt" => "slt",
                "le" => "sle",
                "gt" => "sgt",
                _ => "sge",
            };
            self.lines
                .push(format!("  {temp} = icmp {operator} i32 {cmp}, 0"));
        } else if a_ty == XVALUE_TY || b_ty == XVALUE_TY {
            // Mixed dynamic/static comparison: unbox both sides to i64.
            let ia = self.adapt(a.clone(), &a_ty, "i64");
            let ib = self.adapt(b.clone(), &b_ty, "i64");
            let operator = match predicate {
                "eq" => "eq",
                "ne" => "ne",
                "lt" => "slt",
                "le" => "sle",
                "gt" => "sgt",
                _ => "sge",
            };
            self.lines
                .push(format!("  {temp} = icmp {operator} i64 {ia}, {ib}"));
        } else {
            let operator = match predicate {
                "eq" => "eq",
                "ne" => "ne",
                "lt" => "slt",
                "le" => "sle",
                "gt" => "sgt",
                _ => "sge",
            };
            self.lines
                .push(format!("  {temp} = icmp {operator} {a_ty} {a}, {b}"));
        }
        self.store_result(op, &temp, "i1");
        Ok(())
    }

    fn emit_intrinsic(&mut self, op: &Operation, name: &str) -> Result<()> {
        let temp = self.next_temp();
        match name {
            "pow" => {
                let (a, _) = self.float_operand(operand_at(op, 0)?);
                let (b, _) = self.float_operand(operand_at(op, 1)?);
                self.lines.push(format!(
                    "  {temp} = call double @llvm.pow.f64(double {a}, double {b})"
                ));
                self.store_result(op, &temp, "double");
            }
            "abs" => {
                let (loaded, ty) = self.load(operand_at(op, 0)?);
                if ty == "double" || ty == "float" {
                    let adapted = self.adapt(loaded, &ty, "double");
                    self.lines.push(format!(
                        "  {temp} = call double @llvm.fabs.f64(double {adapted})"
                    ));
                    self.store_result(op, &temp, "double");
                } else {
                    let adapted = self.adapt(loaded, &ty, "i64");
                    self.lines
                        .push(format!("  {temp} = call i64 @__x_abs_i64(i64 {adapted})"));
                    self.store_result(op, &temp, "i64");
                }
            }
            _ => {
                let (loaded, _) = self.float_operand(operand_at(op, 0)?);
                let intrinsic = match name {
                    "sqrt" => "@llvm.sqrt.f64",
                    "floor" => "@llvm.floor.f64",
                    "ceil" => "@llvm.ceil.f64",
                    _ => "@llvm.fabs.f64",
                };
                self.lines.push(format!(
                    "  {temp} = call double {intrinsic}(double {loaded})"
                ));
                self.store_result(op, &temp, "double");
            }
        }
        Ok(())
    }

    /// 间接调用（闭包）：首操作数是 `__Closure…` 值，堆块头字 = 声明序
    /// type_id。switch 头字分发到同名提升函数，实参 = `[闭包基址,
    /// 捕获字段…, 显式实参…]`；结果经 alloca 槽位 stores 汇合。
    fn emit_indirect_call(&mut self, op: &Operation) -> Result<()> {
        let (callee, explicit) = op.operands.split_first().ok_or(EmitError::OperandCount {
            op: "x.core.call (indirect)".to_string(),
            expected: 1,
        })?;
        let callee = *callee;
        let base = self.base_ptr_of(callee)?;
        let head = self.next_temp();
        self.lines.push(format!("  {head} = load i64, ptr {base}"));
        let mut explicit_loaded: Vec<(ValueId, String, String)> = Vec::new();
        for &v in explicit {
            let (name, ty) = self.load(v);
            explicit_loaded.push((v, name, ty));
        }
        let merge = self.next_label("closure_merge");
        let fail = self.next_label("closure_fail");
        let mut arms: Vec<(usize, LlvmStructDecl, Vec<(String, Class)>, String)> = Vec::new();
        for (tid, decl) in self.structs.iter().enumerate() {
            if !decl.name.starts_with("__Closure") {
                continue;
            }
            if let Some((params, ret)) = self.signatures.get(&decl.name) {
                arms.push((tid, decl.clone(), params.clone(), ret.clone()));
            }
        }
        if arms.is_empty() {
            return Err(EmitError::UnsupportedCallee("indirect call".to_string()));
        }
        let arm_labels: Vec<String> = arms
            .iter()
            .map(|_| self.next_label("closure_arm"))
            .collect();
        let mut switch_text = format!("  switch i64 {head}, label %{fail} [\n");
        for ((tid, _, _, _), label) in arms.iter().zip(arm_labels.iter()) {
            switch_text.push_str(&format!("    i64 {tid}, label %{label}\n"));
        }
        switch_text.push_str("  ]");
        self.lines.push(switch_text);
        for (index, (tid, decl, params, ret)) in arms.iter().enumerate() {
            self.lines.push(format!("{}:", arm_labels[index]));
            let mut arg_strs: Vec<String> = Vec::new();
            if let Some((param_ty, param_class)) = params.first() {
                let converted = self.convert(
                    base.clone(),
                    "ptr",
                    Class::Ptr,
                    param_ty,
                    *param_class,
                    *tid as i64,
                );
                arg_strs.push(format!("{param_ty} {converted}"));
            }
            let ncaps = decl.fields.len().saturating_sub(1);
            for i in 0..ncaps {
                let field = &decl.fields[i + 1];
                let (param_ty, param_class) = params
                    .get(1 + i)
                    .cloned()
                    .unwrap_or_else(|| (field.ty.clone(), field.class));
                if field.width == 0 || field.class == Class::Void {
                    let zero = if param_ty == XVALUE_TY {
                        "{ i32 4, i64 0, double 0.0, i1 false, ptr null }".to_string()
                    } else {
                        "zeroinitializer".to_string()
                    };
                    arg_strs.push(format!("{param_ty} {zero}"));
                    continue;
                }
                let gep = self.next_temp();
                self.lines.push(format!(
                    "  {gep} = getelementptr inbounds i8, ptr {base}, i64 {}",
                    field.offset
                ));
                let loaded = self.next_temp();
                self.lines
                    .push(format!("  {loaded} = load {}, ptr {gep}", field.ty));
                let ftid = decl_index_of_type(self.context, &field.xir_ty, self.structs)
                    .map_or(0, |d| d as i64);
                let converted =
                    self.convert(loaded, &field.ty, field.class, &param_ty, param_class, ftid);
                arg_strs.push(format!("{param_ty} {converted}"));
            }
            for (j, (value, name, ty)) in explicit_loaded.iter().enumerate() {
                let (param_ty, param_class) = params
                    .get(1 + ncaps + j)
                    .cloned()
                    .unwrap_or_else(|| (ty.clone(), self.eff_class(*value)));
                let converted = self.convert(
                    name.clone(),
                    ty,
                    self.eff_class(*value),
                    &param_ty,
                    param_class,
                    self.tid_of_value(*value),
                );
                arg_strs.push(format!("{param_ty} {converted}"));
            }
            if ret == "void" {
                self.lines.push(format!(
                    "  call void @{}({})",
                    fn_name(&decl.name),
                    arg_strs.join(", ")
                ));
            } else {
                let temp = self.next_temp();
                self.lines.push(format!(
                    "  {temp} = call {ret} @{}({})",
                    fn_name(&decl.name),
                    arg_strs.join(", ")
                ));
                self.store_result(op, &temp, ret);
            }
            self.lines.push(format!("  br label %{merge}"));
        }
        self.lines.push(format!("{fail}:"));
        self.lines
            .push("  call void @__x_fail(ptr @__x_oom_msg)".to_string());
        self.lines.push("  unreachable".to_string());
        self.lines.push(format!("{merge}:"));
        Ok(())
    }

    fn emit_call(&mut self, op: &Operation) -> Result<()> {
        let Some(callee) = attr_symbol(self.context, op, "callee") else {
            return self.emit_indirect_call(op);
        };
        let callee = callee.to_string();
        let first_v = op.operands.first().copied();
        let load_first = |emitter: &mut Self| -> Option<(String, String)> {
            first_v.map(|value| emitter.load(value))
        };
        match callee.as_str() {
            // Aggregate pointer → dynamic XValue (tag 8); already-boxed
            // XValue operands pass through unchanged.
            "x_from_ptr" | "x_from_ptr_owned" => {
                let value = operand_at(op, 0)?;
                let (name, ty) = self.load(value);
                if self.eff_class(value) == Class::XValue || ty == XVALUE_TY {
                    self.store_result(op, &name, &ty);
                } else {
                    let tid = self.tid_of_value(value);
                    let boxed = self.box_ptr(&name, tid);
                    self.store_result(op, &boxed, XVALUE_TY);
                }
                Ok(())
            }
            "x_as_ptr" => {
                let value = operand_at(op, 0)?;
                let (name, ty) = self.load(value);
                if self.eff_class(value) == Class::XValue || ty == XVALUE_TY {
                    let p = self.unbox_ptr(&name);
                    self.store_result(op, &p, "ptr");
                } else {
                    self.store_result(op, &name, &ty);
                }
                Ok(())
            }
            "x_from_int" | "x_from_float" | "x_from_double" | "x_from_bool" | "x_from_str" => {
                let Some((name, ty)) = load_first(self) else {
                    return Ok(());
                };
                if ty == XVALUE_TY {
                    self.store_result(op, &name, &ty);
                    return Ok(());
                }
                let helper = match callee.as_str() {
                    "x_from_int" => "__x_from_int",
                    "x_from_float" | "x_from_double" => "__x_from_float",
                    "x_from_bool" => "__x_from_bool",
                    _ => "__x_from_str",
                };
                let param_ty = match helper {
                    "__x_from_int" => "i64",
                    "__x_from_float" => "double",
                    "__x_from_bool" => "i1",
                    _ => "ptr",
                };
                let adapted = self.adapt(name, &ty, param_ty);
                let temp = self.next_temp();
                self.lines.push(format!(
                    "  {temp} = call {XVALUE_TY} @{helper}({param_ty} {adapted})"
                ));
                self.store_result(op, &temp, XVALUE_TY);
                Ok(())
            }
            "x_from_char" => {
                let value = operand_at(op, 0)?;
                let (name, ty) = self.load(value);
                let widened = self.adapt(name, &ty, "i64");
                let temp = self.next_temp();
                self.lines.push(format!(
                    "  {temp} = call {XVALUE_TY} @__x_from_char(i64 {widened})"
                ));
                self.store_result(op, &temp, XVALUE_TY);
                Ok(())
            }
            "x_print" | "puts" => {
                let Some((name, ty)) = load_first(self) else {
                    return Ok(());
                };
                let temp = self.next_temp();
                match self.eff_class(first_v.unwrap_or(ValueId::new(0))) {
                    Class::XValue => {
                        self.lines
                            .push(format!("  call void @__x_print_value({XVALUE_TY} {name})"));
                    }
                    Class::Float => {
                        let adapted = self.adapt(name, &ty, "double");
                        self.lines
                            .push(format!("  call void @__x_print_float(double {adapted})"));
                    }
                    Class::Int => {
                        let adapted = self.adapt(name, &ty, "i64");
                        self.lines
                            .push(format!("  call void @__x_print_int(i64 {adapted})"));
                    }
                    Class::Bool => {
                        self.lines
                            .push(format!("  call void @__x_print_bool(i1 {name})"));
                    }
                    Class::Str => {
                        self.lines
                            .push(format!("  call void @__x_print_str(ptr {name})"));
                    }
                    Class::Ptr => {
                        let tid = self.tid_of_value(first_v.unwrap_or(ValueId::new(0)));
                        let boxed = self.box_ptr(&name, tid);
                        self.lines
                            .push(format!("  call void @__x_print_value({XVALUE_TY} {boxed})"));
                    }
                    Class::Void => {
                        self.lines
                            .push(format!("  {temp} = call i32 @puts(ptr @__x_unit_str)"));
                    }
                }
                let _ = temp;
                Ok(())
            }
            "x_str_concat" => {
                let a_v = operand_at(op, 0)?;
                let b_v = operand_at(op, 1)?;
                let (a, a_ty) = self.load(a_v);
                let a_ptr = self.adapt(a, &a_ty, "ptr");
                let (b, b_ty) = self.load(b_v);
                let b_ptr = self.adapt(b, &b_ty, "ptr");
                let temp = self.next_temp();
                self.lines.push(format!(
                    "  {temp} = call ptr @__x_str_concat(ptr {a_ptr}, ptr {b_ptr})"
                ));
                self.store_result(op, &temp, "ptr");
                Ok(())
            }
            "strlen" => {
                let value = operand_at(op, 0)?;
                let (name, ty) = self.load(value);
                let ptr_name = self.adapt(name, &ty, "ptr");
                let temp = self.next_temp();
                self.lines
                    .push(format!("  {temp} = call i64 @strlen(ptr {ptr_name})"));
                self.store_result(op, &temp, "i64");
                Ok(())
            }
            "sqrt" | "floor" | "ceil" | "fabs" => {
                let (name, _) = self.float_operand(operand_at(op, 0)?);
                let intrinsic = match callee.as_str() {
                    "sqrt" => "@llvm.sqrt.f64",
                    "floor" => "@llvm.floor.f64",
                    "ceil" => "@llvm.ceil.f64",
                    _ => "@llvm.fabs.f64",
                };
                let temp = self.next_temp();
                self.lines
                    .push(format!("  {temp} = call double {intrinsic}(double {name})"));
                self.store_result(op, &temp, "double");
                Ok(())
            }
            "pow" => {
                let (a, _) = self.float_operand(operand_at(op, 0)?);
                let (b, _) = self.float_operand(operand_at(op, 1)?);
                let temp = self.next_temp();
                self.lines.push(format!(
                    "  {temp} = call double @llvm.pow.f64(double {a}, double {b})"
                ));
                self.store_result(op, &temp, "double");
                Ok(())
            }
            "abs" => {
                let (name, ty) = self.load(operand_at(op, 0)?);
                let temp = self.next_temp();
                if ty == "double" || ty == "float" {
                    let adapted = self.adapt(name, &ty, "double");
                    self.lines.push(format!(
                        "  {temp} = call double @llvm.fabs.f64(double {adapted})"
                    ));
                    self.store_result(op, &temp, "double");
                } else {
                    let adapted = self.adapt(name, &ty, "i64");
                    self.lines
                        .push(format!("  {temp} = call i64 @__x_abs_i64(i64 {adapted})"));
                    self.store_result(op, &temp, "i64");
                }
                Ok(())
            }
            "x_substring" => {
                let s_v = operand_at(op, 0)?;
                let (s, s_ty) = self.load(s_v);
                let s_ptr = self.adapt(s, &s_ty, "ptr");
                let (start, start_ty) = self.load(operand_at(op, 1)?);
                let start_i = self.adapt(start, &start_ty, "i64");
                let (end, end_ty) = self.load(operand_at(op, 2)?);
                let end_i = self.adapt(end, &end_ty, "i64");
                let temp = self.next_temp();
                self.lines.push(format!(
                    "  {temp} = call ptr @__x_substring(ptr {s_ptr}, i64 {start_i}, i64 {end_i})"
                ));
                self.store_result(op, &temp, "ptr");
                Ok(())
            }
            // Dynamic collections / conversions: runtime helpers in the
            // preamble (list/map headers in `%XList`/`%XMap`).
            "x_list_new" | "x_list_new_kind" => {
                let temp = self.next_temp();
                self.lines
                    .push(format!("  {temp} = call {XVALUE_TY} @__x_list_new()"));
                self.store_result(op, &temp, XVALUE_TY);
                Ok(())
            }
            "x_list_push" | "x_list_push_int" | "x_list_push_double" | "x_list_push_str" => {
                let (list, list_ty) = self.load(operand_at(op, 0)?);
                let list_xv = self.adapt(list, &list_ty, XVALUE_TY);
                let (item, item_ty) = self.load(operand_at(op, 1)?);
                let item_xv = self.adapt(item, &item_ty, XVALUE_TY);
                self.lines.push(format!(
                    "  call void @__x_list_push({XVALUE_TY} {list_xv}, {XVALUE_TY} {item_xv})"
                ));
                Ok(())
            }
            "x_list_len" | "x_map_len" => {
                let (name, ty) = self.load(operand_at(op, 0)?);
                let xv = self.adapt(name, &ty, XVALUE_TY);
                let temp = self.next_temp();
                self.lines.push(format!(
                    "  {temp} = call i64 @__x_list_len({XVALUE_TY} {xv})"
                ));
                self.store_result(op, &temp, "i64");
                Ok(())
            }
            "x_list_get" => {
                let (list, list_ty) = self.load(operand_at(op, 0)?);
                let list_xv = self.adapt(list, &list_ty, XVALUE_TY);
                let (idx, idx_ty) = self.load(operand_at(op, 1)?);
                let idx_i = self.adapt(idx, &idx_ty, "i64");
                let temp = self.next_temp();
                self.lines.push(format!(
                    "  {temp} = call {XVALUE_TY} @__x_list_get({XVALUE_TY} {list_xv}, i64 {idx_i})"
                ));
                self.store_result(op, &temp, XVALUE_TY);
                Ok(())
            }
            "__index__" => {
                let container = operand_at(op, 0)?;
                let key = operand_at(op, 1)?;
                let temp = self.next_temp();
                if self.eff_class(container) == Class::Str {
                    let (cname, cty) = self.load(container);
                    let cptr = self.adapt(cname, &cty, "ptr");
                    let (kname, kty) = self.load(key);
                    let ki = self.adapt(kname, &kty, "i64");
                    self.lines.push(format!(
                        "  {temp} = call {XVALUE_TY} @__x_index_str(ptr {cptr}, i64 {ki})"
                    ));
                } else {
                    let (cname, cty) = self.load(container);
                    let cxv = self.adapt(cname, &cty, XVALUE_TY);
                    let (kname, kty) = self.load(key);
                    let kxv = self.adapt(kname, &kty, XVALUE_TY);
                    self.lines.push(format!(
                        "  {temp} = call {XVALUE_TY} @__x_index({XVALUE_TY} {cxv}, {XVALUE_TY} {kxv})"
                    ));
                }
                self.store_result(op, &temp, XVALUE_TY);
                Ok(())
            }
            "x_map_new" => {
                let temp = self.next_temp();
                self.lines
                    .push(format!("  {temp} = call {XVALUE_TY} @__x_map_new()"));
                self.store_result(op, &temp, XVALUE_TY);
                Ok(())
            }
            "x_map_put" => {
                let mut args: Vec<String> = Vec::new();
                for value in [operand_at(op, 0)?, operand_at(op, 1)?, operand_at(op, 2)?] {
                    let (name, ty) = self.load(value);
                    let xv = self.adapt(name, &ty, XVALUE_TY);
                    args.push(format!("{XVALUE_TY} {xv}"));
                }
                self.lines
                    .push(format!("  call void @__x_map_put({})", args.join(", ")));
                Ok(())
            }
            "x_map_get" => {
                let (mname, mty) = self.load(operand_at(op, 0)?);
                let mxv = self.adapt(mname, &mty, XVALUE_TY);
                let (kname, kty) = self.load(operand_at(op, 1)?);
                let kxv = self.adapt(kname, &kty, XVALUE_TY);
                let temp = self.next_temp();
                self.lines.push(format!(
                    "  {temp} = call {XVALUE_TY} @__x_map_get({XVALUE_TY} {mxv}, {XVALUE_TY} {kxv})"
                ));
                self.store_result(op, &temp, XVALUE_TY);
                Ok(())
            }
            "x_as_int" => {
                let (name, ty) = self.load(operand_at(op, 0)?);
                let xv = self.adapt(name, &ty, XVALUE_TY);
                let temp = self.next_temp();
                self.lines
                    .push(format!("  {temp} = call i64 @__x_as_int({XVALUE_TY} {xv})"));
                self.store_result(op, &temp, "i64");
                Ok(())
            }
            "x_as_float" | "x_as_double" => {
                let (name, ty) = self.load(operand_at(op, 0)?);
                let xv = self.adapt(name, &ty, XVALUE_TY);
                let temp = self.next_temp();
                self.lines.push(format!(
                    "  {temp} = call double @__x_as_float({XVALUE_TY} {xv})"
                ));
                self.store_result(op, &temp, "double");
                Ok(())
            }
            "x_as_bool" => {
                let (name, ty) = self.load(operand_at(op, 0)?);
                let xv = self.adapt(name, &ty, XVALUE_TY);
                let temp = self.next_temp();
                self.lines
                    .push(format!("  {temp} = call i1 @__x_as_bool({XVALUE_TY} {xv})"));
                self.store_result(op, &temp, "i1");
                Ok(())
            }
            "x_as_str" | "x_to_str" => {
                let (name, ty) = self.load(operand_at(op, 0)?);
                let xv = self.adapt(name, &ty, XVALUE_TY);
                let temp = self.next_temp();
                self.lines
                    .push(format!("  {temp} = call ptr @__x_as_str({XVALUE_TY} {xv})"));
                self.store_result(op, &temp, "ptr");
                Ok(())
            }
            _ if self.defined.contains(callee.as_str()) => {
                let (params, ret) = self
                    .signatures
                    .get(callee.as_str())
                    .cloned()
                    .unwrap_or_default();
                let mut arg_strs: Vec<String> = Vec::new();
                for (index, value) in op.operands.iter().enumerate() {
                    let (name, ty) = self.load(*value);
                    let (target_ty, target_class) = params
                        .get(index)
                        .map_or_else(|| (ty.clone(), self.eff_class(*value)), Clone::clone);
                    let tid = self.tid_of_value(*value);
                    let adapted = self.convert(
                        name,
                        &ty,
                        self.eff_class(*value),
                        &target_ty,
                        target_class,
                        tid,
                    );
                    arg_strs.push(format!("{target_ty} {adapted}"));
                }
                let temp = self.next_temp();
                if ret == "void" {
                    self.lines.push(format!(
                        "  call void @{}({})",
                        fn_name(&callee),
                        arg_strs.join(", ")
                    ));
                } else {
                    self.lines.push(format!(
                        "  {temp} = call {ret} @{}({})",
                        fn_name(&callee),
                        arg_strs.join(", ")
                    ));
                    self.store_result(op, &temp, &ret);
                }
                Ok(())
            }
            _ => Err(EmitError::UnsupportedCallee(callee)),
        }
    }
}

fn operand_at(op: &Operation, index: usize) -> Result<ValueId> {
    op.operands
        .get(index)
        .copied()
        .ok_or_else(|| EmitError::OperandCount {
            op: format!("op{}", op.name.op.raw()),
            expected: index + 1,
        })
}

fn is_int_ty(ty: &str) -> bool {
    let rest = ty.strip_prefix(['i', 'u']).unwrap_or("");
    !rest.is_empty() && rest.bytes().all(|b| b.is_ascii_digit())
}

fn to_width(ty: &str) -> u32 {
    ty.trim_start_matches(['i', 'u']).parse().unwrap_or(0)
}

fn float_literal(number: f64) -> String {
    if number.is_nan() {
        "0x7FF8000000000000".to_string()
    } else if number.is_infinite() {
        if number > 0.0 {
            "0x7FF0000000000000".to_string()
        } else {
            "0xFFF0000000000000".to_string()
        }
    } else {
        // LLVM float literals require a decimal point (`2e0` is rejected);
        // Rust's LowerExp omits it for round magnitudes.
        let raw = format!("{number:e}");
        match raw.find('e') {
            Some(idx) if !raw[..idx].contains('.') => {
                format!("{}.0{}", &raw[..idx], &raw[idx..])
            }
            _ => raw,
        }
    }
}

fn escape_c_string(bytes: &[u8]) -> String {
    let mut out = String::new();
    for &byte in bytes {
        match byte {
            b'"' => out.push_str("\\22"),
            b'\\' => out.push_str("\\5C"),
            0x20..=0x7E => out.push(byte as char),
            _ => out.push_str(&format!("\\{byte:02X}")),
        }
    }
    out
}

fn string_globals(pairs: &[(String, String)]) -> String {
    let mut out = String::new();
    let fixed: [(&str, &str); 18] = [
        ("@__x_fmt_int", "%lld\n\0"),
        ("@__x_fmt_f1", "%.1f\n\0"),
        ("@__x_fmt_fg", "%g\n\0"),
        ("@__x_fmt_s", "%s\0"),
        ("@__x_fmt_lld_nl", "%lld\0"),
        ("@__x_fmt_f1_nl", "%.1f\0"),
        ("@__x_fmt_fg_nl", "%g\0"),
        ("@__x_lb_str", "[\0"),
        ("@__x_rb_str", "]\0"),
        ("@__x_comma_str", ", \0"),
        ("@__x_lbrace_str", "{\0"),
        ("@__x_rbrace_str", "}\0"),
        ("@__x_colon_str", ": \0"),
        ("@__x_true", "true\0"),
        ("@__x_false", "false\0"),
        ("@__x_unit_str", "()\0"),
        ("@__x_empty", "\0"),
        ("@__x_oom_msg", "out of memory\n\0"),
    ];
    for (name, text) in fixed {
        out.push_str(&global_decl(name, text.as_bytes()));
    }
    out.push_str(&global_decl(
        "@__x_div0_msg",
        "division by zero\n\0".as_bytes(),
    ));
    out.push_str(&global_decl(
        "@__x_mod0_msg",
        "modulo by zero\n\0".as_bytes(),
    ));
    out.push_str(&global_decl(
        "@__x_unreach_msg",
        "unreachable\n\0".as_bytes(),
    ));
    for (name, text) in pairs {
        let mut bytes = text.as_bytes().to_vec();
        bytes.push(0);
        out.push_str(&global_decl(name, &bytes));
    }
    out
}

fn global_decl(name: &str, bytes: &[u8]) -> String {
    format!(
        "{name} = private unnamed_addr constant [{} x i8] c\"{}\"\n",
        bytes.len(),
        escape_c_string(bytes)
    )
}

/// Values that carry an X `Float` at runtime (see TS emitter rationale).
fn compute_float_values(
    context: &Context,
    blocks: &[Block],
    flow: &StructuredFlow,
    slot_arg: &HashMap<ValueId, ValueId>,
) -> HashSet<ValueId> {
    let mut floats: HashSet<ValueId> = HashSet::new();
    for block in blocks {
        for &arg in &block.args {
            if matches!(type_of(context, arg), Some(Type::Float(64))) {
                floats.insert(arg);
            }
        }
        for op in &block.ops {
            for &result in &op.results {
                if matches!(type_of(context, result), Some(Type::Float(64))) {
                    floats.insert(result);
                }
            }
        }
    }
    loop {
        let mut changed = false;
        let mut mark = |floats: &mut HashSet<ValueId>, value: ValueId| {
            if floats.insert(value) {
                changed = true;
            }
        };
        for block in blocks {
            for op in &block.ops {
                let Some(&result) = op.results.first() else {
                    continue;
                };
                if floats.contains(&result) {
                    continue;
                }
                if context.resolve(op.name.dialect) != Some(DIALECT_CORE) {
                    continue;
                }
                let op_name = context.resolve(op.name.op).unwrap_or("");
                let operand_float = op.operands.iter().any(|operand| floats.contains(operand));
                let propagates = match op_name {
                    "assign" | "add" | "sub" | "mul" | "div" | "rem" | "neg" => operand_float,
                    "call" => {
                        let callee = attr_symbol(context, op, "callee").unwrap_or("");
                        matches!(
                            callee,
                            "x_from_double"
                                | "x_from_float"
                                | "sqrt"
                                | "floor"
                                | "ceil"
                                | "fabs"
                                | "pow"
                                | "abs"
                        ) && operand_float
                    }
                    _ => false,
                };
                if propagates {
                    mark(&mut floats, result);
                }
            }
        }
        for state in &flow.states {
            let edges: Vec<&Edge> = match &state.transition {
                Transition::Goto(edge) => vec![edge],
                Transition::CondBranch {
                    then_edge,
                    else_edge,
                    ..
                } => vec![then_edge, else_edge],
                Transition::Switch { cases, default, .. } => cases
                    .iter()
                    .map(|(_, edge)| edge)
                    .chain([default])
                    .collect(),
                Transition::Return { .. } | Transition::Unreachable => Vec::new(),
            };
            for edge in edges {
                for assignment in &edge.assignments {
                    if floats.contains(&assignment.value) {
                        if let Some(&arg) = slot_arg.get(&assignment.slot) {
                            mark(&mut floats, arg);
                        }
                    }
                }
            }
        }
        if !changed {
            break;
        }
    }
    floats
}

#[cfg(test)]
mod tests {
    use x_mir::{
        MirBinOp, MirType, SsaBlock, SsaFunction, SsaInstruction, SsaOperand, SsaPhi,
        SsaTerminator, SsaValue, SsaValueKind,
    };
    use x_xir::{lower_ssa_function, Context, Module};

    use super::*;

    fn int_value(block: usize, kind: SsaValueKind) -> SsaValue {
        SsaValue {
            ty: MirType::Int(64),
            block,
            kind,
        }
    }

    fn narrow_ssa() -> SsaFunction {
        let mut dest_value = int_value(0, SsaValueKind::Instruction);
        dest_value.ty = MirType::Int(8);
        SsaFunction {
            name: "narrow".to_string(),
            parameters: vec![0],
            parameter_types: vec![MirType::Int(64)],
            return_type: MirType::Int(8),
            blocks: vec![SsaBlock {
                id: 0,
                predecessors: Vec::new(),
                phis: Vec::new(),
                instructions: vec![SsaInstruction::Cast {
                    dest: 1,
                    value: SsaOperand::Value(0),
                    ty: MirType::Int(8),
                }],
                terminator: SsaTerminator::Return {
                    value: Some(SsaOperand::Value(1)),
                },
            }],
            values: vec![int_value(0, SsaValueKind::Parameter(0)), dest_value],
        }
    }

    fn diamond_ssa() -> SsaFunction {
        SsaFunction {
            name: "pick".to_string(),
            parameters: vec![0, 1],
            parameter_types: vec![MirType::Int(64), MirType::Int(64)],
            return_type: MirType::Int(64),
            blocks: vec![
                SsaBlock {
                    id: 0,
                    predecessors: Vec::new(),
                    phis: Vec::new(),
                    instructions: vec![SsaInstruction::BinaryOp {
                        dest: 2,
                        op: MirBinOp::Eq,
                        left: SsaOperand::Value(0),
                        right: SsaOperand::Value(1),
                    }],
                    terminator: SsaTerminator::CondBranch {
                        cond: SsaOperand::Value(2),
                        then_block: 1,
                        else_block: 2,
                    },
                },
                SsaBlock {
                    id: 1,
                    predecessors: vec![0],
                    phis: Vec::new(),
                    instructions: vec![SsaInstruction::Assign {
                        dest: 3,
                        value: SsaOperand::Constant(x_mir::MirConstant::Int(10)),
                    }],
                    terminator: SsaTerminator::Branch { target: 3 },
                },
                SsaBlock {
                    id: 2,
                    predecessors: vec![0],
                    phis: Vec::new(),
                    instructions: vec![SsaInstruction::Assign {
                        dest: 4,
                        value: SsaOperand::Constant(x_mir::MirConstant::Int(20)),
                    }],
                    terminator: SsaTerminator::Branch { target: 3 },
                },
                SsaBlock {
                    id: 3,
                    predecessors: vec![1, 2],
                    phis: vec![SsaPhi {
                        dest: 5,
                        local: 0,
                        ty: MirType::Int(64),
                        incoming: vec![(1, 3), (2, 4)],
                    }],
                    instructions: Vec::new(),
                    terminator: SsaTerminator::Return {
                        value: Some(SsaOperand::Value(5)),
                    },
                },
            ],
            values: vec![
                int_value(0, SsaValueKind::Parameter(0)),
                int_value(0, SsaValueKind::Parameter(1)),
                SsaValue {
                    ty: MirType::Bool,
                    block: 0,
                    kind: SsaValueKind::Instruction,
                },
                int_value(1, SsaValueKind::Instruction),
                int_value(2, SsaValueKind::Instruction),
                int_value(3, SsaValueKind::Phi),
            ],
        }
    }

    #[test]
    fn emitted_diamond_has_tree_shape() {
        let mut context = Context::new();
        let op = lower_ssa_function(&mut context, &diamond_ssa()).expect("lowers");
        let mut module = Module::new();
        module.add(op);
        let text = emit_module(&mut context, &module).expect("emits");
        assert!(text.contains("define private i64 @\"pick\""), "{text}");
        // The diamond is tree-provable: direct conditional branch, no dispatch.
        assert!(text.contains("br i1"), "{text}");
        assert!(!text.contains("switch i32 %st"), "{text}");
        assert!(text.contains("icmp eq i64"), "{text}");
        assert!(text.contains("ret i64"), "{text}");
        assert!(text.contains("%XValue = type"), "{text}");
    }

    #[test]
    fn runtime_has_collection_helpers() {
        // Structural check only (no LLVM driver in this environment to
        // execute the IR): the preamble must define the dynamic
        // collection/char helpers and the list/map types.
        let mut context = Context::new();
        let op = lower_ssa_function(&mut context, &diamond_ssa()).expect("lowers");
        let mut module = Module::new();
        module.add(op);
        let text = emit_module(&mut context, &module).expect("emits");
        for needle in [
            "%XList = type",
            "%XMap = type",
            "%XMapEntry = type",
            "@__x_list_new",
            "@__x_list_push",
            "@__x_list_len",
            "@__x_list_get",
            "@__x_index_str",
            "@__x_index(",
            "@__x_map_new",
            "@__x_map_put",
            "@__x_map_get",
            "@__x_from_char",
            "@__x_print_value_inline",
            "@__x_print_list",
            "@__x_print_map",
        ] {
            assert!(text.contains(needle), "missing {needle}");
        }
    }

    #[test]
    fn backend_registry_legalizes_and_emits() {
        use x_codegen::BackendRegistry;

        let mut context = Context::new();
        let op = lower_ssa_function(&mut context, &diamond_ssa()).expect("lowers");
        let mut module = Module::new();
        module.add(op);

        let mut registry = BackendRegistry::new();
        registry.register("llvm", LlvmXirBackend);
        let backend = registry.get_mut("llvm").expect("registered backend");
        backend
            .legalize(
                &mut context,
                &mut module,
                &x_abi::TargetSpec::x86_64_linux(),
            )
            .expect("legalizes");
        let mut out: Vec<u8> = Vec::new();
        let output = backend.emit(&context, &module, &mut out).expect("emits");
        assert!(String::from_utf8_lossy(&out).contains("define private i64"));
        assert_eq!(output.primary.expect("primary artifact").name, "main.ll");
    }

    #[test]
    fn selected_trunc_cast_emits() {
        let mut context = Context::new();
        let op = lower_ssa_function(&mut context, &narrow_ssa()).expect("lowers");
        let mut module = Module::new();
        module.add(op);
        x_xir::select_target_casts(
            &mut context,
            &mut module,
            &x_abi::TargetSpec::x86_64_linux(),
        )
        .expect("cast selection verifies");
        let text = emit_module(&mut context, &module).expect("emits");
        assert!(text.contains("trunc"), "{text}");
    }

    #[test]
    fn selected_cmp_emits() {
        let mut context = Context::new();
        let op = lower_ssa_function(&mut context, &diamond_ssa()).expect("lowers");
        let mut module = Module::new();
        module.add(op);
        x_xir::select_target_cmps(
            &mut context,
            &mut module,
            &x_abi::TargetSpec::x86_64_linux(),
        )
        .expect("cmp selection verifies");
        let text = emit_module(&mut context, &module).expect("emits");
        assert!(text.contains("define private i64 @\"pick\""), "{text}");
        assert!(text.contains("icmp eq i64"), "{text}");
        assert!(text.contains("br i1"), "{text}");
    }

    #[test]
    fn module_global_emits_and_redirects_accesses() {
        use x_xir::{AttrValue, Block, Operation, Region, Type};

        let mut context = Context::new();
        macro_rules! mk_attrs {
            ($($key:expr => $value:expr),* $(,)?) => {{
                let mut dict = x_xir::AttrDict::new();
                $(dict.set($key, $value);)*
                dict
            }};
        }
        let i64_ty = context.types.intern(Type::Int(64));
        let global_sym = context.intern("global");
        let global_ty = context.types.intern(Type::Opaque(global_sym));
        let name_key = context.intern("name");
        let type_key = context.intern("type");
        let init_key = context.intern("init");
        let value_key = context.intern("value");
        let callee_key = context.intern("callee");
        let n_sym = context.intern("n");
        let print_sym = context.intern("x_print");

        let global_def = Operation {
            name: context.op_name("x.core", "global"),
            operands: vec![],
            results: vec![],
            successors: vec![],
            regions: vec![],
            location: Default::default(),
            attrs: mk_attrs!(
                name_key => AttrValue::Symbol(n_sym),
                type_key => AttrValue::Type(i64_ty),
                init_key => AttrValue::Integer(41)
            ),
        };

        let v_ref1 = context.alloc_value(global_ty);
        let v_one = context.alloc_value(i64_ty);
        let v_sum = context.alloc_value(i64_ty);
        let v_ref2 = context.alloc_value(global_ty);
        let mut block = Block::new(vec![]);
        block.ops.push(Operation {
            name: context.op_name("x.core", "global"),
            operands: vec![],
            results: vec![v_ref1],
            successors: vec![],
            regions: vec![],
            location: Default::default(),
            attrs: mk_attrs!(name_key => AttrValue::Symbol(n_sym)),
        });
        block.ops.push(Operation {
            name: context.op_name("x.core", "const"),
            operands: vec![],
            results: vec![v_one],
            successors: vec![],
            regions: vec![],
            location: Default::default(),
            attrs: mk_attrs!(value_key => AttrValue::Integer(1)),
        });
        block.ops.push(Operation {
            name: context.op_name("x.core", "add"),
            operands: vec![v_ref1, v_one],
            results: vec![v_sum],
            successors: vec![],
            regions: vec![],
            location: Default::default(),
            attrs: mk_attrs!(),
        });
        block.ops.push(Operation {
            name: context.op_name("x.core", "store"),
            operands: vec![v_ref1, v_sum],
            results: vec![],
            successors: vec![],
            regions: vec![],
            location: Default::default(),
            attrs: mk_attrs!(),
        });
        block.ops.push(Operation {
            name: context.op_name("x.core", "global"),
            operands: vec![],
            results: vec![v_ref2],
            successors: vec![],
            regions: vec![],
            location: Default::default(),
            attrs: mk_attrs!(name_key => AttrValue::Symbol(n_sym)),
        });
        block.ops.push(Operation {
            name: context.op_name("x.core", "call"),
            operands: vec![v_ref2],
            results: vec![],
            successors: vec![],
            regions: vec![],
            location: Default::default(),
            attrs: mk_attrs!(callee_key => AttrValue::Symbol(print_sym)),
        });
        block.terminator = Some(Operation {
            name: context.op_name("x.core", "ret"),
            operands: vec![],
            results: vec![],
            successors: vec![],
            regions: vec![],
            location: Default::default(),
            attrs: mk_attrs!(),
        });

        let sym_key = context.intern("sym");
        let main_sym = context.intern("main");
        let func = Operation {
            name: context.op_name("x.core", "func"),
            operands: vec![],
            results: vec![],
            successors: vec![],
            regions: vec![Region {
                blocks: vec![block],
            }],
            location: Default::default(),
            attrs: mk_attrs!(sym_key => AttrValue::Symbol(main_sym)),
        };

        let mut module = Module::new();
        module.add(global_def);
        module.add(func);
        let text = emit_module(&mut context, &module).expect("emits");
        assert!(
            text.contains("@g_n = global i64 41"),
            "missing global decl:\n{text}"
        );
        assert!(
            text.contains("load i64, ptr @g_n"),
            "global load not redirected:\n{text}"
        );
        assert!(
            text.contains("store i64") && text.contains("ptr @g_n"),
            "global store not redirected:\n{text}"
        );
    }

    #[test]
    fn aggregate_alloc_field_and_print_ptr_emit() {
        use x_xir::{AttrValue, Block, Operation, Region, Type};

        let mut context = Context::new();
        macro_rules! mk_attrs {
            ($($key:expr => $value:expr),* $(,)?) => {{
                let mut dict = x_xir::AttrDict::new();
                $(dict.set($key, $value);)*
                dict
            }};
        }
        let i64_ty = context.types.intern(Type::Int(64));
        let color_sym = context.intern("Color");
        let struct_ty = context.types.intern(Type::Struct {
            name: color_sym,
            fields: vec![i64_ty],
        });
        let ptr_ty = context.types.intern(Type::Pointer(struct_ty));
        let tuple_ty = context.types.intern(Type::Tuple(vec![i64_ty]));
        let xv_sym = context.intern("XValue");
        let xv_ty = context.types.intern(Type::Struct {
            name: xv_sym,
            fields: vec![],
        });
        let name_key = context.intern("name");
        let type_key = context.intern("type");
        let fields_key = context.intern("fields");
        let field_names_key = context.intern("field_names");
        let variants_key = context.intern("variants");
        let field_key = context.intern("field");
        let value_key = context.intern("value");
        let size_key = context.intern("size");
        let callee_key = context.intern("callee");
        let tag_sym = context.intern("tag");
        let from_ptr_sym = context.intern("x_from_ptr");
        let print_sym = context.intern("x_print");

        let struct_def = Operation {
            name: context.op_name("x.core", "struct"),
            operands: vec![],
            results: vec![],
            successors: vec![],
            regions: vec![],
            location: Default::default(),
            attrs: mk_attrs!(
                name_key => AttrValue::Symbol(color_sym),
                fields_key => AttrValue::Type(tuple_ty),
                field_names_key => AttrValue::StringArray(vec!["tag".to_string()]),
                variants_key => AttrValue::StringArray(vec!["Red".to_string(), "Green".to_string()])
            ),
        };

        let v_blk = context.alloc_value(ptr_ty);
        let v_one = context.alloc_value(i64_ty);
        let v_tag = context.alloc_value(i64_ty);
        let v_box = context.alloc_value(xv_ty);
        let mut block = Block::new(vec![]);
        block.ops.push(Operation {
            name: context.op_name("x.rc", "alloc"),
            operands: vec![],
            results: vec![v_blk],
            successors: vec![],
            regions: vec![],
            location: Default::default(),
            attrs: mk_attrs!(
                type_key => AttrValue::Type(struct_ty),
                size_key => AttrValue::Integer(8)
            ),
        });
        block.ops.push(Operation {
            name: context.op_name("x.core", "const"),
            operands: vec![],
            results: vec![v_one],
            successors: vec![],
            regions: vec![],
            location: Default::default(),
            attrs: mk_attrs!(value_key => AttrValue::Integer(1)),
        });
        block.ops.push(Operation {
            name: context.op_name("x.core", "set_field"),
            operands: vec![v_blk, v_one],
            results: vec![],
            successors: vec![],
            regions: vec![],
            location: Default::default(),
            attrs: mk_attrs!(field_key => AttrValue::Symbol(tag_sym)),
        });
        block.ops.push(Operation {
            name: context.op_name("x.core", "field"),
            operands: vec![v_blk],
            results: vec![v_tag],
            successors: vec![],
            regions: vec![],
            location: Default::default(),
            attrs: mk_attrs!(field_key => AttrValue::Symbol(tag_sym)),
        });
        block.ops.push(Operation {
            name: context.op_name("x.core", "call"),
            operands: vec![v_blk],
            results: vec![v_box],
            successors: vec![],
            regions: vec![],
            location: Default::default(),
            attrs: mk_attrs!(callee_key => AttrValue::Symbol(from_ptr_sym)),
        });
        block.ops.push(Operation {
            name: context.op_name("x.core", "call"),
            operands: vec![v_box],
            results: vec![],
            successors: vec![],
            regions: vec![],
            location: Default::default(),
            attrs: mk_attrs!(callee_key => AttrValue::Symbol(print_sym)),
        });
        block.terminator = Some(Operation {
            name: context.op_name("x.core", "ret"),
            operands: vec![],
            results: vec![],
            successors: vec![],
            regions: vec![],
            location: Default::default(),
            attrs: mk_attrs!(),
        });

        let sym_key = context.intern("sym");
        let main_sym = context.intern("main");
        let func = Operation {
            name: context.op_name("x.core", "func"),
            operands: vec![],
            results: vec![],
            successors: vec![],
            regions: vec![Region {
                blocks: vec![block],
            }],
            location: Default::default(),
            attrs: mk_attrs!(sym_key => AttrValue::Symbol(main_sym)),
        };

        let mut module = Module::new();
        module.add(struct_def);
        module.add(func);
        let text = emit_module(&mut context, &module).expect("emits");
        for needle in [
            "define private ptr @__x_alloc(i64 %size, i64 %tid)",
            "@__x_alloc(i64 8, i64 0)",
            "getelementptr inbounds i8",
            "store i64",
            "i32 8, 0",
            "define private void @__x_print_ptr(ptr %base, i64 %tid)",
            "call void @__x_print_ptr(ptr",
            "i32 8, label %pptr",
            "Color.",
            "Green",
        ] {
            assert!(text.contains(needle), "missing {needle}:\n{text}");
        }
    }
}
