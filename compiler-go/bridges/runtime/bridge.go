package runtime

import (
	gruntime "runtime"
	"time"
	"unsafe"
)

const (
	GoGOOS   = gruntime.GOOS
	GoGOARCH = gruntime.GOARCH
)

func GoVersion() string                  { return gruntime.Version() }
func GoGOMAXPROCS(n int) int             { return gruntime.GOMAXPROCS(n) }
func GoNumCPU() int                      { return gruntime.NumCPU() }
func GoNumGoroutine() int                { return gruntime.NumGoroutine() }
func GoGosched()                         { gruntime.Gosched() }
func GoGoexit()                          { gruntime.Goexit() }
func GoGC()                              { gruntime.GC() }
func GoKeepAlive(x any)                  { gruntime.KeepAlive(x) }
func GoSetFinalizer(obj any, fin any)    { gruntime.SetFinalizer(obj, fin) }
func GoLockOSThread()                    { gruntime.LockOSThread() }
func GoUnlockOSThread()                  { gruntime.UnlockOSThread() }
func GoCaller(skip int) (uintptr, string, int, bool) {
	return gruntime.Caller(skip + 1)
}
func GoCallers(skip int, pc []uintptr) int {
	return gruntime.Callers(skip+1, pc)
}
func GoStack(buf []byte, all bool) int { return gruntime.Stack(buf, all) }
func GoNanotime() int64                { return time.Now().UnixNano() }
func GoSetBlockProfileRate(rate int)   { gruntime.SetBlockProfileRate(rate) }
func GoSetMutexProfileFraction(rate int) int {
	return gruntime.SetMutexProfileFraction(rate)
}

type GoFrame struct {
	PC       uintptr
	Function string
	File     string
	Line     int
	Entry    uintptr
}

type GoFrames struct {
	inner *gruntime.Frames
}

func GoCallersFrames(callers []uintptr) *GoFrames {
	return &GoFrames{inner: gruntime.CallersFrames(callers)}
}

func (f *GoFrames) Next() (GoFrame, bool) {
	if f == nil || f.inner == nil {
		return GoFrame{}, false
	}
	fr, more := f.inner.Next()
	return GoFrame{
		PC:       fr.PC,
		Function: fr.Function,
		File:     fr.File,
		Line:     fr.Line,
		Entry:    fr.Entry,
	}, more
}

type GoFunc struct {
	inner *gruntime.Func
}

func GoFuncForPC(pc uintptr) *GoFunc {
	f := gruntime.FuncForPC(pc)
	if f == nil {
		return nil
	}
	return &GoFunc{inner: f}
}

func (f *GoFunc) Name() string {
	if f == nil || f.inner == nil {
		return ""
	}
	return f.inner.Name()
}

func (f *GoFunc) Entry() uintptr {
	if f == nil || f.inner == nil {
		return 0
	}
	return f.inner.Entry()
}

func (f *GoFunc) FileLine(pc uintptr) (string, int) {
	if f == nil || f.inner == nil {
		return "", 0
	}
	return f.inner.FileLine(pc)
}

type GoMemStats struct {
	Alloc        uint64
	TotalAlloc   uint64
	Sys          uint64
	Lookups      uint64
	Mallocs      uint64
	Frees        uint64
	HeapAlloc    uint64
	HeapSys      uint64
	HeapIdle     uint64
	HeapInuse    uint64
	HeapReleased uint64
	HeapObjects  uint64
}

func GoReadMemStats(p unsafe.Pointer) {
	if p == nil {
		return
	}
	var ms gruntime.MemStats
	gruntime.ReadMemStats(&ms)
	dst := (*GoMemStats)(p)
	dst.Alloc = ms.Alloc
	dst.TotalAlloc = ms.TotalAlloc
	dst.Sys = ms.Sys
	dst.Lookups = ms.Lookups
	dst.Mallocs = ms.Mallocs
	dst.Frees = ms.Frees
	dst.HeapAlloc = ms.HeapAlloc
	dst.HeapSys = ms.HeapSys
	dst.HeapIdle = ms.HeapIdle
	dst.HeapInuse = ms.HeapInuse
	dst.HeapReleased = ms.HeapReleased
	dst.HeapObjects = ms.HeapObjects
}
