// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/vendor/golang.org/x/sys/unix/ioctl_linux.x
module unix

import unsafe

//x:linkname ioctl_ret_int cmd/vendor/golang.org/x/sys/unix.IoctlRetInt
// ioctl_ret_int performs an ioctl operation specified by req on a device
// associated with opened file descriptor fd, and returns a non-negative
// integer that is returned by the ioctl syscall.
export function ioctl_ret_int(fd: integer, req: uint) -> (integer, Error) {
    let (ret, _, err) = syscall(SYS_IOCTL, fd as uintptr, req as uintptr, 0)
    if err != 0 {
        return (0, err)
    }
    return (ret as integer, nil)
}

//x:linkname ioctl_get_uint32 cmd/vendor/golang.org/x/sys/unix.IoctlGetUint32
export function ioctl_get_uint32(fd: integer, req: uint) -> (uint32, Error) {
    let mutable value: uint32 = 0
    let err = ioctl_ptr(fd, req, (&value) as unsafe::Pointer)
    return (value, err)
}

//x:linkname ioctl_get_rtc_time cmd/vendor/golang.org/x/sys/unix.IoctlGetRTCTime
export function ioctl_get_rtc_time(fd: integer) -> (&RTCTime, Error) {
    let mutable value = RTCTime {}
    let err = ioctl_ptr(fd, RTC_RD_TIME, (&value) as unsafe::Pointer)
    return (&value, err)
}

//x:linkname ioctl_set_rtc_time cmd/vendor/golang.org/x/sys/unix.IoctlSetRTCTime
export function ioctl_set_rtc_time(fd: integer, value: &RTCTime) -> Error {
    return ioctl_ptr(fd, RTC_SET_TIME, value as unsafe::Pointer)
}

//x:linkname ioctl_get_rtc_wk_alrm cmd/vendor/golang.org/x/sys/unix.IoctlGetRTCWkAlrm
export function ioctl_get_rtc_wk_alrm(fd: integer) -> (&RTCWkAlrm, Error) {
    let mutable value = RTCWkAlrm {}
    let err = ioctl_ptr(fd, RTC_WKALM_RD, (&value) as unsafe::Pointer)
    return (&value, err)
}

//x:linkname ioctl_set_rtc_wk_alrm cmd/vendor/golang.org/x/sys/unix.IoctlSetRTCWkAlrm
export function ioctl_set_rtc_wk_alrm(fd: integer, value: &RTCWkAlrm) -> Error {
    return ioctl_ptr(fd, RTC_WKALM_SET, value as unsafe::Pointer)
}

//x:linkname ioctl_get_ethtool_drvinfo cmd/vendor/golang.org/x/sys/unix.IoctlGetEthtoolDrvinfo
// ioctl_get_ethtool_drvinfo fetches ethtool driver information for the network
// device specified by ifname.
export function ioctl_get_ethtool_drvinfo(fd: integer, ifname: string) -> (&EthtoolDrvinfo, Error) {
    let (ifr, mutable err) = new_ifreq(ifname)
    if err != nil {
        return (nil, err)
    }
    let mutable value = EthtoolDrvinfo { cmd: ETHTOOL_GDRVINFO }
    let mutable ifrd = ifr.with_data((&value) as unsafe::Pointer)
    err = ioctl_ifreq_data(fd, SIOCETHTOOL, &ifrd)
    return (&value, err)
}

//x:linkname ioctl_get_ethtool_ts_info cmd/vendor/golang.org/x/sys/unix.IoctlGetEthtoolTsInfo
// ioctl_get_ethtool_ts_info fetches ethtool timestamping and PHC
// association for the network device specified by ifname.
export function ioctl_get_ethtool_ts_info(fd: integer, ifname: string) -> (&EthtoolTsInfo, Error) {
    let (ifr, mutable err) = new_ifreq(ifname)
    if err != nil {
        return (nil, err)
    }
    let mutable value = EthtoolTsInfo { cmd: ETHTOOL_GET_TS_INFO }
    let mutable ifrd = ifr.with_data((&value) as unsafe::Pointer)
    err = ioctl_ifreq_data(fd, SIOCETHTOOL, &ifrd)
    return (&value, err)
}

