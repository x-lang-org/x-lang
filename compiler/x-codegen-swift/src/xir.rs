//! XIR → Swift emitter (Tier2 backend; dispatch state-machine form).
//!
//! Emits the [`x_xir::structure_region`] dispatch form — valid for every
//! CFG, including irreducible ones — for the same subset the XIR
//! reference executor and the TypeScript/Python/Rust/C/Java/C#
//! emitters support: scalar ops, direct/indirect (closure) calls,
//! dynamic lists/maps, heap aggregates (`x.rc.alloc`/`set_field`/
//! `field` as shared heap objects), module globals, and print
//! conversions. Values are a generated tagged `XValue` class mirroring
//! the executor's `ExecValue` identity model one-to-one, so its
//! semantics (checked arithmetic, truncating division, index
//! defaults, struct/enum printing) port directly into the prelude
//! helpers; traps print to stderr and exit 1 like the interpreter.
//!
//! The relooper-tree fast path is intentionally not used yet: the
//! dispatch form is always correct. Anything outside the subset is a
//! hard [`EmitError`], never a guess.
//!
//! Output is a single-file script (`main.swift`): the `import`s and
//! prelude come first, generated `_xfn_*` functions and globals
//! follow, and the entry invocation sits at the very bottom (top-level
//! code executes in order).

use std::collections::{HashMap, HashSet};
use std::fmt;

use x_xir::{
    structure_region, AttrValue, Block, Context, Edge, Module, Operation, StructuredFlow,
    StructuredState, Transition, Type, TypeId, ValueId, DIALECT_CORE, DIALECT_TARGET,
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

/// Runtime prelude (top-level declarations; the emitter prepends the
/// conditional `exit` import and `Foundation`): the `XValue` identity
/// model plus helpers porting the reference executor's semantics
/// (coercions, checked arithmetic, compare/index defaults, dynamic
/// collections, aggregate field access, `Display` printing). Traps go
/// through `_xdie`, which reports to stderr and exits 1 like the
/// interpreter's runtime errors.
const PRELUDE: &str = r##"let XV_INT: Int32 = 0
let XV_FLOAT: Int32 = 1
let XV_BOOL: Int32 = 2
let XV_STR: Int32 = 3
let XV_CHAR: Int32 = 4
let XV_UNIT: Int32 = 5
let XV_LIST: Int32 = 6
let XV_MAP: Int32 = 7
let XV_STRUCT: Int32 = 8

class XList {
    var items: [XValue] = []
}

class XMap {
    var keys: [XValue] = []
    var vals: [XValue] = []
}

class XStruct {
    var typeName: String = ""
    var variants: [String] = []
    var fieldNames: [String] = []
    var fields: [XValue] = []
}

class XValue {
    var tag: Int32 = 0
    var i: Int64 = 0
    var f: Double = 0
    var b: Bool = false
    var s: String = ""
    var l: XList? = nil
    var m: XMap? = nil
    var st: XStruct? = nil
}

func _xdie(_ msg: String) -> Never {
    FileHandle.standardError.write(Data(("runtime error: " + msg + "\n").utf8))
    exit(1)
}

func _xint(_ v: Int64) -> XValue {
    let r = XValue()
    r.tag = XV_INT
    r.i = v
    return r
}

func _xfloat(_ v: Double) -> XValue {
    let r = XValue()
    r.tag = XV_FLOAT
    r.f = v
    return r
}

func _xbool(_ v: Bool) -> XValue {
    let r = XValue()
    r.tag = XV_BOOL
    r.b = v
    return r
}

func _xstr(_ s: String) -> XValue {
    let r = XValue()
    r.tag = XV_STR
    r.s = s
    return r
}

func _xchar(_ cp: Int64) -> XValue {
    var cp = cp
    if cp < 0 || cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF) { cp = 0 }
    let r = XValue()
    r.tag = XV_CHAR
    r.i = cp
    return r
}

func _xunit() -> XValue {
    let r = XValue()
    r.tag = XV_UNIT
    return r
}

func _xlist_new() -> XValue {
    let r = XValue()
    r.tag = XV_LIST
    r.l = XList()
    return r
}

func _xmap_new() -> XValue {
    let r = XValue()
    r.tag = XV_MAP
    r.m = XMap()
    return r
}

func _xstruct_lit(_ typeName: String, _ variants: [String], _ fieldNames: [String], _ fields: [XValue]) -> XValue {
    let o = XStruct()
    o.typeName = typeName
    o.variants = variants
    o.fieldNames = fieldNames
    var filled: [XValue] = []
    for idx in 0..<fieldNames.count {
        filled.append(idx < fields.count ? fields[idx] : _xunit())
    }
    o.fields = filled
    let r = XValue()
    r.tag = XV_STRUCT
    r.st = o
    return r
}

func _xf2i(_ f: Double) -> Int64 {
    if f.isNaN { return 0 }
    if f >= 9223372036854775808.0 { return Int64.max }
    if f <= -9223372036854775808.0 { return Int64.min }
    return Int64(f)
}

func _xas_int(_ v: XValue) -> Int64 {
    switch v.tag {
    case XV_INT:
        return v.i
    case XV_FLOAT:
        return _xf2i(v.f)
    case XV_BOOL:
        return v.b ? 1 : 0
    case XV_CHAR:
        return v.i
    default:
        return 0
    }
}

func _xas_float(_ v: XValue) -> Double {
    switch v.tag {
    case XV_FLOAT:
        return v.f
    case XV_INT:
        return Double(v.i)
    case XV_BOOL:
        return v.b ? 1.0 : 0.0
    case XV_CHAR:
        return Double(v.i)
    default:
        return 0.0
    }
}

func _xas_bool(_ v: XValue) -> Bool {
    switch v.tag {
    case XV_BOOL:
        return v.b
    case XV_INT:
        return v.i != 0
    case XV_FLOAT:
        return v.f != 0.0
    default:
        return false
    }
}

func _xexpand_exp(_ s: String) -> String {
    guard let epos = s.firstIndex(of: "e") ?? s.firstIndex(of: "E") else { return s }
    let expPart = String(s[s.index(after: epos)...])
    let exp10 = Int(expPart) ?? 0
    var digits = ""
    var neg = false
    for ch in s[..<epos] {
        if ch == "-" {
            neg = true
        } else if ch >= "0" && ch <= "9" {
            digits.append(ch)
        }
    }
    let point = exp10 + 1
    var out = neg ? "-" : ""
    if point >= digits.count {
        out += digits
        out += String(repeating: "0", count: point - digits.count)
    } else if point <= 0 {
        out += "0."
        out += String(repeating: "0", count: -point)
        out += digits
    } else {
        let idx = digits.index(digits.startIndex, offsetBy: point)
        out += String(digits[..<idx]) + "." + String(digits[idx...])
    }
    return out
}

func _xfmt_f64(_ v: Double) -> String {
    if v.isNaN { return "NaN" }
    if v.isInfinite { return v < 0 ? "-inf" : "inf" }
    if v == v.rounded(.towardZero) {
        return String(format: "%.1f", v)
    }
    var s = String(v)
    if s.contains("e") || s.contains("E") {
        s = _xexpand_exp(s)
    }
    return s
}

