// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/v2/arshal_embedded.go
module json

import bytes
import errors
import io
import reflect
import slices
import encoding.json.internal.jsonflags
import encoding.json.internal.jsonopts
import encoding.json.internal.jsonwire
import encoding.json.jsontext

let err_raw_embed_not_object = errors::new("embedded raw value must be a JSON object")

let jsontext_value_type = reflect::type_for<jsontext::Value>()

// marshal_embedded_fallback_all marshals all the members in an embedded fallback.
function marshal_embedded_fallback_all(mutable enc: &jsontext::Encoder, va: AddressableValue, mutable mo: &jsonopts::Struct, f: &StructField, insert_unquoted_name: ([byte]) -> boolean) -> Error {
    let mutable v = AddressableValue { value: va.value.field(f.index0), forced_addr: va.forced_addr }
    if f.index.length() > 0 {
        v = v.field_by_index(f.index, false)
        if not v.value.is_valid() {
            return nil
        }
    }
    v = v.indirect(false)
    if not v.value.is_valid() {
        return nil
    }
    if v.value.type() == jsontext_value_type {
        let (b, _) = reflect::type_assert<jsontext::Value>(v.value)
        if b.length() == 0 {
            return nil
        }
        let mutable dec = export_item.get_buffered_decoder(b)
        defer export_item.put_buffered_decoder(dec)
        let mutable xd = export_item.decoder(dec)
        xd.struct.flags.set(jsonflags::ALLOW_DUPLICATE_NAMES | jsonflags::ALLOW_INVALID_UTF8 | 1)
        let (tok, mutable err) = dec.read_token()
        if err != nil {
            if err == io::eof {
                err = io::err_unexpected_eof
            }
            return new_marshal_error_before(enc, v.value.type(), err)
        }
        if tok.kind() != '{' {
            return new_marshal_error_before(enc, v.value.type(), err_raw_embed_not_object)
        }
        while dec.peek_kind() != '}' {
            let mutable flags: jsonwire::ValueFlags = 0
            let (mutable val, mutable err) = xd.read_value(&flags)
            if err != nil {
                return new_marshal_error_before(enc, v.value.type(), err)
            }
            if insert_unquoted_name != nil {
                let name = jsonwire::unquote_may_copy(val, flags.is_verbatim())
                if not insert_unquoted_name(name) {
                    return new_duplicate_name_error(enc.stack_pointer().parent(), val, enc.output_offset())
                }
            }
            {
                let err = enc.write_value(val)
                if err != nil {
                    return err
                }
            }
            (val, err) = xd.read_value(&flags)
            if err != nil {
                return new_marshal_error_before(enc, v.value.type(), err)
            }
            {
                let err = enc.write_value(val)
                if err != nil {
                    return err
                }
            }
        }
        {
            let (_, err) = dec.read_token()
            if err != nil {
                return new_marshal_error_before(enc, v.value.type(), err)
            }
        }
        {
            let err = xd.check_eof()
            if err != nil {
                return new_marshal_error_before(enc, v.value.type(), err)
            }
        }
        return nil
    } else {
        let m = v
        let n = m.value.len()
        if n == 0 {
            return nil
        }
        let mk = new_addressable_value(m.value.type().key())
        let mv = new_addressable_value(m.value.type().elem())
        let marshal_key = function(mk: AddressableValue) -> Error {
            let (b, err) = jsonwire::append_quote(enc.available_buffer(), mk.value.string() as [byte], &mo.flags)
            if err != nil {
                return new_marshal_error_before(enc, m.value.type().key(), err)
            }
            if insert_unquoted_name != nil {
                let is_verbatim = bytes::index_byte(b, '\\') < 0
                let name = jsonwire::unquote_may_copy(b, is_verbatim)
                if not insert_unquoted_name(name) {
                    return new_duplicate_name_error(enc.stack_pointer().parent(), b, enc.output_offset())
                }
            }
            return enc.write_value(b)
        }
        let mutable marshal_val = f.fncs.marshal
        if mo.arshal_values.marshalers != nil {
            (marshal_val, _) = (assert_as<&Marshalers>(mo.arshal_values.marshalers)).lookup(marshal_val, mv.value.type())
        }
        if not mo.flags.get(jsonflags::DETERMINISTIC) or n <= 1 {
            {
                let mutable iter = m.value.map_range()
                while iter.next() {
                    mk.value.set_iter_key(iter)
                    {
                        let err = marshal_key(mk)
                        if err != nil {
                            return err
                        }
                    }
                    mv.value.set(iter.value())
                    {
                        let err = marshal_val(enc, mv, mo)
                        if err != nil {
                            return err
                        }
                    }
                }
            }
        } else {
            let mutable names = get_strings(n)
            {
                let mutable i = 0
                let mutable iter = m.value.map_range()
                while i < n and iter.next() {
                    mk.value.set_iter_key(iter)
                    (*names)[i] = mk.value.string()
                    i += 1
                }
            }
            slices::sort(*names)
            for name in *names {
                mk.value.set_string(name)
                {
                    let err = marshal_key(mk)
                    if err != nil {
                        return err
                    }
                }
                mv.value.set(m.value.map_index(mk.value))
                {
                    let err = marshal_val(enc, mv, mo)
                    if err != nil {
                        return err
                    }
                }
            }
            put_strings(names)
        }
        return nil
    }
}

