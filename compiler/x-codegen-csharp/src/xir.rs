//! XIR → C# emitter (Tier2 backend; dispatch state-machine form).
//!
//! Emits the [`x_xir::structure_region`] dispatch form — valid for every
//! CFG, including irreducible ones — for the same subset the XIR
//! reference executor and the TypeScript/Python/Rust/C/Java emitters
//! support: scalar ops, direct/indirect (closure) calls, dynamic
//! lists/maps, heap aggregates (`x.rc.alloc`/`set_field`/`field` as
//! shared heap objects), module globals, and print conversions. Values
//! are a generated tagged `XValue` class mirroring the executor's
//! `ExecValue` identity model one-to-one, so its semantics (checked
//! arithmetic, truncating division, index defaults, struct/enum
//! printing) port directly into the prelude helpers; traps throw out
//! of the generated `Main`, which converts them to exit code 1 like
//! the interpreter.
//!
//! The relooper-tree fast path is intentionally not used yet: the
//! dispatch form is always correct. Anything outside the subset is a
//! hard [`EmitError`], never a guess.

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

/// Runtime prelude (the body of `static class Program`, whose `using`
/// directives and opening line the emitter adds around it): the
/// `XValue` identity model plus helpers porting the reference
/// executor's semantics (coercions, checked arithmetic, compare/index
/// defaults, dynamic collections, aggregate field access, `Display`
/// printing). Traps throw via `_xdie`; the generated `Main` catches
/// and exits 1 like the interpreter's runtime errors.
const PRELUDE: &str = r##"    const int XV_INT = 0;
    const int XV_FLOAT = 1;
    const int XV_BOOL = 2;
    const int XV_STR = 3;
    const int XV_CHAR = 4;
    const int XV_UNIT = 5;
    const int XV_LIST = 6;
    const int XV_MAP = 7;
    const int XV_STRUCT = 8;

    sealed class XList {
        public readonly List<XValue> items = new List<XValue>();
    }

    sealed class XMap {
        public readonly List<XValue> keys = new List<XValue>();
        public readonly List<XValue> vals = new List<XValue>();
    }

    sealed class XStruct {
        public string typeName = "";
        public string[] variants = new string[0];
        public string[] fieldNames = new string[0];
        public XValue[] fields = new XValue[0];
    }

    sealed class XValue {
        public int tag;
        public long i;
        public double f;
        public bool b;
        public string s = "";
        public XList l;
        public XMap m;
        public XStruct st;
    }

    static Exception _xdie(string msg) {
        return new Exception(msg);
    }

    static XValue _xint(long v) {
        XValue r = new XValue();
        r.tag = XV_INT;
        r.i = v;
        return r;
    }

    static XValue _xfloat(double v) {
        XValue r = new XValue();
        r.tag = XV_FLOAT;
        r.f = v;
        return r;
    }

    static XValue _xbool(bool v) {
        XValue r = new XValue();
        r.tag = XV_BOOL;
        r.b = v;
        return r;
    }

    static XValue _xstr(string s) {
        XValue r = new XValue();
        r.tag = XV_STR;
        r.s = s;
        return r;
    }

    static XValue _xchar(long cp) {
        if (cp < 0 || cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF)) cp = 0;
        XValue r = new XValue();
        r.tag = XV_CHAR;
        r.i = cp;
        return r;
    }

    static XValue _xunit() {
        XValue r = new XValue();
        r.tag = XV_UNIT;
        return r;
    }

    static XValue _xlist_new() {
        XValue r = new XValue();
        r.tag = XV_LIST;
        r.l = new XList();
        return r;
    }

    static XValue _xmap_new() {
        XValue r = new XValue();
        r.tag = XV_MAP;
        r.m = new XMap();
        return r;
    }

    static XValue _xstruct_lit(string typeName, string[] variants, string[] fieldNames, XValue[] fields) {
        XStruct o = new XStruct();
        o.typeName = typeName;
        o.variants = (string[])variants.Clone();
        o.fieldNames = (string[])fieldNames.Clone();
        o.fields = new XValue[fieldNames.Length];
        for (int i = 0; i < fieldNames.Length; i++) {
            o.fields[i] = i < fields.Length ? fields[i] : _xunit();
        }
        XValue r = new XValue();
        r.tag = XV_STRUCT;
        r.st = o;
        return r;
    }

    static long _xf2i(double f) {
        return (long)f;
    }

    static long _xas_int(XValue v) {
        switch (v.tag) {
        case XV_INT: return v.i;
        case XV_FLOAT: return _xf2i(v.f);
        case XV_BOOL: return v.b ? 1 : 0;
        case XV_CHAR: return v.i;
        default: return 0;
        }
    }

    static double _xas_float(XValue v) {
        switch (v.tag) {
        case XV_FLOAT: return v.f;
        case XV_INT: return (double)v.i;
        case XV_BOOL: return v.b ? 1.0 : 0.0;
        case XV_CHAR: return (double)v.i;
        default: return 0.0;
        }
    }

    static bool _xas_bool(XValue v) {
        switch (v.tag) {
        case XV_BOOL: return v.b;
        case XV_INT: return v.i != 0;
        case XV_FLOAT: return v.f != 0.0;
        default: return false;
        }
    }

    static string _xexpand_exp(string s) {
        int epos = s.IndexOf('E');
        if (epos < 0) epos = s.IndexOf('e');
        if (epos < 0) return s;
        int exp10 = int.Parse(s.Substring(epos + 1), CultureInfo.InvariantCulture);
        var digits = new StringBuilder();
        bool neg = false;
        for (int k = 0; k < epos; k++) {
            char ch = s[k];
            if (ch == '-') neg = true;
            else if (ch >= '0' && ch <= '9') digits.Append(ch);
        }
        string d = digits.ToString();
        int point = exp10 + 1;
        var sb = new StringBuilder();
        if (neg) sb.Append('-');
        if (point >= d.Length) {
            sb.Append(d);
            for (int i = d.Length; i < point; i++) sb.Append('0');
        } else if (point <= 0) {
            sb.Append("0.");
            for (int i = 0; i < -point; i++) sb.Append('0');
            sb.Append(d);
        } else {
            sb.Append(d.Substring(0, point));
            sb.Append('.');
            sb.Append(d.Substring(point));
        }
        return sb.ToString();
    }

    static string _xfmt_f64(double v) {
        if (double.IsNaN(v)) return "NaN";
        if (double.IsInfinity(v)) return v < 0 ? "-inf" : "inf";
        if (v == Math.Truncate(v)) {
            return v.ToString("F1", CultureInfo.InvariantCulture);
        }
        string s = v.ToString("R", CultureInfo.InvariantCulture);
        if (s.IndexOf('E') >= 0 || s.IndexOf('e') >= 0) {
            s = _xexpand_exp(s);
        }
        return s;
    }

    static void _xdisplay(StringBuilder sb, XValue v) {
        switch (v.tag) {
        case XV_INT:
            sb.Append(v.i.ToString(CultureInfo.InvariantCulture));
            break;
        case XV_BOOL:
            sb.Append(v.b ? "true" : "false");
            break;
        case XV_FLOAT:
            sb.Append(_xfmt_f64(v.f));
            break;
        case XV_STR:
            sb.Append(v.s);
            break;
        case XV_CHAR:
            sb.Append(char.ConvertFromUtf32((int)v.i));
            break;
        case XV_UNIT:
            sb.Append("()");
            break;
        case XV_LIST:
            sb.Append('[');
            for (int i = 0; i < v.l.items.Count; i++) {
                if (i > 0) sb.Append(", ");
                _xdisplay(sb, v.l.items[i]);
            }
            sb.Append(']');
            break;
        case XV_MAP:
            sb.Append('{');
            for (int i = 0; i < v.m.keys.Count; i++) {
                if (i > 0) sb.Append(", ");
                _xdisplay(sb, v.m.keys[i]);
                sb.Append(": ");
                _xdisplay(sb, v.m.vals[i]);
            }
            sb.Append('}');
            break;
        case XV_STRUCT: {
            XStruct o = v.st;
            if (o.variants.Length == 0) {
                sb.Append(o.typeName);
                sb.Append('{');
                for (int i = 0; i < o.fieldNames.Length; i++) {
                    if (i > 0) sb.Append(", ");
                    sb.Append(o.fieldNames[i]);
                    sb.Append(": ");
                    _xdisplay(sb, o.fields[i]);
                }
                sb.Append('}');
            } else {
                long tag = o.fields.Length > 0 ? _xas_int(o.fields[0]) : 0;
                string variant = "?";
                if (tag >= 0 && tag < o.variants.Length) variant = o.variants[(int)tag];
                sb.Append(o.typeName);
                sb.Append('.');
                sb.Append(variant);
                bool first = true;
                for (int i = 1; i < o.fields.Length; i++) {
                    if (o.fields[i].tag == XV_UNIT) continue;
                    if (first) {
                        sb.Append('(');
                        first = false;
                    } else {
                        sb.Append(", ");
                    }
                    _xdisplay(sb, o.fields[i]);
                }
                if (!first) sb.Append(')');
            }
            break;
        }
        default:
            break;
        }
    }

    static string _xas_str(XValue v) {
        StringBuilder sb = new StringBuilder();
        _xdisplay(sb, v);
        return sb.ToString();
    }

    static bool _xveq(XValue a, XValue b) {
        if (a.tag != b.tag) return false;
        switch (a.tag) {
        case XV_INT:
        case XV_CHAR:
            return a.i == b.i;
        case XV_FLOAT:
            return a.f == b.f;
        case XV_BOOL:
            return a.b == b.b;
        case XV_STR:
            return a.s == b.s;
        case XV_UNIT:
            return true;
        case XV_LIST:
            if (a.l.items.Count != b.l.items.Count) return false;
            for (int i = 0; i < a.l.items.Count; i++) {
                if (!_xveq(a.l.items[i], b.l.items[i])) return false;
            }
            return true;
        case XV_MAP:
            if (a.m.keys.Count != b.m.keys.Count) return false;
            for (int i = 0; i < a.m.keys.Count; i++) {
                if (!_xveq(a.m.keys[i], b.m.keys[i])) return false;
                if (!_xveq(a.m.vals[i], b.m.vals[i])) return false;
            }
            return true;
        case XV_STRUCT: {
            XStruct x = a.st;
            XStruct y = b.st;
            if (x.typeName != y.typeName) return false;
            if (x.variants.Length != y.variants.Length) return false;
            if (x.fieldNames.Length != y.fieldNames.Length) return false;
            for (int i = 0; i < x.variants.Length; i++) {
                if (x.variants[i] != y.variants[i]) return false;
            }
            for (int i = 0; i < x.fieldNames.Length; i++) {
                if (x.fieldNames[i] != y.fieldNames[i]) return false;
                if (!_xveq(x.fields[i], y.fields[i])) return false;
            }
            return true;
        }
        default:
            return false;
        }
    }

    static bool _xis_float_pair(XValue a, XValue b) {
        bool aok = a.tag == XV_FLOAT || a.tag == XV_INT;
        bool bok = b.tag == XV_FLOAT || b.tag == XV_INT;
        return aok && bok && (a.tag == XV_FLOAT || b.tag == XV_FLOAT);
    }

    static long[] _xints(XValue a, XValue b) {
        if (a.tag != XV_INT || b.tag != XV_INT) throw _xdie("integer operands expected");
        return new long[]{a.i, b.i};
    }

    static XValue _xadd(XValue a, XValue b) {
        if (_xis_float_pair(a, b)) return _xfloat(_xas_float(a) + _xas_float(b));
        long[] p = _xints(a, b);
        return _xint(checked(p[0] + p[1]));
    }

    static XValue _xsub(XValue a, XValue b) {
        if (_xis_float_pair(a, b)) return _xfloat(_xas_float(a) - _xas_float(b));
        long[] p = _xints(a, b);
        return _xint(checked(p[0] - p[1]));
    }

    static XValue _xmul(XValue a, XValue b) {
        if (_xis_float_pair(a, b)) return _xfloat(_xas_float(a) * _xas_float(b));
        long[] p = _xints(a, b);
        return _xint(checked(p[0] * p[1]));
    }

    static XValue _xdiv(XValue a, XValue b) {
        if (_xis_float_pair(a, b)) return _xfloat(_xas_float(a) / _xas_float(b));
        long[] p = _xints(a, b);
        if (p[1] == 0) throw _xdie("division by zero");
        if (p[0] == long.MinValue && p[1] == -1) throw _xdie("integer overflow");
        return _xint(p[0] / p[1]);
    }

    static XValue _xrem(XValue a, XValue b) {
        if (_xis_float_pair(a, b)) return _xfloat(_xas_float(a) % _xas_float(b));
        long[] p = _xints(a, b);
        if (p[1] == 0) throw _xdie("division by zero");
        if (p[0] == long.MinValue && p[1] == -1) throw _xdie("integer overflow");
        return _xint(p[0] % p[1]);
    }

    static XValue _xbitand(XValue a, XValue b) {
        long[] p = _xints(a, b);
        return _xint(p[0] & p[1]);
    }

    static XValue _xbitor(XValue a, XValue b) {
        long[] p = _xints(a, b);
        return _xint(p[0] | p[1]);
    }

    static XValue _xxor(XValue a, XValue b) {
        long[] p = _xints(a, b);
        return _xint(p[0] ^ p[1]);
    }

    static XValue _xshl(XValue a, XValue b) {
        long[] p = _xints(a, b);
        if (p[1] < 0 || p[1] >= 64) throw _xdie("shift overflow");
        return _xint(p[0] << (int)p[1]);
    }

    static XValue _xshr(XValue a, XValue b) {
        long[] p = _xints(a, b);
        if (p[1] < 0 || p[1] >= 64) throw _xdie("shift overflow");
        return _xint(p[0] >> (int)p[1]);
    }

    static XValue _xand(XValue a, XValue b) {
        if (a.tag != XV_BOOL || b.tag != XV_BOOL) throw _xdie("boolean operands expected");
        return _xbool(a.b && b.b);
    }

    static XValue _xor(XValue a, XValue b) {
        if (a.tag != XV_BOOL || b.tag != XV_BOOL) throw _xdie("boolean operands expected");
        return _xbool(a.b || b.b);
    }

    static XValue _xneg(XValue v) {
        if (v.tag == XV_INT) {
            if (v.i == long.MinValue) throw _xdie("integer overflow");
            return _xint(-v.i);
        }
        if (v.tag == XV_FLOAT) return _xfloat(-v.f);
        throw _xdie("integer operand expected");
    }

    static XValue _xnot(XValue v) {
        if (v.tag != XV_BOOL) throw _xdie("boolean operand expected");
        return _xbool(!v.b);
    }

    static XValue _xbitnot(XValue v) {
        if (v.tag != XV_INT) throw _xdie("integer operand expected");
        return _xint(~v.i);
    }

    static XValue _xabs(XValue v) {
        if (v.tag == XV_INT) {
            if (v.i == long.MinValue) throw _xdie("integer overflow");
            return _xint(v.i < 0 ? -v.i : v.i);
        }
        if (v.tag == XV_FLOAT) return _xfloat(Math.Abs(v.f));
        throw _xdie("numeric operand expected");
    }

    static bool _xapply_pred(string pred, int cmp) {
        if (pred == "eq") return cmp == 0;
        if (pred == "ne") return cmp != 0;
        if (pred == "lt") return cmp < 0;
        if (pred == "le") return cmp <= 0;
        if (pred == "gt") return cmp > 0;
        if (pred == "ge") return cmp >= 0;
        throw _xdie("unsupported comparison predicate");
    }

    static int _xu16_next(string s, ref int off) {
        int cp = char.ConvertToUtf32(s, off);
        off += char.IsHighSurrogate(s[off]) ? 2 : 1;
        return cp;
    }

    static int _xstr_cmp(string a, string b) {
        int ia = 0;
        int ib = 0;
        while (ia < a.Length && ib < b.Length) {
            int ca = _xu16_next(a, ref ia);
            int cb = _xu16_next(b, ref ib);
            if (ca != cb) return ca < cb ? -1 : 1;
        }
        if (ia < a.Length) return 1;
        if (ib < b.Length) return -1;
        return 0;
    }

    static bool _xcmp(string pred, XValue a, XValue b) {
        if (a.tag != b.tag) throw _xdie("comparison operands must match");
        switch (a.tag) {
        case XV_INT:
        case XV_CHAR:
            return _xapply_pred(pred, a.i.CompareTo(b.i));
        case XV_STR:
            return _xapply_pred(pred, _xstr_cmp(a.s, b.s));
        case XV_FLOAT: {
            double x = a.f;
            double y = b.f;
            if (pred == "eq") return x == y;
            if (pred == "ne") return x != y;
            if (pred == "lt") return x < y;
            if (pred == "le") return x <= y;
            if (pred == "gt") return x > y;
            if (pred == "ge") return x >= y;
            throw _xdie("unsupported comparison predicate");
        }
        case XV_BOOL:
            if (pred == "eq") return a.b == b.b;
            if (pred == "ne") return a.b != b.b;
            throw _xdie("ordering comparison on booleans");
        default:
            throw _xdie("comparison operands must match");
        }
    }

    static XValue _xfield(XValue obj, string name) {
        if (obj.tag != XV_STRUCT) throw _xdie("field of non-struct");
        XStruct o = obj.st;
        for (int i = 0; i < o.fieldNames.Length; i++) {
            if (o.fieldNames[i] == name) return o.fields[i];
        }
        throw _xdie("unknown field");
    }

    static void _xset_field(XValue obj, string name, XValue val) {
        if (obj.tag != XV_STRUCT) throw _xdie("set_field of non-struct");
        XStruct o = obj.st;
        for (int i = 0; i < o.fieldNames.Length; i++) {
            if (o.fieldNames[i] == name) {
                o.fields[i] = val;
                return;
            }
        }
        throw _xdie("unknown field");
    }

    static long _xlist_len(XValue v) {
        if (v.tag == XV_LIST) return v.l.items.Count;
        if (v.tag == XV_MAP) return v.m.keys.Count;
        return 0;
    }

    static long _xmap_len(XValue v) {
        if (v.tag == XV_MAP) return v.m.keys.Count;
        return 0;
    }

    static XValue _xlist_get(XValue l, XValue i) {
        if (l.tag == XV_LIST && i.tag == XV_INT && i.i >= 0) {
            return i.i < l.l.items.Count ? l.l.items[(int)i.i] : _xint(0);
        }
        return _xint(0);
    }

    static void _xlist_push(XValue l, XValue item) {
        if (l.tag == XV_LIST) l.l.items.Add(item);
    }

    static void _xpush_int(XValue l, XValue v) {
        if (l.tag == XV_LIST) l.l.items.Add(_xint(_xas_int(v)));
    }

    static void _xpush_double(XValue l, XValue v) {
        if (l.tag == XV_LIST) l.l.items.Add(_xfloat(_xas_float(v)));
    }

    static void _xpush_str(XValue l, XValue v) {
        if (l.tag == XV_LIST) l.l.items.Add(v.tag == XV_STR ? _xstr(v.s) : _xstr(""));
    }

    static void _xmap_put(XValue m, XValue k, XValue v) {
        if (m.tag != XV_MAP) return;
        for (int i = 0; i < m.m.keys.Count; i++) {
            if (_xveq(m.m.keys[i], k)) {
                m.m.vals[i] = v;
                return;
            }
        }
        m.m.keys.Add(k);
        m.m.vals.Add(v);
    }

    static XValue _xmap_get(XValue m, XValue k) {
        if (m.tag != XV_MAP) return _xunit();
        for (int i = 0; i < m.m.keys.Count; i++) {
            if (_xveq(m.m.keys[i], k)) return m.m.vals[i];
        }
        return _xunit();
    }

    static int _xu16_cp_count(string s) {
        int n = 0;
        for (int i = 0; i < s.Length; i++) {
            if (char.IsHighSurrogate(s[i]) && i + 1 < s.Length && char.IsLowSurrogate(s[i + 1])) i++;
            n++;
        }
        return n;
    }

    static int _xu16_offset(string s, long idx) {
        int off = 0;
        for (long k = 0; k < idx; k++) {
            if (char.IsHighSurrogate(s[off]) && off + 1 < s.Length && char.IsLowSurrogate(s[off + 1])) off += 2;
            else off += 1;
        }
        return off;
    }

    static XValue _xidx(XValue c, XValue i) {
        if (c.tag == XV_LIST && i.tag == XV_INT && i.i >= 0) {
            return i.i < c.l.items.Count ? c.l.items[(int)i.i] : _xint(0);
        }
        if (c.tag == XV_STR && i.tag == XV_INT) {
            if (i.i < 0) return _xstr("");
            string s = c.s;
            if (i.i >= _xu16_cp_count(s)) return _xstr("");
            int off = _xu16_offset(s, i.i);
            return _xchar(char.ConvertToUtf32(s, off));
        }
        if (c.tag == XV_MAP) return _xmap_get(c, i);
        return _xint(0);
    }

    static long _xindex_of(XValue v) {
        if (v.tag == XV_INT) return v.i;
        if (v.tag == XV_FLOAT) return _xf2i(v.f);
        throw _xdie("integer indices expected");
    }

    static XValue _xsubstr(XValue s, XValue a, XValue b) {
        string text = s.tag == XV_STR ? s.s : "";
        long start = _xindex_of(a);
        long end = _xindex_of(b);
        long n = _xu16_cp_count(text);
        if (start < 0 || end < 0 || start > end || start > n || end > n) return _xstr("");
        int bs = _xu16_offset(text, start);
        int be = _xu16_offset(text, end);
        return _xstr(text.Substring(bs, be - bs));
    }

    static XValue _xchar_of(XValue v) {
        return _xchar(_xas_int(v));
    }

    static XValue _xconcat(XValue a, XValue b) {
        return _xstr(_xas_str(a) + _xas_str(b));
    }

    static long _xstrlen(XValue v) {
        return _xu16_cp_count(_xas_str(v));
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

/// Emits a whole XIR module as executable C# source text (one static
/// `Program` class holding the runtime prelude, the generated
/// `_xfn_*` methods, module globals, and `Main`).
///
/// Functions with bodies are emitted in definition order; extern ops are
/// skipped (their callees are either special-cased inline or rejected).
/// When a `main` function exists, the generated `Main` invokes it and
/// propagates an integer result to the process exit code; without one an
/// empty `Main` keeps the file compilable (nothing executes, exit 0).
/// Traps thrown anywhere below `Main` are caught there and converted to
/// exit code 1, matching the interpreter's runtime errors.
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
        "// generated from XIR by x-codegen-csharp\nusing System;\nusing System.Collections.Generic;\nusing System.Globalization;\nusing System.Text;\n\nstatic class Program {\n",
    );
    out.push_str(PRELUDE);
    // Module-level mutable globals (`x.core.global` at module scope):
    // one static field per global, initialized from the literal `init`
    // attribute (or unit when absent) by `_xinit_globals`, called from
    // `Main` before `_xfn_main` runs.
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
            Some(AttrValue::Integer(number)) => format!("_xint({number}L)"),
            Some(AttrValue::Bool(flag)) => format!("_xbool({flag})"),
            Some(AttrValue::Float(number)) => format!("_xfloat({})", float_literal(*number)),
            Some(AttrValue::String(text)) => {
                format!("_xstr({})", csharp_string_literal(text))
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
            out.push_str(&format!("    static XValue {var};\n"));
        }
        out.push_str("    static void _xinit_globals() {\n");
        for (var, init) in &global_inits {
            out.push_str(&format!("        {var} = {init};\n"));
        }
        out.push_str("    }\n\n");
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
    // helper below (C# needs a static arity, unlike the Python splat).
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
            "    static XValue _xcall(XValue c, XValue[] args) {\n        if (c.tag != XV_STRUCT) throw _xdie(\"bad closure\");\n        XStruct o = c.st;\n        int ncap = Math.Max(0, o.fields.Length - 1);\n        XValue[] full = new XValue[1 + ncap + args.Length];\n        full[0] = c;\n        for (int i = 1; i < o.fields.Length; i++) full[i] = o.fields[i];\n        Array.Copy(args, 0, full, 1 + ncap, args.Length);\n        string tn = o.typeName;\n",
        );
        for name in &closure_names {
            let Some(&arity) = arities.get(name.as_str()) else {
                continue;
            };
            let call_args: Vec<String> = (0..arity).map(|i| format!("full[{i}]")).collect();
            helper.push_str(&format!(
                "        if (tn == {}) return {}({});\n",
                csharp_string_literal(name),
                fn_name(name),
                call_args.join(", ")
            ));
        }
        helper.push_str("        throw _xdie(\"bad closure\");\n    }\n\n");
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
            // may reference it by name (C# resolves names statically).
            Err(error) => {
                if has_main {
                    return Err(error);
                }
                let arity = region.blocks.first().map_or(0, |block| block.args.len());
                let params: Vec<String> = (0..arity).map(|i| format!("XValue _a{i}")).collect();
                out.push_str(&format!(
                    "    static XValue {}({}) {{ throw _xdie(\"unsupported function `{name}`\"); }}\n\n",
                    fn_name(&name),
                    params.join(", ")
                ));
            }
        }
    }
    let utf8_out = "        Console.OutputEncoding = Encoding.UTF8;\n";
    let init_call = if has_globals {
        "        _xinit_globals();\n"
    } else {
        ""
    };
    if has_main {
        out.push_str(&format!(
            "\n    static int Main(string[] args) {{\n{utf8_out}{init_call}        try {{\n            XValue __exit = _xfn_main();\n            if (__exit.tag == XV_INT) return (int)__exit.i;\n            if (__exit.tag == XV_FLOAT) return (int)__exit.f;\n            return 0;\n        }} catch (Exception) {{\n            return 1;\n        }}\n    }}\n"
        ));
    } else {
        out.push_str(&format!(
            "\n    static int Main(string[] args) {{\n{utf8_out}{init_call}        return 0;\n    }}\n"
        ));
    }
    out.push_str("}\n");
    Ok(out)
}