func _xdisplay(_ sb: inout String, _ v: XValue) {
    switch v.tag {
    case XV_INT:
        sb += String(v.i)
    case XV_BOOL:
        sb += v.b ? "true" : "false"
    case XV_FLOAT:
        sb += _xfmt_f64(v.f)
    case XV_STR:
        sb += v.s
    case XV_CHAR:
        if let sc = UnicodeScalar(UInt32(truncatingIfNeeded: v.i)) {
            sb.unicodeScalars.append(sc)
        } else {
            sb += "\u{FFFD}"
        }
    case XV_UNIT:
        sb += "()"
    case XV_LIST:
        sb += "["
        var first = true
        for item in v.l!.items {
            if first { first = false } else { sb += ", " }
            _xdisplay(&sb, item)
        }
        sb += "]"
    case XV_MAP:
        sb += "{"
        var first = true
        for idx in 0..<v.m!.keys.count {
            if first { first = false } else { sb += ", " }
            _xdisplay(&sb, v.m!.keys[idx])
            sb += ": "
            _xdisplay(&sb, v.m!.vals[idx])
        }
        sb += "}"
    case XV_STRUCT:
        let o = v.st!
        if o.variants.isEmpty {
            sb += o.typeName
            sb += "{"
            var first = true
            for idx in 0..<o.fieldNames.count {
                if first { first = false } else { sb += ", " }
                sb += o.fieldNames[idx]
                sb += ": "
                _xdisplay(&sb, o.fields[idx])
            }
            sb += "}"
        } else {
            let tagVal = o.fields.isEmpty ? Int64(0) : _xas_int(o.fields[0])
            var variant = "?"
            if tagVal >= 0 && tagVal < Int64(o.variants.count) {
                variant = o.variants[Int(tagVal)]
            }
            sb += o.typeName
            sb += "."
            sb += variant
            var first = true
            if o.fields.count > 1 {
                for idx in 1..<o.fields.count {
                    if o.fields[idx].tag == XV_UNIT { continue }
                    if first {
                        sb += "("
                        first = false
                    } else {
                        sb += ", "
                    }
                    _xdisplay(&sb, o.fields[idx])
                }
            }
            if !first { sb += ")" }
        }
    default:
        break
    }
}

func _xas_str(_ v: XValue) -> String {
    var sb = ""
    _xdisplay(&sb, v)
    return sb
}

func _xveq(_ a: XValue, _ b: XValue) -> Bool {
    if a.tag != b.tag { return false }
    switch a.tag {
    case XV_INT, XV_CHAR:
        return a.i == b.i
    case XV_FLOAT:
        return a.f == b.f
    case XV_BOOL:
        return a.b == b.b
    case XV_STR:
        return a.s == b.s
    case XV_UNIT:
        return true
    case XV_LIST:
        if a.l!.items.count != b.l!.items.count { return false }
        for idx in 0..<a.l!.items.count {
            if !_xveq(a.l!.items[idx], b.l!.items[idx]) { return false }
        }
        return true
    case XV_MAP:
        if a.m!.keys.count != b.m!.keys.count { return false }
        for idx in 0..<a.m!.keys.count {
            if !_xveq(a.m!.keys[idx], b.m!.keys[idx]) { return false }
            if !_xveq(a.m!.vals[idx], b.m!.vals[idx]) { return false }
        }
        return true
    case XV_STRUCT:
        let x = a.st!
        let y = b.st!
        if x.typeName != y.typeName { return false }
        if x.variants.count != y.variants.count { return false }
        if x.fieldNames.count != y.fieldNames.count { return false }
        for idx in 0..<x.variants.count {
            if x.variants[idx] != y.variants[idx] { return false }
        }
        for idx in 0..<x.fieldNames.count {
            if x.fieldNames[idx] != y.fieldNames[idx] { return false }
            if !_xveq(x.fields[idx], y.fields[idx]) { return false }
        }
        return true
    default:
        return false
    }
}

func _xis_float_pair(_ a: XValue, _ b: XValue) -> Bool {
    let aok = a.tag == XV_FLOAT || a.tag == XV_INT
    let bok = b.tag == XV_FLOAT || b.tag == XV_INT
    return aok && bok && (a.tag == XV_FLOAT || b.tag == XV_FLOAT)
}

func _xints(_ a: XValue, _ b: XValue) -> [Int64] {
    if a.tag != XV_INT || b.tag != XV_INT { _xdie("integer operands expected") }
    return [a.i, b.i]
}

func _xadd(_ a: XValue, _ b: XValue) -> XValue {
    if _xis_float_pair(a, b) { return _xfloat(_xas_float(a) + _xas_float(b)) }
    let p = _xints(a, b)
    let r = p[0].addingReportingOverflow(p[1])
    if r.overflow { _xdie("integer overflow") }
    return _xint(r.partialValue)
}

func _xsub(_ a: XValue, _ b: XValue) -> XValue {
    if _xis_float_pair(a, b) { return _xfloat(_xas_float(a) - _xas_float(b)) }
    let p = _xints(a, b)
    let r = p[0].subtractingReportingOverflow(p[1])
    if r.overflow { _xdie("integer overflow") }
    return _xint(r.partialValue)
}

func _xmul(_ a: XValue, _ b: XValue) -> XValue {
    if _xis_float_pair(a, b) { return _xfloat(_xas_float(a) * _xas_float(b)) }
    let p = _xints(a, b)
    let r = p[0].multipliedReportingOverflow(by: p[1])
    if r.overflow { _xdie("integer overflow") }
    return _xint(r.partialValue)
}

func _xdiv(_ a: XValue, _ b: XValue) -> XValue {
    if _xis_float_pair(a, b) { return _xfloat(_xas_float(a) / _xas_float(b)) }
    let p = _xints(a, b)
    if p[1] == 0 { _xdie("division by zero") }
    if p[0] == Int64.min && p[1] == -1 { _xdie("integer overflow") }
    return _xint(p[0] / p[1])
}

func _xrem(_ a: XValue, _ b: XValue) -> XValue {
    if _xis_float_pair(a, b) { return _xfloat(_xas_float(a).truncatingRemainder(dividingBy: _xas_float(b))) }
    let p = _xints(a, b)
    if p[1] == 0 { _xdie("division by zero") }
    if p[0] == Int64.min && p[1] == -1 { _xdie("integer overflow") }
    return _xint(p[0] % p[1])
}

func _xbitand(_ a: XValue, _ b: XValue) -> XValue {
    let p = _xints(a, b)
    return _xint(p[0] & p[1])
}

func _xbitor(_ a: XValue, _ b: XValue) -> XValue {
    let p = _xints(a, b)
    return _xint(p[0] | p[1])
}

func _xxor(_ a: XValue, _ b: XValue) -> XValue {
    let p = _xints(a, b)
    return _xint(p[0] ^ p[1])
}

func _xshl(_ a: XValue, _ b: XValue) -> XValue {
    let p = _xints(a, b)
    if p[1] < 0 || p[1] >= 64 { _xdie("shift overflow") }
    return _xint(p[0] << Int(p[1]))
}

func _xshr(_ a: XValue, _ b: XValue) -> XValue {
    let p = _xints(a, b)
    if p[1] < 0 || p[1] >= 64 { _xdie("shift overflow") }
    return _xint(p[0] >> Int(p[1]))
}

func _xand(_ a: XValue, _ b: XValue) -> XValue {
    if a.tag != XV_BOOL || b.tag != XV_BOOL { _xdie("boolean operands expected") }
    return _xbool(a.b && b.b)
}

func _xor(_ a: XValue, _ b: XValue) -> XValue {
    if a.tag != XV_BOOL || b.tag != XV_BOOL { _xdie("boolean operands expected") }
    return _xbool(a.b || b.b)
}

func _xneg(_ v: XValue) -> XValue {
    if v.tag == XV_INT {
        if v.i == Int64.min { _xdie("integer overflow") }
        return _xint(-v.i)
    }
    if v.tag == XV_FLOAT { return _xfloat(-v.f) }
    _xdie("integer operand expected")
}

func _xnot(_ v: XValue) -> XValue {
    if v.tag != XV_BOOL { _xdie("boolean operand expected") }
    return _xbool(!v.b)
}

func _xbitnot(_ v: XValue) -> XValue {
    if v.tag != XV_INT { _xdie("integer operand expected") }
    return _xint(~v.i)
}

func _xabs(_ v: XValue) -> XValue {
    if v.tag == XV_INT {
        if v.i == Int64.min { _xdie("integer overflow") }
        return _xint(v.i < 0 ? -v.i : v.i)
    }
    if v.tag == XV_FLOAT { return _xfloat(fabs(v.f)) }
    _xdie("numeric operand expected")
}

