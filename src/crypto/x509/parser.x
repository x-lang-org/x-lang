// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/x509/parser.go
module x509

import bytes
import crypto.dsa
import crypto.ecdh
import crypto.ecdsa
import crypto.ed25519
import crypto.mldsa
import crypto.rsa
import crypto.x509.pkix
import encoding.asn1
import errors
import fmt
import internal.godebug
import math
import math.big
import net
import net.url
import strconv
import strings
import time
import unicode.utf16
import unicode.utf8
import "golang.org/x/crypto/cryptobyte"
import "golang.org/x/crypto/cryptobyte/asn1" as cryptobyte_asn1

// is_printable reports whether the given b is in the ASN.1 PrintableString set.
// This is a simplified version of encoding/asn1.isPrintable.
function is_printable(b: byte) -> boolean {
    return ('a' <= b and b <= 'z') or ('A' <= b and b <= 'Z') or ('0' <= b and b <= '9') or ('\'' <= b and b <= ')') or ('+' <= b and b <= '/') or b == ' ' or b == ':' or b == '=' or b == '?' or b == '*' or b == '&'
}

// parse_asn1_string parses the ASN.1 string types T61String, PrintableString,
// UTF8String, BMPString, IA5String, and NumericString. This is mostly copied
// from the respective encoding/asn1.parse... methods, rather than just
// increasing the API surface of that package.
function parse_asn1_string(tag: cryptobyte_asn1::Tag, mutable value: [byte]) -> (string, Error) {
    when tag is {
        cryptobyte_asn1::T61_STRING => {
            let mutable buf = ([byte])::with_capacity(value.length())
            for v in value {
                buf = utf8::append_rune(buf, v as character)
            }
            return (buf as string, nil)
        }
        cryptobyte_asn1::PRINTABLE_STRING => {
            for b in value {
                if not is_printable(b) {
                    return ("", errors::new("invalid PrintableString"))
                }
            }
            return (value as string, nil)
        }
        cryptobyte_asn1::UTF8_STRING => {
            if not utf8::valid(value) {
                return ("", errors::new("invalid UTF-8 string"))
            }
            return (value as string, nil)
        }
        asn1::TAG_BMP_STRING as cryptobyte_asn1::Tag => {
            if value.length() % 2 != 0 {
                return ("", errors::new("invalid BMPString"))
            }
            {
                let l = value.length()
                if l >= 2 and value[l - 1] == 0 and value[l - 2] == 0 {
                    value = value[..<l - 2]
                }
            }
            let mutable s = ([uint16])::with_capacity(value.length() / 2)
            while value.length() > 0 {
                let point = ((value[0] as uint16) << 8) + (value[1] as uint16)
                if point == 0xfffe or point == 0xffff or (point >= 0xfdd0 and point <= 0xfdef) or (point >= 0xd800 and point <= 0xdfff) {
                    return ("", errors::new("invalid BMPString"))
                }
                s = s.appending(point)
                value = value[2..]
            }
            return (utf16::decode(s) as string, nil)
        }
        cryptobyte_asn1::IA5_STRING => {
            let s = value as string
            if is_ia5_string(s) != nil {
                return ("", errors::new("invalid IA5String"))
            }
            return (s, nil)
        }
        asn1::TAG_NUMERIC_STRING as cryptobyte_asn1::Tag => {
            for b in value {
                if not (('0' <= b and b <= '9') or b == ' ') {
                    return ("", errors::new("invalid NumericString"))
                }
            }
            return (value as string, nil)
        }
    }
    return ("", fmt::errorf("unsupported string type: %v", tag))
}

// read_asn1_any parses types documented at `pkix::AttributeTypeAndValue`.
function read_asn1_any(mutable der: &cryptobyte::StringValue) -> (any, Error) {
    let mutable full_value: cryptobyte::StringValue = nil
    let mutable value_tag: cryptobyte_asn1::Tag = 0
    if not der.read_any_asn1_element(&full_value, &value_tag) {
        return (nil, errors::new("invalid ASN.1 element"))
    }
    when value_tag is {
        cryptobyte_asn1::T61_STRING | cryptobyte_asn1::PRINTABLE_STRING | cryptobyte_asn1::UTF8_STRING | asn1::TAG_BMP_STRING as cryptobyte_asn1::Tag | cryptobyte_asn1::IA5_STRING | asn1::TAG_NUMERIC_STRING as cryptobyte_asn1::Tag => {
            let mutable raw_value: [byte] = nil
            if not full_value.read_asn1((&raw_value) as &cryptobyte::StringValue, value_tag) {
                return (nil, errors::new("invalid ASN.1 element"))
            }
            return parse_asn1_string(value_tag, raw_value)
        }
        cryptobyte_asn1::INTEGER => {
            let mutable i: int64 = 0
            if not full_value.read_asn1_integer(&i) {
                return (nil, errors::new("invalid ASN.1 integer"))
            }
            return (i, nil)
        }
        cryptobyte_asn1::BIT_STRING => {
            let mutable bs = asn1::BitString {}
            if not full_value.read_asn1_bit_string(&bs) {
                return (nil, errors::new("invalid ASN.1 BIT STRING"))
            }
            return (bs, nil)
        }
        cryptobyte_asn1::OCTET_STRING => {
            let mutable s: [byte] = nil
            if not full_value.read_asn1((&s) as &cryptobyte::StringValue, cryptobyte_asn1::OCTET_STRING) {
                return (nil, errors::new("invalid ASN.1 OCTET STRING"))
            }
            return (s, nil)
        }
        cryptobyte_asn1::OBJECT_IDENTIFIER => {
            let mutable oid: asn1::ObjectIdentifier = nil
            if not full_value.read_asn1_object_identifier(&oid) {
                return (nil, errors::new("invalid ASN.1 OBJECT IDENTIFIER"))
            }
            return (oid, nil)
        }
        cryptobyte_asn1::UTC_TIME | cryptobyte_asn1::GENERALIZED_TIME => {
            let (out, err) = read_asn1_time(&full_value)
            return (out, err)
        }
        cryptobyte_asn1::BOOLEAN => {
            let mutable b: boolean = false
            if not full_value.read_asn1_boolean(&b) {
                return (nil, errors::new("invalid ASN.1 BOOLEAN"))
            }
            return (b, nil)
        }
        cryptobyte_asn1::NULL => {
            return (nil, nil)
        }
        _ => {
            let mutable v = asn1::RawValue {}
            v.class = (value_tag >> 6) as integer
            v.is_compound = value_tag & 0x20 == 0x20
            v.tag = (value_tag & 0x1f) as integer
            v.full_bytes = full_value
            if not full_value.read_any_asn1((&v.bytes) as &cryptobyte::StringValue, &value_tag) {
                return (nil, errors::new("invalid ASN.1 element"))
            }
            return (v, nil)
        }
    }
}