/// [`x_codegen::Backend`] adapter for the C# XIR emitter, so the driver
/// registry can select it like any other backend. Legalization is the
/// shared `x_xir` target pass (this emitter needs no `x.target` ops);
/// emission clones the context because structuring allocates slot values.
#[derive(Clone, Copy, Debug, Default)]
pub struct CSharpXirBackend;

impl x_codegen::Backend for CSharpXirBackend {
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
            primary: Some(x_codegen::Artifact::source("Program.cs", &text)),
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
            feature: "linking (source backend; compile the output with dotnet)".to_string(),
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

/// C# static field for a module global referenced by name.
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

/// C# method name for a user function: `_xfn_` prefix keeps names
/// clear of C# keywords (`new`, `class`, …) and prelude helpers.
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
        .map(|v| csharp_string_literal(v))
        .collect();
    let field_names: Vec<String> = decl
        .field_names
        .iter()
        .map(|f| csharp_string_literal(f))
        .collect();
    let fields: Vec<String> = decl
        .field_types
        .iter()
        .map(|field_ty| zero_expr(context, decls, field_ty, depth))
        .collect();
    let variants_init = if variants.is_empty() {
        "new string[0]".to_string()
    } else {
        format!("new string[]{{{}}}", variants.join(", "))
    };
    let names_init = if field_names.is_empty() {
        "new string[0]".to_string()
    } else {
        format!("new string[]{{{}}}", field_names.join(", "))
    };
    let values_init = if fields.is_empty() {
        "new XValue[0]".to_string()
    } else {
        format!("new XValue[]{{{}}}", fields.join(", "))
    };
    format!(
        "_xstruct_lit({}, {variants_init}, {names_init}, {values_init})",
        csharp_string_literal(type_name)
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
    // its `_v<id>` variable. C# `XValue` is a reference type, so reads
    // need no clone (mutations go through the shared heap objects).
    let mut arg_slots: HashMap<ValueId, String> = HashMap::new();
    for (block, state) in blocks.iter().zip(flow.states.iter()) {
        for (&arg, slot) in block.args.iter().zip(state.args.iter()) {
            arg_slots.insert(arg, slot_name(*slot));
        }
    }
    // `x.core.global` results read through to the module static, so every
    // use (load, call operand, store target) sees the live value.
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
        .map(|index| format!("XValue _a{index}"))
        .collect();
    let param_names: Vec<String> = (0..flow.params.len())
        .map(|index| format!("_a{index}"))
        .collect();

    let mut out = String::new();
    out.push_str(&format!(
        "    static XValue {}({}) {{\n",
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
        out.push_str(&format!("        XValue {var} = _xunit();\n"));
    }
    for (index, slot) in flow.params.iter().enumerate() {
        out.push_str(&format!(
            "        {} = {};\n",
            slot_name(*slot),
            param_names[index]
        ));
    }

    out.push_str(
        "        int _state = 0;\n        while (true) {\n            switch (_state) {\n",
    );
    for (index, state) in flow.states.iter().enumerate() {
        out.push_str(&format!("            case {index}: {{\n"));
        for op in &blocks[index].ops {
            emit_op(context, op, &expr, scope, &global_refs, &mut out)?;
        }
        emit_transition(state, &expr, &mut out);
        // `break` only when the transition falls through to the next case
        // test; Return and Unreachable cases exit/throw directly (C#
        // forbids falling out of a switch section any other way).
        if matches!(
            state.transition,
            Transition::Goto(_) | Transition::CondBranch { .. } | Transition::Switch { .. }
        ) {
            out.push_str("                break;\n");
        }
        out.push_str("            }\n");
    }
    out.push_str(
        "            default: throw _xdie(\"bad state\");\n            }\n        }\n    }\n",
    );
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
            out.push_str(&format!("{indent}{temp} = {};\n", expr(assignment.value)));
            temps.push((assignment.slot, temp));
        }
        for (slot, temp) in temps {
            out.push_str(&format!("{indent}{} = {temp};\n", slot_name(slot)));
        }
    };
    match &state.transition {
        Transition::Goto(edge) => {
            assignments(edge, out, "                ");
            out.push_str(&format!(
                "                _state = {};\n",
                edge.target.index()
            ));
        }
        Transition::CondBranch {
            condition,
            then_edge,
            else_edge,
        } => {
            out.push_str(&format!(
                "                if (_xas_bool({})) {{\n",
                expr(*condition)
            ));
            assignments(then_edge, out, "                    ");
            out.push_str(&format!(
                "                    _state = {};\n",
                then_edge.target.index()
            ));
            out.push_str("                } else {\n");
            assignments(else_edge, out, "                    ");
            out.push_str(&format!(
                "                    _state = {};\n",
                else_edge.target.index()
            ));
            out.push_str("                }\n");
        }
        Transition::Switch {
            value,
            cases,
            default,
        } => {
            let switch_var = format!("_sw{}", state.block.raw());
            out.push_str(&format!(
                "                {switch_var} = {};\n",
                expr(*value)
            ));
            for (position, (label, edge)) in cases.iter().enumerate() {
                let branch = if position == 0 { "if" } else { "} else if" };
                out.push_str(&format!(
                    "                {branch} (_xas_int({switch_var}) == {label}) {{\n"
                ));
                assignments(edge, out, "                    ");
                out.push_str(&format!(
                    "                    _state = {};\n",
                    edge.target.index()
                ));
            }
            if cases.is_empty() {
                out.push_str("                if (true) {\n");
            } else {
                out.push_str("                } else {\n");
            }
            assignments(default, out, "                    ");
            out.push_str(&format!(
                "                    _state = {};\n",
                default.target.index()
            ));
            out.push_str("                }\n");
        }
        Transition::Return { value } => match value {
            Some(value) => out.push_str(&format!("                return {};\n", expr(*value))),
            None => out.push_str("                return _xunit();\n"),
        },
        Transition::Unreachable => {
            out.push_str("                throw _xdie(\"unreachable\");\n");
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
        // Perceus dup: C# values are references (expr already reads the
        // shared object).
        if let (Some(result), Some(&source)) = (op.results.first(), op.operands.first()) {
            out.push_str(&format!(
                "                {} = {};\n",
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
            "                {} = {};\n",
            value_name(*result),
            struct_literal(context, &scope.decls, &type_name, 0)
        ));
        return Ok(());
    }
    // Global references materialize nothing: `expr` reads them through
    // to the module static directly.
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
                Some(AttrValue::Integer(number)) => format!("_xint({number}L)"),
                Some(AttrValue::Bool(flag)) => format!("_xbool({flag})"),
                Some(AttrValue::Float(number)) => {
                    format!("_xfloat({})", float_literal(*number))
                }
                Some(AttrValue::String(text)) => {
                    format!("_xstr({})", csharp_string_literal(text))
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
                csharp_string_literal(field),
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
                csharp_string_literal(field)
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
                "fabs" => format!("_xfloat(Math.Abs(_xas_float({})))", args[0]),
                "sqrt" => format!("_xfloat(Math.Sqrt(_xas_float({})))", args[0]),
                "floor" => format!("_xfloat(Math.Floor(_xas_float({})))", args[0]),
                "ceil" => format!("_xfloat(Math.Ceiling(_xas_float({})))", args[0]),
                "pow" => format!(
                    "_xfloat(Math.Pow(_xas_float({}), _xas_float({})))",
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
                    Some(x_xir::Type::Int(8)) => {
                        format!("{target}_xint((sbyte) _xas_int({}))", args[0])
                    }
                    Some(x_xir::Type::Int(16)) => {
                        format!("{target}_xint((short) _xas_int({}))", args[0])
                    }
                    Some(x_xir::Type::Int(32)) => {
                        format!("{target}_xint((int) _xas_int({}))", args[0])
                    }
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
    out.push_str(&format!("                {statement};\n"));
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
            "new XValue[0]".to_string()
        } else {
            format!("new XValue[]{{{}}}", rest.join(", "))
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
        "x_print" => format!("Console.WriteLine(_xas_str({}))", arg_or(0, unit)),
        "puts" => format!("Console.WriteLine(_xas_str({}))", arg_or(0, unit)),
        "x_str_concat" => format!("{target}_xconcat({}, {})", arg_or(0, unit), arg_or(1, unit)),
        "strlen" => format!("{target}_xint(_xstrlen({}))", arg_or(0, unit)),
        "sqrt" => format!(
            "{target}_xfloat(Math.Sqrt(_xas_float({})))",
            arg_or(0, unit)
        ),
        "floor" => format!(
            "{target}_xfloat(Math.Floor(_xas_float({})))",
            arg_or(0, unit)
        ),
        "ceil" => format!(
            "{target}_xfloat(Math.Ceiling(_xas_float({})))",
            arg_or(0, unit)
        ),
        "fabs" => format!("{target}_xfloat(Math.Abs(_xas_float({})))", arg_or(0, unit)),
        "pow" => {
            let a = arg_or(0, unit);
            let b = arg_or(1, unit);
            format!("{target}_xfloat(Math.Pow(_xas_float({a}), _xas_float({b})))")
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

/// C# string literal for `text` (double-quoted; control characters and
/// every non-ASCII character escaped as `\uXXXX` UTF-16 units, so the
/// output is pure ASCII and never depends on the compiler's assumed
/// source encoding).
fn csharp_string_literal(text: &str) -> String {
    let mut out = String::from("\"");
    for ch in text.chars() {
        match ch {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            c if (c as u32) < 0x20 => out.push_str(&format!("\\u{:04x}", c as u32)),
            c if (c as u32) <= 0xFFFF => {
                if (c as u32) > 0x7E {
                    out.push_str(&format!("\\u{:04x}", c as u32));
                } else {
                    out.push(c);
                }
            }
            c => {
                let v = c as u32 - 0x1_0000;
                out.push_str(&format!(
                    "\\u{:04x}\\u{:04x}",
                    0xD800 + (v >> 10),
                    0xDC00 + (v & 0x3FF)
                ));
            }
        }
    }
    out.push('"');
    out
}

fn float_literal(number: f64) -> String {
    if number.is_nan() {
        "double.NaN".to_string()
    } else if number.is_infinite() {
        if number > 0.0 {
            "double.PositiveInfinity".to_string()
        } else {
            "double.NegativeInfinity".to_string()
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

    fn scaffold_csproj(major: u64) -> String {
        format!(
            "<Project Sdk=\"Microsoft.NET.Sdk\">\n  <PropertyGroup>\n    <OutputType>Exe</OutputType>\n    <TargetFramework>net{major}.0</TargetFramework>\n    <ImplicitUsings>disable</ImplicitUsings>\n    <Nullable>disable</Nullable>\n    <AssemblyName>XConformanceApp</AssemblyName>\n  </PropertyGroup>\n</Project>\n"
        )
    }

    fn run_with_dotnet(source: &str, tag: &str) -> Option<std::process::Output> {
        let version = std::process::Command::new("dotnet")
            .arg("--version")
            .output()
            .ok()?;
        let version_text = String::from_utf8_lossy(&version.stdout);
        let major: u64 = version_text.trim().split('.').next()?.trim().parse().ok()?;
        let dir =
            std::env::temp_dir().join(format!("x-xir-csharp-test-{}-{tag}", std::process::id()));
        std::fs::create_dir_all(&dir).ok()?;
        std::fs::write(dir.join("Program.cs"), source).ok()?;
        std::fs::write(dir.join("XConformanceApp.csproj"), scaffold_csproj(major)).ok()?;
        let out_dir = dir.join("out");
        let built = std::process::Command::new("dotnet")
            .arg("build")
            .arg(&dir)
            .arg("-o")
            .arg(&out_dir)
            .arg("--nologo")
            .arg("-v")
            .arg("q")
            .arg("-p:NuGetAudit=false")
            .output()
            .ok();
        let built = built?;
        if !built.status.success() {
            let _ = std::fs::remove_dir_all(&dir);
            panic!(
                "dotnet build failed: {}\n{}",
                String::from_utf8_lossy(&built.stdout),
                String::from_utf8_lossy(&built.stderr)
            );
        }
        let output = std::process::Command::new("dotnet")
            .arg(out_dir.join("XConformanceApp.dll"))
            .output()
            .ok();
        let _ = std::fs::remove_dir_all(&dir);
        output
    }

    #[test]
    fn emitted_diamond_runs_under_dotnet() {
        let mut context = Context::new();
        let op = lower_ssa_function(&mut context, &diamond_ssa()).expect("lowers");
        let mut module = Module::new();
        module.add(op);
        let mut script = emit_module(&mut context, &module).expect("emits");
        // No `main` in this module, so the emitter adds an empty one;
        // swap its body for the probe calls.
        script = script.replace(
            "    static int Main(string[] args) {\n        Console.OutputEncoding = Encoding.UTF8;\n        return 0;\n    }",
            "    static int Main(string[] args) { Console.WriteLine(_xas_int(_xfn_pick(_xint(3L), _xint(3L)))); Console.WriteLine(_xas_int(_xfn_pick(_xint(3L), _xint(4L)))); return 0; }",
        );

        let Some(output) = run_with_dotnet(&script, "diamond") else {
            eprintln!("dotnet unavailable; emitted script checked textually only");
            assert!(script.contains("static XValue _xfn_pick("), "{script}");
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
    fn selected_trunc_cast_runs_under_dotnet() {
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
            "    static int Main(string[] args) {\n        Console.OutputEncoding = Encoding.UTF8;\n        return 0;\n    }",
            "    static int Main(string[] args) { Console.WriteLine(_xas_int(_xfn_narrow(_xint(300L)))); return 0; }",
        );

        let Some(output) = run_with_dotnet(&script, "trunc") else {
            eprintln!("dotnet unavailable; emitted script checked textually only");
            assert!(script.contains("static XValue _xfn_narrow("), "{script}");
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
    fn selected_cmp_runs_under_dotnet() {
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
        // No `main` in this module, so the emitter adds an empty one;
        // swap its body for the probe calls.
        script = script.replace(
            "    static int Main(string[] args) {\n        Console.OutputEncoding = Encoding.UTF8;\n        return 0;\n    }",
            "    static int Main(string[] args) { Console.WriteLine(_xas_int(_xfn_pick(_xint(3L), _xint(3L)))); Console.WriteLine(_xas_int(_xfn_pick(_xint(3L), _xint(4L)))); return 0; }",
        );

        let Some(output) = run_with_dotnet(&script, "cmp") else {
            eprintln!("dotnet unavailable; emitted script checked textually only");
            assert!(script.contains("static XValue _xfn_pick("), "{script}");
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
        registry.register("csharp", CSharpXirBackend);
        let backend = registry.get_mut("csharp").expect("registered backend");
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
            String::from_utf8_lossy(&out).contains("static XValue _xfn_pick("),
            "emitted text missing pick"
        );
        assert_eq!(output.primary.expect("primary artifact").name, "Program.cs");
    }
}
