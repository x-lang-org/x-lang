// Copyright 2018 Google Inc. All Rights Reserved.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.
// Package transport provides a mechanism to send requests with https cert,
// key, and CA.

// Translated from go1.27.5 src/cmd/vendor/github.com/google/pprof/internal/transport/transport.go
module transport

import crypto.tls
import crypto.x509
import fmt
import net.http
import os
import sync
import "github.com/google/pprof/internal/plugin"

struct Transport {
    cert: &string,
    key: &string,
    ca: &string,
    ca_cert_pool: &x509::CertPool,
    certs: [tls::Certificate],
    init_once: sync::Once,
    init_err: Error,
}

const EXTRA_USAGE = "    -tls_cert             TLS client certificate file for fetching profile and symbols\n    -tls_key              TLS private key file for fetching profile and symbols\n    -tls_ca               TLS CA certs file for fetching profile and symbols"

// new returns a round tripper for making requests with the
// specified cert, key, and ca. The flags tls_cert, tls_key, and tls_ca are
// added to the flagset to allow a user to specify the cert, key, and ca. If
// the flagset is nil, no flags will be added, and users will not be able to
// use these flags.
export function new(flagset: plugin::FlagSet) -> http::RoundTripper {
    if flagset == nil {
        return &Transport {}
    }
    flagset.add_extra_usage(EXTRA_USAGE)
    return &Transport { cert: flagset.string("tls_cert", "", "TLS client certificate file for fetching profile and symbols"), key: flagset.string("tls_key", "", "TLS private key file for fetching profile and symbols"), ca: flagset.string("tls_ca", "", "TLS CA certs file for fetching profile and symbols") }
}

// Transport.initialize uses the cert, key, and ca to initialize the certs
// to use these when making requests.
function (mutable tr: &Transport).initialize() -> Error {
    let mutable cert: string = ""
    let mutable key: string = ""
    let mutable ca: string = ""
    if tr.cert != nil {
        cert = *tr.cert
    }
    if tr.key != nil {
        key = *tr.key
    }
    if tr.ca != nil {
        ca = *tr.ca
    }
    if cert != "" and key != "" {
        let (tls_cert, err) = tls::load_x509_key_pair(cert, key)
        if err != nil {
            return fmt::errorf("could not load certificate/key pair specified by -tls_cert and -tls_key: %v", err)
        }
        tr.certs = [tls_cert]
    } else if cert == "" and key != "" {
        return fmt::errorf("-tls_key is specified, so -tls_cert must also be specified")
    } else if cert != "" and key == "" {
        return fmt::errorf("-tls_cert is specified, so -tls_key must also be specified")
    }
    if ca != "" {
        let mutable ca_cert_pool = x509::new_cert_pool()
        let (ca_cert, err) = os::read_file(ca)
        if err != nil {
            return fmt::errorf("could not load CA specified by -tls_ca: %v", err)
        }
        ca_cert_pool.append_certs_from_pem(ca_cert)
        tr.ca_cert_pool = ca_cert_pool
    }
    return nil
}

// Transport.round_trip executes a single HTTP transaction, returning
// a Response for the provided Request.
export function (mutable tr: &Transport).round_trip(mutable req: &http::Request) -> (&http::Response, Error) {
    tr.init_once.do(function() {
        tr.init_err = tr.initialize()
    })
    if tr.init_err != nil {
        return (nil, tr.init_err)
    }
    let mutable tls_config = &tls::Config { root_c_as: tr.ca_cert_pool, certificates: tr.certs }
    if req.url.scheme == "https+insecure" {
        let mutable r = *req
        *r.url = *req.url
        req = &r
        tls_config.insecure_skip_verify = true
        req.url.scheme = "https"
    }
    let mutable transport = http::Transport { proxy: http::proxy_from_environment, tls_client_config: tls_config }
    return transport.round_trip(req)
}