// unmarshal_embedded_fallback_next unmarshals only the next member in an embedded fallback.
function unmarshal_embedded_fallback_next(mutable dec: &jsontext::Decoder, va: AddressableValue, uo: &jsonopts::Struct, f: &StructField, quoted_name: [byte], unquoted_name: [byte]) -> Error {
    let mutable v = AddressableValue { value: va.value.field(f.index0), forced_addr: va.forced_addr }
    if f.index.length() > 0 {
        v = v.field_by_index(f.index, true)
    }
    v = v.indirect(true)
    if v.value.type() == jsontext_value_type {
        let (mutable b, _) = reflect::type_assert<&jsontext::Value>(v.value.addr())
        if (*b).length() == 0 {
            *b = (*b).appending('{')
        } else {
            *b = jsonwire::trim_suffix_whitespace(*b)
            if jsonwire::has_suffix_byte(*b, '}') {
                *b = jsonwire::trim_suffix_byte(*b, '}')
                *b = jsonwire::trim_suffix_whitespace(*b)
                if not jsonwire::has_suffix_byte(*b, ',') and not jsonwire::has_suffix_byte(*b, '{') {
                    *b = (*b).appending(',')
                }
            } else {
                return new_unmarshal_error_after_with_skipping(dec, v.value.type(), err_raw_embed_not_object)
            }
        }
        *b = (*b).extend(quoted_name)
        *b = (*b).appending(':')
        let (val, err) = dec.read_value()
        if err != nil {
            return err
        }
        *b = (*b).extend(val)
        *b = (*b).appending('}')
        return nil
    } else {
        let name = unquoted_name as string
        let m = v
        if m.value.is_nil() {
            m.value.set(reflect::make_map(m.value.type()))
        }
        let mutable mk = reflect::value_of(name)
        {
            let mkt = m.value.type().key()
            if mkt != string_type {
                mk = mk.convert(mkt)
            }
        }
        let mv = new_addressable_value(m.value.type().elem())
        {
            let v2 = m.value.map_index(mk)
            if v2.is_valid() {
                mv.value.set(v2)
            }
        }
        let mutable unmarshal = f.fncs.unmarshal
        if uo.arshal_values.unmarshalers != nil {
            (unmarshal, _) = (assert_as<&Unmarshalers>(uo.arshal_values.unmarshalers)).lookup(unmarshal, mv.value.type())
        }
        let err = unmarshal(dec, mv, uo)
        m.value.set_map_index(mk, mv.value)
        if err != nil {
            return err
        }
        return nil
    }
}