func _xapply_pred(_ pred: String, _ cmp: Int) -> Bool {
    if pred == "eq" { return cmp == 0 }
    if pred == "ne" { return cmp != 0 }
    if pred == "lt" { return cmp < 0 }
    if pred == "le" { return cmp <= 0 }
    if pred == "gt" { return cmp > 0 }
    if pred == "ge" { return cmp >= 0 }
    _xdie("unsupported comparison predicate")
}

func _xcps(_ s: String) -> [UnicodeScalar] {
    return Array(s.unicodeScalars)
}

func _xstr_cmp(_ a: String, _ b: String) -> Int {
    let av = _xcps(a)
    let bv = _xcps(b)
    var idx = 0
    while idx < av.count && idx < bv.count {
        if av[idx] != bv[idx] { return av[idx] < bv[idx] ? -1 : 1 }
        idx += 1
    }
    if av.count == bv.count { return 0 }
    return av.count < bv.count ? -1 : 1
}

func _xcmp(_ pred: String, _ a: XValue, _ b: XValue) -> Bool {
    if a.tag != b.tag { _xdie("comparison operands must match") }
    switch a.tag {
    case XV_INT, XV_CHAR:
        let cmp = a.i < b.i ? -1 : (a.i > b.i ? 1 : 0)
        return _xapply_pred(pred, cmp)
    case XV_STR:
        return _xapply_pred(pred, _xstr_cmp(a.s, b.s))
    case XV_FLOAT:
        let x = a.f
        let y = b.f
        if pred == "eq" { return x == y }
        if pred == "ne" { return x != y }
        if pred == "lt" { return x < y }
        if pred == "le" { return x <= y }
        if pred == "gt" { return x > y }
        if pred == "ge" { return x >= y }
        _xdie("unsupported comparison predicate")
    case XV_BOOL:
        if pred == "eq" { return a.b == b.b }
        if pred == "ne" { return a.b != b.b }
        _xdie("ordering comparison on booleans")
    default:
        _xdie("comparison operands must match")
    }
}

func _xfield(_ obj: XValue, _ name: String) -> XValue {
    if obj.tag != XV_STRUCT { _xdie("field of non-struct") }
    let o = obj.st!
    for idx in 0..<o.fieldNames.count {
        if o.fieldNames[idx] == name { return o.fields[idx] }
    }
    _xdie("unknown field")
}

func _xset_field(_ obj: XValue, _ name: String, _ val: XValue) {
    if obj.tag != XV_STRUCT { _xdie("set_field of non-struct") }
    let o = obj.st!
    for idx in 0..<o.fieldNames.count {
        if o.fieldNames[idx] == name {
            o.fields[idx] = val
            return
        }
    }
    _xdie("unknown field")
}

func _xlist_len(_ v: XValue) -> Int64 {
    if v.tag == XV_LIST { return Int64(v.l!.items.count) }
    if v.tag == XV_MAP { return Int64(v.m!.keys.count) }
    return 0
}

func _xmap_len(_ v: XValue) -> Int64 {
    if v.tag == XV_MAP { return Int64(v.m!.keys.count) }
    return 0
}

func _xlist_get(_ l: XValue, _ i: XValue) -> XValue {
    if l.tag == XV_LIST && i.tag == XV_INT && i.i >= 0 {
        let items = l.l!.items
        return i.i < Int64(items.count) ? items[Int(i.i)] : _xint(0)
    }
    return _xint(0)
}

func _xlist_push(_ l: XValue, _ item: XValue) {
    if l.tag == XV_LIST { l.l!.items.append(item) }
}

func _xpush_int(_ l: XValue, _ v: XValue) {
    if l.tag == XV_LIST { l.l!.items.append(_xint(_xas_int(v))) }
}

func _xpush_double(_ l: XValue, _ v: XValue) {
    if l.tag == XV_LIST { l.l!.items.append(_xfloat(_xas_float(v))) }
}

func _xpush_str(_ l: XValue, _ v: XValue) {
    if l.tag == XV_LIST { l.l!.items.append(v.tag == XV_STR ? _xstr(v.s) : _xstr("")) }
}

func _xmap_put(_ m: XValue, _ k: XValue, _ v: XValue) {
    if m.tag != XV_MAP { return }
    let mm = m.m!
    for idx in 0..<mm.keys.count {
        if _xveq(mm.keys[idx], k) {
            mm.vals[idx] = v
            return
        }
    }
    mm.keys.append(k)
    mm.vals.append(v)
}

func _xmap_get(_ m: XValue, _ k: XValue) -> XValue {
    if m.tag != XV_MAP { return _xunit() }
    let mm = m.m!
    for idx in 0..<mm.keys.count {
        if _xveq(mm.keys[idx], k) { return mm.vals[idx] }
    }
    return _xunit()
}

func _xidx(_ c: XValue, _ i: XValue) -> XValue {
    if c.tag == XV_LIST && i.tag == XV_INT && i.i >= 0 {
        let items = c.l!.items
        return i.i < Int64(items.count) ? items[Int(i.i)] : _xint(0)
    }
    if c.tag == XV_STR && i.tag == XV_INT {
        if i.i < 0 { return _xstr("") }
        let cps = _xcps(c.s)
        if i.i >= Int64(cps.count) { return _xstr("") }
        return _xchar(Int64(cps[Int(i.i)].value))
    }
    if c.tag == XV_MAP { return _xmap_get(c, i) }
    return _xint(0)
}

func _xindex_of(_ v: XValue) -> Int64 {
    if v.tag == XV_INT { return v.i }
    if v.tag == XV_FLOAT { return _xf2i(v.f) }
    _xdie("integer indices expected")
}

func _xsubstr(_ s: XValue, _ a: XValue, _ b: XValue) -> XValue {
    let text = s.tag == XV_STR ? s.s : ""
    let start = _xindex_of(a)
    let end = _xindex_of(b)
    let cps = _xcps(text)
    let n = Int64(cps.count)
    if start < 0 || end < 0 || start > end || start > n || end > n { return _xstr("") }
    var result = ""
    var k = Int(start)
    while k < Int(end) {
        result.unicodeScalars.append(cps[k])
        k += 1
    }
    return _xstr(result)
}

func _xchar_of(_ v: XValue) -> XValue {
    return _xchar(_xas_int(v))
}

func _xconcat(_ a: XValue, _ b: XValue) -> XValue {
    return _xstr(_xas_str(a) + _xas_str(b))
}

func _xstrlen(_ v: XValue) -> Int64 {
    return Int64(_xcps(_xas_str(v)).count)
}

"##;

/// A parsed `x.core.struct` declaration: field names/types in layout
/// order plus enum variant names (tag order, empty for class/record).
struct StructDecl {
    field_names: Vec<String>,
    field_types: Vec<Type>,
    variants: Vec<String>,
}

/// Module-level emission scope: defined function names (call checking)
/// plus aggregate declarations (`x.rc.alloc` object construction).
struct EmitScope {
    defined: HashSet<String>,
    decls: HashMap<String, StructDecl>,
}

