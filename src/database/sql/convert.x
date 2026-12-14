// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Type conversions for Scan.

// Translated from go1.27.5 src/database/sql/convert.go
module sql

import bytes
import database.sql.driver
import database.sql.internal
import errors
import fmt
import reflect
import strconv
import time
import unicode
import unicode.utf8
import unsafe as _
import uuid

//go:linkname err_nil_ptr database/sql.errNilPtr
let err_nil_ptr = errors::new("destination pointer is nil")

//go:linkname describe_named_value database/sql.describeNamedValue
function describe_named_value(nv: &driver::NamedValue) -> string {
    if nv.name.length() == 0 {
        return fmt::sprintf("$%d", nv.ordinal)
    }
    return fmt::sprintf("with name %q", nv.name)
}

//go:linkname validate_named_value_name database/sql.validateNamedValueName
function validate_named_value_name(name: string) -> Error {
    if name.length() == 0 {
        return nil
    }
    let (r, _) = utf8::decode_rune_in_string(name)
    if unicode::is_letter(r) {
        return nil
    }
    return fmt::errorf("name %q does not begin with a letter", name)
}

// CcChecker wraps the driver.ColumnConverter and allows it to be used
// as if it were a NamedValueChecker. If the driver ColumnConverter
// is not present then the NamedValueChecker will return driver.ErrSkip.
struct CcChecker {
    cci: driver::ColumnConverter,
    want: integer,
}

export function (c: CcChecker).check_named_value(mutable nv: &driver::NamedValue) -> Error {
    if c.cci == nil {
        return driver::err_skip
    }
    let index = nv.ordinal - 1
    if c.want >= 0 and c.want <= index {
        return nil
    }
    {
        let (vr, ok) = try_as<driver::Valuer>(nv.value)
        if ok {
            let (sv, err) = call_valuer_value(vr)
            if err != nil {
                return err
            }
            if not driver::is_value(sv) {
                return fmt::errorf("non-subset type %T returned from Value", sv)
            }
            nv.value = sv
        }
    }
    let mutable err: Error = nil
    let arg = nv.value
    (nv.value, err) = c.cci.column_converter(index).convert_value(arg)
    if err != nil {
        return err
    }
    if not driver::is_value(nv.value) {
        return fmt::errorf("driver ColumnConverter error converted %T to unsupported type %T", arg, nv.value)
    }
    return nil
}

//go:linkname default_check_named_value database/sql.defaultCheckNamedValue
// default_check_named_value wraps the default ColumnConverter to have the same
// function signature as the CheckNamedValue in the driver.NamedValueChecker
// interface.
function default_check_named_value(mutable nv: &driver::NamedValue) -> Error {
    let mutable err: Error = nil
    (nv.value, err) = driver::default_parameter_converter.convert_value(nv.value)
    return err
}

//go:linkname driver_args_conn_locked database/sql.driverArgsConnLocked
// driver_args_conn_locked converts arguments from callers of Stmt.Exec and
// Stmt.Query into driver Values.
// The statement ds may be nil, if no statement is available.
// ci must be locked.
function driver_args_conn_locked(ci: driver::Conn, ds: &DriverStmt, args: [any]) -> ([driver::NamedValue], Error) {
    let mutable nvargs = ([driver::NamedValue])::with_length(args.length())
    let mutable want = -1
    let mutable si: driver::Stmt = nil
    let mutable cc = CcChecker {}
    if ds != nil {
        si = ds.si
        want = ds.si.num_input()
        cc.want = want
    }
    let (mutable nvc, mutable ok) = try_as<driver::NamedValueChecker>(si)
    if not ok {
        (nvc, _) = try_as<driver::NamedValueChecker>(ci)
    }
    let mutable cci: driver::ColumnConverter = nil
    (cci, ok) = try_as<driver::ColumnConverter>(si)
    if ok {
        cc.cci = cci
    }
    let mutable err: Error = nil
    let mutable n: integer = 0
    for arg in args {
        let mutable nv = &nvargs[n]
        {
            let (np, ok) = try_as<NamedArg>(arg)
            if ok {
                {
                    err = validate_named_value_name(np.name)
                    if err != nil {
                        return (nil, err)
                    }
                }
                arg = np.value
                nv.name = np.name
            }
        }
        nv.ordinal = n + 1
        nv.value = arg
        let mutable checker = default_check_named_value
        let mutable next_cc = false
        when {
            nvc != nil => {
                next_cc = cci != nil
                checker = nvc.check_named_value
            }
            cci != nil => {
                checker = cc.check_named_value
            }
        }
        label 'next_check:
        err = checker(nv)
        when err is {
            nil => {
                n += 1
                continue
            }
            driver::err_remove_argument => {
                nvargs = nvargs[..<nvargs.length() - 1]
                continue
            }
            driver::err_skip => {
                if next_cc {
                    next_cc = false
                    checker = cc.check_named_value
                } else {
                    checker = default_check_named_value
                }
                jump 'next_check
            }
            _ => {
                return (nil, fmt::errorf("sql: converting argument %s type: %w", describe_named_value(nv), err))
            }
        }
    }
    if want != -1 and nvargs.length() != want {
        return (nil, fmt::errorf("sql: expected %d arguments, got %d", want, nvargs.length()))
    }
    return (nvargs, nil)
}

