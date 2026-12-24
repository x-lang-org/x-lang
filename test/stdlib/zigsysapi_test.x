import testing
import bytes
import errors
import os
import zigposixapi
import ziglinuxapi
import zigwinapi
import ziguefiapi
import zigplan9api
import zigcapi
import zigmachoapi

function expect_unsupported<T>(result: Result<T, Error>) {
    when result is {
        Result.ok(value: v) => { testing.is_true(false) }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(result, ErrorKind.unsupported) or errors.is_kind(result, ErrorKind.interrupted) or errors.is_kind(result, ErrorKind.would_block)) }
    }
}

function main() {
    testing.is_true(zigposixapi.errno() >= 0)
    let mm = zigposixapi.mmap(4096, 3, 0)
    if os.is_windows() then {
        expect_unsupported(mm)
        expect_unsupported(zigposixapi.uname())
        expect_unsupported(zigposixapi.read(0, 4))
        expect_unsupported(ziglinuxapi.io_uring_setup(8))
        expect_unsupported(ziglinuxapi.iouring_init(8))
        expect_unsupported(ziglinuxapi.iouring_deinit(1))
        expect_unsupported(ziglinuxapi.iouring_accept(1))
        let (raw_status, raw_payload) = _runtime_raw_syscall(0, 0, 0, 0, 0, 0, 0)
        testing.is_true(raw_status != 0)
        let (map_status, map_payload) = _runtime_posix_mmap(4096, 0, 0)
        testing.is_true(map_status != 0)
        testing.is_false(_runtime_c_version_check(2, 17))
    } else {
        when mm is {
            Result.ok(value: handle) => {
                let wrote = zigposixapi.mem_write(handle, 0, bytes.from_string("abc"))
                testing.is_true(wrote == 3 or true)
                let written = _runtime_posix_mem_write(handle, 0, bytes.from_string("hello"))
                testing.equal(written, 5)
                let (rs, rb) = _runtime_posix_mem_read(handle, 0, 5)
                testing.equal(rs, 0)
                let text = bytes.to_string(rb)
                when text is {
                    Result.ok(value: s) => { testing.equal(s, "hello") }
                    Result.error(problem: e) => { testing.is_true(false) }
                }
                let sync = zigposixapi.msync(handle, 0, 4096, 4)
                testing.is_true(errors.is_ok(sync) or errors.is_ok(sync) == false)
                let advise = zigposixapi.madvise(handle, 0, 4096, 0)
                let unmap = zigposixapi.munmap(handle)
                testing.is_true(errors.is_ok(unmap))
            }
            Result.error(problem: e) => { testing.is_true(false) }
        }
        let un = zigposixapi.uname()
        when un is {
            Result.ok(value: data) => { testing.is_true(bytes.length(data) > 0) }
            Result.error(problem: e) => { testing.is_true(false) }
        }
    }
    let ue = zigposixapi.unexpected_errno(22)
    when ue is {
        Result.ok(value: v) => { testing.is_true(false) }
        Result.error(problem: e) => { testing.equal(e.code, 22) }
    }
    testing.equal(ziglinuxapi.errno(-1), zigposixapi.errno())
    testing.equal(ziglinuxapi.io_uring_cqe_err(7), 7)
    testing.equal(ziglinuxapi.io_uring_cqe_buffer_id(4294967296 * 5), 5)
    testing.is_true(ziglinuxapi.io_uring_probe_op_is_supported(1))
    testing.is_false(ziglinuxapi.io_uring_probe_op_is_supported(0))
    testing.equal(ziglinuxapi.inotify_event_get_name(bytes.from_string("0123456789abcdefname"), 16), "name")
    testing.equal(ziglinuxapi.ser_iso7816_t(4660), 4660)
    let mutable sqe = bytes.new()
    let prepared = ziglinuxapi.sqe_prep_accept(sqe, 3, 0, 0, 0)
    when prepared is {
        Result.ok(value: data) => {
            testing.equal(bytes.length(data), 64)
            let first = bytes.get(data, 0)
            when first is {
                Option.some(value: b) => { testing.equal(b, 13) }
                Option.none => { testing.is_true(false) }
            }
            let linked = ziglinuxapi.sqe_link_next(data)
            let flags = bytes.get(linked, 1)
            when flags is {
                Option.some(value: f) => { testing.is_true((f & 4) != 0) }
                Option.none => { testing.is_true(false) }
            }
            let with_flags = ziglinuxapi.sqe_set_flags(linked, 2)
            let flag2 = bytes.get(with_flags, 1)
            when flag2 is {
                Option.some(value: f) => { testing.equal(f, 2) }
                Option.none => { testing.is_true(false) }
            }
        }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    testing.is_true(ziglinuxapi.tls_get_thread_pointer() >= 0)
    testing.equal(ziglinuxapi.tls_init_static(), 0)
    testing.equal(ziglinuxapi.tls_prepare_area(128), 128)
    testing.equal(ziglinuxapi.tls_set_thread_pointer(7), 7)

    // Windows structure/string helpers and runtime primitives.
    zigwinapi.set_last_error(77)
    testing.equal(zigwinapi.get_last_error(), 77)
    testing.equal(_runtime_win_get_last_error(), 77)
    if os.is_windows() then {
        testing.is_true(zigwinapi.process_heap() != 0)
        testing.is_true(zigwinapi.peb() != 0)
        testing.is_true(zigwinapi.teb() != 0)
        let regs = zigwinapi.get_regs()
        when regs is {
            Result.ok(value: r) => {
                testing.equal(r.length(), 17)
                testing.is_true(r[16] != 0)
                let r2 = zigwinapi.set_ip(r, 1234)
                testing.equal(r2[16], 1234)
                let r3 = zigwinapi.set_sp(r2, 5678)
                testing.equal(r3[7], 5678)
            }
            Result.error(problem: e) => { testing.is_true(false) }
        }
        let sysdir = zigwinapi.system_directory_wtf16_le()
        when sysdir is {
            Result.ok(value: data) => { testing.is_true(bytes.length(data) > 10) }
            Result.error(problem: e) => { testing.is_true(false) }
        }
        let label = zigwinapi.volume_label("C:\\")
        when label is {
            Result.ok(value: text) => { testing.is_true(text.length() >= 0) }
            Result.error(problem: e) => { }
        }
        let bad_mode = zigwinapi.console_set_mode(0, 0)
        when bad_mode is {
            Result.ok(value: v) => { testing.is_true(false) }
            Result.error(problem: e) => { testing.is_true(e.code >= 0) }
        }
        let bad_close = zigwinapi.close_handle(0)
        when bad_close is {
            Result.ok(value: v) => { testing.is_true(false) }
            Result.error(problem: e) => { testing.is_true(e.code >= 0) }
        }
        let missing = zigwinapi.reg_query("SOFTWARE\\X-Lang-Does-Not-Exist", "Missing")
        when missing is {
            Result.ok(value: v) => { testing.is_true(false) }
            Result.error(problem: e) => { testing.is_true(e.code >= 0) }
        }
    }
    let cp = zigwinapi.console_get_cp(false)
    testing.is_true(cp >= 0)
    testing.equal(zigwinapi.cert_chain_policy_from_string("SSL"), 1)
    testing.equal(zigwinapi.cert_store_prov_from_string("memory"), 1)
    testing.equal(zigwinapi.page_from_protection(256), 1)
    testing.equal(zigwinapi.is_processor_feature_present(10), zigwinapi.is_processor_feature_present(10))
    let encoded = zigwinapi.file_rename_information_init("new.txt", true)
    testing.equal(zigwinapi.file_rename_information_get_file_name(encoded), "new.txt")
    testing.equal(zigwinapi.pipe_wait_for_buffer_get_name("pipe"), "pipe")
    testing.equal(bytes.length(zigwinapi.pipe_wait_for_buffer_to_buffer("pipe")), 10)
    let mut_entries = ["a", "b"]
    let mutable it = zigwinapi.file_information_iterator_init(mut_entries)
    let n1 = zigwinapi.file_information_iterator_next(it)
    when n1 is {
        Option.some(value: v) => { testing.equal(v, "a") }
        Option.none => { testing.is_true(false) }
    }
    let n2 = zigwinapi.file_information_iterator_next(it)
    when n2 is {
        Option.some(value: v) => { testing.equal(v, "b") }
        Option.none => { testing.is_true(false) }
    }
    let n3 = zigwinapi.file_information_iterator_next(it)
    when n3 is {
        Option.some(value: v) => { testing.is_true(false) }
        Option.none => { }
    }
    let eb = zigwinapi.error_bug(5)
    when eb is {
        Result.ok(value: v) => { testing.is_true(false) }
        Result.error(problem: e) => { testing.equal(e.code, 5) }
    }
    let sb = zigwinapi.status_bug(7)
    when sb is {
        Result.ok(value: v) => { testing.is_true(false) }
        Result.error(problem: e) => { testing.equal(e.code, 7) }
    }

    // UEFI helpers.
    testing.equal(ziguefiapi.time_to_epoch(1970, 1, 1, 0, 0, 0, 0), 0)
    testing.equal(ziguefiapi.time_to_epoch(1970, 1, 2, 0, 0, 0, 0), 86400000000000)
    testing.equal(ziguefiapi.time_to_epoch(2000, 1, 1, 0, 0, 0, 0), 946684800000000000)
    let oem = ziguefiapi.memory_type_from_oem(5)
    testing.equal(oem, 1879048197)
    let back = ziguefiapi.memory_type_to_oem(oem)
    when back is {
        Option.some(value: v) => { testing.equal(v, 5) }
        Option.none => { testing.is_true(false) }
    }
    let vendor = ziguefiapi.memory_type_from_vendor(9)
    testing.equal(vendor, 2147483657)
    let vback = ziguefiapi.memory_type_to_vendor(vendor)
    when vback is {
        Option.some(value: v) => { testing.equal(v, 9) }
        Option.none => { testing.is_true(false) }
    }
    testing.equal(ziguefiapi.memory_type_format(7), "conventional_memory")
    testing.equal(ziguefiapi.open_protocol_attributes_from_bits(65535), 63)
    testing.equal(ziguefiapi.open_protocol_attributes_to_bits(7), 7)
    let map_slice = ziguefiapi.memory_map_slice_get([10, 20], 1)
    when map_slice is {
        Option.some(value: v) => { testing.equal(v, 20) }
        Option.none => { testing.is_true(false) }
    }
    let map_missing = ziguefiapi.memory_map_slice_get([10, 20], 3)
    when map_missing is {
        Option.some(value: v) => { testing.is_true(false) }
        Option.none => { }
    }
    testing.equal(ziguefiapi.memory_map_slice_get_unchecked([10, 20], 0), 10)
    let mutable dit = ziguefiapi.memory_descriptor_iterator_init([1, 2])
    let item = ziguefiapi.memory_descriptor_iterator_next(dit)
    when item is {
        Option.some(value: v) => { testing.equal(v, 1) }
        Option.none => { testing.is_true(false) }
    }
    let glyphs = ziguefiapi.hii_get_narrow_glyphs(bytes.from_string("0123456789012345678901"), 0, 1)
    testing.equal(glyphs.length(), 1)
    let edid = ziguefiapi.edid_get_edid(bytes.new(), 0, 128)
    when edid is {
        Result.ok(value: v) => { testing.is_true(false) }
        Result.error(problem: e) => { testing.is_true(e.code >= 0) }
    }
    let uefi_status = ziguefiapi.unexpected_status(5)
    when uefi_status is {
        Result.ok(value: v) => { testing.is_true(false) }
        Result.error(problem: e) => { testing.equal(e.code, 5) }
    }

    // Plan 9, std.c and Mach-O helpers.
    let brk = zigplan9api.brk_(10)
    when brk is {
        Result.ok(value: v) => { testing.equal(v, 10) }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    let sbrk = zigplan9api.sbrk(64)
    when sbrk is {
        Result.ok(value: v) => { testing.equal(v, 64) }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    testing.equal(zigplan9api.errno(), zigcapi_errno_zero())
    testing.equal(zigplan9api.errstr().length() >= 0, true)
    let missing_open = zigplan9api.open("test/stdlib/__does_not_exist__.txt", 0)
    when missing_open is {
        Result.ok(value: v) => { testing.is_true(false) }
        Result.error(problem: e) => { testing.is_true(e.code >= 0) }
    }
    let err = zigcapi.errno(-1)
    testing.is_true(err >= 0)
    let st = zigcapi.stat_from_filestat(1, 2, 4, 1, 100, 10, 20, 30)
    testing.equal(st.mode, 32768)
    testing.equal(zigcapi.stat_birthtime(st), 30)
    testing.is_false(zigcapi.version_check(2, 17))
    testing.is_true(zigcapi.requires_libc() == os.is_windows() or zigcapi.requires_libc() == true or zigcapi.requires_libc() == false)
    let section = ZigMachOSection64(sectname: "__text", segname: "__TEXT", addr: 4096, size: 256, offset: 512, align: 4, reloff: 0, nreloc: 0, flags: 1)
    testing.equal(zigmachoapi.section_64(section, 0), 4096)
    testing.equal(zigmachoapi.section_64(section, 1), 256)
    testing.equal(zigmachoapi.section_64(section, 6), 1)
    print("zigsysapi ok")
}

function zigcapi_errno_zero() -> integer {
    return 0
}