// parse_name parses a DER encoded Name as defined in RFC 5280. We may
// want to export this function in the future for use in crypto/tls.
function parse_name(mutable raw: cryptobyte::StringValue) -> (&pkix::RDNSequence, Error) {
    if not raw.read_asn1(&raw, cryptobyte_asn1::SEQUENCE) {
        return (nil, errors::new("x509: invalid RDNSequence"))
    }
    let mutable rdn_seq: pkix::RDNSequence = nil
    while not raw.empty() {
        let mutable rdn_set: pkix::RelativeDistinguishedNameSET = nil
        let mutable set: cryptobyte::StringValue = nil
        if not raw.read_asn1(&set, cryptobyte_asn1::SET) {
            return (nil, errors::new("x509: invalid RDNSequence"))
        }
        while not set.empty() {
            let mutable atav: cryptobyte::StringValue = nil
            if not set.read_asn1(&atav, cryptobyte_asn1::SEQUENCE) {
                return (nil, errors::new("x509: invalid RDNSequence: invalid attribute"))
            }
            let mutable attr = pkix::AttributeTypeAndValue {}
            if not atav.read_asn1_object_identifier(&attr.type) {
                return (nil, errors::new("x509: invalid RDNSequence: invalid attribute type"))
            }
            let mutable err: Error = nil
            (attr.value, err) = read_asn1_any(&atav)
            if err != nil {
                return (nil, fmt::errorf("x509: invalid RDNSequence: invalid attribute value: %s", err))
            }
            rdn_set = rdn_set.appending(attr)
        }
        rdn_seq = rdn_seq.appending(rdn_set)
    }
    return (&rdn_seq, nil)
}

function parse_ai(mutable der: cryptobyte::StringValue) -> (pkix::AlgorithmIdentifier, Error) {
    let mutable ai = pkix::AlgorithmIdentifier {}
    if not der.read_asn1_object_identifier(&ai.algorithm) {
        return (ai, errors::new("x509: malformed OID"))
    }
    if der.empty() {
        return (ai, nil)
    }
    let mutable params: cryptobyte::StringValue = nil
    let mutable tag: cryptobyte_asn1::Tag = 0
    if not der.read_any_asn1_element(&params, &tag) {
        return (ai, errors::new("x509: malformed parameters"))
    }
    ai.parameters.tag = tag as integer
    ai.parameters.full_bytes = params
    return (ai, nil)
}

function read_asn1_time(mutable der: &cryptobyte::StringValue) -> (time::Time, Error) {
    let mutable t = time::Time {}
    when {
        der.peek_asn1_tag(cryptobyte_asn1::UTC_TIME) => {
            if not der.read_asn1_utc_time(&t) {
                return (t, errors::new("x509: malformed UTCTime"))
            }
        }
        der.peek_asn1_tag(cryptobyte_asn1::GENERALIZED_TIME) => {
            if not der.read_asn1_generalized_time(&t) {
                return (t, errors::new("x509: malformed GeneralizedTime"))
            }
        }
        _ => {
            return (t, errors::new("x509: unsupported time format"))
        }
    }
    return (t, nil)
}

function parse_validity(mutable der: cryptobyte::StringValue) -> (time::Time, time::Time, Error) {
    let (not_before, mutable err) = read_asn1_time(&der)
    if err != nil {
        return (time::Time {}, time::Time {}, err)
    }
    let mutable not_after = time::Time {}
    (not_after, err) = read_asn1_time(&der)
    if err != nil {
        return (time::Time {}, time::Time {}, err)
    }
    return (not_before, not_after, nil)
}

function parse_extension(mutable der: cryptobyte::StringValue) -> (pkix::Extension, Error) {
    let mutable ext = pkix::Extension {}
    if not der.read_asn1_object_identifier(&ext.id) {
        return (ext, errors::new("x509: malformed extension OID field"))
    }
    if der.peek_asn1_tag(cryptobyte_asn1::BOOLEAN) {
        if not der.read_asn1_boolean(&ext.critical) {
            return (ext, errors::new("x509: malformed extension critical field"))
        }
    }
    let mutable val: cryptobyte::StringValue = nil
    if not der.read_asn1(&val, cryptobyte_asn1::OCTET_STRING) {
        return (ext, errors::new("x509: malformed extension value field"))
    }
    ext.value = val
    return (ext, nil)
}

function parse_public_key(key_data: &PublicKeyInfo) -> (any, Error) {
    let oid = key_data.algorithm.algorithm
    let params = key_data.algorithm.parameters
    let data = key_data.public_key.right_align()
    when {
        oid.equal(oid_public_key_rsa) => {
            if not bytes::equal(params.full_bytes, asn1::null_bytes) {
                return (nil, errors::new("x509: RSA key missing NULL parameters"))
            }
            let mutable der = data as cryptobyte::StringValue
            let mutable p = &Pkcs1PublicKey { n: &big::Int {} }
            if not der.read_asn1(&der, cryptobyte_asn1::SEQUENCE) {
                return (nil, errors::new("x509: invalid RSA public key"))
            }
            if not der.read_asn1_integer(p.n) {
                return (nil, errors::new("x509: invalid RSA modulus"))
            }
            if not der.read_asn1_integer(&p.e) {
                return (nil, errors::new("x509: invalid RSA public exponent"))
            }
            if p.n.sign() <= 0 {
                return (nil, errors::new("x509: RSA modulus is not a positive number"))
            }
            if p.e <= 0 {
                return (nil, errors::new("x509: RSA public exponent is not a positive number"))
            }
            let pub = &rsa::PublicKey { e: p.e, n: p.n }
            return (pub, nil)
        }
        oid.equal(oid_public_key_ecdsa) => {
            let mutable params_der = params.full_bytes as cryptobyte::StringValue
            let named_curve_oid = &asn1::ObjectIdentifier::zero()
            if not params_der.read_asn1_object_identifier(named_curve_oid) {
                return (nil, errors::new("x509: invalid ECDSA parameters"))
            }
            let named_curve = named_curve_from_oid(*named_curve_oid)
            if named_curve == nil {
                return (nil, errors::new("x509: unsupported elliptic curve"))
            }
            return ecdsa::parse_uncompressed_public_key(named_curve, data)
        }
        oid.equal(oid_public_key_ed25519) => {
            if params.full_bytes.length() != 0 {
                return (nil, errors::new("x509: Ed25519 key encoded with illegal parameters"))
            }
            if data.length() != ed25519::PUBLIC_KEY_SIZE {
                return (nil, errors::new("x509: wrong Ed25519 public key size"))
            }
            return (data as ed25519::PublicKey, nil)
        }
        oid.equal(oid_public_key_mldsa44) | oid.equal(oid_public_key_mldsa65) | oid.equal(oid_public_key_mldsa87) => {
            if params.full_bytes.length() != 0 {
                return (nil, errors::new("x509: ML-DSA key encoded with illegal parameters"))
            }
            let (params, ok) = mldsa_parameters_from_oid(oid)
            if not ok {
                return (nil, errors::new("x509: unsupported ML-DSA parameters"))
            }
            return mldsa::new_public_key(params, data)
        }
        oid.equal(oid_public_key_x25519) => {
            if params.full_bytes.length() != 0 {
                return (nil, errors::new("x509: X25519 key encoded with illegal parameters"))
            }
            return ecdh::x25519().new_public_key(data)
        }
        oid.equal(oid_public_key_dsa) => {
            let mutable der = data as cryptobyte::StringValue
            let y = &big::Int {}
            if not der.read_asn1_integer(y) {
                return (nil, errors::new("x509: invalid DSA public key"))
            }
            let mutable pub = &dsa::PublicKey { y: y, parameters: dsa::Parameters { p: &big::Int {}, q: &big::Int {}, g: &big::Int {} } }
            let mutable params_der = params.full_bytes as cryptobyte::StringValue
            if not params_der.read_asn1(&params_der, cryptobyte_asn1::SEQUENCE) or not params_der.read_asn1_integer(pub.parameters.p) or not params_der.read_asn1_integer(pub.parameters.q) or not params_der.read_asn1_integer(pub.parameters.g) {
                return (nil, errors::new("x509: invalid DSA parameters"))
            }
            if pub.y.sign() <= 0 or pub.parameters.p.sign() <= 0 or pub.parameters.q.sign() <= 0 or pub.parameters.g.sign() <= 0 {
                return (nil, errors::new("x509: zero or negative DSA parameter"))
            }
            return (pub, nil)
        }
        _ => {
            return (nil, errors::new("x509: unknown public key algorithm"))
        }
    }
}