//x:linkname ioctl_get_hw_tstamp cmd/vendor/golang.org/x/sys/unix.IoctlGetHwTstamp
// ioctl_get_hw_tstamp retrieves the hardware timestamping configuration
// for the network device specified by ifname.
export function ioctl_get_hw_tstamp(fd: integer, ifname: string) -> (&HwTstampConfig, Error) {
    let (ifr, mutable err) = new_ifreq(ifname)
    if err != nil {
        return (nil, err)
    }
    let mutable value = HwTstampConfig {}
    let mutable ifrd = ifr.with_data((&value) as unsafe::Pointer)
    err = ioctl_ifreq_data(fd, SIOCGHWTSTAMP, &ifrd)
    return (&value, err)
}

//x:linkname ioctl_set_hw_tstamp cmd/vendor/golang.org/x/sys/unix.IoctlSetHwTstamp
// ioctl_set_hw_tstamp updates the hardware timestamping configuration for
// the network device specified by ifname.
export function ioctl_set_hw_tstamp(fd: integer, ifname: string, cfg: &HwTstampConfig) -> Error {
    let (ifr, err) = new_ifreq(ifname)
    if err != nil {
        return err
    }
    let mutable ifrd = ifr.with_data(cfg as unsafe::Pointer)
    return ioctl_ifreq_data(fd, SIOCSHWTSTAMP, &ifrd)
}

//x:linkname fd_to_clock_id cmd/vendor/golang.org/x/sys/unix.FdToClockID
// fd_to_clock_id derives the clock ID from the file descriptor number
// - see clock_gettime(3), FD_TO_CLOCKID macros. The resulting ID is
// suitable for system calls like ClockGettime.
export function fd_to_clock_id(fd: integer) -> int32 {
    return ((((~fd) as integer) << 3) | 3) as int32
}

//x:linkname ioctl_ptp_clock_getcaps cmd/vendor/golang.org/x/sys/unix.IoctlPtpClockGetcaps
// ioctl_ptp_clock_getcaps returns the description of a given PTP device.
export function ioctl_ptp_clock_getcaps(fd: integer) -> (&PtpClockCaps, Error) {
    let mutable value = PtpClockCaps {}
    let err = ioctl_ptr(fd, PTP_CLOCK_GETCAPS2, (&value) as unsafe::Pointer)
    return (&value, err)
}

//x:linkname ioctl_ptp_sys_offset_precise cmd/vendor/golang.org/x/sys/unix.IoctlPtpSysOffsetPrecise
// ioctl_ptp_sys_offset_precise returns a description of the clock
// offset compared to the system clock.
export function ioctl_ptp_sys_offset_precise(fd: integer) -> (&PtpSysOffsetPrecise, Error) {
    let mutable value = PtpSysOffsetPrecise {}
    let err = ioctl_ptr(fd, PTP_SYS_OFFSET_PRECISE2, (&value) as unsafe::Pointer)
    return (&value, err)
}

//x:linkname ioctl_ptp_sys_offset_extended cmd/vendor/golang.org/x/sys/unix.IoctlPtpSysOffsetExtended
// ioctl_ptp_sys_offset_extended returns an extended description of the
// clock offset compared to the system clock. The samples parameter
// specifies the desired number of measurements.
export function ioctl_ptp_sys_offset_extended(fd: integer, samples: uint) -> (&PtpSysOffsetExtended, Error) {
    let mutable value = PtpSysOffsetExtended { samples: samples as uint32 }
    let err = ioctl_ptr(fd, PTP_SYS_OFFSET_EXTENDED2, (&value) as unsafe::Pointer)
    return (&value, err)
}

//x:linkname ioctl_ptp_pin_getfunc cmd/vendor/golang.org/x/sys/unix.IoctlPtpPinGetfunc
// ioctl_ptp_pin_getfunc returns the configuration of the specified
// I/O pin on given PTP device.
export function ioctl_ptp_pin_getfunc(fd: integer, index: uint) -> (&PtpPinDesc, Error) {
    let mutable value = PtpPinDesc { index: index as uint32 }
    let err = ioctl_ptr(fd, PTP_PIN_GETFUNC2, (&value) as unsafe::Pointer)
    return (&value, err)
}