// convert_assign_inner is the same as convertAssignRows, but without the optional
// rows argument.
// convertAssign should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - ariga.io/entcache
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname convert_assign_inner database/sql.convertAssign
function convert_assign_inner(dest: any, src: any) -> Error {
    return convert_assign_rows(dest, src, nil)
}

//go:linkname convert_assign database/sql.ConvertAssign
// convert_assign copies the value in src to the value pointed at by dest.
// See the documentation on `Rows.scan` for details on conversions.
// dest must be a pointer or must implement `Scanner`.
// Implementations of `driver::RowsColumnScanner` should pass through
// their `driver::ScanContext` parameter.
// In other cases, pass driver.ScanContext{} as the context.
// ConvertAssign is intended for use by driver implementations.
// Most users should not need to use it directly.
export function convert_assign(scan_ctx: driver::ScanContext, dest: any, src: driver::Value) -> Error {
    let (rows, _) = try_as<&Rows>(internal::scan_context_value(scan_ctx as internal::ScanContext))
    return convert_assign_rows(dest, src, rows)
}

//go:linkname convert_assign_rows database/sql.convertAssignRows
// convert_assign_rows copies to dest the value in src, converting it if possible.
// An error is returned if the copy would result in loss of information.
// dest should be a pointer type. If rows is passed in, the rows will
// be used as the parent for any cursor values converted from a
// driver.Rows to a *Rows.
function convert_assign_rows(dest: any, src: any, mutable rows: &Rows) -> Error {
    when src is {
        string as s => {
            when dest is {
                &string as d => {
                    if d == nil {
                        return err_nil_ptr
                    }
                    *d = s
                    return nil
                }
                &[byte] as d => {
                    if d == nil {
                        return err_nil_ptr
                    }
                    *d = s as [byte]
                    return nil
                }
                &RawBytes as d => {
                    if d == nil {
                        return err_nil_ptr
                    }
                    *d = rows.setrawbuf(rows.rawbuf().extend(s))
                    return nil
                }
                &uuid::UUID as d => {
                    if d == nil {
                        return err_nil_ptr
                    }
                    let (u, err) = uuid::parse(s)
                    if err != nil {
                        return fmt::errorf("converting driver.Value type string (%q) to a UUID: %v", s, err)
                    }
                    *d = u
                    return nil
                }
            }
        }
        [byte] as s => {
            when dest is {
                &string as d => {
                    if d == nil {
                        return err_nil_ptr
                    }
                    *d = s as string
                    return nil
                }
                &any as d => {
                    if d == nil {
                        return err_nil_ptr
                    }
                    *d = bytes::clone(s)
                    return nil
                }
                &[byte] as d => {
                    if d == nil {
                        return err_nil_ptr
                    }
                    *d = bytes::clone(s)
                    return nil
                }
                &RawBytes as d => {
                    if d == nil {
                        return err_nil_ptr
                    }
                    *d = s
                    return nil
                }
                &uuid::UUID as d => {
                    if d == nil {
                        return err_nil_ptr
                    }
                    if s.length() == (*d).length() {
                        (*d)[..].copy_from(s)
                        return nil
                    }
                    let mutable u: uuid::UUID = uuid::UUID::zero()
                    let err = u.unmarshal_text(s)
                    if err != nil {
                        return fmt::errorf("converting driver.Value type []byte (%q) to a UUID: %v", s, err)
                    }
                    *d = u
                    return nil
                }
            }
        }
        time::Time as s => {
            when dest is {
                &time::Time as d => {
                    *d = s
                    return nil
                }
                &string as d => {
                    *d = s.format(time::RFC3339_NANO)
                    return nil
                }
                &[byte] as d => {
                    if d == nil {
                        return err_nil_ptr
                    }
                    *d = s.append_format(([byte])::with_capacity(time::RFC3339_NANO.length()), time::RFC3339_NANO)
                    return nil
                }
                &RawBytes as d => {
                    if d == nil {
                        return err_nil_ptr
                    }
                    *d = rows.setrawbuf(s.append_format(rows.rawbuf(), time::RFC3339_NANO))
                    return nil
                }
            }
        }
        DecimalDecompose as s => {
            when dest is {
                DecimalCompose as d => {
                    return d.compose(s.decompose(nil))
                }
            }
        }
        nil => {
            when dest is {
                &any as d => {
                    if d == nil {
                        return err_nil_ptr
                    }
                    *d = nil
                    return nil
                }
                &[byte] as d => {
                    if d == nil {
                        return err_nil_ptr
                    }
                    *d = nil
                    return nil
                }
                &RawBytes as d => {
                    if d == nil {
                        return err_nil_ptr
                    }
                    *d = nil
                    return nil
                }
            }
        }
        driver::Rows as s => {
            let (mutable d, ok) = try_as<&Rows>(dest)
            if ok {
                if d == nil {
                    return err_nil_ptr
                }
                if rows == nil {
                    return errors::new("invalid context to convert cursor rows, missing parent *Rows")
                }
                *d = Rows { dc: rows.dc, release_conn: function(_: Error) {
                }, rowsi: s }
                let parent_cancel = rows.cancel
                rows.cancel = function() {
                    d.close_inner(rows.lasterr)
                    if parent_cancel != nil {
                        parent_cancel()
                    }
                }
                return nil
            }
        }
    }
    let mutable sv = reflect::Value {}
    when dest is {
        &string as d => {
            sv = reflect::value_of(src)
            when sv.kind() is {
                reflect::BOOL | reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 | reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::FLOAT32 | reflect::FLOAT64 => {
                    *d = as_string(src)
                    return nil
                }
            }
        }
        &[byte] as d => {
            sv = reflect::value_of(src)
            {
                let (b, ok) = as_bytes(nil, sv)
                if ok {
                    *d = b
                    return nil
                }
            }
        }
        &RawBytes as d => {
            sv = reflect::value_of(src)
            {
                let (b, ok) = as_bytes(rows.rawbuf(), sv)
                if ok {
                    *d = rows.setrawbuf(b)
                    return nil
                }
            }
        }
        &boolean as d => {
            let (bv, err) = driver::bool_val.convert_value(src)
            if err == nil {
                *d = assert_as<boolean>(bv)
            }
            return err
        }
        &any as d => {
            *d = src
            return nil
        }
    }
    {
        let (scanner, ok) = try_as<Scanner>(dest)
        if ok {
            return scanner.scan(src)
        }
    }
    let dpv = reflect::value_of(dest)
    if dpv.kind() != reflect::POINTER {
        return errors::new("destination not a pointer")
    }
    if dpv.is_nil() {
        return err_nil_ptr
    }
    if not sv.is_valid() {
        sv = reflect::value_of(src)
    }
    let dv = reflect::indirect(dpv)
    if sv.is_valid() and sv.type().assignable_to(dv.type()) {
        when src is {
            [byte] as b => {
                dv.set(reflect::value_of(bytes::clone(b)))
            }
            _ => {
                dv.set(sv)
            }
        }
        return nil
    }
    if dv.kind() == sv.kind() and sv.type().convertible_to(dv.type()) {
        dv.set(sv.convert(dv.type()))
        return nil
    }
    when dv.kind() is {
        reflect::POINTER => {
            if src == nil {
                dv.set_zero()
                return nil
            }
            dv.set(reflect::new(dv.type().elem()))
            return convert_assign_rows(dv.interface(), src, rows)
        }
        reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
            if src == nil {
                return fmt::errorf("converting NULL to %s is unsupported", dv.kind())
            }
            let s = as_string(src)
            let (i64, mutable err) = strconv::parse_int(s, 10, dv.type().bits())
            if err != nil {
                err = strconv_err(err)
                return fmt::errorf("converting driver.Value type %T (%q) to a %s: %v", src, s, dv.kind(), err)
            }
            dv.set_int(i64)
            return nil
        }
        reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 => {
            if src == nil {
                return fmt::errorf("converting NULL to %s is unsupported", dv.kind())
            }
            let s = as_string(src)
            let (u64, mutable err) = strconv::parse_uint(s, 10, dv.type().bits())
            if err != nil {
                err = strconv_err(err)
                return fmt::errorf("converting driver.Value type %T (%q) to a %s: %v", src, s, dv.kind(), err)
            }
            dv.set_uint(u64)
            return nil
        }
        reflect::FLOAT32 | reflect::FLOAT64 => {
            if src == nil {
                return fmt::errorf("converting NULL to %s is unsupported", dv.kind())
            }
            let s = as_string(src)
            let (f64, mutable err) = strconv::parse_float(s, dv.type().bits())
            if err != nil {
                err = strconv_err(err)
                return fmt::errorf("converting driver.Value type %T (%q) to a %s: %v", src, s, dv.kind(), err)
            }
            dv.set_float(f64)
            return nil
        }
        reflect::STRING => {
            if src == nil {
                return fmt::errorf("converting NULL to %s is unsupported", dv.kind())
            }
            when src is {
                string as v => {
                    dv.set_string(v)
                    return nil
                }
                [byte] as v => {
                    dv.set_string(v as string)
                    return nil
                }
            }
        }
    }
    return fmt::errorf("unsupported Scan, storing driver.Value type %T into type %T", src, dest)
}