function parse_key_usage_extension(mutable der: cryptobyte::StringValue) -> (KeyUsage, Error) {
    let mutable usage_bits = asn1::BitString {}
    if not der.read_asn1_bit_string(&usage_bits) {
        return (0, errors::new("x509: invalid key usage"))
    }
    let mutable usage: integer = 0
    {
        let mutable i = 0
        while i < 9 {
            if usage_bits.at(i) != 0 {
                usage |= 1 << (i as uint)
            }
            i += 1
        }
    }
    return (usage as KeyUsage, nil)
}

function parse_basic_constraints_extension(mutable der: cryptobyte::StringValue) -> (boolean, integer, Error) {
    let mutable is_ca: boolean = false
    if not der.read_asn1(&der, cryptobyte_asn1::SEQUENCE) {
        return (false, 0, errors::new("x509: invalid basic constraints"))
    }
    if der.peek_asn1_tag(cryptobyte_asn1::BOOLEAN) {
        if not der.read_asn1_boolean(&is_ca) {
            return (false, 0, errors::new("x509: invalid basic constraints"))
        }
    }
    let mutable max_path_len = -1
    if der.peek_asn1_tag(cryptobyte_asn1::INTEGER) {
        let mutable mpl: uint = 0
        if not der.read_asn1_integer(&mpl) or mpl > math::MAX_INT {
            return (false, 0, errors::new("x509: invalid basic constraints"))
        }
        max_path_len = mpl as integer
    }
    return (is_ca, max_path_len, nil)
}

function for_each_san(mutable der: cryptobyte::StringValue, callback: (integer, [byte]) -> Error) -> Error {
    if not der.read_asn1(&der, cryptobyte_asn1::SEQUENCE) {
        return errors::new("x509: invalid subject alternative names")
    }
    while not der.empty() {
        let mutable san: cryptobyte::StringValue = nil
        let mutable tag: cryptobyte_asn1::Tag = 0
        if not der.read_any_asn1(&san, &tag) {
            return errors::new("x509: invalid subject alternative name")
        }
        {
            let err = callback((tag ^ 0x80) as integer, san)
            if err != nil {
                return err
            }
        }
    }
    return nil
}

function parse_san_extension(der: cryptobyte::StringValue) -> ([string], [string], [net::IP], [&url::URL], Error) {
    let mutable dns_names: [string] = nil
    let mutable email_addresses: [string] = nil
    let mutable ip_addresses: [net::IP] = nil
    let mutable uris: [&url::URL] = nil
    let mutable err: Error = nil
    err = for_each_san(der, function(tag: integer, data: [byte]) -> Error {
        when tag is {
            NAME_TYPE_EMAIL => {
                let email = data as string
                {
                    let err = is_ia5_string(email)
                    if err != nil {
                        return errors::new("x509: SAN rfc822Name is malformed")
                    }
                }
                email_addresses = email_addresses.appending(email)
            }
            NAME_TYPE_DNS => {
                let name = data as string
                {
                    let err = is_ia5_string(name)
                    if err != nil {
                        return errors::new("x509: SAN dNSName is malformed")
                    }
                }
                dns_names = dns_names.appending(name as string)
            }
            NAME_TYPE_URI => {
                let uri_str = data as string
                {
                    let err = is_ia5_string(uri_str)
                    if err != nil {
                        return errors::new("x509: SAN uniformResourceIdentifier is malformed")
                    }
                }
                let (uri, err) = url::parse(uri_str)
                if err != nil {
                    return fmt::errorf("x509: cannot parse URI %q: %s", uri_str, err)
                }
                if uri.host.length() > 0 and not domain_name_valid(uri.host, false) {
                    return fmt::errorf("x509: cannot parse URI %q: invalid domain", uri_str)
                }
                uris = uris.appending(uri)
            }
            NAME_TYPE_IP => {
                when data.length() is {
                    net::I_PV6LEN => {
                        if (data as net::IP).to4() != nil {
                            return errors::new("x509: SAN iPAddress contains IPv4-mapped IPv6 address")
                        }
                        ip_addresses = ip_addresses.appending(data)
                    }
                    net::I_PV4LEN => {
                        ip_addresses = ip_addresses.appending(data)
                    }
                    _ => {
                        return errors::new("x509: cannot parse IP address of length " + strconv::itoa(data.length()))
                    }
                }
            }
        }
        return nil
    })
    return (dns_names, email_addresses, ip_addresses, uris, err)
}

function parse_authority_key_identifier(e: pkix::Extension) -> ([byte], Error) {
    if e.critical {
        return (nil, errors::new("x509: authority key identifier incorrectly marked critical"))
    }
    let mutable val = e.value as cryptobyte::StringValue
    let mutable akid: cryptobyte::StringValue = nil
    if not val.read_asn1(&akid, cryptobyte_asn1::SEQUENCE) {
        return (nil, errors::new("x509: invalid authority key identifier"))
    }
    if akid.peek_asn1_tag((0 as cryptobyte_asn1::Tag).context_specific()) {
        if not akid.read_asn1(&akid, (0 as cryptobyte_asn1::Tag).context_specific()) {
            return (nil, errors::new("x509: invalid authority key identifier"))
        }
        return (akid, nil)
    }
    return (nil, nil)
}