/// Emits a whole XIR module as executable Swift script source text
/// (single file `main.swift`: conditional `exit` import, runtime
/// prelude, globals, `_xfn_*` functions, and the entry invocation at
/// the bottom).
///
/// Functions with bodies are emitted in definition order; extern ops are
/// skipped (their callees are either special-cased inline or rejected).
/// When a `main` function exists, the entry code invokes it and
/// propagates an integer result to the process exit code; without one
/// the entry code does nothing (exit 0), matching the reference
/// executor's empty-program run.
///
/// # Errors
///
/// Returns [`EmitError`] for unstructurable regions and operations outside
/// the emitter subset.
pub fn emit_module(context: &mut Context, module: &Module) -> Result<String> {
    // Names with bodies: calls to anything else (externs) must be either
    // special-cased below or rejected here — never emitted as calls to
    // functions that do not exist.
    let defined: HashSet<String> = module
        .ops
        .iter()
        .filter(|op| !op.regions.is_empty())
        .filter_map(|op| attr_symbol(context, op, "sym").map(str::to_string))
        .collect();
    let mut out = String::from(
        "// generated from XIR by x-codegen-swift\n#if canImport(Darwin)\nimport Darwin\n#elseif canImport(Glibc)\nimport Glibc\n#elseif canImport(WinSDK)\nimport WinSDK\n#endif\nimport Foundation\n\n",
    );
    out.push_str(PRELUDE);
    // Module-level mutable globals (`x.core.global` at module scope):
    // one top-level variable per global, initialized from the literal
    // `init` attribute (or unit when absent) by `_xinit_globals`,
    // called from the entry code before `_xfn_main` runs.
    let mut global_inits: Vec<(String, String)> = Vec::new();
    for op in &module.ops {
        let dialect = context.resolve(op.name.dialect).unwrap_or("");
        let name = context.resolve(op.name.op).unwrap_or("");
        if dialect != DIALECT_CORE || name != "global" {
            continue;
        }
        let Some(global) = attr_symbol(context, op, "name") else {
            continue;
        };
        let init = match attr_value(context, op, "init") {
            Some(AttrValue::Integer(number)) => format!("_xint({number})"),
            Some(AttrValue::Bool(flag)) => format!("_xbool({flag})"),
            Some(AttrValue::Float(number)) => format!("_xfloat({})", float_literal(*number)),
            Some(AttrValue::String(text)) => {
                format!("_xstr({})", swift_string_literal(text))
            }
            Some(AttrValue::Unit) | None => "_xunit()".to_string(),
            Some(_) => {
                return Err(EmitError::UnsupportedOp(
                    "x.core.global (unsupported init)".to_string(),
                ));
            }
        };
        global_inits.push((global_var(global), init));
    }
    global_inits.sort();
    global_inits.dedup();
    let has_globals = !global_inits.is_empty();
    if has_globals {
        for (var, _) in &global_inits {
            out.push_str(&format!("var {var}: XValue = _xunit()\n"));
        }
        out.push_str("\nfunc _xinit_globals() {\n");
        for (var, init) in &global_inits {
            out.push_str(&format!("    {var} = {init}\n"));
        }
        out.push_str("}\n\n");
    }
    // Aggregate declarations (`x.core.struct`) for `x.rc.alloc`.
    let mut decls: HashMap<String, StructDecl> = HashMap::new();
    for op in &module.ops {
        if op.regions.is_empty()
            && context.resolve(op.name.dialect) == Some(DIALECT_CORE)
            && context.resolve(op.name.op) == Some("struct")
        {
            if let (Some(name), Some(decl)) =
                (attr_symbol(context, op, "name"), struct_decl(context, op))
            {
                decls.insert(name.to_string(), decl);
            }
        }
    }
    // Entry-block arity per defined function, for the closure dispatch
    // helper below (Swift needs a static arity, unlike the Python splat).
    let mut arities: HashMap<String, usize> = HashMap::new();
    for op in &module.ops {
        if let (Some(name), Some(entry)) = (
            attr_symbol(context, op, "sym"),
            op.regions.first().and_then(|region| region.blocks.first()),
        ) {
            arities.insert(name.to_string(), entry.args.len());
        }
    }
    // 闭包分发助手：每个 `__Closure…` 声明对应一个同名提升函数，捕获
    // 字段（`__fn_id` 头字之后的字段）依次传入。声明序不确定 → 按名排序保确定性。
    let mut closure_names: Vec<&String> = decls
        .keys()
        .filter(|name| name.starts_with("__Closure"))
        .collect();
    closure_names.sort();
    if !closure_names.is_empty() {
        let mut helper = String::from(
            "func _xcall(_ c: XValue, _ args: [XValue]) -> XValue {\n    if c.tag != XV_STRUCT { _xdie(\"bad closure\") }\n    let o = c.st!\n    var full: [XValue] = [c]\n    if o.fields.count > 1 { full.append(contentsOf: o.fields[1...]) }\n    full.append(contentsOf: args)\n    let tn = o.typeName\n",
        );
        for name in &closure_names {
            let Some(&arity) = arities.get(name.as_str()) else {
                continue;
            };
            let call_args: Vec<String> = (0..arity).map(|i| format!("full[{i}]")).collect();
            helper.push_str(&format!(
                "    if tn == {} {{ return {}({}) }}\n",
                swift_string_literal(name),
                fn_name(name),
                call_args.join(", ")
            ));
        }
        helper.push_str("    _xdie(\"bad closure\")\n}\n\n");
        out.push_str(&helper);
    }
    let scope = EmitScope { defined, decls };
    let has_main = scope.defined.contains("main");
    for op in &module.ops {
        let Some(name) = attr_symbol(context, op, "sym") else {
            continue;
        };
        let name = name.to_string();
        let Some(region) = op.regions.first() else {
            continue; // extern declaration; handled (or rejected) at calls
        };
        let emitted = match structure_region(context, region) {
            Ok(flow) => emit_function(context, &name, region.blocks.as_slice(), &flow, &scope),
            Err(error) => Err(EmitError::Structure(error)),
        };
        match emitted {
            Ok(text) => {
                out.push_str(&text);
                out.push('\n');
            }
            // Without an entry point nothing executes, so an unemittable
            // dead helper (e.g. the Option prelude in an empty program)
            // can be skipped; with `main` every failure stays a hard error.
            // A skipped helper still needs a stub: other emitted helpers
            // may reference it by name (Swift resolves names statically).
            Err(error) => {
                if has_main {
                    return Err(error);
                }
                let arity = region.blocks.first().map_or(0, |block| block.args.len());
                let params: Vec<String> = (0..arity).map(|i| format!("_ _a{i}: XValue")).collect();
                out.push_str(&format!(
                    "func {}({}) -> XValue {{ _xdie(\"unsupported function `{name}`\") }}\n\n",
                    fn_name(&name),
                    params.join(", ")
                ));
            }
        }
    }
    // Entry invocation (top-level code runs after every declaration):
    // initialize globals, call `main` when present, and propagate an
    // integer result to the process exit code.
    out.push_str("\n// entry\n");
    if has_globals {
        out.push_str("_xinit_globals()\n");
    }
    if has_main {
        out.push_str("let __exit = _xfn_main()\nif __exit.tag == XV_INT { exit(Int32(truncatingIfNeeded: __exit.i)) }\nif __exit.tag == XV_FLOAT { exit(Int32(truncatingIfNeeded: _xf2i(__exit.f))) }\n");
    }
    Ok(out)
}

/// [`x_codegen::Backend`] adapter for the Swift XIR emitter, so the driver
/// registry can select it like any other backend. Legalization is the
/// shared `x_xir` target pass (this emitter needs no `x.target` ops);
/// emission clones the context because structuring allocates slot values.
#[derive(Clone, Copy, Debug, Default)]
pub struct SwiftXirBackend;

impl x_codegen::Backend for SwiftXirBackend {
    type Config = ();