//x:linkname ioctl_ptp_pin_setfunc cmd/vendor/golang.org/x/sys/unix.IoctlPtpPinSetfunc
// ioctl_ptp_pin_setfunc updates configuration of the specified PTP
// I/O pin.
export function ioctl_ptp_pin_setfunc(fd: integer, pd: &PtpPinDesc) -> Error {
    return ioctl_ptr(fd, PTP_PIN_SETFUNC2, pd as unsafe::Pointer)
}

//x:linkname ioctl_ptp_perout_request cmd/vendor/golang.org/x/sys/unix.IoctlPtpPeroutRequest
// ioctl_ptp_perout_request configures the periodic output mode of the
// PTP I/O pins.
export function ioctl_ptp_perout_request(fd: integer, r: &PtpPeroutRequest) -> Error {
    return ioctl_ptr(fd, PTP_PEROUT_REQUEST2, r as unsafe::Pointer)
}

//x:linkname ioctl_ptp_extts_request cmd/vendor/golang.org/x/sys/unix.IoctlPtpExttsRequest
// ioctl_ptp_extts_request configures the external timestamping mode
// of the PTP I/O pins.
export function ioctl_ptp_extts_request(fd: integer, r: &PtpExttsRequest) -> Error {
    return ioctl_ptr(fd, PTP_EXTTS_REQUEST2, r as unsafe::Pointer)
}

//x:linkname ioctl_get_watchdog_info cmd/vendor/golang.org/x/sys/unix.IoctlGetWatchdogInfo
// ioctl_get_watchdog_info fetches information about a watchdog device from the
// Linux watchdog API. For more information, see:
// https://www.kernel.org/doc/html/latest/watchdog/watchdog-api.html.
export function ioctl_get_watchdog_info(fd: integer) -> (&WatchdogInfo, Error) {
    let mutable value = WatchdogInfo {}
    let err = ioctl_ptr(fd, WDIOC_GETSUPPORT, (&value) as unsafe::Pointer)
    return (&value, err)
}

//x:linkname ioctl_watchdog_keepalive cmd/vendor/golang.org/x/sys/unix.IoctlWatchdogKeepalive
// ioctl_watchdog_keepalive issues a keepalive ioctl to a watchdog device. For
// more information, see:
// https://www.kernel.org/doc/html/latest/watchdog/watchdog-api.html.
export function ioctl_watchdog_keepalive(fd: integer) -> Error {
    return ioctl(fd, WDIOC_KEEPALIVE, 0)
}

//x:linkname ioctl_file_clone_range cmd/vendor/golang.org/x/sys/unix.IoctlFileCloneRange
// ioctl_file_clone_range performs an FICLONERANGE ioctl operation to clone the
// range of data conveyed in value to the file associated with the file
// descriptor destFd. See the ioctl_ficlonerange(2) man page for details.
export function ioctl_file_clone_range(dest_fd: integer, value: &FileCloneRange) -> Error {
    return ioctl_ptr(dest_fd, FICLONERANGE, value as unsafe::Pointer)
}

//x:linkname ioctl_file_clone cmd/vendor/golang.org/x/sys/unix.IoctlFileClone
// ioctl_file_clone performs an FICLONE ioctl operation to clone the entire file
// associated with the file description srcFd to the file associated with the
// file descriptor destFd. See the ioctl_ficlone(2) man page for details.
export function ioctl_file_clone(dest_fd: integer, src_fd: integer) -> Error {
    return ioctl(dest_fd, FICLONE, src_fd as uintptr)
}

export struct FileDedupeRange {
    export src_offset: uint64,
    export src_length: uint64,
    export reserved1: uint16,
    export reserved2: uint32,
    export info: [FileDedupeRangeInfo],
}

export struct FileDedupeRangeInfo {
    export dest_fd: int64,
    export dest_offset: uint64,
    export bytes_deduped: uint64,
    export status: int32,
    export reserved: uint32,
}