function parse_ext_key_usage_extension(mutable der: cryptobyte::StringValue) -> ([ExtKeyUsage], [asn1::ObjectIdentifier], Error) {
    let mutable ext_key_usages: [ExtKeyUsage] = nil
    let mutable unknown_usages: [asn1::ObjectIdentifier] = nil
    if not der.read_asn1(&der, cryptobyte_asn1::SEQUENCE) {
        return (nil, nil, errors::new("x509: invalid extended key usages"))
    }
    while not der.empty() {
        let mutable eku: asn1::ObjectIdentifier = nil
        if not der.read_asn1_object_identifier(&eku) {
            return (nil, nil, errors::new("x509: invalid extended key usages"))
        }
        {
            let (ext_key_usage, ok) = ext_key_usage_from_oid(eku)
            if ok {
                ext_key_usages = ext_key_usages.appending(ext_key_usage)
            } else {
                unknown_usages = unknown_usages.appending(eku)
            }
        }
    }
    return (ext_key_usages, unknown_usages, nil)
}

function parse_certificate_policies_extension(mutable der: cryptobyte::StringValue) -> ([OID], Error) {
    let mutable oids: [OID] = nil
    let mutable seen_oi_ds = ({string: boolean})::new()
    if not der.read_asn1(&der, cryptobyte_asn1::SEQUENCE) {
        return (nil, errors::new("x509: invalid certificate policies"))
    }
    while not der.empty() {
        let mutable cp: cryptobyte::StringValue = nil
        let mutable oid_bytes: cryptobyte::StringValue = nil
        if not der.read_asn1(&cp, cryptobyte_asn1::SEQUENCE) or not cp.read_asn1(&oid_bytes, cryptobyte_asn1::OBJECT_IDENTIFIER) {
            return (nil, errors::new("x509: invalid certificate policies"))
        }
        if seen_oi_ds[oid_bytes as string] {
            return (nil, errors::new("x509: invalid certificate policies"))
        }
        seen_oi_ds[oid_bytes as string] = true
        let (oid, ok) = new_oid_from_der(oid_bytes)
        if not ok {
            return (nil, errors::new("x509: invalid certificate policies"))
        }
        oids = oids.appending(oid)
    }
    return (oids, nil)
}

// is_valid_ip_mask reports whether mask consists of zero or more 1 bits, followed by zero bits.
function is_valid_ip_mask(mask: [byte]) -> boolean {
    let mutable seen_zero = false
    for b in mask {
        if seen_zero {
            if b != 0 {
                return false
            }
            continue
        }
        when b is {
            0x00 | 0x80 | 0xc0 | 0xe0 | 0xf0 | 0xf8 | 0xfc | 0xfe => {
                seen_zero = true
            }
            0xff => {
            }
            _ => {
                return false
            }
        }
    }
    return true
}

function parse_name_constraints_extension(mutable out: &Certificate, e: pkix::Extension) -> (boolean, Error) {
    let mutable unhandled: boolean = false
    let mutable err: Error = nil
    let mutable outer = e.value as cryptobyte::StringValue
    let mutable toplevel: cryptobyte::StringValue = nil
    let mutable permitted: cryptobyte::StringValue = nil
    let mutable excluded: cryptobyte::StringValue = nil
    let mutable have_permitted: boolean = false
    let mutable have_excluded: boolean = false
    if not outer.read_asn1(&toplevel, cryptobyte_asn1::SEQUENCE) or not outer.empty() or not toplevel.read_optional_asn1(&permitted, &have_permitted, (0 as cryptobyte_asn1::Tag).context_specific().constructed()) or not toplevel.read_optional_asn1(&excluded, &have_excluded, (1 as cryptobyte_asn1::Tag).context_specific().constructed()) or not toplevel.empty() {
        return (false, errors::new("x509: invalid NameConstraints extension"))
    }
    if (not have_permitted and not have_excluded) or (permitted.length() == 0 and excluded.length() == 0) {
        return (false, errors::new("x509: empty name constraints extension"))
    }
    let get_values = function(mutable subtrees: cryptobyte::StringValue) -> ([string], [&net::IPNet], [string], [string], Error) {
        let mutable dns_names: [string] = nil
        let mutable ips: [&net::IPNet] = nil
        let mutable emails: [string] = nil
        let mutable uri_domains: [string] = nil
        while not subtrees.empty() {
            let mutable seq: cryptobyte::StringValue = nil
            let mutable value: cryptobyte::StringValue = nil
            let mutable tag: cryptobyte_asn1::Tag = 0
            if not subtrees.read_asn1(&seq, cryptobyte_asn1::SEQUENCE) or not seq.read_any_asn1(&value, &tag) {
                return (nil, nil, nil, nil, fmt::errorf("x509: invalid NameConstraints extension"))
            }
            let dns_tag = (2 as cryptobyte_asn1::Tag).context_specific()
            let email_tag = (1 as cryptobyte_asn1::Tag).context_specific()
            let ip_tag = (7 as cryptobyte_asn1::Tag).context_specific()
            let uri_tag = (6 as cryptobyte_asn1::Tag).context_specific()
            when tag is {
                dns_tag => {
                    let domain = value as string
                    {
                        let err = is_ia5_string(domain)
                        if err != nil {
                            return (nil, nil, nil, nil, errors::new("x509: invalid constraint value: " + err.error()))
                        }
                    }
                    if not domain_name_valid(domain, true) {
                        return (nil, nil, nil, nil, fmt::errorf("x509: failed to parse dnsName constraint %q", domain))
                    }
                    dns_names = dns_names.appending(domain)
                }
                ip_tag => {
                    let l = value.length()
                    let mutable ip: [byte] = nil
                    let mutable mask: [byte] = nil
                    when l is {
                        8 => {
                            ip = value[..<4]
                            mask = value[4..]
                        }
                        32 => {
                            ip = value[..<16]
                            mask = value[16..]
                        }
                        _ => {
                            return (nil, nil, nil, nil, fmt::errorf("x509: IP constraint contained value of length %d", l))
                        }
                    }
                    if not is_valid_ip_mask(mask) {
                        return (nil, nil, nil, nil, fmt::errorf("x509: IP constraint contained invalid mask %x", mask))
                    }
                    if ip.length() == net::I_PV6LEN and (ip as net::IP).to4() != nil {
                        return (nil, nil, nil, nil, errors::new("x509: IP constraint contained IPv4-mapped IPv6 address"))
                    }
                    ips = ips.appending(&net::IPNet { ip: ip as net::IP, mask: mask as net::IPMask })
                }
                email_tag => {
                    let constraint = value as string
                    {
                        let err = is_ia5_string(constraint)
                        if err != nil {
                            return (nil, nil, nil, nil, errors::new("x509: invalid constraint value: " + err.error()))
                        }
                    }
                    if strings::contains(constraint, "@") {
                        {
                            let (_, ok) = parse_rfc2821_mailbox(constraint)
                            if not ok {
                                return (nil, nil, nil, nil, fmt::errorf("x509: failed to parse rfc822Name constraint %q", constraint))
                            }
                        }
                    } else {
                        if not domain_name_valid(constraint, true) {
                            return (nil, nil, nil, nil, fmt::errorf("x509: failed to parse rfc822Name constraint %q", constraint))
                        }
                    }
                    emails = emails.appending(constraint)
                }
                uri_tag => {
                    let domain = value as string
                    {
                        let err = is_ia5_string(domain)
                        if err != nil {
                            return (nil, nil, nil, nil, errors::new("x509: invalid constraint value: " + err.error()))
                        }
                    }
                    if net::parse_ip(domain) != nil {
                        return (nil, nil, nil, nil, fmt::errorf("x509: failed to parse URI constraint %q: cannot be IP address", domain))
                    }
                    if not domain_name_valid(domain, true) {
                        return (nil, nil, nil, nil, fmt::errorf("x509: failed to parse URI constraint %q", domain))
                    }
                    uri_domains = uri_domains.appending(domain)
                }
                _ => {
                    unhandled = true
                }
            }
        }
        return (dns_names, ips, emails, uri_domains, nil)
    }
    {
        (out.permitted_dns_domains, out.permitted_ip_ranges, out.permitted_email_addresses, out.permitted_uri_domains, err) = get_values(permitted)
        if err != nil {
            return (false, err)
        }
    }
    {
        (out.excluded_dns_domains, out.excluded_ip_ranges, out.excluded_email_addresses, out.excluded_uri_domains, err) = get_values(excluded)
        if err != nil {
            return (false, err)
        }
    }
    out.permitted_dns_domains_critical = e.critical
    return (unhandled, nil)
}