    fn capabilities(&self) -> x_codegen::BackendCapabilities {
        x_codegen::BackendCapabilities {
            tier: x_codegen::Tier::Tier2,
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
            primary: Some(x_codegen::Artifact::source("main.swift", &text)),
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
            feature: "linking (source backend; compile the output with swiftc)".to_string(),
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

/// Resolves a type-valued attribute by (uninterned) key name.
fn attr_type_id(context: &Context, op: &Operation, key: &str) -> Option<TypeId> {
    match attr_value(context, op, key) {
        Some(AttrValue::Type(type_id)) => Some(*type_id),
        _ => None,
    }
}

/// Resolves a string-array attribute by (uninterned) key name (empty
/// when absent).
fn attr_string_array(context: &Context, op: &Operation, key: &str) -> Vec<String> {
    match attr_value(context, op, key) {
        Some(AttrValue::StringArray(items)) => items.clone(),
        _ => Vec::new(),
    }
}

/// The aggregate name behind a `*struct T` (or bare `struct T`) type id.
fn struct_type_name(context: &Context, type_id: TypeId) -> Option<String> {
    let ty = context.types.get(type_id)?;
    let ty = match ty {
        Type::Pointer(inner) => context.types.get(*inner)?,
        other => other,
    };
    match ty {
        Type::Struct { name, .. } => context.resolve(*name).map(ToString::to_string),
        _ => None,
    }
}

/// Parses one `x.core.struct` declaration op.
fn struct_decl(context: &Context, op: &Operation) -> Option<StructDecl> {
    let fields_id = attr_type_id(context, op, "fields")?;
    let Type::Tuple(field_ids) = context.types.get(fields_id)?.clone() else {
        return None;
    };
    let field_types: Vec<Type> = field_ids
        .iter()
        .filter_map(|id| context.types.get(*id).cloned())
        .collect();
    Some(StructDecl {
        field_names: attr_string_array(context, op, "field_names"),
        field_types,
        variants: attr_string_array(context, op, "variants"),
    })
}

fn slot_name(slot: ValueId) -> String {
    format!("_s{}", slot.raw())
}

fn value_name(value: ValueId) -> String {
    format!("_v{}", value.raw())
}

/// Swift global variable for a module global referenced by name.
fn global_var(name: &str) -> String {
    let mut out = String::from("_g_");
    for ch in name.chars() {
        if ch.is_ascii_alphanumeric() || ch == '_' {
            out.push(ch);
        } else {
            out.push('_');
        }
    }
    out
}

/// Swift function name for a user function: `_xfn_` prefix keeps names
/// clear of Swift keywords (`new`, `class`, …) and prelude helpers.
fn fn_name(name: &str) -> String {
    let mut out = String::from("_xfn_");
    for ch in name.chars() {
        if ch.is_ascii_alphanumeric() || ch == '_' {
            out.push(ch);
        } else {
            out.push('_');
        }
    }
    out
}

/// Zero-value literal for an aggregate field type at `x.rc.alloc`,
/// recursing into nested aggregates like the executor's `zero_value`
/// (depth-bounded so recursive pointer fields terminate in unit).
fn zero_expr(
    context: &Context,
    decls: &HashMap<String, StructDecl>,
    ty: &Type,
    depth: u32,
) -> String {
    match ty {
        Type::Int(_) => "_xint(0)".to_string(),
        Type::Float(_) => "_xfloat(0.0)".to_string(),
        Type::Bool => "_xbool(false)".to_string(),
        Type::Opaque(symbol) if context.resolve(*symbol) == Some("string") => {
            "_xstr(\"\")".to_string()
        }
        Type::Pointer(inner) if depth < 4 => context.types.get(*inner).map_or_else(
            || "_xunit()".to_string(),
            |inner_ty| zero_expr(context, decls, inner_ty, depth + 1),
        ),
        Type::Struct { name, .. } if depth < 4 => {
            let name = context.resolve(*name).unwrap_or("");
            if decls.contains_key(name) {
                struct_literal(context, decls, name, depth + 1)
            } else {
                "_xunit()".to_string()
            }
        }
        _ => "_xunit()".to_string(),
    }
}

/// `_xstruct_lit(…)` construction for a declared aggregate with
/// zero-initialized fields (see [`zero_expr`]).
fn struct_literal(
    context: &Context,
    decls: &HashMap<String, StructDecl>,
    type_name: &str,
    depth: u32,
) -> String {
    let Some(decl) = decls.get(type_name) else {
        return "_xunit()".to_string();
    };
    let variants: Vec<String> = decl
        .variants
        .iter()
        .map(|v| swift_string_literal(v))
        .collect();
    let field_names: Vec<String> = decl
        .field_names
        .iter()
        .map(|f| swift_string_literal(f))
        .collect();
    let fields: Vec<String> = decl
        .field_types
        .iter()
        .map(|field_ty| zero_expr(context, decls, field_ty, depth))
        .collect();
    let variants_init = if variants.is_empty() {
        "[String]()".to_string()
    } else {
        format!("[{}]", variants.join(", "))
    };
    let names_init = if field_names.is_empty() {
        "[String]()".to_string()
    } else {
        format!("[{}]", field_names.join(", "))
    };
    let values_init = if fields.is_empty() {
        "[XValue]()".to_string()
    } else {
        format!("[{}]", fields.join(", "))
    };
    format!(
        "_xstruct_lit({}, {variants_init}, {names_init}, {values_init})",
        swift_string_literal(type_name)
    )
}

fn emit_function(
    context: &Context,
    name: &str,
    blocks: &[Block],
    flow: &StructuredFlow,
    scope: &EmitScope,
) -> Result<String> {
    // Block arguments read through their slot; every other SSA value keeps
    // its `_v<id>` variable. Swift `XValue` is a reference type, so reads
    // need no clone (mutations go through the shared heap objects).
    let mut arg_slots: HashMap<ValueId, String> = HashMap::new();
    for (block, state) in blocks.iter().zip(flow.states.iter()) {
        for (&arg, slot) in block.args.iter().zip(state.args.iter()) {
            arg_slots.insert(arg, slot_name(*slot));
        }
    }
    // `x.core.global` results read through to the module variable, so
    // every use (load, call operand, store target) sees the live value.
    let mut global_refs: HashMap<ValueId, String> = HashMap::new();
    for block in blocks {
        for op in &block.ops {
            let dialect = context.resolve(op.name.dialect).unwrap_or("");
            let op_name = context.resolve(op.name.op).unwrap_or("");
            if dialect == DIALECT_CORE && op_name == "global" {
                if let (Some(result), Some(global)) =
                    (op.results.first(), attr_symbol(context, op, "name"))
                {
                    global_refs.insert(*result, global_var(global));
                }
            }
        }
    }
    let expr = |value: ValueId| -> String {
        if let Some(global) = global_refs.get(&value) {
            return global.clone();
        }
        arg_slots
            .get(&value)
            .cloned()
            .unwrap_or_else(|| value_name(value))
    };

    let params: Vec<String> = (0..flow.params.len())
        .map(|index| format!("_ _a{index}: XValue"))
        .collect();
    let param_names: Vec<String> = (0..flow.params.len())
        .map(|index| format!("_a{index}"))
        .collect();

    let mut out = String::new();
    out.push_str(&format!(
        "func {}({}) -> XValue {{\n",
        fn_name(name),
        params.join(", ")
    ));

    // Initialize every slot, SSA result, and edge temp (`_xunit()` =
    // undefined) so cross-block uses stay defined regardless of path.
    let mut declared: Vec<String> = Vec::new();
    for slot in flow.states.iter().flat_map(|state| state.args.iter()) {
        declared.push(slot_name(*slot));
    }
    for block in blocks {
        for op in &block.ops {
            for result in &op.results {
                declared.push(value_name(*result));
            }
        }
    }
    for state in &flow.states {
        for index in 0..transition_edge_assignments(&state.transition) {
            declared.push(format!("_t{}_{}", state.block.raw(), index));
        }
        if matches!(state.transition, Transition::Switch { .. }) {
            declared.push(format!("_sw{}", state.block.raw()));
        }
    }
    declared.sort();
    declared.dedup();
    for var in &declared {
        out.push_str(&format!("    var {var}: XValue = _xunit()\n"));
    }
    for (index, slot) in flow.params.iter().enumerate() {
        out.push_str(&format!(
            "    {} = {};\n",
            slot_name(*slot),
            param_names[index]
        ));
    }

    out.push_str("    var _state: Int = 0\n    while true {\n        switch _state {\n");
    for (index, state) in flow.states.iter().enumerate() {
        out.push_str(&format!("        case {index}:\n"));
        for op in &blocks[index].ops {
            emit_op(context, op, &expr, scope, &global_refs, &mut out)?;
        }
        emit_transition(state, &expr, &mut out);
    }
    out.push_str("        default:\n            _xdie(\"bad state\")\n        }\n    }\n}\n");
    Ok(out)
}

/// Maximum edge-assignment count over a state's outgoing edges (the
/// `_t<block>_<i>` temp names are shared across all edges of a block).
fn transition_edge_assignments(transition: &Transition) -> usize {
    match transition {
        Transition::Goto(edge) => edge.assignments.len(),
        Transition::CondBranch {
            then_edge,
            else_edge,
            ..
        } => then_edge.assignments.len().max(else_edge.assignments.len()),
        Transition::Switch { cases, default, .. } => cases
            .iter()
            .map(|(_, edge)| edge.assignments.len())
            .chain(std::iter::once(default.assignments.len()))
            .max()
            .unwrap_or(0),
        Transition::Return { .. } | Transition::Unreachable => 0,
    }
}

fn emit_transition(state: &StructuredState, expr: &dyn Fn(ValueId) -> String, out: &mut String) {
    let assignments = |edge: &Edge, out: &mut String, indent: &str| {
        // Evaluate RHS into temps first (parallel phi semantics).
        let mut temps = Vec::with_capacity(edge.assignments.len());
        for (index, assignment) in edge.assignments.iter().enumerate() {
            let temp = format!("_t{}_{}", state.block.raw(), index);
            out.push_str(&format!("{indent}{temp} = {}\n", expr(assignment.value)));
            temps.push((assignment.slot, temp));
        }
        for (slot, temp) in temps {
            out.push_str(&format!("{indent}{} = {temp}\n", slot_name(slot)));
        }
    };
    match &state.transition {
        Transition::Goto(edge) => {
            assignments(edge, out, "            ");
            out.push_str(&format!("            _state = {}\n", edge.target.index()));
        }
        Transition::CondBranch {
            condition,
            then_edge,
            else_edge,
        } => {
            out.push_str(&format!(
                "            if _xas_bool({}) {{\n",
                expr(*condition)
            ));
            assignments(then_edge, out, "                ");
            out.push_str(&format!(
                "                _state = {}\n",
                then_edge.target.index()
            ));
            out.push_str("            } else {\n");
            assignments(else_edge, out, "                ");
            out.push_str(&format!(
                "                _state = {}\n",
                else_edge.target.index()
            ));
            out.push_str("            }\n");
        }
        Transition::Switch {
            value,
            cases,
            default,
        } => {
            let switch_var = format!("_sw{}", state.block.raw());
            out.push_str(&format!("            {switch_var} = {}\n", expr(*value)));
            for (position, (label, edge)) in cases.iter().enumerate() {
                let branch = if position == 0 { "if" } else { "} else if" };
                out.push_str(&format!(
                    "            {branch} _xas_int({switch_var}) == {label} {{\n"
                ));
                assignments(edge, out, "                ");
                out.push_str(&format!(
                    "                _state = {}\n",
                    edge.target.index()
                ));
            }
            if cases.is_empty() {
                out.push_str("            if true {\n");
            } else {
                out.push_str("            } else {\n");
            }
            assignments(default, out, "                ");
            out.push_str(&format!(
                "                _state = {}\n",
                default.target.index()
            ));
            out.push_str("            }\n");
        }
        Transition::Return { value } => match value {
            Some(value) => out.push_str(&format!("            return {}\n", expr(*value))),
            None => out.push_str("            return _xunit()\n"),
        },
        Transition::Unreachable => {
            out.push_str("            _xdie(\"unreachable\")\n");
        }
    }
}

fn operands(
    op: &Operation,
    expected: usize,
    expr: &dyn Fn(ValueId) -> String,
) -> Result<Vec<String>> {
    if op.operands.len() != expected {
        return Err(EmitError::OperandCount {
            op: "operation".to_string(),
            expected,
        });
    }
    Ok(op.operands.iter().map(|&value| expr(value)).collect())
}

fn emit_op(
    context: &Context,
    op: &Operation,
    expr: &dyn Fn(ValueId) -> String,
    scope: &EmitScope,
    global_refs: &HashMap<ValueId, String>,
    out: &mut String,
) -> Result<()> {
    let dialect = context.resolve(op.name.dialect).unwrap_or("");
    let name = context.resolve(op.name.op).unwrap_or("");
    if dialect == "x.mir" && name == "drop" {
        return Ok(());
    }
    if dialect == "x.mir" && name == "dup" {
        // Perceus dup: Swift values are references (expr already reads the
        // shared object).
        if let (Some(result), Some(&source)) = (op.results.first(), op.operands.first()) {
            out.push_str(&format!(
                "            {} = {}\n",
                value_name(*result),
                expr(source)
            ));
        }
        return Ok(());
    }
    if dialect == "x.rc" && name == "alloc" {
        // Heap aggregates are shared `XStruct` objects tagged with the
        // declared type name (and variant names for enums), fields
        // zero-initialized in decl order.
        let result = op
            .results
            .first()
            .ok_or_else(|| EmitError::UnsupportedOp("x.rc.alloc (missing result)".to_string()))?;
        let type_id = attr_type_id(context, op, "type")
            .ok_or_else(|| EmitError::UnsupportedOp("x.rc.alloc (missing type)".to_string()))?;
        let type_name = struct_type_name(context, type_id).ok_or_else(|| {
            EmitError::UnsupportedOp("x.rc.alloc (not a struct type)".to_string())
        })?;
        if !scope.decls.contains_key(&type_name) {
            return Err(EmitError::UnsupportedOp(format!(
                "x.rc.alloc (undeclared struct `{type_name}`)"
            )));
        }
        out.push_str(&format!(
            "            {} = {}\n",
            value_name(*result),
            struct_literal(context, &scope.decls, &type_name, 0)
        ));
        return Ok(());
    }
    // Global references materialize nothing: `expr` reads them through
    // to the module variable directly.
    if dialect == DIALECT_CORE && name == "global" {
        return Ok(());
    }
    // Legalized `x.target.<arch>.<intrinsic>` ops reuse the intrinsic arms.
    let is_target = dialect == DIALECT_TARGET;
    let name = if is_target {
        name.rsplit('.').next().unwrap_or(name)
    } else {
        name
    };
    if !is_target && dialect != DIALECT_CORE {
        return Err(EmitError::UnsupportedOp(format!("{dialect}.{name}")));
    }
    let target = op
        .results
        .first()
        .map(|result| format!("{} = ", value_name(*result)))
        .unwrap_or_default();
    let statement: String = match name {
        "const" => {
            let literal = match attr_value(context, op, "value") {
                Some(AttrValue::Integer(number)) => format!("_xint({number})"),
                Some(AttrValue::Bool(flag)) => format!("_xbool({flag})"),
                Some(AttrValue::Float(number)) => {
                    format!("_xfloat({})", float_literal(*number))
                }
                Some(AttrValue::String(text)) => {
                    format!("_xstr({})", swift_string_literal(text))
                }
                Some(AttrValue::Unit) => "_xunit()".to_string(),
                _ => {
                    return Err(EmitError::UnsupportedOp(
                        "x.core.const (unsupported value)".to_string(),
                    ));
                }
            };
            format!("{target}{literal}")
        }
        "assign" => {
            let args = operands(op, 1, expr)?;
            format!("{target}{}", args[0])
        }
        "store" => {
            let args = operands(op, 2, expr)?;
            let Some(global) = op.operands.first().and_then(|value| global_refs.get(value)) else {
                return Err(EmitError::UnsupportedOp(
                    "x.core.store (non-global target)".to_string(),
                ));
            };
            format!("{global} = {}", args[1])
        }
        "set_field" => {
            let args = operands(op, 2, expr)?;
            let field = attr_symbol(context, op, "field").ok_or_else(|| {
                EmitError::UnsupportedOp("x.core.set_field (missing field)".to_string())
            })?;
            format!(
                "_xset_field({}, {}, {})",
                args[0],
                swift_string_literal(field),
                args[1]
            )
        }
        "field" => {
            let args = operands(op, 1, expr)?;
            let field = attr_symbol(context, op, "field").ok_or_else(|| {
                EmitError::UnsupportedOp("x.core.field (missing field)".to_string())
            })?;
            format!(
                "{target}_xfield({}, {})",
                args[0],
                swift_string_literal(field)
            )
        }
        "add" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xadd({}, {})", args[0], args[1])
        }
        "sub" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xsub({}, {})", args[0], args[1])
        }
        "mul" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xmul({}, {})", args[0], args[1])
        }
        "div" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xdiv({}, {})", args[0], args[1])
        }
        "rem" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xrem({}, {})", args[0], args[1])
        }
        "bitand" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xbitand({}, {})", args[0], args[1])
        }
        "bitor" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xbitor({}, {})", args[0], args[1])
        }
        "xor" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xxor({}, {})", args[0], args[1])
        }
        "shl" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xshl({}, {})", args[0], args[1])
        }
        "shr" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xshr({}, {})", args[0], args[1])
        }
        "and" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xand({}, {})", args[0], args[1])
        }
        "or" => {
            let args = operands(op, 2, expr)?;
            format!("{target}_xor({}, {})", args[0], args[1])
        }
        "cmp" => {
            let args = operands(op, 2, expr)?;
            let predicate = attr_symbol(context, op, "predicate").unwrap_or("eq");
            match predicate {
                "eq" | "ne" | "lt" | "le" | "gt" | "ge" => format!(
                    "{target}_xbool(_xcmp({predicate:?}, {}, {}))",
                    args[0], args[1]
                ),
                other => {
                    return Err(EmitError::UnsupportedOp(format!("x.core.cmp {other}")));
                }
            }
        }
        "neg" => {
            let args = operands(op, 1, expr)?;
            format!("{target}_xneg({})", args[0])
        }
        "not" => {
            let args = operands(op, 1, expr)?;
            format!("{target}_xnot({})", args[0])
        }
        "bitnot" => {
            let args = operands(op, 1, expr)?;
            format!("{target}_xbitnot({})", args[0])
        }
        "sqrt" | "floor" | "ceil" | "fabs" | "pow" | "abs" if is_target => {
            let count = if name == "pow" { 2 } else { 1 };
            let args = operands(op, count, expr)?;
            let call = match name {
                "fabs" => format!("_xfloat(fabs(_xas_float({})))", args[0]),
                "sqrt" => format!("_xfloat(sqrt(_xas_float({})))", args[0]),
                "floor" => format!("_xfloat(floor(_xas_float({})))", args[0]),
                "ceil" => format!("_xfloat(ceil(_xas_float({})))", args[0]),
                "pow" => format!(
                    "_xfloat(pow(_xas_float({}), _xas_float({})))",
                    args[0], args[1]
                ),
                _ => format!("_xabs({})", args[0]),
            };
            format!("{target}{call}")
        }
        "cast" | "trunc8" | "trunc16" | "trunc32" => {
            // `trunc*` is the selected form of cast (legalize::select_target_casts);
            // it keeps the `to` attribute, so this body applies as-is.
            if name != "cast" && !is_target {
                return Err(EmitError::UnsupportedOp(format!("x.core.{name}")));
            }
            let args = operands(op, 1, expr)?;
            let unsupported = |what: &str| EmitError::UnsupportedOp(format!("x.core.cast {what}"));
            match attr_value(context, op, "to") {
                Some(AttrValue::Type(type_id)) => match context.types.get(*type_id) {
                    Some(x_xir::Type::Int(8)) => format!(
                        "{target}_xint(Int64(Int8(truncatingIfNeeded: _xas_int({}))))",
                        args[0]
                    ),
                    Some(x_xir::Type::Int(16)) => format!(
                        "{target}_xint(Int64(Int16(truncatingIfNeeded: _xas_int({}))))",
                        args[0]
                    ),
                    Some(x_xir::Type::Int(32)) => format!(
                        "{target}_xint(Int64(Int32(truncatingIfNeeded: _xas_int({}))))",
                        args[0]
                    ),
                    Some(x_xir::Type::Int(_)) => {
                        format!("{target}_xint(_xas_int({}))", args[0])
                    }
                    Some(x_xir::Type::Float(_)) => {
                        format!("{target}_xfloat(_xas_float({}))", args[0])
                    }
                    Some(x_xir::Type::Bool) => {
                        format!("{target}_xbool(_xas_bool({}))", args[0])
                    }
                    Some(x_xir::Type::Opaque(sym)) if context.resolve(*sym) == Some("string") => {
                        format!("{target}_xstr(_xas_str({}))", args[0])
                    }
                    _ => return Err(unsupported("(unsupported target type)")),
                },
                _ => return Err(unsupported("(missing target type)")),
            }
        }
        "call" => emit_call(context, op, expr, &target, scope)?,
        other => return Err(EmitError::UnsupportedOp(format!("x.core.{other}"))),
    };
    out.push_str(&format!("            {statement}\n"));
    Ok(())
}