//x:linkname ioctl_file_dedupe_range cmd/vendor/golang.org/x/sys/unix.IoctlFileDedupeRange
// ioctl_file_dedupe_range performs an FIDEDUPERANGE ioctl operation to share the
// range of data conveyed in value from the file associated with the file
// descriptor srcFd to the value.Info destinations. See the
// ioctl_fideduperange(2) man page for details.
export function ioctl_file_dedupe_range(src_fd: integer, mutable value: &FileDedupeRange) -> Error {
    let mutable buf = ([byte])::with_length(SIZEOF_RAW_FILE_DEDUPE_RANGE + value.info.length() * SIZEOF_RAW_FILE_DEDUPE_RANGE_INFO)
    let mutable rawrange = (&buf[0]) as unsafe::Pointer as &RawFileDedupeRange
    rawrange.src_offset = value.src_offset
    rawrange.src_length = value.src_length
    rawrange.dest_count = value.info.length() as uint16
    rawrange.reserved1 = value.reserved1
    rawrange.reserved2 = value.reserved2
    for i in 0..<value.info.length() {
        let mutable rawinfo = (((&buf[0]) as unsafe::Pointer as uintptr) + (SIZEOF_RAW_FILE_DEDUPE_RANGE as uintptr) + ((i * SIZEOF_RAW_FILE_DEDUPE_RANGE_INFO) as uintptr)) as unsafe::Pointer as &RawFileDedupeRangeInfo
        rawinfo.dest_fd = value.info[i].dest_fd
        rawinfo.dest_offset = value.info[i].dest_offset
        rawinfo.bytes_deduped = value.info[i].bytes_deduped
        rawinfo.status = value.info[i].status
        rawinfo.reserved = value.info[i].reserved
    }
    let err = ioctl_ptr(src_fd, FIDEDUPERANGE, (&buf[0]) as unsafe::Pointer)
    for i in 0..<value.info.length() {
        let rawinfo = (((&buf[0]) as unsafe::Pointer as uintptr) + (SIZEOF_RAW_FILE_DEDUPE_RANGE as uintptr) + ((i * SIZEOF_RAW_FILE_DEDUPE_RANGE_INFO) as uintptr)) as unsafe::Pointer as &RawFileDedupeRangeInfo
        value.info[i].dest_fd = rawinfo.dest_fd
        value.info[i].dest_offset = rawinfo.dest_offset
        value.info[i].bytes_deduped = rawinfo.bytes_deduped
        value.info[i].status = rawinfo.status
        value.info[i].reserved = rawinfo.reserved
    }
    return err
}

//x:linkname ioctl_hid_get_desc cmd/vendor/golang.org/x/sys/unix.IoctlHIDGetDesc
export function ioctl_hid_get_desc(fd: integer, value: &HIDRawReportDescriptor) -> Error {
    return ioctl_ptr(fd, HIDIOCGRDESC, value as unsafe::Pointer)
}

//x:linkname ioctl_hid_get_raw_info cmd/vendor/golang.org/x/sys/unix.IoctlHIDGetRawInfo
export function ioctl_hid_get_raw_info(fd: integer) -> (&HIDRawDevInfo, Error) {
    let mutable value = HIDRawDevInfo {}
    let err = ioctl_ptr(fd, HIDIOCGRAWINFO, (&value) as unsafe::Pointer)
    return (&value, err)
}

//x:linkname ioctl_hid_get_raw_name cmd/vendor/golang.org/x/sys/unix.IoctlHIDGetRawName
export function ioctl_hid_get_raw_name(fd: integer) -> (string, Error) {
    let mutable value: [byte; HIDIOCGRAWNAME_LEN] = ([byte; 128])::zero()
    let err = ioctl_ptr(fd, HIDIOCGRAWNAME, (&value[0]) as unsafe::Pointer)
    return (byte_slice_to_string(value[..]), err)
}

//x:linkname ioctl_hid_get_raw_phys cmd/vendor/golang.org/x/sys/unix.IoctlHIDGetRawPhys
export function ioctl_hid_get_raw_phys(fd: integer) -> (string, Error) {
    let mutable value: [byte; HIDIOCGRAWPHYS_LEN] = ([byte; 64])::zero()
    let err = ioctl_ptr(fd, HIDIOCGRAWPHYS, (&value[0]) as unsafe::Pointer)
    return (byte_slice_to_string(value[..]), err)
}