function process_extensions(mutable out: &Certificate) -> Error {
    let mutable err: Error = nil
    for e in out.extensions {
        let mutable unhandled = false
        if e.id.length() == 4 and e.id[0] == 2 and e.id[1] == 5 and e.id[2] == 29 {
            when e.id[3] is {
                15 => {
                    (out.key_usage, err) = parse_key_usage_extension(e.value)
                    if err != nil {
                        return err
                    }
                }
                19 => {
                    (out.is_ca, out.max_path_len, err) = parse_basic_constraints_extension(e.value)
                    if err != nil {
                        return err
                    }
                    out.basic_constraints_valid = true
                    out.max_path_len_zero = out.max_path_len == 0
                }
                17 => {
                    (out.dns_names, out.email_addresses, out.ip_addresses, out.ur_is, err) = parse_san_extension(e.value)
                    if err != nil {
                        return err
                    }
                    if out.dns_names.length() == 0 and out.email_addresses.length() == 0 and out.ip_addresses.length() == 0 and out.ur_is.length() == 0 {
                        unhandled = true
                    }
                }
                30 => {
                    (unhandled, err) = parse_name_constraints_extension(out, e)
                    if err != nil {
                        return err
                    }
                }
                31 => {
                    let mutable val = e.value as cryptobyte::StringValue
                    if not val.read_asn1(&val, cryptobyte_asn1::SEQUENCE) {
                        return errors::new("x509: invalid CRL distribution points")
                    }
                    while not val.empty() {
                        let mutable dp_der: cryptobyte::StringValue = nil
                        if not val.read_asn1(&dp_der, cryptobyte_asn1::SEQUENCE) {
                            return errors::new("x509: invalid CRL distribution point")
                        }
                        let mutable dp_name_der: cryptobyte::StringValue = nil
                        let mutable dp_name_present: boolean = false
                        if not dp_der.read_optional_asn1(&dp_name_der, &dp_name_present, (0 as cryptobyte_asn1::Tag).constructed().context_specific()) {
                            return errors::new("x509: invalid CRL distribution point")
                        }
                        if not dp_name_present {
                            continue
                        }
                        if not dp_name_der.read_asn1(&dp_name_der, (0 as cryptobyte_asn1::Tag).constructed().context_specific()) {
                            return errors::new("x509: invalid CRL distribution point")
                        }
                        while not dp_name_der.empty() {
                            if not dp_name_der.peek_asn1_tag((6 as cryptobyte_asn1::Tag).context_specific()) {
                                break
                            }
                            let mutable uri: cryptobyte::StringValue = nil
                            if not dp_name_der.read_asn1(&uri, (6 as cryptobyte_asn1::Tag).context_specific()) {
                                return errors::new("x509: invalid CRL distribution point")
                            }
                            out.crl_distribution_points = out.crl_distribution_points.appending(uri as string)
                        }
                    }
                }
                35 => {
                    (out.authority_key_id, err) = parse_authority_key_identifier(e)
                    if err != nil {
                        return err
                    }
                }
                36 => {
                    let mutable val = e.value as cryptobyte::StringValue
                    if not val.read_asn1(&val, cryptobyte_asn1::SEQUENCE) {
                        return errors::new("x509: invalid policy constraints extension")
                    }
                    if val.peek_asn1_tag((0 as cryptobyte_asn1::Tag).context_specific()) {
                        let mutable v: int64 = 0
                        if not val.read_asn1_int64_with_tag(&v, (0 as cryptobyte_asn1::Tag).context_specific()) {
                            return errors::new("x509: invalid policy constraints extension")
                        }
                        out.require_explicit_policy = v as integer
                        if out.require_explicit_policy as int64 != v {
                            return errors::new("x509: policy constraints requireExplicitPolicy field overflows int")
                        }
                        out.require_explicit_policy_zero = out.require_explicit_policy == 0
                    }
                    if val.peek_asn1_tag((1 as cryptobyte_asn1::Tag).context_specific()) {
                        let mutable v: int64 = 0
                        if not val.read_asn1_int64_with_tag(&v, (1 as cryptobyte_asn1::Tag).context_specific()) {
                            return errors::new("x509: invalid policy constraints extension")
                        }
                        out.inhibit_policy_mapping = v as integer
                        if out.inhibit_policy_mapping as int64 != v {
                            return errors::new("x509: policy constraints inhibitPolicyMapping field overflows int")
                        }
                        out.inhibit_policy_mapping_zero = out.inhibit_policy_mapping == 0
                    }
                }
                37 => {
                    (out.ext_key_usage, out.unknown_ext_key_usage, err) = parse_ext_key_usage_extension(e.value)
                    if err != nil {
                        return err
                    }
                }
                14 => {
                    if e.critical {
                        return errors::new("x509: subject key identifier incorrectly marked critical")
                    }
                    let mutable val = e.value as cryptobyte::StringValue
                    let mutable skid: cryptobyte::StringValue = nil
                    if not val.read_asn1(&skid, cryptobyte_asn1::OCTET_STRING) {
                        return errors::new("x509: invalid subject key identifier")
                    }
                    out.subject_key_id = skid
                }
                32 => {
                    (out.policies, err) = parse_certificate_policies_extension(e.value)
                    if err != nil {
                        return err
                    }
                    out.policy_identifiers = ([asn1::ObjectIdentifier])::with_capacity(out.policies.length())
                    for oid in out.policies {
                        {
                            let (oid, ok) = oid.to_asn1_oid()
                            if ok {
                                out.policy_identifiers = out.policy_identifiers.appending(oid)
                            }
                        }
                    }
                }
                33 => {
                    let mutable val = e.value as cryptobyte::StringValue
                    if not val.read_asn1(&val, cryptobyte_asn1::SEQUENCE) {
                        return errors::new("x509: invalid policy mappings extension")
                    }
                    while not val.empty() {
                        let mutable s: cryptobyte::StringValue = nil
                        let mutable issuer: cryptobyte::StringValue = nil
                        let mutable subject: cryptobyte::StringValue = nil
                        if not val.read_asn1(&s, cryptobyte_asn1::SEQUENCE) or not s.read_asn1(&issuer, cryptobyte_asn1::OBJECT_IDENTIFIER) or not s.read_asn1(&subject, cryptobyte_asn1::OBJECT_IDENTIFIER) {
                            return errors::new("x509: invalid policy mappings extension")
                        }
                        out.policy_mappings = out.policy_mappings.appending(PolicyMapping { issuer_domain_policy: OID { der: issuer }, subject_domain_policy: OID { der: subject } })
                    }
                }
                54 => {
                    let mutable val = e.value as cryptobyte::StringValue
                    if not val.read_asn1_integer(&out.inhibit_any_policy) {
                        return errors::new("x509: invalid inhibit any policy extension")
                    }
                    out.inhibit_any_policy_zero = out.inhibit_any_policy == 0
                }
                _ => {
                    unhandled = true
                }
            }
        } else if e.id.equal(oid_extension_authority_info_access) {
            if e.critical {
                return errors::new("x509: authority info access incorrectly marked critical")
            }
            let mutable val = e.value as cryptobyte::StringValue
            if not val.read_asn1(&val, cryptobyte_asn1::SEQUENCE) {
                return errors::new("x509: invalid authority info access")
            }
            while not val.empty() {
                let mutable aia_der: cryptobyte::StringValue = nil
                if not val.read_asn1(&aia_der, cryptobyte_asn1::SEQUENCE) {
                    return errors::new("x509: invalid authority info access")
                }
                let mutable method: asn1::ObjectIdentifier = nil
                if not aia_der.read_asn1_object_identifier(&method) {
                    return errors::new("x509: invalid authority info access")
                }
                if not aia_der.peek_asn1_tag((6 as cryptobyte_asn1::Tag).context_specific()) {
                    continue
                }
                if not aia_der.read_asn1(&aia_der, (6 as cryptobyte_asn1::Tag).context_specific()) {
                    return errors::new("x509: invalid authority info access")
                }
                when {
                    method.equal(oid_authority_info_access_ocsp) => {
                        out.ocsp_server = out.ocsp_server.appending(aia_der as string)
                    }
                    method.equal(oid_authority_info_access_issuers) => {
                        out.issuing_certificate_url = out.issuing_certificate_url.appending(aia_der as string)
                    }
                }
            }
        } else {
            unhandled = true
        }
        if e.critical and unhandled {
            out.unhandled_critical_extensions = out.unhandled_critical_extensions.appending(e.id)
        }
    }
    return nil
}