fn emit_call(
    context: &Context,
    op: &Operation,
    expr: &dyn Fn(ValueId) -> String,
    target: &str,
    scope: &EmitScope,
) -> Result<String> {
    let Some(callee) = attr_symbol(context, op, "callee") else {
        // 间接调用：首操作数是闭包对象（`__Closure…`），`_xcall` 按类型
        // 名分发到同名提升函数并传入捕获字段。
        let (callee_expr, rest) = op.operands.split_first().ok_or(EmitError::OperandCount {
            op: "x.core.call (indirect)".to_string(),
            expected: 1,
        })?;
        let rest: Vec<String> = rest.iter().map(|&v| expr(v)).collect();
        let array = if rest.is_empty() {
            "[]".to_string()
        } else {
            format!("[{}]", rest.join(", "))
        };
        return Ok(format!("{target}_xcall({}, {array})", expr(*callee_expr)));
    };
    let callee = callee.to_string();
    let args: Vec<String> = op.operands.iter().map(|&value| expr(value)).collect();
    let joined = args.join(", ");
    let arg_or = |index: usize, fallback: &str| -> String {
        args.get(index)
            .cloned()
            .unwrap_or_else(|| fallback.to_string())
    };
    let unit = "_xunit()";
    Ok(match callee.as_str() {
        "x_from_str" | "x_from_int" | "x_from_bool" | "x_from_float" | "x_from_double"
        | "x_from_ptr" | "x_from_ptr_owned" | "x_as_ptr" => format!("{target}{}", arg_or(0, unit)),
        "x_print" => format!("print(_xas_str({}))", arg_or(0, unit)),
        "puts" => format!("print(_xas_str({}))", arg_or(0, unit)),
        "x_str_concat" => format!("{target}_xconcat({}, {})", arg_or(0, unit), arg_or(1, unit)),
        "strlen" => format!("{target}_xint(_xstrlen({}))", arg_or(0, unit)),
        "sqrt" => format!("{target}_xfloat(sqrt(_xas_float({})))", arg_or(0, unit)),
        "floor" => format!("{target}_xfloat(floor(_xas_float({})))", arg_or(0, unit)),
        "ceil" => format!("{target}_xfloat(ceil(_xas_float({})))", arg_or(0, unit)),
        "fabs" => format!("{target}_xfloat(fabs(_xas_float({})))", arg_or(0, unit)),
        "pow" => {
            let a = arg_or(0, unit);
            let b = arg_or(1, unit);
            format!("{target}_xfloat(pow(_xas_float({a}), _xas_float({b})))")
        }
        "abs" => format!("{target}_xabs({})", arg_or(0, unit)),
        "x_substring" => {
            format!(
                "{target}_xsubstr({}, {}, {})",
                arg_or(0, unit),
                arg_or(1, unit),
                arg_or(2, unit)
            )
        }
        // Dynamic lists are shared heap arrays (identity model); the
        // `x_list_new_kind` element kind is a C-runtime storage hint.
        "x_list_new" | "x_list_new_kind" => {
            format!("{target}_xlist_new()")
        }
        "x_list_push" | "x_list_push_int" | "x_list_push_double" | "x_list_push_str" => {
            let list = arg_or(0, unit);
            let item = arg_or(1, unit);
            match callee.as_str() {
                "x_list_push_int" => format!("_xpush_int({list}, {item})"),
                "x_list_push_double" => format!("_xpush_double({list}, {item})"),
                "x_list_push_str" => format!("_xpush_str({list}, {item})"),
                _ => format!("_xlist_push({list}, {item})"),
            }
        }
        "x_list_len" => format!("{target}_xint(_xlist_len({}))", arg_or(0, unit)),
        "x_list_get" => {
            format!(
                "{target}_xlist_get({}, {})",
                arg_or(0, unit),
                arg_or(1, unit)
            )
        }
        "__index__" => {
            format!("{target}_xidx({}, {})", arg_or(0, unit), arg_or(1, unit))
        }
        "x_map_new" => format!("{target}_xmap_new()"),
        "x_map_put" => {
            format!(
                "_xmap_put({}, {}, {})",
                arg_or(0, unit),
                arg_or(1, unit),
                arg_or(2, unit)
            )
        }
        "x_map_get" => {
            format!(
                "{target}_xmap_get({}, {})",
                arg_or(0, unit),
                arg_or(1, unit)
            )
        }
        "x_map_len" => format!("{target}_xint(_xmap_len({}))", arg_or(0, unit)),
        "x_as_int" => format!("{target}_xint(_xas_int({}))", arg_or(0, unit)),
        "x_as_float" | "x_as_double" => {
            format!("{target}_xfloat(_xas_float({}))", arg_or(0, unit))
        }
        "x_as_bool" => format!("{target}_xbool(_xas_bool({}))", arg_or(0, unit)),
        "x_as_str" | "x_to_str" => {
            format!("{target}_xstr(_xas_str({}))", arg_or(0, unit))
        }
        "x_from_char" => format!("{target}_xchar_of({})", arg_or(0, unit)),
        _ if scope.defined.contains(callee.as_str()) => {
            format!("{target}{}({joined})", fn_name(&callee))
        }
        _ => {
            return Err(EmitError::UnsupportedCallee(callee));
        }
    })
}