//go:linkname strconv_err database/sql.strconvErr
function strconv_err(err: Error) -> Error {
    {
        let (ne, ok) = try_as<&strconv::NumError>(err)
        if ok {
            return ne.err
        }
    }
    return err
}

//go:linkname as_string database/sql.asString
function as_string(src: any) -> string {
    when src is {
        string as v => {
            return v
        }
        [byte] as v => {
            return v as string
        }
    }
    let rv = reflect::value_of(src)
    when rv.kind() is {
        reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
            return strconv::format_int(rv.int(), 10)
        }
        reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 => {
            return strconv::format_uint(rv.uint(), 10)
        }
        reflect::FLOAT64 => {
            return strconv::format_float(rv.float(), 'g', -1, 64)
        }
        reflect::FLOAT32 => {
            return strconv::format_float(rv.float(), 'g', -1, 32)
        }
        reflect::BOOL => {
            return strconv::format_bool(rv.bool())
        }
    }
    return fmt::sprintf("%v", src)
}

//go:linkname as_bytes database/sql.asBytes
function as_bytes(buf: [byte], rv: reflect::Value) -> ([byte], boolean) {
    let b: [byte] = nil
    let ok: boolean = false
    when rv.kind() is {
        reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
            return (strconv::append_int(buf, rv.int(), 10), true)
        }
        reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 => {
            return (strconv::append_uint(buf, rv.uint(), 10), true)
        }
        reflect::FLOAT32 => {
            return (strconv::append_float(buf, rv.float(), 'g', -1, 32), true)
        }
        reflect::FLOAT64 => {
            return (strconv::append_float(buf, rv.float(), 'g', -1, 64), true)
        }
        reflect::BOOL => {
            return (strconv::append_bool(buf, rv.bool()), true)
        }
        reflect::STRING => {
            let s = rv.string()
            return (buf.extend(s), true)
        }
    }
    return (b, ok)
}