let mutable x509negativeserial = godebug::new("x509negativeserial")

function parse_certificate_inner(der: [byte]) -> (&Certificate, Error) {
    let mutable cert = &Certificate {}
    let mutable input = der as cryptobyte::StringValue
    if not input.read_asn1_element(&input, cryptobyte_asn1::SEQUENCE) {
        return (nil, errors::new("x509: malformed certificate"))
    }
    cert.raw = input
    if not input.read_asn1(&input, cryptobyte_asn1::SEQUENCE) {
        return (nil, errors::new("x509: malformed certificate"))
    }
    let mutable tbs: cryptobyte::StringValue = nil
    if not input.read_asn1_element(&tbs, cryptobyte_asn1::SEQUENCE) {
        return (nil, errors::new("x509: malformed tbs certificate"))
    }
    cert.raw_tbs_certificate = tbs
    if not tbs.read_asn1(&tbs, cryptobyte_asn1::SEQUENCE) {
        return (nil, errors::new("x509: malformed tbs certificate"))
    }
    if not tbs.read_optional_asn1_integer(&cert.version, (0 as cryptobyte_asn1::Tag).constructed().context_specific(), 0) {
        return (nil, errors::new("x509: malformed version"))
    }
    if cert.version < 0 {
        return (nil, errors::new("x509: malformed version"))
    }
    cert.version += 1
    if cert.version > 3 {
        return (nil, errors::new("x509: invalid version"))
    }
    let mutable serial = &big::Int {}
    if not tbs.read_asn1_integer(serial) {
        return (nil, errors::new("x509: malformed serial number"))
    }
    if serial.sign() == -1 {
        if x509negativeserial.value() != "1" {
            return (nil, errors::new("x509: negative serial number"))
        } else {
            x509negativeserial.inc_non_default()
        }
    }
    cert.serial_number = serial
    let mutable sig_ai_seq: cryptobyte::StringValue = nil
    if not tbs.read_asn1_element(&sig_ai_seq, cryptobyte_asn1::SEQUENCE) {
        return (nil, errors::new("x509: malformed signature algorithm identifier"))
    }
    cert.raw_signature_algorithm = sig_ai_seq
    if not sig_ai_seq.read_asn1(&sig_ai_seq, cryptobyte_asn1::SEQUENCE) {
        return (nil, errors::new("x509: malformed signature algorithm identifier"))
    }
    let mutable outer_sig_ai_seq: cryptobyte::StringValue = nil
    if not input.read_asn1(&outer_sig_ai_seq, cryptobyte_asn1::SEQUENCE) {
        return (nil, errors::new("x509: malformed algorithm identifier"))
    }
    if not bytes::equal(outer_sig_ai_seq, sig_ai_seq) {
        return (nil, errors::new("x509: inner and outer signature algorithm identifiers don't match"))
    }
    let (sig_ai, mutable err) = parse_ai(sig_ai_seq)
    if err != nil {
        return (nil, err)
    }
    cert.signature_algorithm = get_signature_algorithm_from_ai(sig_ai)
    let mutable issuer_seq: cryptobyte::StringValue = nil
    if not tbs.read_asn1_element(&issuer_seq, cryptobyte_asn1::SEQUENCE) {
        return (nil, errors::new("x509: malformed issuer"))
    }
    cert.raw_issuer = issuer_seq
    let mutable issuer_rd_ns: &pkix::RDNSequence = nil
    (issuer_rd_ns, err) = parse_name(issuer_seq)
    if err != nil {
        return (nil, err)
    }
    cert.issuer.fill_from_rdn_sequence(issuer_rd_ns)
    let mutable validity: cryptobyte::StringValue = nil
    if not tbs.read_asn1(&validity, cryptobyte_asn1::SEQUENCE) {
        return (nil, errors::new("x509: malformed validity"))
    }
    (cert.not_before, cert.not_after, err) = parse_validity(validity)
    if err != nil {
        return (nil, err)
    }
    let mutable subject_seq: cryptobyte::StringValue = nil
    if not tbs.read_asn1_element(&subject_seq, cryptobyte_asn1::SEQUENCE) {
        return (nil, errors::new("x509: malformed issuer"))
    }
    cert.raw_subject = subject_seq
    let mutable subject_rd_ns: &pkix::RDNSequence = nil
    (subject_rd_ns, err) = parse_name(subject_seq)
    if err != nil {
        return (nil, err)
    }
    cert.subject.fill_from_rdn_sequence(subject_rd_ns)
    let mutable spki: cryptobyte::StringValue = nil
    if not tbs.read_asn1_element(&spki, cryptobyte_asn1::SEQUENCE) {
        return (nil, errors::new("x509: malformed spki"))
    }
    cert.raw_subject_public_key_info = spki
    if not spki.read_asn1(&spki, cryptobyte_asn1::SEQUENCE) {
        return (nil, errors::new("x509: malformed spki"))
    }
    let mutable pk_ai_seq: cryptobyte::StringValue = nil
    if not spki.read_asn1(&pk_ai_seq, cryptobyte_asn1::SEQUENCE) {
        return (nil, errors::new("x509: malformed public key algorithm identifier"))
    }
    let mutable pk_ai = pkix::AlgorithmIdentifier {}
    (pk_ai, err) = parse_ai(pk_ai_seq)
    if err != nil {
        return (nil, err)
    }
    cert.public_key_algorithm = get_public_key_algorithm_from_oid(pk_ai.algorithm)
    let mutable spk = asn1::BitString {}
    if not spki.read_asn1_bit_string(&spk) {
        return (nil, errors::new("x509: malformed subjectPublicKey"))
    }
    if cert.public_key_algorithm != UNKNOWN_PUBLIC_KEY_ALGORITHM {
        (cert.public_key, err) = parse_public_key(&PublicKeyInfo { algorithm: pk_ai, public_key: spk })
        if err != nil {
            return (nil, err)
        }
    }
    if cert.version > 1 {
        if not tbs.skip_optional_asn1((1 as cryptobyte_asn1::Tag).context_specific()) {
            return (nil, errors::new("x509: malformed issuerUniqueID"))
        }
        if not tbs.skip_optional_asn1((2 as cryptobyte_asn1::Tag).context_specific()) {
            return (nil, errors::new("x509: malformed subjectUniqueID"))
        }
        if cert.version == 3 {
            let mutable extensions: cryptobyte::StringValue = nil
            let mutable present: boolean = false
            if not tbs.read_optional_asn1(&extensions, &present, (3 as cryptobyte_asn1::Tag).constructed().context_specific()) {
                return (nil, errors::new("x509: malformed extensions"))
            }
            if present {
                let mutable seen_exts = ({string: boolean})::new()
                if not extensions.read_asn1(&extensions, cryptobyte_asn1::SEQUENCE) {
                    return (nil, errors::new("x509: malformed extensions"))
                }
                while not extensions.empty() {
                    let mutable extension: cryptobyte::StringValue = nil
                    if not extensions.read_asn1(&extension, cryptobyte_asn1::SEQUENCE) {
                        return (nil, errors::new("x509: malformed extension"))
                    }
                    let (ext, err) = parse_extension(extension)
                    if err != nil {
                        return (nil, err)
                    }
                    let oid_str = ext.id.string()
                    if seen_exts[oid_str] {
                        return (nil, fmt::errorf("x509: certificate contains duplicate extension with OID %q", oid_str))
                    }
                    seen_exts[oid_str] = true
                    cert.extensions = cert.extensions.appending(ext)
                }
                err = process_extensions(cert)
                if err != nil {
                    return (nil, err)
                }
            }
        }
    }
    let mutable signature = asn1::BitString {}
    if not input.read_asn1_bit_string(&signature) {
        return (nil, errors::new("x509: malformed signature"))
    }
    cert.signature = signature.right_align()
    return (cert, nil)
}