/// Swift string literal for `text` (double-quoted; control characters
/// escaped as `\u{XX}`, everything else — including non-ASCII — passed
/// through; swiftc reads sources as UTF-8).
fn swift_string_literal(text: &str) -> String {
    let mut out = String::from("\"");
    for ch in text.chars() {
        match ch {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            c if (c as u32) < 0x20 => out.push_str(&format!("\\u{{{:x}}}", c as u32)),
            c => out.push(c),
        }
    }
    out.push('"');
    out
}

fn float_literal(number: f64) -> String {
    if number.is_nan() {
        "Double.nan".to_string()
    } else if number.is_infinite() {
        if number > 0.0 {
            "Double.infinity".to_string()
        } else {
            "-Double.infinity".to_string()
        }
    } else {
        format!("{number:?}")
    }
}

#[cfg(test)]
mod tests {
    use x_mir::{
        MirBinOp, MirType, SsaBlock, SsaFunction, SsaInstruction, SsaOperand, SsaPhi,
        SsaTerminator, SsaValue, SsaValueKind,
    };
    use x_xir::lower_ssa_function;

    use super::*;

    fn int_value(block: usize, kind: SsaValueKind) -> SsaValue {
        SsaValue {
            ty: MirType::Int(64),
            block,
            kind,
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

    fn run_with_swiftc(source: &str, tag: &str) -> Option<std::process::Output> {
        std::process::Command::new("swiftc")
            .arg("--version")
            .output()
            .ok()?;
        let dir =
            std::env::temp_dir().join(format!("x-xir-swift-test-{}-{tag}", std::process::id()));
        std::fs::create_dir_all(&dir).ok()?;
        let src_path = dir.join("main.swift");
        std::fs::write(&src_path, source).ok()?;
        let exe = dir.join("app");
        let compiled = std::process::Command::new("swiftc")
            .arg(&src_path)
            .arg("-o")
            .arg(&exe)
            .output()
            .ok();
        let compiled = compiled?;
        if !compiled.status.success() {
            let _ = std::fs::remove_dir_all(&dir);
            panic!(
                "swiftc failed: {}\n{}",
                String::from_utf8_lossy(&compiled.stdout),
                String::from_utf8_lossy(&compiled.stderr)
            );
        }
        // Windows swiftc appends `.exe` to the output name.
        let exe = if exe.exists() {
            exe
        } else {
            dir.join("app.exe")
        };
        let output = std::process::Command::new(&exe).output().ok();
        let _ = std::fs::remove_dir_all(&dir);
        output
    }

    #[test]
    fn emitted_diamond_runs_under_swiftc() {
        let mut context = Context::new();
        let op = lower_ssa_function(&mut context, &diamond_ssa()).expect("lowers");
        let mut module = Module::new();
        module.add(op);
        let mut script = emit_module(&mut context, &module).expect("emits");
        // No `main` in this module, so the entry code is empty; swap the
        // entry marker for the probe calls (entry runs last).
        script = script.replace(
            "// entry",
            "print(_xas_int(_xfn_pick(_xint(3), _xint(3))))\nprint(_xas_int(_xfn_pick(_xint(3), _xint(4))))\n// entry",
        );

        let Some(output) = run_with_swiftc(&script, "diamond") else {
            eprintln!("swiftc unavailable; emitted script checked textually only");
            assert!(script.contains("func _xfn_pick("), "{script}");
            return;
        };
        assert!(
            output.status.success(),
            "compiled probe failed: {}",
            String::from_utf8_lossy(&output.stderr)
        );
        assert_eq!(
            String::from_utf8_lossy(&output.stdout).replace("\r\n", "\n"),
            "10\n20\n"
        );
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

    #[test]
    fn selected_trunc_cast_runs_under_swiftc() {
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
        let mut script = emit_module(&mut context, &module).expect("emits");
        script = script.replace(
            "// entry",
            "print(_xas_int(_xfn_narrow(_xint(300))))\n// entry",
        );

        let Some(output) = run_with_swiftc(&script, "trunc") else {
            eprintln!("swiftc unavailable; emitted script checked textually only");
            assert!(script.contains("Int8(truncatingIfNeeded:"), "{script}");
            return;
        };
        assert!(
            output.status.success(),
            "compiled probe failed: {}",
            String::from_utf8_lossy(&output.stderr)
        );
        assert_eq!(
            String::from_utf8_lossy(&output.stdout).replace("\r\n", "\n"),
            "44\n"
        );
    }

    #[test]
    fn selected_cmp_runs_under_swiftc() {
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
        let mut script = emit_module(&mut context, &module).expect("emits");
        // No `main` in this module, so the entry code is empty; swap the
        // entry marker for the probe calls (entry runs last).
        script = script.replace(
            "// entry",
            "print(_xas_int(_xfn_pick(_xint(3), _xint(3))))\nprint(_xas_int(_xfn_pick(_xint(3), _xint(4))))\n// entry",
        );

        let Some(output) = run_with_swiftc(&script, "cmp") else {
            eprintln!("swiftc unavailable; emitted script checked textually only");
            assert!(script.contains("func _xfn_pick("), "{script}");
            return;
        };
        assert!(
            output.status.success(),
            "compiled probe failed: {}",
            String::from_utf8_lossy(&output.stderr)
        );
        assert_eq!(
            String::from_utf8_lossy(&output.stdout).replace("\r\n", "\n"),
            "10\n20\n"
        );
    }

    #[test]
    fn backend_registry_legalizes_and_emits() {
        use x_codegen::BackendRegistry;

        let mut context = Context::new();
        let op = lower_ssa_function(&mut context, &diamond_ssa()).expect("lowers");
        let mut module = Module::new();
        module.add(op);

        let mut registry = BackendRegistry::new();
        registry.register("swift", SwiftXirBackend);
        let backend = registry.get_mut("swift").expect("registered backend");
        backend
            .legalize(
                &mut context,
                &mut module,
                &x_abi::TargetSpec::x86_64_linux(),
            )
            .expect("legalizes");
        let mut out: Vec<u8> = Vec::new();
        let output = backend.emit(&context, &module, &mut out).expect("emits");
        assert!(
            String::from_utf8_lossy(&out).contains("func _xfn_pick("),
            "emitted text missing pick"
        );
        assert_eq!(output.primary.expect("primary artifact").name, "main.swift");
    }
}
