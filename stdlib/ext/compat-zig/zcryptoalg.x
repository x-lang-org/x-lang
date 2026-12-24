// X standard library: remaining std.crypto certificate/TLS helpers (module zcryptoalg)
// Certificate pools and chains are modeled with the existing X509 types from
// x509.x; TLS extension encoding follows RFC 8446 wire framing.

module zcryptoalg

import bytes
import errors
import x509

record ZigTlsDecoder {
    length: integer,
    position: integer,
}

function zcryptoalg_bundle_deinit(pool: X509CertPool) -> X509CertPool {
    return x509.new_cert_pool()
}

function zcryptoalg_bundle_rescan(pool: X509CertPool, pem_texts: [string]) -> Result<(X509CertPool, integer), Error> {
    let mutable mut_pool = pool
    let mutable mut_added = 0
    let mutable i = 0
    while i < pem_texts.length() {
        let count = x509.cert_pool_append_certs_from_pem(mut_pool, pem_texts[i])
        mut_added = mut_added + count
        i = i + 1
    }
    return Result.ok(value: (mut_pool, mut_added))
}

function zcryptoalg_chain_deinit(chain: [X509Certificate]) -> [X509Certificate] {
    let empty: [X509Certificate] = []
    return empty
}

function zcryptoalg_tls_decoder_new(length: integer) -> ZigTlsDecoder {
    return ZigTlsDecoder(length: length, position: 0)
}
function zcryptoalg_tls_decoder_eof(decoder: ZigTlsDecoder) -> boolean {
    return decoder.position >= decoder.length
}

function zcryptoalg_append_u16(out: Bytes, value: integer) {
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, value & 255)
}

function zcryptoalg_tls_extension(extension_type: integer, data: Bytes) -> Bytes {
    let out = bytes.new(capacity: 4 + bytes.length(data))
    zcryptoalg_append_u16(out, extension_type)
    zcryptoalg_append_u16(out, bytes.length(data))
    bytes.append_bytes(out, data)
    return out
}