// parse_certificate parses a single certificate from the given ASN.1 DER data.
// Before Go 1.23, ParseCertificate accepted certificates with negative serial
// numbers. This behavior can be restored by including "x509negativeserial=1" in
// the GODEBUG environment variable.
export function parse_certificate(der: [byte]) -> (&Certificate, Error) {
    let (cert, err) = parse_certificate_inner(der)
    if err != nil {
        return (nil, err)
    }
    if der.length() != cert.raw.length() {
        return (nil, errors::new("x509: trailing data"))
    }
    return (cert, nil)
}

// parse_certificates parses one or more certificates from the given ASN.1 DER
// data. The certificates must be concatenated with no intermediate padding.
export function parse_certificates(mutable der: [byte]) -> ([&Certificate], Error) {
    let mutable certs: [&Certificate] = nil
    while der.length() > 0 {
        let (cert, err) = parse_certificate_inner(der)
        if err != nil {
            return (nil, err)
        }
        certs = certs.appending(cert)
        der = der[cert.raw.length()..]
    }
    return (certs, nil)
}

// The X.509 standards confusingly 1-indexed the version names, but 0-indexed
// the actual encoded version, so the version for X.509v2 is 1.
const X509V2_VERSION = 1

// parse_revocation_list parses a X509 v2 `Certificate` Revocation List from the given
// ASN.1 DER data.
export function parse_revocation_list(der: [byte]) -> (&RevocationList, Error) {
    let mutable rl = &RevocationList {}
    let mutable input = der as cryptobyte::StringValue
    if not input.read_asn1_element(&input, cryptobyte_asn1::SEQUENCE) {
        return (nil, errors::new("x509: malformed crl"))
    }
    rl.raw = input
    if not input.read_asn1(&input, cryptobyte_asn1::SEQUENCE) {
        return (nil, errors::new("x509: malformed crl"))
    }
    let mutable tbs: cryptobyte::StringValue = nil
    if not input.read_asn1_element(&tbs, cryptobyte_asn1::SEQUENCE) {
        return (nil, errors::new("x509: malformed tbs crl"))
    }
    rl.raw_tbs_revocation_list = tbs
    if not tbs.read_asn1(&tbs, cryptobyte_asn1::SEQUENCE) {
        return (nil, errors::new("x509: malformed tbs crl"))
    }
    let mutable version: integer = 0
    if not tbs.peek_asn1_tag(cryptobyte_asn1::INTEGER) {
        return (nil, errors::new("x509: unsupported crl version"))
    }
    if not tbs.read_asn1_integer(&version) {
        return (nil, errors::new("x509: malformed crl"))
    }
    if version != X509V2_VERSION {
        return (nil, fmt::errorf("x509: unsupported crl version: %d", version))
    }
    let mutable sig_ai_seq: cryptobyte::StringValue = nil
    if not tbs.read_asn1_element(&sig_ai_seq, cryptobyte_asn1::SEQUENCE) {
        return (nil, errors::new("x509: malformed signature algorithm identifier"))
    }
    rl.raw_signature_algorithm = sig_ai_seq
    if not sig_ai_seq.read_asn1(&sig_ai_seq, cryptobyte_asn1::SEQUENCE) {
        return (nil, errors::new("x509: malformed signature algorithm identifier"))
    }
    let mutable outer_sig_ai_seq: cryptobyte::StringValue = nil
    if not input.read_asn1(&outer_sig_ai_seq, cryptobyte_asn1::SEQUENCE) {
        return (nil, errors::new("x509: malformed algorithm identifier"))
    }
    if not bytes::equal(outer_sig_ai_seq, sig_ai_seq) {
        return (nil, errors::new("x509: inner and outer signature algorithm identifiers don't match"))
    }
    let (sig_ai, mutable err) = parse_ai(sig_ai_seq)
    if err != nil {
        return (nil, err)
    }
    rl.signature_algorithm = get_signature_algorithm_from_ai(sig_ai)
    let mutable signature = asn1::BitString {}
    if not input.read_asn1_bit_string(&signature) {
        return (nil, errors::new("x509: malformed signature"))
    }
    rl.signature = signature.right_align()
    let mutable issuer_seq: cryptobyte::StringValue = nil
    if not tbs.read_asn1_element(&issuer_seq, cryptobyte_asn1::SEQUENCE) {
        return (nil, errors::new("x509: malformed issuer"))
    }
    rl.raw_issuer = issuer_seq
    let mutable issuer_rd_ns: &pkix::RDNSequence = nil
    (issuer_rd_ns, err) = parse_name(issuer_seq)
    if err != nil {
        return (nil, err)
    }
    rl.issuer.fill_from_rdn_sequence(issuer_rd_ns)
    (rl.this_update, err) = read_asn1_time(&tbs)
    if err != nil {
        return (nil, err)
    }
    if tbs.peek_asn1_tag(cryptobyte_asn1::GENERALIZED_TIME) or tbs.peek_asn1_tag(cryptobyte_asn1::UTC_TIME) {
        (rl.next_update, err) = read_asn1_time(&tbs)
        if err != nil {
            return (nil, err)
        }
    }
    if tbs.peek_asn1_tag(cryptobyte_asn1::SEQUENCE) {
        let mutable revoked_seq: cryptobyte::StringValue = nil
        if not tbs.read_asn1(&revoked_seq, cryptobyte_asn1::SEQUENCE) {
            return (nil, errors::new("x509: malformed crl"))
        }
        while not revoked_seq.empty() {
            let mutable rce = RevocationListEntry {}
            let mutable cert_seq: cryptobyte::StringValue = nil
            if not revoked_seq.read_asn1_element(&cert_seq, cryptobyte_asn1::SEQUENCE) {
                return (nil, errors::new("x509: malformed crl"))
            }
            rce.raw = cert_seq
            if not cert_seq.read_asn1(&cert_seq, cryptobyte_asn1::SEQUENCE) {
                return (nil, errors::new("x509: malformed crl"))
            }
            rce.serial_number = &big::Int {}
            if not cert_seq.read_asn1_integer(rce.serial_number) {
                return (nil, errors::new("x509: malformed serial number"))
            }
            (rce.revocation_time, err) = read_asn1_time(&cert_seq)
            if err != nil {
                return (nil, err)
            }
            let mutable extensions: cryptobyte::StringValue = nil
            let mutable present: boolean = false
            if not cert_seq.read_optional_asn1(&extensions, &present, cryptobyte_asn1::SEQUENCE) {
                return (nil, errors::new("x509: malformed extensions"))
            }
            if present {
                while not extensions.empty() {
                    let mutable extension: cryptobyte::StringValue = nil
                    if not extensions.read_asn1(&extension, cryptobyte_asn1::SEQUENCE) {
                        return (nil, errors::new("x509: malformed extension"))
                    }
                    let (ext, err) = parse_extension(extension)
                    if err != nil {
                        return (nil, err)
                    }
                    if ext.id.equal(oid_extension_reason_code) {
                        let mutable val = ext.value as cryptobyte::StringValue
                        if not val.read_asn1_enum(&rce.reason_code) {
                            return (nil, fmt::errorf("x509: malformed reasonCode extension"))
                        }
                    }
                    rce.extensions = rce.extensions.appending(ext)
                }
            }
            rl.revoked_certificate_entries = rl.revoked_certificate_entries.appending(rce)
            let rc_deprecated = pkix::RevokedCertificate { serial_number: rce.serial_number, revocation_time: rce.revocation_time, extensions: rce.extensions }
            rl.revoked_certificates = rl.revoked_certificates.appending(rc_deprecated)
        }
    }
    let mutable extensions: cryptobyte::StringValue = nil
    let mutable present: boolean = false
    if not tbs.read_optional_asn1(&extensions, &present, (0 as cryptobyte_asn1::Tag).constructed().context_specific()) {
        return (nil, errors::new("x509: malformed extensions"))
    }
    if present {
        if not extensions.read_asn1(&extensions, cryptobyte_asn1::SEQUENCE) {
            return (nil, errors::new("x509: malformed extensions"))
        }
        while not extensions.empty() {
            let mutable extension: cryptobyte::StringValue = nil
            if not extensions.read_asn1(&extension, cryptobyte_asn1::SEQUENCE) {
                return (nil, errors::new("x509: malformed extension"))
            }
            let (ext, mutable err) = parse_extension(extension)
            if err != nil {
                return (nil, err)
            }
            if ext.id.equal(oid_extension_authority_key_id) {
                (rl.authority_key_id, err) = parse_authority_key_identifier(ext)
                if err != nil {
                    return (nil, err)
                }
            } else if ext.id.equal(oid_extension_crl_number) {
                let mutable value = ext.value as cryptobyte::StringValue
                rl.number = &big::Int {}
                if not value.read_asn1_integer(rl.number) {
                    return (nil, errors::new("x509: malformed crl number"))
                }
            }
            rl.extensions = rl.extensions.appending(ext)
        }
    }
    return (rl, nil)
}

// domain_name_valid is an alloc-less version of the checks that
// domainToReverseLabels does.
function domain_name_valid(mutable s: string, constraint: boolean) -> boolean {
    if s.length() == 0 {
        return true
    }
    if s[s.length() - 1] == '.' {
        return false
    }
    let mutable last_dot = -1
    if constraint and s[0] == '.' {
        s = s[1..]
    }
    {
        let mutable i = 0
        while i <= s.length() {
            if i < s.length() and (s[i] < 33 or s[i] > 126) {
                return false
            }
            if i == s.length() or s[i] == '.' {
                let mutable label_len = i
                if last_dot >= 0 {
                    label_len -= last_dot + 1
                }
                if label_len == 0 {
                    return false
                }
                last_dot = i
            }
            i += 1
        }
    }
    return true
}