//go:linkname valuer_reflect_type database/sql.valuerReflectType
let valuer_reflect_type = reflect::type_for<driver::Valuer>()

//go:linkname call_valuer_value database/sql.callValuerValue
// call_valuer_value returns vr.Value(), with one exception:
// If vr.Value is an auto-generated method on a pointer type and the
// pointer is nil, it would panic at runtime in the panicwrap
// method. Treat it like nil instead.
// Issue 8415.
// This is so people can implement driver.Value on value types and
// still use nil pointers to those types to mean nil/NULL, just like
// string/*string.
// This function is mirrored in the database/sql/driver package.
function call_valuer_value(vr: driver::Valuer) -> (driver::Value, Error) {
    {
        let rv = reflect::value_of(vr)
        if rv.kind() == reflect::POINTER and rv.is_nil() and rv.type().elem().implements(valuer_reflect_type) {
            return (nil, nil)
        }
    }
    return vr.value()
}

// Decimal composes or decomposes a decimal value to and from individual parts.
// There are four parts: a boolean negative flag, a form byte with three possible states
// (finite=0, infinite=1, NaN=2), a base-2 big-endian integer
// coefficient (also known as a significand) as a [byte], and an int32 exponent.
// These are composed into a final value as "decimal = (neg) (form=finite) coefficient * 10 ^ exponent".
// A zero length coefficient is a zero value.
// The big-endian integer coefficient stores the most significant byte first (at coefficient[0]).
// If the form is not finite the coefficient and exponent should be ignored.
// The negative parameter may be set to true for any form, although implementations are not required
// to respect the negative parameter in the non-finite form.
// Implementations may choose to set the negative parameter to true on a zero or NaN value,
// but implementations that do not differentiate between negative and positive
// zero or NaN values should ignore the negative parameter without error.
// If an implementation does not support Infinity it may be converted into a NaN without error.
// If a value is set that is larger than what is supported by an implementation,
// an error must be returned.
// Implementations must return an error if a NaN or Infinity is attempted to be set while neither
// are supported.
// NOTE(kardianos): This is an experimental interface. See https://golang.org/issue/30870
interface Decimal extends DecimalDecompose, DecimalCompose {}

interface DecimalDecompose {
    function decompose(buf: [byte]) -> (byte, boolean, [byte], int32)
}

interface DecimalCompose {
    function compose(form: byte, negative: boolean, coefficient: [byte], exponent: int32) -> Error
}