//x:linkname ioctl_hid_get_raw_uniq cmd/vendor/golang.org/x/sys/unix.IoctlHIDGetRawUniq
export function ioctl_hid_get_raw_uniq(fd: integer) -> (string, Error) {
    let mutable value: [byte; HIDIOCGRAWUNIQ_LEN] = ([byte; 64])::zero()
    let err = ioctl_ptr(fd, HIDIOCGRAWUNIQ, (&value[0]) as unsafe::Pointer)
    return (byte_slice_to_string(value[..]), err)
}

//x:linkname ioctl_ifreq cmd/vendor/golang.org/x/sys/unix.IoctlIfreq
// ioctl_ifreq performs an ioctl using an Ifreq structure for input and/or
// output. See the netdevice(7) man page for details.
export function ioctl_ifreq(fd: integer, req: uint, mutable value: &Ifreq) -> Error {
    return ioctl_ptr(fd, req, (&value.raw) as unsafe::Pointer)
}

//x:linkname ioctl_ifreq_data cmd/vendor/golang.org/x/sys/unix.ioctlIfreqData
// ioctl_ifreq_data performs an ioctl using an ifreqData structure for input
// and/or output. See the netdevice(7) man page for details.
function ioctl_ifreq_data(fd: integer, req: uint, value: &IfreqData) -> Error {
    return ioctl_ptr(fd, req, value as unsafe::Pointer)
}

//x:linkname ioctl_kcm_clone cmd/vendor/golang.org/x/sys/unix.IoctlKCMClone
// ioctl_kcm_clone attaches a new file descriptor to a multiplexor by cloning an
// existing KCM socket, returning a structure containing the file descriptor of
// the new socket.
export function ioctl_kcm_clone(fd: integer) -> (&KCMClone, Error) {
    let mutable info = KCMClone {}
    {
        let err = ioctl_ptr(fd, SIOCKCMCLONE, (&info) as unsafe::Pointer)
        if err != nil {
            return (nil, err)
        }
    }
    return (&info, nil)
}

//x:linkname ioctl_kcm_attach cmd/vendor/golang.org/x/sys/unix.IoctlKCMAttach
// ioctl_kcm_attach attaches a TCP socket and associated BPF program file
// descriptor to a multiplexor.
export function ioctl_kcm_attach(fd: integer, mutable info: KCMAttach) -> Error {
    return ioctl_ptr(fd, SIOCKCMATTACH, (&info) as unsafe::Pointer)
}

//x:linkname ioctl_kcm_unattach cmd/vendor/golang.org/x/sys/unix.IoctlKCMUnattach
// ioctl_kcm_unattach unattaches a TCP socket file descriptor from a multiplexor.
export function ioctl_kcm_unattach(fd: integer, mutable info: KCMUnattach) -> Error {
    return ioctl_ptr(fd, SIOCKCMUNATTACH, (&info) as unsafe::Pointer)
}

//x:linkname ioctl_loop_get_status64 cmd/vendor/golang.org/x/sys/unix.IoctlLoopGetStatus64
// ioctl_loop_get_status64 gets the status of the loop device associated with the
// file descriptor fd using the LOOP_GET_STATUS64 operation.
export function ioctl_loop_get_status64(fd: integer) -> (&LoopInfo64, Error) {
    let mutable value = LoopInfo64 {}
    {
        let err = ioctl_ptr(fd, LOOP_GET_STATUS64, (&value) as unsafe::Pointer)
        if err != nil {
            return (nil, err)
        }
    }
    return (&value, nil)
}

//x:linkname ioctl_loop_set_status64 cmd/vendor/golang.org/x/sys/unix.IoctlLoopSetStatus64
// ioctl_loop_set_status64 sets the status of the loop device associated with the
// file descriptor fd using the LOOP_SET_STATUS64 operation.
export function ioctl_loop_set_status64(fd: integer, value: &LoopInfo64) -> Error {
    return ioctl_ptr(fd, LOOP_SET_STATUS64, value as unsafe::Pointer)
}

//x:linkname ioctl_loop_configure cmd/vendor/golang.org/x/sys/unix.IoctlLoopConfigure
// ioctl_loop_configure configures all loop device parameters in a single step
export function ioctl_loop_configure(fd: integer, value: &LoopConfig) -> Error {
    return ioctl_ptr(fd, LOOP_CONFIGURE, value as unsafe::Pointer)
}
