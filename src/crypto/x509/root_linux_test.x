// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux

// Translated from go1.27.5 src/crypto/x509/root_linux_test.go
module x509

import encoding.pem
import fmt
import internal.testenv
import os
import syscall
import testing

export function test_set_fallback_roots(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping test in short mode")
    }
    let test = function(mutable t: &testing::T, name: string, f: (&testing::T) -> unit) {
        t.run(name, function(mutable t: &testing::T) {
            if os::getenv("CRYPTO_X509_SETFALLBACKROOTS_TEST") != "1" {
                let mutable cmd = testenv::command(t, testenv::executable(t), fmt::sprintf("-test.run=^%v$", t.common.name()), "-test.v")
                cmd.env = os::environ().appending("CRYPTO_X509_SETFALLBACKROOTS_TEST=1")
                cmd.sys_proc_attr = &syscall::SysProcAttr { cloneflags: syscall::CLONE_NEWNS | syscall::CLONE_NEWUSER, uid_mappings: [syscall::SysProcIDMap { container_id: 0, host_id: os::getuid(), size: 1 }], gid_mappings: [syscall::SysProcIDMap { container_id: 0, host_id: os::getgid(), size: 1 }] }
                let (out, err) = cmd.combined_output()
                if testenv::syscall_is_not_supported(err) {
                    t.common.skipf("skipping: could not start process with CLONE_NEWNS and CLONE_NEWUSER: %v", err)
                }
                t.common.logf("running with CRYPTO_X509_SETFALLBACKROOTS_TEST=1:\n%s", out)
                if err != nil {
                    t.common.errorf("CRYPTO_X509_SETFALLBACKROOTS_TEST=1 subprocess failed: %v", err)
                }
                return
            }
            {
                let err = syscall::mount(t.common.temp_dir(), "/etc", "", syscall::MS_BIND, "")
                if err != nil {
                    if testenv::syscall_is_not_supported(err) {
                        t.common.skipf("Failed to mount /etc: %v", err)
                    }
                    t.common.fatalf("Failed to mount /etc: %v", err)
                }
            }
            t.common.cleanup(function() {
                {
                    let err = syscall::unmount("/etc", 0)
                    if err != nil {
                        t.common.errorf("failed to unmount /etc: %v", err)
                    }
                }
            })
            f(t)
        })
    }
    let new_fallback_cert_pool = function(mutable t: &testing::T) -> &CertPool {
        t.common.helper()
        const FALLBACK_CERT = "-----BEGIN CERTIFICATE-----\nMIICGzCCAaGgAwIBAgIQQdKd0XLq7qeAwSxs6S+HUjAKBggqhkjOPQQDAzBPMQsw\nCQYDVQQGEwJVUzEpMCcGA1UEChMgSW50ZXJuZXQgU2VjdXJpdHkgUmVzZWFyY2gg\nR3JvdXAxFTATBgNVBAMTDElTUkcgUm9vdCBYMjAeFw0yMDA5MDQwMDAwMDBaFw00\nMDA5MTcxNjAwMDBaME8xCzAJBgNVBAYTAlVTMSkwJwYDVQQKEyBJbnRlcm5ldCBT\nZWN1cml0eSBSZXNlYXJjaCBHcm91cDEVMBMGA1UEAxMMSVNSRyBSb290IFgyMHYw\nEAYHKoZIzj0CAQYFK4EEACIDYgAEzZvVn4CDCuwJSvMWSj5cz3es3mcFDR0HttwW\n+1qLFNvicWDEukWVEYmO6gbf9yoWHKS5xcUy4APgHoIYOIvXRdgKam7mAHf7AlF9\nItgKbppbd9/w+kHsOdx1ymgHDB/qo0IwQDAOBgNVHQ8BAf8EBAMCAQYwDwYDVR0T\nAQH/BAUwAwEB/zAdBgNVHQ4EFgQUfEKWrt5LSDv6kviejM9ti6lyN5UwCgYIKoZI\nzj0EAwMDaAAwZQIwe3lORlCEwkSHRhtFcP9Ymd70/aTSVaYgLXTWNLxBo1BfASdW\ntL4ndQavEi51mI38AjEAi/V3bNTIZargCyzuFJ0nN6T5U6VR5CmD1/iQMVtCnwr1\n/q4AaOeMSQ+2b1tbFfLn\n-----END CERTIFICATE-----\n"
        let (b, _) = pem::decode(FALLBACK_CERT as [byte])
        let (cert, err) = parse_certificate(b.bytes)
        if err != nil {
            t.common.fatal(err)
        }
        let mutable p = new_cert_pool()
        p.add_cert(cert)
        return p
    }
    let install_system_root_c_as = function(mutable t: &testing::T) {
        t.common.helper()
        const SYSTEM_C_AS = "-----BEGIN CERTIFICATE-----\nMIIFazCCA1OgAwIBAgIRAIIQz7DSQONZRGPgu2OCiwAwDQYJKoZIhvcNAQELBQAw\nTzELMAkGA1UEBhMCVVMxKTAnBgNVBAoTIEludGVybmV0IFNlY3VyaXR5IFJlc2Vh\ncmNoIEdyb3VwMRUwEwYDVQQDEwxJU1JHIFJvb3QgWDEwHhcNMTUwNjA0MTEwNDM4\nWhcNMzUwNjA0MTEwNDM4WjBPMQswCQYDVQQGEwJVUzEpMCcGA1UEChMgSW50ZXJu\nZXQgU2VjdXJpdHkgUmVzZWFyY2ggR3JvdXAxFTATBgNVBAMTDElTUkcgUm9vdCBY\nMTCCAiIwDQYJKoZIhvcNAQEBBQADggIPADCCAgoCggIBAK3oJHP0FDfzm54rVygc\nh77ct984kIxuPOZXoHj3dcKi/vVqbvYATyjb3miGbESTtrFj/RQSa78f0uoxmyF+\n0TM8ukj13Xnfs7j/EvEhmkvBioZxaUpmZmyPfjxwv60pIgbz5MDmgK7iS4+3mX6U\nA5/TR5d8mUgjU+g4rk8Kb4Mu0UlXjIB0ttov0DiNewNwIRt18jA8+o+u3dpjq+sW\nT8KOEUt+zwvo/7V3LvSye0rgTBIlDHCNAymg4VMk7BPZ7hm/ELNKjD+Jo2FR3qyH\nB5T0Y3HsLuJvW5iB4YlcNHlsdu87kGJ55tukmi8mxdAQ4Q7e2RCOFvu396j3x+UC\nB5iPNgiV5+I3lg02dZ77DnKxHZu8A/lJBdiB3QW0KtZB6awBdpUKD9jf1b0SHzUv\nKBds0pjBqAlkd25HN7rOrFleaJ1/ctaJxQZBKT5ZPt0m9STJEadao0xAH0ahmbWn\nOlFuhjuefXKnEgV4We0+UXgVCwOPjdAvBbI+e0ocS3MFEvzG6uBQE3xDk3SzynTn\njh8BCNAw1FtxNrQHusEwMFxIt4I7mKZ9YIqioymCzLq9gwQbooMDQaHWBfEbwrbw\nqHyGO0aoSCqI3Haadr8faqU9GY/rOPNk3sgrDQoo//fb4hVC1CLQJ13hef4Y53CI\nrU7m2Ys6xt0nUW7/vGT1M0NPAgMBAAGjQjBAMA4GA1UdDwEB/wQEAwIBBjAPBgNV\nHRMBAf8EBTADAQH/MB0GA1UdDgQWBBR5tFnme7bl5AFzgAiIyBpY9umbbjANBgkq\nhkiG9w0BAQsFAAOCAgEAVR9YqbyyqFDQDLHYGmkgJykIrGF1XIpu+ILlaS/V9lZL\nubhzEFnTIZd+50xx+7LSYK05qAvqFyFWhfFQDlnrzuBZ6brJFe+GnY+EgPbk6ZGQ\n3BebYhtF8GaV0nxvwuo77x/Py9auJ/GpsMiu/X1+mvoiBOv/2X/qkSsisRcOj/KK\nNFtY2PwByVS5uCbMiogziUwthDyC3+6WVwW6LLv3xLfHTjuCvjHIInNzktHCgKQ5\nORAzI4JMPJ+GslWYHb4phowim57iaztXOoJwTdwJx4nLCgdNbOhdjsnvzqvHu7Ur\nTkXWStAmzOVyyghqpZXjFaH3pO3JLF+l+/+sKAIuvtd7u+Nxe5AW0wdeRlN8NwdC\njNPElpzVmbUq4JUagEiuTDkHzsxHpFKVK7q4+63SM1N95R1NbdWhscdCb+ZAJzVc\noyi3B43njTOQ5yOf+1CceWxG1bQVs5ZufpsMljq4Ui0/1lvh+wjChP4kqKOJ2qxq\n4RgqsahDYVvTH9w7jXbyLeiNdd8XM2w9U/t7y0Ff/9yi0GE44Za4rF2LN9d11TPA\nmRGunUHBcnWEvgJBQl9nJEiU0Zsnvgc/ubhPgXRR4Xq37Z0j4r7g1SgEEzwxA57d\nemyPxgcYxn/eR44/KJ4EBs+lVDR3veyJm+kXQ99b21/+jh5Xos1AnX5iItreGCc=\n-----END CERTIFICATE-----\n"
        {
            let err = os::mkdir_all("/etc/ssl/certs", 0o6660)
            if err != nil {
                t.common.fatal(err)
            }
        }
        {
            let err = os::write_file("/etc/ssl/certs/ca-certificates.crt", SYSTEM_C_AS as [byte], 0o666)
            if err != nil {
                t.common.fatal(err)
            }
        }
    }
    test(t, "after_first_load_no_system_CAs", function(mutable t: &testing::T) {
        system_cert_pool()
        let fallback = new_fallback_cert_pool(t)
        set_fallback_roots(fallback)
        let (mutable got, err) = system_cert_pool()
        if err != nil {
            t.common.fatal(err)
        }
        if not got.equal(fallback) {
            t.common.fatal("SystemCertPool returned a non-fallback CertPool")
        }
    })
    test(t, "after_first_load_system_CA_read_error", function(mutable t: &testing::T) {
        {
            let err = os::mkdir_all("/etc/ssl/certs/ca-certificates.crt", 0o666)
            if err != nil {
                t.common.fatal(err)
            }
        }
        let (_, mutable err) = system_cert_pool()
        if err == nil {
            t.common.fatal("unexpected success")
        }
        let fallback = new_fallback_cert_pool(t)
        set_fallback_roots(fallback)
        let mutable got: &CertPool = nil
        (got, err) = system_cert_pool()
        if err != nil {
            t.common.fatal(err)
        }
        if not got.equal(fallback) {
            t.common.fatal("SystemCertPool returned a non-fallback CertPool")
        }
    })
    test(t, "after_first_load_with_system_CAs", function(mutable t: &testing::T) {
        install_system_root_c_as(t)
        system_cert_pool()
        let fallback = new_fallback_cert_pool(t)
        set_fallback_roots(fallback)
        let (mutable got, err) = system_cert_pool()
        if err != nil {
            t.common.fatal(err)
        }
        if got.equal(fallback) {
            t.common.fatal("SystemCertPool returned the fallback CertPool")
        }
    })
    test(t, "before_first_load_no_system_CAs", function(mutable t: &testing::T) {
        let fallback = new_fallback_cert_pool(t)
        set_fallback_roots(fallback)
        let (mutable got, err) = system_cert_pool()
        if err != nil {
            t.common.fatal(err)
        }
        if not got.equal(fallback) {
            t.common.fatal("SystemCertPool returned a non-fallback CertPool")
        }
    })
    test(t, "before_first_load_system_CA_read_error", function(mutable t: &testing::T) {
        {
            let err = os::mkdir_all("/etc/ssl/certs/ca-certificates.crt", 0o666)
            if err != nil {
                t.common.fatal(err)
            }
        }
        let fallback = new_fallback_cert_pool(t)
        set_fallback_roots(fallback)
        let (mutable got, err) = system_cert_pool()
        if err != nil {
            t.common.fatal(err)
        }
        if not got.equal(fallback) {
            t.common.fatal("SystemCertPool returned a non-fallback CertPool")
        }
    })
    test(t, "before_first_load_with_system_CAs", function(mutable t: &testing::T) {
        install_system_root_c_as(t)
        let fallback = new_fallback_cert_pool(t)
        set_fallback_roots(fallback)
        let (mutable got, err) = system_cert_pool()
        if err != nil {
            t.common.fatal(err)
        }
        if got.equal(fallback) {
            t.common.fatal("SystemCertPool returned the fallback CertPool")
        }
    })
    test(t, "before_first_load_force_godebug", function(mutable t: &testing::T) {
        testenv::set_godebug(t, "x509usefallbackroots=1")
        install_system_root_c_as(t)
        let fallback = new_fallback_cert_pool(t)
        set_fallback_roots(fallback)
        let (mutable got, err) = system_cert_pool()
        if err != nil {
            t.common.fatal(err)
        }
        if not got.equal(fallback) {
            t.common.fatal("SystemCertPool returned a non-fallback CertPool")
        }
    })
    test(t, "after_first_load_force_godebug", function(mutable t: &testing::T) {
        testenv::set_godebug(t, "x509usefallbackroots=1")
        install_system_root_c_as(t)
        system_cert_pool()
        let fallback = new_fallback_cert_pool(t)
        set_fallback_roots(fallback)
        let (mutable got, err) = system_cert_pool()
        if err != nil {
            t.common.fatal(err)
        }
        if not got.equal(fallback) {
            t.common.fatal("SystemCertPool returned a non-fallback CertPool")
        }
    })
    test(t, "after_first_load_force_godebug_no_system_certs", function(mutable t: &testing::T) {
        testenv::set_godebug(t, "x509usefallbackroots=1")
        system_cert_pool()
        let fallback = new_fallback_cert_pool(t)
        set_fallback_roots(fallback)
        let (mutable got, err) = system_cert_pool()
        if err != nil {
            t.common.fatal(err)
        }
        if not got.equal(fallback) {
            t.common.fatal("SystemCertPool returned a non-fallback CertPool")
        }
    })
}
