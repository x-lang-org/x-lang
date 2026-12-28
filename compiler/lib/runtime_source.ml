(* Embedded C23 runtime for the X compiler.
   This string is emitted at the top of every generated C translation unit. *)

let source = {xc|
/* X language runtime (C23).  Values are NaN-boxed 64-bit words:
   - normal doubles are stored as their IEEE-754 bit pattern (NaN canonicalized)
   - top 16 bits 0xFFF8: object pointer (low 48 bits)
   - top 16 bits 0xFFF9: 48-bit signed integer payload
   - top 16 bits 0xFFFA: Unicode scalar character
   - top 16 bits 0xFFFB: boolean (0/1)
   - top 16 bits 0xFFFC: unit
   - top 16 bits 0xFFFD: none
*/
#ifndef _WIN32
#ifndef _GNU_SOURCE
#define _GNU_SOURCE 1
#endif
#ifndef _POSIX_C_SOURCE
#define _POSIX_C_SOURCE 200809L
#endif
#ifndef _DEFAULT_SOURCE
#define _DEFAULT_SOURCE 1
#endif
#endif
#include <stdint.h>
#include <stddef.h>
#include <stdbool.h>
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include <math.h>
#include <fenv.h>
#include <errno.h>
#include <time.h>
#ifdef _WIN32
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <winsock2.h>
#include <ws2tcpip.h>
#include <windows.h>
#include <windns.h>
#include <iphlpapi.h>
#include <dbghelp.h>
#include <tlhelp32.h>
#include <bcrypt.h>
#include <wincrypt.h>
#include <io.h>
#include <fcntl.h>
#include <direct.h>
#include <sys/stat.h>
#include <wchar.h>
#include <process.h>
#include <signal.h>
#else
#include <unistd.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <dirent.h>
#include <pthread.h>
#include <sched.h>
#include <sys/wait.h>
#include <sys/socket.h>
#include <sys/file.h>
#include <sys/time.h>
#include <netdb.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <signal.h>
#include <fcntl.h>
#include <wchar.h>
#include <dlfcn.h>
#include <sys/mman.h>
#include <sys/resource.h>
#include <linux/sockios.h>
#include <sys/utsname.h>
#include <sys/poll.h>
#include <sys/syscall.h>
#include <sys/ptrace.h>
#include <sys/wait.h>
#include <sys/ioctl.h>
#include <termios.h>
#include <link.h>
#include <sys/un.h>
#include <ifaddrs.h>
#include <net/if.h>
#include <netinet/tcp.h>
#if defined(__linux__) || defined(__APPLE__) || defined(__FreeBSD__)
#include <execinfo.h>
#endif
#ifdef __linux__
#include <netpacket/packet.h>
#include <net/ethernet.h>
#endif
#ifdef __linux__
#include <sys/signalfd.h>
#endif
#endif

typedef uint64_t XVal;

#if defined(__GNUC__) || defined(__clang__)
#define X_FORCE_INLINE static inline __attribute__((always_inline))
#else
#define X_FORCE_INLINE static inline
#endif

#define XV_TAG_PTR   0xFFF8u
#define XV_TAG_INT   0xFFF9u
#define XV_TAG_CHAR  0xFFFAu
#define XV_TAG_BOOL  0xFFFBu
#define XV_TAG_UNIT  0xFFFCu
#define XV_TAG_NONE  0xFFFDu
#define XV_PAYLOAD_MASK 0x0000FFFFFFFFFFFFULL
#define XV_TAG_INT_BITS 0xFFF9000000000000ULL
#define XV_TAG_CHAR_BITS 0xFFFA000000000000ULL
#define XV_TAG_BOOL_BITS 0xFFFB000000000000ULL
#define XV_TAG_UNIT_BITS 0xFFFC000000000000ULL
#define XV_TAG_NONE_BITS 0xFFFD000000000000ULL
#define XV_PTR_BITS 0xFFF8000000000000ULL
#define XV_UNIT XV_TAG_UNIT_BITS
#define XV_NONE XV_TAG_NONE_BITS
#define XV_FALSE XV_TAG_BOOL_BITS
#define XV_TRUE (XV_TAG_BOOL_BITS | 1ULL)
#define XV_CANONICAL_NAN 0x7FF8000000000000ULL

static inline uint16_t x_tag(XVal v) { return (uint16_t)(v >> 48); }
static inline bool xv_is_double(XVal v) { return x_tag(v) < XV_TAG_PTR; }
static inline bool xv_is_ptr(XVal v) { return x_tag(v) == XV_TAG_PTR; }
static inline XVal x_double_from_bits(uint64_t bits) {
  /* Only NaNs whose sign/exponent/payload top bits collide with the tag
     range (bits >= 0xFFF8000000000000) must be canonicalized. */
  if (__builtin_expect(bits >= 0xFFF8000000000000ULL, 0)) {
    return XV_CANONICAL_NAN;
  }
  return bits;
}
static inline XVal x_double(double d) {
  uint64_t bits;
  memcpy(&bits, &d, sizeof bits);
  return x_double_from_bits(bits);
}
static inline double x_double_value(XVal v) {
  double d;
  memcpy(&d, &v, sizeof d);
  return d;
}
static inline XVal x_bool(bool b) { return b ? XV_TRUE : XV_FALSE; }
static inline XVal x_char(uint32_t cp) { return XV_TAG_CHAR_BITS | (uint64_t)(cp & 0x1FFFFFu); }
static inline uint32_t x_char_value(XVal v) { return (uint32_t)(v & 0x1FFFFFULL); }
static inline XVal x_ptr_val(void *p) {
  return XV_PTR_BITS | ((uint64_t)(uintptr_t)p & XV_PAYLOAD_MASK);
}
static inline void *x_ptr_value(XVal v) { return (void *)(uintptr_t)(v & XV_PAYLOAD_MASK); }

_Noreturn static void x_panic(const char *msg) {
  fflush(stdout);
  fprintf(stderr, "X runtime error: %s\n", msg);
  exit(1);
}

/* ------------------------------------------------------------------ */
/* Runtime object headers and type descriptors                         */
/* ------------------------------------------------------------------ */

enum {
  K_STRING = 1, K_LIST, K_ILIST, K_FLIST, K_CLIST, K_BLIST, K_MAP, K_RANGE,
  K_RECORD, K_CHOICE, K_TUPLE, K_BUILDER, K_INT64, K_ITER, K_BYTES,
  K_CLOSURE, K_BOX, K_CHANNEL, K_TASKGROUP
};

#define X_IS_LIST_KIND(k) ((unsigned)((k) - K_LIST) <= (unsigned)(K_BLIST - K_LIST))

typedef struct XObj {
  struct XObj *next;
  uint32_t size;
  uint32_t info;
} XObj;

#define X_KIND(o) ((o)->info & 0x1Fu)
#define X_MARK_BIT (1u << 5)
#define X_INFO(kind, variant) ((((uint32_t)(variant)) << 21) | (((uint32_t)(kind)) & 0x1Fu))
#define X_VARIANT(o) ((o)->info >> 21)
#define X_TYPE_SHIFT 6u
#define X_TYPE_MASK 0x001FFFC0u
static inline uint32_t x_obj_type_id(XObj *o) { return (o->info & X_TYPE_MASK) >> X_TYPE_SHIFT; }
static inline void x_set_obj_type_id(XObj *o, uint32_t id) {
  o->info = (o->info & ~X_TYPE_MASK) | ((id & 0x7FFFu) << X_TYPE_SHIFT);
}
#define X_IS_MARKED(o) (((o)->info & X_MARK_BIT) != 0)
#define X_SET_MARK(o, b) do { if (b) (o)->info |= X_MARK_BIT; else (o)->info &= ~X_MARK_BIT; } while (0)
#define X_FIELDS(o) ((XVal *)((char *)(o) + sizeof(XObj)))

typedef struct XStr {
  XObj h;
  char *data;
  size_t len;
  bool ascii;
} XStr;

typedef struct XList {
  XObj h;
  XVal *items;
  size_t len;
  size_t cap;
} XList;

typedef struct XMap {
  XObj h;
  int64_t *ikeys;
  int64_t *ivals;
  XVal *keys;
  XVal *vals;
  uint8_t *used;
  size_t cap;
  size_t len;
  bool int_mode;
  int64_t cache_ikey;
  XVal cache_key;
  size_t cache_slot;
  bool cache_valid;
} XMap;

#define X_CHOICE_SINGLETON_CAP 128
typedef struct XChoiceSingleton {
  uint64_t key;
  XVal value;
} XChoiceSingleton;
static XChoiceSingleton x_choice_singletons[X_CHOICE_SINGLETON_CAP];

typedef struct XRange {
  XObj h;
  XVal start;
  XVal stop;
  uint8_t inclusive;
} XRange;

typedef struct XBuilder {
  XObj h;
  char *data;
  size_t len;
  size_t cap;
} XBuilder;

typedef struct XInt64 {
  XObj h;
  int64_t value;
} XInt64;

typedef struct XIter {
  XObj h;
  XVal source;
  int64_t pos;
  int64_t step;
  bool done;
} XIter;

/* First-class function values.  A closure object records a generated wrapper
   function, its user-visible parameter names, and captured values (by value)
   stored immediately after the header. */
typedef XVal (*XClosureFn)(XVal *captures, int nargs, const XVal *args);
typedef struct XClosureDesc {
  XClosureFn fn;
  int nparams;
  int ncaptures;
  const char *const *param_names;
} XClosureDesc;

typedef struct XClosure {
  XObj h;
  const XClosureDesc *desc;
} XClosure;

static inline XVal *x_closure_captures(XClosure *c) {
  return (XVal *)((char *)c + sizeof(XClosure));
}

typedef struct XBox {
  XObj h;
  XVal value;
} XBox;

/* Unbuffered synchronous channel.  All channel state is inspected and changed
   while the runtime lock is held; blocking paths release the lock through the
   global wait condition variable and are woken by x_runtime_notify_all. */
typedef struct XChannel {
  XObj h;
  XVal send_value;
  bool send_present;
  int recv_waiters;
  int recv_offers;
} XChannel;

/* Structured concurrent tasks.  A task group belongs to one function call;
   each concurrently statement appends one task, and function exit joins all
   tasks.  Child exceptions are stored in the task entry until joined. */
typedef struct XTask {
  XVal closure;
  XVal throw_value;
  bool threw;
  bool joined;
#ifdef _WIN32
  HANDLE thread;
#else
  pthread_t thread;
#endif
} XTask;

typedef struct XTaskGroup {
  XObj h;
  XTask **tasks;
  int len;
  int cap;
} XTaskGroup;

/* Library-level thread handles (spawn / join / detach).  Each slot keeps the
   closure, its result value and any unjoined child exception so the garbage
   collector can trace them.  All slot fields are guarded by the runtime lock. */
#define X_MAX_THREAD_HANDLES 256

typedef struct XThreadHandle {
  bool used;
  bool detached;
  bool finished;
  bool threw;
  bool cancel_requested;
  XVal closure;
  XVal result;
  XVal throw_value;
#ifdef _WIN32
  HANDLE thread;
  DWORD thread_id;
  HANDLE cancel_event;
#else
  pthread_t thread;
#endif
} XThreadHandle;

static XThreadHandle x_thread_handles[X_MAX_THREAD_HANDLES];

typedef struct XVariantDesc {
  const char *name;
  int nfields;
  const char *const *fields;
} XVariantDesc;

typedef struct XTypeDesc {
  const char *name;
  int is_choice;
  int nfields;
  const char *const *fields;
  int nvariants;
  const XVariantDesc *variants;
} XTypeDesc;

extern const XTypeDesc x_type_descs[];
extern const int x_ntype_descs;

static inline uint32_t x_obj_nfields(XObj *o) {
  switch (X_KIND(o)) {
    case K_TUPLE: return (uint32_t)X_VARIANT(o);
    case K_RECORD: {
      uint32_t tid = x_obj_type_id(o);
      if (tid < (uint32_t)x_ntype_descs) return (uint32_t)x_type_descs[tid].nfields;
      return 0;
    }
    case K_CHOICE: {
      uint32_t tid = x_obj_type_id(o);
      int v = (int)X_VARIANT(o);
      if (tid < (uint32_t)x_ntype_descs) {
        const XTypeDesc *d = &x_type_descs[tid];
        if (v >= 0 && v < d->nvariants) return (uint32_t)d->variants[v].nfields;
      }
      return 0;
    }
    case K_CLOSURE: return (uint32_t)X_VARIANT(o);
    default: return 0;
  }
}

/* ------------------------------------------------------------------ */
/* Root frames, globals and garbage collector                          */
/* ------------------------------------------------------------------ */

typedef struct XFrame {
  XVal *slots;
  int n;
  struct XFrame *prev;
} XFrame;

#if defined(_MSC_VER) && !defined(__clang__)
#define X_THREAD_LOCAL __declspec(thread)
#else
#define X_THREAD_LOCAL _Thread_local
#endif

/* Per-thread frame chain and pending exception state.  X executes under a
   single runtime lock (a GIL); threads release it only in blocking runtime
   operations.  The global thread list lets the garbage collector scan every
   live thread's root frames and pending exception value. */
typedef struct XThreadState {
  struct XThreadState *next;
  XFrame *frames;
  bool throw_active;
  XVal throw_value;
  bool registered;
} XThreadState;

static X_THREAD_LOCAL XThreadState x_thread_self;
static XThreadState *x_thread_list = NULL;
#define x_frames (x_thread_self.frames)
#define x_throw_active (x_thread_self.throw_active)
#define x_throw_value (x_thread_self.throw_value)

/* Pending exception state for explicit `throw` propagation.  Runtime panics
   (programming errors) remain non-catchable and terminate the process. */
static inline void x_set_throw(XVal v) { x_thread_self.throw_active = true; x_thread_self.throw_value = v; }
static inline void x_clear_throw(void) { x_thread_self.throw_active = false; x_thread_self.throw_value = XV_NONE; }
static inline bool x_has_throw(void) { return x_thread_self.throw_active; }
static inline XVal x_get_throw(void) { return x_thread_self.throw_value; }

/* ------------------------- runtime lock (GIL) --------------------- */
#ifdef _WIN32
static CRITICAL_SECTION x_gil;
static CRITICAL_SECTION x_wait_lock;
static CONDITION_VARIABLE x_wait_cv;
#else
static pthread_mutex_t x_gil;
static pthread_mutex_t x_wait_lock;
static pthread_cond_t x_wait_cv;
#endif
static bool x_runtime_initialized = false;

static void x_gil_acquire(void) {
  if (!x_runtime_initialized) return;
#ifdef _WIN32
  EnterCriticalSection(&x_gil);
#else
  pthread_mutex_lock(&x_gil);
#endif
}

static void x_gil_release(void) {
  if (!x_runtime_initialized) return;
#ifdef _WIN32
  LeaveCriticalSection(&x_gil);
#else
  pthread_mutex_unlock(&x_gil);
#endif
}

static void x_wait_lock_acquire(void) {
#ifdef _WIN32
  EnterCriticalSection(&x_wait_lock);
#else
  pthread_mutex_lock(&x_wait_lock);
#endif
}

static void x_wait_lock_release(void) {
#ifdef _WIN32
  LeaveCriticalSection(&x_wait_lock);
#else
  pthread_mutex_unlock(&x_wait_lock);
#endif
}

/* Called while holding the runtime lock.  Atomically releases the runtime
   lock and sleeps until a notification is broadcast. */
static void x_runtime_wait_notify(void) {
  if (!x_runtime_initialized) return;
  x_wait_lock_acquire();
  x_gil_release();
#ifdef _WIN32
  SleepConditionVariableCS(&x_wait_cv, &x_wait_lock, INFINITE);
#else
  pthread_cond_wait(&x_wait_cv, &x_wait_lock);
#endif
  x_wait_lock_release();
  x_gil_acquire();
}

/* Called while holding the runtime lock to wake all waiters. */
static void x_runtime_notify_all(void) {
  if (!x_runtime_initialized) return;
  x_wait_lock_acquire();
#ifdef _WIN32
  WakeAllConditionVariable(&x_wait_cv);
#else
  pthread_cond_broadcast(&x_wait_cv);
#endif
  x_wait_lock_release();
}

static void x_thread_attach(void) {
  x_gil_acquire();
  x_thread_self.frames = NULL;
  x_thread_self.throw_active = false;
  x_thread_self.throw_value = XV_NONE;
  x_thread_self.registered = true;
  x_thread_self.next = x_thread_list;
  x_thread_list = &x_thread_self;
}

static void x_thread_detach(void) {
  if (x_thread_self.registered) {
    XThreadState **pp = &x_thread_list;
    while (*pp && *pp != &x_thread_self) pp = &(*pp)->next;
    if (*pp == &x_thread_self) *pp = x_thread_self.next;
    x_thread_self.registered = false;
    x_thread_self.next = NULL;
    x_thread_self.frames = NULL;
  }
  x_gil_release();
}

static void x_rt_start_main(void) {
  if (x_runtime_initialized) return;
#ifdef _WIN32
  InitializeCriticalSection(&x_gil);
  InitializeCriticalSection(&x_wait_lock);
  InitializeConditionVariable(&x_wait_cv);
#else
  pthread_mutexattr_t attr;
  pthread_mutexattr_init(&attr);
  pthread_mutexattr_settype(&attr, PTHREAD_MUTEX_RECURSIVE);
  pthread_mutex_init(&x_gil, &attr);
  pthread_mutexattr_destroy(&attr);
  pthread_mutex_init(&x_wait_lock, NULL);
  pthread_cond_init(&x_wait_cv, NULL);
#endif
  x_runtime_initialized = true;
  x_thread_attach();
}

static void x_rt_stop_main(void) {
  x_thread_detach();
}

static XVal *x_globals = NULL;
static size_t x_n_globals = 0;
static XVal x_ffi_cb_closures[32];
static int x_ffi_cb_argc[32];
static int x_ffi_cb_used[32];

static void x_register_globals(XVal *g, int n) {
  x_globals = g;
  x_n_globals = (size_t)(n > 0 ? n : 0);
}

typedef struct XChunk {
  struct XChunk *next;
  size_t cap;
  size_t used;
  unsigned char *data;
} XChunk;

static XChunk *x_chunks = NULL;
static XObj *x_all = NULL;
static void *x_free_lists[257];
static size_t x_since_gc = 0;
static size_t x_live_bytes = 0;
static size_t x_gc_threshold = 16ULL * 1024ULL * 1024ULL;
static bool x_gc_suppress = false;
static size_t x_total_alloc_bytes = 0;
static size_t x_gc_live_objects = 0;
static uint64_t x_gc_cycles = 0;
static int64_t x_gc_pause_total_ns = 0;
static int64_t x_gc_last_unix_ns = 0;
static int64_t x_gc_pause_ring[256];
static int64_t x_gc_pause_end_ring[256];
static int x_gc_pause_count = 0;
static int x_gc_pause_head = 0;
static int64_t x_gc_percent = 100;
static int64_t x_gc_memory_limit = INT64_MAX;

static int64_t x_gc_now_monotonic_ns(void) {
#ifdef _WIN32
  static LARGE_INTEGER freq;
  static bool ready = false;
  if (!ready) { QueryPerformanceFrequency(&freq); ready = true; }
  LARGE_INTEGER counter;
  QueryPerformanceCounter(&counter);
  return (int64_t)((double)counter.QuadPart * 1000000000.0 / (double)freq.QuadPart);
#else
  struct timespec ts;
  clock_gettime(CLOCK_MONOTONIC, &ts);
  return (int64_t)ts.tv_sec * 1000000000LL + (int64_t)ts.tv_nsec;
#endif
}

static int64_t x_gc_now_wall_ns(void) {
#ifdef _WIN32
  FILETIME ft;
  GetSystemTimePreciseAsFileTime(&ft);
  uint64_t ticks = ((uint64_t)ft.dwHighDateTime << 32) | (uint64_t)ft.dwLowDateTime;
  uint64_t unix_ticks = ticks - 116444736000000000ULL;
  return (int64_t)(unix_ticks * 100ULL);
#else
  struct timespec ts;
  clock_gettime(CLOCK_REALTIME, &ts);
  return (int64_t)ts.tv_sec * 1000000000LL + (int64_t)ts.tv_nsec;
#endif
}

static void x_gc_update_threshold(void) {
  if (x_gc_percent < 0) {
    x_gc_threshold = (size_t)-1;
    return;
  }
  size_t pct = (size_t)x_gc_percent;
  size_t extra = (x_live_bytes / 100) * pct + ((x_live_bytes % 100) * pct) / 100;
  size_t threshold = x_live_bytes + extra;
  if (x_gc_memory_limit > 0 && x_gc_memory_limit != INT64_MAX) {
    size_t limit = (size_t)x_gc_memory_limit;
    if (limit > x_live_bytes && threshold > limit) threshold = limit;
  }
  if (threshold < 8ULL * 1024ULL * 1024ULL) threshold = 8ULL * 1024ULL * 1024ULL;
  x_gc_threshold = threshold;
}

static void x_payload_add(size_t n) {
  x_since_gc += n;
  x_live_bytes += n;
  x_total_alloc_bytes += n;
}

static void x_payload_sub(size_t n) {
  if (x_live_bytes >= n) x_live_bytes -= n; else x_live_bytes = 0;
  if (x_since_gc >= n) x_since_gc -= n; else x_since_gc = 0;
}

static size_t x_payload_size(XObj *o) {
  switch (X_KIND(o)) {
    case K_STRING: return ((XStr *)o)->len + 1;
    case K_LIST: case K_ILIST: case K_FLIST: return ((XList *)o)->cap * sizeof(XVal);
    case K_CLIST: return ((XList *)o)->cap * sizeof(uint32_t);
    case K_BLIST: return ((XList *)o)->cap * sizeof(uint8_t);
    case K_MAP: return ((XMap *)o)->cap * (2 * sizeof(XVal) + 1);
    case K_BUILDER: case K_BYTES: return ((XBuilder *)o)->cap;
    case K_CLOSURE: return (size_t)X_VARIANT(o) * sizeof(XVal);
    case K_CHANNEL: return sizeof(XChannel);
    case K_TASKGROUP: return sizeof(XTaskGroup);
    default: return 0;
  }
}

static void x_free_payload(XObj *o) {
  switch (X_KIND(o)) {
    case K_STRING: free(((XStr *)o)->data); ((XStr *)o)->data = NULL; break;
    case K_LIST: case K_ILIST: case K_FLIST: case K_CLIST: case K_BLIST:
      free(((XList *)o)->items); ((XList *)o)->items = NULL; break;
    case K_MAP: {
      XMap *m = (XMap *)o;
      free(m->ikeys); free(m->ivals); free(m->keys); free(m->vals); free(m->used);
      m->ikeys = NULL; m->ivals = NULL; m->keys = NULL; m->vals = NULL; m->used = NULL;
      break;
    }
    case K_BUILDER: case K_BYTES:
      free(((XBuilder *)o)->data); ((XBuilder *)o)->data = NULL; break;
    case K_TASKGROUP: {
      XTaskGroup *g = (XTaskGroup *)o;
      for (int i = 0; i < g->len; i++) free(g->tasks[i]);
      free(g->tasks);
      g->tasks = NULL; g->len = 0; g->cap = 0;
      break;
    }
    default: break;
  }
}

static void x_mark_obj(XObj *o);

static inline void x_mark_val(XVal v) {
  if (xv_is_ptr(v)) {
    XObj *o = (XObj *)x_ptr_value(v);
    if (o) x_mark_obj(o);
  }
}

static void x_mark_obj(XObj *o) {
  if (!o || X_IS_MARKED(o)) return;
  X_SET_MARK(o, 1);
  switch (X_KIND(o)) {
    case K_STRING: case K_BUILDER: case K_BYTES: case K_INT64:
    case K_ILIST: case K_FLIST: case K_CLIST: case K_BLIST:
      break;
    case K_LIST: {
      XList *l = (XList *)o;
      for (size_t i = 0; i < l->len; i++) x_mark_val(l->items[i]);
      break;
    }
    case K_MAP: {
      XMap *m = (XMap *)o;
      if (!m->int_mode) {
        for (size_t i = 0; i < m->cap; i++) {
          if (m->used[i]) { x_mark_val(m->keys[i]); x_mark_val(m->vals[i]); }
        }
      }
      break;
    }
    case K_RANGE: {
      XRange *r = (XRange *)o;
      x_mark_val(r->start); x_mark_val(r->stop);
      break;
    }
    case K_RECORD: case K_CHOICE: case K_TUPLE: {
      XVal *f = X_FIELDS(o);
      uint32_t nf = x_obj_nfields(o);
      for (uint32_t i = 0; i < nf; i++) x_mark_val(f[i]);
      break;
    }
    case K_ITER: {
      XIter *it = (XIter *)o;
      x_mark_val(it->source);
      break;
    }
    case K_CLOSURE: {
      XClosure *c = (XClosure *)o;
      XVal *caps = x_closure_captures(c);
      uint32_t nc = (uint32_t)X_VARIANT(o);
      for (uint32_t i = 0; i < nc; i++) x_mark_val(caps[i]);
      break;
    }
    case K_BOX:
      x_mark_val(((XBox *)o)->value);
      break;
    case K_CHANNEL: {
      XChannel *c = (XChannel *)o;
      if (c->send_present) x_mark_val(c->send_value);
      break;
    }
    case K_TASKGROUP: {
      XTaskGroup *g = (XTaskGroup *)o;
      for (int i = 0; i < g->len; i++) {
        x_mark_val(g->tasks[i]->closure);
        if (g->tasks[i]->threw) x_mark_val(g->tasks[i]->throw_value);
      }
      break;
    }
    default: break;
  }
}

static void x_gc(void) {
  int64_t x_gc_start_ns = x_gc_now_monotonic_ns();
  for (XThreadState *ts = x_thread_list; ts; ts = ts->next) {
    for (XFrame *f = ts->frames; f; f = f->prev) {
      for (int i = 0; i < f->n; i++) x_mark_val(f->slots[i]);
    }
    if (ts->throw_active) x_mark_val(ts->throw_value);
  }
  for (size_t i = 0; i < x_n_globals; i++) x_mark_val(x_globals[i]);
  for (int i = 0; i < X_CHOICE_SINGLETON_CAP; i++)
    if (x_choice_singletons[i].key) x_mark_val(x_choice_singletons[i].value);
  for (int i = 0; i < 32; i++) if (x_ffi_cb_used[i]) x_mark_val(x_ffi_cb_closures[i]);
  for (int i = 0; i < X_MAX_THREAD_HANDLES; i++) {
    if (!x_thread_handles[i].used) continue;
    x_mark_val(x_thread_handles[i].closure);
    x_mark_val(x_thread_handles[i].result);
    if (x_thread_handles[i].threw) x_mark_val(x_thread_handles[i].throw_value);
  }
  size_t live_objects = 0;
  size_t live_payload = 0;
  x_gc_live_objects = 0;
  XObj *cur = x_all;
  x_all = NULL;
  while (cur) {
    XObj *nxt = cur->next;
    if (!X_IS_MARKED(cur)) {
      x_free_payload(cur);
      uint32_t sz = cur->size;
      if (sz >= 16 && sz <= 4096) {
        size_t idx = (size_t)(sz / 16);
        cur->next = (XObj *)x_free_lists[idx];
        x_free_lists[idx] = cur;
      }
    } else {
      X_SET_MARK(cur, 0);
      live_objects += cur->size;
      live_payload += x_payload_size(cur);
      x_gc_live_objects++;
      cur->next = x_all;
      x_all = cur;
    }
    cur = nxt;
  }
  x_live_bytes = live_objects + live_payload;
  x_since_gc = 0;
  x_gc_update_threshold();
  {
    int64_t x_gc_end_ns = x_gc_now_monotonic_ns();
    int64_t pause = x_gc_end_ns - x_gc_start_ns;
    if (pause < 0) pause = 0;
    x_gc_cycles++;
    x_gc_pause_total_ns += pause;
    x_gc_last_unix_ns = x_gc_now_wall_ns();
    x_gc_pause_ring[x_gc_pause_head] = pause;
    x_gc_pause_end_ring[x_gc_pause_head] = x_gc_last_unix_ns;
    x_gc_pause_head = (x_gc_pause_head + 1) % 256;
    if (x_gc_pause_count < 256) x_gc_pause_count++;
  }
}

static void *x_bump(size_t aligned) {
  if (!x_chunks || x_chunks->used + aligned + 16 > x_chunks->cap) {
    size_t cap = aligned + 64;
    if (cap < (1ULL << 20)) cap = (1ULL << 20);
    XChunk *c = (XChunk *)malloc(sizeof(XChunk));
    if (!c) x_panic("out of memory");
    c->data = (unsigned char *)malloc(cap + 16);
    if (!c->data) x_panic("out of memory");
    c->cap = cap + 16;
    c->used = 0;
    c->next = x_chunks;
    x_chunks = c;
  }
  XChunk *c = x_chunks;
  uintptr_t base = (uintptr_t)(c->data + c->used);
  size_t pad = (size_t)((16 - (base & 15)) & 15);
  if (c->used + pad + aligned > c->cap) {
    /* allocate a dedicated chunk large enough */
    size_t cap = aligned + 64;
    XChunk *nc = (XChunk *)malloc(sizeof(XChunk));
    if (!nc) x_panic("out of memory");
    nc->data = (unsigned char *)malloc(cap + 16);
    if (!nc->data) x_panic("out of memory");
    nc->cap = cap + 16;
    nc->used = 0;
    nc->next = x_chunks;
    x_chunks = nc;
    c = nc;
    base = (uintptr_t)(c->data);
    pad = (size_t)((16 - (base & 15)) & 15);
  }
  void *p = c->data + c->used + pad;
  c->used += pad + aligned;
  return p;
}

static void *x_alloc_raw(size_t size) {
  size_t aligned = (size + 15) & ~(size_t)15;
  if (aligned < 16) aligned = 16;
  if (!x_gc_suppress && x_since_gc > x_gc_threshold) x_gc();
  void *p = NULL;
  if (aligned <= 4096) {
    size_t idx = aligned / 16;
    if (x_free_lists[idx]) {
      p = x_free_lists[idx];
      x_free_lists[idx] = *(void **)p;
    } else {
      p = x_bump(aligned);
    }
  } else {
    p = x_bump(aligned);
  }
  /* Object constructors initialize every field; payload buffers are managed
     separately, so zeroing the whole allocation is redundant. */
  x_since_gc += aligned;
  x_live_bytes += aligned;
  x_total_alloc_bytes += aligned;
  return p;
}

static XObj *x_obj_alloc(size_t size) {
  size_t aligned = (size + 15) & ~(size_t)15;
  if (aligned < 16) aligned = 16;
  XObj *o = (XObj *)x_alloc_raw(size);
  o->size = (uint32_t)aligned;
  o->next = x_all;
  x_all = o;
  return o;
}

/* ------------------------------------------------------------------ */
/* First-class function values and closures                           */
/* ------------------------------------------------------------------ */

static XVal x_box_new(XVal init) {
  XBox *b = (XBox *)x_obj_alloc(sizeof(XBox));
  b->h.info = X_INFO(K_BOX, 0);
  b->value = init;
  return x_ptr_val(b);
}

static XVal x_box_get(XVal v) {
  if (!xv_is_ptr(v)) x_panic("internal: boxed variable is not an object");
  XObj *o = (XObj *)x_ptr_value(v);
  if (X_KIND(o) != K_BOX) x_panic("internal: boxed variable has wrong kind");
  return ((XBox *)o)->value;
}

static void x_box_set(XVal v, XVal value) {
  if (!xv_is_ptr(v)) x_panic("internal: boxed variable is not an object");
  XObj *o = (XObj *)x_ptr_value(v);
  if (X_KIND(o) != K_BOX) x_panic("internal: boxed variable has wrong kind");
  ((XBox *)o)->value = value;
}

static XVal x_make_closure(const XClosureDesc *desc, int ncap, const XVal *caps) {
  if (ncap < 0 || ncap > 2047) x_panic("too many closure captures");
  XClosure *c = (XClosure *)x_obj_alloc(sizeof(XClosure) + (size_t)ncap * sizeof(XVal));
  c->h.info = X_INFO(K_CLOSURE, ncap);
  c->desc = desc;
  XVal *dst = x_closure_captures(c);
  for (int i = 0; i < ncap; i++) dst[i] = caps ? caps[i] : XV_NONE;
  return x_ptr_val(c);
}

static XVal x_call_closure(XVal fnv, int nargs, const XVal *args, const char *const *arg_names) {
  if (!xv_is_ptr(fnv)) x_panic("call target is not a function");
  XObj *o = (XObj *)x_ptr_value(fnv);
  if (X_KIND(o) != K_CLOSURE) x_panic("call target is not a function");
  XClosure *c = (XClosure *)o;
  const XClosureDesc *d = c->desc;
  int np = d->nparams;
  if (nargs < 0) x_panic("invalid argument count for function value");
  bool has_named = false;
  if (arg_names) {
    for (int i = 0; i < nargs; i++) if (arg_names[i]) has_named = true;
  }
  if (!has_named) {
    if (nargs != np) x_panic("function value called with the wrong number of arguments");
    return d->fn(x_closure_captures(c), np, args);
  }
  XVal *ordered = (XVal *)malloc((size_t)(np > 0 ? np : 1) * sizeof(XVal));
  bool *used = (bool *)calloc((size_t)(np > 0 ? np : 1), sizeof(bool));
  if (!ordered || !used) x_panic("out of memory");
  for (int i = 0; i < np; i++) ordered[i] = XV_UNIT;
  int next_pos = 0;
  for (int i = 0; i < nargs; i++) {
    const char *nm = arg_names ? arg_names[i] : NULL;
    int idx = -1;
    if (!nm) {
      while (next_pos < np && used[next_pos]) next_pos++;
      if (next_pos >= np) x_panic("too many arguments for function value");
      idx = next_pos++;
    } else {
      if (!d->param_names) x_panic("function value has no parameter names");
      for (int j = 0; j < np; j++) {
        if (d->param_names[j] && strcmp(d->param_names[j], nm) == 0) { idx = j; break; }
      }
      if (idx < 0) x_panic("function value has no such named parameter");
    }
    if (used[idx]) x_panic("function value argument is given more than once");
    used[idx] = true;
    ordered[idx] = args[i];
  }
  for (int i = 0; i < np; i++) {
    if (!used[i]) {
      free(ordered); free(used);
      x_panic("missing argument for function value");
    }
  }
  free(used);
  XFrame tf;
  tf.slots = ordered;
  tf.n = np;
  tf.prev = x_frames;
  x_frames = &tf;
  XVal result = d->fn(x_closure_captures(c), np, ordered);
  x_frames = tf.prev;
  free(ordered);
  return result;
}

/* ------------------------------------------------------------------ */
/* Language channels and structured concurrent tasks                   */
/* ------------------------------------------------------------------ */

static XChannel *x_channel_require(XVal v, const char *what) {
  if (!xv_is_ptr(v)) x_panic(what);
  XObj *o = (XObj *)x_ptr_value(v);
  if (X_KIND(o) != K_CHANNEL) x_panic(what);
  return (XChannel *)o;
}

static XVal x_channel_new(void) {
  XChannel *c = (XChannel *)x_obj_alloc(sizeof(XChannel));
  c->h.info = X_INFO(K_CHANNEL, 0);
  c->send_value = XV_NONE;
  c->send_present = false;
  c->recv_waiters = 0;
  c->recv_offers = 0;
  return x_ptr_val(c);
}

static XVal x_channel_send(XVal chv, XVal value) {
  XChannel *c = x_channel_require(chv, "channel `.send` needs a channel");
  while (c->send_present) x_runtime_wait_notify();
  c->send_value = value;
  c->send_present = true;
  x_runtime_notify_all();
  while (c->send_present) x_runtime_wait_notify();
  return XV_UNIT;
}

static XVal x_channel_receive(XVal chv) {
  XChannel *c = x_channel_require(chv, "channel `.receive` needs a channel");
  for (;;) {
    if (c->send_present) {
      XVal v = c->send_value;
      c->send_present = false;
      c->send_value = XV_NONE;
      x_runtime_notify_all();
      return v;
    }
    c->recv_waiters++;
    x_runtime_notify_all();
    while (!c->send_present) x_runtime_wait_notify();
    c->recv_waiters--;
  }
}

static XVal x_builtin_channel_can_receive(XVal chv) {
  XChannel *c = x_channel_require(chv, "channel readiness check needs a channel");
  return x_bool(c->send_present);
}

static XVal x_builtin_channel_can_send(XVal chv) {
  XChannel *c = x_channel_require(chv, "channel readiness check needs a channel");
  return x_bool(!c->send_present && (c->recv_waiters > 0 || c->recv_offers > 0));
}

/* A wait-for-any receive clause advertises that it is willing to receive.
   This lets a sending waiter in another task see that a receiver is ready
   even though no thread is blocked inside a plain `.receive()` call yet. */
static XVal x_builtin_channel_add_receive_offer(XVal chv) {
  XChannel *c = x_channel_require(chv, "channel readiness selection needs a channel");
  c->recv_offers++;
  x_runtime_notify_all();
  return XV_UNIT;
}

static XVal x_builtin_channel_remove_receive_offer(XVal chv) {
  XChannel *c = x_channel_require(chv, "channel readiness selection needs a channel");
  if (c->recv_offers > 0) c->recv_offers--;
  x_runtime_notify_all();
  return XV_UNIT;
}

static XVal x_builtin_wait_channel_change(void) {
  x_runtime_wait_notify();
  return XV_UNIT;
}

static XVal x_builtin_task_group_new(void) {
  XTaskGroup *g = (XTaskGroup *)x_obj_alloc(sizeof(XTaskGroup));
  g->h.info = X_INFO(K_TASKGROUP, 0);
  g->tasks = NULL;
  g->len = 0;
  g->cap = 0;
  return x_ptr_val(g);
}

static XTaskGroup *x_task_group_require(XVal v) {
  if (!xv_is_ptr(v)) x_panic("internal: task group value is not an object");
  XObj *o = (XObj *)x_ptr_value(v);
  if (X_KIND(o) != K_TASKGROUP) x_panic("internal: task group has wrong kind");
  return (XTaskGroup *)o;
}

static void x_task_thread_body(XTask *t) {
  x_thread_attach();
  (void)x_call_closure(t->closure, 0, NULL, NULL);
  if (x_has_throw()) {
    t->threw = true;
    t->throw_value = x_get_throw();
  }
  x_thread_detach();
}

#ifdef _WIN32
static DWORD WINAPI x_task_thread_entry(LPVOID arg) {
  x_task_thread_body((XTask *)arg);
  return 0;
}
#else
static void *x_task_thread_entry(void *arg) {
  x_task_thread_body((XTask *)arg);
  return NULL;
}
#endif

static XVal x_builtin_task_spawn(XVal group_v, XVal closure_v) {
  XTaskGroup *g = x_task_group_require(group_v);
  if (!xv_is_ptr(closure_v)) x_panic("`concurrently` could not build its task function");
  XObj *co = (XObj *)x_ptr_value(closure_v);
  if (X_KIND(co) != K_CLOSURE) x_panic("`concurrently` could not build its task function");
  if (g->len == g->cap) {
    int ncap = g->cap == 0 ? 4 : g->cap * 2;
    XTask **nt = (XTask **)realloc(g->tasks, (size_t)ncap * sizeof(XTask *));
    if (!nt) x_panic("out of memory");
    g->tasks = nt;
    g->cap = ncap;
  }
  XTask *t = (XTask *)calloc(1, sizeof(XTask));
  if (!t) x_panic("out of memory");
  t->closure = closure_v;
  t->throw_value = XV_NONE;
#ifdef _WIN32
  t->thread = CreateThread(NULL, 0, x_task_thread_entry, t, 0, NULL);
  if (!t->thread) { free(t); x_panic("failed to start a concurrent task"); }
#else
  int rc = pthread_create(&t->thread, NULL, x_task_thread_entry, t);
  if (rc != 0) { free(t); x_panic("failed to start a concurrent task"); }
#endif
  g->tasks[g->len++] = t;
  return XV_UNIT;
}

static XVal x_builtin_task_join_all(XVal group_v) {
  XTaskGroup *g = x_task_group_require(group_v);
  for (int i = 0; i < g->len; i++) {
    XTask *t = g->tasks[i];
    if (t->joined) continue;
#ifdef _WIN32
    /* Wait outside the runtime lock so the child thread can make progress. */
    x_gil_release();
    DWORD wr = WaitForSingleObject(t->thread, INFINITE);
    x_gil_acquire();
    if (wr != WAIT_OBJECT_0) x_panic("failed to wait for a concurrent task");
    CloseHandle(t->thread);
    t->thread = NULL;
#else
    x_gil_release();
    int rc = pthread_join(t->thread, NULL);
    x_gil_acquire();
    if (rc != 0) x_panic("failed to wait for a concurrent task");
#endif
    t->joined = true;
    t->closure = XV_NONE;
    if (t->threw && !x_has_throw()) {
      x_set_throw(t->throw_value);
      t->threw = false;
      t->throw_value = XV_NONE;
    }
  }
  return XV_UNIT;
}

/* ------------------------------------------------------------------ */
/* Integer boxing helpers                                              */
/* ------------------------------------------------------------------ */

static inline bool x_fits_int48(int64_t v) {
  return v >= -140737488355328LL && v <= 140737488355327LL;
}

X_FORCE_INLINE int64_t x_small_int_value(XVal v) {
  uint64_t u = v & XV_PAYLOAD_MASK;
  if (u & (1ULL << 47)) u |= 0xFFFF000000000000ULL;
  return (int64_t)u;
}

static inline bool xv_is_int(XVal v) {
  if (x_tag(v) == XV_TAG_INT) return true;
  if (xv_is_ptr(v)) {
    XObj *o = (XObj *)x_ptr_value(v);
    return X_KIND(o) == K_INT64;
  }
  return false;
}

static bool x_try_int_slow(XVal v, int64_t *out) {
  if (xv_is_ptr(v)) {
    XObj *o = (XObj *)x_ptr_value(v);
    if (X_KIND(o) == K_INT64) { *out = ((XInt64 *)o)->value; return true; }
  }
  return false;
}

X_FORCE_INLINE bool x_try_int(XVal v, int64_t *out) {
  if (__builtin_expect(x_tag(v) == XV_TAG_INT, 1)) {
    *out = x_small_int_value(v);
    return true;
  }
  return x_try_int_slow(v, out);
}

static XVal x_int_slow(int64_t v) {
  XInt64 *o = (XInt64 *)x_obj_alloc(sizeof(XInt64));
  o->h.info = X_INFO(K_INT64, 0);
  o->value = v;
  return x_ptr_val(o);
}

X_FORCE_INLINE XVal x_int(int64_t v) {
  if (__builtin_expect(x_fits_int48(v), 1))
    return XV_TAG_INT_BITS | ((uint64_t)v & XV_PAYLOAD_MASK);
  return x_int_slow(v);
}

static inline bool x_try_double(XVal v, double *out) {
  if (x_tag(v) < XV_TAG_PTR) { *out = x_double_value(v); return true; }
  return false;
}

X_FORCE_INLINE int64_t x_unbox_i64(XVal v) {
  if (__builtin_expect(x_tag(v) == XV_TAG_INT, 1)) return x_small_int_value(v);
  if (xv_is_ptr(v)) {
    XObj *o = (XObj *)x_ptr_value(v);
    if (X_KIND(o) == K_INT64) return ((XInt64 *)o)->value;
  }
  x_panic("expected an integer");
}

X_FORCE_INLINE double x_unbox_f64(XVal v) {
  if (__builtin_expect(xv_is_double(v), 1)) return x_double_value(v);
  x_panic("expected a float");
}

X_FORCE_INLINE bool x_unbox_bool(XVal v) {
  if (__builtin_expect(x_tag(v) == XV_TAG_BOOL, 1)) return (v & 1ULL) != 0;
  x_panic("condition must be a boolean");
}

X_FORCE_INLINE uint32_t x_unbox_char(XVal v) {
  if (__builtin_expect(x_tag(v) == XV_TAG_CHAR, 1)) return x_char_value(v);
  x_panic("expected a character");
}

static XVal x_to_string_val(XVal v);

/* ------------------------------------------------------------------ */
/* UTF-8 helpers                                                       */
/* ------------------------------------------------------------------ */

static size_t x_utf8_len(const char *s, size_t len) {
  size_t c = 0;
  for (size_t i = 0; i < len; i++) {
    if (((unsigned char)s[i] & 0xC0u) != 0x80u) c++;
  }
  return c;
}

static size_t x_utf8_offset(const char *s, size_t len, size_t cp_index) {
  size_t c = 0, i = 0;
  while (i < len) {
    if (c == cp_index) return i;
    i++;
    while (i < len && (((unsigned char)s[i] & 0xC0u) == 0x80u)) i++;
    c++;
  }
  return len;
}

static uint32_t x_utf8_decode_at(const char *s, size_t len, size_t off, size_t *adv) {
  const unsigned char *u = (const unsigned char *)s;
  if (off >= len) { if (adv) *adv = 0; return 0; }
  unsigned char b0 = u[off];
  if (b0 < 0x80) { if (adv) *adv = 1; return b0; }
  if ((b0 & 0xE0) == 0xC0 && off + 1 < len && (u[off + 1] & 0xC0) == 0x80) {
    if (adv) *adv = 2; return ((uint32_t)(b0 & 0x1F) << 6) | (uint32_t)(u[off + 1] & 0x3F);
  }
  if ((b0 & 0xF0) == 0xE0 && off + 2 < len && (u[off + 1] & 0xC0) == 0x80
      && (u[off + 2] & 0xC0) == 0x80) {
    if (adv) *adv = 3;
    return ((uint32_t)(b0 & 0x0F) << 12) | ((uint32_t)(u[off + 1] & 0x3F) << 6)
           | (uint32_t)(u[off + 2] & 0x3F);
  }
  if ((b0 & 0xF8) == 0xF0 && off + 3 < len && (u[off + 1] & 0xC0) == 0x80
      && (u[off + 2] & 0xC0) == 0x80 && (u[off + 3] & 0xC0) == 0x80) {
    if (adv) *adv = 4;
    return ((uint32_t)(b0 & 0x07) << 18) | ((uint32_t)(u[off + 1] & 0x3F) << 12)
           | ((uint32_t)(u[off + 2] & 0x3F) << 6) | (uint32_t)(u[off + 3] & 0x3F);
  }
  if (adv) *adv = 1;
  return b0;
}

static size_t x_utf8_encode(uint32_t cp, char *out) {
  if (cp > 0x10FFFFu || (cp >= 0xD800u && cp <= 0xDFFFu)) cp = 0xFFFDu;
  if (cp < 0x80u) { out[0] = (char)cp; return 1; }
  if (cp < 0x800u) {
    out[0] = (char)(0xC0u | (cp >> 6));
    out[1] = (char)(0x80u | (cp & 0x3Fu));
    return 2;
  }
  if (cp < 0x10000u) {
    out[0] = (char)(0xE0u | (cp >> 12));
    out[1] = (char)(0x80u | ((cp >> 6) & 0x3Fu));
    out[2] = (char)(0x80u | (cp & 0x3Fu));
    return 3;
  }
  out[0] = (char)(0xF0u | (cp >> 18));
  out[1] = (char)(0x80u | ((cp >> 12) & 0x3Fu));
  out[2] = (char)(0x80u | ((cp >> 6) & 0x3Fu));
  out[3] = (char)(0x80u | (cp & 0x3Fu));
  return 4;
}

/* ------------------------------------------------------------------ */
/* Dynamic char buffer                                                 */
/* ------------------------------------------------------------------ */

typedef struct XBuf {
  char *data;
  size_t len;
  size_t cap;
} XBuf;

static void xbuf_reserve(XBuf *b, size_t extra) {
  size_t need = b->len + extra + 1;
  if (need <= b->cap) return;
  size_t ncap = b->cap ? b->cap : 64;
  while (ncap < need) ncap *= 2;
  char *nd = (char *)realloc(b->data, ncap);
  if (!nd) x_panic("out of memory");
  b->data = nd;
  b->cap = ncap;
}

static void xbuf_putn(XBuf *b, const char *s, size_t n) {
  xbuf_reserve(b, n);
  if (n) memcpy(b->data + b->len, s, n);
  b->len += n;
  b->data[b->len] = '\0';
}

static void xbuf_puts(XBuf *b, const char *s) { xbuf_putn(b, s, strlen(s)); }
static void xbuf_putc(XBuf *b, char c) { xbuf_reserve(b, 1); b->data[b->len++] = c; b->data[b->len] = '\0'; }

/* ------------------------------------------------------------------ */
/* Strings                                                             */
/* ------------------------------------------------------------------ */

static XVal x_make_string(const char *data, size_t len) {
  char *buf = (char *)malloc(len + 1);
  if (!buf) x_panic("out of memory");
  if (len) memcpy(buf, data, len);
  buf[len] = '\0';
  bool ascii = true;
  for (size_t i = 0; i < len; i++) if ((unsigned char)data[i] >= 0x80u) { ascii = false; break; }
  XStr *s = (XStr *)x_obj_alloc(sizeof(XStr));
  s->h.info = X_INFO(K_STRING, 0);
  s->data = buf;
  s->len = len;
  s->ascii = ascii;
  x_payload_add(len + 1);
  return x_ptr_val(s);
}

static XVal x_make_string_owned(char *buf, size_t len, size_t cap) {
  if (cap < len + 1) cap = len + 1;
  buf[len] = '\0';
  bool ascii = true;
  for (size_t i = 0; i < len; i++) if ((unsigned char)buf[i] >= 0x80u) { ascii = false; break; }
  XStr *s = (XStr *)x_obj_alloc(sizeof(XStr));
  s->h.info = X_INFO(K_STRING, 0);
  s->data = buf;
  s->len = len;
  s->ascii = ascii;
  x_payload_add(cap);
  return x_ptr_val(s);
}

static bool x_try_string(XVal v, XStr **out) {
  if (xv_is_ptr(v)) {
    XObj *o = (XObj *)x_ptr_value(v);
    if (X_KIND(o) == K_STRING) { *out = (XStr *)o; return true; }
  }
  return false;
}

static XStr *x_require_string(XVal v, const char *where) {
  XStr *s = NULL;
  if (!x_try_string(v, &s)) x_panic(where);
  return s;
}

/* ------------------------------------------------------------------ */
/* Equality, hashing and ordering                                      */
/* ------------------------------------------------------------------ */

static bool x_equal_val(XVal a, XVal b) {
  int64_t ia, ib;
  bool a_int = x_try_int(a, &ia);
  bool b_int = x_try_int(b, &ib);
  if (a_int || b_int) {
    if (!(a_int && b_int)) return false;
    return ia == ib;
  }
  double da, db;
  bool a_dbl = x_try_double(a, &da);
  bool b_dbl = x_try_double(b, &db);
  if (a_dbl || b_dbl) {
    if (!(a_dbl && b_dbl)) return false;
    return da == db;
  }
  uint16_t ta = x_tag(a), tb = x_tag(b);
  if (ta == XV_TAG_CHAR && tb == XV_TAG_CHAR)
    return x_char_value(a) == x_char_value(b);
  if (ta == XV_TAG_BOOL && tb == XV_TAG_BOOL)
    return ((a & 1ULL) == (b & 1ULL));
  if (ta == XV_TAG_UNIT && tb == XV_TAG_UNIT) return true;
  if (ta == XV_TAG_NONE && tb == XV_TAG_NONE) return true;
  if (ta != tb) return false;
  if (ta == XV_TAG_PTR) {
    XObj *oa = (XObj *)x_ptr_value(a);
    XObj *ob = (XObj *)x_ptr_value(b);
    if (oa == ob) return true;
    if (X_KIND(oa) == K_STRING && X_KIND(ob) == K_STRING) {
      XStr *sa = (XStr *)oa, *sb = (XStr *)ob;
      return sa->len == sb->len && (sa->len == 0 || memcmp(sa->data, sb->data, sa->len) == 0);
    }
    if (X_KIND(oa) == K_BYTES && X_KIND(ob) == K_BYTES) {
      XBuilder *ba = (XBuilder *)oa, *bb = (XBuilder *)ob;
      return ba->len == bb->len && (ba->len == 0 || memcmp(ba->data, bb->data, ba->len) == 0);
    }
    return false;
  }
  return a == b;
}

static uint64_t x_mix64(uint64_t u) {
  u ^= u >> 33;
  u *= 0xff51afd7ed558ccdULL;
  u ^= u >> 33;
  u *= 0xc4ceb9fe1a85ec53ULL;
  u ^= u >> 33;
  return u;
}

static uint64_t x_hash_val(XVal v) {
  int64_t iv;
  if (x_try_int(v, &iv)) return x_mix64((uint64_t)iv ^ 0x9e3779b97f4a7c15ULL);
  if (x_try_double(v, &(double){0})) {
    uint64_t bits;
    double d = x_double_value(v);
    if (d == 0.0) d = 0.0; /* normalize -0.0 */
    memcpy(&bits, &d, sizeof bits);
    return x_mix64(bits);
  }
  uint16_t tag = x_tag(v);
  if (tag == XV_TAG_CHAR) return x_mix64((uint64_t)x_char_value(v) ^ 0x123456789ULL);
  if (tag == XV_TAG_BOOL) return (uint64_t)(v & 1ULL) + 0x51ULL;
  if (tag == XV_TAG_UNIT) return 0x7ULL;
  if (tag == XV_TAG_NONE) return 0x11ULL;
  if (tag == XV_TAG_PTR) {
    XObj *o = (XObj *)x_ptr_value(v);
    if (X_KIND(o) == K_STRING) {
      XStr *s = (XStr *)o;
      uint64_t h = 1469598103934665603ULL;
      for (size_t i = 0; i < s->len; i++) {
        h ^= (unsigned char)s->data[i];
        h *= 1099511628211ULL;
      }
      return h;
    }
    return x_mix64((uint64_t)(uintptr_t)o);
  }
  return v;
}

static int x_compare_vals(XVal a, XVal b) {
  int64_t ia, ib;
  if (x_try_int(a, &ia) && x_try_int(b, &ib)) return ia < ib ? -1 : (ia > ib ? 1 : 0);
  double da, db;
  if (x_try_double(a, &da) && x_try_double(b, &db)) {
    if (da < db) return -1;
    if (da > db) return 1;
    return 0;
  }
  XStr *sa, *sb;
  if (x_try_string(a, &sa) && x_try_string(b, &sb)) {
    size_t n = sa->len < sb->len ? sa->len : sb->len;
    int c = n ? memcmp(sa->data, sb->data, n) : 0;
    if (c != 0) return c < 0 ? -1 : 1;
    return sa->len < sb->len ? -1 : (sa->len > sb->len ? 1 : 0);
  }
  if (xv_is_ptr(a) && xv_is_ptr(b)) {
    XObj *oa = (XObj *)x_ptr_value(a), *ob = (XObj *)x_ptr_value(b);
    if (X_KIND(oa) == K_BYTES && X_KIND(ob) == K_BYTES) {
      XBuilder *ba = (XBuilder *)oa, *bb = (XBuilder *)ob;
      size_t n = ba->len < bb->len ? ba->len : bb->len;
      int c = n ? memcmp(ba->data, bb->data, n) : 0;
      if (c != 0) return c < 0 ? -1 : 1;
      return ba->len < bb->len ? -1 : (ba->len > bb->len ? 1 : 0);
    }
  }
  if (x_tag(a) == XV_TAG_CHAR && x_tag(b) == XV_TAG_CHAR) {
    uint32_t ca = x_char_value(a), cb = x_char_value(b);
    return ca < cb ? -1 : (ca > cb ? 1 : 0);
  }
  x_panic("comparison needs two integers, two floats, two strings, or two characters");
  return 0;
}

/* ------------------------------------------------------------------ */
/* Lists                                                               */
/* ------------------------------------------------------------------ */

static size_t x_list_elem_size(int kind) {
  switch (kind) {
    case K_CLIST: return sizeof(uint32_t);
    case K_BLIST: return sizeof(uint8_t);
    default: return sizeof(XVal);
  }
}

static int x_list_scalar_kind(XVal v) {
  uint16_t tag = x_tag(v);
  if (tag == XV_TAG_INT) return K_ILIST;
  if (tag < XV_TAG_PTR) return K_FLIST;
  if (tag == XV_TAG_CHAR) return K_CLIST;
  if (tag == XV_TAG_BOOL) return K_BLIST;
  return 0;
}

static XVal x_make_list(int n, const XVal *vals) {
  size_t cap = (size_t)(n > 0 ? n : 0);
  if (cap > 0) {
    int spec = x_list_scalar_kind(vals[0]);
    if (spec) {
      for (size_t i = 1; i < cap; i++) {
        if (x_list_scalar_kind(vals[i]) != spec) { spec = 0; break; }
      }
    }
    if (spec) {
      size_t es = x_list_elem_size(spec);
      void *buf = malloc(cap * es);
      if (!buf) x_panic("out of memory");
      for (size_t i = 0; i < cap; i++) {
        switch (spec) {
          case K_ILIST: ((int64_t *)buf)[i] = x_small_int_value(vals[i]); break;
          case K_FLIST: ((double *)buf)[i] = x_double_value(vals[i]); break;
          case K_CLIST: ((uint32_t *)buf)[i] = x_char_value(vals[i]); break;
          default: ((uint8_t *)buf)[i] = (uint8_t)(vals[i] & 1ULL); break;
        }
      }
      XList *l = (XList *)x_obj_alloc(sizeof(XList));
      l->h.info = X_INFO(spec, 0);
      l->items = (XVal *)buf;
      l->len = cap;
      l->cap = cap;
      x_payload_add(cap * es);
      return x_ptr_val(l);
    }
  }
  XVal *items = NULL;
  if (cap > 0) {
    items = (XVal *)malloc(cap * sizeof(XVal));
    if (!items) x_panic("out of memory");
    memcpy(items, vals, cap * sizeof(XVal));
  }
  XList *l = (XList *)x_obj_alloc(sizeof(XList));
  l->h.info = X_INFO(K_LIST, 0);
  l->items = items;
  l->len = cap;
  l->cap = cap;
  if (cap > 0) x_payload_add(cap * sizeof(XVal));
  return x_ptr_val(l);
}

static void x_list_to_generic(XList *l) {
  int k = X_KIND(&l->h);
  if (k == K_LIST) return;
  size_t len = l->len, cap = l->cap;
  XVal *g = NULL;
  if (cap > 0) {
    g = (XVal *)malloc(cap * sizeof(XVal));
    if (!g) x_panic("out of memory");
  }
  bool old_suppress = x_gc_suppress;
  x_gc_suppress = true;
  for (size_t i = 0; i < len; i++) {
    switch (k) {
      case K_ILIST: g[i] = x_int(((int64_t *)l->items)[i]); break;
      case K_FLIST: g[i] = x_double(((double *)l->items)[i]); break;
      case K_CLIST: g[i] = x_char(((uint32_t *)l->items)[i]); break;
      default: g[i] = x_bool(((uint8_t *)l->items)[i] != 0); break;
    }
  }
  x_gc_suppress = old_suppress;
  size_t old_bytes = cap * x_list_elem_size(k);
  size_t new_bytes = cap * sizeof(XVal);
  free(l->items);
  l->items = g;
  l->h.info = (l->h.info & ~0xFFu) | K_LIST;
  if (new_bytes >= old_bytes) x_payload_add(new_bytes - old_bytes);
  else x_payload_sub(old_bytes - new_bytes);
}

static XVal x_list_genericize(XVal v) {
  if (xv_is_ptr(v)) {
    XObj *o = (XObj *)x_ptr_value(v);
    if (X_IS_LIST_KIND(X_KIND(o))) x_list_to_generic((XList *)o);
  }
  return v;
}

static XList *x_require_list(XVal v, const char *where) {
  if (xv_is_ptr(v)) {
    XObj *o = (XObj *)x_ptr_value(v);
    if (X_IS_LIST_KIND(X_KIND(o))) return (XList *)o;
  }
  x_panic(where);
  return NULL;
}

static void x_list_reserve(XList *l, size_t need) {
  if (need <= l->cap) return;
  int k = X_KIND(&l->h);
  size_t es = x_list_elem_size(k);
  size_t ncap = l->cap ? l->cap : 8;
  while (ncap < need) ncap *= 2;
  void *ni = realloc(l->items, ncap * es);
  if (!ni) x_panic("out of memory");
  x_payload_add((ncap - l->cap) * es);
  l->items = (XVal *)ni;
  l->cap = ncap;
}

static void x_list_push_val(XList *l, XVal v) {
  int k = X_KIND(&l->h);
  if (k == K_LIST && l->len == 0 && l->cap == 0) {
    int nk = x_list_scalar_kind(v);
    if (nk) {
      l->h.info = (l->h.info & ~0xFFu) | nk;
      size_t es = x_list_elem_size(nk);
      void *buf = malloc(8 * es);
      if (!buf) x_panic("out of memory");
      l->items = (XVal *)buf;
      l->cap = 8;
      l->len = 0;
      x_payload_add(8 * es);
      k = nk;
    }
  }
  if (k == K_ILIST) {
    if (x_tag(v) == XV_TAG_INT) {
      x_list_reserve(l, l->len + 1);
      ((int64_t *)l->items)[l->len++] = x_small_int_value(v);
      return;
    }
    x_list_to_generic(l);
  } else if (k == K_FLIST) {
    if (xv_is_double(v)) {
      x_list_reserve(l, l->len + 1);
      ((double *)l->items)[l->len++] = x_double_value(v);
      return;
    }
    x_list_to_generic(l);
  } else if (k == K_CLIST) {
    if (x_tag(v) == XV_TAG_CHAR) {
      x_list_reserve(l, l->len + 1);
      ((uint32_t *)l->items)[l->len++] = x_char_value(v);
      return;
    }
    x_list_to_generic(l);
  } else if (k == K_BLIST) {
    if (x_tag(v) == XV_TAG_BOOL) {
      x_list_reserve(l, l->len + 1);
      ((uint8_t *)l->items)[l->len++] = (uint8_t)(v & 1ULL);
      return;
    }
    x_list_to_generic(l);
  }
  x_list_reserve(l, l->len + 1);
  l->items[l->len++] = v;
}

static XVal x_list_item_boxed(XList *l, size_t i) {
  switch (X_KIND(&l->h)) {
    case K_ILIST: return x_int(((int64_t *)l->items)[i]);
    case K_FLIST: return x_double(((double *)l->items)[i]);
    case K_CLIST: return x_char(((uint32_t *)l->items)[i]);
    case K_BLIST: return x_bool(((uint8_t *)l->items)[i] != 0);
    default: return l->items[i];
  }
}

/* ------------------------------------------------------------------ */
/* Maps                                                                */
/* ------------------------------------------------------------------ */

static inline uint64_t x_map_hash_i64(int64_t key) {
  return x_mix64((uint64_t)key ^ 0x9e3779b97f4a7c15ULL);
}

static inline uint64_t x_map_hash_key(XVal key) {
  if (__builtin_expect(x_tag(key) == XV_TAG_INT, 1))
    return x_map_hash_i64(x_small_int_value(key));
  return x_hash_val(key);
}

static inline bool x_map_key_eq(XVal a, XVal b) {
  if (__builtin_expect(a == b, 1)) return true;
  if (x_tag(a) == XV_TAG_INT && x_tag(b) == XV_TAG_INT) return false;
  return x_equal_val(a, b);
}

static void x_map_rehash_ii(XMap *m, size_t ncap) {
  int64_t *nk = (int64_t *)calloc(ncap, sizeof(int64_t));
  int64_t *nv = (int64_t *)calloc(ncap, sizeof(int64_t));
  uint8_t *nu = (uint8_t *)calloc(ncap, 1);
  if (!nk || !nv || !nu) x_panic("out of memory");
  size_t mask = ncap - 1;
  for (size_t i = 0; i < m->cap; i++) {
    if (m->used[i]) {
      int64_t key = m->ikeys[i];
      size_t j = (size_t)(x_map_hash_i64(key) & mask);
      while (nu[j]) j = (j + 1) & mask;
      nu[j] = 1;
      nk[j] = key;
      nv[j] = m->ivals[i];
    }
  }
  size_t old_bytes = m->cap * (2 * sizeof(XVal) + 1);
  free(m->ikeys); free(m->ivals); free(m->vals); free(m->used);
  x_payload_sub(old_bytes);
  m->ikeys = nk; m->ivals = nv; m->keys = NULL; m->vals = NULL; m->used = nu; m->cap = ncap;
  m->cache_valid = false;
  m->cache_key = XV_NONE;
  m->cache_ikey = 0;
  m->cache_slot = 0;
  x_payload_add(ncap * (2 * sizeof(XVal) + 1));
}

static void x_map_rehash_generic(XMap *m, size_t ncap) {
  XVal *nk = (XVal *)calloc(ncap, sizeof(XVal));
  XVal *nv = (XVal *)calloc(ncap, sizeof(XVal));
  uint8_t *nu = (uint8_t *)calloc(ncap, 1);
  if (!nk || !nv || !nu) x_panic("out of memory");
  size_t mask = ncap - 1;
  for (size_t i = 0; i < m->cap; i++) {
    if (m->used[i]) {
      XVal key = m->keys[i];
      size_t j = (size_t)(x_map_hash_key(key) & mask);
      while (nu[j]) j = (j + 1) & mask;
      nu[j] = 1;
      nk[j] = key;
      nv[j] = m->vals[i];
    }
  }
  size_t old_bytes = m->cap * (2 * sizeof(XVal) + 1);
  free(m->keys); free(m->vals); free(m->used);
  x_payload_sub(old_bytes);
  m->keys = nk; m->ikeys = NULL; m->ivals = NULL; m->vals = nv; m->used = nu; m->cap = ncap;
  m->cache_valid = false;
  m->cache_key = XV_NONE;
  m->cache_ikey = 0;
  m->cache_slot = 0;
  x_payload_add(ncap * (2 * sizeof(XVal) + 1));
}

static void x_map_convert_to_generic(XMap *m) {
  XVal *nk = (XVal *)calloc(m->cap ? m->cap : 1, sizeof(XVal));
  XVal *nv = (XVal *)calloc(m->cap ? m->cap : 1, sizeof(XVal));
  if (!nk || !nv) x_panic("out of memory");
  bool old_suppress = x_gc_suppress;
  x_gc_suppress = true;
  for (size_t i = 0; i < m->cap; i++) {
    if (m->used[i]) {
      nk[i] = x_int(m->ikeys[i]);
      nv[i] = x_int(m->ivals[i]);
    }
  }
  x_gc_suppress = old_suppress;
  free(m->ikeys);
  free(m->ivals);
  m->ikeys = NULL;
  m->ivals = NULL;
  m->keys = nk;
  m->vals = nv;
  m->int_mode = false;
  m->cache_valid = false;
  m->cache_key = XV_NONE;
  m->cache_ikey = 0;
  m->cache_slot = 0;
}

static void x_map_put_generic(XMap *m, XVal key, XVal val) {
  if (m->cap == 0 || (m->len + 1) * 2 > m->cap) {
    size_t ncap = m->cap ? m->cap * 2 : 16;
    while ((m->len + 1) * 2 > ncap) ncap *= 2;
    x_map_rehash_generic(m, ncap);
  }
  if (__builtin_expect(m->cache_valid && m->cache_key == key, 1)) {
    size_t s = m->cache_slot;
    if (__builtin_expect(m->used[s] && x_map_key_eq(m->keys[s], key), 1)) {
      m->vals[s] = val;
      return;
    }
    m->cache_valid = false;
  }
  size_t mask = m->cap - 1;
  size_t i = (size_t)(x_map_hash_key(key) & mask);
  while (m->used[i]) {
    if (x_map_key_eq(m->keys[i], key)) {
      m->vals[i] = val;
      m->cache_valid = true;
      m->cache_key = key;
      m->cache_slot = i;
      return;
    }
    i = (i + 1) & mask;
  }
  m->used[i] = 1;
  m->keys[i] = key;
  m->vals[i] = val;
  m->len++;
  m->cache_valid = true;
  m->cache_key = key;
  m->cache_slot = i;
}

X_FORCE_INLINE void x_map_put_ii(XMap *m, int64_t key, int64_t val) {
  if (__builtin_expect(!m->int_mode, 0)) {
    x_map_put_generic(m, x_int(key), x_int(val));
    return;
  }
  if (m->cap == 0 || (m->len + 1) * 2 > m->cap) {
    size_t ncap = m->cap ? m->cap * 2 : 16;
    while ((m->len + 1) * 2 > ncap) ncap *= 2;
    x_map_rehash_ii(m, ncap);
  }
  if (__builtin_expect(m->cache_valid && m->cache_ikey == key, 1)) {
    m->ivals[m->cache_slot] = val;
    return;
  }
  size_t mask = m->cap - 1;
  size_t i = (size_t)(x_map_hash_i64(key) & mask);
  while (m->used[i]) {
    if (m->ikeys[i] == key) {
      m->ivals[i] = val;
      m->cache_valid = true;
      m->cache_ikey = key;
      m->cache_slot = i;
      return;
    }
    i = (i + 1) & mask;
  }
  m->used[i] = 1;
  m->ikeys[i] = key;
  m->ivals[i] = val;
  m->len++;
  m->cache_valid = true;
  m->cache_ikey = key;
  m->cache_slot = i;
}

static void x_map_put(XMap *m, XVal key, XVal val) {
  if (__builtin_expect(m->int_mode, 1)) {
    int64_t ik, iv;
    if (__builtin_expect(x_try_int(key, &ik) && x_try_int(val, &iv), 1)) {
      x_map_put_ii(m, ik, iv);
      return;
    }
    x_map_convert_to_generic(m);
  }
  x_map_put_generic(m, key, val);
}

X_FORCE_INLINE size_t x_map_find_ii(XMap *m, int64_t key, bool *found) {
  if (m->cap == 0) { *found = false; return 0; }
  if (__builtin_expect(m->cache_valid && m->cache_ikey == key, 1)) {
    *found = true;
    return m->cache_slot;
  }
  size_t mask = m->cap - 1;
  size_t i = (size_t)(x_map_hash_i64(key) & mask);
  while (m->used[i]) {
    if (m->ikeys[i] == key) {
      *found = true;
      m->cache_valid = true;
      m->cache_ikey = key;
      m->cache_slot = i;
      return i;
    }
    i = (i + 1) & mask;
  }
  *found = false;
  return i;
}

static size_t x_map_find(XMap *m, XVal key, bool *found) {
  if (__builtin_expect(m->int_mode, 1)) {
    int64_t ik;
    if (__builtin_expect(x_try_int(key, &ik), 1)) {
      return x_map_find_ii(m, ik, found);
    }
    *found = false;
    return 0;
  }
  if (m->cap == 0) { *found = false; return 0; }
  if (__builtin_expect(m->cache_valid && m->cache_key == key, 1)) {
    *found = true;
    return m->cache_slot;
  }
  size_t mask = m->cap - 1;
  size_t i = (size_t)(x_map_hash_key(key) & mask);
  while (m->used[i]) {
    if (x_map_key_eq(m->keys[i], key)) {
      *found = true;
      m->cache_valid = true;
      m->cache_key = key;
      m->cache_slot = i;
      return i;
    }
    i = (i + 1) & mask;
  }
  *found = false;
  return i;
}

static XVal x_make_map(int n, const XVal *keys, const XVal *vals) {
  XMap *m = (XMap *)x_obj_alloc(sizeof(XMap));
  m->h.info = X_INFO(K_MAP, 0);
  m->ikeys = NULL; m->ivals = NULL; m->keys = NULL; m->vals = NULL; m->used = NULL; m->cap = 0; m->len = 0;
  m->int_mode = true;
  m->cache_ikey = 0; m->cache_key = XV_NONE; m->cache_slot = 0; m->cache_valid = false;
  size_t want = 16;
  while (want < (size_t)(n * 2 + 2)) want *= 2;
  x_map_rehash_ii(m, want);
  for (int i = 0; i < n; i++) x_map_put(m, keys[i], vals[i]);
  return x_ptr_val(m);
}

static XMap *x_require_map(XVal v, const char *where) {
  if (xv_is_ptr(v)) {
    XObj *o = (XObj *)x_ptr_value(v);
    if (X_KIND(o) == K_MAP) return (XMap *)o;
  }
  x_panic(where);
  return NULL;
}

/* ------------------------------------------------------------------ */
/* Records, choices, tuples, ranges                                    */
/* ------------------------------------------------------------------ */

static int x_find_field_index(XObj *o, const char *name) {
  uint32_t tid = x_obj_type_id(o);
  if (tid >= (uint32_t)x_ntype_descs)
    x_panic("object has no type metadata");
  const XTypeDesc *d = &x_type_descs[tid];
  if (X_KIND(o) == K_RECORD) {
    for (int i = 0; i < d->nfields; i++)
      if (strcmp(d->fields[i], name) == 0) return i;
  } else if (X_KIND(o) == K_CHOICE) {
    int v = (int)X_VARIANT(o);
    if (v >= 0 && v < d->nvariants) {
      const XVariantDesc *vd = &d->variants[v];
      for (int i = 0; i < vd->nfields; i++)
        if (strcmp(vd->fields[i], name) == 0) return i;
    }
  }
  x_panic("record/choice has no such field");
  return -1;
}

static XVal x_record_new(int type_id, int n, const XVal *vals) {
  XObj *o = x_obj_alloc(sizeof(XObj) + (size_t)n * sizeof(XVal));
  o->info = X_INFO(K_RECORD, 0);
  x_set_obj_type_id(o, (uint32_t)type_id);
  XVal *f = X_FIELDS(o);
  for (int i = 0; i < n; i++) f[i] = vals[i];
  return x_ptr_val(o);
}

static XVal x_choice_new(int type_id, int variant, int n, const XVal *vals) {
  if (n == 0) {
    uint64_t raw = (((uint64_t)(uint32_t)type_id) << 32) | (uint32_t)variant;
    uint64_t key = raw + 1ULL;
    size_t mask = X_CHOICE_SINGLETON_CAP - 1;
    size_t h = (size_t)((key * 11400714819323198485ULL) >> 57) & mask;
    while (x_choice_singletons[h].key != 0) {
      if (x_choice_singletons[h].key == key) return x_choice_singletons[h].value;
      h = (h + 1) & mask;
    }
    XObj *so = x_obj_alloc(sizeof(XObj));
    so->info = X_INFO(K_CHOICE, variant);
    x_set_obj_type_id(so, (uint32_t)type_id);
    XVal sv = x_ptr_val(so);
    x_choice_singletons[h].key = key;
    x_choice_singletons[h].value = sv;
    return sv;
  }
  XObj *o = x_obj_alloc(sizeof(XObj) + (size_t)n * sizeof(XVal));
  o->info = X_INFO(K_CHOICE, variant);
  x_set_obj_type_id(o, (uint32_t)type_id);
  XVal *f = X_FIELDS(o);
  for (int i = 0; i < n; i++) f[i] = vals[i];
  return x_ptr_val(o);
}

static XVal x_make_tuple(int n, const XVal *vals) {
  XObj *o = x_obj_alloc(sizeof(XObj) + (size_t)n * sizeof(XVal));
  o->info = X_INFO(K_TUPLE, n);
  XVal *f = X_FIELDS(o);
  for (int i = 0; i < n; i++) f[i] = vals[i];
  return x_ptr_val(o);
}

static XVal x_make_range(XVal start, XVal stop, int inclusive) {
  XRange *r = (XRange *)x_obj_alloc(sizeof(XRange));
  r->h.info = X_INFO(K_RANGE, 0);
  r->start = start;
  r->stop = stop;
  r->inclusive = (uint8_t)(inclusive ? 1 : 0);
  return x_ptr_val(r);
}

static XVal x_choice_test(XVal v, int type_id, int variant) {
  if (!xv_is_ptr(v)) return XV_FALSE;
  XObj *o = (XObj *)x_ptr_value(v);
  if (X_KIND(o) != K_CHOICE) return XV_FALSE;
  if ((int)x_obj_type_id(o) != type_id) return XV_FALSE;
  return x_bool((int)X_VARIANT(o) == variant);
}

X_FORCE_INLINE XVal x_field_get(XVal objv, int idx) {
  if (__builtin_expect(xv_is_ptr(objv), 1)) {
    XObj *o = (XObj *)x_ptr_value(objv);
    int k = (int)X_KIND(o);
    if (__builtin_expect((k == K_RECORD || k == K_CHOICE || k == K_TUPLE)
                         && (uint32_t)idx < x_obj_nfields(o), 1))
      return X_FIELDS(o)[idx];
  }
  x_panic("field access needs a record, choice, or tuple value");
}

X_FORCE_INLINE XVal x_field_set(XVal objv, int idx, XVal v) {
  if (__builtin_expect(xv_is_ptr(objv), 1)) {
    XObj *o = (XObj *)x_ptr_value(objv);
    int k = (int)X_KIND(o);
    if (__builtin_expect((k == K_RECORD || k == K_CHOICE || k == K_TUPLE)
                         && (uint32_t)idx < x_obj_nfields(o), 1)) {
      X_FIELDS(o)[idx] = v;
      return XV_UNIT;
    }
  }
  x_panic("field assignment needs a record, choice, or tuple value");
}

static XVal x_member_get(XVal objv, const char *name);
static XVal x_member_set(XVal objv, const char *name, XVal v);

X_FORCE_INLINE XObj *x_record_ptr_if_type(XVal objv, int type_id) {
  if (__builtin_expect(xv_is_ptr(objv), 1)) {
    XObj *o = (XObj *)x_ptr_value(objv);
    if (__builtin_expect(X_KIND(o) == K_RECORD && (int)x_obj_type_id(o) == type_id, 1))
      return o;
  }
  return NULL;
}

X_FORCE_INLINE XObj *x_need_record_ptr(XVal objv, int type_id) {
  XObj *o = x_record_ptr_if_type(objv, type_id);
  if (__builtin_expect(o == NULL, 0))
    x_panic("field access needs a record value of the expected type");
  return o;
}

X_FORCE_INLINE XVal x_typed_field_get(XVal objv, const char *name, int type_id, int idx) {
  if (__builtin_expect(xv_is_ptr(objv), 1)) {
    XObj *o = (XObj *)x_ptr_value(objv);
    if (__builtin_expect(X_KIND(o) == K_RECORD && (int)x_obj_type_id(o) == type_id
                         && (uint32_t)idx < x_obj_nfields(o), 1))
      return X_FIELDS(o)[idx];
    return x_member_get(objv, name);
  }
  x_panic("field access needs a record value of the expected type");
}

X_FORCE_INLINE XVal x_typed_field_set(XVal objv, const char *name, int type_id, int idx, XVal v) {
  if (__builtin_expect(xv_is_ptr(objv), 1)) {
    XObj *o = (XObj *)x_ptr_value(objv);
    if (__builtin_expect(X_KIND(o) == K_RECORD && (int)x_obj_type_id(o) == type_id
                         && (uint32_t)idx < x_obj_nfields(o), 1)) {
      X_FIELDS(o)[idx] = v;
      return XV_UNIT;
    }
    return x_member_set(objv, name, v);
  }
  x_panic("field assignment needs a record value of the expected type");
}

X_FORCE_INLINE double x_typed_field_get_f64(XVal objv, const char *name, int type_id, int idx) {
  return x_unbox_f64(x_typed_field_get(objv, name, type_id, idx));
}

X_FORCE_INLINE int64_t x_typed_field_get_i64(XVal objv, const char *name, int type_id, int idx) {
  return x_unbox_i64(x_typed_field_get(objv, name, type_id, idx));
}

static XVal x_member_get(XVal objv, const char *name) {
  if (!xv_is_ptr(objv)) x_panic("member access needs a record value");
  XObj *o = (XObj *)x_ptr_value(objv);
  int k = (int)X_KIND(o);
  if (k != K_RECORD && k != K_CHOICE)
    x_panic("member access needs a record or choice value");
  int idx = x_find_field_index(o, name);
  return X_FIELDS(o)[idx];
}

static XVal x_member_set(XVal objv, const char *name, XVal v) {
  if (!xv_is_ptr(objv)) x_panic("member assignment needs a record value");
  XObj *o = (XObj *)x_ptr_value(objv);
  int k = (int)X_KIND(o);
  if (k != K_RECORD && k != K_CHOICE)
    x_panic("member assignment needs a record or choice value");
  int idx = x_find_field_index(o, name);
  X_FIELDS(o)[idx] = v;
  return XV_UNIT;
}

static XVal x_tuple_get(XVal objv, int idx) {
  if (!xv_is_ptr(objv)) x_panic("tuple access needs a tuple value");
  XObj *o = (XObj *)x_ptr_value(objv);
  if (X_KIND(o) != K_TUPLE) x_panic("tuple pattern needs a tuple value");
  if (idx < 0 || (uint32_t)idx >= x_obj_nfields(o)) x_panic("tuple index is out of range");
  return X_FIELDS(o)[idx];
}

/* ------------------------------------------------------------------ */
/* Indexing and slicing                                                */
/* ------------------------------------------------------------------ */

static int64_t x_require_index(XVal v, const char *where) {
  int64_t i;
  if (!x_try_int(v, &i)) x_panic(where);
  return i;
}

static XVal x_index_get_slow(XVal objv, XVal idxv) {
  if (!xv_is_ptr(objv)) x_panic("indexing needs a list, map, or string");
  XObj *o = (XObj *)x_ptr_value(objv);
  switch (X_KIND(o)) {
    case K_LIST: {
      XList *l = (XList *)o;
      int64_t i = x_require_index(idxv, "a list index must be an integer");
      if (i < 0 || (size_t)i >= l->len) x_panic("list index is out of range");
      return l->items[(size_t)i];
    }
    case K_ILIST: {
      XList *l = (XList *)o;
      int64_t i = x_require_index(idxv, "a list index must be an integer");
      if (i < 0 || (size_t)i >= l->len) x_panic("list index is out of range");
      return x_int(((int64_t *)l->items)[(size_t)i]);
    }
    case K_FLIST: {
      XList *l = (XList *)o;
      int64_t i = x_require_index(idxv, "a list index must be an integer");
      if (i < 0 || (size_t)i >= l->len) x_panic("list index is out of range");
      return x_double(((double *)l->items)[(size_t)i]);
    }
    case K_CLIST: {
      XList *l = (XList *)o;
      int64_t i = x_require_index(idxv, "a list index must be an integer");
      if (i < 0 || (size_t)i >= l->len) x_panic("list index is out of range");
      return x_char(((uint32_t *)l->items)[(size_t)i]);
    }
    case K_BLIST: {
      XList *l = (XList *)o;
      int64_t i = x_require_index(idxv, "a list index must be an integer");
      if (i < 0 || (size_t)i >= l->len) x_panic("list index is out of range");
      return x_bool(((uint8_t *)l->items)[(size_t)i] != 0);
    }
    case K_MAP: {
      XMap *m = (XMap *)o;
      bool found = false;
      size_t slot = x_map_find(m, idxv, &found);
      if (!found) x_panic("map has no such key");
      return m->int_mode ? x_int(m->ivals[slot]) : m->vals[slot];
    }
    case K_STRING: {
      XStr *s = (XStr *)o;
      int64_t i = x_require_index(idxv, "a string index must be an integer");
      if (s->ascii) {
        if (i < 0 || (size_t)i >= s->len) x_panic("string index is out of range");
        return x_char((uint8_t)s->data[(size_t)i]);
      }
      size_t cplen = x_utf8_len(s->data, s->len);
      if (i < 0 || (size_t)i >= cplen) x_panic("string index is out of range");
      size_t off = x_utf8_offset(s->data, s->len, (size_t)i);
      size_t adv = 0;
      uint32_t cp = x_utf8_decode_at(s->data, s->len, off, &adv);
      return x_char(cp);
    }
    default:
      x_panic("indexing needs a list, map, or string");
  }
}

X_FORCE_INLINE XVal x_index_get(XVal objv, XVal idxv) {
  if (__builtin_expect(xv_is_ptr(objv) && x_tag(idxv) == XV_TAG_INT, 1)) {
    XObj *o = (XObj *)x_ptr_value(objv);
    int64_t i = x_small_int_value(idxv);
    int k = (int)X_KIND(o);
    if (k == K_LIST) {
      XList *l = (XList *)o;
      if (__builtin_expect((uint64_t)i < (uint64_t)l->len, 1))
        return l->items[(size_t)i];
    } else if (k == K_STRING) {
      XStr *s = (XStr *)o;
      if (__builtin_expect(s->ascii && (uint64_t)i < (uint64_t)s->len, 1))
        return x_char((uint32_t)(uint8_t)s->data[(size_t)i]);
    } else if (__builtin_expect(k == K_MAP, 0)) {
      XMap *m = (XMap *)o;
      bool found = false;
      size_t slot = x_map_find(m, idxv, &found);
      if (__builtin_expect(found, 1)) return m->int_mode ? x_int(m->ivals[slot]) : m->vals[slot];
    }
  }
  return x_index_get_slow(objv, idxv);
}

static void x_index_set_slow_v(XVal objv, XVal idxv, XVal v) {
  if (!xv_is_ptr(objv)) x_panic("indexed assignment needs a list or map");
  XObj *o = (XObj *)x_ptr_value(objv);
  switch (X_KIND(o)) {
    case K_LIST: {
      XList *l = (XList *)o;
      int64_t i = x_require_index(idxv, "a list index must be an integer");
      if (i < 0 || (size_t)i >= l->len) x_panic("list index is out of range");
      l->items[(size_t)i] = v;
      return;
    }
    case K_ILIST: {
      XList *l = (XList *)o;
      int64_t i = x_require_index(idxv, "a list index must be an integer");
      if (i < 0 || (size_t)i >= l->len) x_panic("list index is out of range");
      int64_t iv;
      if (x_try_int(v, &iv)) { ((int64_t *)l->items)[(size_t)i] = iv; return; }
      x_list_to_generic(l);
      l->items[(size_t)i] = v;
      return;
    }
    case K_FLIST: {
      XList *l = (XList *)o;
      int64_t i = x_require_index(idxv, "a list index must be an integer");
      if (i < 0 || (size_t)i >= l->len) x_panic("list index is out of range");
      if (xv_is_double(v)) { ((double *)l->items)[(size_t)i] = x_double_value(v); return; }
      x_list_to_generic(l);
      l->items[(size_t)i] = v;
      return;
    }
    case K_CLIST: {
      XList *l = (XList *)o;
      int64_t i = x_require_index(idxv, "a list index must be an integer");
      if (i < 0 || (size_t)i >= l->len) x_panic("list index is out of range");
      if (x_tag(v) == XV_TAG_CHAR) { ((uint32_t *)l->items)[(size_t)i] = x_char_value(v); return; }
      x_list_to_generic(l);
      l->items[(size_t)i] = v;
      return;
    }
    case K_BLIST: {
      XList *l = (XList *)o;
      int64_t i = x_require_index(idxv, "a list index must be an integer");
      if (i < 0 || (size_t)i >= l->len) x_panic("list index is out of range");
      if (x_tag(v) == XV_TAG_BOOL) { ((uint8_t *)l->items)[(size_t)i] = (uint8_t)(v & 1ULL); return; }
      x_list_to_generic(l);
      l->items[(size_t)i] = v;
      return;
    }
    case K_MAP: {
      XMap *m = (XMap *)o;
      x_map_put(m, idxv, v);
      return;
    }
    default:
      x_panic("indexed assignment needs a list or map");
  }
}
static XVal x_index_set_slow(XVal objv, XVal idxv, XVal v) {
  x_index_set_slow_v(objv, idxv, v);
  return XV_UNIT;
}

X_FORCE_INLINE void x_index_set(XVal objv, XVal idxv, XVal v) {
  if (__builtin_expect(xv_is_ptr(objv) && x_tag(idxv) == XV_TAG_INT, 1)) {
    XObj *o = (XObj *)x_ptr_value(objv);
    int k = (int)X_KIND(o);
    if (__builtin_expect(k == K_LIST, 1)) {
      XList *l = (XList *)o;
      int64_t i = x_small_int_value(idxv);
      if (__builtin_expect((uint64_t)i < (uint64_t)l->len, 1)) {
        l->items[(size_t)i] = v;
        return;
      }
    } else if (__builtin_expect(k == K_MAP, 0)) {
      x_map_put((XMap *)o, idxv, v);
      return;
    }
  }
  (void)x_index_set_slow(objv, idxv, v);
}

static XVal x_list_get_i64_slow(XVal objv, int64_t i) {
  return x_index_get(objv, x_int(i));
}

X_FORCE_INLINE XVal x_list_get_i64(XVal objv, int64_t i) {
  if (__builtin_expect(xv_is_ptr(objv), 1)) {
    XObj *o = (XObj *)x_ptr_value(objv);
    int k = (int)X_KIND(o);
    if (__builtin_expect(X_IS_LIST_KIND(k), 1)) {
      XList *l = (XList *)o;
      if (__builtin_expect((uint64_t)i < (uint64_t)l->len, 1)) {
        if (__builtin_expect(k == K_LIST, 1)) return l->items[(size_t)i];
        return x_list_item_boxed(l, (size_t)i);
      }
    }
  }
  return x_list_get_i64_slow(objv, i);
}

static void x_list_set_i64_slow(XVal objv, int64_t i, XVal v) {
  (void)x_index_set(objv, x_int(i), v);
}

X_FORCE_INLINE void x_list_set_i64(XVal objv, int64_t i, XVal v) {
  if (__builtin_expect(xv_is_ptr(objv), 1)) {
    XObj *o = (XObj *)x_ptr_value(objv);
    int k = (int)X_KIND(o);
    if (__builtin_expect(X_IS_LIST_KIND(k), 1)) {
      XList *l = (XList *)o;
      if (__builtin_expect((uint64_t)i < (uint64_t)l->len, 1)) {
        if (__builtin_expect(k == K_LIST, 1)) { l->items[(size_t)i] = v; return; }
        x_list_to_generic(l);
        l->items[(size_t)i] = v;
        return;
      }
    }
  }
  x_list_set_i64_slow(objv, i, v);
}

static int64_t x_list_tget_int_slow(XVal objv, int64_t i) {
  return x_unbox_i64(x_index_get(objv, x_int(i)));
}

X_FORCE_INLINE int64_t x_list_tget_int(XVal objv, int64_t i) {
  if (__builtin_expect(xv_is_ptr(objv), 1)) {
    XObj *o = (XObj *)x_ptr_value(objv);
    if (__builtin_expect(X_KIND(o) == K_ILIST, 1)) {
      XList *l = (XList *)o;
      if (__builtin_expect((uint64_t)i < (uint64_t)l->len, 1))
        return ((int64_t *)l->items)[(size_t)i];
    }
  }
  return x_list_tget_int_slow(objv, i);
}

static void x_list_tset_int_slow(XVal objv, int64_t i, int64_t v) {
  (void)x_index_set(objv, x_int(i), x_int(v));
}

X_FORCE_INLINE void x_list_tset_int(XVal objv, int64_t i, int64_t v) {
  if (__builtin_expect(xv_is_ptr(objv), 1)) {
    XObj *o = (XObj *)x_ptr_value(objv);
    if (__builtin_expect(X_KIND(o) == K_ILIST, 1)) {
      XList *l = (XList *)o;
      if (__builtin_expect((uint64_t)i < (uint64_t)l->len, 1)) {
        ((int64_t *)l->items)[(size_t)i] = v;
        return;
      }
    }
  }
  x_list_tset_int_slow(objv, i, v);
}

static double x_list_tget_f64_slow(XVal objv, int64_t i) {
  return x_unbox_f64(x_index_get(objv, x_int(i)));
}

X_FORCE_INLINE double x_list_tget_f64(XVal objv, int64_t i) {
  if (__builtin_expect(xv_is_ptr(objv), 1)) {
    XObj *o = (XObj *)x_ptr_value(objv);
    if (__builtin_expect(X_KIND(o) == K_FLIST, 1)) {
      XList *l = (XList *)o;
      if (__builtin_expect((uint64_t)i < (uint64_t)l->len, 1))
        return ((double *)l->items)[(size_t)i];
    }
  }
  return x_list_tget_f64_slow(objv, i);
}

static void x_list_tset_f64_slow(XVal objv, int64_t i, double v) {
  (void)x_index_set(objv, x_int(i), x_double(v));
}

X_FORCE_INLINE void x_list_tset_f64(XVal objv, int64_t i, double v) {
  if (__builtin_expect(xv_is_ptr(objv), 1)) {
    XObj *o = (XObj *)x_ptr_value(objv);
    if (__builtin_expect(X_KIND(o) == K_FLIST, 1)) {
      XList *l = (XList *)o;
      if (__builtin_expect((uint64_t)i < (uint64_t)l->len, 1)) {
        ((double *)l->items)[(size_t)i] = v;
        return;
      }
    }
  }
  x_list_tset_f64_slow(objv, i, v);
}

static uint32_t x_list_tget_char_slow(XVal objv, int64_t i) {
  return x_unbox_char(x_index_get(objv, x_int(i)));
}

X_FORCE_INLINE uint32_t x_list_tget_char(XVal objv, int64_t i) {
  if (__builtin_expect(xv_is_ptr(objv), 1)) {
    XObj *o = (XObj *)x_ptr_value(objv);
    if (__builtin_expect(X_KIND(o) == K_CLIST, 1)) {
      XList *l = (XList *)o;
      if (__builtin_expect((uint64_t)i < (uint64_t)l->len, 1))
        return ((uint32_t *)l->items)[(size_t)i];
    }
  }
  return x_list_tget_char_slow(objv, i);
}

static void x_list_tset_char_slow(XVal objv, int64_t i, uint32_t v) {
  (void)x_index_set(objv, x_int(i), x_char(v));
}

X_FORCE_INLINE void x_list_tset_char(XVal objv, int64_t i, uint32_t v) {
  if (__builtin_expect(xv_is_ptr(objv), 1)) {
    XObj *o = (XObj *)x_ptr_value(objv);
    if (__builtin_expect(X_KIND(o) == K_CLIST, 1)) {
      XList *l = (XList *)o;
      if (__builtin_expect((uint64_t)i < (uint64_t)l->len, 1)) {
        ((uint32_t *)l->items)[(size_t)i] = v;
        return;
      }
    }
  }
  x_list_tset_char_slow(objv, i, v);
}

static bool x_list_tget_bool_slow(XVal objv, int64_t i) {
  return x_unbox_bool(x_index_get(objv, x_int(i)));
}

X_FORCE_INLINE bool x_list_tget_bool(XVal objv, int64_t i) {
  if (__builtin_expect(xv_is_ptr(objv), 1)) {
    XObj *o = (XObj *)x_ptr_value(objv);
    if (__builtin_expect(X_KIND(o) == K_BLIST, 1)) {
      XList *l = (XList *)o;
      if (__builtin_expect((uint64_t)i < (uint64_t)l->len, 1))
        return ((uint8_t *)l->items)[(size_t)i] != 0;
    }
  }
  return x_list_tget_bool_slow(objv, i);
}

static void x_list_tset_bool_slow(XVal objv, int64_t i, bool v) {
  (void)x_index_set(objv, x_int(i), x_bool(v));
}

X_FORCE_INLINE void x_list_tset_bool(XVal objv, int64_t i, bool v) {
  if (__builtin_expect(xv_is_ptr(objv), 1)) {
    XObj *o = (XObj *)x_ptr_value(objv);
    if (__builtin_expect(X_KIND(o) == K_BLIST, 1)) {
      XList *l = (XList *)o;
      if (__builtin_expect((uint64_t)i < (uint64_t)l->len, 1)) {
        ((uint8_t *)l->items)[(size_t)i] = (uint8_t)(v ? 1 : 0);
        return;
      }
    }
  }
  x_list_tset_bool_slow(objv, i, v);
}

static XVal x_string_get_i64_slow(XVal objv, int64_t i) {
  return x_index_get(objv, x_int(i));
}

X_FORCE_INLINE XVal x_string_get_i64(XVal objv, int64_t i) {
  if (__builtin_expect(xv_is_ptr(objv), 1)) {
    XObj *o = (XObj *)x_ptr_value(objv);
    if (__builtin_expect(X_KIND(o) == K_STRING, 1)) {
      XStr *s = (XStr *)o;
      if (__builtin_expect(s->ascii && (uint64_t)i < (uint64_t)s->len, 1))
        return x_char((uint32_t)(uint8_t)s->data[(size_t)i]);
    }
  }
  return x_string_get_i64_slow(objv, i);
}

static uint32_t x_string_get_char_i64_slow(XVal objv, int64_t i) {
  return x_char_value(x_string_get_i64(objv, i));
}

X_FORCE_INLINE uint32_t x_string_get_char_i64(XVal objv, int64_t i) {
  if (__builtin_expect(xv_is_ptr(objv), 1)) {
    XObj *o = (XObj *)x_ptr_value(objv);
    if (__builtin_expect(X_KIND(o) == K_STRING, 1)) {
      XStr *s = (XStr *)o;
      if (__builtin_expect(s->ascii && (uint64_t)i < (uint64_t)s->len, 1))
        return (uint32_t)(uint8_t)s->data[(size_t)i];
    }
  }
  return x_string_get_char_i64_slow(objv, i);
}

static XVal x_slice_get(XVal objv, XVal startv, XVal stopv, int stop_kind) {
  if (!xv_is_ptr(objv)) x_panic("slicing needs a list or string");
  XObj *o = (XObj *)x_ptr_value(objv);
  int kind = (int)X_KIND(o);
  if (!X_IS_LIST_KIND(kind) && kind != K_STRING) x_panic("slicing needs a list or string");
  size_t total;
  if (X_IS_LIST_KIND(kind)) total = ((XList *)o)->len;
  else {
    XStr *sx = (XStr *)o;
    total = sx->ascii ? sx->len : x_utf8_len(sx->data, sx->len);
  }
  size_t start = 0;
  if (x_tag(startv) != XV_TAG_NONE) {
    int64_t s = x_require_index(startv, "a slice start must be an integer");
    if (s < 0 || (size_t)s > total) x_panic("slice start is out of range");
    start = (size_t)s;
  }
  size_t end; /* exclusive */
  if (stop_kind == 0) {
    end = total;
  } else {
    int64_t e = x_require_index(stopv, "a slice end must be an integer");
    if (e < 0 || (size_t)e > total) x_panic("slice end is out of range");
    if (stop_kind == 1) {
      if (e < (int64_t)start) x_panic("slice end is before its start");
      end = (size_t)e;
    } else {
      if ((size_t)e >= total) x_panic("slice end is out of range");
      if (e < (int64_t)start) x_panic("slice end is before its start");
      end = (size_t)e + 1;
    }
  }
  if (X_IS_LIST_KIND(kind)) {
    XList *l = (XList *)o;
    if (start > end || end > l->len) x_panic("slice bounds are out of range");
    size_t n = end - start;
    if (kind == K_LIST) return x_make_list((int)n, n ? l->items + start : NULL);
    size_t es = x_list_elem_size(kind);
    void *buf = NULL;
    if (n > 0) {
      buf = malloc(n * es);
      if (!buf) x_panic("out of memory");
      memcpy(buf, (char *)l->items + start * es, n * es);
    }
    XList *out = (XList *)x_obj_alloc(sizeof(XList));
    out->h.info = X_INFO(kind, 0);
    out->items = (XVal *)buf;
    out->len = n;
    out->cap = n;
    if (n > 0) x_payload_add(n * es);
    return x_ptr_val(out);
  } else {
    XStr *s = (XStr *)o;
    size_t b0 = s->ascii ? start : x_utf8_offset(s->data, s->len, start);
    size_t b1 = s->ascii ? end : x_utf8_offset(s->data, s->len, end);
    if (b0 > b1) x_panic("slice bounds are out of range");
    return x_make_string(s->data + b0, b1 - b0);
  }
}

static XVal x_make_iter(XVal src);

static XVal x_in_op(XVal left, XVal right) {
  if (!xv_is_ptr(right)) x_panic("`in` needs a list, map, string, or range on the right");
  {
    XObj *ro = (XObj *)x_ptr_value(right);
    if (__builtin_expect(X_KIND(ro) == K_MAP, 0)) {
      bool found = false;
      x_map_find((XMap *)ro, left, &found);
      return x_bool(found);
    }
  }
  XObj *o = (XObj *)x_ptr_value(right);
  switch (X_KIND(o)) {
    case K_RANGE: {
      XRange *r = (XRange *)o;
      int64_t v = x_require_index(left, "`in` over a range needs an integer on the left");
      int64_t a = x_require_index(r->start, "range start must be an integer");
      int64_t b = x_require_index(r->stop, "range end must be an integer");
      if (a > b) return XV_FALSE;
      return x_bool(v >= a && (r->inclusive ? v <= b : v < b));
    }
    case K_LIST: {
      XList *l = (XList *)o;
      for (size_t i = 0; i < l->len; i++)
        if (x_equal_val(l->items[i], left)) return XV_TRUE;
      return XV_FALSE;
    }
    case K_ILIST: {
      XList *l = (XList *)o;
      int64_t iv;
      if (!x_try_int(left, &iv)) return XV_FALSE;
      int64_t *items = (int64_t *)l->items;
      for (size_t i = 0; i < l->len; i++) if (items[i] == iv) return XV_TRUE;
      return XV_FALSE;
    }
    case K_FLIST: {
      XList *l = (XList *)o;
      double dv;
      if (!x_try_double(left, &dv)) return XV_FALSE;
      double *items = (double *)l->items;
      for (size_t i = 0; i < l->len; i++) if (items[i] == dv) return XV_TRUE;
      return XV_FALSE;
    }
    case K_CLIST: {
      XList *l = (XList *)o;
      if (x_tag(left) != XV_TAG_CHAR) return XV_FALSE;
      uint32_t cv = x_char_value(left);
      uint32_t *items = (uint32_t *)l->items;
      for (size_t i = 0; i < l->len; i++) if (items[i] == cv) return XV_TRUE;
      return XV_FALSE;
    }
    case K_BLIST: {
      XList *l = (XList *)o;
      if (x_tag(left) != XV_TAG_BOOL) return XV_FALSE;
      uint8_t bv = (uint8_t)(left & 1ULL);
      uint8_t *items = (uint8_t *)l->items;
      for (size_t i = 0; i < l->len; i++) if (items[i] == bv) return XV_TRUE;
      return XV_FALSE;
    }
    case K_MAP: {
      bool found = false;
      x_map_find((XMap *)o, left, &found);
      return x_bool(found);
    }
    case K_STRING: {
      XStr *hay = (XStr *)o, *needle = NULL;
      if (!x_try_string(left, &needle)) x_panic("`in` over a string needs a string on the left");
      if (needle->len == 0) return XV_TRUE;
      if (needle->len > hay->len) return XV_FALSE;
      for (size_t i = 0; i + needle->len <= hay->len; i++) {
        if (memcmp(hay->data + i, needle->data, needle->len) == 0) return XV_TRUE;
      }
      return XV_FALSE;
    }
    default:
      x_panic("`in` needs a list, map, string, or range on the right");
  }
  return XV_FALSE;
}

// Fast raw-int-key operations used by codegen when key/index is a scalar integer
// and the container slot is boxed.  They avoid temporary XVal keys and frames.
X_FORCE_INLINE bool x_in_op_i64_bool(int64_t left, XVal right) {
  if (__builtin_expect(xv_is_ptr(right), 1)) {
    XObj *ro = (XObj *)x_ptr_value(right);
    if (__builtin_expect(X_KIND(ro) == K_MAP, 1)) {
      XMap *m = (XMap *)ro;
      if (__builtin_expect(m->int_mode, 1)) {
        bool found = false;
        x_map_find_ii(m, left, &found);
        return found;
      }
      bool found = false;
      x_map_find(m, x_int(left), &found);
      return found;
    }
  }
  return x_in_op(x_int(left), right) == XV_TRUE;
}

X_FORCE_INLINE int64_t x_index_get_i64_i64(XVal objv, int64_t idx) {
  if (__builtin_expect(xv_is_ptr(objv), 1)) {
    XObj *o = (XObj *)x_ptr_value(objv);
    int k = (int)X_KIND(o);
    if (k == K_MAP) {
      XMap *m = (XMap *)o;
      if (__builtin_expect(m->int_mode, 1)) {
        bool found = false;
        size_t slot = x_map_find_ii(m, idx, &found);
        if (__builtin_expect(found, 1)) return m->ivals[slot];
        x_panic("map has no such key");
      }
    } else if (__builtin_expect(k == K_LIST, 1)) {
      XList *l = (XList *)o;
      if (__builtin_expect((uint64_t)idx < (uint64_t)l->len, 1))
        return x_unbox_i64(l->items[(size_t)idx]);
    } else if (__builtin_expect(k == K_ILIST, 1)) {
      XList *l = (XList *)o;
      if (__builtin_expect((uint64_t)idx < (uint64_t)l->len, 1))
        return ((int64_t *)l->items)[(size_t)idx];
    }
  }
  return x_unbox_i64(x_index_get(objv, x_int(idx)));
}

X_FORCE_INLINE XVal x_index_get_i64_key(XVal objv, int64_t idx) {
  if (__builtin_expect(xv_is_ptr(objv), 1)) {
    XObj *o = (XObj *)x_ptr_value(objv);
    int k = (int)X_KIND(o);
    if (k == K_MAP) {
      XMap *m = (XMap *)o;
      if (__builtin_expect(m->int_mode, 1)) {
        bool found = false;
        size_t slot = x_map_find_ii(m, idx, &found);
        if (__builtin_expect(found, 1)) return x_int(m->ivals[slot]);
        x_panic("map has no such key");
      }
    } else if (__builtin_expect(k == K_LIST, 1)) {
      XList *l = (XList *)o;
      if (__builtin_expect((uint64_t)idx < (uint64_t)l->len, 1))
        return l->items[(size_t)idx];
    } else if (__builtin_expect(k == K_ILIST, 1)) {
      XList *l = (XList *)o;
      if (__builtin_expect((uint64_t)idx < (uint64_t)l->len, 1))
        return x_int(((int64_t *)l->items)[(size_t)idx]);
    } else if (k == K_STRING) {
      XStr *s = (XStr *)o;
      if (__builtin_expect(s->ascii && (uint64_t)idx < (uint64_t)s->len, 1))
        return x_char((uint32_t)(uint8_t)s->data[(size_t)idx]);
    }
  }
  return x_index_get(objv, x_int(idx));
}

X_FORCE_INLINE void x_index_set_i64_key(XVal objv, int64_t idx, XVal v) {
  if (__builtin_expect(xv_is_ptr(objv), 1)) {
    XObj *o = (XObj *)x_ptr_value(objv);
    int k = (int)X_KIND(o);
    if (k == K_MAP) {
      XMap *m = (XMap *)o;
      if (__builtin_expect(m->int_mode, 1)) {
        int64_t iv;
        if (__builtin_expect(x_try_int(v, &iv), 1)) {
          x_map_put_ii(m, idx, iv);
          return;
        }
        x_map_convert_to_generic(m);
        x_map_put_generic(m, x_int(idx), v);
        return;
      }
    } else if (__builtin_expect(k == K_LIST, 1)) {
      XList *l = (XList *)o;
      if (__builtin_expect((uint64_t)idx < (uint64_t)l->len, 1)) {
        l->items[(size_t)idx] = v;
        return;
      }
    }
  }
  x_index_set(objv, x_int(idx), v);
}

X_FORCE_INLINE void x_index_set_i64_i64(XVal objv, int64_t idx, int64_t val) {
  if (__builtin_expect(xv_is_ptr(objv), 1)) {
    XObj *o = (XObj *)x_ptr_value(objv);
    int k = (int)X_KIND(o);
    if (k == K_MAP) {
      XMap *m = (XMap *)o;
      if (__builtin_expect(m->int_mode, 1)) {
        x_map_put_ii(m, idx, val);
        return;
      }
    } else if (__builtin_expect(k == K_LIST, 1)) {
      XList *l = (XList *)o;
      if (__builtin_expect((uint64_t)idx < (uint64_t)l->len, 1)) {
        l->items[(size_t)idx] = x_int(val);
        return;
      }
    }
  }
  x_index_set(objv, x_int(idx), x_int(val));
}

/* ------------------------------------------------------------------ */
/* Iteration                                                           */
/* ------------------------------------------------------------------ */

static XVal x_make_iter(XVal src) {
  if (!xv_is_ptr(src)) x_panic("`for` needs a list, map, string, or range");
  src = x_list_genericize(src);
  XObj *o = (XObj *)x_ptr_value(src);
  int k = (int)X_KIND(o);
  if (k != K_LIST && k != K_MAP && k != K_STRING && k != K_RANGE)
    x_panic("`for` needs a list, map, string, or range");
  XIter *it = (XIter *)x_obj_alloc(sizeof(XIter));
  it->h.info = X_INFO(K_ITER, 0);
  it->source = src;
  if (k == K_RANGE) {
    int64_t s = x_require_index(((XRange *)o)->start, "range start must be an integer");
    it->pos = s;
  } else {
    it->pos = 0;
  }
  it->step = 0;
  it->done = false;
  return x_ptr_val(it);
}

static XVal x_iter_step(XVal iter_v, XVal *key, XVal *val) {
  if (!xv_is_ptr(iter_v)) x_panic("internal: bad iterator");
  XObj *io = (XObj *)x_ptr_value(iter_v);
  if (X_KIND(io) != K_ITER) x_panic("internal: bad iterator");
  XIter *it = (XIter *)io;
  if (it->done) return XV_FALSE;
  XVal src = it->source;
  if (xv_is_ptr(src)) {
    XObj *so = (XObj *)x_ptr_value(src);
    if (X_IS_LIST_KIND(X_KIND(so))) { x_list_to_generic((XList *)so); src = it->source; }
  }
  XObj *o = (XObj *)x_ptr_value(src);
  switch (X_KIND(o)) {
    case K_LIST: {
      XList *l = (XList *)o;
      if ((size_t)it->pos >= l->len) return XV_FALSE;
      *key = x_int(it->pos);
      *val = l->items[(size_t)it->pos];
      it->pos++;
      return XV_TRUE;
    }
    case K_MAP: {
      XMap *m = (XMap *)o;
      while ((size_t)it->pos < m->cap) {
        size_t p = (size_t)it->pos;
        it->pos++;
        if (m->used[p]) {
          if (m->int_mode) {
            bool old_suppress = x_gc_suppress;
            x_gc_suppress = true;
            *key = x_int(m->ikeys[p]);
            *val = x_int(m->ivals[p]);
            x_gc_suppress = old_suppress;
          } else {
            *key = m->keys[p];
            *val = m->vals[p];
          }
          return XV_TRUE;
        }
      }
      return XV_FALSE;
    }
    case K_STRING: {
      XStr *s = (XStr *)o;
      if ((size_t)it->pos >= s->len) return XV_FALSE;
      if (s->ascii) {
        *key = x_int(it->step);
        *val = x_char((uint8_t)s->data[(size_t)it->pos]);
        it->pos++;
        it->step++;
        return XV_TRUE;
      }
      size_t adv = 0;
      uint32_t cp = x_utf8_decode_at(s->data, s->len, (size_t)it->pos, &adv);
      *key = x_int(it->step);
      *val = x_char(cp);
      it->pos += (int64_t)(adv ? adv : 1);
      it->step++;
      return XV_TRUE;
    }
    case K_RANGE: {
      XRange *r = (XRange *)o;
      int64_t a = x_require_index(r->start, "range start must be an integer");
      int64_t b = x_require_index(r->stop, "range end must be an integer");
      if (a > b) { it->done = true; return XV_FALSE; }
      bool ok = r->inclusive ? it->pos <= b : it->pos < b;
      if (!ok) { it->done = true; return XV_FALSE; }
      *key = x_int(it->step);
      *val = x_int(it->pos);
      it->step++;
      if (r->inclusive && it->pos == b) {
        it->done = true;
      } else {
        it->pos++;
      }
      return XV_TRUE;
    }
    default:
      return XV_FALSE;
  }
}

/* ------------------------------------------------------------------ */
/* String builders                                                     */
/* ------------------------------------------------------------------ */

static XVal x_new_builder(void) {
  size_t cap = 256;
  char *data = (char *)malloc(cap);
  if (!data) x_panic("out of memory");
  data[0] = '\0';
  XBuilder *b = (XBuilder *)x_obj_alloc(sizeof(XBuilder));
  b->h.info = X_INFO(K_BUILDER, 0);
  b->data = data;
  b->len = 0;
  b->cap = cap;
  x_payload_add(cap);
  return x_ptr_val(b);
}

static XBuilder *x_require_builder(XVal v, const char *where) {
  if (xv_is_ptr(v)) {
    XObj *o = (XObj *)x_ptr_value(v);
    if (X_KIND(o) == K_BUILDER) return (XBuilder *)o;
  }
  x_panic(where);
  return NULL;
}

static void x_builder_reserve(XBuilder *b, size_t extra) {
  size_t need = b->len + extra + 1;
  if (need <= b->cap) return;
  size_t ncap = b->cap ? b->cap : 256;
  while (ncap < need) ncap *= 2;
  char *nd = (char *)realloc(b->data, ncap);
  if (!nd) x_panic("out of memory");
  x_payload_add(ncap - b->cap);
  b->data = nd;
  b->cap = ncap;
}

static int64_t x_int_arg(XVal v, const char *where);

static XVal x_builtin_builder_capacity(XVal b_v) {
  XBuilder *b = x_require_builder(b_v, "_runtime_builder_capacity needs a StringBuilder");
  return x_int((int64_t)b->cap);
}

static XVal x_builtin_builder_reserve(XVal b_v, XVal extra_v) {
  XBuilder *b = x_require_builder(b_v, "_runtime_builder_reserve needs a StringBuilder");
  int64_t extra = x_int_arg(extra_v, "_runtime_builder_reserve extra");
  if (extra < 0) x_panic("StringBuilder.reserve: capacity must not be negative");
  x_builder_reserve(b, (size_t)extra);
  return XV_UNIT;
}

static void x_builder_append_bytes(XBuilder *b, const char *s, size_t n) {
  x_builder_reserve(b, n);
  if (n) memcpy(b->data + b->len, s, n);
  b->len += n;
  b->data[b->len] = '\0';
}

static void x_builder_append_i64(XBuilder *b, int64_t v) {
  char tmp[32];
  int n = snprintf(tmp, sizeof tmp, "%lld", (long long)v);
  if (n > 0) x_builder_append_bytes(b, tmp, (size_t)n);
}

/* ------------------------------------------------------------------ */
/* Formatting and conversion to string                                 */
/* ------------------------------------------------------------------ */

static void x_format_value(XBuf *b, XVal v) {
  int64_t iv;
  double dv;
  if (x_try_int(v, &iv)) {
    char tmp[32];
    int n = snprintf(tmp, sizeof tmp, "%lld", (long long)iv);
    if (n > 0) xbuf_putn(b, tmp, (size_t)n);
    return;
  }
  if (x_try_double(v, &dv)) {
    char tmp[64];
    int n = snprintf(tmp, sizeof tmp, "%.15g", dv);
    if (n > 0) xbuf_putn(b, tmp, (size_t)n);
    return;
  }
  uint16_t tag = x_tag(v);
  if (tag == XV_TAG_CHAR) {
    char tmp[4];
    size_t n = x_utf8_encode(x_char_value(v), tmp);
    xbuf_putn(b, tmp, n);
    return;
  }
  if (tag == XV_TAG_BOOL) { xbuf_puts(b, (v & 1ULL) ? "true" : "false"); return; }
  if (tag == XV_TAG_UNIT) { xbuf_puts(b, "()"); return; }
  if (tag == XV_TAG_NONE) { xbuf_puts(b, "none"); return; }
  if (tag == XV_TAG_PTR) {
    XObj *o = (XObj *)x_ptr_value(v);
    switch (X_KIND(o)) {
      case K_STRING: {
        XStr *s = (XStr *)o;
        xbuf_putn(b, s->data, s->len);
        return;
      }
      case K_ILIST: {
        XList *l = (XList *)o;
        int64_t *items = (int64_t *)l->items;
        xbuf_putc(b, '[');
        for (size_t i = 0; i < l->len; i++) {
          if (i) xbuf_puts(b, ", ");
          char tmp[32];
          int n = snprintf(tmp, sizeof tmp, "%lld", (long long)items[i]);
          if (n > 0) xbuf_putn(b, tmp, (size_t)n);
        }
        xbuf_putc(b, ']');
        return;
      }
      case K_FLIST: {
        XList *l = (XList *)o;
        double *items = (double *)l->items;
        xbuf_putc(b, '[');
        for (size_t i = 0; i < l->len; i++) {
          if (i) xbuf_puts(b, ", ");
          x_format_value(b, x_double(items[i]));
        }
        xbuf_putc(b, ']');
        return;
      }
      case K_CLIST: {
        XList *l = (XList *)o;
        uint32_t *items = (uint32_t *)l->items;
        xbuf_putc(b, '[');
        for (size_t i = 0; i < l->len; i++) {
          if (i) xbuf_puts(b, ", ");
          x_format_value(b, x_char(items[i]));
        }
        xbuf_putc(b, ']');
        return;
      }
      case K_BLIST: {
        XList *l = (XList *)o;
        uint8_t *items = (uint8_t *)l->items;
        xbuf_putc(b, '[');
        for (size_t i = 0; i < l->len; i++) {
          if (i) xbuf_puts(b, ", ");
          x_format_value(b, x_bool(items[i] != 0));
        }
        xbuf_putc(b, ']');
        return;
      }
      case K_LIST: {
        XList *l = (XList *)o;
        xbuf_putc(b, '[');
        for (size_t i = 0; i < l->len; i++) {
          if (i) xbuf_puts(b, ", ");
          x_format_value(b, l->items[i]);
        }
        xbuf_putc(b, ']');
        return;
      }
      case K_MAP: {
        XMap *m = (XMap *)o;
        xbuf_putc(b, '{');
        bool first = true;
        for (size_t i = 0; i < m->cap; i++) {
          if (m->used[i]) {
            if (!first) xbuf_puts(b, ", ");
            first = false;
            if (m->int_mode) {
              char tmp[32];
              int n = snprintf(tmp, sizeof tmp, "%lld", (long long)m->ikeys[i]);
              if (n > 0) xbuf_putn(b, tmp, (size_t)n);
            } else {
              x_format_value(b, m->keys[i]);
            }
            xbuf_puts(b, ": ");
            if (m->int_mode) {
              char tmpv[32];
              int nv = snprintf(tmpv, sizeof tmpv, "%lld", (long long)m->ivals[i]);
              if (nv > 0) xbuf_putn(b, tmpv, (size_t)nv);
            } else {
              x_format_value(b, m->vals[i]);
            }
          }
        }
        xbuf_putc(b, '}');
        return;
      }
      case K_RANGE: {
        XRange *r = (XRange *)o;
        x_format_value(b, r->start);
        xbuf_puts(b, r->inclusive ? " through " : " until ");
        x_format_value(b, r->stop);
        return;
      }
      case K_BUILDER: {
        XBuilder *bb = (XBuilder *)o;
        xbuf_putn(b, bb->data, bb->len);
        return;
      }
      case K_BYTES: {
        XBuilder *bb = (XBuilder *)o;
        xbuf_puts(b, "bytes(");
        x_format_value(b, x_int((int64_t)bb->len));
        xbuf_putc(b, ')');
        return;
      }
      case K_RECORD: case K_CHOICE: {
        uint32_t tid = x_obj_type_id(o);
        if (tid < (uint32_t)x_ntype_descs) {
          const XTypeDesc *d = &x_type_descs[tid];
          if (X_KIND(o) == K_CHOICE) {
            xbuf_puts(b, d->name);
            int vi = (int)X_VARIANT(o);
            if (vi >= 0 && vi < d->nvariants) {
              xbuf_putc(b, '.');
              xbuf_puts(b, d->variants[vi].name);
            }
          } else {
            xbuf_puts(b, d->name);
          }
        } else xbuf_puts(b, "<object>");
        xbuf_putc(b, '(');
        XVal *f = X_FIELDS(o);
        uint32_t nf = x_obj_nfields(o);
        for (uint32_t i = 0; i < nf; i++) {
          if (i) xbuf_puts(b, ", ");
          x_format_value(b, f[i]);
        }
        xbuf_putc(b, ')');
        return;
      }
      case K_TUPLE: {
        xbuf_putc(b, '(');
        XVal *f = X_FIELDS(o);
        uint32_t tnf = x_obj_nfields(o);
        for (uint32_t i = 0; i < tnf; i++) {
          if (i) xbuf_puts(b, ", ");
          x_format_value(b, f[i]);
        }
        xbuf_putc(b, ')');
        return;
      }
      case K_INT64:
        x_format_value(b, x_int(((XInt64 *)o)->value));
        return;
      case K_CLOSURE:
        xbuf_puts(b, "<function>");
        return;
      case K_BOX:
        xbuf_puts(b, "<box>");
        return;
      case K_CHANNEL:
        xbuf_puts(b, "<channel>");
        return;
      case K_TASKGROUP:
        xbuf_puts(b, "<task group>");
        return;
      default:
        xbuf_puts(b, "<object>");
        return;
    }
  }
  xbuf_puts(b, "<value>");
}

static XVal x_to_string_val(XVal v) {
  XStr *s = NULL;
  if (x_try_string(v, &s)) return v;
  XBuf b = {0};
  xbuf_reserve(&b, 16);
  x_format_value(&b, v);
  XVal out = x_make_string(b.data ? b.data : "", b.len);
  free(b.data);
  return out;
}

static void x_unhandled_throw(void) {
  fflush(stdout);
  fprintf(stderr, "X runtime error: unhandled throw: ");
  if (x_throw_active) {
    XVal slot = x_throw_value;
    XFrame fr;
    fr.slots = &slot;
    fr.n = 1;
    fr.prev = x_frames;
    x_frames = &fr;
    XVal text = x_to_string_val(slot);
    XStr *s = NULL;
    if (x_try_string(text, &s) && s) fwrite(s->data, 1, s->len, stderr);
    else fprintf(stderr, "<value>");
    x_frames = fr.prev;
  } else fprintf(stderr, "<none>");
  fprintf(stderr, "\n");
  exit(1);
}

static XVal x_concat_strings(XVal a, XVal b) {
  XStr *sa = x_require_string(a, "string concatenation needs strings");
  XStr *sb = x_require_string(b, "string concatenation needs strings");
  size_t n = sa->len + sb->len;
  if (n + 1 < sa->len) x_panic("string too large");
  char *tmp = (char *)malloc(n + 1);
  if (!tmp) x_panic("out of memory");
  if (sa->len) memcpy(tmp, sa->data, sa->len);
  if (sb->len) memcpy(tmp + sa->len, sb->data, sb->len);
  tmp[n] = '\0';
  return x_make_string_owned(tmp, n, n + 1);
}

/* ------------------------------------------------------------------ */
/* Arithmetic, comparison, logic and bit operations                    */
/* ------------------------------------------------------------------ */

static XVal x_add_slow(XVal a, XVal b) {
  int64_t ia, ib;
  if (x_try_int(a, &ia) && x_try_int(b, &ib)) {
    int64_t r;
    if (__builtin_add_overflow(ia, ib, &r)) x_panic("integer addition overflow");
    return x_int(r);
  }
  double da, db;
  if (x_try_double(a, &da) && x_try_double(b, &db)) return x_double(da + db);
  XStr *sa, *sb;
  if (x_try_string(a, &sa) && x_try_string(b, &sb)) return x_concat_strings(a, b);
  x_panic("`+` needs two integers, two floats, or two strings");
}

static inline XVal x_add(XVal a, XVal b) {
  if (__builtin_expect(xv_is_double(a) && xv_is_double(b), 1))
    return x_double(x_double_value(a) + x_double_value(b));
  if (__builtin_expect(x_tag(a) == XV_TAG_INT && x_tag(b) == XV_TAG_INT, 1)) {
    int64_t ia = x_small_int_value(a), ib = x_small_int_value(b), r;
    if (__builtin_expect(!__builtin_add_overflow(ia, ib, &r) && x_fits_int48(r), 1))
      return XV_TAG_INT_BITS | ((uint64_t)r & XV_PAYLOAD_MASK);
  }
  return x_add_slow(a, b);
}

static XVal x_sub_slow(XVal a, XVal b) {
  int64_t ia, ib;
  if (x_try_int(a, &ia) && x_try_int(b, &ib)) {
    int64_t r;
    if (__builtin_sub_overflow(ia, ib, &r)) x_panic("integer subtraction overflow");
    return x_int(r);
  }
  double da, db;
  if (x_try_double(a, &da) && x_try_double(b, &db)) return x_double(da - db);
  x_panic("`-` needs two integers or two floats");
}

static inline XVal x_sub(XVal a, XVal b) {
  if (__builtin_expect(xv_is_double(a) && xv_is_double(b), 1))
    return x_double(x_double_value(a) - x_double_value(b));
  if (__builtin_expect(x_tag(a) == XV_TAG_INT && x_tag(b) == XV_TAG_INT, 1)) {
    int64_t ia = x_small_int_value(a), ib = x_small_int_value(b), r;
    if (__builtin_expect(!__builtin_sub_overflow(ia, ib, &r) && x_fits_int48(r), 1))
      return XV_TAG_INT_BITS | ((uint64_t)r & XV_PAYLOAD_MASK);
  }
  return x_sub_slow(a, b);
}

static XVal x_mul_slow(XVal a, XVal b) {
  int64_t ia, ib;
  if (x_try_int(a, &ia) && x_try_int(b, &ib)) {
    int64_t r;
    if (__builtin_mul_overflow(ia, ib, &r)) x_panic("integer multiplication overflow");
    return x_int(r);
  }
  double da, db;
  if (x_try_double(a, &da) && x_try_double(b, &db)) return x_double(da * db);
  x_panic("`*` needs two integers or two floats");
}

static inline XVal x_mul(XVal a, XVal b) {
  if (__builtin_expect(xv_is_double(a) && xv_is_double(b), 1))
    return x_double(x_double_value(a) * x_double_value(b));
  if (__builtin_expect(x_tag(a) == XV_TAG_INT && x_tag(b) == XV_TAG_INT, 1)) {
    int64_t ia = x_small_int_value(a), ib = x_small_int_value(b), r;
    if (__builtin_expect(!__builtin_mul_overflow(ia, ib, &r) && x_fits_int48(r), 1))
      return XV_TAG_INT_BITS | ((uint64_t)r & XV_PAYLOAD_MASK);
  }
  return x_mul_slow(a, b);
}

static XVal x_div_slow(XVal a, XVal b) {
  int64_t ia, ib;
  if (x_try_int(a, &ia) && x_try_int(b, &ib)) {
    if (ib == 0) x_panic("division by zero");
    if (ia == INT64_MIN && ib == -1) x_panic("integer division overflow");
    return x_int(ia / ib);
  }
  double da, db;
  if (x_try_double(a, &da) && x_try_double(b, &db)) return x_double(da / db);
  x_panic("`/` needs two integers or two floats");
}

static inline XVal x_div(XVal a, XVal b) {
  if (__builtin_expect(xv_is_double(a) && xv_is_double(b), 1))
    return x_double(x_double_value(a) / x_double_value(b));
  if (__builtin_expect(x_tag(a) == XV_TAG_INT && x_tag(b) == XV_TAG_INT, 1)) {
    int64_t ia = x_small_int_value(a), ib = x_small_int_value(b);
    if (__builtin_expect(ib != 0, 1)) {
      int64_t r = ia / ib;
      if (__builtin_expect(x_fits_int48(r), 1))
        return XV_TAG_INT_BITS | ((uint64_t)r & XV_PAYLOAD_MASK);
    }
  }
  return x_div_slow(a, b);
}

static XVal x_mod_slow(XVal a, XVal b) {
  int64_t ia, ib;
  if (x_try_int(a, &ia) && x_try_int(b, &ib)) {
    if (ib == 0) x_panic("remainder by zero");
    if (ia == INT64_MIN && ib == -1) return x_int(0);
    return x_int(ia % ib);
  }
  x_panic("`%` needs two integers");
}

static inline XVal x_mod(XVal a, XVal b) {
  if (__builtin_expect(x_tag(a) == XV_TAG_INT && x_tag(b) == XV_TAG_INT, 1)) {
    int64_t ia = x_small_int_value(a), ib = x_small_int_value(b);
    if (__builtin_expect(ib != 0, 1)) {
      int64_t r = ia % ib;
      return XV_TAG_INT_BITS | ((uint64_t)r & XV_PAYLOAD_MASK);
    }
  }
  return x_mod_slow(a, b);
}

static XVal x_neg_slow(XVal a) {
  int64_t ia;
  if (x_try_int(a, &ia)) {
    if (ia == INT64_MIN) x_panic("integer negation overflow");
    return x_int(-ia);
  }
  double da;
  if (x_try_double(a, &da)) return x_double(-da);
  x_panic("unary `-` needs a number");
}

static inline XVal x_neg(XVal a) {
  if (__builtin_expect(xv_is_double(a), 1)) return x_double(-x_double_value(a));
  if (__builtin_expect(x_tag(a) == XV_TAG_INT, 1)) {
    int64_t r = -x_small_int_value(a);
    if (__builtin_expect(x_fits_int48(r), 1))
      return XV_TAG_INT_BITS | ((uint64_t)r & XV_PAYLOAD_MASK);
  }
  return x_neg_slow(a);
}

static XVal x_pos_slow(XVal a) {
  int64_t ia;
  if (x_try_int(a, &ia)) return a;
  double da;
  if (x_try_double(a, &da)) return a;
  x_panic("unary `+` needs a number");
}

static inline XVal x_pos(XVal a) {
  if (__builtin_expect(xv_is_double(a) || x_tag(a) == XV_TAG_INT, 1)) return a;
  return x_pos_slow(a);
}

static XVal x_bitnot_slow(XVal a) {
  int64_t ia;
  if (!x_try_int(a, &ia)) x_panic("`~` needs an integer");
  return x_int(~ia);
}

static inline XVal x_bitnot(XVal a) {
  if (__builtin_expect(x_tag(a) == XV_TAG_INT, 1)) {
    int64_t r = ~x_small_int_value(a);
    if (__builtin_expect(x_fits_int48(r), 1))
      return XV_TAG_INT_BITS | ((uint64_t)r & XV_PAYLOAD_MASK);
  }
  return x_bitnot_slow(a);
}

static int64_t x_int_arg(XVal v, const char *where) {
  int64_t i;
  if (!x_try_int(v, &i)) x_panic(where);
  return i;
}

static XVal x_bitand_slow(XVal a, XVal b) {
  return x_int(x_int_arg(a, "`&` needs integers") & x_int_arg(b, "`&` needs integers"));
}
static XVal x_bitor_slow(XVal a, XVal b) {
  return x_int(x_int_arg(a, "`|` needs integers") | x_int_arg(b, "`|` needs integers"));
}
static XVal x_bitxor_slow(XVal a, XVal b) {
  return x_int(x_int_arg(a, "`^` needs integers") ^ x_int_arg(b, "`^` needs integers"));
}
static XVal x_shl_slow(XVal a, XVal b) {
  int64_t ia = x_int_arg(a, "`<<` needs integers");
  int64_t ib = x_int_arg(b, "`<<` needs integers");
  if (ib < 0 || ib >= 64) x_panic("shift amount must be between 0 and 63");
  return x_int((int64_t)((uint64_t)ia << (unsigned)ib));
}
static XVal x_shr_slow(XVal a, XVal b) {
  int64_t ia = x_int_arg(a, "`>>` needs integers");
  int64_t ib = x_int_arg(b, "`>>` needs integers");
  if (ib < 0 || ib >= 64) x_panic("shift amount must be between 0 and 63");
  return x_int(ia >> (unsigned)ib);
}

static inline XVal x_bitand(XVal a, XVal b) {
  if (__builtin_expect(x_tag(a) == XV_TAG_INT && x_tag(b) == XV_TAG_INT, 1))
    return XV_TAG_INT_BITS | ((uint64_t)(x_small_int_value(a) & x_small_int_value(b)) & XV_PAYLOAD_MASK);
  return x_bitand_slow(a, b);
}
static inline XVal x_bitor(XVal a, XVal b) {
  if (__builtin_expect(x_tag(a) == XV_TAG_INT && x_tag(b) == XV_TAG_INT, 1))
    return XV_TAG_INT_BITS | ((uint64_t)(x_small_int_value(a) | x_small_int_value(b)) & XV_PAYLOAD_MASK);
  return x_bitor_slow(a, b);
}
static inline XVal x_bitxor(XVal a, XVal b) {
  if (__builtin_expect(x_tag(a) == XV_TAG_INT && x_tag(b) == XV_TAG_INT, 1))
    return XV_TAG_INT_BITS | ((uint64_t)(x_small_int_value(a) ^ x_small_int_value(b)) & XV_PAYLOAD_MASK);
  return x_bitxor_slow(a, b);
}
static inline XVal x_shl(XVal a, XVal b) {
  if (__builtin_expect(x_tag(a) == XV_TAG_INT && x_tag(b) == XV_TAG_INT, 1)) {
    int64_t ia = x_small_int_value(a), ib = x_small_int_value(b);
    if (__builtin_expect(ib >= 0 && ib < 64, 1)) {
      int64_t r = (int64_t)((uint64_t)ia << (unsigned)ib);
      if (__builtin_expect(x_fits_int48(r), 1))
        return XV_TAG_INT_BITS | ((uint64_t)r & XV_PAYLOAD_MASK);
    }
  }
  return x_shl_slow(a, b);
}
static inline XVal x_shr(XVal a, XVal b) {
  if (__builtin_expect(x_tag(a) == XV_TAG_INT && x_tag(b) == XV_TAG_INT, 1)) {
    int64_t ia = x_small_int_value(a), ib = x_small_int_value(b);
    if (__builtin_expect(ib >= 0 && ib < 64, 1))
      return XV_TAG_INT_BITS | ((uint64_t)(ia >> (unsigned)ib) & XV_PAYLOAD_MASK);
  }
  return x_shr_slow(a, b);
}

static inline XVal x_eq(XVal a, XVal b) {
  if (__builtin_expect(xv_is_double(a) && xv_is_double(b), 1))
    return x_bool(x_double_value(a) == x_double_value(b));
  if (x_tag(a) == XV_TAG_INT && x_tag(b) == XV_TAG_INT)
    return x_bool(x_small_int_value(a) == x_small_int_value(b));
  return x_bool(x_equal_val(a, b));
}
static inline XVal x_ne(XVal a, XVal b) {
  if (__builtin_expect(xv_is_double(a) && xv_is_double(b), 1))
    return x_bool(x_double_value(a) != x_double_value(b));
  if (x_tag(a) == XV_TAG_INT && x_tag(b) == XV_TAG_INT)
    return x_bool(x_small_int_value(a) != x_small_int_value(b));
  return x_bool(!x_equal_val(a, b));
}
static inline XVal x_lt(XVal a, XVal b) {
  if (__builtin_expect(xv_is_double(a) && xv_is_double(b), 1))
    return x_bool(x_double_value(a) < x_double_value(b));
  if (x_tag(a) == XV_TAG_INT && x_tag(b) == XV_TAG_INT)
    return x_bool(x_small_int_value(a) < x_small_int_value(b));
  return x_bool(x_compare_vals(a, b) < 0);
}
static inline XVal x_le(XVal a, XVal b) {
  if (__builtin_expect(xv_is_double(a) && xv_is_double(b), 1))
    return x_bool(x_double_value(a) <= x_double_value(b));
  if (x_tag(a) == XV_TAG_INT && x_tag(b) == XV_TAG_INT)
    return x_bool(x_small_int_value(a) <= x_small_int_value(b));
  return x_bool(x_compare_vals(a, b) <= 0);
}
static inline XVal x_gt(XVal a, XVal b) {
  if (__builtin_expect(xv_is_double(a) && xv_is_double(b), 1))
    return x_bool(x_double_value(a) > x_double_value(b));
  if (x_tag(a) == XV_TAG_INT && x_tag(b) == XV_TAG_INT)
    return x_bool(x_small_int_value(a) > x_small_int_value(b));
  return x_bool(x_compare_vals(a, b) > 0);
}
static inline XVal x_ge(XVal a, XVal b) {
  if (__builtin_expect(xv_is_double(a) && xv_is_double(b), 1))
    return x_bool(x_double_value(a) >= x_double_value(b));
  if (x_tag(a) == XV_TAG_INT && x_tag(b) == XV_TAG_INT)
    return x_bool(x_small_int_value(a) >= x_small_int_value(b));
  return x_bool(x_compare_vals(a, b) >= 0);
}

X_FORCE_INLINE bool x_bool_req(XVal v, const char *where) {
  if (__builtin_expect(x_tag(v) == XV_TAG_BOOL, 1)) return (v & 1ULL) != 0;
  x_panic(where);
}

static inline XVal x_not(XVal a) { return x_bool(!x_bool_req(a, "`not` needs a boolean")); }
static inline XVal x_bool_and(XVal a, XVal b) {
  if (__builtin_expect(x_tag(a) == XV_TAG_BOOL && x_tag(b) == XV_TAG_BOOL, 1))
    return x_bool((a & 1ULL) && (b & 1ULL));
  return x_bool(x_bool_req(a, "`and` needs booleans") && x_bool_req(b, "`and` needs booleans"));
}
static inline XVal x_bool_or(XVal a, XVal b) {
  if (__builtin_expect(x_tag(a) == XV_TAG_BOOL && x_tag(b) == XV_TAG_BOOL, 1))
    return x_bool((a & 1ULL) || (b & 1ULL));
  return x_bool(x_bool_req(a, "`or` needs booleans") || x_bool_req(b, "`or` needs booleans"));
}

/* ------------------------------------------------------------------ */
/* Type tests and conversions                                          */
/* ------------------------------------------------------------------ */

enum {
  XTT_INTEGER = 1, XTT_FLOAT, XTT_BOOLEAN, XTT_CHARACTER, XTT_STRING,
  XTT_UNIT, XTT_NONE, XTT_LIST, XTT_MAP, XTT_RECORD, XTT_CHOICE, XTT_ANY,
  XTT_TUPLE
};

static XVal x_is_type(XVal v, int code, int type_id) {
  switch (code) {
    case XTT_INTEGER: return x_bool(xv_is_int(v));
    case XTT_FLOAT: return x_bool(xv_is_double(v));
    case XTT_BOOLEAN: return x_bool(x_tag(v) == XV_TAG_BOOL);
    case XTT_CHARACTER: return x_bool(x_tag(v) == XV_TAG_CHAR);
    case XTT_STRING: {
      XStr *s;
      return x_bool(x_try_string(v, &s));
    }
    case XTT_UNIT: return x_bool(x_tag(v) == XV_TAG_UNIT);
    case XTT_NONE: return x_bool(x_tag(v) == XV_TAG_NONE);
    case XTT_LIST: return x_bool(xv_is_ptr(v) && X_IS_LIST_KIND(X_KIND((XObj *)x_ptr_value(v))));
    case XTT_MAP: return x_bool(xv_is_ptr(v) && X_KIND((XObj *)x_ptr_value(v)) == K_MAP);
    case XTT_RECORD:
      return x_bool(xv_is_ptr(v) && X_KIND((XObj *)x_ptr_value(v)) == K_RECORD
                    && (int)x_obj_type_id((XObj *)x_ptr_value(v)) == type_id);
    case XTT_CHOICE:
      return x_bool(xv_is_ptr(v) && X_KIND((XObj *)x_ptr_value(v)) == K_CHOICE
                    && (int)x_obj_type_id((XObj *)x_ptr_value(v)) == type_id);
    case XTT_TUPLE:
      return x_bool(xv_is_ptr(v) && X_KIND((XObj *)x_ptr_value(v)) == K_TUPLE);
    case XTT_ANY: return XV_TRUE;
    default: return XV_FALSE;
  }
}

static int64_t x_parse_int64(const char *s, bool *ok) {
  errno = 0;
  char *end = NULL;
  long long v = strtoll(s, &end, 10);
  if (errno != 0 || end == s || *end != '\0') { *ok = false; return 0; }
  *ok = true;
  return (int64_t)v;
}

static XVal x_convert_slow(XVal v, int code, int type_id) {
  switch (code) {
    case XTT_INTEGER: {
      int64_t i;
      if (x_try_int(v, &i)) return v;
      double d;
      if (x_try_double(v, &d)) {
        if (!(d >= -9223372036854775808.0 && d < 9223372036854775808.0))
          x_panic("float cannot be converted to integer: out of range");
        return x_int((int64_t)d);
      }
      if (x_tag(v) == XV_TAG_CHAR) return x_int((int64_t)x_char_value(v));
      XStr *s;
      if (x_try_string(v, &s)) {
        bool ok = false;
        int64_t i2 = x_parse_int64(s->data, &ok);
        if (!ok) x_panic("string cannot be converted to integer");
        return x_int(i2);
      }
      x_panic("value cannot be converted to integer");
      return XV_UNIT;
    }
    case XTT_FLOAT: {
      double d;
      if (x_try_double(v, &d)) return v;
      int64_t i;
      if (x_try_int(v, &i)) return x_double((double)i);
      XStr *s;
      if (x_try_string(v, &s)) {
        errno = 0;
        char *end = NULL;
        double d2 = strtod(s->data, &end);
        if (errno != 0 || end == s->data || *end != '\0')
          x_panic("string cannot be converted to float");
        return x_double(d2);
      }
      x_panic("value cannot be converted to float");
      return XV_UNIT;
    }
    case XTT_STRING:
      return x_to_string_val(v);
    case XTT_CHARACTER: {
      if (x_tag(v) == XV_TAG_CHAR) return v;
      int64_t i;
      if (x_try_int(v, &i)) {
        if (i < 0 || i > 0x10FFFF || (i >= 0xD800 && i <= 0xDFFF))
          x_panic("integer is not a valid character code");
        return x_char((uint32_t)i);
      }
      XStr *s;
      if (x_try_string(v, &s)) {
        if (s->len == 0) x_panic("empty string cannot be converted to character");
        size_t adv = 0;
        uint32_t cp = x_utf8_decode_at(s->data, s->len, 0, &adv);
        return x_char(cp);
      }
      x_panic("value cannot be converted to character");
      return XV_UNIT;
    }
    case XTT_BOOLEAN:
      if (x_tag(v) == XV_TAG_BOOL) return v;
      x_panic("value cannot be converted to boolean");
      return XV_UNIT;
    case XTT_UNIT:
      if (x_tag(v) == XV_TAG_UNIT) return v;
      x_panic("value cannot be converted to unit");
      return XV_UNIT;
    case XTT_NONE:
      if (x_tag(v) == XV_TAG_NONE) return v;
      x_panic("value cannot be converted to none");
      return XV_UNIT;
    case XTT_LIST:
      if (xv_is_ptr(v) && X_IS_LIST_KIND(X_KIND((XObj *)x_ptr_value(v)))) return v;
      x_panic("value cannot be converted to a list");
      return XV_UNIT;
    case XTT_MAP:
      if (xv_is_ptr(v) && X_KIND((XObj *)x_ptr_value(v)) == K_MAP) return v;
      x_panic("value cannot be converted to a map");
      return XV_UNIT;
    case XTT_RECORD:
      if (xv_is_ptr(v) && X_KIND((XObj *)x_ptr_value(v)) == K_RECORD
          && (int)x_obj_type_id((XObj *)x_ptr_value(v)) == type_id) return v;
      x_panic("value cannot be converted to the expected record type");
      return XV_UNIT;
    case XTT_CHOICE:
      if (xv_is_ptr(v) && X_KIND((XObj *)x_ptr_value(v)) == K_CHOICE
          && (int)x_obj_type_id((XObj *)x_ptr_value(v)) == type_id) return v;
      x_panic("value cannot be converted to the expected choice type");
      return XV_UNIT;
    case XTT_TUPLE:
      if (xv_is_ptr(v) && X_KIND((XObj *)x_ptr_value(v)) == K_TUPLE) return v;
      x_panic("value cannot be converted to a tuple");
      return XV_UNIT;
    case XTT_ANY:
      return v;
    default:
      x_panic("conversion to this target type is not supported");
      return XV_UNIT;
  }
}

static inline XVal x_convert(XVal v, int code, int type_id) {
  if (code == XTT_FLOAT) {
    if (__builtin_expect(xv_is_double(v), 1)) return v;
    if (__builtin_expect(x_tag(v) == XV_TAG_INT, 1))
      return x_double((double)x_small_int_value(v));
    return x_convert_slow(v, code, type_id);
  }
  if (code == XTT_INTEGER) {
    if (__builtin_expect(x_tag(v) == XV_TAG_INT, 1)) return v;
    if (xv_is_double(v)) {
      double d = x_double_value(v);
      if (__builtin_expect(d >= -9223372036854775808.0 && d < 9223372036854775808.0, 1)) {
        int64_t i = (int64_t)d;
        if (x_fits_int48(i))
          return XV_TAG_INT_BITS | ((uint64_t)i & XV_PAYLOAD_MASK);
      }
    }
    return x_convert_slow(v, code, type_id);
  }
  if (code == XTT_STRING) {
    XStr *s;
    if (x_try_string(v, &s)) return v;
    return x_to_string_val(v);
  }
  if (code == XTT_CHARACTER) {
    if (x_tag(v) == XV_TAG_CHAR) return v;
    return x_convert_slow(v, code, type_id);
  }
  if (code == XTT_BOOLEAN) {
    if (x_tag(v) == XV_TAG_BOOL) return v;
    x_panic("value cannot be converted to boolean");
  }
  return x_convert_slow(v, code, type_id);
}

/* ------------------------------------------------------------------ */
/* Built-in functions and methods                                      */
/* ------------------------------------------------------------------ */

static XVal x_builtin_print(int n, const XVal *args) {
  if (n == 1) {
    XStr *s = NULL;
    if (x_try_string(args[0], &s)) {
      if (s->len) fwrite(s->data, 1, s->len, stdout);
      fputc('\n', stdout);
      return XV_UNIT;
    }
    if (xv_is_ptr(args[0])) {
      XObj *o = (XObj *)x_ptr_value(args[0]);
      if (X_KIND(o) == K_BUILDER) {
        XBuilder *bb = (XBuilder *)o;
        if (bb->len) fwrite(bb->data, 1, bb->len, stdout);
        fputc('\n', stdout);
        return XV_UNIT;
      }
    }
  }
  XBuf b = {0};
  for (int i = 0; i < n; i++) {
    if (i > 0) xbuf_putc(&b, ' ');
    x_format_value(&b, args[i]);
  }
  if (b.len) fwrite(b.data, 1, b.len, stdout);
  fputc('\n', stdout);
  free(b.data);
  return XV_UNIT;
}

static XVal x_builtin_write_string(XVal v) {
  if (xv_is_ptr(v)) {
    XObj *o = (XObj *)x_ptr_value(v);
    if (X_KIND(o) == K_BUILDER) {
      XBuilder *bb = (XBuilder *)o;
      if (bb->len) fwrite(bb->data, 1, bb->len, stdout);
      return XV_UNIT;
    }
  }
  XStr *s = x_require_string(v, "write_string needs a string");
  if (s->len) fwrite(s->data, 1, s->len, stdout);
  return XV_UNIT;
}

static double x_clock_seconds(void) {
#ifdef _WIN32
  static LARGE_INTEGER freq;
  static int init = 0;
  if (!init) { QueryPerformanceFrequency(&freq); init = 1; }
  LARGE_INTEGER now;
  QueryPerformanceCounter(&now);
  return (double)now.QuadPart / (double)freq.QuadPart;
#else
  struct timespec ts;
  clock_gettime(CLOCK_MONOTONIC, &ts);
  return (double)ts.tv_sec + (double)ts.tv_nsec / 1e9;
#endif
}

static XVal x_builtin_clock_seconds(void) { return x_double(x_clock_seconds()); }

static XVal x_builtin_format_fixed(XVal v, XVal digits_v) {
  double d;
  if (!x_try_double(v, &d)) {
    int64_t iv;
    if (x_try_int(v, &iv)) d = (double)iv;
    else x_panic("format_fixed needs a number");
  }
  int64_t digits = x_int_arg(digits_v, "format_fixed needs an integer digit count");
  if (digits < 0) digits = 0;
  if (digits > 1000) digits = 1000;
  int need = snprintf(NULL, 0, "%.*f", (int)digits, d);
  if (need < 0) need = 0;
  char *tmp = (char *)malloc((size_t)need + 1);
  if (!tmp) x_panic("out of memory");
  int n = snprintf(tmp, (size_t)need + 1, "%.*f", (int)digits, d);
  if (n < 0) n = 0;
  if (n > need) n = need;
  XVal out = x_make_string(tmp, (size_t)n);
  free(tmp);
  return out;
}

static XVal x_builtin_sqrt(XVal v) {
  double d;
  if (!x_try_double(v, &d)) x_panic("sqrt needs a float");
  return x_double(sqrt(d));
}

static XVal x_builtin_abs(XVal v) {
  int64_t i;
  if (x_try_int(v, &i)) {
    if (i == INT64_MIN) x_panic("abs overflow");
    return x_int(i < 0 ? -i : i);
  }
  double d;
  if (x_try_double(v, &d)) return x_double(fabs(d));
  x_panic("abs needs a number");
  return XV_UNIT;
}

static XVal x_builtin_parse_integer(XVal v) {
  XStr *s = x_require_string(v, "parse_integer needs a string");
  bool ok = false;
  int64_t i = x_parse_int64(s->data, &ok);
  if (!ok) x_panic("parse_integer: not a valid integer");
  return x_int(i);
}

static XVal x_builtin_length(XVal v) {
  if (!xv_is_ptr(v)) x_panic("length needs a list, map, string, or builder");
  XObj *o = (XObj *)x_ptr_value(v);
  switch (X_KIND(o)) {
    case K_LIST: case K_ILIST: case K_FLIST: case K_CLIST: case K_BLIST:
      return x_int((int64_t)((XList *)o)->len);
    case K_MAP: return x_int((int64_t)((XMap *)o)->len);
    case K_STRING: return x_int((int64_t)(((XStr *)o)->ascii ? ((XStr *)o)->len : x_utf8_len(((XStr *)o)->data, ((XStr *)o)->len)));
    case K_BUILDER: return x_int((int64_t)((XBuilder *)o)->len);
    case K_BYTES: return x_int((int64_t)((XBuilder *)o)->len);
    default: x_panic("length needs a list, map, string, or builder");
  }
  return XV_UNIT;
}

static int x_argc = 0;
static char **x_argv = NULL;

static void x_set_args(int argc, char **argv) {
  x_argc = argc;
  x_argv = argv;
  setvbuf(stdout, NULL, _IOFBF, 1u << 20);
}

static XVal x_builtin_argument_integer(XVal idx_v, XVal fallback) {
  int64_t idx = x_int_arg(idx_v, "argument_integer needs an integer index");
  if (idx >= 0 && idx < x_argc) {
    bool ok = false;
    int64_t v = x_parse_int64(x_argv[idx], &ok);
    if (ok) return x_int(v);
  }
  return fallback;
}

static XVal x_builtin_argument_string(XVal idx_v, XVal fallback) {
  int64_t idx = x_int_arg(idx_v, "argument_string needs an integer index");
  if (idx >= 0 && idx < x_argc) return x_make_string(x_argv[idx], strlen(x_argv[idx]));
  return fallback;
}

static XVal x_builtin_read_stdin_all(void) {
  size_t hint = 0;
  bool is_regular = false;
#ifdef _WIN32
  struct _stat64 st;
  if (_fstat64(_fileno(stdin), &st) == 0 && (st.st_mode & _S_IFREG)) {
    is_regular = true;
    if (st.st_size > 0) hint = (size_t)st.st_size;
  }
#else
  struct stat st;
  if (fstat(fileno(stdin), &st) == 0 && S_ISREG(st.st_mode)) {
    is_regular = true;
    if (st.st_size > 0) hint = (size_t)st.st_size;
  }
#endif
  size_t cap = is_regular ? hint + 1 : 65536;
  if (cap < 16) cap = 16;
  size_t len = 0;
  char *buf = (char *)malloc(cap);
  if (!buf) x_panic("out of memory");
  for (;;) {
    if (is_regular && len >= hint) break;
    if (len + 1 >= cap) {
      size_t ncap = cap < 65536 ? 65536 : cap * 2;
      char *nb = (char *)realloc(buf, ncap);
      if (!nb) { free(buf); x_panic("out of memory"); }
      buf = nb;
      cap = ncap;
    }
    size_t want = cap - len - 1;
    if (is_regular && want > hint - len) want = hint - len;
    size_t got = fread(buf + len, 1, want, stdin);
    len += got;
    if (got == 0) break;
    if (got < want) break;
  }
  if (cap != len + 1) {
    char *nb = (char *)realloc(buf, len + 1);
    if (nb) { buf = nb; cap = len + 1; }
  }
  return x_make_string_owned(buf, len, cap);
}

static XVal x_builtin_pad_left(XVal text_v, XVal width_v, XVal pad_v) {
  XStr *text = x_require_string(text_v, "strings.pad_left needs a string");
  XStr *pad = x_require_string(pad_v, "strings.pad_left needs a string pad");
  int64_t width = x_int_arg(width_v, "strings.pad_left needs an integer width");
  size_t tlen = x_utf8_len(text->data, text->len);
  if (width <= (int64_t)tlen || pad->len == 0) return text_v;
  size_t need = (size_t)width;
  XBuf b = {0};
  size_t padlen = x_utf8_len(pad->data, pad->len);
  size_t missing = need - tlen;
  size_t full = missing / (padlen ? padlen : 1);
  for (size_t i = 0; i < full; i++) xbuf_putn(&b, pad->data, pad->len);
  if (padlen) {
    size_t rem = missing % padlen;
    if (rem) {
      size_t off = x_utf8_offset(pad->data, pad->len, rem);
      xbuf_putn(&b, pad->data, off);
    }
  }
  xbuf_putn(&b, text->data, text->len);
  XVal out = x_make_string(b.data ? b.data : "", b.len);
  free(b.data);
  return out;
}

static XVal x_builtin_join(XVal list_v, XVal sep_v) {
  XList *l = x_require_list(list_v, "strings.join needs a list");
  x_list_to_generic(l);
  XStr *sep = x_require_string(sep_v, "strings.join needs a string separator");
  XBuf b = {0};
  for (size_t i = 0; i < l->len; i++) {
    if (i) xbuf_putn(&b, sep->data, sep->len);
    XStr *s = NULL;
    if (x_try_string(l->items[i], &s)) xbuf_putn(&b, s->data, s->len);
    else x_format_value(&b, l->items[i]);
  }
  XVal out = x_make_string(b.data ? b.data : "", b.len);
  free(b.data);
  return out;
}

static XVal x_builtin_exit(XVal code_v) {
  int64_t code = x_int_arg(code_v, "exit_program needs an integer status");
  fflush(stdout);
  exit((int)code);
  return XV_UNIT;
}

/* ------------------------------------------------------------------ */
/* Mutable byte sequences (Bytes)                                      */
/* ------------------------------------------------------------------ */

static int64_t x_bytes_capacity_arg(XVal v, const char *where) {
  int64_t cap = x_int_arg(v, where);
  if (cap < 0 || cap > 1073741824LL) x_panic("byte capacity must be between 0 and 1073741824");
  return cap;
}

static XBuilder *x_bytes_alloc(size_t len, size_t cap) {
  if (cap < len + 1) cap = len + 1;
  if (cap < 16) cap = 16;
  char *data = (char *)malloc(cap);
  if (!data) x_panic("out of memory");
  XBuilder *b = (XBuilder *)x_obj_alloc(sizeof(XBuilder));
  b->h.info = X_INFO(K_BYTES, 0);
  b->data = data;
  b->len = len;
  b->cap = cap;
  data[len] = '\0';
  x_payload_add(cap);
  return b;
}

static XBuilder *x_require_bytes(XVal v, const char *where) {
  if (xv_is_ptr(v)) {
    XObj *o = (XObj *)x_ptr_value(v);
    if (X_KIND(o) == K_BYTES) return (XBuilder *)o;
  }
  x_panic(where);
  return NULL;
}

static bool x_bytes_utf8_valid(const char *s, size_t len) {
  const unsigned char *u = (const unsigned char *)s;
  size_t i = 0;
  while (i < len) {
    unsigned char b0 = u[i];
    if (b0 < 0x80u) { i += 1; }
    else if (b0 >= 0xC2u && b0 <= 0xDFu) {
      if (i + 1 >= len || (u[i + 1] & 0xC0u) != 0x80u) return false;
      i += 2;
    } else if (b0 == 0xE0u) {
      if (i + 2 >= len || u[i + 1] < 0xA0u || u[i + 1] > 0xBFu
          || (u[i + 2] & 0xC0u) != 0x80u) return false;
      i += 3;
    } else if ((b0 >= 0xE1u && b0 <= 0xECu) || (b0 >= 0xEEu && b0 <= 0xEFu)) {
      if (i + 2 >= len || (u[i + 1] & 0xC0u) != 0x80u
          || (u[i + 2] & 0xC0u) != 0x80u) return false;
      i += 3;
    } else if (b0 == 0xEDu) {
      if (i + 2 >= len || u[i + 1] < 0x80u || u[i + 1] > 0x9Fu
          || (u[i + 2] & 0xC0u) != 0x80u) return false;
      i += 3;
    } else if (b0 == 0xF0u) {
      if (i + 3 >= len || u[i + 1] < 0x90u || u[i + 1] > 0xBFu
          || (u[i + 2] & 0xC0u) != 0x80u || (u[i + 3] & 0xC0u) != 0x80u) return false;
      i += 4;
    } else if (b0 >= 0xF1u && b0 <= 0xF3u) {
      if (i + 3 >= len || (u[i + 1] & 0xC0u) != 0x80u
          || (u[i + 2] & 0xC0u) != 0x80u || (u[i + 3] & 0xC0u) != 0x80u) return false;
      i += 4;
    } else if (b0 == 0xF4u) {
      if (i + 3 >= len || u[i + 1] < 0x80u || u[i + 1] > 0x8Fu
          || (u[i + 2] & 0xC0u) != 0x80u || (u[i + 3] & 0xC0u) != 0x80u) return false;
      i += 4;
    } else {
      return false;
    }
  }
  return true;
}

static XVal x_builtin_bytes_new(XVal cap_v) {
  int64_t cap = x_bytes_capacity_arg(cap_v, "_runtime_bytes_new needs a capacity");
  return x_ptr_val(x_bytes_alloc(0, (size_t)cap));
}

static XVal x_builtin_bytes_from_string(XVal text_v) {
  XStr *s = x_require_string(text_v, "_runtime_bytes_from_string needs a string");
  XBuilder *b = x_bytes_alloc(s->len, s->len + 1);
  if (s->len) memcpy(b->data, s->data, s->len);
  b->data[b->len] = '\0';
  return x_ptr_val(b);
}

static XVal x_builtin_bytes_to_string(XVal bytes_v) {
  XBuilder *b = x_require_bytes(bytes_v, "_runtime_bytes_to_string needs Bytes");
  if (!x_bytes_utf8_valid(b->data, b->len)) return XV_NONE;
  return x_make_string(b->data, b->len);
}

static XVal x_builtin_bytes_length(XVal bytes_v) {
  XBuilder *b = x_require_bytes(bytes_v, "bytes.length needs Bytes");
  return x_int((int64_t)b->len);
}

static XVal x_builtin_bytes_copy(XVal bytes_v) {
  XBuilder *b = x_require_bytes(bytes_v, "bytes.copy needs Bytes");
  XBuilder *out = x_bytes_alloc(b->len, b->len + 1);
  if (b->len) memcpy(out->data, b->data, b->len);
  out->data[out->len] = '\0';
  return x_ptr_val(out);
}

static XVal x_builtin_bytes_get(XVal bytes_v, XVal index_v) {
  XBuilder *b = x_require_bytes(bytes_v, "bytes.get needs Bytes");
  int64_t index = x_int_arg(index_v, "byte index must be an integer");
  if (index < 0 || (uint64_t)index >= (uint64_t)b->len) x_panic("byte index is out of range");
  return x_int((int64_t)(unsigned char)b->data[(size_t)index]);
}

static XVal x_builtin_bytes_set(XVal bytes_v, XVal index_v, XVal value_v) {
  XBuilder *b = x_require_bytes(bytes_v, "bytes.set needs Bytes");
  int64_t index = x_int_arg(index_v, "byte index must be an integer");
  int64_t value = x_int_arg(value_v, "byte value must be an integer");
  if (index < 0 || (uint64_t)index >= (uint64_t)b->len) x_panic("byte index is out of range");
  if (value < 0 || value > 255) x_panic("byte value must be between 0 and 255");
  b->data[(size_t)index] = (char)(unsigned char)value;
  return XV_UNIT;
}

static XVal x_builtin_bytes_append_byte(XVal bytes_v, XVal value_v) {
  XBuilder *b = x_require_bytes(bytes_v, "bytes.append needs Bytes");
  int64_t value = x_int_arg(value_v, "byte value must be an integer");
  if (value < 0 || value > 255) x_panic("byte value must be between 0 and 255");
  char c = (char)(unsigned char)value;
  x_builder_append_bytes(b, &c, 1);
  return XV_UNIT;
}

static XVal x_builtin_bytes_append_bytes(XVal bytes_v, XVal other_v) {
  XBuilder *b = x_require_bytes(bytes_v, "bytes.append_bytes needs Bytes");
  XBuilder *other = x_require_bytes(other_v, "bytes.append_bytes needs Bytes");
  if (b == other) {
    size_t n = b->len;
    x_builder_reserve(b, n);
    if (n) memcpy(b->data + b->len, b->data, n);
    b->len += n;
    b->data[b->len] = '\0';
  } else {
    x_builder_append_bytes(b, other->data, other->len);
  }
  return XV_UNIT;
}

static XVal x_builtin_bytes_append_string(XVal bytes_v, XVal text_v) {
  XBuilder *b = x_require_bytes(bytes_v, "bytes.append_string needs Bytes");
  XStr *s = x_require_string(text_v, "bytes.append_string needs a string");
  x_builder_append_bytes(b, s->data, s->len);
  return XV_UNIT;
}

static XVal x_builtin_bytes_clear(XVal bytes_v) {
  XBuilder *b = x_require_bytes(bytes_v, "bytes.clear needs Bytes");
  b->len = 0;
  if (b->data) b->data[0] = '\0';
  return XV_UNIT;
}

static XVal x_builtin_bytes_slice(XVal bytes_v, XVal start_v, XVal stop_v) {
  XBuilder *b = x_require_bytes(bytes_v, "bytes.slice needs Bytes");
  int64_t start = x_int_arg(start_v, "slice start must be an integer");
  int64_t stop = x_int_arg(stop_v, "slice end must be an integer");
  if (start < 0 || stop < start || (uint64_t)stop > (uint64_t)b->len)
    x_panic("byte slice bounds are out of range");
  size_t n = (size_t)(stop - start);
  XBuilder *out = x_bytes_alloc(n, n + 1);
  if (n) memcpy(out->data, b->data + (size_t)start, n);
  out->data[out->len] = '\0';
  return x_ptr_val(out);
}

static XVal x_builtin_fail(XVal msg_v) {
  XStr *s = x_require_string(msg_v, "runtime failure needs a string message");
  fflush(stdout);
  fprintf(stderr, "X runtime error: %.*s\n", (int)s->len, s->data);
  exit(1);
  return XV_UNIT;
}

static double x_math_arg(XVal v, const char *where) {
  double d;
  if (!x_try_double(v, &d)) x_panic(where);
  return d;
}

#define X_MATH_UNARY(name, fn, text) \
  static XVal x_builtin_math_##name(XVal v) { \
    double x = x_math_arg(v, text " needs a float"); \
    return x_double(fn(x)); \
  }

X_MATH_UNARY(floor, floor, "_runtime_math_floor")
X_MATH_UNARY(ceil, ceil, "_runtime_math_ceil")
X_MATH_UNARY(round, round, "_runtime_math_round")
X_MATH_UNARY(trunc, trunc, "_runtime_math_trunc")
X_MATH_UNARY(exp, exp, "_runtime_math_exp")
X_MATH_UNARY(log, log, "_runtime_math_log")
X_MATH_UNARY(log10, log10, "_runtime_math_log10")
X_MATH_UNARY(sin, sin, "_runtime_math_sin")
X_MATH_UNARY(cos, cos, "_runtime_math_cos")
X_MATH_UNARY(tan, tan, "_runtime_math_tan")
X_MATH_UNARY(asin, asin, "_runtime_math_asin")
X_MATH_UNARY(acos, acos, "_runtime_math_acos")
X_MATH_UNARY(atan, atan, "_runtime_math_atan")

#undef X_MATH_UNARY


/* Extended C23 math helpers: thin wrappers over the platform libm and
   self-contained C23 fallbacks where the underlying libm lacks a symbol. */
#define X_MATH1(name, expr) \
  static XVal x_builtin_math_##name(XVal v) { \
    double x = x_math_arg(v, "_runtime_math_" #name " needs a float"); \
    return x_double(expr); \
  }
X_MATH1(acosh, acosh(x))
X_MATH1(asinh, asinh(x))
X_MATH1(atanh, atanh(x))
X_MATH1(cbrt, cbrt(x))
X_MATH1(cosh, cosh(x))
X_MATH1(erf, erf(x))
X_MATH1(erfc, erfc(x))
X_MATH1(exp2, exp2(x))
X_MATH1(expm1, expm1(x))
X_MATH1(lgamma, lgamma(x))
X_MATH1(log1p, log1p(x))
X_MATH1(log2, log2(x))
X_MATH1(logb, logb(x))
X_MATH1(nearbyint, nearbyint(x))
X_MATH1(rint, rint(x))
X_MATH1(sinh, sinh(x))
X_MATH1(tanh, tanh(x))
X_MATH1(tgamma, tgamma(x))
X_MATH1(sinpi, sin(3.14159265358979323846264338327950288 * x))
X_MATH1(cospi, cos(3.14159265358979323846264338327950288 * x))
X_MATH1(tanpi, tan(3.14159265358979323846264338327950288 * x))
X_MATH1(asinpi, asin(x) / 3.14159265358979323846264338327950288)
X_MATH1(acospi, acos(x) / 3.14159265358979323846264338327950288)
X_MATH1(atanpi, atan(x) / 3.14159265358979323846264338327950288)
X_MATH1(exp10, pow(10.0, x))
X_MATH1(exp10m1, expm1(x * log(10.0)))
X_MATH1(exp2m1, expm1(x * log(2.0)))
X_MATH1(log10p1, log1p(x) / log(10.0))
X_MATH1(log2p1, log1p(x) / log(2.0))
X_MATH1(logp1, log1p(x))
X_MATH1(roundeven, nearbyint(x))
X_MATH1(rsqrt, 1.0 / sqrt(x))
X_MATH1(canonicalize, x)
static XVal x_builtin_math_ilogb(XVal v) { return x_int((int64_t)ilogb(x_math_arg(v, "_runtime_math_ilogb"))); }
static XVal x_builtin_math_llogb(XVal v) { return x_int((int64_t)ilogb(x_math_arg(v, "_runtime_math_llogb"))); }
static XVal x_builtin_math_lrint(XVal v) { return x_int((int64_t)llrint(x_math_arg(v, "_runtime_math_lrint"))); }
static XVal x_builtin_math_llrint(XVal v) { return x_int((int64_t)llrint(x_math_arg(v, "_runtime_math_llrint"))); }
static XVal x_builtin_math_lround(XVal v) { return x_int((int64_t)llround(x_math_arg(v, "_runtime_math_lround"))); }
static XVal x_builtin_math_llround(XVal v) { return x_int((int64_t)llround(x_math_arg(v, "_runtime_math_llround"))); }
static XVal x_builtin_math_fpclassify(XVal v) { return x_int((int64_t)fpclassify(x_math_arg(v, "_runtime_math_fpclassify"))); }
static XVal x_builtin_math_signbit(XVal v) { return x_bool(signbit(x_math_arg(v, "_runtime_math_signbit")) != 0); }
#undef X_MATH1

static XVal x_builtin_math_nan(void) { return x_double(NAN); }
static XVal x_builtin_math_inf(XVal sign_v) {
  int64_t sign = x_int_arg(sign_v, "_runtime_math_inf needs an integer");
  return x_double(sign >= 0 ? INFINITY : -INFINITY);
}
static XVal x_builtin_math_copysign(XVal a_v, XVal b_v) {
  double a = x_math_arg(a_v, "_runtime_math_copysign needs floats");
  double b = x_math_arg(b_v, "_runtime_math_copysign needs floats");
  return x_double(copysign(a, b));
}
static XVal x_builtin_math_fmod(XVal a_v, XVal b_v) {
  return x_double(fmod(x_math_arg(a_v, "_runtime_math_fmod"), x_math_arg(b_v, "_runtime_math_fmod")));
}
static XVal x_builtin_math_remainder(XVal a_v, XVal b_v) {
  return x_double(remainder(x_math_arg(a_v, "_runtime_math_remainder"), x_math_arg(b_v, "_runtime_math_remainder")));
}
static XVal x_builtin_math_nextafter(XVal a_v, XVal b_v) {
  return x_double(nextafter(x_math_arg(a_v, "_runtime_math_nextafter"), x_math_arg(b_v, "_runtime_math_nextafter")));
}
static XVal x_builtin_math_nexttoward(XVal a_v, XVal b_v) {
  return x_double(nextafter(x_math_arg(a_v, "_runtime_math_nexttoward"), x_math_arg(b_v, "_runtime_math_nexttoward")));
}
static XVal x_builtin_math_fdim(XVal a_v, XVal b_v) {
  return x_double(fdim(x_math_arg(a_v, "_runtime_math_fdim"), x_math_arg(b_v, "_runtime_math_fdim")));
}
static XVal x_builtin_math_powr(XVal a_v, XVal b_v) {
  double a = x_math_arg(a_v, "_runtime_math_powr"), b = x_math_arg(b_v, "_runtime_math_powr");
  return x_double(a < 0.0 ? NAN : pow(a, b));
}
static XVal x_builtin_math_atan2pi(XVal y_v, XVal x_v) {
  double y = x_math_arg(y_v, "_runtime_math_atan2pi"), x = x_math_arg(x_v, "_runtime_math_atan2pi");
  return x_double(atan2(y, x) / 3.14159265358979323846264338327950288);
}
static XVal x_builtin_math_ldexp(XVal x_v, XVal n_v) {
  double x = x_math_arg(x_v, "_runtime_math_ldexp");
  int64_t n = x_int_arg(n_v, "_runtime_math_ldexp needs an integer exponent");
  return x_double(ldexp(x, (int)n));
}
static XVal x_builtin_math_rootn(XVal x_v, XVal n_v) {
  double x = x_math_arg(x_v, "_runtime_math_rootn");
  int64_t n = x_int_arg(n_v, "_runtime_math_rootn needs an integer exponent");
  if (n == 0) return x_double(NAN);
  double inv = 1.0 / (double)n;
  if (x < 0.0) {
    if ((n & 1) == 0) return x_double(NAN);
    return x_double(-pow(-x, inv));
  }
  return x_double(pow(x, inv));
}
static XVal x_builtin_math_pown(XVal x_v, XVal n_v) {
  double x = x_math_arg(x_v, "_runtime_math_pown");
  int64_t n = x_int_arg(n_v, "_runtime_math_pown needs an integer exponent");
  return x_double(pow(x, (double)n));
}
static XVal x_builtin_math_compoundn(XVal x_v, XVal n_v) {
  double x = x_math_arg(x_v, "_runtime_math_compoundn");
  int64_t n = x_int_arg(n_v, "_runtime_math_compoundn needs an integer exponent");
  return x_double(pow(1.0 + x, (double)n));
}
static XVal x_builtin_math_fma(XVal a_v, XVal b_v, XVal c_v) {
  return x_double(fma(x_math_arg(a_v, "_runtime_math_fma"), x_math_arg(b_v, "_runtime_math_fma"), x_math_arg(c_v, "_runtime_math_fma")));
}
static XVal x_builtin_math_frexp_frac(XVal v) {
  int e; double m = frexp(x_math_arg(v, "_runtime_math_frexp_frac"), &e);
  return x_double(m);
}
static XVal x_builtin_math_frexp_exp(XVal v) {
  int e; (void)frexp(x_math_arg(v, "_runtime_math_frexp_exp"), &e);
  return x_int(e);
}
static XVal x_builtin_math_modf_frac(XVal v) {
  double ip; double fp = modf(x_math_arg(v, "_runtime_math_modf_frac"), &ip);
  return x_double(fp);
}
static XVal x_builtin_math_modf_int(XVal v) {
  double ip; (void)modf(x_math_arg(v, "_runtime_math_modf_int"), &ip);
  return x_double(ip);
}
static XVal x_builtin_math_remquo_rem(XVal a_v, XVal b_v) {
  int q; double r = remquo(x_math_arg(a_v, "_runtime_math_remquo_rem"), x_math_arg(b_v, "_runtime_math_remquo_rem"), &q);
  return x_double(r);
}
static XVal x_builtin_math_remquo_quo(XVal a_v, XVal b_v) {
  int q; (void)remquo(x_math_arg(a_v, "_runtime_math_remquo_quo"), x_math_arg(b_v, "_runtime_math_remquo_quo"), &q);
  return x_int((int64_t)q);
}
static XVal x_builtin_math_nextup(XVal v) {
  return x_double(nextafter(x_math_arg(v, "_runtime_math_nextup"), INFINITY));
}
static XVal x_builtin_math_nextdown(XVal v) {
  return x_double(nextafter(x_math_arg(v, "_runtime_math_nextdown"), -INFINITY));
}


static XVal x_builtin_math_is_normal(XVal v) {
  return x_bool(isnormal(x_math_arg(v, "_runtime_math_is_normal")));
}
static XVal x_builtin_math_is_signaling(XVal v) {
  double d = x_math_arg(v, "_runtime_math_is_signaling");
  uint64_t bits;
  memcpy(&bits, &d, sizeof(bits));
  /* signaling NaN: exponent all ones, quiet bit 0, mantissa non-zero */
  int exp_all = ((bits >> 52) & 0x7FF) == 0x7FF;
  int quiet = (int)((bits >> 51) & 1);
  int frac = (bits & 0x000FFFFFFFFFFFFFULL) != 0;
  return x_bool(exp_all && !quiet && frac);
}
static XVal x_builtin_math_maximum(XVal a_v, XVal b_v) {
  double a = x_math_arg(a_v, "_runtime_math_maximum"), b = x_math_arg(b_v, "_runtime_math_maximum");
  if (isnan(a) || isnan(b)) return x_double(NAN);
  return x_double(fmax(a, b));
}
static XVal x_builtin_math_minimum(XVal a_v, XVal b_v) {
  double a = x_math_arg(a_v, "_runtime_math_minimum"), b = x_math_arg(b_v, "_runtime_math_minimum");
  if (isnan(a) || isnan(b)) return x_double(NAN);
  return x_double(fmin(a, b));
}
static XVal x_builtin_math_maximum_mag(XVal a_v, XVal b_v) {
  double a = x_math_arg(a_v, "_runtime_math_maximum_mag"), b = x_math_arg(b_v, "_runtime_math_maximum_mag");
  if (isnan(a) || isnan(b)) return x_double(NAN);
  double fa = fabs(a), fb = fabs(b);
  if (fa > fb) return x_double(a);
  if (fb > fa) return x_double(b);
  return x_double(fmax(a, b));
}
static XVal x_builtin_math_minimum_mag(XVal a_v, XVal b_v) {
  double a = x_math_arg(a_v, "_runtime_math_minimum_mag"), b = x_math_arg(b_v, "_runtime_math_minimum_mag");
  if (isnan(a) || isnan(b)) return x_double(NAN);
  double fa = fabs(a), fb = fabs(b);
  if (fa < fb) return x_double(a);
  if (fb < fa) return x_double(b);
  return x_double(fmin(a, b));
}
static int x_float_total_order(double a, double b, int by_mag) {
  uint64_t ua, ub;
  memcpy(&ua, &a, sizeof(ua)); memcpy(&ub, &b, sizeof(ub));
  if (by_mag) { ua &= 0x7FFFFFFFFFFFFFFFULL; ub &= 0x7FFFFFFFFFFFFFFFULL; }
  if ((ua >> 63) != (ub >> 63)) {
    if (ua == 0x8000000000000000ULL) return -1;
    if (ub == 0x8000000000000000ULL) return 1;
    return (ua >> 63) ? -1 : 1;
  }
  if (ua == ub) return 0;
  int neg = (int)(ua >> 63);
  if (!neg) return ua < ub ? -1 : 1;
  return ua < ub ? 1 : -1;
}
static XVal x_builtin_math_totalorder(XVal a_v, XVal b_v) {
  return x_int(x_float_total_order(x_math_arg(a_v, "_runtime_math_totalorder"), x_math_arg(b_v, "_runtime_math_totalorder"), 0));
}
static XVal x_builtin_math_totalordermag(XVal a_v, XVal b_v) {
  return x_int(x_float_total_order(x_math_arg(a_v, "_runtime_math_totalordermag"), x_math_arg(b_v, "_runtime_math_totalordermag"), 1));
}
static double x_round_with_mode(double x, int64_t mode) {
  switch (mode) {
    case 0: return nearbyint(x);
    case 1: return floor(x);
    case 2: return ceil(x);
    case 3: return trunc(x);
    case 4: return round(x);
    case 5: return nearbyint(x);
    default: return nearbyint(x);
  }
}
static XVal x_builtin_math_round_mode(XVal x_v, XVal mode_v) {
  double x = x_math_arg(x_v, "_runtime_math_round_mode");
  int64_t mode = x_int_arg(mode_v, "_runtime_math_round_mode");
  return x_double(x_round_with_mode(x, mode));
}
static XVal x_builtin_math_quantize(XVal x_v, XVal y_v) {
  double x = x_math_arg(x_v, "_runtime_math_quantize"), y = x_math_arg(y_v, "_runtime_math_quantize");
  if (!isfinite(x) || !isfinite(y) || y == 0.0) return x_double(x);
  double step = pow(10.0, floor(log10(fabs(y))));
  return x_double(nearbyint(x / step) * step);
}
static XVal x_builtin_math_quantum(XVal v) {
  double x = x_math_arg(v, "_runtime_math_quantum");
  if (!isfinite(x) || x == 0.0) return x_double(x);
  return x_double(pow(10.0, floor(log10(fabs(x)))));
}
static XVal x_builtin_math_samequantum(XVal a_v, XVal b_v) {
  double a = x_math_arg(a_v, "_runtime_math_samequantum"), b = x_math_arg(b_v, "_runtime_math_samequantum");
  if (!isfinite(a) || !isfinite(b)) return x_bool(true);
  if (a == 0.0 || b == 0.0) return x_bool(a == b);
  return x_bool(floor(log10(fabs(a))) == floor(log10(fabs(b))));
}
static XVal x_builtin_math_llquantexp(XVal v) {
  double x = x_math_arg(v, "_runtime_math_llquantexp");
  if (!isfinite(x) || x == 0.0) return x_int(0);
  return x_int((int64_t)floor(log10(fabs(x))));
}
static XVal x_builtin_math_add(XVal a_v, XVal b_v) {
  return x_double(x_math_arg(a_v, "_runtime_math_add") + x_math_arg(b_v, "_runtime_math_add"));
}
static XVal x_builtin_math_sub(XVal a_v, XVal b_v) {
  return x_double(x_math_arg(a_v, "_runtime_math_sub") - x_math_arg(b_v, "_runtime_math_sub"));
}
static XVal x_builtin_math_mul(XVal a_v, XVal b_v) {
  return x_double(x_math_arg(a_v, "_runtime_math_mul") * x_math_arg(b_v, "_runtime_math_mul"));
}
static XVal x_builtin_math_div(XVal a_v, XVal b_v) {
  return x_double(x_math_arg(a_v, "_runtime_math_div") / x_math_arg(b_v, "_runtime_math_div"));
}


/* Generic 64-bit bit operations (X integer is 64-bit two's-complement). */
static XVal x_builtin_bits_leading_zeros(XVal v) {
  uint64_t x = (uint64_t)x_int_arg(v, "_runtime_bits_leading_zeros");
  if (x == 0) return x_int(64);
  return x_int((int64_t)__builtin_clzll(x));
}
static XVal x_builtin_bits_trailing_zeros(XVal v) {
  uint64_t x = (uint64_t)x_int_arg(v, "_runtime_bits_trailing_zeros");
  if (x == 0) return x_int(64);
  return x_int((int64_t)__builtin_ctzll(x));
}
static XVal x_builtin_bits_count_ones(XVal v) {
  uint64_t x = (uint64_t)x_int_arg(v, "_runtime_bits_count_ones");
  return x_int((int64_t)__builtin_popcountll(x));
}
static XVal x_builtin_bits_bit_width(XVal v) {
  uint64_t x = (uint64_t)x_int_arg(v, "_runtime_bits_bit_width");
  if (x == 0) return x_int(0);
  return x_int(64 - (int64_t)__builtin_clzll(x));
}
static XVal x_builtin_bits_has_single_bit(XVal v) {
  uint64_t x = (uint64_t)x_int_arg(v, "_runtime_bits_has_single_bit");
  return x_bool(x != 0 && (x & (x - 1)) == 0);
}
static XVal x_builtin_bits_bit_floor(XVal v) {
  uint64_t x = (uint64_t)x_int_arg(v, "_runtime_bits_bit_floor");
  if (x == 0) return x_int(0);
  int lz = __builtin_clzll(x);
  return x_int((int64_t)(1ULL << (63 - lz)));
}
static XVal x_builtin_bits_bit_ceil(XVal v) {
  uint64_t x = (uint64_t)x_int_arg(v, "_runtime_bits_bit_ceil");
  if (x <= 1) return x_int((int64_t)x);
  int lz = __builtin_clzll(x - 1);
  return x_int((int64_t)(1ULL << (64 - lz)));
}
static XVal x_builtin_bits_rotate_left(XVal v, XVal n_v) {
  uint64_t x = (uint64_t)x_int_arg(v, "_runtime_bits_rotate_left");
  int64_t n = x_int_arg(n_v, "_runtime_bits_rotate_left");
  unsigned r = (unsigned)((n % 64 + 64) % 64);
  if (r == 0) return x_int((int64_t)x);
  return x_int((int64_t)((x << r) | (x >> (64 - r))));
}
static XVal x_builtin_bits_rotate_right(XVal v, XVal n_v) {
  uint64_t x = (uint64_t)x_int_arg(v, "_runtime_bits_rotate_right");
  int64_t n = x_int_arg(n_v, "_runtime_bits_rotate_right");
  unsigned r = (unsigned)((n % 64 + 64) % 64);
  if (r == 0) return x_int((int64_t)x);
  return x_int((int64_t)((x >> r) | (x << (64 - r))));
}
static XVal x_builtin_bits_reverse_bits(XVal v) {
  uint64_t x = (uint64_t)x_int_arg(v, "_runtime_bits_reverse_bits");
  uint64_t r = 0;
  for (int i = 0; i < 64; i++) { r = (r << 1) | (x & 1); x >>= 1; }
  return x_int((int64_t)r);
}
static XVal x_builtin_bits_reverse_bytes(XVal v) {
  uint64_t x = (uint64_t)x_int_arg(v, "_runtime_bits_reverse_bytes");
  x = ((x & 0x00FF00FF00FF00FFULL) << 8) | ((x >> 8) & 0x00FF00FF00FF00FFULL);
  x = ((x & 0x0000FFFF0000FFFFULL) << 16) | ((x >> 16) & 0x0000FFFF0000FFFFULL);
  x = (x << 32) | (x >> 32);
  return x_int((int64_t)x);
}
static XVal x_builtin_bits_first_leading_zero(XVal v) {
  uint64_t x = (uint64_t)x_int_arg(v, "_runtime_bits_first_leading_zero");
  if (x == 0) return x_int(64);
  uint64_t inv = ~x;
  if (inv == 0) return x_int(0);
  return x_int((int64_t)__builtin_clzll(inv) + 1);
}
static XVal x_builtin_bits_first_leading_one(XVal v) {
  uint64_t x = (uint64_t)x_int_arg(v, "_runtime_bits_first_leading_one");
  if (x == 0) return x_int(0);
  return x_int((int64_t)__builtin_clzll(x) + 1);
}
static XVal x_builtin_bits_first_trailing_zero(XVal v) {
  uint64_t x = (uint64_t)x_int_arg(v, "_runtime_bits_first_trailing_zero");
  if (x == 0) return x_int(64);
  uint64_t inv = ~x;
  if (inv == 0) return x_int(0);
  return x_int((int64_t)__builtin_ctzll(inv) + 1);
}
static XVal x_builtin_bits_first_trailing_one(XVal v) {
  uint64_t x = (uint64_t)x_int_arg(v, "_runtime_bits_first_trailing_one");
  if (x == 0) return x_int(0);
  return x_int((int64_t)__builtin_ctzll(x) + 1);
}
static XVal x_builtin_bits_leading_ones(XVal v) {
  uint64_t x = (uint64_t)x_int_arg(v, "_runtime_bits_leading_ones");
  return x_int(64 - (int64_t)__builtin_clzll(~x));
}
static XVal x_builtin_bits_trailing_ones(XVal v) {
  uint64_t x = (uint64_t)x_int_arg(v, "_runtime_bits_trailing_ones");
  return x_int((int64_t)__builtin_ctzll(~x));
}
static XVal x_builtin_bits_leading_zeros_width(XVal v, XVal width_v) {
  uint64_t x = (uint64_t)x_int_arg(v, "_runtime_bits_leading_zeros_width");
  int64_t w = x_int_arg(width_v, "_runtime_bits_leading_zeros_width");
  if (w <= 0) return x_int(0);
  if (w > 64) w = 64;
  uint64_t mask = w == 64 ? ~0ULL : ((1ULL << w) - 1);
  x &= mask;
  if (x == 0) return x_int(w);
  int64_t lz = (int64_t)__builtin_clzll(x) - (64 - w);
  return x_int(lz < 0 ? 0 : lz);
}
static XVal x_builtin_bits_trailing_zeros_width(XVal v, XVal width_v) {
  uint64_t x = (uint64_t)x_int_arg(v, "_runtime_bits_trailing_zeros_width");
  int64_t w = x_int_arg(width_v, "_runtime_bits_trailing_zeros_width");
  if (w <= 0) return x_int(0);
  if (w > 64) w = 64;
  uint64_t mask = w == 64 ? ~0ULL : ((1ULL << w) - 1);
  x &= mask;
  if (x == 0) return x_int(w);
  int64_t tz = (int64_t)__builtin_ctzll(x);
  return x_int(tz > w ? w : tz);
}
static XVal x_builtin_bits_count_ones_width(XVal v, XVal width_v) {
  uint64_t x = (uint64_t)x_int_arg(v, "_runtime_bits_count_ones_width");
  int64_t w = x_int_arg(width_v, "_runtime_bits_count_ones_width");
  if (w <= 0) return x_int(0);
  if (w < 64) x &= (1ULL << w) - 1;
  return x_int((int64_t)__builtin_popcountll(x));
}
static XVal x_builtin_bits_bit_width_width(XVal v, XVal width_v) {
  uint64_t x = (uint64_t)x_int_arg(v, "_runtime_bits_bit_width_width");
  int64_t w = x_int_arg(width_v, "_runtime_bits_bit_width_width");
  if (w <= 0) return x_int(0);
  if (w < 64) x &= (1ULL << w) - 1;
  if (x == 0) return x_int(0);
  int64_t bw = 64 - (int64_t)__builtin_clzll(x);
  return x_int(bw > w ? w : bw);
}


static uint64_t x_mask_width(uint64_t v, int w) {
  if (w >= 64) return v;
  return v & ((1ULL << w) - 1);
}
static XVal x_builtin_bits_add_width(XVal a_v, XVal b_v, XVal width_v) {
  uint64_t a = (uint64_t)x_int_arg(a_v, "_runtime_bits_add_width");
  uint64_t b = (uint64_t)x_int_arg(b_v, "_runtime_bits_add_width");
  int w = (int)x_int_arg(width_v, "_runtime_bits_add_width");
  a = x_mask_width(a, w); b = x_mask_width(b, w);
  uint64_t sum = a + b;
  uint64_t result = x_mask_width(sum, w);
  uint64_t carry = w < 64 ? (sum >> w) & 1 : (sum < a ? 1 : 0);
  XVal vals[2] = { x_int((int64_t)result), x_int((int64_t)carry) };
  bool old = x_gc_suppress; x_gc_suppress = true;
  XVal out = x_make_tuple(2, vals);
  x_gc_suppress = old;
  return out;
}
static XVal x_builtin_bits_sub_width(XVal a_v, XVal b_v, XVal width_v) {
  uint64_t a = (uint64_t)x_int_arg(a_v, "_runtime_bits_sub_width");
  uint64_t b = (uint64_t)x_int_arg(b_v, "_runtime_bits_sub_width");
  int w = (int)x_int_arg(width_v, "_runtime_bits_sub_width");
  a = x_mask_width(a, w); b = x_mask_width(b, w);
  uint64_t diff = x_mask_width(a - b, w);
  uint64_t borrow = a < b ? 1 : 0;
  XVal vals[2] = { x_int((int64_t)diff), x_int((int64_t)borrow) };
  bool old = x_gc_suppress; x_gc_suppress = true;
  XVal out = x_make_tuple(2, vals);
  x_gc_suppress = old;
  return out;
}
static XVal x_builtin_bits_mul_width(XVal a_v, XVal b_v, XVal width_v) {
  uint64_t a = (uint64_t)x_int_arg(a_v, "_runtime_bits_mul_width");
  uint64_t b = (uint64_t)x_int_arg(b_v, "_runtime_bits_mul_width");
  int w = (int)x_int_arg(width_v, "_runtime_bits_mul_width");
  if (w == 32) {
    uint32_t x = (uint32_t)a, y = (uint32_t)b;
    uint64_t p = (uint64_t)x * (uint64_t)y;
    XVal vals[2] = { x_int((int64_t)(uint32_t)p), x_int((int64_t)(p >> 32)) };
    bool old = x_gc_suppress; x_gc_suppress = true;
    XVal out = x_make_tuple(2, vals);
    x_gc_suppress = old;
    return out;
  }
  unsigned __int128 p = (unsigned __int128)(uint64_t)a * (unsigned __int128)(uint64_t)b;
  XVal vals[2] = { x_int((int64_t)(uint64_t)p), x_int((int64_t)(uint64_t)(p >> 64)) };
  bool old = x_gc_suppress; x_gc_suppress = true;
  XVal out = x_make_tuple(2, vals);
  x_gc_suppress = old;
  return out;
}
static XVal x_builtin_bits_div_width(XVal a_v, XVal b_v, XVal width_v) {
  uint64_t a = (uint64_t)x_int_arg(a_v, "_runtime_bits_div_width");
  uint64_t b = (uint64_t)x_int_arg(b_v, "_runtime_bits_div_width");
  int w = (int)x_int_arg(width_v, "_runtime_bits_div_width");
  if (w == 32) {
    uint32_t x = (uint32_t)a, y = (uint32_t)b;
    if (y == 0) { XVal vals[2] = { x_int(0), x_int(0) }; bool old=x_gc_suppress; x_gc_suppress=true; XVal out=x_make_tuple(2,vals); x_gc_suppress=old; return out; }
    XVal vals[2] = { x_int((int64_t)(x / y)), x_int((int64_t)(x % y)) };
    bool old = x_gc_suppress; x_gc_suppress = true;
    XVal out = x_make_tuple(2, vals);
    x_gc_suppress = old;
    return out;
  }
  if (b == 0) {
    XVal vals[2] = { x_int(0), x_int(0) };
    bool old = x_gc_suppress; x_gc_suppress = true;
    XVal out = x_make_tuple(2, vals);
    x_gc_suppress = old;
    return out;
  }
  XVal vals[2] = { x_int((int64_t)(a / b)), x_int((int64_t)(a % b)) };
  bool old = x_gc_suppress; x_gc_suppress = true;
  XVal out = x_make_tuple(2, vals);
  x_gc_suppress = old;
  return out;
}


static XVal x_builtin_math_pow(XVal a_v, XVal b_v) {
  double a = x_math_arg(a_v, "_runtime_math_pow needs floats");
  double b = x_math_arg(b_v, "_runtime_math_pow needs floats");
  return x_double(pow(a, b));
}

static XVal x_builtin_math_atan2(XVal y_v, XVal x_v) {
  double y = x_math_arg(y_v, "_runtime_math_atan2 needs floats");
  double x = x_math_arg(x_v, "_runtime_math_atan2 needs floats");
  return x_double(atan2(y, x));
}

static XVal x_builtin_math_hypot(XVal x_v, XVal y_v) {
  double x = x_math_arg(x_v, "_runtime_math_hypot needs floats");
  double y = x_math_arg(y_v, "_runtime_math_hypot needs floats");
  return x_double(hypot(x, y));
}

static XVal x_builtin_math_is_nan(XVal v) {
  return x_bool(isnan(x_math_arg(v, "_runtime_math_is_nan needs a float")));
}

static XVal x_builtin_math_is_finite(XVal v) {
  return x_bool(isfinite(x_math_arg(v, "_runtime_math_is_finite needs a float")));
}

static XVal x_builtin_math_is_infinite(XVal v) {
  return x_bool(isinf(x_math_arg(v, "_runtime_math_is_infinite needs a float")));
}

static XVal x_builtin_wrapping_add(XVal a_v, XVal b_v) {
  uint64_t a = (uint64_t)x_int_arg(a_v, "wrapping_add needs integers");
  uint64_t b = (uint64_t)x_int_arg(b_v, "wrapping_add needs integers");
  return x_int((int64_t)(a + b));
}

static XVal x_builtin_wrapping_sub(XVal a_v, XVal b_v) {
  uint64_t a = (uint64_t)x_int_arg(a_v, "wrapping_sub needs integers");
  uint64_t b = (uint64_t)x_int_arg(b_v, "wrapping_sub needs integers");
  return x_int((int64_t)(a - b));
}

static XVal x_builtin_wrapping_mul(XVal a_v, XVal b_v) {
  uint64_t a = (uint64_t)x_int_arg(a_v, "wrapping_mul needs integers");
  uint64_t b = (uint64_t)x_int_arg(b_v, "wrapping_mul needs integers");
  return x_int((int64_t)(a * b));
}

static XVal x_builtin_wrapping_negate(XVal a_v) {
  uint64_t a = (uint64_t)x_int_arg(a_v, "wrapping_negate needs an integer");
  return x_int((int64_t)(0ULL - a));
}

static XVal x_builtin_format_scientific(XVal v, XVal digits_v) {
  double d;
  if (!x_try_double(v, &d)) {
    int64_t iv;
    if (x_try_int(v, &iv)) d = (double)iv;
    else x_panic("_runtime_format_scientific needs a number");
  }
  int64_t digits = x_int_arg(digits_v, "scientific formatting needs an integer digit count");
  if (digits < 0 || digits > 1000) x_panic("digit count must be between 0 and 1000");
  int need = snprintf(NULL, 0, "%.*e", (int)digits, d);
  if (need < 0) need = 0;
  char *tmp = (char *)malloc((size_t)need + 1);
  if (!tmp) x_panic("out of memory");
  int n = snprintf(tmp, (size_t)need + 1, "%.*e", (int)digits, d);
  if (n < 0) n = 0;
  if (n > need) n = need;
  XVal out = x_make_string(tmp, (size_t)n);
  free(tmp);
  return out;
}

/* Strict decimal float parsing.  Returns a tuple (status, value) where
   status 0 = ok, 1 = invalid input, 2 = out of range.  The accepted grammar
   is [+-]? (digits [ '.' digits? ] | '.' digits) ( [eE] [+-]? digits )?.
   Infinity/NaN spellings, hex floats, whitespace and underscores are
   rejected. */
static XVal x_builtin_parse_float(XVal v) {
  XStr *s = x_require_string(v, "_runtime_parse_float needs a string");
  const char *p = s->data;
  size_t len = s->len;
  size_t i = 0;
  bool valid = true;
  if (i < len && (p[i] == '+' || p[i] == '-')) i++;
  size_t digits = 0;
  while (i < len && p[i] >= '0' && p[i] <= '9') { i++; digits++; }
  if (i < len && p[i] == '.') {
    i++;
    while (i < len && p[i] >= '0' && p[i] <= '9') { i++; digits++; }
  }
  if (digits == 0) valid = false;
  if (valid && i < len && (p[i] == 'e' || p[i] == 'E')) {
    i++;
    if (i < len && (p[i] == '+' || p[i] == '-')) i++;
    size_t exp_digits = 0;
    while (i < len && p[i] >= '0' && p[i] <= '9') { i++; exp_digits++; }
    if (exp_digits == 0) valid = false;
  }
  if (i != len) valid = false;
  XVal vals[2];
  if (!valid) {
    vals[0] = x_int(1);
    vals[1] = x_double(0.0);
    return x_make_tuple(2, vals);
  }
  errno = 0;
  char *end = NULL;
  double d = strtod(p, &end);
  if (end != p + len || errno == ERANGE || !isfinite(d)) {
    vals[0] = x_int(2);
    vals[1] = x_double(0.0);
    return x_make_tuple(2, vals);
  }
  vals[0] = x_int(0);
  vals[1] = x_double(d);
  return x_make_tuple(2, vals);
}

enum {
  XM_LENGTH = 0, XM_TO_STRING, XM_PUSH, XM_POP, XM_CLEAR, XM_CONTAINS,
  XM_APPEND, XM_APPEND_INTEGER, XM_APPEND_CHAR, XM_APPEND_BYTE, XM_KEYS,
  XM_VALUES, XM_SEND, XM_RECEIVE, XM_UNKNOWN = -1
};

X_FORCE_INLINE void x_builder_append_code(XBuilder *b, uint32_t cp);

static XVal x_method_call_id(XVal recv, int id, int nargs, const XVal *args) {
  if (id == XM_LENGTH) {
    if (nargs != 0) x_panic("length() takes no arguments");
    return x_builtin_length(recv);
  }
  if (id == XM_TO_STRING) {
    if (nargs != 0) x_panic("to_string() takes no arguments");
    if (__builtin_expect(xv_is_ptr(recv), 1)) {
      XObj *o = (XObj *)x_ptr_value(recv);
      if (X_KIND(o) == K_STRING) return recv;
      if (X_KIND(o) == K_BUILDER) {
        XBuilder *b = (XBuilder *)o;
        return x_make_string(b->data ? b->data : "", b->len);
      }
    }
    return x_to_string_val(recv);
  }
  if (id == XM_PUSH) {
    XList *l = x_require_list(recv, "push is available on lists");
    if (nargs != 1) x_panic("push takes one argument");
    x_list_push_val(l, args[0]);
    return XV_UNIT;
  }
  if (id == XM_POP) {
    XList *l = x_require_list(recv, "pop is available on lists");
    if (nargs != 0) x_panic("pop takes no arguments");
    if (l->len == 0) x_panic("pop on an empty list");
    return x_list_item_boxed(l, --l->len);
  }
  if (id == XM_CLEAR) {
    if (nargs != 0) x_panic("clear takes no arguments");
    if (!xv_is_ptr(recv)) x_panic("clear needs a list, map, or string builder");
    XObj *o = (XObj *)x_ptr_value(recv);
    if (X_IS_LIST_KIND(X_KIND(o))) { ((XList *)o)->len = 0; return XV_UNIT; }
    if (X_KIND(o) == K_BUILDER) {
      XBuilder *b = (XBuilder *)o;
      b->len = 0; b->data[0] = '\0';
      return XV_UNIT;
    }
    if (X_KIND(o) == K_MAP) {
      XMap *m = (XMap *)o;
      for (size_t i = 0; i < m->cap; i++) m->used[i] = 0;
      m->len = 0;
      m->cache_valid = false;
      m->cache_ikey = 0;
      m->cache_key = XV_NONE;
      return XV_UNIT;
    }
    x_panic("clear needs a list, map, or string builder");
  }
  if (id == XM_CONTAINS) {
    if (nargs != 1) x_panic("contains takes one argument");
    return x_in_op(args[0], recv);
  }
  if (id == XM_APPEND) {
    if (nargs != 1) x_panic("append takes one argument");
    XBuilder *b = x_require_builder(recv, "append is available on string builders");
    XStr *s = NULL;
    if (x_try_string(args[0], &s)) x_builder_append_bytes(b, s->data, s->len);
    else {
      XVal sv = x_to_string_val(args[0]);
      XStr *s2 = x_require_string(sv, "internal: string conversion failed");
      x_builder_append_bytes(b, s2->data, s2->len);
    }
    return XV_UNIT;
  }
  if (id == XM_APPEND_INTEGER) {
    if (nargs != 1) x_panic("append_integer takes one argument");
    XBuilder *b = x_require_builder(recv, "append_integer is available on string builders");
    int64_t v = x_int_arg(args[0], "append_integer needs an integer");
    x_builder_append_i64(b, v);
    return XV_UNIT;
  }
  if (id == XM_APPEND_CHAR) {
    if (nargs != 1) x_panic("append_char takes one argument");
    if (__builtin_expect(xv_is_ptr(recv) && x_tag(args[0]) == XV_TAG_CHAR, 1)) {
      XObj *o = (XObj *)x_ptr_value(recv);
      if (__builtin_expect(X_KIND(o) == K_BUILDER, 1)) {
        x_builder_append_code((XBuilder *)o, x_char_value(args[0]));
        return XV_UNIT;
      }
    }
    XBuilder *b = x_require_builder(recv, "append_char is available on string builders");
    uint32_t cp;
    int64_t iv;
    if (x_tag(args[0]) == XV_TAG_CHAR) cp = x_char_value(args[0]);
    else if (x_try_int(args[0], &iv) && iv >= 0 && iv <= 0x10FFFF) cp = (uint32_t)iv;
    else { x_panic("append_char needs a character"); cp = 0; }
    x_builder_append_code(b, cp);
    return XV_UNIT;
  }
  if (id == XM_APPEND_BYTE) {
    if (nargs != 1) x_panic("append_byte takes one argument");
    if (__builtin_expect(xv_is_ptr(recv) && x_tag(args[0]) == XV_TAG_INT, 1)) {
      XObj *o = (XObj *)x_ptr_value(recv);
      if (__builtin_expect(X_KIND(o) == K_BUILDER, 1)) {
        int64_t iv = x_small_int_value(args[0]);
        if (__builtin_expect((uint64_t)iv <= 255ULL, 1)) {
          XBuilder *b = (XBuilder *)o;
          if (__builtin_expect(b->len + 2 <= b->cap, 1)) {
            b->data[b->len++] = (char)(unsigned char)iv;
          } else {
            char c = (char)(unsigned char)iv;
            x_builder_append_bytes(b, &c, 1);
          }
          return XV_UNIT;
        }
      }
    }
    XBuilder *b = x_require_builder(recv, "append_byte is available on string builders");
    int64_t iv = x_int_arg(args[0], "append_byte needs an integer");
    if (iv < 0 || iv > 255) x_panic("append_byte needs a value between 0 and 255");
    char c = (char)(unsigned char)iv;
    x_builder_append_bytes(b, &c, 1);
    return XV_UNIT;
  }
  if (id == XM_KEYS) {
    XMap *m = x_require_map(recv, "keys is available on maps");
    if (nargs != 0) x_panic("keys takes no arguments");
    XVal *tmp = (XVal *)malloc((m->len ? m->len : 1) * sizeof(XVal));
    if (!tmp) x_panic("out of memory");
    size_t k = 0;
    bool old_suppress = x_gc_suppress;
    if (m->int_mode) x_gc_suppress = true;
    for (size_t i = 0; i < m->cap; i++) {
      if (m->used[i]) tmp[k++] = m->int_mode ? x_int(m->ikeys[i]) : m->keys[i];
    }
    XVal out = x_make_list((int)k, tmp);
    x_gc_suppress = old_suppress;
    free(tmp);
    return out;
  }
  if (id == XM_VALUES) {
    XMap *m = x_require_map(recv, "values is available on maps");
    if (nargs != 0) x_panic("values takes no arguments");
    XVal *tmp = (XVal *)malloc((m->len ? m->len : 1) * sizeof(XVal));
    if (!tmp) x_panic("out of memory");
    size_t k = 0;
    bool old_suppress = x_gc_suppress;
    if (m->int_mode) x_gc_suppress = true;
    for (size_t i = 0; i < m->cap; i++) {
      if (m->used[i]) tmp[k++] = m->int_mode ? x_int(m->ivals[i]) : m->vals[i];
    }
    XVal out = x_make_list((int)k, tmp);
    x_gc_suppress = old_suppress;
    free(tmp);
    return out;
  }
  if (id == XM_SEND) {
    if (nargs != 1) x_panic("channel send takes one value");
    return x_channel_send(recv, args[0]);
  }
  if (id == XM_RECEIVE) {
    if (nargs != 0) x_panic("channel receive takes no arguments");
    return x_channel_receive(recv);
  }
  x_panic("unknown method for this value");
  return XV_UNIT;
}

static int64_t x_list_length_i64_slow(XVal objv) {
  return x_unbox_i64(x_builtin_length(objv));
}

X_FORCE_INLINE int64_t x_list_length_i64(XVal objv) {
  if (__builtin_expect(xv_is_ptr(objv), 1)) {
    XObj *o = (XObj *)x_ptr_value(objv);
    if (__builtin_expect(X_IS_LIST_KIND(X_KIND(o)), 1))
      return (int64_t)((XList *)o)->len;
  }
  return x_list_length_i64_slow(objv);
}

X_FORCE_INLINE void x_builder_clear_fast(XVal recv) {
  if (__builtin_expect(xv_is_ptr(recv), 1)) {
    XObj *o = (XObj *)x_ptr_value(recv);
    if (__builtin_expect(X_KIND(o) == K_BUILDER, 1)) {
      XBuilder *b = (XBuilder *)o;
      b->len = 0;
      if (b->data) b->data[0] = '\0';
      return;
    }
  }
  (void)x_method_call_id(recv, XM_CLEAR, 0, NULL);
}

static void x_builder_append_char_slow(XVal recv, uint32_t cp) {
  XVal arg = x_char(cp);
  (void)x_method_call_id(recv, XM_APPEND_CHAR, 1, &arg);
}

X_FORCE_INLINE void x_builder_append_code(XBuilder *b, uint32_t cp) {
  if (__builtin_expect(cp < 128U, 1)) {
    if (__builtin_expect(b->len + 2 <= b->cap, 1)) {
      b->data[b->len++] = (char)cp;
      return;
    }
    x_builder_reserve(b, 1);
    b->data[b->len++] = (char)cp;
    return;
  }
  char tmp[4];
  size_t n = x_utf8_encode(cp, tmp);
  x_builder_append_bytes(b, tmp, n);
}

X_FORCE_INLINE void x_builder_append_char_fast(XVal recv, uint32_t cp) {
  if (__builtin_expect(xv_is_ptr(recv), 1)) {
    XObj *o = (XObj *)x_ptr_value(recv);
    if (__builtin_expect(X_KIND(o) == K_BUILDER, 1)) {
      x_builder_append_code((XBuilder *)o, cp);
      return;
    }
  }
  x_builder_append_char_slow(recv, cp);
}

static void x_builder_append_int_slow(XVal recv, int64_t cp) {
  if (cp < 0 || cp > 0x10FFFF) x_panic("append_char needs a character");
  x_builder_append_char_slow(recv, (uint32_t)cp);
}

X_FORCE_INLINE void x_builder_append_int_fast(XVal recv, int64_t cp) {
  if (__builtin_expect(xv_is_ptr(recv), 1)) {
    XObj *o = (XObj *)x_ptr_value(recv);
    if (__builtin_expect(X_KIND(o) == K_BUILDER && (uint64_t)cp < 128ULL, 1)) {
      x_builder_append_code((XBuilder *)o, (uint32_t)cp);
      return;
    }
  }
  x_builder_append_int_slow(recv, cp);
}

static XVal x_builder_to_string_slow(XVal recv) {
  return x_method_call_id(recv, XM_TO_STRING, 0, NULL);
}

X_FORCE_INLINE XVal x_builder_to_string_fast(XVal recv) {
  if (__builtin_expect(xv_is_ptr(recv), 1)) {
    XObj *o = (XObj *)x_ptr_value(recv);
    if (__builtin_expect(X_KIND(o) == K_BUILDER, 1)) {
      XBuilder *b = (XBuilder *)o;
      return x_make_string(b->data ? b->data : "", b->len);
    }
  }
  return x_builder_to_string_slow(recv);
}

/* ------------------------------------------------------------------ */
/* Binary floating-point bit conversion                               */
/* ------------------------------------------------------------------ */

static XVal x_builtin_binary_f32_bits_from_double(XVal v) {
  double d = x_math_arg(v, "_runtime_binary_f32_bits_from_double needs a float");
  float f = (float)d;
  uint32_t bits = 0;
  memcpy(&bits, &f, sizeof bits);
  return x_int((int64_t)bits);
}

static XVal x_builtin_binary_f32_from_bits(XVal v) {
  int64_t raw = x_int_arg(v, "_runtime_binary_f32_from_bits needs an integer");
  uint32_t bits = (uint32_t)raw;
  float f = 0.0f;
  memcpy(&f, &bits, sizeof bits);
  return x_double((double)f);
}

static XVal x_builtin_binary_f64_bits_from_double(XVal v) {
  double d = x_math_arg(v, "_runtime_binary_f64_bits_from_double needs a float");
  uint64_t bits = 0;
  memcpy(&bits, &d, sizeof bits);
  return x_int((int64_t)bits);
}

static XVal x_builtin_binary_f64_from_bits(XVal v) {
  int64_t raw = x_int_arg(v, "_runtime_binary_f64_from_bits needs an integer");
  uint64_t bits = (uint64_t)raw;
  double d = 0.0;
  memcpy(&d, &bits, sizeof bits);
  return x_double(d);
}

/* ------------------------------------------------------------------ */
/* Platform layer: results, files, OS, time                            */
/* ------------------------------------------------------------------ */

static XVal x_rt_result2(int status, XVal payload) {
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal vals[2] = { x_int(status), payload };
  XVal out = x_make_tuple(2, vals);
  x_gc_suppress = old;
  return out;
}

static XVal x_rt_errmsg(int status, const char *msg) {
  return x_rt_result2(status, x_make_string(msg ? msg : "", msg ? strlen(msg) : 0));
}

/* Status convention shared with X wrappers: 0 is success; any non-zero
   value is an ErrorKind code plus one (see errors.from_runtime). */
static int x_rt_status_from_errno(int err) {
  if (err == ENOENT) return 1;
  if (err == EACCES || err == EPERM) return 2;
  if (err == EEXIST) return 3;
  if (err == EINVAL) return 4;
  if (err == ERANGE) return 6;
#ifdef ENOSYS
  if (err == ENOSYS) return 7;
#endif
  if (err == EINTR) return 8;
#ifdef EAGAIN
  if (err == EAGAIN) return 9;
#endif
#ifdef EWOULDBLOCK
  if (err == EWOULDBLOCK) return 9;
#endif
  return 10;
}

static XVal x_rt_errno_error(void) {
  int err = errno;
  return x_rt_errmsg(x_rt_status_from_errno(err), strerror(err));
}

static XVal x_ok_int(int64_t v) { return x_rt_result2(0, x_int(v)); }
static XVal x_ok_unit(void) { return x_rt_result2(0, XV_UNIT); }
static XVal x_raw_unsupported(const char *what) {
  char buf[160];
  snprintf(buf, sizeof buf, "%s is not supported on this platform", what ? what : "operation");
  return x_rt_errmsg(7, buf);
}

/* Interrupt bookkeeping: a blocked runtime call registered this thread's
   cancel scope under a handle's lock.  Closing the handle from another X
   thread sets the scope flag and aborts the duplicate socket handle so the
   blocked syscall returns with an error that we remap to "interrupted". */
typedef struct XCancelScope {
  volatile int flag;
} XCancelScope;

typedef struct { XCancelScope *scopes[64]; int count; } XCancelSet;

static void x_cancel_set_add(XCancelSet *set, XCancelScope *scope) {
  if (set && scope && set->count < 64) {
    __atomic_store_n(&set->scopes[set->count], scope, __ATOMIC_RELEASE);
    set->count++;
  }
}

static void x_cancel_set_remove(XCancelSet *set, XCancelScope *scope) {
  if (!set || !scope) return;
  for (int i = 0; i < set->count; i++) {
    XCancelScope *found = __atomic_load_n(&set->scopes[i], __ATOMIC_ACQUIRE);
    if (found == scope) {
      for (int j = i; j + 1 < set->count; j++) set->scopes[j] = set->scopes[j + 1];
      set->count--;
      return;
    }
  }
}

static void x_cancel_set_raise(XCancelSet *set) {
  if (!set) return;
  for (int i = 0; i < set->count; i++) {
    XCancelScope *scope = __atomic_load_n(&set->scopes[i], __ATOMIC_ACQUIRE);
    if (scope) __atomic_store_n(&scope->flag, 1, __ATOMIC_SEQ_CST);
  }
}

static XVal x_rt_status_message(XVal result, const char *fallback) {
  /* result is a (status, payload) tuple; return payload string for errors. */
  if (xv_is_ptr(result)) {
    XObj *o = (XObj *)x_ptr_value(result);
    if (X_KIND(o) == K_TUPLE && X_VARIANT(o) >= 2) {
      XVal *fields = X_FIELDS(o);
      XStr *s = NULL;
      if (x_try_string(fields[1], &s)) return fields[1];
    }
  }
  return x_make_string(fallback, strlen(fallback));
}

#ifdef _WIN32
static wchar_t *x_rt_wide_from_utf8(const char *s) {
  if (!s) return NULL;
  int n = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, s, -1, NULL, 0);
  if (n <= 0) return NULL;
  wchar_t *w = (wchar_t *)malloc((size_t)n * sizeof(wchar_t));
  if (!w) return NULL;
  MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, s, -1, w, n);
  return w;
}
static char *x_rt_utf8_from_wide(const wchar_t *w) {
  if (!w) return NULL;
  int n = WideCharToMultiByte(CP_UTF8, 0, w, -1, NULL, 0, NULL, NULL);
  if (n <= 0) return NULL;
  char *s = (char *)malloc((size_t)n);
  if (!s) return NULL;
  WideCharToMultiByte(CP_UTF8, 0, w, -1, s, n, NULL, NULL);
  return s;
}
static int x_rt_status_from_winerror(DWORD err) {
  switch (err) {
    case ERROR_FILE_NOT_FOUND:
    case ERROR_PATH_NOT_FOUND:
    case ERROR_INVALID_DRIVE:
      return 1;
    case ERROR_ACCESS_DENIED:
    case ERROR_PRIVILEGE_NOT_HELD:
      return 2;
    case ERROR_FILE_EXISTS:
    case ERROR_ALREADY_EXISTS:
      return 3;
    case ERROR_INVALID_NAME:
    case ERROR_INVALID_PARAMETER:
      return 4;
    case ERROR_INSUFFICIENT_BUFFER:
    case ERROR_MORE_DATA:
      return 6;
    case ERROR_NOT_SUPPORTED:
    case ERROR_CALL_NOT_IMPLEMENTED:
      return 7;
    default:
      return 10;
  }
}
static XVal x_rt_windows_error(DWORD err) {
  char *msg = NULL;
  FormatMessageA(FORMAT_MESSAGE_ALLOCATE_BUFFER | FORMAT_MESSAGE_FROM_SYSTEM | FORMAT_MESSAGE_IGNORE_INSERTS,
                 NULL, err, 0, (LPSTR)&msg, 0, NULL);
  size_t len = msg ? strlen(msg) : 0;
  while (len > 0 && (msg[len - 1] == '\n' || msg[len - 1] == '\r')) len--;
  XVal out;
  if (msg) {
    out = x_rt_result2(x_rt_status_from_winerror(err), x_make_string(msg, len));
    LocalFree(msg);
  } else {
    char buf[64];
    snprintf(buf, sizeof buf, "windows error %lu", (unsigned long)err);
    out = x_rt_errmsg(x_rt_status_from_winerror(err), buf);
  }
  return out;
}
static XVal x_rt_hresult_error(HRESULT hr, const char *what) {
  const char *op = (what && what[0]) ? what : "windows operation";
  uint32_t u = (uint32_t)hr;
  bool win32_facility = ((u >> 16) & 0x1FFFu) == 7u; /* FACILITY_WIN32 */
  DWORD code = win32_facility ? (DWORD)(u & 0xFFFFu) : 0;
  if (code == 0 && hr == E_OUTOFMEMORY) code = ERROR_OUTOFMEMORY;
  if (code == 0 && hr == E_INVALIDARG) code = ERROR_INVALID_PARAMETER;
  if (code == 0 && hr == E_NOTIMPL) code = ERROR_CALL_NOT_IMPLEMENTED;
  char buf[512];
  if (code != 0) {
    char *msg = NULL;
    FormatMessageA(FORMAT_MESSAGE_ALLOCATE_BUFFER | FORMAT_MESSAGE_FROM_SYSTEM | FORMAT_MESSAGE_IGNORE_INSERTS,
                   NULL, code, 0, (LPSTR)&msg, 0, NULL);
    size_t len = msg ? strlen(msg) : 0;
    while (len > 0 && (msg[len - 1] == '\n' || msg[len - 1] == '\r')) len--;
    if (msg && len > 0) {
      snprintf(buf, sizeof buf, "%s failed: %.*s (HRESULT 0x%08lX)", op, (int)len, msg, (unsigned long)u);
    } else {
      snprintf(buf, sizeof buf, "%s failed: HRESULT 0x%08lX", op, (unsigned long)u);
    }
    if (msg) LocalFree(msg);
    return x_rt_errmsg(x_rt_status_from_winerror(code), buf);
  }
  snprintf(buf, sizeof buf, "%s failed: HRESULT 0x%08lX", op, (unsigned long)u);
  return x_rt_errmsg(hr == E_NOTIMPL ? 7 : 10, buf);
}
static FILE *x_rt_fopen_utf8(const char *path, const char *mode) {
  wchar_t *wp = x_rt_wide_from_utf8(path);
  if (!wp) { errno = EINVAL; return NULL; }
  size_t mlen = strlen(mode);
  wchar_t wm[16];
  if (mlen >= 15) { free(wp); errno = EINVAL; return NULL; }
  for (size_t i = 0; i < mlen; i++) wm[i] = (wchar_t)(unsigned char)mode[i];
  wm[mlen] = 0;
  FILE *f = _wfopen(wp, wm);
  free(wp);
  return f;
}
#else
static FILE *x_rt_fopen_utf8(const char *path, const char *mode) {
  return fopen(path, mode);
}
#endif

static XVal x_rt_bytes_from_data(const char *data, size_t len) {
  XBuilder *b = x_bytes_alloc(len, len + 1);
  if (len) memcpy(b->data, data, len);
  b->data[len] = '\0';
  return x_ptr_val(b);
}

#ifdef _WIN32
typedef SOCKET XSocket;
#define X_INVALID_SOCKET INVALID_SOCKET
#define X_CLOSE_SOCKET closesocket
#else
typedef int XSocket;
#define X_INVALID_SOCKET (-1)
#define X_CLOSE_SOCKET close
#endif

#define X_MAX_FILES 512
typedef struct {
  FILE *fp;
  bool used;
  bool owned;
  bool closed;
  int kind;        /* 0 = FILE*, 1 = socket, 2 = POSIX raw fd, 3 = Windows ConPTY */
  intptr_t sock;   /* socket handle for kind 1 */
  int rawfd;       /* POSIX file descriptor for kind 2 */
  XSocket clearsock; /* duplicate handle used to interrupt blocked reads/writes */
  int lock;        /* 0 = unlocked, 1 = locked while blocked I/O is in flight */
#ifdef _WIN32
  HPCON pty_pc;    /* pseudo console session for kind 3 */
  HANDLE pty_in_w; /* parent writes -> ConPTY input */
  HANDLE pty_out_r;/* parent reads <- ConPTY output */
  HANDLE pty_in_r; /* passed to CreatePseudoConsole; closed after spawn/close */
  HANDLE pty_out_w;/* passed to CreatePseudoConsole; closed after spawn/close */
  HANDLE pty_process; /* duplicate of the attached client, for EOF detection */
  COORD pty_size;  /* last requested/initial cell dimensions */
#endif
} XFileSlot;
static XFileSlot x_files[X_MAX_FILES];
static bool x_files_ready = false;

static void x_net_abort_stream(XSocket s) {
  if (s == X_INVALID_SOCKET) return;
#ifdef _WIN32
  closesocket(s);
#else
  shutdown(s, SHUT_RDWR);
  close(s);
#endif
}

static bool x_net_init(void);
static int x_net_last_error(void);
static XVal x_net_error(int code);
static void x_files_init(void);

static XFileSlot *x_file_alloc_slot(void) {
  x_files_init();
  for (int i = 3; i < X_MAX_FILES; i++) {
    if (!x_files[i].used) {
      memset(&x_files[i], 0, sizeof x_files[i]);
      x_files[i].used = true;
      x_files[i].owned = true;
      x_files[i].rawfd = -1;
      return &x_files[i];
    }
  }
  return NULL;
}

static void x_files_init(void) {
  if (x_files_ready) return;
  memset(x_files, 0, sizeof x_files);
  x_files[0].fp = stdin; x_files[0].used = true; x_files[0].owned = false;
  x_files[1].fp = stdout; x_files[1].used = true; x_files[1].owned = false;
  x_files[2].fp = stderr; x_files[2].used = true; x_files[2].owned = false;
#ifdef _WIN32
  _setmode(_fileno(stdin), _O_BINARY);
  _setmode(_fileno(stdout), _O_BINARY);
  _setmode(_fileno(stderr), _O_BINARY);
#endif
  x_files_ready = true;
}

static XFileSlot *x_file_slot(int64_t handle, bool allow_closed) {
  x_files_init();
  if (handle < 1 || handle > X_MAX_FILES) return NULL;
  XFileSlot *slot = &x_files[handle - 1];
  if (!slot->used) return NULL;
  if (slot->closed && !allow_closed) return NULL;
  return slot;
}

/* C23 fenv wrappers (platform libm). */
#define X_MAX_FENV 64
static fenv_t x_fenv_envs[X_MAX_FENV];
static fexcept_t x_fenv_flags[X_MAX_FENV];
static int x_fenv_env_used[X_MAX_FENV];
static int x_fenv_flag_used[X_MAX_FENV];
static int x_fenv_alloc(int *used) {
  for (int i = 0; i < X_MAX_FENV; i++) if (!used[i]) { used[i] = 1; return i; }
  return -1;
}
static XVal x_builtin_fenv_test(XVal mask_v) {
  return x_int((int64_t)fetestexcept((int)x_int_arg(mask_v, "_runtime_fenv_test")));
}
static XVal x_builtin_fenv_clear(XVal mask_v) {
  feclearexcept((int)x_int_arg(mask_v, "_runtime_fenv_clear"));
  return x_rt_result2(0, XV_UNIT);
}
static XVal x_builtin_fenv_raise(XVal mask_v) {
  feraiseexcept((int)x_int_arg(mask_v, "_runtime_fenv_raise"));
  return x_rt_result2(0, XV_UNIT);
}
static XVal x_builtin_fenv_getround(void) {
  return x_int((int64_t)fegetround());
}
static XVal x_builtin_fenv_setround(XVal mode_v) {
  int r = fesetround((int)x_int_arg(mode_v, "_runtime_fenv_setround"));
  return x_rt_result2(r == 0 ? 0 : 10, XV_UNIT);
}
static XVal x_builtin_fenv_hold(void) {
  fenv_t env;
  feholdexcept(&env);
  return x_rt_result2(0, XV_UNIT);
}
static XVal x_builtin_fenv_getenv(void) {
  int idx = x_fenv_alloc(x_fenv_env_used);
  if (idx < 0) return x_rt_errmsg(10, "fenv: too many environments");
  fegetenv(&x_fenv_envs[idx]);
  return x_rt_result2(0, x_int(idx + 1));
}
static XVal x_builtin_fenv_setenv(XVal handle_v) {
  int64_t h = x_int_arg(handle_v, "_runtime_fenv_setenv");
  if (h < 1 || h > X_MAX_FENV || !x_fenv_env_used[h - 1]) return x_rt_errmsg(4, "fenv: invalid environment");
  fesetenv(&x_fenv_envs[h - 1]);
  return x_rt_result2(0, XV_UNIT);
}
static XVal x_builtin_fenv_updateenv(XVal handle_v) {
  int64_t h = x_int_arg(handle_v, "_runtime_fenv_updateenv");
  if (h < 1 || h > X_MAX_FENV || !x_fenv_env_used[h - 1]) return x_rt_errmsg(4, "fenv: invalid environment");
  feupdateenv(&x_fenv_envs[h - 1]);
  return x_rt_result2(0, XV_UNIT);
}
static XVal x_builtin_fenv_fesetexcept(XVal mask_v) {
  int mask = (int)x_int_arg(mask_v, "_runtime_fenv_fesetexcept");
  int raised = fetestexcept(mask);
  if (mask & ~raised) feraiseexcept(mask & ~raised);
  return x_rt_result2(0, XV_UNIT);
}
static XVal x_builtin_fenv_getexceptflag(XVal handle_v, XVal mask_v) {
  int idx = x_fenv_alloc(x_fenv_flag_used);
  if (idx < 0) return x_rt_errmsg(10, "fenv: too many exception flags");
  fegetexceptflag(&x_fenv_flags[idx], (int)x_int_arg(mask_v, "_runtime_fenv_getexceptflag"));
  return x_rt_result2(0, x_int(idx + 1));
}
static XVal x_builtin_fenv_setexceptflag(XVal handle_v, XVal mask_v) {
  int64_t h = x_int_arg(handle_v, "_runtime_fenv_setexceptflag");
  if (h < 1 || h > X_MAX_FENV || !x_fenv_flag_used[h - 1]) return x_rt_errmsg(4, "fenv: invalid exception flag");
  (void)mask_v;
  fesetexceptflag(&x_fenv_flags[h - 1], FE_ALL_EXCEPT);
  return x_rt_result2(0, XV_UNIT);
}
static XVal x_builtin_fenv_testexceptflag(XVal handle_v, XVal mask_v) {
  int64_t h = x_int_arg(handle_v, "_runtime_fenv_testexceptflag");
  if (h < 1 || h > X_MAX_FENV || !x_fenv_flag_used[h - 1]) return x_rt_errmsg(4, "fenv: invalid exception flag");
  (void)mask_v;
  fexcept_t cur;
  fegetexceptflag(&cur, FE_ALL_EXCEPT);
  return x_rt_result2(0, x_int((int64_t)(cur & x_fenv_flags[h - 1])));
}
static XVal x_builtin_fenv_getmode(void) { return x_builtin_fenv_getenv(); }
static XVal x_builtin_fenv_setmode(XVal handle_v) { return x_builtin_fenv_setenv(handle_v); }
static XVal x_builtin_fenv_dec_getround(void) {
  int r = fegetround();
  int d = 0;
  if (r == FE_DOWNWARD) d = 1; else if (r == FE_TOWARDZERO) d = 2; else if (r == FE_UPWARD) d = 3;
  return x_int(d);
}
static XVal x_builtin_fenv_dec_setround(XVal mode_v) {
  int mode = (int)x_int_arg(mode_v, "_runtime_fenv_dec_setround");
  int r = FE_TONEAREST;
  if (mode == 1) r = FE_DOWNWARD; else if (mode == 2) r = FE_TOWARDZERO; else if (mode == 3) r = FE_UPWARD;
  return x_rt_result2(fesetround(r) == 0 ? 0 : 10, XV_UNIT);
}

static XVal x_builtin_io_stdin(void) { x_files_init(); return x_int(1); }
static XVal x_builtin_io_stdout(void) { x_files_init(); return x_int(2); }
static XVal x_builtin_io_stderr(void) { x_files_init(); return x_int(3); }

static XVal x_builtin_io_read(XVal handle_v, XVal max_v) {
  int64_t handle = x_int_arg(handle_v, "_runtime_io_read needs a handle");
  int64_t max_bytes = x_int_arg(max_v, "_runtime_io_read needs a byte count");
  if (max_bytes <= 0) x_panic("io.read: max_bytes must be positive");
  if (max_bytes > 1073741824LL) x_panic("io.read: max_bytes is too large");
  XFileSlot *slot = x_file_slot(handle, false);
  if (!slot || (slot->kind == 0 && !slot->fp)) return x_rt_errmsg(11, "io.read: handle is closed or invalid");
  char *buf = (char *)malloc((size_t)max_bytes);
  if (!buf) x_panic("out of memory");
  size_t got = 0;
  if (slot->kind == 1) {
    if (!x_net_init()) { free(buf); return x_net_error(x_net_last_error()); }
    long long rc = 0;
    int err = 0;
#ifdef _WIN32
    SOCKET sock = (SOCKET)(uintptr_t)slot->sock;
    x_gil_release();
    rc = (long long)recv(sock, buf, (int)max_bytes, 0);
    if (rc < 0) err = x_net_last_error();
    x_gil_acquire();
#else
    int sock = (int)slot->sock;
    x_gil_release();
    rc = (long long)recv(sock, buf, (size_t)max_bytes, 0);
    if (rc < 0) err = x_net_last_error();
    x_gil_acquire();
#endif
    if (rc < 0) { free(buf); return x_net_error(err); }
    got = (size_t)rc;
  } else if (slot->kind == 2) {
    int rawfd = slot->rawfd;
    ssize_t rc = 0;
    int err = 0;
    x_gil_release();
    rc = read(rawfd, buf, (size_t)max_bytes);
    if (rc < 0) err = errno;
    x_gil_acquire();
    if (rc < 0) { free(buf); return x_net_error(err); }
    got = (size_t)rc;
  }
#ifdef _WIN32
  else if (slot->kind == 3) {
    HANDLE h = slot->pty_out_r;
    if (!h) { free(buf); return x_rt_errmsg(11, "io.read: pty output is closed"); }
    HANDLE proc = slot->pty_process;
    int eof_grace = 0;
    for (;;) {
      DWORD avail = 0;
      if (!PeekNamedPipe(h, NULL, 0, NULL, &avail, NULL)) {
        DWORD err = GetLastError();
        if (err == ERROR_BROKEN_PIPE || err == ERROR_HANDLE_EOF) { got = 0; break; }
        free(buf);
        return x_rt_windows_error(err);
      }
      if (avail > 0) {
        DWORD want = (DWORD)max_bytes;
        if ((size_t)want > (size_t)avail) want = avail;
        DWORD got32 = 0;
        x_gil_release();
        BOOL ok = ReadFile(h, buf, want, &got32, NULL);
        DWORD err = ok ? 0 : GetLastError();
        x_gil_acquire();
        if (!ok) {
          if (err == ERROR_BROKEN_PIPE || err == ERROR_HANDLE_EOF) { got = 0; break; }
          free(buf);
          return x_rt_windows_error(err);
        }
        got = (size_t)got32;
        break;
      }
      if (proc && WaitForSingleObject(proc, 0) == WAIT_OBJECT_0) {
        /* Client exited: drain any in-flight output, then report EOF after a
           short grace period with no pending terminal data. */
        if (++eof_grace >= 5) { got = 0; break; }
      } else {
        eof_grace = 0;
      }
      x_gil_release();
      Sleep(10);
      x_gil_acquire();
    }
  }
#endif
  else {
    FILE *fp = slot->fp;
    int ferr = 0;
    int err = 0;
    x_gil_release();
    got = fread(buf, 1, (size_t)max_bytes, fp);
    if (got == 0 && ferror(fp)) { ferr = 1; err = errno ? errno : EIO; }
    x_gil_acquire();
    if (ferr) {
      free(buf);
      clearerr(fp);
      return x_rt_errmsg(x_rt_status_from_errno(err), strerror(err));
    }
  }
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal data = x_rt_bytes_from_data(buf, got);
  XVal out = x_rt_result2(0, data);
  x_gc_suppress = old;
  free(buf);
  return out;
}

static XVal x_builtin_io_write(XVal handle_v, XVal bytes_v) {
  int64_t handle = x_int_arg(handle_v, "_runtime_io_write needs a handle");
  XBuilder *b = x_require_bytes(bytes_v, "io.write needs Bytes");
  XFileSlot *slot = x_file_slot(handle, false);
  if (!slot || (slot->kind == 0 && !slot->fp)) return x_rt_errmsg(11, "io.write: handle is closed or invalid");
  size_t blen = b->len;
  char *data_copy = NULL;
  if (blen > 0) {
    data_copy = (char *)malloc(blen);
    if (!data_copy) x_panic("out of memory");
    memcpy(data_copy, b->data, blen);
  }
  size_t written = 0;
  if (slot->kind == 1) {
    if (!x_net_init()) { free(data_copy); return x_net_error(x_net_last_error()); }
    while (written < blen) {
      size_t chunk = blen - written;
#ifdef _WIN32
      if (chunk > 1073741824u) chunk = 1073741824u;
      SOCKET sock = (SOCKET)(uintptr_t)slot->sock;
      int rc = 0;
      int err = 0;
      x_gil_release();
      rc = send(sock, data_copy + written, (int)chunk, 0);
      if (rc == SOCKET_ERROR) err = x_net_last_error();
      x_gil_acquire();
      if (rc == SOCKET_ERROR) { free(data_copy); return x_net_error(err); }
#else
      int sock = (int)slot->sock;
      ssize_t rc = 0;
      int err = 0;
      x_gil_release();
      rc = send(sock, data_copy + written, chunk, MSG_NOSIGNAL);
      if (rc < 0) err = errno;
      x_gil_acquire();
      if (rc < 0) { free(data_copy); return x_net_error(err); }
#endif
      if (rc == 0) break;
      written += (size_t)rc;
    }
  } else if (slot->kind == 2) {
    int rawfd = slot->rawfd;
    while (written < blen) {
      ssize_t rc = 0;
      int err = 0;
      x_gil_release();
      rc = write(rawfd, data_copy + written, blen - written);
      if (rc < 0) err = errno;
      x_gil_acquire();
      if (rc < 0) { if (err == EINTR) continue; free(data_copy); return x_net_error(err); }
      if (rc == 0) break;
      written += (size_t)rc;
    }
  }
#ifdef _WIN32
  else if (slot->kind == 3) {
    HANDLE h = slot->pty_in_w;
    if (!h) { free(data_copy); return x_rt_errmsg(11, "io.write: pty input is closed"); }
    while (written < blen) {
      size_t chunk = blen - written;
      if (chunk > 1073741824u) chunk = 1073741824u;
      DWORD w32 = 0;
      x_gil_release();
      BOOL ok = WriteFile(h, data_copy + written, (DWORD)chunk, &w32, NULL);
      DWORD err = ok ? 0 : GetLastError();
      x_gil_acquire();
      if (!ok) {
        if (err == ERROR_BROKEN_PIPE || err == ERROR_NO_DATA) {
          free(data_copy);
          return x_rt_errmsg(10, "io.write: pty input is closed");
        }
        free(data_copy);
        return x_rt_windows_error(err);
      }
      if (w32 == 0) break;
      written += (size_t)w32;
    }
  }
#endif
  else {
    FILE *fp = slot->fp;
    int ferr = 0;
    int err = 0;
    if (blen > 0) {
      x_gil_release();
      written = fwrite(data_copy, 1, blen, fp);
      if (written < blen && ferror(fp)) { ferr = 1; err = errno ? errno : EIO; }
      x_gil_acquire();
    }
    if (ferr) {
      clearerr(fp);
      free(data_copy);
      return x_rt_errmsg(x_rt_status_from_errno(err), strerror(err));
    }
  }
  free(data_copy);
  return x_rt_result2(0, x_int((int64_t)written));
}


static XVal x_builtin_io_seek(XVal handle_v, XVal offset_v, XVal whence_v) {
  int64_t handle = x_int_arg(handle_v, "_runtime_io_seek needs a handle");
  int64_t offset = x_int_arg(offset_v, "_runtime_io_seek needs an offset");
  int64_t whence = x_int_arg(whence_v, "_runtime_io_seek needs a whence");
  XFileSlot *slot = x_file_slot(handle, false);
  if (!slot || (slot->kind == 0 && !slot->fp)) return x_rt_errmsg(11, "io.seek: handle is closed or invalid");
  if (slot->kind != 0) return x_rt_errmsg(7, "io.seek: handle is not seekable");
  int origin = whence == 0 ? SEEK_SET : (whence == 1 ? SEEK_CUR : SEEK_END);
  if (fseek(slot->fp, (long)offset, origin) != 0) {
    int err = errno ? errno : EIO;
    clearerr(slot->fp);
    return x_rt_errmsg(x_rt_status_from_errno(err), strerror(err));
  }
  return x_rt_result2(0, x_int((int64_t)ftell(slot->fp)));
}
static XVal x_builtin_io_tell(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "_runtime_io_tell needs a handle");
  XFileSlot *slot = x_file_slot(handle, false);
  if (!slot || (slot->kind == 0 && !slot->fp)) return x_rt_errmsg(11, "io.tell: handle is closed or invalid");
  if (slot->kind != 0) return x_rt_errmsg(7, "io.tell: handle is not seekable");
  long pos = ftell(slot->fp);
  if (pos < 0) return x_rt_errno_error();
  return x_rt_result2(0, x_int((int64_t)pos));
}
static XVal x_builtin_io_eof(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "_runtime_io_eof needs a handle");
  XFileSlot *slot = x_file_slot(handle, true);
  if (!slot) return x_bool(true);
  if (slot->kind != 0) return x_bool(false);
  if (!slot->fp) return x_bool(true);
  return x_bool(feof(slot->fp) != 0);
}
static XVal x_builtin_io_error(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "_runtime_io_error needs a handle");
  XFileSlot *slot = x_file_slot(handle, true);
  if (!slot) return x_bool(true);
  if (slot->kind != 0) return x_bool(false);
  if (!slot->fp) return x_bool(true);
  return x_bool(ferror(slot->fp) != 0);
}
static XVal x_builtin_io_clear_error(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "_runtime_io_clear_error needs a handle");
  XFileSlot *slot = x_file_slot(handle, true);
  if (!slot || (slot->kind == 0 && !slot->fp)) return x_rt_errmsg(11, "io.clear_error: handle is closed or invalid");
  if (slot->kind == 0) clearerr(slot->fp);
  return x_rt_result2(0, XV_UNIT);
}
static XVal x_builtin_io_ungetc(XVal handle_v, XVal byte_v) {
  int64_t handle = x_int_arg(handle_v, "_runtime_io_ungetc needs a handle");
  int64_t byte = x_int_arg(byte_v, "_runtime_io_ungetc needs a byte");
  if (byte < 0 || byte > 255) return x_rt_errmsg(4, "io.ungetc: byte must be 0..255");
  XFileSlot *slot = x_file_slot(handle, false);
  if (!slot || (slot->kind == 0 && !slot->fp)) return x_rt_errmsg(11, "io.ungetc: handle is closed or invalid");
  if (slot->kind != 0) return x_rt_errmsg(7, "io.ungetc: handle does not support ungetc");
  if (ungetc((int)byte, slot->fp) == EOF) return x_rt_errno_error();
  return x_rt_result2(0, XV_UNIT);
}

static XVal x_builtin_io_flush(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "_runtime_io_flush needs a handle");
  XFileSlot *slot = x_file_slot(handle, false);
  if (!slot || (slot->kind == 0 && !slot->fp)) return x_rt_errmsg(11, "io.flush: handle is closed or invalid");
  if (slot->kind == 0 && fflush(slot->fp) != 0) return x_rt_errno_error();
  return x_rt_result2(0, XV_UNIT);
}

static XVal x_builtin_io_close(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "_runtime_io_close needs a handle");
  if (handle < 1 || handle > X_MAX_FILES) return x_rt_errmsg(11, "io.close: invalid handle");
  x_files_init();
  XFileSlot *slot = &x_files[handle - 1];
  if (!slot->used || slot->closed) return x_rt_errmsg(11, "io.close: handle is already closed");
  if (slot->kind == 1) {
    if (slot->owned) {
      if (!x_net_init()) { slot->closed = true; return x_net_error(x_net_last_error()); }
      if (slot->clearsock != X_INVALID_SOCKET) {
        X_CLOSE_SOCKET(slot->clearsock);
        slot->clearsock = X_INVALID_SOCKET;
      }
      if (slot->sock != (intptr_t)-1) {
#ifdef _WIN32
        if (closesocket((SOCKET)(uintptr_t)slot->sock) != 0) {
#else
        if (close((int)slot->sock) != 0) {
#endif
          slot->sock = (intptr_t)-1;
          slot->closed = true;
          return x_net_error(x_net_last_error());
        }
      }
      slot->sock = (intptr_t)-1;
    }
    slot->closed = true;
    return x_rt_result2(0, XV_UNIT);
  }
  if (slot->kind == 2) {
    if (slot->owned && slot->rawfd >= 0) {
      if (close(slot->rawfd) != 0) { slot->rawfd = -1; slot->closed = true; return x_net_error(errno); }
    }
    slot->rawfd = -1;
    slot->closed = true;
    return x_rt_result2(0, XV_UNIT);
  }
  if (slot->kind == 3) {
#ifdef _WIN32
    HPCON pc = slot->pty_pc;
    HANDLE h_in_r = slot->pty_in_r;
    HANDLE h_out_w = slot->pty_out_w;
    HANDLE h_in_w = slot->pty_in_w;
    HANDLE h_out_r = slot->pty_out_r;
    HANDLE h_process = slot->pty_process;
    slot->pty_pc = NULL;
    slot->pty_in_r = NULL;
    slot->pty_out_w = NULL;
    slot->pty_in_w = NULL;
    slot->pty_out_r = NULL;
    slot->pty_process = NULL;
    slot->closed = true;
    if (slot->owned) {
      x_gil_release();
      if (pc) ClosePseudoConsole(pc);
      x_gil_acquire();
      if (h_in_r) CloseHandle(h_in_r);
      if (h_out_w) CloseHandle(h_out_w);
      if (h_in_w) CloseHandle(h_in_w);
      if (h_out_r) CloseHandle(h_out_r);
      if (h_process) CloseHandle(h_process);
    }
    return x_rt_result2(0, XV_UNIT);
#else
    slot->closed = true;
    return x_rt_errmsg(7, "io.close: pty handle is not valid on this platform");
#endif
  }
  if (slot->owned) {
    if (slot->fp && fclose(slot->fp) != 0) {
      slot->fp = NULL;
      slot->closed = true;
      return x_rt_errno_error();
    }
    slot->fp = NULL;
  } else {
    if (slot->fp && fflush(slot->fp) != 0) {
      slot->closed = true;
      return x_rt_errno_error();
    }
  }
  slot->closed = true;
  return x_rt_result2(0, XV_UNIT);
}

static XVal x_builtin_io_is_closed(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "_runtime_io_is_closed needs a handle");
  x_files_init();
  if (handle < 1 || handle > X_MAX_FILES) return x_bool(true);
  XFileSlot *slot = &x_files[handle - 1];
  return x_bool(!slot->used || slot->closed);
}

/* Returns a 3-tuple (status, has_line: boolean, Bytes-without-line-ending). */
static XVal x_builtin_io_read_line(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "io.read_line needs a handle");
  XFileSlot *slot = x_file_slot(handle, false);
  if (!slot || (slot->kind == 0 && !slot->fp)) {
    bool old = x_gc_suppress;
    x_gc_suppress = true;
    const char *msg = "io.read_line: handle is closed or invalid";
    XVal vals[3] = { x_int(11), x_bool(false), x_make_string(msg, strlen(msg)) };
    XVal out = x_make_tuple(3, vals);
    x_gc_suppress = old;
    return out;
  }
  XBuf b = {0};
  int c = -1;
  bool saw_newline = false;
  bool read_failed = false;
  int read_err = 0;
  bool at_eof = false;
  if (slot->kind == 0) {
    while ((c = fgetc(slot->fp)) != EOF && c != '\n') {
      xbuf_putc(&b, (char)c);
    }
    if (c == '\n') saw_newline = true;
    if (c == EOF && ferror(slot->fp)) {
      read_err = errno ? errno : EIO;
      clearerr(slot->fp);
      read_failed = true;
    }
  } else {
    for (;;) {
      char ch = 0;
      int rc = 0;
      if (slot->kind == 1) {
        if (!x_net_init()) { read_failed = true; read_err = x_net_last_error(); break; }
#ifdef _WIN32
        rc = recv((SOCKET)(uintptr_t)slot->sock, &ch, 1, 0);
        if (rc == SOCKET_ERROR) { read_failed = true; read_err = x_net_last_error(); break; }
#else
        rc = (int)recv((int)slot->sock, &ch, 1, 0);
        if (rc < 0) { read_failed = true; read_err = errno; break; }
#endif
      } else {
        ssize_t rr = read(slot->rawfd, &ch, 1);
        if (rr < 0) { read_failed = true; read_err = errno; break; }
        rc = (int)rr;
      }
      if (rc == 0) { at_eof = true; break; }
      c = (unsigned char)ch;
      if (c == '\n') { saw_newline = true; break; }
      xbuf_putc(&b, (char)c);
    }
  }
  if (read_failed) {
    free(b.data);
    bool old = x_gc_suppress;
    x_gc_suppress = true;
    XVal errv = x_net_error(read_err);
    XVal msg = x_tuple_get(errv, 1);
    XVal statusv = x_tuple_get(errv, 0);
    XVal vals[3] = { statusv, x_bool(false), msg };
    XVal out = x_make_tuple(3, vals);
    x_gc_suppress = old;
    return out;
  }
  bool has_line = !((c == -1 || at_eof) && b.len == 0 && !saw_newline);
  if (saw_newline && b.len > 0 && b.data[b.len - 1] == '\r') b.len--;
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal bytes = x_rt_bytes_from_data(b.data ? b.data : "", b.len);
  XVal vals[3] = { x_int(0), x_bool(has_line), bytes };
  XVal out = x_make_tuple(3, vals);
  x_gc_suppress = old;
  free(b.data);
  return out;
}

static XVal x_builtin_fs_open(XVal path_v, XVal mode_v) {
  XStr *path = x_require_string(path_v, "filesystem.open needs a string path");
  XStr *mode = x_require_string(mode_v, "filesystem.open needs a string mode");
  char m[16];
  if (mode->len >= 14) return x_rt_errmsg(4, "filesystem.open: invalid open mode");
  size_t mlen = 0;
  bool has_b = false;
  for (size_t i = 0; i < mode->len; i++) {
    char ch = mode->data[i];
    if (ch == 'b') has_b = true;
    if (ch != 'r' && ch != 'w' && ch != 'a' && ch != '+' && ch != 'b' && ch != 'x')
      return x_rt_errmsg(4, "filesystem.open: invalid open mode");
    m[mlen++] = ch;
  }
  if (!has_b) m[mlen++] = 'b';
  m[mlen] = '\0';
  char *p = (char *)malloc(path->len + 1);
  if (!p) x_panic("out of memory");
  memcpy(p, path->data, path->len);
  p[path->len] = '\0';
  errno = 0;
  FILE *fp = x_rt_fopen_utf8(p, m);
  free(p);
  if (!fp) return x_rt_errno_error();
  x_files_init();
  int slot_index = -1;
  for (int i = 3; i < X_MAX_FILES; i++) {
    if (!x_files[i].used) { slot_index = i; break; }
  }
  if (slot_index < 0) {
    fclose(fp);
    return x_rt_errmsg(10, "filesystem.open: too many open files");
  }
  x_files[slot_index].fp = fp;
  x_files[slot_index].used = true;
  x_files[slot_index].owned = true;
  x_files[slot_index].closed = false;
  x_files[slot_index].kind = 0;
  x_files[slot_index].sock = (intptr_t)-1;
  x_files[slot_index].rawfd = -1;
  x_files[slot_index].clearsock = X_INVALID_SOCKET;
  return x_rt_result2(0, x_int((int64_t)slot_index + 1));
}

static XVal x_builtin_fs_read_all(XVal path_v) {
  XStr *path = x_require_string(path_v, "filesystem.read_bytes needs a string path");
  char *p = (char *)malloc(path->len + 1);
  if (!p) x_panic("out of memory");
  memcpy(p, path->data, path->len);
  p[path->len] = '\0';
  errno = 0;
  FILE *fp = x_rt_fopen_utf8(p, "rb");
  free(p);
  if (!fp) return x_rt_errno_error();
  XBuf b = {0};
  char tmp[8192];
  for (;;) {
    size_t got = fread(tmp, 1, sizeof tmp, fp);
    if (got > 0) xbuf_putn(&b, tmp, got);
    if (got < sizeof tmp) {
      if (ferror(fp)) {
        int err = errno ? errno : EIO;
        fclose(fp);
        free(b.data);
        return x_rt_errmsg(x_rt_status_from_errno(err), strerror(err));
      }
      break;
    }
  }
  fclose(fp);
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal data = x_rt_bytes_from_data(b.data ? b.data : "", b.len);
  XVal out = x_rt_result2(0, data);
  x_gc_suppress = old;
  free(b.data);
  return out;
}

static XVal x_builtin_fs_write_all(XVal path_v, XVal bytes_v, XVal append_v) {
  XStr *path = x_require_string(path_v, "filesystem.write_bytes needs a string path");
  XBuilder *b = x_require_bytes(bytes_v, "filesystem.write_bytes needs Bytes");
  bool append = x_bool_req(append_v, "filesystem.write_bytes needs a boolean append flag");
  char *p = (char *)malloc(path->len + 1);
  if (!p) x_panic("out of memory");
  memcpy(p, path->data, path->len);
  p[path->len] = '\0';
  errno = 0;
  FILE *fp = x_rt_fopen_utf8(p, append ? "ab" : "wb");
  free(p);
  if (!fp) return x_rt_errno_error();
  size_t wrote = b->len ? fwrite(b->data, 1, b->len, fp) : 0;
  bool failed = (wrote != b->len) || (fflush(fp) != 0);
  int err = errno;
  if (fclose(fp) != 0 && !failed) { failed = true; err = errno; }
  if (failed) return x_rt_errmsg(x_rt_status_from_errno(err ? err : EIO), strerror(err ? err : EIO));
  return x_rt_result2(0, XV_UNIT);
}

static XVal x_builtin_fs_exists(XVal path_v) {
  XStr *path = x_require_string(path_v, "filesystem.exists needs a string path");
  char *p = (char *)malloc(path->len + 1);
  if (!p) x_panic("out of memory");
  memcpy(p, path->data, path->len);
  p[path->len] = '\0';
#ifdef _WIN32
  wchar_t *w = x_rt_wide_from_utf8(p);
  free(p);
  if (!w) return x_bool(false);
  DWORD attrs = GetFileAttributesW(w);
  free(w);
  return x_bool(attrs != INVALID_FILE_ATTRIBUTES);
#else
  struct stat st;
  int rc = stat(p, &st);
  free(p);
  return x_bool(rc == 0);
#endif
}

static XVal x_builtin_fs_metadata(XVal path_v) {
  XStr *path = x_require_string(path_v, "filesystem.metadata needs a string path");
  char *p = (char *)malloc(path->len + 1);
  if (!p) x_panic("out of memory");
  memcpy(p, path->data, path->len);
  p[path->len] = '\0';
  int64_t size = 0;
  bool is_file = false;
  bool is_dir = false;
  int64_t mtime_ns = 0;
#ifdef _WIN32
  wchar_t *w = x_rt_wide_from_utf8(p);
  free(p);
  if (!w) return x_rt_errmsg(4, "filesystem.metadata: invalid UTF-8 path");
  struct _stat64 st;
  errno = 0;
  int rc = _wstat64(w, &st);
  free(w);
  if (rc != 0) return x_rt_errno_error();
  size = (int64_t)st.st_size;
  is_file = (st.st_mode & _S_IFREG) != 0;
  is_dir = (st.st_mode & _S_IFDIR) != 0;
  mtime_ns = (int64_t)st.st_mtime * 1000000000LL;
#else
  struct stat st;
  errno = 0;
  int rc = stat(p, &st);
  free(p);
  if (rc != 0) return x_rt_errno_error();
  size = (int64_t)st.st_size;
  is_file = S_ISREG(st.st_mode);
  is_dir = S_ISDIR(st.st_mode);
  mtime_ns = (int64_t)st.st_mtime * 1000000000LL;
#endif
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal vals[4] = { x_int(size), x_bool(is_file), x_bool(is_dir), x_int(mtime_ns) };
  XVal info = x_make_tuple(4, vals);
  XVal out = x_rt_result2(0, info);
  x_gc_suppress = old;
  return out;
}

static XVal x_builtin_fs_list_directory(XVal path_v) {
  XStr *path = x_require_string(path_v, "filesystem.list_directory needs a string path");
  char *p = (char *)malloc(path->len + 1);
  if (!p) x_panic("out of memory");
  memcpy(p, path->data, path->len);
  p[path->len] = '\0';
  XVal *entries = NULL;
  size_t count = 0, cap = 0;
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  int status = 0;
  char errbuf[256] = {0};
#ifdef _WIN32
  wchar_t *wdir = x_rt_wide_from_utf8(p);
  free(p);
  if (!wdir) { x_gc_suppress = old; return x_rt_errmsg(4, "filesystem.list_directory: invalid UTF-8 path"); }
  size_t wlen = wcslen(wdir);
  wchar_t *pattern = (wchar_t *)malloc((wlen + 3) * sizeof(wchar_t));
  if (!pattern) { free(wdir); x_gc_suppress = old; x_panic("out of memory"); }
  memcpy(pattern, wdir, wlen * sizeof(wchar_t));
  if (wlen > 0 && (wdir[wlen - 1] == L'\\' || wdir[wlen - 1] == L'/')) {
    pattern[wlen] = L'*'; pattern[wlen + 1] = 0;
  } else {
    pattern[wlen] = L'\\'; pattern[wlen + 1] = L'*'; pattern[wlen + 2] = 0;
  }
  WIN32_FIND_DATAW data;
  HANDLE h = FindFirstFileW(pattern, &data);
  free(pattern);
  free(wdir);
  if (h == INVALID_HANDLE_VALUE) {
    DWORD werr = GetLastError();
    status = x_rt_status_from_winerror(werr);
    snprintf(errbuf, sizeof errbuf, "list_directory failed (error %lu)", (unsigned long)werr);
  } else {
    do {
      if (wcscmp(data.cFileName, L".") == 0 || wcscmp(data.cFileName, L"..") == 0) continue;
      char *name = x_rt_utf8_from_wide(data.cFileName);
      if (!name) continue;
      bool is_dir = (data.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) != 0;
      XVal tvals[3] = { x_make_string(name, strlen(name)), x_bool(!is_dir), x_bool(is_dir) };
      free(name);
      if (count == cap) {
        cap = cap ? cap * 2 : 32;
        XVal *ne = (XVal *)realloc(entries, cap * sizeof(XVal));
        if (!ne) { x_panic("out of memory"); }
        entries = ne;
      }
      entries[count++] = x_make_tuple(3, tvals);
    } while (FindNextFileW(h, &data));
    FindClose(h);
  }
#else
  DIR *dir = opendir(p);
  free(p);
  if (!dir) {
    status = x_rt_status_from_errno(errno);
    snprintf(errbuf, sizeof errbuf, "%s", strerror(errno));
  } else {
    struct dirent *de;
    while ((de = readdir(dir)) != NULL) {
      if (strcmp(de->d_name, ".") == 0 || strcmp(de->d_name, "..") == 0) continue;
      if (count == cap) {
        cap = cap ? cap * 2 : 32;
        XVal *ne = (XVal *)realloc(entries, cap * sizeof(XVal));
        if (!ne) { closedir(dir); x_panic("out of memory"); }
        entries = ne;
      }
      entries[count++] = x_make_string(de->d_name, strlen(de->d_name));
      /* POSIX: tuple will be built below with stat on demand? keep simple: name only isn't compatible; mark file */
    }
    closedir(dir);
    /* Rebuild tuples with stat info. */
    for (size_t i = 0; i < count; i++) {
      XStr *ns = x_require_string(entries[i], "internal");
      size_t plen = path->len;
      char *full = (char *)malloc(plen + ns->len + 2);
      if (!full) x_panic("out of memory");
      memcpy(full, path->data, plen);
      if (plen > 0 && full[plen - 1] != '/') full[plen++] = '/';
      memcpy(full + plen, ns->data, ns->len);
      full[plen + ns->len] = '\0';
      struct stat st;
      bool ok = stat(full, &st) == 0;
      bool is_dir = ok && S_ISDIR(st.st_mode);
      bool is_file = ok && S_ISREG(st.st_mode);
      free(full);
      XVal tvals[3] = { entries[i], x_bool(is_file), x_bool(is_dir) };
      entries[i] = x_make_tuple(3, tvals);
    }
  }
#endif
  XVal out;
  if (status != 0) {
    out = x_rt_errmsg(status, errbuf[0] ? errbuf : "filesystem.list_directory failed");
  } else {
    XVal list = x_make_list((int)count, count ? entries : NULL);
    out = x_rt_result2(0, list);
  }
  x_gc_suppress = old;
  free(entries);
  return out;
}

static XVal x_builtin_fs_create_directory(XVal path_v) {
  XStr *path = x_require_string(path_v, "filesystem.create_directory needs a string path");
  char *p = (char *)malloc(path->len + 1);
  if (!p) x_panic("out of memory");
  memcpy(p, path->data, path->len);
  p[path->len] = '\0';
#ifdef _WIN32
  wchar_t *w = x_rt_wide_from_utf8(p);
  free(p);
  if (!w) return x_rt_errmsg(4, "filesystem.create_directory: invalid UTF-8 path");
  int rc = _wmkdir(w);
  free(w);
#else
  int rc = mkdir(p, 0777);
  free(p);
#endif
  if (rc != 0) return x_rt_errno_error();
  return x_rt_result2(0, XV_UNIT);
}

static XVal x_builtin_fs_create_directories(XVal path_v) {
  XStr *path = x_require_string(path_v, "filesystem.create_directories needs a string path");
  char *p = (char *)malloc(path->len + 1);
  if (!p) x_panic("out of memory");
  memcpy(p, path->data, path->len);
  p[path->len] = '\0';
  for (size_t i = 1; i <= path->len; i++) {
    if (i == path->len || path->data[i] == '/' || path->data[i] == '\\') {
      if (i == path->len || path->data[i] == '/' || path->data[i] == '\\') {
        char saved = p[i];
        p[i] = '\0';
        if (p[0] != '\0') {
#ifdef _WIN32
          wchar_t *w = x_rt_wide_from_utf8(p);
          if (w) {
            if (_wmkdir(w) != 0) {
              int err = errno;
              if (err != EEXIST) {
                free(w);
                XVal out = x_rt_errmsg(x_rt_status_from_errno(err), strerror(err));
                free(p);
                return out;
              }
            }
            free(w);
          }
#else
          if (mkdir(p, 0777) != 0) {
            int err = errno;
            if (err != EEXIST) {
              XVal out = x_rt_errmsg(x_rt_status_from_errno(err), strerror(err));
              free(p);
              return out;
            }
          }
#endif
        }
        p[i] = saved;
      }
    }
  }
  free(p);
  return x_rt_result2(0, XV_UNIT);
}

static XVal x_builtin_fs_remove_file(XVal path_v) {
  XStr *path = x_require_string(path_v, "filesystem.remove_file needs a string path");
  char *p = (char *)malloc(path->len + 1);
  if (!p) x_panic("out of memory");
  memcpy(p, path->data, path->len);
  p[path->len] = '\0';
#ifdef _WIN32
  wchar_t *w = x_rt_wide_from_utf8(p);
  free(p);
  if (!w) return x_rt_errmsg(4, "filesystem.remove_file: invalid UTF-8 path");
  int rc = _wremove(w);
  free(w);
#else
  int rc = remove(p);
  free(p);
#endif
  if (rc != 0) return x_rt_errno_error();
  return x_rt_result2(0, XV_UNIT);
}

static XVal x_builtin_fs_remove_directory(XVal path_v) {
  XStr *path = x_require_string(path_v, "filesystem.remove_directory needs a string path");
  char *p = (char *)malloc(path->len + 1);
  if (!p) x_panic("out of memory");
  memcpy(p, path->data, path->len);
  p[path->len] = '\0';
#ifdef _WIN32
  wchar_t *w = x_rt_wide_from_utf8(p);
  free(p);
  if (!w) return x_rt_errmsg(4, "filesystem.remove_directory: invalid UTF-8 path");
  int rc = _wrmdir(w);
  free(w);
#else
  int rc = rmdir(p);
  free(p);
#endif
  if (rc != 0) return x_rt_errno_error();
  return x_rt_result2(0, XV_UNIT);
}

static XVal x_builtin_fs_rename(XVal old_v, XVal new_v) {
  XStr *old_path = x_require_string(old_v, "filesystem.rename needs string paths");
  XStr *new_path = x_require_string(new_v, "filesystem.rename needs string paths");
  char *a = (char *)malloc(old_path->len + 1);
  char *b = (char *)malloc(new_path->len + 1);
  if (!a || !b) x_panic("out of memory");
  memcpy(a, old_path->data, old_path->len); a[old_path->len] = '\0';
  memcpy(b, new_path->data, new_path->len); b[new_path->len] = '\0';
#ifdef _WIN32
  wchar_t *wa = x_rt_wide_from_utf8(a), *wb = x_rt_wide_from_utf8(b);
  free(a); free(b);
  if (!wa || !wb) { free(wa); free(wb); return x_rt_errmsg(4, "filesystem.rename: invalid UTF-8 path"); }
  errno = 0;
  int rc = _wrename(wa, wb);
  free(wa); free(wb);
#else
  errno = 0;
  int rc = rename(a, b);
  free(a); free(b);
#endif
  if (rc != 0) return x_rt_errno_error();
  return x_rt_result2(0, XV_UNIT);
}

static XVal x_builtin_fs_temp_directory(void) {
  const char *td = getenv("TMPDIR");
  if (!td || !*td) td = getenv("TEMP");
  if (!td || !*td) td = getenv("TMP");
#ifdef _WIN32
  if (!td || !*td) td = ".";
#else
  if (!td || !*td) td = "/tmp";
#endif
  return x_make_string(td, strlen(td));
}

/* ---- Links, permissions, timestamps and path resolution ---- */

static char *x_rt_cstr_from_xval(XVal v, const char *what) {
  XStr *s = x_require_string(v, what);
  char *p = (char *)malloc(s->len + 1);
  if (!p) x_panic("out of memory");
  memcpy(p, s->data, s->len);
  p[s->len] = '\0';
  return p;
}

#ifdef _WIN32
#ifndef FSCTL_GET_REPARSE_POINT
#define FSCTL_GET_REPARSE_POINT 0x000900A8
#endif
#ifndef IO_REPARSE_TAG_SYMLINK
#define IO_REPARSE_TAG_SYMLINK 0xA000000CUL
#endif
#ifndef IO_REPARSE_TAG_MOUNT_POINT
#define IO_REPARSE_TAG_MOUNT_POINT 0xA0000003UL
#endif
#ifndef SYMBOLIC_LINK_FLAG_ALLOW_UNPRIVILEGED_CREATE
#define SYMBOLIC_LINK_FLAG_ALLOW_UNPRIVILEGED_CREATE 0x2
#endif
#ifndef FILE_READ_ATTRIBUTES
#define FILE_READ_ATTRIBUTES 0x0080
#endif
#endif

static XVal x_builtin_fs_symlink(XVal target_v, XVal link_v) {
  XStr *target = x_require_string(target_v, "filesystem.symlink needs string paths");
  XStr *link = x_require_string(link_v, "filesystem.symlink needs string paths");
  char *t = (char *)malloc(target->len + 1);
  char *l = (char *)malloc(link->len + 1);
  if (!t || !l) x_panic("out of memory");
  memcpy(t, target->data, target->len); t[target->len] = '\0';
  memcpy(l, link->data, link->len); l[link->len] = '\0';
#ifdef _WIN32
  wchar_t *wt = x_rt_wide_from_utf8(t);
  wchar_t *wl = x_rt_wide_from_utf8(l);
  free(t); free(l);
  if (!wt || !wl) { free(wt); free(wl); return x_rt_errmsg(4, "filesystem.symlink: invalid UTF-8 path"); }
  DWORD flags = 0;
  DWORD attrs = GetFileAttributesW(wt);
  if (attrs != INVALID_FILE_ATTRIBUTES && (attrs & FILE_ATTRIBUTE_DIRECTORY)) flags |= SYMBOLIC_LINK_FLAG_DIRECTORY;
  DWORD want = flags | SYMBOLIC_LINK_FLAG_ALLOW_UNPRIVILEGED_CREATE;
  if (!CreateSymbolicLinkW(wl, wt, want)) {
    DWORD e1 = GetLastError();
    if (!(e1 == ERROR_INVALID_PARAMETER && CreateSymbolicLinkW(wl, wt, flags))) {
      free(wt); free(wl);
      return x_rt_windows_error(e1);
    }
  }
  free(wt); free(wl);
#else
  errno = 0;
  int rc = symlink(t, l);
  int err = errno;
  free(t); free(l);
  if (rc != 0) { errno = err; return x_rt_errno_error(); }
#endif
  return x_rt_result2(0, XV_UNIT);
}

static XVal x_builtin_fs_readlink(XVal path_v) {
  char *p = x_rt_cstr_from_xval(path_v, "filesystem.readlink needs a string path");
#ifdef _WIN32
  wchar_t *w = x_rt_wide_from_utf8(p);
  free(p);
  if (!w) return x_rt_errmsg(4, "filesystem.readlink: invalid UTF-8 path");
  HANDLE h = CreateFileW(w, FILE_READ_ATTRIBUTES,
                         FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                         NULL, OPEN_EXISTING,
                         FILE_FLAG_OPEN_REPARSE_POINT | FILE_FLAG_BACKUP_SEMANTICS, NULL);
  DWORD open_err = (h == INVALID_HANDLE_VALUE) ? GetLastError() : 0;
  free(w);
  if (h == INVALID_HANDLE_VALUE) return x_rt_windows_error(open_err);
  unsigned char buf[16384];
  DWORD got = 0;
  BOOL ok = DeviceIoControl(h, FSCTL_GET_REPARSE_POINT, NULL, 0, buf, sizeof buf, &got, NULL);
  DWORD io_err = ok ? 0 : GetLastError();
  CloseHandle(h);
  if (!ok) return x_rt_windows_error(io_err);
  if (got < 16) return x_rt_errmsg(4, "filesystem.readlink: path is not a symbolic link");
  ULONG tag = 0;
  memcpy(&tag, buf, sizeof tag);
  if (tag != IO_REPARSE_TAG_SYMLINK && tag != IO_REPARSE_TAG_MOUNT_POINT)
    return x_rt_errmsg(4, "filesystem.readlink: path is not a symbolic link");
  USHORT sub_off = 0, sub_len = 0, print_off = 0, print_len = 0;
  memcpy(&sub_off, buf + 8, 2);
  memcpy(&sub_len, buf + 10, 2);
  memcpy(&print_off, buf + 12, 2);
  memcpy(&print_len, buf + 14, 2);
  size_t path_base = (tag == IO_REPARSE_TAG_SYMLINK) ? 20 : 16;
  USHORT off = print_len > 0 ? print_off : sub_off;
  USHORT len = print_len > 0 ? print_len : sub_len;
  if (len == 0 || path_base + (size_t)off + (size_t)len > (size_t)got || path_base + (size_t)off + (size_t)len > sizeof buf)
    return x_rt_errmsg(4, "filesystem.readlink: invalid reparse data");
  wchar_t wpath[2048];
  size_t nchars = (size_t)len / 2;
  if (nchars >= sizeof wpath / sizeof wpath[0]) nchars = sizeof wpath / sizeof wpath[0] - 1;
  memcpy(wpath, buf + path_base + off, nchars * 2);
  wpath[nchars] = 0;
  wchar_t *start = wpath;
  if (nchars >= 4 && wcsncmp(wpath, L"\\??\\", 4) == 0) start = wpath + 4;
  char *utf8 = x_rt_utf8_from_wide(start);
  if (!utf8) return x_rt_errmsg(4, "filesystem.readlink: cannot decode link target");
  XVal out = x_rt_result2(0, x_make_string(utf8, strlen(utf8)));
  free(utf8);
  return out;
#else
  size_t cap = 256;
  char *buf = (char *)malloc(cap);
  if (!buf) { free(p); x_panic("out of memory"); }
  for (;;) {
    ssize_t n = readlink(p, buf, cap);
    if (n < 0) {
      int err = errno;
      free(buf);
      free(p);
      errno = err;
      return x_rt_errno_error();
    }
    if ((size_t)n < cap) {
      XVal out = x_rt_result2(0, x_make_string(buf, (size_t)n));
      free(buf);
      free(p);
      return out;
    }
    cap *= 2;
    char *nb = (char *)realloc(buf, cap);
    if (!nb) { free(buf); free(p); x_panic("out of memory"); }
    buf = nb;
  }
#endif
}

static XVal x_builtin_fs_hard_link(XVal existing_v, XVal new_v) {
  char *existing = x_rt_cstr_from_xval(existing_v, "filesystem.hard_link needs string paths");
  char *newp = x_rt_cstr_from_xval(new_v, "filesystem.hard_link needs string paths");
#ifdef _WIN32
  wchar_t *we = x_rt_wide_from_utf8(existing);
  wchar_t *wn = x_rt_wide_from_utf8(newp);
  free(existing); free(newp);
  if (!we || !wn) { free(we); free(wn); return x_rt_errmsg(4, "filesystem.hard_link: invalid UTF-8 path"); }
  BOOL ok = CreateHardLinkW(wn, we, NULL);
  DWORD err = ok ? 0 : GetLastError();
  free(we); free(wn);
  if (!ok) return x_rt_windows_error(err);
#else
  errno = 0;
  int rc = link(existing, newp);
  int err = errno;
  free(existing); free(newp);
  if (rc != 0) { errno = err; return x_rt_errno_error(); }
#endif
  return x_rt_result2(0, XV_UNIT);
}

/* Link metadata without following symlinks:
   Result<(size, is_file, is_dir, mtime_ns, is_symlink)> */
static XVal x_builtin_fs_lstat(XVal path_v) {
  char *p = x_rt_cstr_from_xval(path_v, "filesystem.lstat needs a string path");
  int64_t size = 0;
  bool is_file = false, is_dir = false, is_symlink = false;
  int64_t mtime_ns = 0;
#ifdef _WIN32
  wchar_t *w = x_rt_wide_from_utf8(p);
  free(p);
  if (!w) return x_rt_errmsg(4, "filesystem.lstat: invalid UTF-8 path");
  HANDLE h = CreateFileW(w, FILE_READ_ATTRIBUTES,
                         FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                         NULL, OPEN_EXISTING,
                         FILE_FLAG_OPEN_REPARSE_POINT | FILE_FLAG_BACKUP_SEMANTICS, NULL);
  DWORD open_err = (h == INVALID_HANDLE_VALUE) ? GetLastError() : 0;
  free(w);
  if (h == INVALID_HANDLE_VALUE) return x_rt_windows_error(open_err);
  BY_HANDLE_FILE_INFORMATION hinfo;
  BOOL ok = GetFileInformationByHandle(h, &hinfo);
  DWORD info_err = ok ? 0 : GetLastError();
  if (ok) {
    size = (int64_t)(((uint64_t)hinfo.nFileSizeHigh << 32) | (uint64_t)hinfo.nFileSizeLow);
    if ((hinfo.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT) != 0) {
      unsigned char rbuf[1024];
      DWORD got = 0;
      if (DeviceIoControl(h, FSCTL_GET_REPARSE_POINT, NULL, 0, rbuf, sizeof rbuf, &got, NULL) && got >= 4) {
        ULONG tag = 0;
        memcpy(&tag, rbuf, sizeof tag);
        if (tag == IO_REPARSE_TAG_SYMLINK) is_symlink = true;
      }
    }
    if (!is_symlink) {
      is_dir = (hinfo.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) != 0;
      is_file = !is_dir;
    }
    int64_t ft = ((int64_t)hinfo.ftLastWriteTime.dwHighDateTime << 32) | (int64_t)hinfo.ftLastWriteTime.dwLowDateTime;
    mtime_ns = (ft - 116444736000000000LL) * 100LL;
  }
  CloseHandle(h);
  if (!ok) return x_rt_windows_error(info_err);
#else
  struct stat st;
  errno = 0;
  int rc = lstat(p, &st);
  int err = errno;
  free(p);
  if (rc != 0) { errno = err; return x_rt_errno_error(); }
  size = (int64_t)st.st_size;
  is_symlink = S_ISLNK(st.st_mode);
  is_file = !is_symlink && S_ISREG(st.st_mode);
  is_dir = !is_symlink && S_ISDIR(st.st_mode);
  mtime_ns = (int64_t)st.st_mtim.tv_sec * 1000000000LL + (int64_t)st.st_mtim.tv_nsec;
#endif
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal vals[5] = { x_int(size), x_bool(is_file), x_bool(is_dir), x_int(mtime_ns), x_bool(is_symlink) };
  XVal info = x_make_tuple(5, vals);
  XVal out = x_rt_result2(0, info);
  x_gc_suppress = old;
  return out;
}

static XVal x_builtin_fs_chmod(XVal path_v, XVal mode_v) {
  char *p = x_rt_cstr_from_xval(path_v, "filesystem.chmod needs a string path");
  int64_t mode = x_int_arg(mode_v, "filesystem.chmod needs an integer mode");
#ifdef _WIN32
  wchar_t *w = x_rt_wide_from_utf8(p);
  free(p);
  if (!w) return x_rt_errmsg(4, "filesystem.chmod: invalid UTF-8 path");
  DWORD attrs = GetFileAttributesW(w);
  if (attrs == INVALID_FILE_ATTRIBUTES) {
    DWORD err = GetLastError();
    free(w);
    return x_rt_windows_error(err);
  }
  if ((mode & 0200) != 0) attrs &= ~(DWORD)FILE_ATTRIBUTE_READONLY;
  else attrs |= (DWORD)FILE_ATTRIBUTE_READONLY;
  BOOL ok = SetFileAttributesW(w, attrs);
  DWORD err = ok ? 0 : GetLastError();
  free(w);
  if (!ok) return x_rt_windows_error(err);
#else
  int rc = chmod(p, (mode_t)mode);
  int err = errno;
  free(p);
  if (rc != 0) { errno = err; return x_rt_errno_error(); }
#endif
  return x_rt_result2(0, XV_UNIT);
}

#ifdef _WIN32
static FILETIME x_rt_filetime_from_ns(int64_t ns) {
  FILETIME ft;
  if (ns < 0) {
    ft.dwLowDateTime = 0xFFFFFFFFu;
    ft.dwHighDateTime = 0xFFFFFFFFu;
    return ft;
  }
  int64_t ticks = ns / 100 + 116444736000000000LL;
  ft.dwLowDateTime = (DWORD)((uint64_t)ticks & 0xFFFFFFFFULL);
  ft.dwHighDateTime = (DWORD)((uint64_t)ticks >> 32);
  return ft;
}
#endif

/* Sets access and modification timestamps; a negative timestamp leaves that
   timestamp unchanged.  Timestamps are nanoseconds since the Unix epoch. */
static XVal x_builtin_fs_utime(XVal path_v, XVal atime_v, XVal mtime_v) {
  char *p = x_rt_cstr_from_xval(path_v, "filesystem.utime needs a string path");
  int64_t atime_ns = x_int_arg(atime_v, "filesystem.utime needs an access time in nanoseconds");
  int64_t mtime_ns = x_int_arg(mtime_v, "filesystem.utime needs a modification time in nanoseconds");
#ifdef _WIN32
  wchar_t *w = x_rt_wide_from_utf8(p);
  free(p);
  if (!w) return x_rt_errmsg(4, "filesystem.utime: invalid UTF-8 path");
  HANDLE h = CreateFileW(w, FILE_WRITE_ATTRIBUTES,
                         FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                         NULL, OPEN_EXISTING, FILE_FLAG_BACKUP_SEMANTICS, NULL);
  DWORD open_err = (h == INVALID_HANDLE_VALUE) ? GetLastError() : 0;
  free(w);
  if (h == INVALID_HANDLE_VALUE) return x_rt_windows_error(open_err);
  FILETIME at = x_rt_filetime_from_ns(atime_ns);
  FILETIME mt = x_rt_filetime_from_ns(mtime_ns);
  BOOL ok = SetFileTime(h, NULL, &at, &mt);
  DWORD err = ok ? 0 : GetLastError();
  CloseHandle(h);
  if (!ok) return x_rt_windows_error(err);
#else
  struct timespec ts[2];
  if (atime_ns < 0) { ts[0].tv_sec = 0; ts[0].tv_nsec = UTIME_OMIT; }
  else { ts[0].tv_sec = (time_t)(atime_ns / 1000000000LL); ts[0].tv_nsec = (long)(atime_ns % 1000000000LL); }
  if (mtime_ns < 0) { ts[1].tv_sec = 0; ts[1].tv_nsec = UTIME_OMIT; }
  else { ts[1].tv_sec = (time_t)(mtime_ns / 1000000000LL); ts[1].tv_nsec = (long)(mtime_ns % 1000000000LL); }
  int rc = utimensat(AT_FDCWD, p, ts, 0);
  int err = errno;
  free(p);
  if (rc != 0) { errno = err; return x_rt_errno_error(); }
#endif
  return x_rt_result2(0, XV_UNIT);
}

static XVal x_builtin_fs_truncate(XVal path_v, XVal size_v) {
  char *p = x_rt_cstr_from_xval(path_v, "filesystem.truncate needs a string path");
  int64_t size = x_int_arg(size_v, "filesystem.truncate needs an integer size");
  if (size < 0) { free(p); return x_rt_errmsg(4, "filesystem.truncate: size must not be negative"); }
#ifdef _WIN32
  wchar_t *w = x_rt_wide_from_utf8(p);
  free(p);
  if (!w) return x_rt_errmsg(4, "filesystem.truncate: invalid UTF-8 path");
  HANDLE h = CreateFileW(w, GENERIC_WRITE,
                         FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                         NULL, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, NULL);
  DWORD open_err = (h == INVALID_HANDLE_VALUE) ? GetLastError() : 0;
  free(w);
  if (h == INVALID_HANDLE_VALUE) return x_rt_windows_error(open_err);
  LARGE_INTEGER li;
  li.QuadPart = size;
  BOOL ok = SetFilePointerEx(h, li, NULL, FILE_BEGIN) && SetEndOfFile(h);
  DWORD err = ok ? 0 : GetLastError();
  CloseHandle(h);
  if (!ok) return x_rt_windows_error(err);
#else
  int rc = truncate(p, (off_t)size);
  int err = errno;
  free(p);
  if (rc != 0) { errno = err; return x_rt_errno_error(); }
#endif
  return x_rt_result2(0, XV_UNIT);
}

/* Resolves the canonical absolute path, following symbolic links. */
static XVal x_builtin_fs_canonicalize(XVal path_v) {
  char *p = x_rt_cstr_from_xval(path_v, "filesystem.canonicalize needs a string path");
#ifdef _WIN32
  wchar_t *w = x_rt_wide_from_utf8(p);
  free(p);
  if (!w) return x_rt_errmsg(4, "filesystem.canonicalize: invalid UTF-8 path");
  HANDLE h = CreateFileW(w, FILE_READ_ATTRIBUTES,
                         FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                         NULL, OPEN_EXISTING, FILE_FLAG_BACKUP_SEMANTICS, NULL);
  DWORD open_err = (h == INVALID_HANDLE_VALUE) ? GetLastError() : 0;
  free(w);
  if (h == INVALID_HANDLE_VALUE) return x_rt_windows_error(open_err);
  wchar_t buf[4096];
  DWORD n = GetFinalPathNameByHandleW(h, buf, (DWORD)(sizeof buf / sizeof buf[0]), FILE_NAME_NORMALIZED | VOLUME_NAME_DOS);
  DWORD path_err = (n == 0) ? GetLastError() : 0;
  CloseHandle(h);
  if (n == 0) return x_rt_windows_error(path_err);
  if (n >= (DWORD)(sizeof buf / sizeof buf[0])) return x_rt_errmsg(6, "filesystem.canonicalize: path is too long");
  wchar_t *start = buf;
  wchar_t unc[4096];
  if (wcsncmp(buf, L"\\\\?\\UNC\\", 8) == 0) {
    unc[0] = L'\\'; unc[1] = L'\\';
    size_t rest = wcslen(buf + 8);
    if (rest > 4093) rest = 4093;
    memcpy(unc + 2, buf + 8, rest * sizeof(wchar_t));
    unc[2 + rest] = 0;
    start = unc;
  } else if (wcsncmp(buf, L"\\\\?\\", 4) == 0) {
    start = buf + 4;
  }
  char *utf8 = x_rt_utf8_from_wide(start);
  if (!utf8) return x_rt_errmsg(4, "filesystem.canonicalize: cannot decode path");
  XVal out = x_rt_result2(0, x_make_string(utf8, strlen(utf8)));
  free(utf8);
  return out;
#else
  errno = 0;
  char *resolved = realpath(p, NULL);
  int err = errno;
  free(p);
  if (!resolved) { errno = err; return x_rt_errno_error(); }
  XVal out = x_rt_result2(0, x_make_string(resolved, strlen(resolved)));
  free(resolved);
  return out;
#endif
}

/* Lexically absolutizes a path against the current working directory
   (without resolving symbolic links or normalizing `..`). */
static XVal x_builtin_fs_absolute(XVal path_v) {
  char *p = x_rt_cstr_from_xval(path_v, "filesystem.absolute needs a string path");
#ifdef _WIN32
  wchar_t *w = x_rt_wide_from_utf8(p);
  free(p);
  if (!w) return x_rt_errmsg(4, "filesystem.absolute: invalid UTF-8 path");
  DWORD need = GetFullPathNameW(w, 0, NULL, NULL);
  if (need == 0) {
    DWORD err = GetLastError();
    free(w);
    return x_rt_windows_error(err);
  }
  wchar_t *buf = (wchar_t *)malloc(((size_t)need + 1) * sizeof(wchar_t));
  if (!buf) { free(w); x_panic("out of memory"); }
  DWORD n = GetFullPathNameW(w, need + 1, buf, NULL);
  DWORD err = (n == 0) ? GetLastError() : 0;
  free(w);
  if (n == 0 || n > need) {
    free(buf);
    if (n == 0) return x_rt_windows_error(err);
    return x_rt_errmsg(6, "filesystem.absolute: path is too long");
  }
  char *utf8 = x_rt_utf8_from_wide(buf);
  free(buf);
  if (!utf8) return x_rt_errmsg(4, "filesystem.absolute: cannot decode path");
  XVal out = x_rt_result2(0, x_make_string(utf8, strlen(utf8)));
  free(utf8);
  return out;
#else
  if (p[0] == '/') {
    XVal out = x_rt_result2(0, x_make_string(p, strlen(p)));
    free(p);
    return out;
  }
  char cwd[4096];
  if (!getcwd(cwd, sizeof cwd)) {
    int err = errno;
    free(p);
    errno = err;
    return x_rt_errno_error();
  }
  size_t cl = strlen(cwd), pl = strlen(p);
  char *joined = (char *)malloc(cl + 1 + pl + 1);
  if (!joined) x_panic("out of memory");
  memcpy(joined, cwd, cl);
  joined[cl] = '/';
  memcpy(joined + cl + 1, p, pl + 1);
  free(p);
  XVal out = x_rt_result2(0, x_make_string(joined, cl + 1 + pl));
  free(joined);
  return out;
#endif
}

/* ---- OS environment and process information ---- */

static char *x_rt_getenv_alloc(const char *name, bool *found) {
  *found = false;
#ifdef _WIN32
  wchar_t *wn = x_rt_wide_from_utf8(name);
  if (!wn) return NULL;
  DWORD n = GetEnvironmentVariableW(wn, NULL, 0);
  if (n == 0) {
    DWORD err = GetLastError();
    free(wn);
    if (err == ERROR_ENVVAR_NOT_FOUND) return NULL;
    char *empty = (char *)malloc(1);
    if (empty) empty[0] = '\0';
    *found = true;
    return empty;
  }
  wchar_t *wv = (wchar_t *)malloc((size_t)(n + 1) * sizeof(wchar_t));
  if (!wv) { free(wn); return NULL; }
  DWORD got = GetEnvironmentVariableW(wn, wv, n + 1);
  free(wn);
  if (got == 0 || got > n) { free(wv); return NULL; }
  char *out = x_rt_utf8_from_wide(wv);
  free(wv);
  if (!out) return NULL;
  *found = true;
  return out;
#else
  const char *v = getenv(name);
  if (!v) return NULL;
  char *copy = (char *)malloc(strlen(v) + 1);
  if (!copy) return NULL;
  strcpy(copy, v);
  *found = true;
  return copy;
#endif
}

static XVal x_builtin_os_program_name(void) {
  if (x_argc > 0 && x_argv[0]) return x_make_string(x_argv[0], strlen(x_argv[0]));
  return x_make_string("", 0);
}

static XVal x_builtin_os_arguments(void) {
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  int count = x_argc > 1 ? x_argc - 1 : 0;
  XVal *vals = NULL;
  if (count > 0) {
    vals = (XVal *)malloc((size_t)count * sizeof(XVal));
    if (!vals) x_panic("out of memory");
    for (int i = 0; i < count; i++) {
      const char *arg = x_argv[i + 1] ? x_argv[i + 1] : "";
      vals[i] = x_make_string(arg, strlen(arg));
    }
  }
  XVal out = x_make_list(count, vals);
  x_gc_suppress = old;
  free(vals);
  return out;
}

static XVal x_builtin_os_environment(XVal name_v) {
  XStr *name = x_require_string(name_v, "os.environment needs a string name");
  char *n = (char *)malloc(name->len + 1);
  if (!n) x_panic("out of memory");
  memcpy(n, name->data, name->len); n[name->len] = '\0';
  bool found = false;
  char *value = x_rt_getenv_alloc(n, &found);
  free(n);
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal str = x_make_string(value ? value : "", value ? strlen(value) : 0);
  XVal vals[2] = { x_bool(found), str };
  XVal out = x_make_tuple(2, vals);
  x_gc_suppress = old;
  free(value);
  return out;
}

static XVal x_builtin_os_set_environment(XVal name_v, XVal value_v) {
  XStr *name = x_require_string(name_v, "os.set_environment needs string name and value");
  XStr *value = x_require_string(value_v, "os.set_environment needs string name and value");
  if (name->len == 0 || memchr(name->data, '=', name->len) != NULL) {
    return x_rt_errmsg(4, "os.set_environment: invalid environment variable name");
  }
  char *n = (char *)malloc(name->len + 1);
  char *v = (char *)malloc(value->len + 1);
  if (!n || !v) x_panic("out of memory");
  memcpy(n, name->data, name->len); n[name->len] = '\0';
  memcpy(v, value->data, value->len); v[value->len] = '\0';
#ifdef _WIN32
  wchar_t *wn = x_rt_wide_from_utf8(n);
  wchar_t *wv = x_rt_wide_from_utf8(v);
  free(n); free(v);
  if (!wn || !wv) { free(wn); free(wv); return x_rt_errmsg(4, "os.set_environment: invalid UTF-8"); }
  BOOL ok = SetEnvironmentVariableW(wn, wv);
  DWORD err = ok ? 0 : GetLastError();
  free(wn); free(wv);
  if (!ok) return x_rt_windows_error(err);
  return x_rt_result2(0, XV_UNIT);
#else
  int rc = setenv(n, v, 1);
  int err = errno;
  free(n); free(v);
  if (rc != 0) return x_rt_errmsg(x_rt_status_from_errno(err), strerror(err));
  return x_rt_result2(0, XV_UNIT);
#endif
}

static XVal x_builtin_os_remove_environment(XVal name_v) {
  XStr *name = x_require_string(name_v, "os.remove_environment needs a string name");
  if (name->len == 0 || memchr(name->data, '=', name->len) != NULL) {
    return x_rt_errmsg(4, "os.remove_environment: invalid environment variable name");
  }
  char *n = (char *)malloc(name->len + 1);
  if (!n) x_panic("out of memory");
  memcpy(n, name->data, name->len); n[name->len] = '\0';
#ifdef _WIN32
  wchar_t *wn = x_rt_wide_from_utf8(n);
  free(n);
  if (!wn) return x_rt_errmsg(4, "os.remove_environment: invalid UTF-8");
  BOOL ok = SetEnvironmentVariableW(wn, NULL);
  DWORD err = ok ? 0 : GetLastError();
  free(wn);
  if (!ok) return x_rt_windows_error(err);
  return x_rt_result2(0, XV_UNIT);
#else
  int rc = unsetenv(n);
  int err = errno;
  free(n);
  if (rc != 0) return x_rt_errmsg(x_rt_status_from_errno(err), strerror(err));
  return x_rt_result2(0, XV_UNIT);
#endif
}

static XVal x_builtin_os_current_directory(void) {
#ifdef _WIN32
  DWORD size = GetCurrentDirectoryW(0, NULL);
  if (size == 0) return x_rt_windows_error(GetLastError());
  wchar_t *buf = (wchar_t *)malloc((size_t)(size + 1) * sizeof(wchar_t));
  if (!buf) x_panic("out of memory");
  DWORD got = GetCurrentDirectoryW(size + 1, buf);
  if (got == 0 || got > size) {
    DWORD err = GetLastError();
    free(buf);
    return x_rt_windows_error(err);
  }
  char *s = x_rt_utf8_from_wide(buf);
  free(buf);
  if (!s) return x_rt_errmsg(10, "os.current_directory: conversion failed");
  XVal out = x_rt_result2(0, x_make_string(s, strlen(s)));
  free(s);
  return out;
#else
  size_t cap = 256;
  char *buf = (char *)malloc(cap);
  if (!buf) x_panic("out of memory");
  for (;;) {
    if (getcwd(buf, cap)) {
      XVal out = x_rt_result2(0, x_make_string(buf, strlen(buf)));
      free(buf);
      return out;
    }
    if (errno != ERANGE) {
      XVal out = x_rt_errno_error();
      free(buf);
      return out;
    }
    cap *= 2;
    char *nb = (char *)realloc(buf, cap);
    if (!nb) { free(buf); x_panic("out of memory"); }
    buf = nb;
  }
#endif
}

static XVal x_builtin_os_change_directory(XVal path_v) {
  XStr *path = x_require_string(path_v, "os.change_directory needs a string path");
  char *p = (char *)malloc(path->len + 1);
  if (!p) x_panic("out of memory");
  memcpy(p, path->data, path->len); p[path->len] = '\0';
#ifdef _WIN32
  wchar_t *w = x_rt_wide_from_utf8(p);
  free(p);
  if (!w) return x_rt_errmsg(4, "os.change_directory: invalid UTF-8 path");
  BOOL ok = SetCurrentDirectoryW(w);
  DWORD err = ok ? 0 : GetLastError();
  free(w);
  if (!ok) return x_rt_windows_error(err);
  return x_rt_result2(0, XV_UNIT);
#else
  int rc = chdir(p);
  int err = errno;
  free(p);
  if (rc != 0) return x_rt_errmsg(x_rt_status_from_errno(err), strerror(err));
  return x_rt_result2(0, XV_UNIT);
#endif
}

static XVal x_builtin_os_home_directory(void) {
  const char *names[] = { "HOME", "USERPROFILE", NULL };
  for (int i = 0; names[i]; i++) {
    bool found = false;
    char *v = x_rt_getenv_alloc(names[i], &found);
    if (found && v && *v) {
      bool old = x_gc_suppress;
      x_gc_suppress = true;
      XVal s = x_make_string(v, strlen(v));
      XVal vals[2] = { x_bool(true), s };
      XVal out = x_make_tuple(2, vals);
      x_gc_suppress = old;
      free(v);
      return out;
    }
    free(v);
  }
#ifdef _WIN32
  bool f1 = false, f2 = false;
  char *drive = x_rt_getenv_alloc("HOMEDRIVE", &f1);
  char *path = x_rt_getenv_alloc("HOMEPATH", &f2);
  if (f1 && f2 && drive && path) {
    size_t n = strlen(drive) + strlen(path);
    char *full = (char *)malloc(n + 1);
    if (full) {
      memcpy(full, drive, strlen(drive));
      memcpy(full + strlen(drive), path, strlen(path) + 1);
      bool old = x_gc_suppress;
      x_gc_suppress = true;
      XVal s = x_make_string(full, n);
      XVal vals[2] = { x_bool(true), s };
      XVal out = x_make_tuple(2, vals);
      x_gc_suppress = old;
      free(full); free(drive); free(path);
      return out;
    }
  }
  free(drive); free(path);
#endif
  return x_rt_result2(0, x_make_string("", 0));
}

static XVal x_builtin_os_executable_path(void) {
#ifdef _WIN32
  DWORD cap = 260;
  wchar_t *buf = NULL;
  for (;;) {
    buf = (wchar_t *)malloc((size_t)cap * sizeof(wchar_t));
    if (!buf) x_panic("out of memory");
    DWORD n = GetModuleFileNameW(NULL, buf, cap);
    if (n == 0) {
      DWORD err = GetLastError();
      free(buf);
      return x_rt_windows_error(err);
    }
    if (n < cap) {
      char *s = x_rt_utf8_from_wide(buf);
      free(buf);
      if (!s) return x_rt_errmsg(10, "os.executable_path: conversion failed");
      XVal out = x_rt_result2(0, x_make_string(s, strlen(s)));
      free(s);
      return out;
    }
    free(buf);
    if (cap >= 65536) return x_rt_errmsg(6, "os.executable_path: path is too long");
    cap *= 2;
  }
#else
  size_t cap = 256;
  char *buf = (char *)malloc(cap);
  if (!buf) x_panic("out of memory");
  for (;;) {
    ssize_t n = readlink("/proc/self/exe", buf, cap - 1);
    if (n < 0) {
      int err = errno;
      free(buf);
      return x_rt_errmsg(x_rt_status_from_errno(err), strerror(err));
    }
    if ((size_t)n < cap - 1) {
      buf[n] = '\0';
      XVal out = x_rt_result2(0, x_make_string(buf, (size_t)n));
      free(buf);
      return out;
    }
    cap *= 2;
    char *nb = (char *)realloc(buf, cap);
    if (!nb) { free(buf); x_panic("out of memory"); }
    buf = nb;
  }
#endif
}

static XVal x_builtin_os_process_id(void) {
#ifdef _WIN32
  return x_int((int64_t)_getpid());
#else
  return x_int((int64_t)getpid());
#endif
}

static XVal x_builtin_os_platform_info(void) {
  const char *name;
  const char *family;
#ifdef _WIN32
  name = "windows";
  family = "windows";
#elif defined(__APPLE__)
  name = "macos";
  family = "unix";
#elif defined(__linux__)
  name = "linux";
  family = "unix";
#else
  name = "unix";
  family = "unix";
#endif
  const char *arch;
#if defined(_M_X64) || defined(__x86_64__)
  arch = "x86_64";
#elif defined(_M_ARM64) || defined(__aarch64__)
  arch = "arm64";
#elif defined(_M_IX86) || defined(__i386__)
  arch = "x86";
#else
  arch = "unknown";
#endif
  uint16_t probe = 1;
  const char *endian = (*(uint8_t *)&probe == 1) ? "little" : "big";
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal vals[5] = {
    x_make_string(name, strlen(name)),
    x_make_string(arch, strlen(arch)),
    x_int((int64_t)(sizeof(void *) * 8)),
    x_make_string(endian, strlen(endian)),
    x_make_string(family, strlen(family))
  };
  XVal out = x_make_tuple(5, vals);
  x_gc_suppress = old;
  return out;
}

static XVal x_builtin_os_exit(XVal code_v) {
  int64_t code = x_int_arg(code_v, "os.exit needs an integer status");
  exit((int)code);
  return XV_UNIT;
}

static XVal x_builtin_os_hostname(void) {
#ifdef _WIN32
  wchar_t buf[256];
  DWORD n = (DWORD)(sizeof buf / sizeof buf[0]);
  if (!GetComputerNameExW(ComputerNameDnsHostname, buf, &n)) {
    n = (DWORD)(sizeof buf / sizeof buf[0]);
    if (!GetComputerNameW(buf, &n)) return x_rt_windows_error(GetLastError());
  }
  buf[n < (DWORD)(sizeof buf / sizeof buf[0]) ? n : (DWORD)(sizeof buf / sizeof buf[0]) - 1] = 0;
  char *utf8 = x_rt_utf8_from_wide(buf);
  if (!utf8) return x_rt_errmsg(10, "os.hostname: cannot decode host name");
  XVal out = x_rt_result2(0, x_make_string(utf8, strlen(utf8)));
  free(utf8);
  return out;
#else
  char buf[256];
  if (gethostname(buf, sizeof buf - 1) != 0) return x_rt_errno_error();
  buf[sizeof buf - 1] = '\0';
  return x_rt_result2(0, x_make_string(buf, strlen(buf)));
#endif
}

static XVal x_builtin_os_parent_process_id(void) {
#ifdef _WIN32
  DWORD pid = GetCurrentProcessId();
  HANDLE snap = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
  if (snap == INVALID_HANDLE_VALUE) return x_int(0);
  PROCESSENTRY32W pe;
  memset(&pe, 0, sizeof pe);
  pe.dwSize = (DWORD)sizeof pe;
  DWORD ppid = 0;
  if (Process32FirstW(snap, &pe)) {
    do {
      if (pe.th32ProcessID == pid) { ppid = pe.th32ParentProcessID; break; }
    } while (Process32NextW(snap, &pe));
  }
  CloseHandle(snap);
  return x_int((int64_t)ppid);
#else
  return x_int((int64_t)getppid());
#endif
}

static XVal x_builtin_os_page_size(void) {
#ifdef _WIN32
  SYSTEM_INFO si;
  GetSystemInfo(&si);
  return x_int((int64_t)si.dwPageSize);
#else
  long ps = sysconf(_SC_PAGESIZE);
  if (ps <= 0) ps = 4096;
  return x_int((int64_t)ps);
#endif
}

static XVal x_builtin_os_user_cache_directory(void) {
#ifdef _WIN32
  bool found = false;
  char *v = x_rt_getenv_alloc("LOCALAPPDATA", &found);
  if (!found || !v) { free(v); return x_rt_errmsg(1, "os.user_cache_directory: LOCALAPPDATA is not set"); }
  XVal out = x_rt_result2(0, x_make_string(v, strlen(v)));
  free(v);
  return out;
#else
  bool found_xdg = false;
  char *xdg = x_rt_getenv_alloc("XDG_CACHE_HOME", &found_xdg);
  if (found_xdg && xdg && xdg[0] == '/') {
    XVal out = x_rt_result2(0, x_make_string(xdg, strlen(xdg)));
    free(xdg);
    return out;
  }
  free(xdg);
  bool found_home = false;
  char *home = x_rt_getenv_alloc("HOME", &found_home);
  if (!found_home || !home || !*home) { free(home); return x_rt_errmsg(1, "os.user_cache_directory: HOME is not set"); }
  size_t hl = strlen(home);
  char *joined = (char *)malloc(hl + 7);
  if (!joined) { free(home); x_panic("out of memory"); }
  memcpy(joined, home, hl);
  memcpy(joined + hl, "/.cache", 7);
  joined[hl + 7] = '\0';
  free(home);
  XVal out = x_rt_result2(0, x_make_string(joined, hl + 7));
  free(joined);
  return out;
#endif
}

static XVal x_builtin_os_user_config_directory(void) {
#ifdef _WIN32
  bool found = false;
  char *v = x_rt_getenv_alloc("APPDATA", &found);
  if (!found || !v) { free(v); return x_rt_errmsg(1, "os.user_config_directory: APPDATA is not set"); }
  XVal out = x_rt_result2(0, x_make_string(v, strlen(v)));
  free(v);
  return out;
#else
  bool found_xdg = false;
  char *xdg = x_rt_getenv_alloc("XDG_CONFIG_HOME", &found_xdg);
  if (found_xdg && xdg && xdg[0] == '/') {
    XVal out = x_rt_result2(0, x_make_string(xdg, strlen(xdg)));
    free(xdg);
    return out;
  }
  free(xdg);
  bool found_home = false;
  char *home = x_rt_getenv_alloc("HOME", &found_home);
  if (!found_home || !home || !*home) { free(home); return x_rt_errmsg(1, "os.user_config_directory: HOME is not set"); }
  size_t hl = strlen(home);
  char *joined = (char *)malloc(hl + 8);
  if (!joined) { free(home); x_panic("out of memory"); }
  memcpy(joined, home, hl);
  memcpy(joined + hl, "/.config", 8);
  joined[hl + 8] = '\0';
  free(home);
  XVal out = x_rt_result2(0, x_make_string(joined, hl + 8));
  free(joined);
  return out;
#endif
}

/* Result<[string]> of "NAME=VALUE" entries. */
static XVal x_builtin_os_environ(void) {
#ifdef _WIN32
  LPWCH block = GetEnvironmentStringsW();
  if (!block) return x_rt_windows_error(GetLastError());
  size_t count = 0;
  for (const wchar_t *cur = block; *cur; cur += wcslen(cur) + 1) count++;
  XVal *items = count ? (XVal *)malloc(count * sizeof(XVal)) : NULL;
  if (count && !items) { FreeEnvironmentStringsW(block); x_panic("out of memory"); }
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  size_t idx = 0;
  for (const wchar_t *cur = block; *cur; cur += wcslen(cur) + 1) {
    char *utf8 = x_rt_utf8_from_wide(cur);
    if (utf8) {
      items[idx++] = x_make_string(utf8, strlen(utf8));
      free(utf8);
    }
  }
  FreeEnvironmentStringsW(block);
  XVal list = x_make_list((int)idx, idx ? items : NULL);
  XVal out = x_rt_result2(0, list);
  x_gc_suppress = old;
  free(items);
  return out;
#else
  extern char **environ;
  size_t count = 0;
  for (char **e = environ; e && *e; e++) count++;
  XVal *items = count ? (XVal *)malloc(count * sizeof(XVal)) : NULL;
  if (count && !items) x_panic("out of memory");
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  size_t idx = 0;
  for (char **e = environ; e && *e; e++) items[idx++] = x_make_string(*e, strlen(*e));
  XVal list = x_make_list((int)idx, items);
  XVal out = x_rt_result2(0, list);
  x_gc_suppress = old;
  free(items);
  return out;
#endif
}

static XVal x_builtin_os_user_id(void) {
#ifdef _WIN32
  return x_int(0);
#else
  return x_int((int64_t)getuid());
#endif
}

static XVal x_builtin_os_effective_user_id(void) {
#ifdef _WIN32
  return x_int(0);
#else
  return x_int((int64_t)geteuid());
#endif
}

static XVal x_builtin_os_group_id(void) {
#ifdef _WIN32
  return x_int(0);
#else
  return x_int((int64_t)getgid());
#endif
}

static XVal x_builtin_os_effective_group_id(void) {
#ifdef _WIN32
  return x_int(0);
#else
  return x_int((int64_t)getegid());
#endif
}

static XVal x_builtin_os_groups(void) {
#ifdef _WIN32
  return x_make_list(0, NULL);
#else
  int n = getgroups(0, NULL);
  if (n <= 0) return x_make_list(0, NULL);
  gid_t *gids = (gid_t *)malloc((size_t)n * sizeof(gid_t));
  if (!gids) x_panic("out of memory");
  int got = getgroups(n, gids);
  if (got < 0) got = 0;
  XVal *items = got > 0 ? (XVal *)malloc((size_t)got * sizeof(XVal)) : NULL;
  if (got > 0 && !items) { free(gids); x_panic("out of memory"); }
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  for (int i = 0; i < got; i++) items[i] = x_int((int64_t)gids[i]);
  XVal list = x_make_list(got, items);
  x_gc_suppress = old;
  free(items);
  free(gids);
  return list;
#endif
}

/* ---- GC instrumentation ---- */

static XVal x_builtin_gc_stats(void) {
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal items[10];
  items[0] = x_int((int64_t)x_gc_cycles);
  items[1] = x_int(x_gc_pause_total_ns);
  items[2] = x_int(x_gc_last_unix_ns);
  items[3] = x_int((int64_t)x_live_bytes);
  items[4] = x_int((int64_t)x_total_alloc_bytes);
  items[5] = x_int(x_gc_threshold > (size_t)INT64_MAX ? INT64_MAX : (int64_t)x_gc_threshold);
  items[6] = x_int((int64_t)x_gc_live_objects);
  items[7] = x_int(x_gc_percent);
  items[8] = x_int(x_gc_memory_limit);
  int threads = 0;
  for (XThreadState *ts = x_thread_list; ts; ts = ts->next) threads++;
  items[9] = x_int((int64_t)threads);
  XVal list = x_make_list(10, items);
  x_gc_suppress = old;
  return list;
}

static XVal x_builtin_gc_pause_durations(void) {
  int n = x_gc_pause_count;
  int start = n < 256 ? 0 : x_gc_pause_head;
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal *items = n > 0 ? (XVal *)malloc((size_t)n * sizeof(XVal)) : NULL;
  if (n > 0 && !items) { x_gc_suppress = old; x_panic("out of memory"); }
  for (int i = 0; i < n; i++) items[i] = x_int(x_gc_pause_ring[(start + i) % 256]);
  XVal list = x_make_list(n, items);
  x_gc_suppress = old;
  free(items);
  return list;
}

static XVal x_builtin_gc_pause_ends(void) {
  int n = x_gc_pause_count;
  int start = n < 256 ? 0 : x_gc_pause_head;
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal *items = n > 0 ? (XVal *)malloc((size_t)n * sizeof(XVal)) : NULL;
  if (n > 0 && !items) { x_gc_suppress = old; x_panic("out of memory"); }
  for (int i = 0; i < n; i++) items[i] = x_int(x_gc_pause_end_ring[(start + i) % 256]);
  XVal list = x_make_list(n, items);
  x_gc_suppress = old;
  free(items);
  return list;
}

static XVal x_builtin_gc_collect(void) {
  x_gc();
  return XV_UNIT;
}

static XVal x_builtin_gc_set_percent(XVal percent_v) {
  int64_t old = x_gc_percent;
  x_gc_percent = x_int_arg(percent_v, "_runtime_gc_set_percent needs an integer");
  x_gc_update_threshold();
  return x_int(old);
}

static XVal x_builtin_gc_set_memory_limit(XVal limit_v) {
  int64_t old = x_gc_memory_limit;
  int64_t value = x_int_arg(limit_v, "_runtime_gc_set_memory_limit needs an integer");
  if (value <= 0) value = INT64_MAX;
  x_gc_memory_limit = value;
  x_gc_update_threshold();
  return x_int(old);
}

/* ---- Dynamic library loading (plugin) ---- */

static XVal x_builtin_os_dlopen(XVal path_v) {
  char *p = x_rt_cstr_from_xval(path_v, "plugin.open needs a string path");
#ifdef _WIN32
  wchar_t *w = x_rt_wide_from_utf8(p);
  free(p);
  if (!w) return x_int(0);
  HMODULE h = LoadLibraryW(w);
  free(w);
  return x_int((int64_t)(uintptr_t)h);
#else
  void *h = dlopen(p, RTLD_NOW | RTLD_LOCAL);
  free(p);
  return x_int((int64_t)(intptr_t)h);
#endif
}

static XVal x_builtin_os_dlsym(XVal handle_v, XVal name_v) {
  int64_t handle = x_int_arg(handle_v, "plugin.lookup needs an integer handle");
  char *n = x_rt_cstr_from_xval(name_v, "plugin.lookup needs a string symbol name");
#ifdef _WIN32
  FARPROC proc = GetProcAddress((HMODULE)(uintptr_t)handle, n);
  free(n);
  return x_int((int64_t)(intptr_t)proc);
#else
  void *proc = dlsym((void *)(intptr_t)handle, n);
  free(n);
  return x_int((int64_t)(intptr_t)proc);
#endif
}

static XVal x_builtin_os_dlclose(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "plugin.close needs an integer handle");
  if (handle == 0) return x_int(0);
#ifdef _WIN32
  return x_int(FreeLibrary((HMODULE)(uintptr_t)handle) ? 0 : 1);
#else
  return x_int(dlclose((void *)(intptr_t)handle) == 0 ? 0 : 1);
#endif
}

/* ---- Time ---- */

static XVal x_builtin_time_monotonic_ns(void) {
#ifdef _WIN32
  static LARGE_INTEGER freq;
  static bool ready = false;
  if (!ready) {
    QueryPerformanceFrequency(&freq);
    ready = true;
  }
  LARGE_INTEGER counter;
  QueryPerformanceCounter(&counter);
  double ns = (double)counter.QuadPart * 1000000000.0 / (double)freq.QuadPart;
  return x_int((int64_t)ns);
#else
  struct timespec ts;
  clock_gettime(CLOCK_MONOTONIC, &ts);
  return x_int((int64_t)ts.tv_sec * 1000000000LL + (int64_t)ts.tv_nsec);
#endif
}

static XVal x_builtin_time_wall_ns(void) {
#ifdef _WIN32
  FILETIME ft;
  GetSystemTimePreciseAsFileTime(&ft);
  uint64_t ticks = ((uint64_t)ft.dwHighDateTime << 32) | (uint64_t)ft.dwLowDateTime;
  uint64_t unix_ticks = ticks - 116444736000000000ULL;
  return x_int((int64_t)(unix_ticks * 100ULL));
#else
  struct timespec ts;
  clock_gettime(CLOCK_REALTIME, &ts);
  return x_int((int64_t)ts.tv_sec * 1000000000LL + (int64_t)ts.tv_nsec);
#endif
}

static XVal x_builtin_time_sleep_ns(XVal ns_v) {
  int64_t ns = x_int_arg(ns_v, "time.sleep needs an integer nanosecond count");
  if (ns < 0) x_panic("time.sleep: duration must not be negative");
  if (ns > 0) {
    x_gil_release();
#ifdef _WIN32
    int64_t ms = (ns + 999999LL) / 1000000LL;
    if (ms <= 0) ms = 1;
    if (ms > 0x7FFFFFFFLL) ms = 0x7FFFFFFFLL;
    Sleep((DWORD)ms);
#else
    struct timespec req;
    req.tv_sec = (time_t)(ns / 1000000000LL);
    req.tv_nsec = (long)(ns % 1000000000LL);
    while (nanosleep(&req, &req) != 0 && errno == EINTR) {}
#endif
    x_gil_acquire();
  }
  return XV_UNIT;
}

static XVal x_rt_time_parts_tuple(int year, int month, int day, int hour, int minute, int second, int64_t offset) {
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal vals[7] = {
    x_int(year), x_int(month), x_int(day), x_int(hour), x_int(minute), x_int(second), x_int(offset)
  };
  XVal out = x_make_tuple(7, vals);
  x_gc_suppress = old;
  return out;
}

static XVal x_builtin_time_utc_parts(XVal sec_v) {
  int64_t sec = x_int_arg(sec_v, "time.utc_parts needs unix seconds");
  time_t t = (time_t)sec;
  struct tm tm;
#ifdef _WIN32
  if (gmtime_s(&tm, &t) != 0) x_panic("time.utc_parts: time conversion failed");
#else
  if (!gmtime_r(&t, &tm)) x_panic("time.utc_parts: time conversion failed");
#endif
  return x_rt_time_parts_tuple(tm.tm_year + 1900, tm.tm_mon + 1, tm.tm_mday,
                               tm.tm_hour, tm.tm_min, tm.tm_sec, 0);
}

static XVal x_builtin_time_local_parts(XVal sec_v) {
  int64_t sec = x_int_arg(sec_v, "time.local_parts needs unix seconds");
  time_t t = (time_t)sec;
  struct tm tm;
#ifdef _WIN32
  if (localtime_s(&tm, &t) != 0) x_panic("time.local_parts: time conversion failed");
  TIME_ZONE_INFORMATION tz;
  DWORD tzid = GetTimeZoneInformation(&tz);
  int64_t bias = tz.Bias + (tzid == TIME_ZONE_ID_DAYLIGHT ? tz.DaylightBias : tz.StandardBias);
  int64_t offset = -bias * 60;
  if (tm.tm_isdst > 0 && tzid != TIME_ZONE_ID_DAYLIGHT) {
    offset = -(int64_t)(tz.Bias + tz.DaylightBias) * 60;
  } else if (tm.tm_isdst == 0 && tzid == TIME_ZONE_ID_DAYLIGHT) {
    offset = -(int64_t)(tz.Bias + tz.StandardBias) * 60;
  }
#else
  if (!localtime_r(&t, &tm)) x_panic("time.local_parts: time conversion failed");
  int64_t offset = 0;
#if defined(__linux__) || defined(__APPLE__) || defined(__FreeBSD__) || defined(__NetBSD__)
  offset = (int64_t)tm.tm_gmtoff;
#else
  struct tm g;
  if (gmtime_r(&t, &g)) {
    time_t local_epoch = mktime(&tm);
    time_t utc_epoch = mktime(&g);
    offset = (int64_t)(local_epoch - utc_epoch);
  }
#endif
#endif
  return x_rt_time_parts_tuple(tm.tm_year + 1900, tm.tm_mon + 1, tm.tm_mday,
                               tm.tm_hour, tm.tm_min, tm.tm_sec, offset);
}

/* ---- Subprocess execution (no shell by default) ---- */

#ifdef _WIN32
typedef struct { wchar_t *data; size_t len, cap; } XWBuf;
static void xw_reserve(XWBuf *b, size_t extra) {
  size_t need = b->len + extra + 1;
  if (need <= b->cap) return;
  size_t ncap = b->cap ? b->cap : 128;
  while (ncap < need) ncap *= 2;
  wchar_t *nd = (wchar_t *)realloc(b->data, ncap * sizeof(wchar_t));
  if (!nd) x_panic("out of memory");
  b->data = nd;
  b->cap = ncap;
}
static void xw_putc(XWBuf *b, wchar_t c) { xw_reserve(b, 1); b->data[b->len++] = c; b->data[b->len] = 0; }
static void xw_putn(XWBuf *b, const wchar_t *s, size_t n) {
  xw_reserve(b, n);
  memcpy(b->data + b->len, s, n * sizeof(wchar_t));
  b->len += n;
  b->data[b->len] = 0;
}
static void xw_quote_arg(XWBuf *b, const wchar_t *arg) {
  bool need_quote = (*arg == 0);
  for (const wchar_t *p = arg; *p; p++) {
    if (*p == L' ' || *p == L'\t' || *p == L'"') { need_quote = true; break; }
  }
  if (!need_quote) { xw_putn(b, arg, wcslen(arg)); return; }
  xw_putc(b, L'"');
  size_t backslashes = 0;
  for (const wchar_t *p = arg;; p++) {
    wchar_t c = *p;
    if (c == L'\\') { backslashes++; continue; }
    if (c == L'"') {
      for (size_t i = 0; i < backslashes * 2 + 1; i++) xw_putc(b, L'\\');
      xw_putc(b, L'"');
      backslashes = 0;
      continue;
    }
    if (c == 0) {
      for (size_t i = 0; i < backslashes * 2; i++) xw_putc(b, L'\\');
      break;
    }
    for (size_t i = 0; i < backslashes; i++) xw_putc(b, L'\\');
    backslashes = 0;
    xw_putc(b, c);
  }
  xw_putc(b, L'"');
}

typedef struct { HANDLE h; char *data; size_t len, cap; } XPipeReader;
static DWORD WINAPI x_pipe_reader_thread(LPVOID arg) {
  XPipeReader *r = (XPipeReader *)arg;
  char buf[8192];
  DWORD got = 0;
  while (ReadFile(r->h, buf, sizeof buf, &got, NULL) && got > 0) {
    if (r->len + got + 1 > r->cap) {
      size_t ncap = r->cap ? r->cap : 4096;
      while (ncap < r->len + got + 1) ncap *= 2;
      char *nd = (char *)realloc(r->data, ncap);
      if (!nd) break;
      r->data = nd;
      r->cap = ncap;
    }
    memcpy(r->data + r->len, buf, got);
    r->len += got;
  }
  if (r->data) r->data[r->len] = '\0';
  return 0;
}

static XVal x_builtin_process_run(XVal program_v, XVal args_v, XVal stdin_v, XVal cwd_v) {
  XStr *program = x_require_string(program_v, "process.run needs a string program");
  XList *args = x_require_list(args_v, "process.run needs a list of argument strings");
  x_list_to_generic(args);
  XBuilder *stdin_data = x_require_bytes(stdin_v, "process.run needs Bytes for stdin");
  XStr *cwd_s = x_require_string(cwd_v, "process.run needs a string working directory");
  wchar_t *wprogram = x_rt_wide_from_utf8(program->data);
  if (!wprogram) return x_rt_errmsg(4, "process.run: invalid UTF-8 program name");
  XWBuf cmdline = {0};
  xw_quote_arg(&cmdline, wprogram);
  for (size_t i = 0; i < args->len; i++) {
    XStr *arg = NULL;
    if (!x_try_string(args->items[i], &arg)) {
      free(wprogram); free(cmdline.data);
      return x_rt_errmsg(4, "process.run: arguments must be strings");
    }
    wchar_t *wa = x_rt_wide_from_utf8(arg->data);
    if (!wa) { free(wprogram); free(cmdline.data); return x_rt_errmsg(4, "process.run: invalid UTF-8 argument"); }
    xw_putc(&cmdline, L' ');
    xw_quote_arg(&cmdline, wa);
    free(wa);
  }
  wchar_t *wcwd = NULL;
  if (cwd_s->len > 0) {
    char *tmp = (char *)malloc(cwd_s->len + 1);
    if (!tmp) x_panic("out of memory");
    memcpy(tmp, cwd_s->data, cwd_s->len); tmp[cwd_s->len] = '\0';
    wcwd = x_rt_wide_from_utf8(tmp);
    free(tmp);
    if (!wcwd) { free(wprogram); free(cmdline.data); return x_rt_errmsg(4, "process.run: invalid UTF-8 cwd"); }
  }
  SECURITY_ATTRIBUTES sa;
  memset(&sa, 0, sizeof sa);
  sa.nLength = sizeof sa;
  sa.bInheritHandle = TRUE;
  HANDLE in_r = NULL, in_w = NULL, out_r = NULL, out_w = NULL, err_r = NULL, err_w = NULL;
  if (!CreatePipe(&in_r, &in_w, &sa, 0) || !CreatePipe(&out_r, &out_w, &sa, 0)
      || !CreatePipe(&err_r, &err_w, &sa, 0)) {
    DWORD err = GetLastError();
    if (in_r) CloseHandle(in_r); if (in_w) CloseHandle(in_w);
    if (out_r) CloseHandle(out_r); if (out_w) CloseHandle(out_w);
    if (err_r) CloseHandle(err_r); if (err_w) CloseHandle(err_w);
    free(wprogram); free(cmdline.data); free(wcwd);
    return x_rt_windows_error(err);
  }
  SetHandleInformation(in_w, HANDLE_FLAG_INHERIT, 0);
  SetHandleInformation(out_r, HANDLE_FLAG_INHERIT, 0);
  SetHandleInformation(err_r, HANDLE_FLAG_INHERIT, 0);
  STARTUPINFOW si;
  memset(&si, 0, sizeof si);
  si.cb = sizeof si;
  si.dwFlags = STARTF_USESTDHANDLES;
  si.hStdInput = in_r;
  si.hStdOutput = out_w;
  si.hStdError = err_w;
  PROCESS_INFORMATION pi;
  memset(&pi, 0, sizeof pi);
  BOOL ok = CreateProcessW(NULL, cmdline.data, NULL, NULL, TRUE, 0, NULL, wcwd, &si, &pi);
  DWORD create_err = ok ? 0 : GetLastError();
  free(wprogram);
  free(cmdline.data);
  free(wcwd);
  CloseHandle(in_r);
  CloseHandle(out_w);
  CloseHandle(err_w);
  if (!ok) {
    CloseHandle(in_w); CloseHandle(out_r); CloseHandle(err_r);
    return x_rt_windows_error(create_err);
  }
  if (stdin_data->len > 0) {
    DWORD written = 0;
    size_t offset = 0;
    while (offset < stdin_data->len) {
      if (!WriteFile(in_w, stdin_data->data + offset, (DWORD)(stdin_data->len - offset), &written, NULL) || written == 0) break;
      offset += written;
    }
  }
  CloseHandle(in_w);
  XPipeReader out_reader = { out_r, NULL, 0, 0 };
  XPipeReader err_reader = { err_r, NULL, 0, 0 };
  HANDLE t_out = CreateThread(NULL, 0, x_pipe_reader_thread, &out_reader, 0, NULL);
  HANDLE t_err = CreateThread(NULL, 0, x_pipe_reader_thread, &err_reader, 0, NULL);
  WaitForSingleObject(pi.hProcess, INFINITE);
  if (t_out) { WaitForSingleObject(t_out, INFINITE); CloseHandle(t_out); }
  if (t_err) { WaitForSingleObject(t_err, INFINITE); CloseHandle(t_err); }
  DWORD exit_code = 0;
  GetExitCodeProcess(pi.hProcess, &exit_code);
  CloseHandle(pi.hProcess);
  CloseHandle(pi.hThread);
  CloseHandle(out_r);
  CloseHandle(err_r);
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal stdout_bytes = x_rt_bytes_from_data(out_reader.data ? out_reader.data : "", out_reader.len);
  XVal stderr_bytes = x_rt_bytes_from_data(err_reader.data ? err_reader.data : "", err_reader.len);
  XVal vals[4] = { x_int(0), x_int((int64_t)exit_code), stdout_bytes, stderr_bytes };
  XVal payload = x_make_tuple(4, vals);
  XVal out = x_rt_result2(0, payload);
  x_gc_suppress = old;
  free(out_reader.data);
  free(err_reader.data);
  return out;
}

static XVal x_builtin_process_shell(XVal command_v) {
  XStr *command = x_require_string(command_v, "process.shell needs a string command");
  char *cmd = (char *)malloc(command->len + 1);
  if (!cmd) x_panic("out of memory");
  memcpy(cmd, command->data, command->len); cmd[command->len] = '\0';
  wchar_t *wcmd = x_rt_wide_from_utf8(cmd);
  free(cmd);
  if (!wcmd) return x_rt_errmsg(4, "process.shell: invalid UTF-8 command");
  errno = 0;
  int rc = _wsystem(wcmd);
  free(wcmd);
  if (rc < 0) return x_rt_errno_error();
  return x_rt_result2(0, x_int((int64_t)rc));
}
#else
typedef struct { int fd; char *data; size_t len, cap; } XPipeReader;
static void *x_pipe_reader_thread(void *arg) {
  XPipeReader *r = (XPipeReader *)arg;
  char buf[8192];
  for (;;) {
    ssize_t got = read(r->fd, buf, sizeof buf);
    if (got <= 0) break;
    if (r->len + (size_t)got + 1 > r->cap) {
      size_t ncap = r->cap ? r->cap : 4096;
      while (ncap < r->len + (size_t)got + 1) ncap *= 2;
      char *nd = (char *)realloc(r->data, ncap);
      if (!nd) break;
      r->data = nd;
      r->cap = ncap;
    }
    memcpy(r->data + r->len, buf, (size_t)got);
    r->len += (size_t)got;
  }
  if (r->data) r->data[r->len] = '\0';
  return NULL;
}

static void x_close_fd(int *fd) {
  if (*fd >= 0) { close(*fd); *fd = -1; }
}

static XVal x_builtin_process_run(XVal program_v, XVal args_v, XVal stdin_v, XVal cwd_v) {
  XStr *program = x_require_string(program_v, "process.run needs a string program");
  XList *args = x_require_list(args_v, "process.run needs a list of argument strings");
  x_list_to_generic(args);
  XBuilder *stdin_data = x_require_bytes(stdin_v, "process.run needs Bytes for stdin");
  XStr *cwd_s = x_require_string(cwd_v, "process.run needs a string working directory");
  char *prog = (char *)malloc(program->len + 1);
  if (!prog) x_panic("out of memory");
  memcpy(prog, program->data, program->len); prog[program->len] = '\0';
  size_t nargs = args->len;
  char **argv = (char **)malloc((nargs + 2) * sizeof(char *));
  if (!argv) x_panic("out of memory");
  argv[0] = prog;
  for (size_t i = 0; i < nargs; i++) {
    XStr *arg = NULL;
    if (!x_try_string(args->items[i], &arg)) {
      for (size_t k = 0; k < i; k++) free(argv[k + 1]);
      free(argv); free(prog);
      return x_rt_errmsg(4, "process.run: arguments must be strings");
    }
    argv[i + 1] = (char *)malloc(arg->len + 1);
    if (!argv[i + 1]) x_panic("out of memory");
    memcpy(argv[i + 1], arg->data, arg->len);
    argv[i + 1][arg->len] = '\0';
  }
  argv[nargs + 1] = NULL;
  char *cwd = NULL;
  if (cwd_s->len > 0) {
    cwd = (char *)malloc(cwd_s->len + 1);
    if (!cwd) x_panic("out of memory");
    memcpy(cwd, cwd_s->data, cwd_s->len); cwd[cwd_s->len] = '\0';
  }
  int in_pipe[2] = {-1, -1}, out_pipe[2] = {-1, -1}, err_pipe[2] = {-1, -1}, exec_pipe[2] = {-1, -1};
  XVal result = XV_UNIT;
  int failure_errno = 0;
  pid_t pid = -1;
  if (pipe(in_pipe) != 0 || pipe(out_pipe) != 0 || pipe(err_pipe) != 0 || pipe(exec_pipe) != 0) {
    failure_errno = errno;
    goto cleanup;
  }
  fcntl(exec_pipe[1], F_SETFD, FD_CLOEXEC);
  pid = fork();
  if (pid < 0) {
    failure_errno = errno;
    goto cleanup;
  }
  if (pid == 0) {
    if (dup2(in_pipe[0], STDIN_FILENO) < 0 || dup2(out_pipe[1], STDOUT_FILENO) < 0
        || dup2(err_pipe[1], STDERR_FILENO) < 0) _exit(127);
    close(in_pipe[0]); close(in_pipe[1]);
    close(out_pipe[0]); close(out_pipe[1]);
    close(err_pipe[0]); close(err_pipe[1]);
    close(exec_pipe[0]);
    if (cwd && chdir(cwd) != 0) {
      int e = errno;
      (void)!write(exec_pipe[1], &e, sizeof e);
      _exit(127);
    }
    execvp(prog, argv);
    int e = errno;
    (void)!write(exec_pipe[1], &e, sizeof e);
    _exit(127);
  }
  x_close_fd(&in_pipe[0]);
  x_close_fd(&out_pipe[1]);
  x_close_fd(&err_pipe[1]);
  x_close_fd(&exec_pipe[1]);
  int exec_errno = 0;
  ssize_t got_errno = read(exec_pipe[0], &exec_errno, sizeof exec_errno);
  x_close_fd(&exec_pipe[0]);
  if (got_errno == (ssize_t)sizeof exec_errno) {
    x_close_fd(&in_pipe[1]);
    x_close_fd(&out_pipe[0]);
    x_close_fd(&err_pipe[0]);
    int st = 0;
    waitpid(pid, &st, 0);
    pid = -1;
    result = x_rt_errmsg(x_rt_status_from_errno(exec_errno), strerror(exec_errno));
    goto cleanup;
  }
  if (stdin_data->len > 0) {
    size_t off = 0;
    while (off < stdin_data->len) {
      ssize_t w = write(in_pipe[1], stdin_data->data + off, stdin_data->len - off);
      if (w < 0) {
        if (errno == EINTR) continue;
        break;
      }
      if (w == 0) break;
      off += (size_t)w;
    }
  }
  x_close_fd(&in_pipe[1]);
  XPipeReader out_reader = { out_pipe[0], NULL, 0, 0 };
  XPipeReader err_reader = { err_pipe[0], NULL, 0, 0 };
  pthread_t t_out, t_err;
  bool out_started = pthread_create(&t_out, NULL, x_pipe_reader_thread, &out_reader) == 0;
  bool err_started = pthread_create(&t_err, NULL, x_pipe_reader_thread, &err_reader) == 0;
  int status = 0;
  waitpid(pid, &status, 0);
  pid = -1;
  if (out_started) pthread_join(t_out, NULL);
  if (err_started) pthread_join(t_err, NULL);
  x_close_fd(&out_pipe[0]);
  x_close_fd(&err_pipe[0]);
  int kind = 0;
  int code = 0;
  if (WIFEXITED(status)) { kind = 0; code = WEXITSTATUS(status); }
  else if (WIFSIGNALED(status)) { kind = 1; code = WTERMSIG(status); }
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal stdout_bytes = x_rt_bytes_from_data(out_reader.data ? out_reader.data : "", out_reader.len);
  XVal stderr_bytes = x_rt_bytes_from_data(err_reader.data ? err_reader.data : "", err_reader.len);
  XVal vals[4] = { x_int(kind), x_int(code), stdout_bytes, stderr_bytes };
  XVal payload = x_make_tuple(4, vals);
  result = x_rt_result2(0, payload);
  x_gc_suppress = old;
  free(out_reader.data);
  free(err_reader.data);
cleanup:
  if (pid > 0) { int st = 0; waitpid(pid, &st, 0); }
  x_close_fd(&in_pipe[0]); x_close_fd(&in_pipe[1]);
  x_close_fd(&out_pipe[0]); x_close_fd(&out_pipe[1]);
  x_close_fd(&err_pipe[0]); x_close_fd(&err_pipe[1]);
  x_close_fd(&exec_pipe[0]); x_close_fd(&exec_pipe[1]);
  if (failure_errno != 0) {
    result = x_rt_errmsg(x_rt_status_from_errno(failure_errno), strerror(failure_errno));
  }
  if (cwd) free(cwd);
  for (size_t i = 0; i <= nargs; i++) free(argv[i]);
  free(argv);
  return result;
}
#endif

#ifndef _WIN32
static XVal x_builtin_process_shell(XVal command_v) {
  XStr *command = x_require_string(command_v, "process.shell needs a string command");
  char *cmd = (char *)malloc(command->len + 1);
  if (!cmd) x_panic("out of memory");
  memcpy(cmd, command->data, command->len); cmd[command->len] = '\0';
  errno = 0;
  int rc = system(cmd);
  free(cmd);
  if (rc < 0) return x_rt_errno_error();
  int code = 0;
  if (WIFEXITED(rc)) {
    code = WEXITSTATUS(rc);
  } else if (WIFSIGNALED(rc)) {
    code = 128 + WTERMSIG(rc);
  } else {
    code = rc;
  }
  return x_rt_result2(0, x_int((int64_t)code));
}
#endif
/* ------------------------------------------------------------------ */
/* Thread, sync, signal, random and socket runtime primitives          */
/* ------------------------------------------------------------------ */

static XVal x_rt_platform_errno_error(int err) {
  char *msg = strerror(err);
  return x_rt_errmsg(x_rt_status_from_errno(err), msg ? msg : "operating system error");
}

/* ------------------------------------------------------------------ */
/* Advisory whole-file locks (flock POSIX / LockFileEx Windows)        */
/* ------------------------------------------------------------------ */

#define X_MAX_FILELOCKS 128
typedef struct XFileLock {
  bool used;
#ifdef _WIN32
  HANDLE handle;
#else
  int fd;
#endif
} XFileLock;
static XFileLock x_filelocks[X_MAX_FILELOCKS];

static XVal x_builtin_filelock_open(XVal path_v, XVal exclusive_v, XVal nonblocking_v) {
  char *path = x_rt_cstr_from_xval(path_v, "filelock.open needs a string path");
  bool exclusive = x_bool_req(exclusive_v, "filelock.open needs a boolean exclusive flag");
  bool nonblocking = x_bool_req(nonblocking_v, "filelock.open needs a boolean nonblocking flag");
  int slot = -1;
  for (int i = 0; i < X_MAX_FILELOCKS; i++) if (!x_filelocks[i].used) { slot = i; break; }
  if (slot < 0) { free(path); return x_rt_errmsg(10, "filelock.open: too many open locks"); }
#ifdef _WIN32
  wchar_t *wpath = x_rt_wide_from_utf8(path);
  free(path);
  if (!wpath) return x_rt_errmsg(4, "filelock.open: invalid UTF-8 path");
  HANDLE h = CreateFileW(wpath, GENERIC_READ | GENERIC_WRITE,
                         FILE_SHARE_READ | FILE_SHARE_WRITE, NULL, OPEN_ALWAYS,
                         FILE_ATTRIBUTE_NORMAL, NULL);
  free(wpath);
  if (h == INVALID_HANDLE_VALUE) return x_rt_windows_error(GetLastError());
  OVERLAPPED ov;
  memset(&ov, 0, sizeof ov);
  DWORD flags = 0;
  if (exclusive) flags |= LOCKFILE_EXCLUSIVE_LOCK;
  if (nonblocking) flags |= LOCKFILE_FAIL_IMMEDIATELY;
  if (!LockFileEx(h, flags, 0, 1, 0, &ov)) {
    DWORD err = GetLastError();
    CloseHandle(h);
    if (err == ERROR_LOCK_VIOLATION || err == ERROR_SHARING_VIOLATION)
      return x_rt_errmsg(9, "filelock.open: lock is held by another handle");
    return x_rt_windows_error(err);
  }
  x_filelocks[slot].used = true;
  x_filelocks[slot].handle = h;
  return x_ok_int((int64_t)(slot + 1));
#else
  int fd = open(path, O_RDWR | O_CREAT, 0666);
  int oerr = errno;
  free(path);
  if (fd < 0) return x_rt_platform_errno_error(oerr);
  int op = (exclusive ? LOCK_EX : LOCK_SH) | (nonblocking ? LOCK_NB : 0);
  if (flock(fd, op) != 0) {
    int err = errno;
    close(fd);
    if (err == EWOULDBLOCK || err == EAGAIN)
      return x_rt_errmsg(9, "filelock.open: lock is held by another handle");
    return x_rt_platform_errno_error(err);
  }
  x_filelocks[slot].used = true;
  x_filelocks[slot].fd = fd;
  return x_ok_int((int64_t)(slot + 1));
#endif
}

static XVal x_builtin_filelock_unlock(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "filelock.unlock needs a handle");
  if (handle < 1 || handle > X_MAX_FILELOCKS) return x_rt_errmsg(11, "filelock.unlock: invalid lock handle");
  XFileLock *lock = &x_filelocks[handle - 1];
  if (!lock->used) return x_rt_errmsg(11, "filelock.unlock: lock is already closed");
#ifdef _WIN32
  OVERLAPPED ov;
  memset(&ov, 0, sizeof ov);
  if (!UnlockFileEx(lock->handle, 0, 1, 0, &ov)) return x_rt_windows_error(GetLastError());
  CloseHandle(lock->handle);
  lock->handle = NULL;
#else
  if (flock(lock->fd, LOCK_UN) != 0) {
    int err = errno;
    close(lock->fd);
    lock->fd = -1;
    lock->used = false;
    return x_rt_platform_errno_error(err);
  }
  close(lock->fd);
  lock->fd = -1;
#endif
  lock->used = false;
  return x_ok_unit();
}

static XVal x_builtin_filelock_is_open(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "filelock.is_open needs a handle");
  if (handle < 1 || handle > X_MAX_FILELOCKS) return x_bool(false);
  return x_bool(x_filelocks[handle - 1].used);
}

/* ------------------------------------------------------------------ */
/* Child process handles (spawn with pipes, poll, wait, kill)          */
/* ------------------------------------------------------------------ */

#define X_MAX_PROCESS_HANDLES 64

typedef struct XProcessHandle {
  bool used;
  bool exited;
  bool stdin_open;
  bool stdout_open;
  bool stderr_open;
  bool new_group;
  int64_t exit_kind;
  int64_t exit_code;
#ifdef _WIN32
  DWORD pid;
  HANDLE process;
  HANDLE job;
  HANDLE in_w;
  HANDLE out_r;
  HANDLE err_r;
#else
  pid_t pid;
  pid_t pgid;
  int in_w;
  int out_r;
  int err_r;
#endif
} XProcessHandle;

static XProcessHandle x_process_handles[X_MAX_PROCESS_HANDLES];

static XProcessHandle *x_process_get(int64_t handle) {
  if (handle < 1 || handle > X_MAX_PROCESS_HANDLES) return NULL;
  XProcessHandle *p = &x_process_handles[handle - 1];
  if (!p->used) return NULL;
  return p;
}

/* ------------------------------------------------------------------ */
/* Pseudo-terminals: POSIX /dev/ptmx, Windows ConPTY                  */
/* ------------------------------------------------------------------ */

static XVal x_builtin_pty_open(void) {
#ifdef _WIN32
  HANDLE in_r = NULL, in_w = NULL, out_r = NULL, out_w = NULL;
  COORD size;
  size.X = 80;
  size.Y = 24;
  HPCON pc = NULL;
  if (!CreatePipe(&in_r, &in_w, NULL, 0)) return x_rt_windows_error(GetLastError());
  if (!CreatePipe(&out_r, &out_w, NULL, 0)) {
    DWORD err = GetLastError();
    CloseHandle(in_r);
    CloseHandle(in_w);
    return x_rt_windows_error(err);
  }
  HRESULT hr = CreatePseudoConsole(size, in_r, out_w, 0, &pc);
  if (FAILED(hr)) {
    CloseHandle(in_r);
    CloseHandle(in_w);
    CloseHandle(out_r);
    CloseHandle(out_w);
    return x_rt_hresult_error(hr, "pty.open: CreatePseudoConsole");
  }
  XFileSlot *slot = x_file_alloc_slot();
  if (!slot) {
    ClosePseudoConsole(pc);
    CloseHandle(in_r);
    CloseHandle(in_w);
    CloseHandle(out_r);
    CloseHandle(out_w);
    return x_rt_errmsg(10, "pty.open: too many open handles");
  }
  slot->kind = 3;
  slot->pty_pc = pc;
  slot->pty_in_w = in_w;
  slot->pty_out_r = out_r;
  slot->pty_in_r = in_r;
  slot->pty_out_w = out_w;
  slot->pty_size = size;
  /* ConPTY exposes one session handle: master and slave alias the same
     XFileSlot (and io handle) on Windows; close it once with io.close/pty.close. */
  int64_t handle = (int64_t)(slot - x_files) + 1;
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal vals[3] = { x_int(handle), x_int(handle), x_make_string("conpty", 6) };
  XVal payload = x_make_tuple(3, vals);
  XVal out = x_rt_result2(0, payload);
  x_gc_suppress = old;
  return out;
#else
  int master = posix_openpt(O_RDWR | O_NOCTTY);
  if (master < 0) return x_rt_errno_error();
  if (grantpt(master) != 0 || unlockpt(master) != 0) {
    int err = errno;
    close(master);
    return x_rt_platform_errno_error(err);
  }
  char *name = ptsname(master);
  if (!name) {
    close(master);
    return x_rt_errmsg(10, "pty.open: ptsname failed");
  }
  int slave = open(name, O_RDWR | O_NOCTTY);
  if (slave < 0) {
    int err = errno;
    close(master);
    return x_rt_platform_errno_error(err);
  }
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal vals[3] = { x_int((int64_t)master), x_int((int64_t)slave), x_make_string(name, strlen(name)) };
  XVal payload = x_make_tuple(3, vals);
  XVal out = x_rt_result2(0, payload);
  x_gc_suppress = old;
  return out;
#endif
}

static XVal x_builtin_pty_spawn(XVal program_v, XVal args_v, XVal cwd_v, XVal slave_v) {
#ifdef _WIN32
  XStr *program = x_require_string(program_v, "pty.spawn needs a string program");
  XList *args = x_require_list(args_v, "pty.spawn needs a list of argument strings");
  x_list_to_generic(args);
  XStr *cwd_s = x_require_string(cwd_v, "pty.spawn needs a string working directory");
  int64_t slave = x_int_arg(slave_v, "pty.spawn needs a pty handle");
  XFileSlot *ptyslot = x_file_slot(slave, false);
  if (!ptyslot || ptyslot->kind != 3 || !ptyslot->pty_pc)
    return x_rt_errmsg(11, "pty.spawn: invalid or closed pty handle");
  if (!ptyslot->pty_in_r || !ptyslot->pty_out_w)
    return x_rt_errmsg(11, "pty.spawn: pty already has an attached process");
  int slot = -1;
  for (int i = 0; i < X_MAX_PROCESS_HANDLES; i++) {
    if (!x_process_handles[i].used) { slot = i; break; }
  }
  if (slot < 0) return x_rt_errmsg(10, "pty.spawn: too many child processes");
  wchar_t *wprogram = x_rt_wide_from_utf8(program->data);
  if (!wprogram) return x_rt_errmsg(4, "pty.spawn: invalid UTF-8 program name");
  XWBuf cmdline = {0};
  xw_quote_arg(&cmdline, wprogram);
  for (size_t i = 0; i < args->len; i++) {
    XStr *arg = NULL;
    if (!x_try_string(args->items[i], &arg)) {
      free(wprogram); free(cmdline.data);
      return x_rt_errmsg(4, "pty.spawn: arguments must be strings");
    }
    wchar_t *wa = x_rt_wide_from_utf8(arg->data);
    if (!wa) { free(wprogram); free(cmdline.data); return x_rt_errmsg(4, "pty.spawn: invalid UTF-8 argument"); }
    xw_putc(&cmdline, L' ');
    xw_quote_arg(&cmdline, wa);
    free(wa);
  }
  wchar_t *wcwd = NULL;
  if (cwd_s->len > 0) {
    char *tmp = (char *)malloc(cwd_s->len + 1);
    if (!tmp) { free(wprogram); free(cmdline.data); x_panic("out of memory"); }
    memcpy(tmp, cwd_s->data, cwd_s->len); tmp[cwd_s->len] = '\0';
    wcwd = x_rt_wide_from_utf8(tmp);
    free(tmp);
    if (!wcwd) { free(wprogram); free(cmdline.data); return x_rt_errmsg(4, "pty.spawn: invalid UTF-8 working directory"); }
  }
  STARTUPINFOEXW si;
  memset(&si, 0, sizeof si);
  si.StartupInfo.cb = (DWORD)sizeof(STARTUPINFOEXW);
  /* A ConPTY client must receive the pseudoconsole's console handles.  If
     STARTF_USESTDHANDLES is omitted, CreateProcess copies the parent's
     possibly redirected std handles into the child, so command output would
     bypass the pty; explicit NULL handles make the child resolve CONIN$ and
     CONOUT$ against the attached pseudoconsole instead. */
  si.StartupInfo.dwFlags = STARTF_USESTDHANDLES;
  si.StartupInfo.hStdInput = NULL;
  si.StartupInfo.hStdOutput = NULL;
  si.StartupInfo.hStdError = NULL;
  SIZE_T attr_size = 0;
  InitializeProcThreadAttributeList(NULL, 1, 0, &attr_size);
  if (attr_size == 0) {
    DWORD err = GetLastError();
    free(wprogram); free(cmdline.data); free(wcwd);
    return x_rt_windows_error(err);
  }
  si.lpAttributeList = (LPPROC_THREAD_ATTRIBUTE_LIST)malloc(attr_size);
  if (!si.lpAttributeList) { free(wprogram); free(cmdline.data); free(wcwd); x_panic("out of memory"); }
  if (!InitializeProcThreadAttributeList(si.lpAttributeList, 1, 0, &attr_size)) {
    DWORD err = GetLastError();
    free(si.lpAttributeList); free(wprogram); free(cmdline.data); free(wcwd);
    return x_rt_windows_error(err);
  }
  if (!UpdateProcThreadAttribute(si.lpAttributeList, 0, PROC_THREAD_ATTRIBUTE_PSEUDOCONSOLE,
                                 (PVOID)ptyslot->pty_pc, sizeof(HPCON), NULL, NULL)) {
    DWORD err = GetLastError();
    DeleteProcThreadAttributeList(si.lpAttributeList);
    free(si.lpAttributeList); free(wprogram); free(cmdline.data); free(wcwd);
    return x_rt_windows_error(err);
  }
  PROCESS_INFORMATION pi;
  memset(&pi, 0, sizeof pi);
  BOOL ok = CreateProcessW(NULL, cmdline.data, NULL, NULL, FALSE,
                           EXTENDED_STARTUPINFO_PRESENT, NULL, wcwd,
                           &si.StartupInfo, &pi);
  DWORD create_err = ok ? 0 : GetLastError();
  DeleteProcThreadAttributeList(si.lpAttributeList);
  free(si.lpAttributeList);
  free(wprogram);
  free(cmdline.data);
  free(wcwd);
  if (!ok) return x_rt_windows_error(create_err);
  /* The pseudoconsole now owns the child ends; release the parent copies. */
  if (ptyslot->pty_in_r) { CloseHandle(ptyslot->pty_in_r); ptyslot->pty_in_r = NULL; }
  if (ptyslot->pty_out_w) { CloseHandle(ptyslot->pty_out_w); ptyslot->pty_out_w = NULL; }
  DuplicateHandle(GetCurrentProcess(), pi.hProcess, GetCurrentProcess(),
                  &ptyslot->pty_process, 0, FALSE, DUPLICATE_SAME_ACCESS);
  CloseHandle(pi.hThread);
  XProcessHandle *p = &x_process_handles[slot];
  memset(p, 0, sizeof *p);
  p->used = true;
  p->pid = pi.dwProcessId;
  p->process = pi.hProcess;
  return x_ok_int((int64_t)(slot + 1));
#else
  XStr *program = x_require_string(program_v, "pty.spawn needs a string program");
  XList *args = x_require_list(args_v, "pty.spawn needs a list of argument strings");
  x_list_to_generic(args);
  XStr *cwd_s = x_require_string(cwd_v, "pty.spawn needs a string working directory");
  int slave = (int)x_int_arg(slave_v, "pty.spawn needs a slave file descriptor");
  int slot = -1;
  for (int i = 0; i < X_MAX_PROCESS_HANDLES; i++) {
    if (!x_process_handles[i].used) { slot = i; break; }
  }
  if (slot < 0) return x_rt_errmsg(10, "pty.spawn: too many child processes");
  char *prog = (char *)malloc(program->len + 1);
  if (!prog) x_panic("out of memory");
  memcpy(prog, program->data, program->len); prog[program->len] = '\0';
  size_t nargs = args->len;
  char **argv = (char **)malloc((nargs + 2) * sizeof(char *));
  if (!argv) { free(prog); x_panic("out of memory"); }
  argv[0] = prog;
  for (size_t i = 0; i < nargs; i++) {
    XStr *arg = NULL;
    if (!x_try_string(args->items[i], &arg)) {
      for (size_t k = 0; k < i; k++) free(argv[k + 1]);
      free(argv); free(prog);
      return x_rt_errmsg(4, "pty.spawn: arguments must be strings");
    }
    argv[i + 1] = (char *)malloc(arg->len + 1);
    if (!argv[i + 1]) x_panic("out of memory");
    memcpy(argv[i + 1], arg->data, arg->len);
    argv[i + 1][arg->len] = '\0';
  }
  argv[nargs + 1] = NULL;
  char *cwd = NULL;
  if (cwd_s->len > 0) {
    cwd = (char *)malloc(cwd_s->len + 1);
    if (!cwd) x_panic("out of memory");
    memcpy(cwd, cwd_s->data, cwd_s->len); cwd[cwd_s->len] = '\0';
  }
  int exec_pipe[2] = {-1, -1};
  if (pipe(exec_pipe) != 0) {
    int err = errno;
    for (size_t i = 0; i <= nargs; i++) free(argv[i]);
    free(argv); free(cwd);
    return x_rt_platform_errno_error(err);
  }
  fcntl(exec_pipe[1], F_SETFD, FD_CLOEXEC);
  pid_t pid = fork();
  if (pid < 0) {
    int err = errno;
    close(exec_pipe[0]); close(exec_pipe[1]);
    for (size_t i = 0; i <= nargs; i++) free(argv[i]);
    free(argv); free(cwd);
    return x_rt_platform_errno_error(err);
  }
  if (pid == 0) {
    (void)setsid();
    ioctl(slave, TIOCSCTTY, 0);
    if (dup2(slave, STDIN_FILENO) < 0 || dup2(slave, STDOUT_FILENO) < 0 || dup2(slave, STDERR_FILENO) < 0) _exit(127);
    if (slave > 2) close(slave);
    close(exec_pipe[0]);
    if (cwd && chdir(cwd) != 0) {
      int e = errno;
      (void)!write(exec_pipe[1], &e, sizeof e);
      _exit(127);
    }
    execvp(prog, argv);
    int e = errno;
    (void)!write(exec_pipe[1], &e, sizeof e);
    _exit(127);
  }
  close(exec_pipe[1]);
  int exec_errno = 0;
  ssize_t got_errno = read(exec_pipe[0], &exec_errno, sizeof exec_errno);
  close(exec_pipe[0]);
  if (got_errno == (ssize_t)sizeof exec_errno) {
    int st = 0;
    while (waitpid(pid, &st, 0) < 0 && errno == EINTR) {}
    for (size_t i = 0; i <= nargs; i++) free(argv[i]);
    free(argv); free(cwd);
    return x_rt_platform_errno_error(exec_errno ? exec_errno : EIO);
  }
  XProcessHandle *p = &x_process_handles[slot];
  memset(p, 0, sizeof *p);
  p->used = true;
  p->new_group = true;
  p->pid = pid;
  p->pgid = pid;
  p->in_w = -1;
  p->out_r = -1;
  p->err_r = -1;
  for (size_t i = 0; i <= nargs; i++) free(argv[i]);
  free(argv);
  free(cwd);
  return x_ok_int((int64_t)(slot + 1));
#endif
}

static XVal x_builtin_pty_resize(XVal fd_v, XVal rows_v, XVal cols_v) {
#ifdef _WIN32
  int64_t handle = x_int_arg(fd_v, "pty.resize handle");
  int64_t rows = x_int_arg(rows_v, "pty.resize rows");
  int64_t cols = x_int_arg(cols_v, "pty.resize cols");
  if (rows < 0 || cols < 0 || rows > 32767 || cols > 32767)
    return x_rt_errmsg(4, "pty.resize: dimensions are out of range");
  XFileSlot *slot = x_file_slot(handle, false);
  if (!slot || slot->kind != 3 || !slot->pty_pc)
    return x_rt_errmsg(11, "pty.resize: invalid or closed pty handle");
  COORD size;
  size.X = (SHORT)cols;
  size.Y = (SHORT)rows;
  HRESULT hr = ResizePseudoConsole(slot->pty_pc, size);
  if (FAILED(hr)) return x_rt_hresult_error(hr, "pty.resize: ResizePseudoConsole");
  slot->pty_size = size;
  return x_ok_unit();
#else
  int fd = (int)x_int_arg(fd_v, "pty.resize fd");
  int64_t rows = x_int_arg(rows_v, "pty.resize rows");
  int64_t cols = x_int_arg(cols_v, "pty.resize cols");
  if (rows < 0 || cols < 0 || rows > 65535 || cols > 65535)
    return x_rt_errmsg(4, "pty.resize: dimensions are out of range");
  struct winsize ws;
  memset(&ws, 0, sizeof ws);
  ws.ws_row = (unsigned short)rows;
  ws.ws_col = (unsigned short)cols;
  if (ioctl(fd, TIOCSWINSZ, &ws) != 0) return x_rt_platform_errno_error(errno);
  return x_ok_unit();
#endif
}

static XVal x_builtin_pty_isatty(XVal fd_v) {
#ifdef _WIN32
  int64_t handle = x_int_arg(fd_v, "pty.isatty handle");
  XFileSlot *slot = x_file_slot(handle, false);
  if (slot && slot->kind == 3 && slot->pty_pc) return x_bool(true);
  return x_bool(false);
#else
  int fd = (int)x_int_arg(fd_v, "pty.isatty fd");
  return x_bool(isatty(fd) != 0);
#endif
}

/* flags bit 0: stdin pipe, bit 1: stdout pipe, bit 2: stderr pipe.
   Streams without a pipe inherit the parent's standard stream. */
static XVal x_process_spawn_common(XVal program_v, XVal args_v, XVal cwd_v, int flags) {
  XStr *program = x_require_string(program_v, "process.spawn needs a string program");
  XList *args = x_require_list(args_v, "process.spawn needs a list of argument strings");
  x_list_to_generic(args);
  XStr *cwd_s = x_require_string(cwd_v, "process.spawn needs a string working directory");
  bool want_in = (flags & 1) != 0;
  bool want_out = (flags & 2) != 0;
  bool want_err = (flags & 4) != 0;
  /* bit 3: start the child in its own session/process group (POSIX) or a
     job object (Windows) so kill_tree terminates the whole process tree. */
  bool new_group = (flags & 8) != 0;
  int slot = -1;
  for (int i = 0; i < X_MAX_PROCESS_HANDLES; i++) {
    if (!x_process_handles[i].used) { slot = i; break; }
  }
  if (slot < 0) return x_rt_errmsg(10, "process.spawn: too many child processes");
#ifdef _WIN32
  wchar_t *wprogram = x_rt_wide_from_utf8(program->data);
  if (!wprogram) return x_rt_errmsg(4, "process.spawn: invalid UTF-8 program name");
  XWBuf cmdline = {0};
  xw_quote_arg(&cmdline, wprogram);
  for (size_t i = 0; i < args->len; i++) {
    XStr *arg = NULL;
    if (!x_try_string(args->items[i], &arg)) {
      free(wprogram); free(cmdline.data);
      return x_rt_errmsg(4, "process.spawn: arguments must be strings");
    }
    wchar_t *wa = x_rt_wide_from_utf8(arg->data);
    if (!wa) { free(wprogram); free(cmdline.data); return x_rt_errmsg(4, "process.spawn: invalid UTF-8 argument"); }
    xw_putc(&cmdline, L' ');
    xw_quote_arg(&cmdline, wa);
    free(wa);
  }
  wchar_t *wcwd = NULL;
  if (cwd_s->len > 0) {
    char *tmp = (char *)malloc(cwd_s->len + 1);
    if (!tmp) { free(wprogram); free(cmdline.data); x_panic("out of memory"); }
    memcpy(tmp, cwd_s->data, cwd_s->len); tmp[cwd_s->len] = '\0';
    wcwd = x_rt_wide_from_utf8(tmp);
    free(tmp);
    if (!wcwd) { free(wprogram); free(cmdline.data); return x_rt_errmsg(4, "process.spawn: invalid UTF-8 cwd"); }
  }
  SECURITY_ATTRIBUTES sa;
  memset(&sa, 0, sizeof sa);
  sa.nLength = (DWORD)sizeof sa;
  sa.bInheritHandle = TRUE;
  HANDLE in_r = NULL, in_w = NULL, out_r = NULL, out_w = NULL, err_r = NULL, err_w = NULL;
  bool pipe_ok = true;
  if (want_in) {
    if (!CreatePipe(&in_r, &in_w, &sa, 0)) pipe_ok = false;
    else SetHandleInformation(in_w, HANDLE_FLAG_INHERIT, 0);
  }
  if (pipe_ok && want_out) {
    if (!CreatePipe(&out_r, &out_w, &sa, 0)) pipe_ok = false;
    else SetHandleInformation(out_r, HANDLE_FLAG_INHERIT, 0);
  }
  if (pipe_ok && want_err) {
    if (!CreatePipe(&err_r, &err_w, &sa, 0)) pipe_ok = false;
    else SetHandleInformation(err_r, HANDLE_FLAG_INHERIT, 0);
  }
  if (!pipe_ok) {
    DWORD perr = GetLastError();
    if (in_r) CloseHandle(in_r); if (in_w) CloseHandle(in_w);
    if (out_r) CloseHandle(out_r); if (out_w) CloseHandle(out_w);
    if (err_r) CloseHandle(err_r); if (err_w) CloseHandle(err_w);
    free(wprogram); free(cmdline.data); free(wcwd);
    return x_rt_windows_error(perr);
  }
  HANDLE hin = in_r, hout = out_w, herr = err_w;
  HANDLE dup_in = NULL, dup_out = NULL, dup_err = NULL;
  bool any_pipe = want_in || want_out || want_err;
  if (any_pipe) {
    if (!want_in) {
      HANDLE src = GetStdHandle(STD_INPUT_HANDLE);
      if (src && src != INVALID_HANDLE_VALUE
          && DuplicateHandle(GetCurrentProcess(), src, GetCurrentProcess(), &dup_in, 0, TRUE, DUPLICATE_SAME_ACCESS)) hin = dup_in;
      else hin = NULL;
    }
    if (!want_out) {
      HANDLE src = GetStdHandle(STD_OUTPUT_HANDLE);
      if (src && src != INVALID_HANDLE_VALUE
          && DuplicateHandle(GetCurrentProcess(), src, GetCurrentProcess(), &dup_out, 0, TRUE, DUPLICATE_SAME_ACCESS)) hout = dup_out;
      else hout = NULL;
    }
    if (!want_err) {
      HANDLE src = GetStdHandle(STD_ERROR_HANDLE);
      if (src && src != INVALID_HANDLE_VALUE
          && DuplicateHandle(GetCurrentProcess(), src, GetCurrentProcess(), &dup_err, 0, TRUE, DUPLICATE_SAME_ACCESS)) herr = dup_err;
      else herr = NULL;
    }
  }
  STARTUPINFOW si;
  memset(&si, 0, sizeof si);
  si.cb = (DWORD)sizeof si;
  if (any_pipe) {
    si.dwFlags = STARTF_USESTDHANDLES;
    si.hStdInput = hin;
    si.hStdOutput = hout;
    si.hStdError = herr;
  }
  PROCESS_INFORMATION pi;
  memset(&pi, 0, sizeof pi);
  DWORD create_flags = new_group ? (CREATE_NEW_PROCESS_GROUP | CREATE_SUSPENDED) : 0;
  BOOL ok = CreateProcessW(NULL, cmdline.data, NULL, NULL, TRUE, create_flags, NULL, wcwd, &si, &pi);
  DWORD create_err = ok ? 0 : GetLastError();
  HANDLE job = NULL;
  if (ok && new_group) {
    job = CreateJobObjectW(NULL, NULL);
    if (job) {
      JOBOBJECT_EXTENDED_LIMIT_INFORMATION jeli;
      memset(&jeli, 0, sizeof jeli);
      jeli.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
      SetInformationJobObject(job, JobObjectExtendedLimitInformation, &jeli, sizeof jeli);
      if (!AssignProcessToJobObject(job, pi.hProcess)) {
        CloseHandle(job);
        job = NULL;
      }
    }
    ResumeThread(pi.hThread);
  }
  free(wprogram);
  free(cmdline.data);
  free(wcwd);
  if (want_in) CloseHandle(in_r);
  if (want_out) CloseHandle(out_w);
  if (want_err) CloseHandle(err_w);
  if (dup_in) CloseHandle(dup_in);
  if (dup_out) CloseHandle(dup_out);
  if (dup_err) CloseHandle(dup_err);
  if (!ok) {
    if (in_w) CloseHandle(in_w);
    if (out_r) CloseHandle(out_r);
    if (err_r) CloseHandle(err_r);
    return x_rt_windows_error(create_err);
  }
  CloseHandle(pi.hThread);
  XProcessHandle *p = &x_process_handles[slot];
  memset(p, 0, sizeof *p);
  p->used = true;
  p->new_group = new_group;
  p->pid = pi.dwProcessId;
  p->process = pi.hProcess;
  p->job = job;
  p->in_w = want_in ? in_w : NULL;
  p->out_r = want_out ? out_r : NULL;
  p->err_r = want_err ? err_r : NULL;
  p->stdin_open = want_in;
  p->stdout_open = want_out;
  p->stderr_open = want_err;
  return x_rt_result2(0, x_int((int64_t)(slot + 1)));
#else
  char *prog = (char *)malloc(program->len + 1);
  if (!prog) x_panic("out of memory");
  memcpy(prog, program->data, program->len); prog[program->len] = '\0';
  size_t nargs = args->len;
  char **argv = (char **)malloc((nargs + 2) * sizeof(char *));
  if (!argv) { free(prog); x_panic("out of memory"); }
  argv[0] = prog;
  for (size_t i = 0; i < nargs; i++) {
    XStr *arg = NULL;
    if (!x_try_string(args->items[i], &arg)) {
      for (size_t k = 0; k < i; k++) free(argv[k + 1]);
      free(argv); free(prog);
      return x_rt_errmsg(4, "process.spawn: arguments must be strings");
    }
    argv[i + 1] = (char *)malloc(arg->len + 1);
    if (!argv[i + 1]) x_panic("out of memory");
    memcpy(argv[i + 1], arg->data, arg->len);
    argv[i + 1][arg->len] = '\0';
  }
  argv[nargs + 1] = NULL;
  char *cwd = NULL;
  if (cwd_s->len > 0) {
    cwd = (char *)malloc(cwd_s->len + 1);
    if (!cwd) x_panic("out of memory");
    memcpy(cwd, cwd_s->data, cwd_s->len); cwd[cwd_s->len] = '\0';
  }
  int in_pipe[2] = {-1, -1}, out_pipe[2] = {-1, -1}, err_pipe[2] = {-1, -1}, exec_pipe[2] = {-1, -1};
  int failure_errno = 0;
  pid_t pid = -1;
  XVal result = XV_UNIT;
  if ((want_in && pipe(in_pipe) != 0) || (want_out && pipe(out_pipe) != 0)
      || (want_err && pipe(err_pipe) != 0) || pipe(exec_pipe) != 0) {
    failure_errno = errno;
    goto fail;
  }
  fcntl(exec_pipe[1], F_SETFD, FD_CLOEXEC);
  pid = fork();
  if (pid < 0) {
    failure_errno = errno;
    goto fail;
  }
  if (pid == 0) {
    if (new_group) {
      /* New session and process group: the child has no controlling
         terminal and kill(-pgid, sig) reaches it and every descendant that
         did not create its own group. */
      (void)setsid();
    }
    if ((want_in && dup2(in_pipe[0], STDIN_FILENO) < 0)
        || (want_out && dup2(out_pipe[1], STDOUT_FILENO) < 0)
        || (want_err && dup2(err_pipe[1], STDERR_FILENO) < 0)) _exit(127);
    if (in_pipe[0] >= 0) close(in_pipe[0]);
    if (in_pipe[1] >= 0) close(in_pipe[1]);
    if (out_pipe[0] >= 0) close(out_pipe[0]);
    if (out_pipe[1] >= 0) close(out_pipe[1]);
    if (err_pipe[0] >= 0) close(err_pipe[0]);
    if (err_pipe[1] >= 0) close(err_pipe[1]);
    if (exec_pipe[0] >= 0) close(exec_pipe[0]);
    if (cwd && chdir(cwd) != 0) {
      int e = errno;
      (void)!write(exec_pipe[1], &e, sizeof e);
      _exit(127);
    }
    execvp(prog, argv);
    int e = errno;
    (void)!write(exec_pipe[1], &e, sizeof e);
    _exit(127);
  }
  if (want_in) x_close_fd(&in_pipe[0]);
  if (want_out) x_close_fd(&out_pipe[1]);
  if (want_err) x_close_fd(&err_pipe[1]);
  x_close_fd(&exec_pipe[1]);
  int exec_errno = 0;
  ssize_t got_errno = read(exec_pipe[0], &exec_errno, sizeof exec_errno);
  x_close_fd(&exec_pipe[0]);
  if (got_errno == (ssize_t)sizeof exec_errno) {
    if (want_in) x_close_fd(&in_pipe[1]);
    if (want_out) x_close_fd(&out_pipe[0]);
    if (want_err) x_close_fd(&err_pipe[0]);
    int st = 0;
    while (waitpid(pid, &st, 0) < 0 && errno == EINTR) {}
    pid = -1;
    failure_errno = exec_errno;
    goto fail;
  }
  {
    XProcessHandle *p = &x_process_handles[slot];
    memset(p, 0, sizeof *p);
    p->used = true;
    p->new_group = new_group;
    p->pid = pid;
    p->pgid = new_group ? pid : 0;
    p->in_w = in_pipe[1];
    p->out_r = out_pipe[0];
    p->err_r = err_pipe[0];
    p->stdin_open = want_in;
    p->stdout_open = want_out;
    p->stderr_open = want_err;
  }
  for (size_t i = 0; i <= nargs; i++) free(argv[i]);
  free(argv);
  free(cwd);
  return x_rt_result2(0, x_int((int64_t)(slot + 1)));
fail:
  if (pid > 0) { int st = 0; while (waitpid(pid, &st, 0) < 0 && errno == EINTR) {} }
  if (in_pipe[0] >= 0) close(in_pipe[0]);
  if (in_pipe[1] >= 0) close(in_pipe[1]);
  if (out_pipe[0] >= 0) close(out_pipe[0]);
  if (out_pipe[1] >= 0) close(out_pipe[1]);
  if (err_pipe[0] >= 0) close(err_pipe[0]);
  if (err_pipe[1] >= 0) close(err_pipe[1]);
  if (exec_pipe[0] >= 0) close(exec_pipe[0]);
  if (exec_pipe[1] >= 0) close(exec_pipe[1]);
  for (size_t i = 0; i <= nargs; i++) free(argv[i]);
  free(argv);
  free(cwd);
  if (failure_errno != 0)
    result = x_rt_errmsg(x_rt_status_from_errno(failure_errno), strerror(failure_errno));
  else
    result = x_rt_errmsg(10, "process.spawn: failed to start process");
  return result;
#endif
}

static XVal x_builtin_process_spawn(XVal program_v, XVal args_v, XVal cwd_v) {
  return x_process_spawn_common(program_v, args_v, cwd_v, 7);
}

static XVal x_builtin_process_spawn_ex(XVal program_v, XVal args_v, XVal cwd_v, XVal flags_v) {
  int64_t flags = x_int_arg(flags_v, "_runtime_process_spawn_ex needs an integer flag mask");
  return x_process_spawn_common(program_v, args_v, cwd_v, (int)(flags & 15));
}

static XVal x_builtin_process_id(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "_runtime_process_id needs a handle");
  XProcessHandle *p = x_process_get(handle);
  if (!p) return x_rt_errmsg(11, "process.id: invalid process handle");
#ifdef _WIN32
  return x_rt_result2(0, x_int((int64_t)p->pid));
#else
  return x_rt_result2(0, x_int((int64_t)p->pid));
#endif
}

static XVal x_builtin_process_read_stream(XVal handle_v, XVal max_v, bool is_stderr) {
  int64_t handle = x_int_arg(handle_v, "_runtime_process_read needs a handle");
  int64_t max_bytes = x_int_arg(max_v, "_runtime_process_read needs a byte count");
  if (max_bytes <= 0) x_panic("process.read: max_bytes must be positive");
  if (max_bytes > 1073741824LL) x_panic("process.read: max_bytes is too large");
  XProcessHandle *p = x_process_get(handle);
  if (!p) return x_rt_errmsg(11, "process.read: invalid process handle");
  bool *open = is_stderr ? &p->stderr_open : &p->stdout_open;
  if (!*open) return x_rt_result2(0, x_rt_bytes_from_data("", 0));
  char *buf = (char *)malloc((size_t)max_bytes);
  if (!buf) x_panic("out of memory");
  size_t got_total = 0;
#ifdef _WIN32
  HANDLE h = is_stderr ? p->err_r : p->out_r;
  DWORD got = 0;
  x_gil_release();
  BOOL ok = ReadFile(h, buf, (DWORD)max_bytes, &got, NULL);
  DWORD err = ok ? 0 : GetLastError();
  x_gil_acquire();
  if (!ok) {
    free(buf);
    if (err == ERROR_BROKEN_PIPE || err == ERROR_HANDLE_EOF) {
      CloseHandle(h);
      if (is_stderr) p->err_r = NULL; else p->out_r = NULL;
      *open = false;
      return x_rt_result2(0, x_rt_bytes_from_data("", 0));
    }
    return x_rt_windows_error(err);
  }
  got_total = (size_t)got;
  if (got == 0) {
    CloseHandle(h);
    if (is_stderr) p->err_r = NULL; else p->out_r = NULL;
    *open = false;
  }
#else
  int fd = is_stderr ? p->err_r : p->out_r;
  for (;;) {
    x_gil_release();
    ssize_t got = read(fd, buf, (size_t)max_bytes);
    int err = errno;
    x_gil_acquire();
    if (got < 0 && err == EINTR) continue;
    if (got < 0) {
      free(buf);
      errno = err;
      return x_rt_errno_error();
    }
    got_total = (size_t)got;
    if (got == 0) {
      close(fd);
      if (is_stderr) p->err_r = -1; else p->out_r = -1;
      *open = false;
    }
    break;
  }
#endif
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal data = x_rt_bytes_from_data(buf, got_total);
  XVal out = x_rt_result2(0, data);
  x_gc_suppress = old;
  free(buf);
  return out;
}

static XVal x_builtin_process_read_stdout(XVal handle_v, XVal max_v) {
  return x_builtin_process_read_stream(handle_v, max_v, false);
}

static XVal x_builtin_process_read_stderr(XVal handle_v, XVal max_v) {
  return x_builtin_process_read_stream(handle_v, max_v, true);
}

static XVal x_builtin_process_write_stdin(XVal handle_v, XVal bytes_v) {
  int64_t handle = x_int_arg(handle_v, "_runtime_process_write_stdin needs a handle");
  XBuilder *b = x_require_bytes(bytes_v, "process.write_stdin needs Bytes");
  XProcessHandle *p = x_process_get(handle);
  if (!p) return x_rt_errmsg(11, "process.write_stdin: invalid process handle");
  if (!p->stdin_open) return x_rt_errmsg(11, "process.write_stdin: stdin is closed");
#ifdef _WIN32
  DWORD written = 0;
  x_gil_release();
  BOOL ok = b->len == 0 ? TRUE : WriteFile(p->in_w, b->data, (DWORD)b->len, &written, NULL);
  DWORD err = ok ? 0 : GetLastError();
  x_gil_acquire();
  if (!ok) {
    if (err == ERROR_BROKEN_PIPE || err == ERROR_NO_DATA)
      return x_rt_errmsg(10, "process.write_stdin: child stdin is closed");
    return x_rt_windows_error(err);
  }
  return x_rt_result2(0, x_int((int64_t)written));
#else
  size_t off = 0;
  while (off < b->len) {
    x_gil_release();
    ssize_t w = write(p->in_w, b->data + off, b->len - off);
    int err = errno;
    x_gil_acquire();
    if (w < 0) {
      if (err == EINTR) continue;
      if (err == EPIPE) return x_rt_errmsg(10, "process.write_stdin: child stdin is closed");
      errno = err;
      return x_rt_errno_error();
    }
    if (w == 0) break;
    off += (size_t)w;
  }
  return x_rt_result2(0, x_int((int64_t)off));
#endif
}

static XVal x_builtin_process_close_stdin(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "_runtime_process_close_stdin needs a handle");
  XProcessHandle *p = x_process_get(handle);
  if (!p) return x_rt_errmsg(11, "process.close_stdin: invalid process handle");
  if (p->stdin_open) {
#ifdef _WIN32
    if (p->in_w) CloseHandle(p->in_w);
    p->in_w = NULL;
#else
    if (p->in_w >= 0) close(p->in_w);
    p->in_w = -1;
#endif
    p->stdin_open = false;
  }
  return x_rt_result2(0, XV_UNIT);
}

static XVal x_builtin_process_wait(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "_runtime_process_wait needs a handle");
  XProcessHandle *p = x_process_get(handle);
  if (!p) return x_rt_errmsg(11, "process.wait: invalid process handle");
  if (!p->exited) {
#ifdef _WIN32
    x_gil_release();
    DWORD wr = WaitForSingleObject(p->process, INFINITE);
    x_gil_acquire();
    if (wr != WAIT_OBJECT_0) return x_rt_windows_error(GetLastError());
    DWORD code = 0;
    if (!GetExitCodeProcess(p->process, &code)) return x_rt_windows_error(GetLastError());
    p->exit_kind = 0;
    p->exit_code = (int64_t)code;
    p->exited = true;
#else
    int status = 0;
    for (;;) {
      x_gil_release();
      pid_t r = waitpid(p->pid, &status, 0);
      int err = errno;
      x_gil_acquire();
      if (r < 0 && err == EINTR) continue;
      if (r < 0) { errno = err; return x_rt_errno_error(); }
      break;
    }
    if (WIFEXITED(status)) { p->exit_kind = 0; p->exit_code = WEXITSTATUS(status); }
    else if (WIFSIGNALED(status)) { p->exit_kind = 1; p->exit_code = WTERMSIG(status); }
    else { p->exit_kind = 0; p->exit_code = 0; }
    p->exited = true;
#endif
  }
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal vals[2] = { x_int(p->exit_kind), x_int(p->exit_code) };
  XVal payload = x_make_tuple(2, vals);
  XVal out = x_rt_result2(0, payload);
  x_gc_suppress = old;
  return out;
}

/* Result<(finished: boolean, kind: integer, code: integer)>. */
static XVal x_builtin_process_try_wait(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "_runtime_process_try_wait needs a handle");
  XProcessHandle *p = x_process_get(handle);
  if (!p) return x_rt_errmsg(11, "process.try_wait: invalid process handle");
  bool finished = p->exited;
  if (!finished) {
#ifdef _WIN32
    DWORD wr = WaitForSingleObject(p->process, 0);
    if (wr == WAIT_TIMEOUT) {
      finished = false;
    } else if (wr == WAIT_OBJECT_0) {
      DWORD code = 0;
      if (!GetExitCodeProcess(p->process, &code)) return x_rt_windows_error(GetLastError());
      p->exit_kind = 0;
      p->exit_code = (int64_t)code;
      p->exited = true;
      finished = true;
    } else {
      return x_rt_windows_error(GetLastError());
    }
#else
    int status = 0;
    pid_t r = waitpid(p->pid, &status, WNOHANG);
    if (r == 0) {
      finished = false;
    } else if (r == p->pid) {
      if (WIFEXITED(status)) { p->exit_kind = 0; p->exit_code = WEXITSTATUS(status); }
      else if (WIFSIGNALED(status)) { p->exit_kind = 1; p->exit_code = WTERMSIG(status); }
      else { p->exit_kind = 0; p->exit_code = 0; }
      p->exited = true;
      finished = true;
    } else if (r < 0 && errno == ECHILD) {
      p->exited = true;
      finished = true;
    } else {
      return x_rt_errno_error();
    }
#endif
  }
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal vals[3] = { x_bool(finished), x_int(p->exit_kind), x_int(p->exit_code) };
  XVal payload = x_make_tuple(3, vals);
  XVal out = x_rt_result2(0, payload);
  x_gc_suppress = old;
  return out;
}

static XVal x_builtin_process_kill_tree(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "_runtime_process_kill_tree needs a handle");
  XProcessHandle *p = x_process_get(handle);
  if (!p) return x_rt_errmsg(11, "process.kill_tree: invalid process handle");
#ifdef _WIN32
  if (p->job) {
    TerminateJobObject(p->job, 1);
  } else if (!p->exited) {
    /* Without a job object, walk the snapshot of child processes whose
       parent is p->pid (best effort, like taskkill /T). */
    HANDLE snap = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
    if (snap != INVALID_HANDLE_VALUE) {
      PROCESSENTRY32W pe;
      memset(&pe, 0, sizeof pe);
      pe.dwSize = (DWORD)sizeof pe;
      if (Process32FirstW(snap, &pe)) {
        do {
          if (pe.th32ParentProcessID == p->pid) {
            HANDLE child = OpenProcess(PROCESS_TERMINATE, FALSE, pe.th32ProcessID);
            if (child) { TerminateProcess(child, 1); CloseHandle(child); }
          }
        } while (Process32NextW(snap, &pe));
      }
      CloseHandle(snap);
    }
    TerminateProcess(p->process, 1);
  }
#else
  if (p->exited) return x_rt_result2(0, XV_UNIT);
  if (p->pgid > 0) {
    if (kill(-p->pgid, SIGKILL) != 0 && errno != ESRCH) {
      /* Fall back to signalling the leader alone. */
      if (kill(p->pid, SIGKILL) != 0 && errno != ESRCH) return x_rt_errno_error();
    }
  } else {
    if (kill(p->pid, SIGKILL) != 0 && errno != ESRCH) return x_rt_errno_error();
  }
#endif
  return x_rt_result2(0, XV_UNIT);
}

static XVal x_builtin_process_group_leader(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "_runtime_process_group_leader needs a handle");
  XProcessHandle *p = x_process_get(handle);
  if (!p) return x_rt_errmsg(11, "process.group_leader: invalid process handle");
#ifdef _WIN32
  return x_rt_result2(0, x_int(p->new_group ? (int64_t)p->pid : 0));
#else
  return x_rt_result2(0, x_int(p->pgid > 0 ? (int64_t)p->pgid : 0));
#endif
}

// Portable process-group signal (POSIX kill(-pgid, sig); Windows job
// termination when the process runs in a job, else TerminateProcess).
static XVal x_builtin_process_signal_group(XVal handle_v, XVal sig_v) {
  int64_t handle = x_int_arg(handle_v, "_runtime_process_signal_group needs a handle");
  int64_t sig = x_int_arg(sig_v, "_runtime_process_signal_group needs a signal number");
#ifdef _WIN32
  (void)sig;
  return x_builtin_process_kill_tree(handle_v);
#else
  XProcessHandle *p = x_process_get(handle);
  if (!p) return x_rt_errmsg(11, "process.signal_group: invalid process handle");
  if (p->exited) return x_rt_result2(0, XV_UNIT);
  if (p->pgid > 0) {
    if (kill(-p->pgid, (int)sig) != 0 && errno != ESRCH) return x_rt_errno_error();
  } else {
    if (kill(p->pid, (int)sig) != 0 && errno != ESRCH) return x_rt_errno_error();
  }
  return x_rt_result2(0, XV_UNIT);
#endif
}

static XVal x_builtin_process_setpgid(XVal handle_v, XVal pgid_v) {
  int64_t handle = x_int_arg(handle_v, "_runtime_process_setpgid needs a handle");
  int64_t pgid = x_int_arg(pgid_v, "_runtime_process_setpgid needs a process group id");
#ifdef _WIN32
  (void)handle; (void)pgid;
  return x_raw_unsupported("process.setpgid");
#else
  XProcessHandle *p = x_process_get(handle);
  if (!p) return x_rt_errmsg(11, "process.setpgid: invalid process handle");
  if (p->exited) return x_rt_errmsg(11, "process.setpgid: process has exited");
  pid_t target = pgid == 0 ? p->pid : (pid_t)pgid;
  if (setpgid(p->pid, target) != 0) return x_rt_errno_error();
  p->pgid = target > 0 ? target : p->pid;
  return x_rt_result2(0, XV_UNIT);
#endif
}

static XVal x_builtin_process_kill(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "_runtime_process_kill needs a handle");
  XProcessHandle *p = x_process_get(handle);
  if (!p) return x_rt_errmsg(11, "process.kill: invalid process handle");
  if (p->exited) return x_rt_result2(0, XV_UNIT);
#ifdef _WIN32
  if (!TerminateProcess(p->process, 1)) {
    DWORD err = GetLastError();
    if (!p->exited) return x_rt_windows_error(err);
  }
#else
  if (kill(p->pid, SIGKILL) != 0 && errno != ESRCH) return x_rt_errno_error();
#endif
  return x_rt_result2(0, XV_UNIT);
}

static XVal x_builtin_process_destroy(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "_runtime_process_destroy needs a handle");
  XProcessHandle *p = x_process_get(handle);
  if (!p) return x_rt_errmsg(11, "process.destroy: invalid process handle");
#ifdef _WIN32
  if (p->in_w) CloseHandle(p->in_w);
  if (p->out_r) CloseHandle(p->out_r);
  if (p->err_r) CloseHandle(p->err_r);
  if (p->job) CloseHandle(p->job);
  if (p->process) CloseHandle(p->process);
  memset(p, 0, sizeof *p);
#else
  int was_exited = p->exited;
  pid_t saved_pid = p->pid;
  if (p->in_w >= 0) close(p->in_w);
  if (p->out_r >= 0) close(p->out_r);
  if (p->err_r >= 0) close(p->err_r);
  memset(p, 0, sizeof *p);
  p->in_w = -1;
  p->out_r = -1;
  p->err_r = -1;
  if (!was_exited) {
    int st = 0;
    waitpid(saved_pid, &st, WNOHANG);
  }
#endif
  return x_rt_result2(0, XV_UNIT);
}

/* ------------------------------------------------------------------ */
/* Library-level thread handles (spawn / join / detach)               */
/* ------------------------------------------------------------------ */

static void x_thread_handle_body(XThreadHandle *h) {
  x_thread_attach();
  XVal closure = h->closure;
  XVal result = x_call_closure(closure, 0, NULL, NULL);
  bool threw = x_has_throw();
  XVal tv = threw ? x_get_throw() : XV_NONE;
  if (threw) x_clear_throw();
  /* Still under the runtime lock: publish results before leaving. */
  h->closure = XV_NONE;
  h->result = result;
  h->throw_value = tv;
  h->threw = threw;
  h->finished = true;
  if (h->detached) {
#ifdef _WIN32
    if (h->thread) { CloseHandle(h->thread); h->thread = NULL; }
#endif
    h->used = false;
    h->result = XV_NONE;
    h->throw_value = XV_NONE;
    h->threw = false;
  }
  x_thread_detach();
}

#ifdef _WIN32
static DWORD WINAPI x_thread_handle_entry(LPVOID arg) {
  x_thread_handle_body((XThreadHandle *)arg);
  return 0;
}
#else
static void *x_thread_handle_entry(void *arg) {
  x_thread_handle_body((XThreadHandle *)arg);
  return NULL;
}
#endif

static XVal x_thread_spawn_common(XVal closure_v, int64_t stack_size) {
  if (!xv_is_ptr(closure_v)) x_panic("thread.spawn needs a function value");
  XObj *co = (XObj *)x_ptr_value(closure_v);
  if (X_KIND(co) != K_CLOSURE) x_panic("thread.spawn needs a function value");
  int slot = -1;
  for (int i = 0; i < X_MAX_THREAD_HANDLES; i++) {
    if (!x_thread_handles[i].used) { slot = i; break; }
  }
  if (slot < 0) x_panic("thread.spawn: too many thread handles");
  XThreadHandle *h = &x_thread_handles[slot];
  memset(h, 0, sizeof *h);
  h->used = true;
  h->closure = closure_v;
  h->result = XV_NONE;
  h->throw_value = XV_NONE;
#ifdef _WIN32
  h->thread = CreateThread(NULL, stack_size > 0 ? (SIZE_T)stack_size : 0,
                           x_thread_handle_entry, h, 0, &h->thread_id);
  if (!h->thread) {
    h->used = false;
    h->closure = XV_NONE;
    x_panic("thread.spawn: failed to start thread");
  }
#else
  pthread_attr_t attr;
  pthread_attr_init(&attr);
  if (stack_size > 0) {
#ifdef _SC_THREAD_STACK_MIN
    long min_stack = sysconf(_SC_THREAD_STACK_MIN);
    if (min_stack > 0 && stack_size < (int64_t)min_stack) stack_size = (int64_t)min_stack;
#endif
    pthread_attr_setstacksize(&attr, (size_t)stack_size);
  }
  int rc = pthread_create(&h->thread, &attr, x_thread_handle_entry, h);
  pthread_attr_destroy(&attr);
  if (rc != 0) {
    h->used = false;
    h->closure = XV_NONE;
    x_panic("thread.spawn: failed to start thread");
  }
#endif
  return x_int((int64_t)(slot + 1));
}

static XVal x_builtin_thread_spawn(XVal closure_v) {
  return x_thread_spawn_common(closure_v, 0);
}

static XVal x_builtin_thread_spawn_with_stack(XVal closure_v, XVal stack_v) {
  int64_t stack_size = x_int_arg(stack_v, "_runtime_thread_spawn_with_stack needs a stack size in bytes");
  if (stack_size < 0) stack_size = 0;
  return x_thread_spawn_common(closure_v, stack_size);
}

static XVal x_builtin_thread_join(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "_runtime_thread_join needs a handle");
  if (handle < 1 || handle > X_MAX_THREAD_HANDLES) return x_rt_errmsg(11, "thread.join: invalid thread handle");
  XThreadHandle *h = &x_thread_handles[handle - 1];
  if (!h->used) return x_rt_errmsg(11, "thread.join: invalid or already joined thread handle");
  if (h->detached) return x_rt_errmsg(11, "thread.join: thread was detached");
#ifdef _WIN32
  x_gil_release();
  DWORD wr = WaitForSingleObject(h->thread, INFINITE);
  x_gil_acquire();
  if (wr != WAIT_OBJECT_0) return x_rt_errmsg(10, "thread.join: failed to wait for thread");
  CloseHandle(h->thread);
  h->thread = NULL;
#else
  pthread_t tid = h->thread;
  x_gil_release();
  int rc = pthread_join(tid, NULL);
  x_gil_acquire();
  if (rc != 0) return x_rt_errmsg(10, "thread.join: failed to wait for thread");
#endif
  XVal out = x_rt_result2(0, h->result);
  bool threw = h->threw;
  XVal tv = h->throw_value;
  if (threw && !x_has_throw()) x_set_throw(tv);
  h->used = false;
  h->closure = XV_NONE;
  h->result = XV_NONE;
  h->throw_value = XV_NONE;
  h->threw = false;
  h->finished = true;
  return out;
}

static XVal x_builtin_thread_is_finished(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "_runtime_thread_is_finished needs a handle");
  if (handle < 1 || handle > X_MAX_THREAD_HANDLES) return x_bool(true);
  XThreadHandle *h = &x_thread_handles[handle - 1];
  if (!h->used) return x_bool(true);
  return x_bool(h->finished);
}

static XVal x_builtin_thread_detach(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "_runtime_thread_detach needs a handle");
  if (handle < 1 || handle > X_MAX_THREAD_HANDLES) return x_rt_errmsg(11, "thread.detach: invalid thread handle");
  XThreadHandle *h = &x_thread_handles[handle - 1];
  if (!h->used || h->detached) return x_rt_errmsg(11, "thread.detach: invalid or already detached thread handle");
  h->detached = true;
#ifdef _WIN32
  if (h->thread) { CloseHandle(h->thread); h->thread = NULL; }
#else
  pthread_detach(h->thread);
#endif
  if (h->finished) {
    h->used = false;
    h->closure = XV_NONE;
    h->result = XV_NONE;
    h->throw_value = XV_NONE;
    h->threw = false;
  }
  return x_rt_result2(0, XV_UNIT);
}

/* -------------------------------- thread --------------------------- */

static XVal x_builtin_thread_current_id(void) {
#ifdef _WIN32
  return x_int((int64_t)(uint64_t)GetCurrentThreadId());
#else
  return x_int((int64_t)(uintptr_t)pthread_self());
#endif
}

static XVal x_builtin_thread_yield(void) {
  x_gil_release();
#ifdef _WIN32
  SwitchToThread();
#else
  sched_yield();
#endif
  x_gil_acquire();
  return XV_UNIT;
}

static XVal x_builtin_thread_available_parallelism(void) {
#ifdef _WIN32
  DWORD count = GetActiveProcessorCount(ALL_PROCESSOR_GROUPS);
  if (count == 0) count = 1;
  return x_int((int64_t)count);
#else
  long count = sysconf(_SC_NPROCESSORS_ONLN);
  if (count < 1) count = 1;
  return x_int((int64_t)count);
#endif
}

/* --------------------------------- sync ---------------------------- */

#define X_MAX_SYNC 512

enum {
  XSYNC_MUTEX = 1,
  XSYNC_RWLOCK,
  XSYNC_ATOMIC_INT,
  XSYNC_ATOMIC_BOOL,
  XSYNC_WAIT_GROUP,
  XSYNC_ONCE,
  XSYNC_CONDVAR
};

typedef struct XSyncMutex {
#ifdef _WIN32
  CRITICAL_SECTION lock;
#else
  pthread_mutex_t lock;
#endif
} XSyncMutex;

typedef struct XSyncRwLock {
#ifdef _WIN32
  SRWLOCK lock;
  int held_mode; /* 0 = none, 1 = shared/read, 2 = exclusive/write */
#else
  pthread_rwlock_t lock;
  int held_mode;
#endif
} XSyncRwLock;

typedef struct XSyncAtomicInt {
#ifdef _WIN32
  volatile LONG64 value;
#else
  int64_t value;
#endif
} XSyncAtomicInt;

typedef struct XSyncAtomicBool {
#ifdef _WIN32
  volatile LONG value;
#else
  int32_t value;
#endif
} XSyncAtomicBool;

typedef struct XSyncWaitGroup {
#ifdef _WIN32
  CONDITION_VARIABLE cv;
  CRITICAL_SECTION lock;
  int64_t count;
#else
  pthread_mutex_t lock;
  pthread_cond_t cv;
  int64_t count;
#endif
} XSyncWaitGroup;

typedef struct XSyncOnce {
#ifdef _WIN32
  volatile LONG state; /* 0 = not started, 1 = running, 2 = finished */
#else
  int32_t state;
#endif
} XSyncOnce;

typedef struct XSyncCondvar {
#ifdef _WIN32
  CONDITION_VARIABLE cv;
#else
  pthread_cond_t cv;
#endif
} XSyncCondvar;

typedef struct XSyncSlot {
  int kind;
  void *native;
} XSyncSlot;

static XSyncSlot x_sync_slots[X_MAX_SYNC];

static XSyncSlot *x_sync_get(int64_t handle, int kind) {
  if (handle < 1 || handle > X_MAX_SYNC) return NULL;
  XSyncSlot *slot = &x_sync_slots[handle - 1];
  if (slot->kind != kind || !slot->native) return NULL;
  return slot;
}

static int x_sync_alloc(int kind, void *native) {
  for (int i = 0; i < X_MAX_SYNC; i++) {
    if (x_sync_slots[i].native == NULL) {
      x_sync_slots[i].kind = kind;
      x_sync_slots[i].native = native;
      return i + 1;
    }
  }
  return -1;
}

static void *x_sync_need_mem(size_t size) {
  void *p = calloc(1, size);
  if (!p) x_panic("out of memory");
  return p;
}

static XVal x_sync_invalid_handle(const char *where) {
  return x_rt_errmsg(11, where);
}

static XVal x_sync_bad_order(void) {
  return x_rt_errmsg(4, "sync: memory order must be an integer from 0 to 4");
}

static bool x_sync_order_ok(XVal order_v) {
  if (!xv_is_int(order_v)) return false;
  int64_t order = x_int_arg(order_v, "sync: memory order must be an integer");
  return order >= 0 && order <= 4;
}

static XVal x_builtin_sync_new_mutex(void) {
  XSyncMutex *m = (XSyncMutex *)x_sync_need_mem(sizeof *m);
#ifdef _WIN32
  InitializeCriticalSection(&m->lock);
#else
  int rc = pthread_mutex_init(&m->lock, NULL);
  if (rc != 0) { free(m); x_panic("sync.mutex: initialization failed"); }
#endif
  int handle = x_sync_alloc(XSYNC_MUTEX, m);
  if (handle < 0) x_panic("sync.mutex: too many synchronization objects");
  return x_int((int64_t)handle);
}

static XVal x_builtin_sync_new_rwlock(void) {
  XSyncRwLock *r = (XSyncRwLock *)x_sync_need_mem(sizeof *r);
#ifdef _WIN32
  InitializeSRWLock(&r->lock);
#else
  int rc = pthread_rwlock_init(&r->lock, NULL);
  if (rc != 0) { free(r); x_panic("sync.rwlock: initialization failed"); }
#endif
  int handle = x_sync_alloc(XSYNC_RWLOCK, r);
  if (handle < 0) x_panic("sync.rwlock: too many synchronization objects");
  return x_int((int64_t)handle);
}

static XVal x_builtin_sync_new_atomic_integer(XVal value_v) {
  int64_t value = x_int_arg(value_v, "sync.atomic_integer: initial value must be an integer");
  XSyncAtomicInt *a = (XSyncAtomicInt *)x_sync_need_mem(sizeof *a);
#ifdef _WIN32
  a->value = (LONG64)value;
#else
  a->value = value;
#endif
  int handle = x_sync_alloc(XSYNC_ATOMIC_INT, a);
  if (handle < 0) x_panic("sync.atomic_integer: too many synchronization objects");
  return x_int((int64_t)handle);
}

static XVal x_builtin_sync_new_atomic_boolean(XVal value_v) {
  bool value = x_bool_req(value_v, "sync.atomic_boolean: initial value must be a boolean");
  XSyncAtomicBool *a = (XSyncAtomicBool *)x_sync_need_mem(sizeof *a);
#ifdef _WIN32
  a->value = value ? 1 : 0;
#else
  a->value = value ? 1 : 0;
#endif
  int handle = x_sync_alloc(XSYNC_ATOMIC_BOOL, a);
  if (handle < 0) x_panic("sync.atomic_boolean: too many synchronization objects");
  return x_int((int64_t)handle);
}

static XVal x_builtin_sync_new_wait_group(void) {
  XSyncWaitGroup *g = (XSyncWaitGroup *)x_sync_need_mem(sizeof *g);
#ifdef _WIN32
  InitializeConditionVariable(&g->cv);
  InitializeCriticalSection(&g->lock);
#else
  int rc = pthread_mutex_init(&g->lock, NULL);
  if (rc != 0) { free(g); x_panic("sync.wait_group: initialization failed"); }
  rc = pthread_cond_init(&g->cv, NULL);
  if (rc != 0) { pthread_mutex_destroy(&g->lock); free(g); x_panic("sync.wait_group: initialization failed"); }
#endif
  g->count = 0;
  int handle = x_sync_alloc(XSYNC_WAIT_GROUP, g);
  if (handle < 0) x_panic("sync.wait_group: too many synchronization objects");
  return x_int((int64_t)handle);
}

static XVal x_builtin_sync_new_once(void) {
  XSyncOnce *o = (XSyncOnce *)x_sync_need_mem(sizeof *o);
#ifdef _WIN32
  o->state = 0;
#else
  o->state = 0;
#endif
  int handle = x_sync_alloc(XSYNC_ONCE, o);
  if (handle < 0) x_panic("sync.once: too many synchronization objects");
  return x_int((int64_t)handle);
}

static XVal x_builtin_sync_new_condvar(void) {
  XSyncCondvar *c = (XSyncCondvar *)x_sync_need_mem(sizeof *c);
#ifdef _WIN32
  InitializeConditionVariable(&c->cv);
#else
  int rc = pthread_cond_init(&c->cv, NULL);
  if (rc != 0) { free(c); x_panic("sync.condvar: initialization failed"); }
#endif
  int handle = x_sync_alloc(XSYNC_CONDVAR, c);
  if (handle < 0) x_panic("sync.condvar: too many synchronization objects");
  return x_int((int64_t)handle);
}

static XVal x_builtin_sync_destroy(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "sync.destroy needs a handle");
  if (handle < 1 || handle > X_MAX_SYNC) return x_sync_invalid_handle("sync.destroy: invalid handle");
  XSyncSlot *slot = &x_sync_slots[handle - 1];
  if (!slot->native) return x_sync_invalid_handle("sync.destroy: invalid handle");
  if (slot->kind == XSYNC_MUTEX) {
    XSyncMutex *m = (XSyncMutex *)slot->native;
#ifdef _WIN32
    DeleteCriticalSection(&m->lock);
#else
    pthread_mutex_destroy(&m->lock);
#endif
  } else if (slot->kind == XSYNC_RWLOCK) {
    XSyncRwLock *r = (XSyncRwLock *)slot->native;
#ifndef _WIN32
    pthread_rwlock_destroy(&r->lock);
#endif
  } else if (slot->kind == XSYNC_WAIT_GROUP) {
    XSyncWaitGroup *g = (XSyncWaitGroup *)slot->native;
#ifdef _WIN32
    DeleteCriticalSection(&g->lock);
#else
    pthread_cond_destroy(&g->cv);
    pthread_mutex_destroy(&g->lock);
#endif
  } else if (slot->kind == XSYNC_CONDVAR) {
    XSyncCondvar *c = (XSyncCondvar *)slot->native;
#ifndef _WIN32
    pthread_cond_destroy(&c->cv);
#endif
  }
  free(slot->native);
  slot->native = NULL;
  slot->kind = 0;
  return x_rt_result2(0, XV_UNIT);
}

static XVal x_builtin_sync_mutex_lock(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "sync.mutex.lock needs a handle");
  XSyncSlot *slot = x_sync_get(handle, XSYNC_MUTEX);
  if (!slot) return x_sync_invalid_handle("sync.mutex.lock: invalid mutex handle");
  XSyncMutex *m = (XSyncMutex *)slot->native;
#ifdef _WIN32
  if (!TryEnterCriticalSection(&m->lock)) {
    x_gil_release();
    EnterCriticalSection(&m->lock);
    x_gil_acquire();
  }
#else
  int rc = pthread_mutex_trylock(&m->lock);
  if (rc == EBUSY) {
    x_gil_release();
    rc = pthread_mutex_lock(&m->lock);
    x_gil_acquire();
  }
  if (rc != 0) return x_rt_platform_errno_error(rc);
#endif
  return x_rt_result2(0, XV_UNIT);
}

static XVal x_builtin_sync_mutex_try_lock(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "sync.mutex.try_lock needs a handle");
  XSyncSlot *slot = x_sync_get(handle, XSYNC_MUTEX);
  if (!slot) return x_sync_invalid_handle("sync.mutex.try_lock: invalid mutex handle");
  XSyncMutex *m = (XSyncMutex *)slot->native;
#ifdef _WIN32
  bool locked = TryEnterCriticalSection(&m->lock) != 0;
#else
  int rc = pthread_mutex_trylock(&m->lock);
  if (rc != 0 && rc != EBUSY) return x_rt_platform_errno_error(rc);
  bool locked = rc == 0;
#endif
  return x_rt_result2(0, x_bool(locked));
}

static XVal x_builtin_sync_mutex_unlock(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "sync.mutex.unlock needs a handle");
  XSyncSlot *slot = x_sync_get(handle, XSYNC_MUTEX);
  if (!slot) return x_sync_invalid_handle("sync.mutex.unlock: invalid mutex handle");
  XSyncMutex *m = (XSyncMutex *)slot->native;
#ifdef _WIN32
  LeaveCriticalSection(&m->lock);
#else
  int rc = pthread_mutex_unlock(&m->lock);
  if (rc != 0) return x_rt_platform_errno_error(rc);
#endif
  return x_rt_result2(0, XV_UNIT);
}

static XVal x_builtin_sync_rwlock_read_lock(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "sync.rwlock.read_lock needs a handle");
  XSyncSlot *slot = x_sync_get(handle, XSYNC_RWLOCK);
  if (!slot) return x_sync_invalid_handle("sync.rwlock.read_lock: invalid rwlock handle");
  XSyncRwLock *r = (XSyncRwLock *)slot->native;
#ifdef _WIN32
  if (!TryAcquireSRWLockShared(&r->lock)) {
    x_gil_release();
    AcquireSRWLockShared(&r->lock);
    x_gil_acquire();
  }
#else
  int rc = pthread_rwlock_tryrdlock(&r->lock);
  if (rc == EBUSY) {
    x_gil_release();
    rc = pthread_rwlock_rdlock(&r->lock);
    x_gil_acquire();
  }
  if (rc != 0) return x_rt_platform_errno_error(rc);
#endif
  r->held_mode = 1;
  return x_rt_result2(0, XV_UNIT);
}

static XVal x_builtin_sync_rwlock_write_lock(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "sync.rwlock.write_lock needs a handle");
  XSyncSlot *slot = x_sync_get(handle, XSYNC_RWLOCK);
  if (!slot) return x_sync_invalid_handle("sync.rwlock.write_lock: invalid rwlock handle");
  XSyncRwLock *r = (XSyncRwLock *)slot->native;
#ifdef _WIN32
  if (!TryAcquireSRWLockExclusive(&r->lock)) {
    x_gil_release();
    AcquireSRWLockExclusive(&r->lock);
    x_gil_acquire();
  }
#else
  int rc = pthread_rwlock_trywrlock(&r->lock);
  if (rc == EBUSY) {
    x_gil_release();
    rc = pthread_rwlock_wrlock(&r->lock);
    x_gil_acquire();
  }
  if (rc != 0) return x_rt_platform_errno_error(rc);
#endif
  r->held_mode = 2;
  return x_rt_result2(0, XV_UNIT);
}

static XVal x_builtin_sync_rwlock_try_read_lock(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "sync.rwlock.try_read_lock needs a handle");
  XSyncSlot *slot = x_sync_get(handle, XSYNC_RWLOCK);
  if (!slot) return x_sync_invalid_handle("sync.rwlock.try_read_lock: invalid rwlock handle");
  XSyncRwLock *r = (XSyncRwLock *)slot->native;
#ifdef _WIN32
  bool locked = TryAcquireSRWLockShared(&r->lock) != 0;
#else
  int rc = pthread_rwlock_tryrdlock(&r->lock);
  if (rc != 0 && rc != EBUSY) return x_rt_platform_errno_error(rc);
  bool locked = rc == 0;
#endif
  if (locked) r->held_mode = 1;
  return x_rt_result2(0, x_bool(locked));
}

static XVal x_builtin_sync_rwlock_try_write_lock(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "sync.rwlock.try_write_lock needs a handle");
  XSyncSlot *slot = x_sync_get(handle, XSYNC_RWLOCK);
  if (!slot) return x_sync_invalid_handle("sync.rwlock.try_write_lock: invalid rwlock handle");
  XSyncRwLock *r = (XSyncRwLock *)slot->native;
#ifdef _WIN32
  bool locked = TryAcquireSRWLockExclusive(&r->lock) != 0;
#else
  int rc = pthread_rwlock_trywrlock(&r->lock);
  if (rc != 0 && rc != EBUSY) return x_rt_platform_errno_error(rc);
  bool locked = rc == 0;
#endif
  if (locked) r->held_mode = 2;
  return x_rt_result2(0, x_bool(locked));
}

static XVal x_builtin_sync_rwlock_read_unlock(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "sync.rwlock.read_unlock needs a handle");
  XSyncSlot *slot = x_sync_get(handle, XSYNC_RWLOCK);
  if (!slot) return x_sync_invalid_handle("sync.rwlock.read_unlock: invalid rwlock handle");
  XSyncRwLock *r = (XSyncRwLock *)slot->native;
#ifdef _WIN32
  ReleaseSRWLockShared(&r->lock);
#else
  int rc = pthread_rwlock_unlock(&r->lock);
  if (rc != 0) return x_rt_platform_errno_error(rc);
#endif
  r->held_mode = 0;
  return x_rt_result2(0, XV_UNIT);
}

static XVal x_builtin_sync_rwlock_write_unlock(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "sync.rwlock.write_unlock needs a handle");
  XSyncSlot *slot = x_sync_get(handle, XSYNC_RWLOCK);
  if (!slot) return x_sync_invalid_handle("sync.rwlock.write_unlock: invalid rwlock handle");
  XSyncRwLock *r = (XSyncRwLock *)slot->native;
#ifdef _WIN32
  ReleaseSRWLockExclusive(&r->lock);
#else
  int rc = pthread_rwlock_unlock(&r->lock);
  if (rc != 0) return x_rt_platform_errno_error(rc);
#endif
  r->held_mode = 0;
  return x_rt_result2(0, XV_UNIT);
}

/* Condition variables.  A condition variable waits atomically on a held
   mutex: the runtime lock is released while blocked so other X threads can
   run while the caller holds the mutex but not the runtime lock. */
static XVal x_builtin_sync_condvar_wait(XVal cond_v, XVal mutex_v) {
  int64_t cond_handle = x_int_arg(cond_v, "sync.condvar.wait needs a handle");
  int64_t mutex_handle = x_int_arg(mutex_v, "sync.condvar.wait needs a mutex handle");
  XSyncSlot *cslot = x_sync_get(cond_handle, XSYNC_CONDVAR);
  if (!cslot) return x_sync_invalid_handle("sync.condvar.wait: invalid condition variable handle");
  XSyncSlot *mslot = x_sync_get(mutex_handle, XSYNC_MUTEX);
  if (!mslot) return x_sync_invalid_handle("sync.condvar.wait: invalid mutex handle");
  XSyncCondvar *cv = (XSyncCondvar *)cslot->native;
  XSyncMutex *m = (XSyncMutex *)mslot->native;
  x_gil_release();
#ifdef _WIN32
  BOOL ok = SleepConditionVariableCS(&cv->cv, &m->lock, INFINITE);
  DWORD err = ok ? 0 : GetLastError();
  x_gil_acquire();
  if (!ok) return x_rt_windows_error(err);
#else
  int rc = pthread_cond_wait(&cv->cv, &m->lock);
  x_gil_acquire();
  if (rc != 0) return x_rt_platform_errno_error(rc);
#endif
  return x_rt_result2(0, XV_UNIT);
}

static XVal x_builtin_sync_condvar_wait_timeout(XVal cond_v, XVal mutex_v, XVal timeout_v) {
  int64_t cond_handle = x_int_arg(cond_v, "sync.condvar.wait_timeout needs a handle");
  int64_t mutex_handle = x_int_arg(mutex_v, "sync.condvar.wait_timeout needs a mutex handle");
  int64_t timeout_ns = x_int_arg(timeout_v, "sync.condvar.wait_timeout needs a timeout in nanoseconds");
  if (timeout_ns < 0) return x_rt_errmsg(4, "sync.condvar.wait_timeout: timeout must not be negative");
  XSyncSlot *cslot = x_sync_get(cond_handle, XSYNC_CONDVAR);
  if (!cslot) return x_sync_invalid_handle("sync.condvar.wait_timeout: invalid condition variable handle");
  XSyncSlot *mslot = x_sync_get(mutex_handle, XSYNC_MUTEX);
  if (!mslot) return x_sync_invalid_handle("sync.condvar.wait_timeout: invalid mutex handle");
  XSyncCondvar *cv = (XSyncCondvar *)cslot->native;
  XSyncMutex *m = (XSyncMutex *)mslot->native;
  x_gil_release();
#ifdef _WIN32
  unsigned long long ms = ((unsigned long long)timeout_ns + 999999ULL) / 1000000ULL;
  if (ms > 0xFFFFFFFEULL) ms = 0xFFFFFFFEULL;
  BOOL ok = SleepConditionVariableCS(&cv->cv, &m->lock, (DWORD)ms);
  DWORD err = ok ? 0 : GetLastError();
  x_gil_acquire();
  if (ok) return x_rt_result2(0, x_bool(true));
  if (err == ERROR_TIMEOUT) return x_rt_result2(0, x_bool(false));
  return x_rt_windows_error(err);
#else
  struct timespec deadline;
  clock_gettime(CLOCK_REALTIME, &deadline);
  int64_t sec = (int64_t)deadline.tv_sec + timeout_ns / 1000000000LL;
  int64_t nsec = (int64_t)deadline.tv_nsec + timeout_ns % 1000000000LL;
  if (nsec >= 1000000000LL) { sec += 1; nsec -= 1000000000LL; }
  deadline.tv_sec = (time_t)sec;
  deadline.tv_nsec = (long)nsec;
  int rc = pthread_cond_timedwait(&cv->cv, &m->lock, &deadline);
  x_gil_acquire();
  if (rc == 0) return x_rt_result2(0, x_bool(true));
  if (rc == ETIMEDOUT) return x_rt_result2(0, x_bool(false));
  return x_rt_platform_errno_error(rc);
#endif
}

static XVal x_builtin_sync_condvar_notify_one(XVal cond_v) {
  int64_t cond_handle = x_int_arg(cond_v, "sync.condvar.notify_one needs a handle");
  XSyncSlot *cslot = x_sync_get(cond_handle, XSYNC_CONDVAR);
  if (!cslot) return x_sync_invalid_handle("sync.condvar.notify_one: invalid condition variable handle");
  XSyncCondvar *cv = (XSyncCondvar *)cslot->native;
#ifdef _WIN32
  WakeConditionVariable(&cv->cv);
#else
  pthread_cond_signal(&cv->cv);
#endif
  return x_rt_result2(0, XV_UNIT);
}

static XVal x_builtin_sync_condvar_notify_all(XVal cond_v) {
  int64_t cond_handle = x_int_arg(cond_v, "sync.condvar.notify_all needs a handle");
  XSyncSlot *cslot = x_sync_get(cond_handle, XSYNC_CONDVAR);
  if (!cslot) return x_sync_invalid_handle("sync.condvar.notify_all: invalid condition variable handle");
  XSyncCondvar *cv = (XSyncCondvar *)cslot->native;
#ifdef _WIN32
  WakeAllConditionVariable(&cv->cv);
#else
  pthread_cond_broadcast(&cv->cv);
#endif
  return x_rt_result2(0, XV_UNIT);
}

static XVal x_builtin_sync_fence(XVal order_v) {
  if (!x_sync_order_ok(order_v)) return x_sync_bad_order();
#if defined(_MSC_VER) && !defined(__clang__)
  MemoryBarrier();
#else
  __atomic_thread_fence(__ATOMIC_SEQ_CST);
#endif
  return x_rt_result2(0, XV_UNIT);
}

/* Atomic integer operations.  All orders are currently executed with
   sequentially consistent semantics; the order argument is validated so the
   API remains stable if weaker implementations are added later. */
static XVal x_builtin_sync_atomic_int_load(XVal handle_v, XVal order_v) {
  int64_t handle = x_int_arg(handle_v, "sync.atomic_integer.load needs a handle");
  if (!x_sync_order_ok(order_v)) return x_sync_bad_order();
  XSyncSlot *slot = x_sync_get(handle, XSYNC_ATOMIC_INT);
  if (!slot) return x_sync_invalid_handle("sync.atomic_integer.load: invalid atomic handle");
  XSyncAtomicInt *a = (XSyncAtomicInt *)slot->native;
#ifdef _WIN32
  int64_t value = (int64_t)InterlockedCompareExchange64(&a->value, 0, 0);
#else
  int64_t value = __atomic_load_n(&a->value, __ATOMIC_SEQ_CST);
#endif
  return x_rt_result2(0, x_int(value));
}

static XVal x_builtin_sync_atomic_int_store(XVal handle_v, XVal value_v, XVal order_v) {
  int64_t handle = x_int_arg(handle_v, "sync.atomic_integer.store needs a handle");
  int64_t value = x_int_arg(value_v, "sync.atomic_integer.store needs an integer value");
  if (!x_sync_order_ok(order_v)) return x_sync_bad_order();
  XSyncSlot *slot = x_sync_get(handle, XSYNC_ATOMIC_INT);
  if (!slot) return x_sync_invalid_handle("sync.atomic_integer.store: invalid atomic handle");
  XSyncAtomicInt *a = (XSyncAtomicInt *)slot->native;
#ifdef _WIN32
  InterlockedExchange64(&a->value, (LONG64)value);
#else
  __atomic_store_n(&a->value, value, __ATOMIC_SEQ_CST);
#endif
  return x_rt_result2(0, XV_UNIT);
}

static XVal x_builtin_sync_atomic_int_add(XVal handle_v, XVal delta_v, XVal order_v) {
  int64_t handle = x_int_arg(handle_v, "sync.atomic_integer.add needs a handle");
  int64_t delta = x_int_arg(delta_v, "sync.atomic_integer.add needs an integer delta");
  if (!x_sync_order_ok(order_v)) return x_sync_bad_order();
  XSyncSlot *slot = x_sync_get(handle, XSYNC_ATOMIC_INT);
  if (!slot) return x_sync_invalid_handle("sync.atomic_integer.add: invalid atomic handle");
  XSyncAtomicInt *a = (XSyncAtomicInt *)slot->native;
#ifdef _WIN32
  int64_t previous = (int64_t)InterlockedExchangeAdd64(&a->value, (LONG64)delta);
  int64_t value = (int64_t)((uint64_t)previous + (uint64_t)delta);
#else
  int64_t value = __atomic_add_fetch(&a->value, delta, __ATOMIC_SEQ_CST);
#endif
  return x_rt_result2(0, x_int(value));
}

/* Returns the new value (matching add). */
static XVal x_builtin_sync_atomic_int_sub(XVal handle_v, XVal delta_v, XVal order_v) {
  int64_t handle = x_int_arg(handle_v, "sync.atomic_integer.sub needs a handle");
  int64_t delta = x_int_arg(delta_v, "sync.atomic_integer.sub needs an integer delta");
  if (!x_sync_order_ok(order_v)) return x_sync_bad_order();
  XSyncSlot *slot = x_sync_get(handle, XSYNC_ATOMIC_INT);
  if (!slot) return x_sync_invalid_handle("sync.atomic_integer.sub: invalid atomic handle");
  XSyncAtomicInt *a = (XSyncAtomicInt *)slot->native;
#ifdef _WIN32
  int64_t previous = (int64_t)InterlockedExchangeAdd64(&a->value, (LONG64)(0ULL - (uint64_t)delta));
  int64_t value = (int64_t)((uint64_t)previous - (uint64_t)delta);
#else
  int64_t value = __atomic_sub_fetch(&a->value, delta, __ATOMIC_SEQ_CST);
#endif
  return x_rt_result2(0, x_int(value));
}

/* Bitwise read-modify-write operations return the previous value. */
static XVal x_builtin_sync_atomic_int_and(XVal handle_v, XVal mask_v, XVal order_v) {
  int64_t handle = x_int_arg(handle_v, "sync.atomic_integer.and needs a handle");
  int64_t mask = x_int_arg(mask_v, "sync.atomic_integer.and needs an integer mask");
  if (!x_sync_order_ok(order_v)) return x_sync_bad_order();
  XSyncSlot *slot = x_sync_get(handle, XSYNC_ATOMIC_INT);
  if (!slot) return x_sync_invalid_handle("sync.atomic_integer.and: invalid atomic handle");
  XSyncAtomicInt *a = (XSyncAtomicInt *)slot->native;
#ifdef _WIN32
  int64_t previous = (int64_t)InterlockedAnd64(&a->value, (LONG64)mask);
#else
  int64_t previous = __atomic_fetch_and(&a->value, mask, __ATOMIC_SEQ_CST);
#endif
  return x_rt_result2(0, x_int(previous));
}

static XVal x_builtin_sync_atomic_int_or(XVal handle_v, XVal mask_v, XVal order_v) {
  int64_t handle = x_int_arg(handle_v, "sync.atomic_integer.or needs a handle");
  int64_t mask = x_int_arg(mask_v, "sync.atomic_integer.or needs an integer mask");
  if (!x_sync_order_ok(order_v)) return x_sync_bad_order();
  XSyncSlot *slot = x_sync_get(handle, XSYNC_ATOMIC_INT);
  if (!slot) return x_sync_invalid_handle("sync.atomic_integer.or: invalid atomic handle");
  XSyncAtomicInt *a = (XSyncAtomicInt *)slot->native;
#ifdef _WIN32
  int64_t previous = (int64_t)InterlockedOr64(&a->value, (LONG64)mask);
#else
  int64_t previous = __atomic_fetch_or(&a->value, mask, __ATOMIC_SEQ_CST);
#endif
  return x_rt_result2(0, x_int(previous));
}

static XVal x_builtin_sync_atomic_int_xor(XVal handle_v, XVal mask_v, XVal order_v) {
  int64_t handle = x_int_arg(handle_v, "sync.atomic_integer.xor needs a handle");
  int64_t mask = x_int_arg(mask_v, "sync.atomic_integer.xor needs an integer mask");
  if (!x_sync_order_ok(order_v)) return x_sync_bad_order();
  XSyncSlot *slot = x_sync_get(handle, XSYNC_ATOMIC_INT);
  if (!slot) return x_sync_invalid_handle("sync.atomic_integer.xor: invalid atomic handle");
  XSyncAtomicInt *a = (XSyncAtomicInt *)slot->native;
#ifdef _WIN32
  int64_t previous = (int64_t)InterlockedXor64(&a->value, (LONG64)mask);
#else
  int64_t previous = __atomic_fetch_xor(&a->value, mask, __ATOMIC_SEQ_CST);
#endif
  return x_rt_result2(0, x_int(previous));
}

static XVal x_builtin_sync_atomic_int_swap(XVal handle_v, XVal value_v, XVal order_v) {
  int64_t handle = x_int_arg(handle_v, "sync.atomic_integer.swap needs a handle");
  int64_t value = x_int_arg(value_v, "sync.atomic_integer.swap needs an integer value");
  if (!x_sync_order_ok(order_v)) return x_sync_bad_order();
  XSyncSlot *slot = x_sync_get(handle, XSYNC_ATOMIC_INT);
  if (!slot) return x_sync_invalid_handle("sync.atomic_integer.swap: invalid atomic handle");
  XSyncAtomicInt *a = (XSyncAtomicInt *)slot->native;
#ifdef _WIN32
  int64_t previous = (int64_t)InterlockedExchange64(&a->value, (LONG64)value);
#else
  int64_t previous = __atomic_exchange_n(&a->value, value, __ATOMIC_SEQ_CST);
#endif
  return x_rt_result2(0, x_int(previous));
}

static XVal x_builtin_sync_atomic_int_compare_exchange(XVal handle_v, XVal expected_v, XVal desired_v, XVal order_v) {
  int64_t handle = x_int_arg(handle_v, "sync.atomic_integer.compare_exchange needs a handle");
  int64_t expected = x_int_arg(expected_v, "sync.atomic_integer.compare_exchange needs an integer expectation");
  int64_t desired = x_int_arg(desired_v, "sync.atomic_integer.compare_exchange needs an integer desire");
  if (!x_sync_order_ok(order_v)) return x_sync_bad_order();
  XSyncSlot *slot = x_sync_get(handle, XSYNC_ATOMIC_INT);
  if (!slot) return x_sync_invalid_handle("sync.atomic_integer.compare_exchange: invalid atomic handle");
  XSyncAtomicInt *a = (XSyncAtomicInt *)slot->native;
#ifdef _WIN32
  int64_t actual = (int64_t)InterlockedCompareExchange64(&a->value, (LONG64)desired, (LONG64)expected);
  bool swapped = actual == expected;
  if (swapped) actual = desired;
#else
  int64_t actual = expected;
  bool swapped = __atomic_compare_exchange_n(&a->value, &actual, desired, false,
                                             __ATOMIC_SEQ_CST, __ATOMIC_SEQ_CST);
  if (swapped) actual = desired;
#endif
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal vals[2] = { x_bool(swapped), x_int(actual) };
  XVal payload = x_make_tuple(2, vals);
  XVal out = x_rt_result2(0, payload);
  x_gc_suppress = old;
  return out;
}

static XVal x_builtin_sync_atomic_bool_load(XVal handle_v, XVal order_v) {
  int64_t handle = x_int_arg(handle_v, "sync.atomic_boolean.load needs a handle");
  if (!x_sync_order_ok(order_v)) return x_sync_bad_order();
  XSyncSlot *slot = x_sync_get(handle, XSYNC_ATOMIC_BOOL);
  if (!slot) return x_sync_invalid_handle("sync.atomic_boolean.load: invalid atomic handle");
  XSyncAtomicBool *a = (XSyncAtomicBool *)slot->native;
#ifdef _WIN32
  bool value = InterlockedCompareExchange(&a->value, 0, 0) != 0;
#else
  bool value = __atomic_load_n(&a->value, __ATOMIC_SEQ_CST) != 0;
#endif
  return x_rt_result2(0, x_bool(value));
}

static XVal x_builtin_sync_atomic_bool_store(XVal handle_v, XVal value_v, XVal order_v) {
  int64_t handle = x_int_arg(handle_v, "sync.atomic_boolean.store needs a handle");
  bool value = x_bool_req(value_v, "sync.atomic_boolean.store needs a boolean value");
  if (!x_sync_order_ok(order_v)) return x_sync_bad_order();
  XSyncSlot *slot = x_sync_get(handle, XSYNC_ATOMIC_BOOL);
  if (!slot) return x_sync_invalid_handle("sync.atomic_boolean.store: invalid atomic handle");
  XSyncAtomicBool *a = (XSyncAtomicBool *)slot->native;
#ifdef _WIN32
  InterlockedExchange(&a->value, value ? 1 : 0);
#else
  __atomic_store_n(&a->value, value ? 1 : 0, __ATOMIC_SEQ_CST);
#endif
  return x_rt_result2(0, XV_UNIT);
}

static XVal x_builtin_sync_atomic_bool_swap(XVal handle_v, XVal value_v, XVal order_v) {
  int64_t handle = x_int_arg(handle_v, "sync.atomic_boolean.swap needs a handle");
  bool value = x_bool_req(value_v, "sync.atomic_boolean.swap needs a boolean value");
  if (!x_sync_order_ok(order_v)) return x_sync_bad_order();
  XSyncSlot *slot = x_sync_get(handle, XSYNC_ATOMIC_BOOL);
  if (!slot) return x_sync_invalid_handle("sync.atomic_boolean.swap: invalid atomic handle");
  XSyncAtomicBool *a = (XSyncAtomicBool *)slot->native;
#ifdef _WIN32
  bool previous = InterlockedExchange(&a->value, value ? 1 : 0) != 0;
#else
  bool previous = __atomic_exchange_n(&a->value, value ? 1 : 0, __ATOMIC_SEQ_CST) != 0;
#endif
  return x_rt_result2(0, x_bool(previous));
}

static XVal x_builtin_sync_atomic_bool_compare_exchange(XVal handle_v, XVal expected_v, XVal desired_v, XVal order_v) {
  int64_t handle = x_int_arg(handle_v, "sync.atomic_boolean.compare_exchange needs a handle");
  bool expected = x_bool_req(expected_v, "sync.atomic_boolean.compare_exchange needs a boolean expectation");
  bool desired = x_bool_req(desired_v, "sync.atomic_boolean.compare_exchange needs a boolean desire");
  if (!x_sync_order_ok(order_v)) return x_sync_bad_order();
  XSyncSlot *slot = x_sync_get(handle, XSYNC_ATOMIC_BOOL);
  if (!slot) return x_sync_invalid_handle("sync.atomic_boolean.compare_exchange: invalid atomic handle");
  XSyncAtomicBool *a = (XSyncAtomicBool *)slot->native;
#ifdef _WIN32
  int previous = InterlockedCompareExchange(&a->value, desired ? 1 : 0, expected ? 1 : 0);
  bool swapped = (previous != 0) == expected;
  bool actual = previous != 0;
#else
  int32_t actual_bits = expected ? 1 : 0;
  bool swapped = __atomic_compare_exchange_n(&a->value, &actual_bits, desired ? 1 : 0, false,
                                             __ATOMIC_SEQ_CST, __ATOMIC_SEQ_CST);
  bool actual = actual_bits != 0;
#endif
  if (swapped) actual = desired;
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal vals[2] = { x_bool(swapped), x_bool(actual) };
  XVal payload = x_make_tuple(2, vals);
  XVal out = x_rt_result2(0, payload);
  x_gc_suppress = old;
  return out;
}

static XVal x_builtin_sync_wg_add(XVal handle_v, XVal delta_v) {
  int64_t handle = x_int_arg(handle_v, "sync.wait_group.add needs a handle");
  int64_t delta = x_int_arg(delta_v, "sync.wait_group.add needs an integer delta");
  if (delta <= 0) return x_rt_errmsg(4, "sync.wait_group.add: delta must be positive");
  XSyncSlot *slot = x_sync_get(handle, XSYNC_WAIT_GROUP);
  if (!slot) return x_sync_invalid_handle("sync.wait_group.add: invalid wait group handle");
  XSyncWaitGroup *g = (XSyncWaitGroup *)slot->native;
#ifdef _WIN32
  EnterCriticalSection(&g->lock);
  if (g->count > 9223372036854775807LL - delta) {
    LeaveCriticalSection(&g->lock);
    return x_rt_errmsg(6, "sync.wait_group.add: count overflow");
  }
  g->count += delta;
  LeaveCriticalSection(&g->lock);
#else
  int rc = pthread_mutex_lock(&g->lock);
  if (rc != 0) return x_rt_platform_errno_error(rc);
  if (g->count > 9223372036854775807LL - delta) {
    pthread_mutex_unlock(&g->lock);
    return x_rt_errmsg(6, "sync.wait_group.add: count overflow");
  }
  g->count += delta;
  pthread_mutex_unlock(&g->lock);
#endif
  return x_rt_result2(0, XV_UNIT);
}

static XVal x_builtin_sync_wg_done(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "sync.wait_group.done needs a handle");
  XSyncSlot *slot = x_sync_get(handle, XSYNC_WAIT_GROUP);
  if (!slot) return x_sync_invalid_handle("sync.wait_group.done: invalid wait group handle");
  XSyncWaitGroup *g = (XSyncWaitGroup *)slot->native;
#ifdef _WIN32
  EnterCriticalSection(&g->lock);
  if (g->count <= 0) {
    LeaveCriticalSection(&g->lock);
    return x_rt_errmsg(11, "sync.wait_group.done: counter is already zero");
  }
  g->count--;
  bool wake = g->count == 0;
  if (wake) WakeAllConditionVariable(&g->cv);
  LeaveCriticalSection(&g->lock);
#else
  int rc = pthread_mutex_lock(&g->lock);
  if (rc != 0) return x_rt_platform_errno_error(rc);
  if (g->count <= 0) {
    pthread_mutex_unlock(&g->lock);
    return x_rt_errmsg(11, "sync.wait_group.done: counter is already zero");
  }
  g->count--;
  bool wake = g->count == 0;
  if (wake) pthread_cond_broadcast(&g->cv);
  pthread_mutex_unlock(&g->lock);
#endif
  return x_rt_result2(0, XV_UNIT);
}

static XVal x_builtin_sync_wg_wait(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "sync.wait_group.wait needs a handle");
  XSyncSlot *slot = x_sync_get(handle, XSYNC_WAIT_GROUP);
  if (!slot) return x_sync_invalid_handle("sync.wait_group.wait: invalid wait group handle");
  XSyncWaitGroup *g = (XSyncWaitGroup *)slot->native;
  for (;;) {
#ifdef _WIN32
    EnterCriticalSection(&g->lock);
    bool wait = g->count > 0;
    LeaveCriticalSection(&g->lock);
    if (!wait) break;
    x_gil_release();
    EnterCriticalSection(&g->lock);
    while (g->count > 0) SleepConditionVariableCS(&g->cv, &g->lock, INFINITE);
    LeaveCriticalSection(&g->lock);
    x_gil_acquire();
#else
    int rc = pthread_mutex_lock(&g->lock);
    if (rc != 0) return x_rt_platform_errno_error(rc);
    bool wait = g->count > 0;
    pthread_mutex_unlock(&g->lock);
    if (!wait) break;
    x_gil_release();
    rc = pthread_mutex_lock(&g->lock);
    if (rc != 0) { x_gil_acquire(); return x_rt_platform_errno_error(rc); }
    while (g->count > 0) {
      rc = pthread_cond_wait(&g->cv, &g->lock);
      if (rc != 0) { pthread_mutex_unlock(&g->lock); x_gil_acquire(); return x_rt_platform_errno_error(rc); }
    }
    pthread_mutex_unlock(&g->lock);
    x_gil_acquire();
#endif
  }
  return x_rt_result2(0, XV_UNIT);
}

static XVal x_builtin_sync_once_begin(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "sync.once.begin needs a handle");
  XSyncSlot *slot = x_sync_get(handle, XSYNC_ONCE);
  if (!slot) return x_sync_invalid_handle("sync.once.begin: invalid once handle");
  XSyncOnce *o = (XSyncOnce *)slot->native;
  bool owner = false;
#ifdef _WIN32
  for (;;) {
    LONG state = InterlockedCompareExchange(&o->state, 1, 0);
    if (state == 0) { owner = true; break; }
    if (state == 2) { owner = false; break; }
    x_gil_release();
    Sleep(0);
    x_gil_acquire();
  }
#else
  for (;;) {
    int32_t state = __atomic_load_n(&o->state, __ATOMIC_ACQUIRE);
    if (state == 2) { owner = false; break; }
    if (state == 0) {
      int32_t expected = 0;
      if (__atomic_compare_exchange_n(&o->state, &expected, 1, false,
                                      __ATOMIC_ACQ_REL, __ATOMIC_ACQUIRE)) {
        owner = true;
        break;
      }
    }
    x_gil_release();
    sched_yield();
    x_gil_acquire();
  }
#endif
  return x_rt_result2(0, x_bool(owner));
}

static XVal x_builtin_sync_once_finish(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "sync.once.finish needs a handle");
  XSyncSlot *slot = x_sync_get(handle, XSYNC_ONCE);
  if (!slot) return x_sync_invalid_handle("sync.once.finish: invalid once handle");
  XSyncOnce *o = (XSyncOnce *)slot->native;
#ifdef _WIN32
  InterlockedExchange(&o->state, 2);
#else
  __atomic_store_n(&o->state, 2, __ATOMIC_RELEASE);
#endif
  return x_rt_result2(0, XV_UNIT);
}

/* -------------------------------- signal --------------------------- */

static volatile sig_atomic_t x_signal_pending_flags[128];

static void x_signal_flag_handler(int sig) {
  if (sig > 0 && sig < 128) x_signal_pending_flags[sig] = 1;
}

static int x_signal_number(int code) {
  switch (code) {
    case 0: return SIGINT;
    case 1: return SIGTERM;
    case 2: return SIGABRT;
    case 3: return SIGFPE;
    case 4: return SIGILL;
    case 5: return SIGSEGV;
    default: return -1;
  }
}

static XVal x_builtin_signal_watch(XVal code_v) {
  int64_t code = x_int_arg(code_v, "signal.watch needs a signal code");
  int number = x_signal_number((int)code);
  if (number < 0) return x_rt_errmsg(4, "signal: unknown signal");
  x_signal_pending_flags[number] = 0;
  void (*previous)(int) = signal(number, x_signal_flag_handler);
  if (previous == SIG_ERR) return x_rt_platform_errno_error(errno);
  return x_rt_result2(0, XV_UNIT);
}

static XVal x_builtin_signal_raise(XVal code_v) {
  int64_t code = x_int_arg(code_v, "signal.raise needs a signal code");
  int number = x_signal_number((int)code);
  if (number < 0) return x_rt_errmsg(4, "signal: unknown signal");
  if (raise(number) != 0) return x_rt_platform_errno_error(errno);
  return x_rt_result2(0, XV_UNIT);
}

static XVal x_builtin_signal_pending(XVal code_v) {
  int64_t code = x_int_arg(code_v, "signal.pending needs a signal code");
  int number = x_signal_number((int)code);
  if (number < 0) return x_rt_errmsg(4, "signal: unknown signal");
  return x_rt_result2(0, x_bool(x_signal_pending_flags[number] != 0));
}

static XVal x_builtin_signal_take(XVal code_v) {
  int64_t code = x_int_arg(code_v, "signal.take needs a signal code");
  int number = x_signal_number((int)code);
  if (number < 0) return x_rt_errmsg(4, "signal: unknown signal");
  sig_atomic_t had = x_signal_pending_flags[number];
  x_signal_pending_flags[number] = 0;
  return x_rt_result2(0, x_bool(had != 0));
}

static XVal x_builtin_signal_ignore(XVal code_v) {
  int64_t code = x_int_arg(code_v, "signal.ignore needs a signal code");
  int number = x_signal_number((int)code);
  if (number < 0) return x_rt_errmsg(4, "signal: unknown signal");
  void (*previous)(int) = signal(number, SIG_IGN);
  if (previous == SIG_ERR) return x_rt_platform_errno_error(errno);
  return x_rt_result2(0, XV_UNIT);
}

static XVal x_builtin_signal_default(XVal code_v) {
  int64_t code = x_int_arg(code_v, "signal.default needs a signal code");
  int number = x_signal_number((int)code);
  if (number < 0) return x_rt_errmsg(4, "signal: unknown signal");
  void (*previous)(int) = signal(number, SIG_DFL);
  if (previous == SIG_ERR) return x_rt_platform_errno_error(errno);
  return x_rt_result2(0, XV_UNIT);
}

/* ----------------------------- crypto random ----------------------- */

/* Windows system root certificate store enumeration. Returns a list of DER
   certificate Bytes from the CurrentUser and LocalMachine Root stores.  On
   other platforms returns an empty list. */
static XVal x_builtin_x509_system_roots(void) {
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal *items = NULL;
  size_t count = 0, cap = 0;
#ifdef _WIN32
  static const DWORD locations[2] = { CERT_SYSTEM_STORE_CURRENT_USER, CERT_SYSTEM_STORE_LOCAL_MACHINE };
  for (int li = 0; li < 2; li++) {
    HCERTSTORE store = CertOpenStore(CERT_STORE_PROV_SYSTEM_W,
                                     X509_ASN_ENCODING | PKCS_7_ASN_ENCODING,
                                     0,
                                     CERT_STORE_READONLY_FLAG | CERT_STORE_OPEN_EXISTING_FLAG | locations[li],
                                     L"ROOT");
    if (!store) continue;
    PCCERT_CONTEXT ctx = NULL;
    for (;;) {
      ctx = CertEnumCertificatesInStore(store, ctx);
      if (!ctx) break;
      if (!ctx->pbCertEncoded || ctx->cbCertEncoded == 0) continue;
      if (count == cap) {
        cap = cap ? cap * 2 : 64;
        XVal *next = (XVal *)realloc(items, cap * sizeof(XVal));
        if (!next) x_panic("out of memory");
        items = next;
      }
      items[count++] = x_rt_bytes_from_data((const char *)ctx->pbCertEncoded, (size_t)ctx->cbCertEncoded);
    }
    CertCloseStore(store, 0);
  }
#endif
  XVal list = x_make_list((int)count, count ? items : NULL);
  XVal out = x_rt_result2(0, list);
  x_gc_suppress = old;
  free(items);
  return out;
}

static XVal x_builtin_crypto_random_bytes(XVal count_v) {
  int64_t count = x_int_arg(count_v, "crypto.random_bytes needs an integer byte count");
  if (count < 0 || count > 1073741824LL) {
    return x_rt_errmsg(4, "crypto.random_bytes: byte count is out of range");
  }
  size_t n = (size_t)count;
  char *buf = (char *)malloc(n ? n : 1);
  if (!buf) x_panic("out of memory");
#ifdef _WIN32
  if (n > 0) {
    NTSTATUS status = BCryptGenRandom(NULL, (PUCHAR)buf, (ULONG)n, BCRYPT_USE_SYSTEM_PREFERRED_RNG);
    if (status < 0) {
      free(buf);
      return x_rt_errmsg(10, "crypto.random_bytes: operating system random source failed");
    }
  }
#else
  size_t filled = 0;
  int fd = open("/dev/urandom", O_RDONLY);
  if (fd < 0) { free(buf); return x_rt_platform_errno_error(errno); }
  while (filled < n) {
    ssize_t got = read(fd, buf + filled, n - filled);
    if (got < 0) {
      if (errno == EINTR) continue;
      int err = errno;
      close(fd);
      free(buf);
      return x_rt_platform_errno_error(err);
    }
    if (got == 0) {
      close(fd);
      free(buf);
      return x_rt_errmsg(10, "crypto.random_bytes: operating system random source ended early");
    }
    filled += (size_t)got;
  }
  close(fd);
#endif
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal data = x_rt_bytes_from_data(buf, n);
  XVal out = x_rt_result2(0, data);
  x_gc_suppress = old;
  free(buf);
  return out;
}

/* ------------------------------ networking ------------------------- */

static int64_t x_net_now_ms(void) {
#ifdef _WIN32
  return (int64_t)GetTickCount64();
#else
  struct timespec ts;
  clock_gettime(CLOCK_MONOTONIC, &ts);
  return (int64_t)ts.tv_sec * 1000LL + (int64_t)(ts.tv_nsec / 1000000LL);
#endif
}

static bool x_net_ready = false;
static int x_net_init_code = 0;

static bool x_net_init(void) {
  if (x_net_ready) return true;
#ifdef _WIN32
  WSADATA wsa;
  int rc = WSAStartup(MAKEWORD(2, 2), &wsa);
  if (rc != 0) { x_net_init_code = rc; return false; }
  x_net_ready = true;
  return true;
#else
  x_net_ready = true;
  return true;
#endif
}

static void x_net_set_nonblocking(XSocket s, bool on) {
#ifdef _WIN32
  u_long mode = on ? 1 : 0;
  ioctlsocket(s, FIONBIO, &mode);
#else
  int flags = fcntl(s, F_GETFL, 0);
  if (flags < 0) return;
  if (on) flags |= O_NONBLOCK; else flags &= ~O_NONBLOCK;
  fcntl(s, F_SETFL, flags);
#endif
}

static XSocket x_net_dup_socket(XSocket s) {
#ifdef _WIN32
  WSAPROTOCOL_INFOW info;
  memset(&info, 0, sizeof info);
  if (WSADuplicateSocketW(s, GetCurrentProcessId(), &info) != 0) return INVALID_SOCKET;
  return WSASocketW(info.iAddressFamily, info.iSocketType, info.iProtocol, &info, 0, WSA_FLAG_OVERLAPPED);
#else
  return dup(s);
#endif
}

/* Wait until [sock] is ready for [events] (POLLIN/POLLOUT) or [cancel] is
   raised.  Returns 1 when ready, 0 on cancellation, -1 on error (last error
   in *err).  The wait is bounded by [deadline_ms] (0 = no deadline) and by
   short poll slices so a close from another X thread is observed even on
   platforms that cannot abort a blocking syscall. */
static int x_net_wait_ready(XSocket sock, int events, volatile int *cancel, int64_t deadline_ms, int *err) {
  for (;;) {
    if (cancel && __atomic_load_n(cancel, __ATOMIC_SEQ_CST) != 0) return 0;
    int timeout_ms = -1;
    if (deadline_ms > 0) {
      int64_t now = x_net_now_ms();
      if (now >= deadline_ms) return 1; /* let the operation report timeout */
      int64_t remain = deadline_ms - now;
      timeout_ms = remain > 2147483647LL ? 2147483647 : (int)remain;
    } else {
      timeout_ms = 50;
    }
#ifdef _WIN32
    WSAPOLLFD pfd;
    memset(&pfd, 0, sizeof pfd);
    pfd.fd = sock;
    pfd.events = (short)events;
    x_gil_release();
    int rc = WSAPoll(&pfd, 1, timeout_ms);
    int e = rc < 0 ? WSAGetLastError() : 0;
    x_gil_acquire();
    if (rc < 0) {
      if (e == WSAEINTR) continue;
      *err = e;
      return -1;
    }
    if (rc > 0 && (pfd.revents & (POLLERR | POLLHUP | POLLNVAL)) != 0) return 1;
    if (rc > 0 && (pfd.revents & events) != 0) return 1;
    if (cancel && __atomic_load_n(cancel, __ATOMIC_SEQ_CST) != 0) return 0;
    if (deadline_ms > 0 && x_net_now_ms() >= deadline_ms) return 1;
#else
    struct pollfd pfd;
    memset(&pfd, 0, sizeof pfd);
    pfd.fd = sock;
    pfd.events = (short)events;
    x_gil_release();
    int rc = poll(&pfd, 1, timeout_ms);
    int e = rc < 0 ? errno : 0;
    x_gil_acquire();
    if (rc < 0) {
      if (e == EINTR) continue;
      *err = e;
      return -1;
    }
    if (rc > 0 && (pfd.revents & (POLLERR | POLLHUP | POLLNVAL)) != 0) return 1;
    if (rc > 0 && (pfd.revents & events) != 0) return 1;
    if (cancel && __atomic_load_n(cancel, __ATOMIC_SEQ_CST) != 0) return 0;
    if (deadline_ms > 0 && x_net_now_ms() >= deadline_ms) return 1;
#endif
  }
}

static int x_net_last_error(void) {
#ifdef _WIN32
  return WSAGetLastError();
#else
  return errno;
#endif
}

static int x_net_status_from_code(int code) {
  /* Runtime status convention: kind code + 1 (see errors.from_runtime).
     interrupted -> 8, would_block -> 9, io_failure -> 10, invalid_state -> 11. */
#ifdef _WIN32
  switch (code) {
    case WSAHOST_NOT_FOUND:
    case WSANO_DATA:
    case WSANO_RECOVERY:
      return 1;
    case WSAEACCES:
      return 2;
    case WSAEADDRINUSE:
    case WSAEALREADY:
      return 3;
    case WSAEINVAL:
    case WSAEAFNOSUPPORT:
    case WSAEPROTONOSUPPORT:
    case WSAESOCKTNOSUPPORT:
      return 4;
    case WSAEMSGSIZE:
      return 6;
    case WSAEOPNOTSUPP:
      return 7;
    case WSAEINTR:
      return 8;
    case WSAEWOULDBLOCK:
    case WSAETIMEDOUT:
    case WSAEINPROGRESS:
      return 9;
    case WSAENOTSOCK:
    case WSAENOTCONN:
      return 11;
    case WSAECONNRESET:
    case WSAECONNABORTED:
    case WSAECONNREFUSED:
    case WSAENETRESET:
    case WSAENETUNREACH:
    case WSAEHOSTUNREACH:
    case WSAESHUTDOWN:
    case WSAENETDOWN:
      return 10;
    default:
      return 10;
  }
#else
  if (code == ENOENT) return 1;
  if (code == EACCES || code == EPERM) return 2;
  if (code == EADDRINUSE || code == EEXIST) return 3;
  if (code == EINVAL || code == EAFNOSUPPORT || code == EPROTONOSUPPORT) return 4;
  if (code == EMSGSIZE || code == ERANGE) return 6;
  if (code == ENOSYS || code == EOPNOTSUPP) return 7;
  if (code == EINTR) return 8;
  if (code == EAGAIN
#ifdef EWOULDBLOCK
      || code == EWOULDBLOCK
#endif
      || code == EINPROGRESS || code == ETIMEDOUT || code == EALREADY) return 9;
  if (code == ENOTCONN || code == EBADF) return 11;
  if (code == ECONNRESET || code == EPIPE || code == ECONNABORTED || code == ECONNREFUSED
      || code == ENETUNREACH || code == EHOSTUNREACH || code == ENETDOWN) return 10;
  return 10;
#endif
}

static XVal x_net_error(int code) {
  char msg[512];
  msg[0] = '\0';
#ifdef _WIN32
  DWORD got = FormatMessageA(FORMAT_MESSAGE_FROM_SYSTEM | FORMAT_MESSAGE_IGNORE_INSERTS,
                             NULL, (DWORD)code, 0, msg, (DWORD)sizeof msg, NULL);
  if (got == 0) snprintf(msg, sizeof msg, "network error %d", code);
  else {
    size_t len = strlen(msg);
    while (len > 0 && (msg[len - 1] == '\n' || msg[len - 1] == '\r' || msg[len - 1] == ' ')) len--;
    msg[len] = '\0';
  }
#else
  const char *text = strerror(code);
  snprintf(msg, sizeof msg, "%s", text ? text : "network error");
#endif
  return x_rt_errmsg(x_net_status_from_code(code), msg);
}

static XVal x_net_init_error(void) {
#ifndef _WIN32
  x_net_init_code = errno ? errno : EIO;
#endif
  return x_net_error(x_net_init_code);
}

static XVal x_net_gai_error(int rc) {
#ifdef _WIN32
  return x_net_error(rc);
#else
  if (rc == EAI_SYSTEM) return x_net_error(errno);
  int code = EINVAL;
  if (rc == EAI_NONAME
#ifdef EAI_NODATA
      || rc == EAI_NODATA
#endif
      || rc == EAI_SERVICE) code = ENOENT;
  else if (rc == EAI_AGAIN) code = EAGAIN;
  else if (rc == EAI_MEMORY) code = ENOMEM;
  const char *text = gai_strerror(rc);
  char msg[512];
  snprintf(msg, sizeof msg, "%s", text ? text : "address resolution failed");
  return x_rt_errmsg(x_net_status_from_code(code), msg);
#endif
}

static bool x_net_make_addr(int family_code, const char *text, int port,
                            struct sockaddr_storage *ss, socklen_t *len) {
  memset(ss, 0, sizeof *ss);
  if (port < 0 || port > 65535) return false;
  if (family_code == 4) {
    struct sockaddr_in *sin = (struct sockaddr_in *)ss;
    sin->sin_family = AF_INET;
    sin->sin_port = htons((unsigned short)port);
    if (inet_pton(AF_INET, text, &sin->sin_addr) != 1) return false;
    *len = (socklen_t)sizeof(struct sockaddr_in);
    return true;
  }
  if (family_code == 6) {
    struct sockaddr_in6 *sin6 = (struct sockaddr_in6 *)ss;
    sin6->sin6_family = AF_INET6;
    sin6->sin6_port = htons((unsigned short)port);
    if (inet_pton(AF_INET6, text, &sin6->sin6_addr) != 1) return false;
    *len = (socklen_t)sizeof(struct sockaddr_in6);
    return true;
  }
  return false;
}

static bool x_net_addr_from_sockaddr(const struct sockaddr *sa, int *family,
                                     char *buf, size_t buflen, int *port) {
  if (!sa) return false;
  if (sa->sa_family == AF_INET) {
    const struct sockaddr_in *sin = (const struct sockaddr_in *)sa;
    if (!inet_ntop(AF_INET, &sin->sin_addr, buf, (socklen_t)buflen)) return false;
    *family = 4;
    *port = (int)ntohs(sin->sin_port);
    return true;
  }
  if (sa->sa_family == AF_INET6) {
    const struct sockaddr_in6 *sin6 = (const struct sockaddr_in6 *)sa;
    if (!inet_ntop(AF_INET6, &sin6->sin6_addr, buf, (socklen_t)buflen)) return false;
    *family = 6;
    *port = (int)ntohs(sin6->sin6_port);
    return true;
  }
  return false;
}

static XVal x_net_family_payload(int family, const char *text) {
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal vals[2] = { x_int((int64_t)family), x_make_string(text, strlen(text)) };
  XVal payload = x_make_tuple(2, vals);
  XVal out = x_rt_result2(0, payload);
  x_gc_suppress = old;
  return out;
}

static XVal x_builtin_net_parse_ip(XVal text_v) {
  if (!x_net_init()) return x_net_init_error();
  XStr *text = x_require_string(text_v, "network.parse_ip needs a string");
  char *s = (char *)malloc(text->len + 1);
  if (!s) x_panic("out of memory");
  memcpy(s, text->data, text->len);
  s[text->len] = '\0';
  unsigned char addr[16];
  int family = 0;
  if (strchr(s, ':') != NULL) {
    if (inet_pton(AF_INET6, s, addr) == 1) family = 6;
  } else if (inet_pton(AF_INET, s, addr) == 1) {
    family = 4;
  }
  if (family == 0) {
    free(s);
    return x_rt_errmsg(4, "network.parse_ip: invalid IP address text");
  }
  char canonical[INET6_ADDRSTRLEN];
  if (!inet_ntop(family == 4 ? AF_INET : AF_INET6, addr, canonical, (socklen_t)sizeof canonical)) {
    free(s);
    return x_rt_errmsg(4, "network.parse_ip: cannot format IP address");
  }
  free(s);
  return x_net_family_payload(family, canonical);
}

static XVal x_builtin_net_resolve(XVal host_v, XVal port_v) {
  if (!x_net_init()) return x_net_init_error();
  XStr *host = x_require_string(host_v, "network.resolve needs a string host");
  int64_t port = x_int_arg(port_v, "network.resolve needs an integer port");
  if (port < 0 || port > 65535) return x_rt_errmsg(4, "network.resolve: port is out of range");
  char *host_s = (char *)malloc(host->len + 1);
  if (!host_s) x_panic("out of memory");
  memcpy(host_s, host->data, host->len);
  host_s[host->len] = '\0';
  char port_s[16];
  snprintf(port_s, sizeof port_s, "%d", (int)port);
  struct addrinfo hints;
  memset(&hints, 0, sizeof hints);
  hints.ai_family = AF_UNSPEC;
  hints.ai_socktype = SOCK_STREAM;
  struct addrinfo *res = NULL;
  x_gil_release();
  int rc = getaddrinfo(host_s, port_s, &hints, &res);
  x_gil_acquire();
  free(host_s);
  if (rc != 0) return x_net_gai_error(rc);
  size_t count = 0, cap = 0;
  XVal *items = NULL;
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  for (struct addrinfo *it = res; it != NULL; it = it->ai_next) {
    if (it->ai_family != AF_INET && it->ai_family != AF_INET6) continue;
    char addr_text[INET6_ADDRSTRLEN];
    int family = 0, found_port = 0;
    if (!x_net_addr_from_sockaddr(it->ai_addr, &family, addr_text, sizeof addr_text, &found_port)) continue;
    if (count == cap) {
      cap = cap ? cap * 2 : 8;
      XVal *next = (XVal *)realloc(items, cap * sizeof(XVal));
      if (!next) x_panic("out of memory");
      items = next;
    }
    XVal vals[3] = { x_int((int64_t)family), x_make_string(addr_text, strlen(addr_text)), x_int((int64_t)found_port) };
    items[count++] = x_make_tuple(3, vals);
  }
  XVal list = x_make_list((int)count, count ? items : NULL);
  XVal out = x_rt_result2(0, list);
  x_gc_suppress = old;
  free(items);
  freeaddrinfo(res);
  return out;
}

#define X_MAX_SOCKETS 512
enum { XSOCK_NONE = 0, XSOCK_TCP_STREAM = 1, XSOCK_TCP_LISTENER = 2, XSOCK_UDP = 3 };

/* Each live socket is represented by a slot.  While an operation blocks on a
   slot the runtime lock is released, so another X thread may close the
   handle concurrently: [in_use] counts active operations, [closing] marks a
   pending close, and the real close is performed by the last operation that
   leaves (or immediately when the slot is idle).  Blocked operations
   register an XCancelScope in [cancel_set] so closing wakes them promptly. */
typedef struct XSockSlot {
  XSocket sock;
  int kind;
  int family;
  bool used;
  bool closing;
  int in_use;
  int64_t deadline_ms;
  XCancelSet cancel_set;
} XSockSlot;

static XSockSlot x_socks[X_MAX_SOCKETS];

static XSockSlot *x_sock_get(int64_t handle, int kind) {
  if (handle < 1 || handle > X_MAX_SOCKETS) return NULL;
  XSockSlot *slot = &x_socks[handle - 1];
  if (!slot->used || slot->closing) return NULL;
  if (kind != 0 && slot->kind != kind) return NULL;
  return slot;
}

static int x_sock_alloc(XSocket sock, int kind, int family) {
  for (int i = 0; i < X_MAX_SOCKETS; i++) {
    if (!x_socks[i].used) {
      memset(&x_socks[i], 0, sizeof x_socks[i]);
      x_socks[i].sock = sock;
      x_socks[i].kind = kind;
      x_socks[i].family = family;
      x_socks[i].used = true;
      return i + 1;
    }
  }
  return -1;
}

/* Begin a blocking operation on a slot.  Must be called with the runtime
   lock held.  Returns false when the slot is closing/closed. */
static bool x_sock_enter(XSockSlot *slot, XCancelScope *scope) {
  if (!slot || !slot->used || slot->closing) return false;
  slot->in_use++;
  if (scope) {
    scope->flag = 0;
    x_cancel_set_add(&slot->cancel_set, scope);
  }
  return true;
}

/* End a blocking operation.  Must be called with the runtime lock held.
   Completes a deferred close when this was the last active operation.
   Returns the close state: 0 = still open, 1 = closed by another thread
   while this operation was in flight, 2 = handle is (now) closed. */
static int x_sock_leave(XSockSlot *slot, XCancelScope *scope) {
  bool closing = slot->used && slot->closing;
  if (scope) x_cancel_set_remove(&slot->cancel_set, scope);
  if (slot->in_use > 0) slot->in_use--;
  if (slot->used && slot->closing && slot->in_use == 0) {
    XSocket sock = slot->sock;
    slot->sock = X_INVALID_SOCKET;
    slot->kind = XSOCK_NONE;
    slot->used = false;
    slot->closing = false;
    if (sock != X_INVALID_SOCKET) X_CLOSE_SOCKET(sock);
    return 2;
  }
  return closing ? 1 : 0;
}

static XVal x_builtin_net_tcp_connect(XVal family_v, XVal addr_v, XVal port_v) {
  if (!x_net_init()) return x_net_init_error();
  int64_t family = x_int_arg(family_v, "network.tcp_connect needs an IP family code");
  XStr *addr = x_require_string(addr_v, "network.tcp_connect needs an address string");
  int64_t port = x_int_arg(port_v, "network.tcp_connect needs an integer port");
  char *addr_s = (char *)malloc(addr->len + 1);
  if (!addr_s) x_panic("out of memory");
  memcpy(addr_s, addr->data, addr->len);
  addr_s[addr->len] = '\0';
  struct sockaddr_storage ss;
  socklen_t sslen = 0;
  if ((family != 4 && family != 6) || !x_net_make_addr((int)family, addr_s, (int)port, &ss, &sslen)) {
    free(addr_s);
    return x_rt_errmsg(4, "network.tcp_connect: invalid address or port");
  }
  free(addr_s);
  XSocket sock = socket((int)family == 4 ? AF_INET : AF_INET6, SOCK_STREAM, IPPROTO_TCP);
  if (sock == X_INVALID_SOCKET) return x_net_error(x_net_last_error());
  int crc = 0;
  int cerr = 0;
#ifdef _WIN32
  x_gil_release();
  crc = connect(sock, (struct sockaddr *)&ss, sslen);
  cerr = crc != 0 ? x_net_last_error() : 0;
  x_gil_acquire();
#else
  /* POSIX connect uses a non-blocking connect plus poll so the wait is
     bounded and can be interrupted. */
  x_net_set_nonblocking(sock, true);
  int rc = connect(sock, (struct sockaddr *)&ss, sslen);
  if (rc != 0 && errno == EINPROGRESS) {
    struct pollfd pfd;
    memset(&pfd, 0, sizeof pfd);
    pfd.fd = sock;
    pfd.events = POLLOUT;
    int64_t deadline = x_net_now_ms() + 30000;
    for (;;) {
      int64_t remain = deadline - x_net_now_ms();
      if (remain <= 0) { crc = -1; cerr = ETIMEDOUT; break; }
      int prc;
      do { prc = poll(&pfd, 1, (int)(remain > 1000 ? 1000 : remain)); } while (prc < 0 && errno == EINTR);
      if (prc < 0) { crc = -1; cerr = errno; break; }
      if (prc == 0) continue;
      int soerr = 0;
      socklen_t sl = (socklen_t)sizeof soerr;
      if (getsockopt(sock, SOL_SOCKET, SO_ERROR, &soerr, &sl) != 0) soerr = errno;
      if (soerr != 0) { crc = -1; cerr = soerr; }
      break;
    }
  } else if (rc != 0) {
    crc = -1;
    cerr = errno;
  }
  if (crc == 0) x_net_set_nonblocking(sock, false);
#endif
  if (crc != 0) {
    X_CLOSE_SOCKET(sock);
    return x_net_error(cerr);
  }
  int handle = x_sock_alloc(sock, XSOCK_TCP_STREAM, (int)family);
  if (handle < 0) {
    X_CLOSE_SOCKET(sock);
    return x_rt_errmsg(10, "network.tcp_connect: too many open sockets");
  }
  return x_rt_result2(0, x_int((int64_t)handle));
}

static XVal x_builtin_net_tcp_listen(XVal family_v, XVal addr_v, XVal port_v, XVal backlog_v) {
  if (!x_net_init()) return x_net_init_error();
  int64_t family = x_int_arg(family_v, "network.tcp_listen needs an IP family code");
  XStr *addr = x_require_string(addr_v, "network.tcp_listen needs an address string");
  int64_t port = x_int_arg(port_v, "network.tcp_listen needs an integer port");
  int64_t backlog = x_int_arg(backlog_v, "network.tcp_listen needs an integer backlog");
  if (backlog < 1 || backlog > 4096) backlog = 128;
  char *addr_s = (char *)malloc(addr->len + 1);
  if (!addr_s) x_panic("out of memory");
  memcpy(addr_s, addr->data, addr->len);
  addr_s[addr->len] = '\0';
  struct sockaddr_storage ss;
  socklen_t sslen = 0;
  if ((family != 4 && family != 6) || !x_net_make_addr((int)family, addr_s, (int)port, &ss, &sslen)) {
    free(addr_s);
    return x_rt_errmsg(4, "network.tcp_listen: invalid address or port");
  }
  free(addr_s);
  XSocket sock = socket((int)family == 4 ? AF_INET : AF_INET6, SOCK_STREAM, IPPROTO_TCP);
  if (sock == X_INVALID_SOCKET) return x_net_error(x_net_last_error());
  int one = 1;
#ifndef _WIN32
  setsockopt(sock, SOL_SOCKET, SO_REUSEADDR, &one, sizeof one);
#else
  (void)one;
#endif
  if (bind(sock, (struct sockaddr *)&ss, sslen) != 0) {
    int err = x_net_last_error();
    X_CLOSE_SOCKET(sock);
    return x_net_error(err);
  }
  if (listen(sock, (int)backlog) != 0) {
    int err = x_net_last_error();
    X_CLOSE_SOCKET(sock);
    return x_net_error(err);
  }
  struct sockaddr_storage bound;
  socklen_t blen = (socklen_t)sizeof bound;
  int bound_port = (int)port;
  if (getsockname(sock, (struct sockaddr *)&bound, &blen) == 0) {
    int fam2 = 0;
    char text[INET6_ADDRSTRLEN];
    int got_port = 0;
    if (x_net_addr_from_sockaddr((struct sockaddr *)&bound, &fam2, text, sizeof text, &got_port)) {
      bound_port = got_port;
    }
  }
  int handle = x_sock_alloc(sock, XSOCK_TCP_LISTENER, (int)family);
  if (handle < 0) {
    X_CLOSE_SOCKET(sock);
    return x_rt_errmsg(10, "network.tcp_listen: too many open sockets");
  }
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal vals[2] = { x_int((int64_t)handle), x_int((int64_t)bound_port) };
  XVal payload = x_make_tuple(2, vals);
  XVal out = x_rt_result2(0, payload);
  x_gc_suppress = old;
  return out;
}

static XVal x_builtin_net_tcp_accept(XVal handle_v) {
  if (!x_net_init()) return x_net_init_error();
  int64_t handle = x_int_arg(handle_v, "network.tcp_accept needs a listener handle");
  XSockSlot *slot = x_sock_get(handle, XSOCK_TCP_LISTENER);
  XCancelScope scope = {0};
  if (!x_sock_enter(slot, &scope)) return x_rt_errmsg(11, "network.tcp_accept: invalid or closed listener handle");
  int listen_family = slot->family;
  int64_t deadline = slot->deadline_ms;
  XSocket sock = X_INVALID_SOCKET;
  int aerr = 0;
  bool cancelled = false;
  for (;;) {
    int wait_err = 0;
    int ready = x_net_wait_ready(slot->sock, POLLIN, &scope.flag, deadline, &wait_err);
    if (ready == 0) { sock = X_INVALID_SOCKET; aerr = 0; cancelled = true; break; }
    if (ready < 0) { sock = X_INVALID_SOCKET; aerr = wait_err; break; }
    x_gil_release();
    sock = accept(slot->sock, NULL, NULL);
    if (sock == X_INVALID_SOCKET) aerr = x_net_last_error();
    x_gil_acquire();
    if (sock == X_INVALID_SOCKET) {
      bool transient = aerr == EINTR || aerr == EAGAIN || aerr == ETIMEDOUT
#ifdef EWOULDBLOCK
        || aerr == EWOULDBLOCK
#endif
#ifdef _WIN32
        || aerr == WSAEINTR || aerr == WSAEWOULDBLOCK
#endif
        ;
      if (scope.flag) { cancelled = true; break; }
      if (transient) {
        if (deadline > 0 && x_net_now_ms() >= deadline) break;
        continue;
      }
      break;
    }
    break;
  }
  int left = x_sock_leave(slot, &scope);
  if (left != 0) {
    if (sock != X_INVALID_SOCKET) X_CLOSE_SOCKET(sock);
    return x_rt_errmsg(11, "network.tcp_accept: listener closed while accepting");
  }
  if (sock == X_INVALID_SOCKET) {
    if (cancelled) return x_rt_errmsg(11, "network.tcp_accept: listener closed while accepting");
    if (deadline > 0 && x_net_now_ms() >= deadline) return x_rt_errmsg(9, "network.tcp_accept: accept timed out");
    return x_net_error(aerr);
  }
  struct sockaddr_storage peer;
  memset(&peer, 0, sizeof peer);
  socklen_t rlen = (socklen_t)sizeof peer;
  if (getpeername(sock, (struct sockaddr *)&peer, &rlen) != 0) memset(&peer, 0, sizeof peer);
  int peer_family = 0, peer_port = 0;
  char peer_text[INET6_ADDRSTRLEN];
  if (!x_net_addr_from_sockaddr((struct sockaddr *)&peer, &peer_family, peer_text, sizeof peer_text, &peer_port)) {
    peer_family = listen_family;
    snprintf(peer_text, sizeof peer_text, "%s", listen_family == 6 ? "::" : "0.0.0.0");
    peer_port = 0;
  }
  int new_handle = x_sock_alloc(sock, XSOCK_TCP_STREAM, peer_family);
  if (new_handle < 0) {
    X_CLOSE_SOCKET(sock);
    return x_rt_errmsg(10, "network.tcp_accept: too many open sockets");
  }
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal vals[4] = { x_int((int64_t)new_handle), x_int((int64_t)peer_family),
                   x_make_string(peer_text, strlen(peer_text)), x_int((int64_t)peer_port) };
  XVal payload = x_make_tuple(4, vals);
  XVal out = x_rt_result2(0, payload);
  x_gc_suppress = old;
  return out;
}

static XVal x_builtin_net_tcp_read(XVal handle_v, XVal max_v) {
  if (!x_net_init()) return x_net_init_error();
  int64_t handle = x_int_arg(handle_v, "network.tcp_read needs a handle");
  int64_t max_bytes = x_int_arg(max_v, "network.tcp_read needs a byte count");
  if (max_bytes <= 0 || max_bytes > 1073741824LL) {
    return x_rt_errmsg(4, "network.tcp_read: byte count must be between 1 and 1073741824");
  }
  XSockSlot *slot = x_sock_get(handle, XSOCK_TCP_STREAM);
  XCancelScope scope = {0};
  if (!x_sock_enter(slot, &scope)) return x_rt_errmsg(11, "network.tcp_read: invalid or closed stream handle");
  char *buf = (char *)malloc((size_t)max_bytes);
  if (!buf) x_panic("out of memory");
  int got = -1;
  int rerr = 0;
  int64_t deadline = slot->deadline_ms;
  for (;;) {
    int wait_err = 0;
    int ready = x_net_wait_ready(slot->sock, POLLIN, &scope.flag, deadline, &wait_err);
    if (ready == 0) { got = -1; rerr = 0; break; }
    if (ready < 0) { got = -1; rerr = wait_err; break; }
    x_gil_release();
#ifdef _WIN32
    got = recv(slot->sock, buf, (int)max_bytes, 0);
#else
    got = (int)recv(slot->sock, buf, (size_t)max_bytes, MSG_DONTWAIT);
#endif
    if (got < 0) rerr = x_net_last_error();
    x_gil_acquire();
    if (got < 0) {
      bool transient = rerr == EINTR || rerr == EAGAIN || rerr == ETIMEDOUT
#ifdef EWOULDBLOCK
        || rerr == EWOULDBLOCK
#endif
#ifdef _WIN32
        || rerr == WSAEINTR || rerr == WSAEWOULDBLOCK
#endif
        ;
      if (scope.flag) break;
      if (transient) {
        if (deadline > 0 && x_net_now_ms() >= deadline) break;
        continue;
      }
    }
    break;
  }
  int left = x_sock_leave(slot, &scope);
  if (left != 0) {
    free(buf);
    return x_rt_errmsg(11, "network.tcp_read: stream closed while reading");
  }
  if (got < 0) {
    free(buf);
    if (scope.flag) return x_rt_errmsg(11, "network.tcp_read: stream closed while reading");
    if (deadline > 0 && x_net_now_ms() >= deadline) return x_rt_errmsg(9, "network.tcp_read: read timed out");
    return x_net_error(rerr);
  }
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal data = x_rt_bytes_from_data(buf, (size_t)got);
  XVal out = x_rt_result2(0, data);
  x_gc_suppress = old;
  free(buf);
  return out;
}

static XVal x_builtin_net_tcp_write(XVal handle_v, XVal bytes_v) {
  if (!x_net_init()) return x_net_init_error();
  int64_t handle = x_int_arg(handle_v, "network.tcp_write needs a handle");
  XBuilder *b = x_require_bytes(bytes_v, "network.tcp_write needs Bytes");
  XSockSlot *slot = x_sock_get(handle, XSOCK_TCP_STREAM);
  XCancelScope scope = {0};
  if (!x_sock_enter(slot, &scope)) return x_rt_errmsg(11, "network.tcp_write: invalid or closed stream handle");
  if (b->len == 0) {
    int left_empty = x_sock_leave(slot, &scope);
    if (left_empty != 0) return x_rt_errmsg(11, "network.tcp_write: stream closed while writing");
    return x_rt_result2(0, x_int(0));
  }
  size_t chunk = b->len > 1073741824ULL ? 1073741824ULL : b->len;
  char *copy = (char *)malloc(chunk);
  if (!copy) x_panic("out of memory");
  memcpy(copy, b->data, chunk);
  long long sent = 0;
  int serr = 0;
  int64_t deadline = slot->deadline_ms;
  while ((size_t)sent < chunk) {
    int wait_err = 0;
    int ready = x_net_wait_ready(slot->sock, POLLOUT, &scope.flag, deadline, &wait_err);
    if (ready == 0) { serr = 0; break; }
    if (ready < 0) { serr = wait_err; break; }
    long long rc;
    x_gil_release();
#ifdef _WIN32
    rc = (long long)send(slot->sock, copy + sent, (int)(chunk - (size_t)sent), 0);
#else
    rc = (long long)send(slot->sock, copy + sent, chunk - (size_t)sent, MSG_DONTWAIT | MSG_NOSIGNAL);
#endif
    if (rc < 0) serr = x_net_last_error();
    x_gil_acquire();
    if (rc < 0) {
      bool transient = serr == EINTR || serr == EAGAIN || serr == ETIMEDOUT
#ifdef EWOULDBLOCK
        || serr == EWOULDBLOCK
#endif
#ifdef _WIN32
        || serr == WSAEINTR || serr == WSAEWOULDBLOCK
#endif
        ;
      if (scope.flag || !transient) break;
      if (deadline > 0 && x_net_now_ms() >= deadline) break;
      continue;
    }
    if (rc == 0) break;
    sent += rc;
  }
  free(copy);
  int left = x_sock_leave(slot, &scope);
  if (left != 0) return x_rt_errmsg(11, "network.tcp_write: stream closed while writing");
  if (sent <= 0 && (serr != 0 || scope.flag)) {
    if (scope.flag) return x_rt_errmsg(11, "network.tcp_write: stream closed while writing");
    if (deadline > 0 && x_net_now_ms() >= deadline) return x_rt_errmsg(9, "network.tcp_write: write timed out");
    return x_net_error(serr);
  }
  return x_rt_result2(0, x_int((int64_t)sent));
}

static XVal x_builtin_net_close(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "network.close needs a handle");
  if (handle < 1 || handle > X_MAX_SOCKETS) return x_rt_errmsg(11, "network.close: invalid handle");
  XSockSlot *slot = &x_socks[handle - 1];
  if (!slot->used || slot->closing) return x_rt_errmsg(11, "network.close: socket is already closed");
  slot->closing = true;
  x_cancel_set_raise(&slot->cancel_set);
  if (slot->in_use == 0) {
    XSocket sock = slot->sock;
    slot->sock = X_INVALID_SOCKET;
    slot->kind = XSOCK_NONE;
    slot->used = false;
    slot->closing = false;
    if (sock != X_INVALID_SOCKET) X_CLOSE_SOCKET(sock);
  }
  return x_rt_result2(0, XV_UNIT);
}

static XVal x_builtin_net_shutdown_write(XVal handle_v) {
  if (!x_net_init()) return x_net_init_error();
  int64_t handle = x_int_arg(handle_v, "network.shutdown_write needs a handle");
  XSockSlot *slot = x_sock_get(handle, XSOCK_TCP_STREAM);
  if (!slot) return x_rt_errmsg(11, "network.shutdown_write: invalid or closed stream handle");
#ifdef _WIN32
  if (shutdown(slot->sock, SD_SEND) != 0) return x_net_error(x_net_last_error());
#else
  if (shutdown(slot->sock, SHUT_WR) != 0) return x_net_error(x_net_last_error());
#endif
  return x_rt_result2(0, XV_UNIT);
}

static XVal x_builtin_net_shutdown(XVal handle_v, XVal how_v) {
  if (!x_net_init()) return x_net_init_error();
  int64_t handle = x_int_arg(handle_v, "network.shutdown needs a handle");
  int64_t how = x_int_arg(how_v, "network.shutdown needs a direction (0=read, 1=write, 2=both)");
  XSockSlot *slot = x_sock_get(handle, 0);
  if (!slot) return x_rt_errmsg(11, "network.shutdown: invalid or closed socket handle");
#ifdef _WIN32
  int sd = SD_BOTH;
  if (how == 0) sd = SD_RECEIVE;
  else if (how == 1) sd = SD_SEND;
  if (shutdown(slot->sock, sd) != 0) {
    int err = x_net_last_error();
    if (err == WSAENOTCONN) return x_rt_result2(0, XV_UNIT);
    return x_net_error(err);
  }
#else
  int sd = SHUT_RDWR;
  if (how == 0) sd = SHUT_RD;
  else if (how == 1) sd = SHUT_WR;
  if (shutdown(slot->sock, sd) != 0) {
    int err = x_net_last_error();
    if (err == ENOTCONN) return x_rt_result2(0, XV_UNIT);
    return x_net_error(err);
  }
#endif
  return x_rt_result2(0, XV_UNIT);
}

static XVal x_builtin_net_set_timeout(XVal handle_v, XVal ms_v) {
  if (!x_net_init()) return x_net_init_error();
  int64_t handle = x_int_arg(handle_v, "network.set_timeout needs a handle");
  int64_t ms = x_int_arg(ms_v, "network.set_timeout needs an integer millisecond count");
  if (ms < 0 || ms > 86400000LL) return x_rt_errmsg(4, "network.set_timeout: timeout is out of range");
  XSockSlot *slot = x_sock_get(handle, 0);
  if (!slot) return x_rt_errmsg(11, "network.set_timeout: invalid or closed socket handle");
  slot->deadline_ms = 0;
  if (ms > 0) {
    /* Absolute deadline measured from the time the socket was configured. */
    slot->deadline_ms = x_net_now_ms() + ms;
  }
#ifdef _WIN32
  DWORD timeout = (DWORD)ms;
  if (setsockopt(slot->sock, SOL_SOCKET, SO_RCVTIMEO, (const char *)&timeout, sizeof timeout) != 0
      || setsockopt(slot->sock, SOL_SOCKET, SO_SNDTIMEO, (const char *)&timeout, sizeof timeout) != 0) {
    return x_net_error(x_net_last_error());
  }
#else
  struct timeval tv;
  tv.tv_sec = (time_t)(ms / 1000);
  tv.tv_usec = (suseconds_t)((ms % 1000) * 1000);
  if (setsockopt(slot->sock, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof tv) != 0
      || setsockopt(slot->sock, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof tv) != 0) {
    return x_net_error(errno);
  }
#endif
  return x_rt_result2(0, XV_UNIT);
}

static XVal x_builtin_net_udp_bind(XVal family_v, XVal addr_v, XVal port_v) {
  if (!x_net_init()) return x_net_init_error();
  int64_t family = x_int_arg(family_v, "network.udp_bind needs an IP family code");
  XStr *addr = x_require_string(addr_v, "network.udp_bind needs an address string");
  int64_t port = x_int_arg(port_v, "network.udp_bind needs an integer port");
  char *addr_s = (char *)malloc(addr->len + 1);
  if (!addr_s) x_panic("out of memory");
  memcpy(addr_s, addr->data, addr->len);
  addr_s[addr->len] = '\0';
  struct sockaddr_storage ss;
  socklen_t sslen = 0;
  if ((family != 4 && family != 6) || !x_net_make_addr((int)family, addr_s, (int)port, &ss, &sslen)) {
    free(addr_s);
    return x_rt_errmsg(4, "network.udp_bind: invalid address or port");
  }
  free(addr_s);
  XSocket sock = socket((int)family == 4 ? AF_INET : AF_INET6, SOCK_DGRAM, IPPROTO_UDP);
  if (sock == X_INVALID_SOCKET) return x_net_error(x_net_last_error());
  if (bind(sock, (struct sockaddr *)&ss, sslen) != 0) {
    int err = x_net_last_error();
    X_CLOSE_SOCKET(sock);
    return x_net_error(err);
  }
  struct sockaddr_storage bound;
  socklen_t blen = (socklen_t)sizeof bound;
  int bound_port = (int)port;
  if (getsockname(sock, (struct sockaddr *)&bound, &blen) == 0) {
    int fam2 = 0, got_port = 0;
    char text[INET6_ADDRSTRLEN];
    if (x_net_addr_from_sockaddr((struct sockaddr *)&bound, &fam2, text, sizeof text, &got_port)) {
      bound_port = got_port;
    }
  }
  int handle = x_sock_alloc(sock, XSOCK_UDP, (int)family);
  if (handle < 0) {
    X_CLOSE_SOCKET(sock);
    return x_rt_errmsg(10, "network.udp_bind: too many open sockets");
  }
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal vals[2] = { x_int((int64_t)handle), x_int((int64_t)bound_port) };
  XVal payload = x_make_tuple(2, vals);
  XVal out = x_rt_result2(0, payload);
  x_gc_suppress = old;
  return out;
}

static XVal x_builtin_net_udp_send_to(XVal handle_v, XVal family_v, XVal addr_v, XVal port_v, XVal bytes_v) {
  if (!x_net_init()) return x_net_init_error();
  int64_t handle = x_int_arg(handle_v, "network.udp_send_to needs a handle");
  int64_t family = x_int_arg(family_v, "network.udp_send_to needs an IP family code");
  XStr *addr = x_require_string(addr_v, "network.udp_send_to needs an address string");
  int64_t port = x_int_arg(port_v, "network.udp_send_to needs an integer port");
  XBuilder *b = x_require_bytes(bytes_v, "network.udp_send_to needs Bytes");
  XSockSlot *slot = x_sock_get(handle, XSOCK_UDP);
  XCancelScope scope = {0};
  if (!x_sock_enter(slot, &scope)) return x_rt_errmsg(11, "network.udp_send_to: invalid or closed socket handle");
  char *addr_s = (char *)malloc(addr->len + 1);
  if (!addr_s) x_panic("out of memory");
  memcpy(addr_s, addr->data, addr->len);
  addr_s[addr->len] = '\0';
  struct sockaddr_storage ss;
  socklen_t sslen = 0;
  if ((family != 4 && family != 6) || !x_net_make_addr((int)family, addr_s, (int)port, &ss, &sslen)) {
    free(addr_s);
    x_sock_leave(slot, &scope);
    return x_rt_errmsg(4, "network.udp_send_to: invalid address or port");
  }
  free(addr_s);
  size_t chunk = b->len > 65507ULL ? 65507ULL : b->len;
  char *copy = (char *)malloc(chunk ? chunk : 1);
  if (!copy) x_panic("out of memory");
  if (chunk) memcpy(copy, b->data, chunk);
  long long sent = 0;
  int serr = 0;
  x_gil_release();
  sent = (long long)sendto(slot->sock, copy, (int)chunk, 0, (struct sockaddr *)&ss, sslen);
  if (sent < 0) serr = x_net_last_error();
  x_gil_acquire();
  free(copy);
  int left = x_sock_leave(slot, &scope);
  if (left != 0) return x_rt_errmsg(11, "network.udp_send_to: socket closed while sending");
  if (sent < 0) return x_net_error(serr);
  return x_rt_result2(0, x_int((int64_t)sent));
}

static XVal x_builtin_net_udp_receive_from(XVal handle_v, XVal max_v) {
  if (!x_net_init()) return x_net_init_error();
  int64_t handle = x_int_arg(handle_v, "network.udp_receive_from needs a handle");
  int64_t max_bytes = x_int_arg(max_v, "network.udp_receive_from needs a byte count");
  if (max_bytes <= 0 || max_bytes > 65535LL) {
    return x_rt_errmsg(4, "network.udp_receive_from: byte count must be between 1 and 65535");
  }
  XSockSlot *slot = x_sock_get(handle, XSOCK_UDP);
  XCancelScope scope = {0};
  if (!x_sock_enter(slot, &scope)) return x_rt_errmsg(11, "network.udp_receive_from: invalid or closed socket handle");
  int sock_family = slot->family;
  char *buf = (char *)malloc((size_t)max_bytes);
  if (!buf) x_panic("out of memory");
  struct sockaddr_storage from;
  memset(&from, 0, sizeof from);
  socklen_t fromlen = (socklen_t)sizeof from;
  int got = -1;
  int rerr = 0;
  int64_t deadline = slot->deadline_ms;
  for (;;) {
    int wait_err = 0;
    int ready = x_net_wait_ready(slot->sock, POLLIN, &scope.flag, deadline, &wait_err);
    if (ready == 0) { got = -1; rerr = 0; break; }
    if (ready < 0) { got = -1; rerr = wait_err; break; }
    memset(&from, 0, sizeof from);
    fromlen = (socklen_t)sizeof from;
    x_gil_release();
#ifdef _WIN32
    got = (int)recvfrom(slot->sock, buf, (int)max_bytes, 0, (struct sockaddr *)&from, &fromlen);
#else
    got = (int)recvfrom(slot->sock, buf, (size_t)max_bytes, MSG_DONTWAIT, (struct sockaddr *)&from, &fromlen);
#endif
    if (got < 0) rerr = x_net_last_error();
    x_gil_acquire();
    if (got < 0) {
      bool transient = rerr == EINTR || rerr == EAGAIN || rerr == ETIMEDOUT
#ifdef EWOULDBLOCK
        || rerr == EWOULDBLOCK
#endif
#ifdef _WIN32
        || rerr == WSAEINTR || rerr == WSAEWOULDBLOCK
#endif
        ;
      if (scope.flag) break;
      if (transient) {
        if (deadline > 0 && x_net_now_ms() >= deadline) break;
        continue;
      }
    }
    break;
  }
  int left = x_sock_leave(slot, &scope);
  if (left != 0) {
    free(buf);
    return x_rt_errmsg(11, "network.udp_receive_from: socket closed while receiving");
  }
  if (got < 0) {
    free(buf);
    if (scope.flag) return x_rt_errmsg(11, "network.udp_receive_from: socket closed while receiving");
    if (deadline > 0 && x_net_now_ms() >= deadline) return x_rt_errmsg(9, "network.udp_receive_from: receive timed out");
    return x_net_error(rerr);
  }
  int from_family = 0, from_port = 0;
  char from_text[INET6_ADDRSTRLEN];
  if (!x_net_addr_from_sockaddr((struct sockaddr *)&from, &from_family, from_text, sizeof from_text, &from_port)) {
    from_family = sock_family;
    snprintf(from_text, sizeof from_text, "%s", sock_family == 6 ? "::" : "0.0.0.0");
    from_port = 0;
  }
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal data = x_rt_bytes_from_data(buf, (size_t)got);
  XVal vals[4] = { data, x_int((int64_t)from_family),
                   x_make_string(from_text, strlen(from_text)), x_int((int64_t)from_port) };
  XVal payload = x_make_tuple(4, vals);
  XVal out = x_rt_result2(0, payload);
  x_gc_suppress = old;
  free(buf);
  return out;
}

/* ------------------------------------------------------------------ */
/* Raw syscall, POSIX memory/fd/signal/ioctl and Win32 primitives      */
/* ------------------------------------------------------------------ */

static bool x_rt_bool_val(XVal v) { return v == XV_TRUE; }
static XVal x_ok_bytes(const char *data, size_t len) {
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal b = x_rt_bytes_from_data(data ? data : "", len);
  XVal out = x_rt_result2(0, b);
  x_gc_suppress = old;
  return out;
}

static XVal x_builtin_raw_syscall(XVal nr_v, XVal a1_v, XVal a2_v, XVal a3_v,
                                  XVal a4_v, XVal a5_v, XVal a6_v) {
#ifdef _WIN32
  (void)nr_v; (void)a1_v; (void)a2_v; (void)a3_v; (void)a4_v; (void)a5_v; (void)a6_v;
  return x_raw_unsupported("raw syscall");
#else
  int64_t nr = x_int_arg(nr_v, "raw syscall needs a syscall number");
  long a1 = (long)x_int_arg(a1_v, "raw syscall arg1");
  long a2 = (long)x_int_arg(a2_v, "raw syscall arg2");
  long a3 = (long)x_int_arg(a3_v, "raw syscall arg3");
  long a4 = (long)x_int_arg(a4_v, "raw syscall arg4");
  long a5 = (long)x_int_arg(a5_v, "raw syscall arg5");
  long a6 = (long)x_int_arg(a6_v, "raw syscall arg6");
  errno = 0;
  long rc = syscall((long)nr, a1, a2, a3, a4, a5, a6);
  if (rc == -1 && errno != 0) return x_rt_platform_errno_error(errno);
  return x_ok_int((int64_t)rc);
#endif
}

static XVal x_builtin_posix_errno(void) {
#ifdef _WIN32
  return x_int((int64_t)GetLastError());
#else
  return x_int((int64_t)errno);
#endif
}

static XVal x_builtin_c_version_check(XVal major_v, XVal minor_v) {
  int64_t major = x_int_arg(major_v, "c.versionCheck major");
  int64_t minor = x_int_arg(minor_v, "c.versionCheck minor");
#ifdef _WIN32
  (void)major; (void)minor;
  return x_bool(false);
#elif defined(__GLIBC__)
  return x_bool(__GLIBC__ > (int)major || (__GLIBC__ == (int)major && __GLIBC_MINOR__ >= (int)minor));
#else
  (void)major; (void)minor;
  return x_bool(false);
#endif
}

#define X_POSIX_MEM_SLOTS 64
static struct { void *ptr; size_t len; int used; } x_posix_mems[X_POSIX_MEM_SLOTS];
static int x_posix_mem_slot(int64_t handle) {
  if (handle < 1 || handle > X_POSIX_MEM_SLOTS) return -1;
  int i = (int)(handle - 1);
  return x_posix_mems[i].used ? i : -1;
}

static XVal x_builtin_posix_mmap(XVal len_v, XVal prot_v, XVal flags_v) {
  int64_t len = x_int_arg(len_v, "posix.mmap length");
  int64_t prot = x_int_arg(prot_v, "posix.mmap prot");
  int64_t flags = x_int_arg(flags_v, "posix.mmap flags");
#ifdef _WIN32
  (void)len; (void)prot; (void)flags;
  return x_raw_unsupported("posix.mmap");
#else
  if (len <= 0 || len > 1073741824LL) return x_rt_errmsg(4, "posix.mmap: invalid length");
  if (flags == 0) flags = MAP_PRIVATE | MAP_ANONYMOUS;
  void *p = mmap(NULL, (size_t)len, (int)prot, (int)flags, -1, 0);
  if (p == MAP_FAILED) return x_rt_platform_errno_error(errno);
  for (int i = 0; i < X_POSIX_MEM_SLOTS; i++) {
    if (!x_posix_mems[i].used) {
      x_posix_mems[i].ptr = p;
      x_posix_mems[i].len = (size_t)len;
      x_posix_mems[i].used = 1;
      return x_ok_int((int64_t)i + 1);
    }
  }
  munmap(p, (size_t)len);
  return x_rt_errmsg(10, "posix.mmap: too many mapped regions");
#endif
}

static XVal x_builtin_posix_munmap(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "posix.munmap handle");
#ifdef _WIN32
  (void)handle;
  return x_raw_unsupported("posix.munmap");
#else
  int i = x_posix_mem_slot(handle);
  if (i < 0) return x_rt_errmsg(4, "posix.munmap: invalid handle");
  void *p = x_posix_mems[i].ptr;
  size_t len = x_posix_mems[i].len;
  x_posix_mems[i].used = 0;
  x_posix_mems[i].ptr = NULL;
  x_posix_mems[i].len = 0;
  if (munmap(p, len) != 0) return x_rt_platform_errno_error(errno);
  return x_ok_unit();
#endif
}

static XVal x_builtin_posix_mem_read(XVal handle_v, XVal off_v, XVal len_v) {
  int64_t handle = x_int_arg(handle_v, "posix.mem_read handle");
  int64_t off = x_int_arg(off_v, "posix.mem_read offset");
  int64_t len = x_int_arg(len_v, "posix.mem_read length");
#ifdef _WIN32
  (void)handle; (void)off; (void)len;
  return x_raw_unsupported("posix.mem_read");
#else
  int i = x_posix_mem_slot(handle);
  if (i < 0) return x_rt_errmsg(4, "posix.mem_read: invalid handle");
  if (off < 0 || len < 0 || (size_t)off > x_posix_mems[i].len || (size_t)len > x_posix_mems[i].len - (size_t)off)
    return x_rt_errmsg(4, "posix.mem_read: range out of bounds");
  return x_ok_bytes((const char *)x_posix_mems[i].ptr + off, (size_t)len);
#endif
}

static XVal x_builtin_posix_mem_write(XVal handle_v, XVal off_v, XVal bytes_v) {
  int64_t handle = x_int_arg(handle_v, "posix.mem_write handle");
  int64_t off = x_int_arg(off_v, "posix.mem_write offset");
#ifdef _WIN32
  (void)handle; (void)off; (void)bytes_v;
  return x_raw_unsupported("posix.mem_write");
#else
  XBuilder *b = x_require_bytes(bytes_v, "posix.mem_write needs Bytes");
  int i = x_posix_mem_slot(handle);
  if (i < 0) return x_rt_errmsg(4, "posix.mem_write: invalid handle");
  if (off < 0 || (size_t)off > x_posix_mems[i].len || b->len > x_posix_mems[i].len - (size_t)off)
    return x_rt_errmsg(4, "posix.mem_write: range out of bounds");
  if (b->len) memcpy((char *)x_posix_mems[i].ptr + off, b->data, b->len);
  return x_ok_int((int64_t)b->len);
#endif
}

static XVal x_builtin_posix_msync(XVal handle_v, XVal off_v, XVal len_v, XVal flags_v) {
#ifdef _WIN32
  (void)handle_v; (void)off_v; (void)len_v; (void)flags_v;
  return x_raw_unsupported("posix.msync");
#else
  int i = x_posix_mem_slot(x_int_arg(handle_v, "posix.msync handle"));
  int64_t off = x_int_arg(off_v, "posix.msync offset");
  int64_t len = x_int_arg(len_v, "posix.msync length");
  int64_t flags = x_int_arg(flags_v, "posix.msync flags");
  if (i < 0 || off < 0 || len < 0 || (size_t)off > x_posix_mems[i].len || (size_t)len > x_posix_mems[i].len - (size_t)off)
    return x_rt_errmsg(4, "posix.msync: invalid handle or range");
  if (msync((char *)x_posix_mems[i].ptr + off, (size_t)len, (int)flags) != 0)
    return x_rt_platform_errno_error(errno);
  return x_ok_unit();
#endif
}

static XVal x_builtin_posix_madvise(XVal handle_v, XVal off_v, XVal len_v, XVal advice_v) {
#ifdef _WIN32
  (void)handle_v; (void)off_v; (void)len_v; (void)advice_v;
  return x_raw_unsupported("posix.madvise");
#else
  int i = x_posix_mem_slot(x_int_arg(handle_v, "posix.madvise handle"));
  int64_t off = x_int_arg(off_v, "posix.madvise offset");
  int64_t len = x_int_arg(len_v, "posix.madvise length");
  int64_t advice = x_int_arg(advice_v, "posix.madvise advice");
  if (i < 0 || off < 0 || len < 0 || (size_t)off > x_posix_mems[i].len || (size_t)len > x_posix_mems[i].len - (size_t)off)
    return x_rt_errmsg(4, "posix.madvise: invalid handle or range");
  if (madvise((char *)x_posix_mems[i].ptr + off, (size_t)len, (int)advice) != 0)
    return x_rt_platform_errno_error(errno);
  return x_ok_unit();
#endif
}

static XVal x_builtin_posix_mprotect(XVal handle_v, XVal off_v, XVal len_v, XVal prot_v) {
#ifdef _WIN32
  (void)handle_v; (void)off_v; (void)len_v; (void)prot_v;
  return x_raw_unsupported("posix.mprotect");
#else
  int i = x_posix_mem_slot(x_int_arg(handle_v, "posix.mprotect handle"));
  int64_t off = x_int_arg(off_v, "posix.mprotect offset");
  int64_t len = x_int_arg(len_v, "posix.mprotect length");
  int64_t prot = x_int_arg(prot_v, "posix.mprotect prot");
  if (i < 0 || off < 0 || len < 0 || (size_t)off > x_posix_mems[i].len || (size_t)len > x_posix_mems[i].len - (size_t)off)
    return x_rt_errmsg(4, "posix.mprotect: invalid handle or range");
  if (mprotect((char *)x_posix_mems[i].ptr + off, (size_t)len, (int)prot) != 0)
    return x_rt_platform_errno_error(errno);
  return x_ok_unit();
#endif
}

static XVal x_builtin_posix_mremap(XVal handle_v, XVal new_size_v) {
#ifdef _WIN32
  (void)handle_v; (void)new_size_v;
  return x_raw_unsupported("posix.mremap");
#else
  int i = x_posix_mem_slot(x_int_arg(handle_v, "posix.mremap handle"));
  int64_t new_size = x_int_arg(new_size_v, "posix.mremap new_size");
  if (i < 0 || new_size <= 0 || new_size > 1073741824LL) return x_rt_errmsg(4, "posix.mremap: invalid handle or size");
#if defined(__linux__) && defined(SYS_mremap) && defined(MREMAP_MAYMOVE)
  errno = 0;
  void *p = (void *)syscall(SYS_mremap, x_posix_mems[i].ptr, x_posix_mems[i].len, (size_t)new_size, (unsigned long)MREMAP_MAYMOVE, NULL);
  if (p == MAP_FAILED) return x_rt_platform_errno_error(errno);
  x_posix_mems[i].ptr = p;
  x_posix_mems[i].len = (size_t)new_size;
  return x_ok_int((int64_t)i + 1);
#else
  return x_raw_unsupported("posix.mremap");
#endif
#endif
}

static XVal x_builtin_posix_mincore(XVal handle_v, XVal off_v, XVal len_v) {
#ifdef _WIN32
  (void)handle_v; (void)off_v; (void)len_v;
  return x_raw_unsupported("posix.mincore");
#else
  int i = x_posix_mem_slot(x_int_arg(handle_v, "posix.mincore handle"));
  int64_t off = x_int_arg(off_v, "posix.mincore offset");
  int64_t len = x_int_arg(len_v, "posix.mincore length");
  if (i < 0 || off < 0 || len <= 0 || (size_t)off > x_posix_mems[i].len || (size_t)len > x_posix_mems[i].len - (size_t)off)
    return x_rt_errmsg(4, "posix.mincore: invalid handle or range");
  long ps = sysconf(_SC_PAGESIZE);
  if (ps <= 0) ps = 4096;
  size_t pages = ((size_t)len + (size_t)ps - 1) / (size_t)ps;
  unsigned char *vec = (unsigned char *)malloc(pages ? pages : 1);
  if (!vec) x_panic("out of memory");
  if (mincore((char *)x_posix_mems[i].ptr + off, (size_t)len, vec) != 0) {
    int err = errno;
    free(vec);
    return x_rt_platform_errno_error(err);
  }
  XVal out = x_ok_bytes((const char *)vec, pages);
  free(vec);
  return out;
#endif
}

static XVal x_builtin_posix_openat(XVal dirfd_v, XVal path_v, XVal flags_v, XVal mode_v) {
#ifdef _WIN32
  (void)dirfd_v; (void)path_v; (void)flags_v; (void)mode_v;
  return x_raw_unsupported("posix.openat");
#else
  int64_t dirfd = x_int_arg(dirfd_v, "posix.openat dirfd");
  char *path = x_rt_cstr_from_xval(path_v, "posix.openat needs a string path");
  int64_t flags = x_int_arg(flags_v, "posix.openat flags");
  int64_t mode = x_int_arg(mode_v, "posix.openat mode");
  errno = 0;
  int fd = openat((int)dirfd, path, (int)flags, (mode_t)mode);
  int err = errno;
  free(path);
  if (fd < 0) return x_rt_platform_errno_error(err ? err : EIO);
  return x_ok_int((int64_t)fd);
#endif
}

static XVal x_builtin_posix_close(XVal fd_v) {
#ifdef _WIN32
  (void)fd_v;
  return x_raw_unsupported("posix.close");
#else
  int fd = (int)x_int_arg(fd_v, "posix.close fd");
  if (close(fd) != 0) return x_rt_platform_errno_error(errno);
  return x_ok_unit();
#endif
}

static XVal x_builtin_posix_read(XVal fd_v, XVal len_v) {
#ifdef _WIN32
  (void)fd_v; (void)len_v;
  return x_raw_unsupported("posix.read");
#else
  int fd = (int)x_int_arg(fd_v, "posix.read fd");
  int64_t len = x_int_arg(len_v, "posix.read length");
  if (len < 0 || len > 1073741824LL) return x_rt_errmsg(4, "posix.read: invalid length");
  char *buf = (char *)malloc((size_t)(len ? len : 1));
  if (!buf) x_panic("out of memory");
  ssize_t got;
  do { got = read(fd, buf, (size_t)len); } while (got < 0 && errno == EINTR);
  if (got < 0) { int err = errno; free(buf); return x_rt_platform_errno_error(err); }
  XVal out = x_ok_bytes(buf, (size_t)got);
  free(buf);
  return out;
#endif
}

static XVal x_builtin_posix_write(XVal fd_v, XVal bytes_v) {
#ifdef _WIN32
  (void)fd_v; (void)bytes_v;
  return x_raw_unsupported("posix.write");
#else
  int fd = (int)x_int_arg(fd_v, "posix.write fd");
  XBuilder *b = x_require_bytes(bytes_v, "posix.write needs Bytes");
  ssize_t done;
  do { done = write(fd, b->data, b->len); } while (done < 0 && errno == EINTR);
  if (done < 0) return x_rt_platform_errno_error(errno);
  return x_ok_int((int64_t)done);
#endif
}

static XVal x_builtin_posix_pread(XVal fd_v, XVal len_v, XVal off_v) {
#ifdef _WIN32
  (void)fd_v; (void)len_v; (void)off_v;
  return x_raw_unsupported("posix.pread");
#else
  int fd = (int)x_int_arg(fd_v, "posix.pread fd");
  int64_t len = x_int_arg(len_v, "posix.pread length");
  int64_t off = x_int_arg(off_v, "posix.pread offset");
  if (len < 0 || len > 1073741824LL || off < 0) return x_rt_errmsg(4, "posix.pread: invalid argument");
  char *buf = (char *)malloc((size_t)(len ? len : 1));
  if (!buf) x_panic("out of memory");
  ssize_t got;
  do { got = pread(fd, buf, (size_t)len, (off_t)off); } while (got < 0 && errno == EINTR);
  if (got < 0) { int err = errno; free(buf); return x_rt_platform_errno_error(err); }
  XVal out = x_ok_bytes(buf, (size_t)got);
  free(buf);
  return out;
#endif
}

static XVal x_builtin_posix_pwrite(XVal fd_v, XVal bytes_v, XVal off_v) {
#ifdef _WIN32
  (void)fd_v; (void)bytes_v; (void)off_v;
  return x_raw_unsupported("posix.pwrite");
#else
  int fd = (int)x_int_arg(fd_v, "posix.pwrite fd");
  XBuilder *b = x_require_bytes(bytes_v, "posix.pwrite needs Bytes");
  int64_t off = x_int_arg(off_v, "posix.pwrite offset");
  if (off < 0) return x_rt_errmsg(4, "posix.pwrite: invalid offset");
  ssize_t done;
  do { done = pwrite(fd, b->data, b->len, (off_t)off); } while (done < 0 && errno == EINTR);
  if (done < 0) return x_rt_platform_errno_error(errno);
  return x_ok_int((int64_t)done);
#endif
}

static XVal x_builtin_posix_fsync(XVal fd_v) {
#ifdef _WIN32
  (void)fd_v; return x_raw_unsupported("posix.fsync");
#else
  if (fsync((int)x_int_arg(fd_v, "posix.fsync fd")) != 0) return x_rt_platform_errno_error(errno);
  return x_ok_unit();
#endif
}

static XVal x_builtin_posix_fdatasync(XVal fd_v) {
#ifdef _WIN32
  (void)fd_v; return x_raw_unsupported("posix.fdatasync");
#else
  int fd = (int)x_int_arg(fd_v, "posix.fdatasync fd");
#ifdef __linux__
  if (fdatasync(fd) != 0) return x_rt_platform_errno_error(errno);
#else
  if (fsync(fd) != 0) return x_rt_platform_errno_error(errno);
#endif
  return x_ok_unit();
#endif
}

static XVal x_builtin_posix_sync(void) {
#ifdef _WIN32
  return x_raw_unsupported("posix.sync");
#else
  sync();
  return x_ok_unit();
#endif
}

static XVal x_builtin_posix_syncfs(XVal fd_v) {
#ifdef _WIN32
  (void)fd_v; return x_raw_unsupported("posix.syncfs");
#else
#if defined(__linux__) && defined(SYS_syncfs)
  if (syscall(SYS_syncfs, (int)x_int_arg(fd_v, "posix.syncfs fd")) != 0)
    return x_rt_platform_errno_error(errno);
  return x_ok_unit();
#else
  (void)fd_v; return x_raw_unsupported("posix.syncfs");
#endif
#endif
}

static XVal x_builtin_posix_kill(XVal pid_v, XVal sig_v) {
#ifdef _WIN32
  (void)pid_v; (void)sig_v; return x_raw_unsupported("posix.kill");
#else
  int64_t pid = x_int_arg(pid_v, "posix.kill pid");
  int64_t sig = x_int_arg(sig_v, "posix.kill signal");
  if (kill((pid_t)pid, (int)sig) != 0) return x_rt_platform_errno_error(errno);
  return x_ok_unit();
#endif
}

static XVal x_builtin_posix_memfd_create(XVal name_v, XVal flags_v) {
#ifdef _WIN32
  (void)name_v; (void)flags_v; return x_raw_unsupported("posix.memfd_create");
#else
  char *name = x_rt_cstr_from_xval(name_v, "posix.memfd_create needs a string name");
  int64_t flags = x_int_arg(flags_v, "posix.memfd_create flags");
#ifdef __linux__
  errno = 0;
  int fd = memfd_create(name, (unsigned int)flags);
  int err = errno;
  free(name);
  if (fd < 0) return x_rt_platform_errno_error(err);
  return x_ok_int((int64_t)fd);
#else
  (void)flags; free(name);
  return x_raw_unsupported("posix.memfd_create");
#endif
#endif
}

static XVal x_builtin_posix_getrlimit(XVal res_v) {
#ifdef _WIN32
  (void)res_v; return x_raw_unsupported("posix.getrlimit");
#else
  int res = (int)x_int_arg(res_v, "posix.getrlimit resource");
  struct rlimit rl;
  if (getrlimit(res, &rl) != 0) return x_rt_platform_errno_error(errno);
  return x_ok_bytes((const char *)&rl, sizeof rl);
#endif
}

static XVal x_builtin_posix_setrlimit(XVal res_v, XVal bytes_v) {
#ifdef _WIN32
  (void)res_v; (void)bytes_v; return x_raw_unsupported("posix.setrlimit");
#else
  int res = (int)x_int_arg(res_v, "posix.setrlimit resource");
  XBuilder *b = x_require_bytes(bytes_v, "posix.setrlimit needs Bytes");
  struct rlimit rl;
  if (b->len < sizeof rl) return x_rt_errmsg(4, "posix.setrlimit: buffer too small");
  memcpy(&rl, b->data, sizeof rl);
  if (setrlimit(res, &rl) != 0) return x_rt_platform_errno_error(errno);
  return x_ok_unit();
#endif
}

static XVal x_builtin_posix_getrusage(XVal who_v) {
#ifdef _WIN32
  (void)who_v; return x_raw_unsupported("posix.getrusage");
#else
  int who = (int)x_int_arg(who_v, "posix.getrusage who");
  struct rusage ru;
  if (getrusage(who, &ru) != 0) return x_rt_platform_errno_error(errno);
  return x_ok_bytes((const char *)&ru, sizeof ru);
#endif
}

static XVal x_builtin_posix_uname(void) {
#ifdef _WIN32
  return x_raw_unsupported("posix.uname");
#else
  struct utsname u;
  if (uname(&u) != 0) return x_rt_platform_errno_error(errno);
  return x_ok_bytes((const char *)&u, sizeof u);
#endif
}

static XVal x_builtin_posix_tcgetattr(XVal fd_v) {
#ifdef _WIN32
  (void)fd_v; return x_raw_unsupported("posix.tcgetattr");
#else
  int fd = (int)x_int_arg(fd_v, "posix.tcgetattr fd");
  struct termios t;
  if (tcgetattr(fd, &t) != 0) return x_rt_platform_errno_error(errno);
  return x_ok_bytes((const char *)&t, sizeof t);
#endif
}

static XVal x_builtin_posix_tcsetattr(XVal fd_v, XVal actions_v, XVal bytes_v) {
#ifdef _WIN32
  (void)fd_v; (void)actions_v; (void)bytes_v; return x_raw_unsupported("posix.tcsetattr");
#else
  int fd = (int)x_int_arg(fd_v, "posix.tcsetattr fd");
  int actions = (int)x_int_arg(actions_v, "posix.tcsetattr actions");
  XBuilder *b = x_require_bytes(bytes_v, "posix.tcsetattr needs Bytes");
  struct termios t;
  if (b->len < sizeof t) return x_rt_errmsg(4, "posix.tcsetattr: buffer too small");
  memcpy(&t, b->data, sizeof t);
  if (tcsetattr(fd, actions, &t) != 0) return x_rt_platform_errno_error(errno);
  return x_ok_unit();
#endif
}

static XVal x_builtin_posix_tcgetpgrp(XVal fd_v) {
#ifdef _WIN32
  (void)fd_v; return x_raw_unsupported("posix.tcgetpgrp");
#else
  pid_t p = tcgetpgrp((int)x_int_arg(fd_v, "posix.tcgetpgrp fd"));
  if (p < 0) return x_rt_platform_errno_error(errno);
  return x_ok_int((int64_t)p);
#endif
}

static XVal x_builtin_posix_tcsetpgrp(XVal fd_v, XVal pgrp_v) {
#ifdef _WIN32
  (void)fd_v; (void)pgrp_v; return x_raw_unsupported("posix.tcsetpgrp");
#else
  int fd = (int)x_int_arg(fd_v, "posix.tcsetpgrp fd");
  int64_t pgrp = x_int_arg(pgrp_v, "posix.tcsetpgrp pgrp");
  if (tcsetpgrp(fd, (pid_t)pgrp) != 0) return x_rt_platform_errno_error(errno);
  return x_ok_unit();
#endif
}

static XVal x_builtin_posix_getpeername(XVal fd_v) {
#ifdef _WIN32
  (void)fd_v; return x_raw_unsupported("posix.getpeername");
#else
  int fd = (int)x_int_arg(fd_v, "posix.getpeername fd");
  unsigned char buf[128];
  socklen_t len = (socklen_t)sizeof buf;
  memset(buf, 0, sizeof buf);
  if (getpeername(fd, (struct sockaddr *)buf, &len) != 0) return x_rt_platform_errno_error(errno);
  return x_ok_bytes((const char *)buf, (size_t)len);
#endif
}

static XVal x_builtin_posix_getsockopt(XVal fd_v, XVal level_v, XVal name_v, XVal max_v) {
#ifdef _WIN32
  (void)fd_v; (void)level_v; (void)name_v; (void)max_v;
  return x_raw_unsupported("posix.getsockopt");
#else
  int fd = (int)x_int_arg(fd_v, "posix.getsockopt fd");
  int level = (int)x_int_arg(level_v, "posix.getsockopt level");
  int name = (int)x_int_arg(name_v, "posix.getsockopt optname");
  int64_t max_len = x_int_arg(max_v, "posix.getsockopt max_len");
  if (max_len < 0 || max_len > 1073741824LL) return x_rt_errmsg(4, "posix.getsockopt: invalid length");
  char *buf = (char *)malloc((size_t)(max_len ? max_len : 1));
  if (!buf) x_panic("out of memory");
  socklen_t len = (socklen_t)max_len;
  if (getsockopt(fd, level, name, buf, &len) != 0) {
    int err = errno;
    free(buf);
    return x_rt_platform_errno_error(err);
  }
  XVal out = x_ok_bytes(buf, (size_t)len);
  free(buf);
  return out;
#endif
}

static XVal x_builtin_posix_setsockopt(XVal fd_v, XVal level_v, XVal name_v, XVal bytes_v) {
#ifdef _WIN32
  (void)fd_v; (void)level_v; (void)name_v; (void)bytes_v;
  return x_raw_unsupported("posix.setsockopt");
#else
  int fd = (int)x_int_arg(fd_v, "posix.setsockopt fd");
  int level = (int)x_int_arg(level_v, "posix.setsockopt level");
  int name = (int)x_int_arg(name_v, "posix.setsockopt optname");
  XBuilder *b = x_require_bytes(bytes_v, "posix.setsockopt needs Bytes");
  if (setsockopt(fd, level, name, b->data, (socklen_t)b->len) != 0)
    return x_rt_platform_errno_error(errno);
  return x_ok_unit();
#endif
}

static XVal x_builtin_posix_poll(XVal fds_v, XVal nfds_v, XVal timeout_v) {
#ifdef _WIN32
  (void)fds_v; (void)nfds_v; (void)timeout_v;
  return x_raw_unsupported("posix.poll");
#else
  XBuilder *b = x_require_bytes(fds_v, "posix.poll needs Bytes of pollfd structs");
  int64_t nfds = x_int_arg(nfds_v, "posix.poll nfds");
  int timeout = (int)x_int_arg(timeout_v, "posix.poll timeout");
  if (nfds < 0 || nfds > 4096) return x_rt_errmsg(4, "posix.poll: invalid nfds");
  size_t need = (size_t)nfds * sizeof(struct pollfd);
  if (b->len < need) return x_rt_errmsg(4, "posix.poll: buffer too small");
  struct pollfd *pfds = (struct pollfd *)malloc(need ? need : 1);
  if (!pfds) x_panic("out of memory");
  if (need) memcpy(pfds, b->data, need);
  int rc;
  do { rc = poll(pfds, (nfds_t)nfds, timeout); } while (rc < 0 && errno == EINTR);
  if (rc < 0) { int err = errno; free(pfds); return x_rt_platform_errno_error(err); }
  XVal out = x_ok_bytes((const char *)pfds, need);
  free(pfds);
  return out;
#endif
}

static XVal x_builtin_posix_sigprocmask(XVal how_v, XVal lo_v, XVal hi_v) {
#ifdef _WIN32
  (void)how_v; (void)lo_v; (void)hi_v;
  return x_raw_unsupported("posix.sigprocmask");
#else
  int how = (int)x_int_arg(how_v, "posix.sigprocmask how");
  uint64_t lo = (uint64_t)x_int_arg(lo_v, "posix.sigprocmask low bits");
  uint64_t hi = (uint64_t)x_int_arg(hi_v, "posix.sigprocmask high bits");
  sigset_t set, old;
  sigemptyset(&set);
  for (int s = 1; s <= 64; s++) {
    bool on = (s <= 32) ? ((lo >> (s - 1)) & 1ULL) != 0 : ((hi >> (s - 33)) & 1ULL) != 0;
    if (on) sigaddset(&set, s);
  }
  if (sigprocmask(how, &set, &old) != 0) return x_rt_platform_errno_error(errno);
  return x_ok_bytes((const char *)&old, sizeof old);
#endif
}

#ifndef _WIN32
static void x_posix_sigaction_stub(int sig) { (void)sig; }
#endif

static XVal x_builtin_posix_sigaction(XVal signum_v, XVal mode_v, XVal flags_v) {
#ifdef _WIN32
  (void)signum_v; (void)mode_v; (void)flags_v;
  return x_raw_unsupported("posix.sigaction");
#else
  int signum = (int)x_int_arg(signum_v, "posix.sigaction signal");
  int64_t mode = x_int_arg(mode_v, "posix.sigaction mode");
  int flags = (int)x_int_arg(flags_v, "posix.sigaction flags");
  struct sigaction sa, old;
  memset(&sa, 0, sizeof sa);
  sigemptyset(&sa.sa_mask);
  if (mode == 0) sa.sa_handler = SIG_DFL;
  else if (mode == 1) sa.sa_handler = SIG_IGN;
  else sa.sa_handler = x_posix_sigaction_stub;
  sa.sa_flags = flags;
  if (sigaction(signum, &sa, &old) != 0) return x_rt_platform_errno_error(errno);
  return x_ok_bytes((const char *)&old, sizeof old);
#endif
}

static XVal x_builtin_posix_signalfd(XVal fd_v, XVal lo_v, XVal hi_v, XVal flags_v) {
#ifdef _WIN32
  (void)fd_v; (void)lo_v; (void)hi_v; (void)flags_v;
  return x_raw_unsupported("posix.signalfd");
#else
  int fd = (int)x_int_arg(fd_v, "posix.signalfd fd");
  uint64_t lo = (uint64_t)x_int_arg(lo_v, "posix.signalfd low bits");
  uint64_t hi = (uint64_t)x_int_arg(hi_v, "posix.signalfd high bits");
  int flags = (int)x_int_arg(flags_v, "posix.signalfd flags");
#ifdef __linux__
  sigset_t set;
  sigemptyset(&set);
  for (int s = 1; s <= 64; s++) {
    bool on = (s <= 32) ? ((lo >> (s - 1)) & 1ULL) != 0 : ((hi >> (s - 33)) & 1ULL) != 0;
    if (on) sigaddset(&set, s);
  }
  errno = 0;
  int out = signalfd(fd, &set, flags);
  if (out < 0) return x_rt_platform_errno_error(errno);
  return x_ok_int((int64_t)out);
#else
  (void)fd; (void)lo; (void)hi; (void)flags;
  return x_raw_unsupported("posix.signalfd");
#endif
#endif
}

static XVal x_builtin_posix_sigaltstack(XVal enable_v, XVal size_v) {
#ifdef _WIN32
  (void)enable_v; (void)size_v;
  return x_raw_unsupported("posix.sigaltstack");
#else
  int64_t enable = x_int_arg(enable_v, "posix.sigaltstack enable");
  int64_t size = x_int_arg(size_v, "posix.sigaltstack size");
  static void *alt_mem = NULL;
  stack_t ss;
  memset(&ss, 0, sizeof ss);
  if (enable == 0) {
    ss.ss_flags = SS_DISABLE;
  } else {
    if (size <= 0) size = 65536;
    if (size < 4096) size = 4096;
    if (alt_mem) free(alt_mem);
    alt_mem = malloc((size_t)size);
    if (!alt_mem) return x_rt_errmsg(10, "posix.sigaltstack: out of memory");
    ss.ss_sp = alt_mem;
    ss.ss_size = (size_t)size;
    ss.ss_flags = 0;
  }
  if (sigaltstack(&ss, NULL) != 0) return x_rt_platform_errno_error(errno);
  return x_ok_unit();
#endif
}

#ifdef _WIN32
static XVal x_builtin_posix_dl_iterate_phdr(void) {
  return x_raw_unsupported("posix.dl_iterate_phdr");
}
#else
typedef struct { char **names; size_t len; size_t cap; } XPhdrNames;
static int x_dl_phdr_cb(struct dl_phdr_info *info, size_t size, void *data) {
  (void)size;
  XPhdrNames *names = (XPhdrNames *)data;
  const char *name = info->dlpi_name ? info->dlpi_name : "";
  if (name[0] == '\0') return 0;
  if (names->len == names->cap) {
    size_t cap = names->cap ? names->cap * 2 : 8;
    char **grown = (char **)realloc(names->names, cap * sizeof(char *));
    if (!grown) return 1;
    names->names = grown;
    names->cap = cap;
  }
  char *copy = (char *)malloc(strlen(name) + 1);
  if (!copy) return 1;
  memcpy(copy, name, strlen(name) + 1);
  names->names[names->len++] = copy;
  return 0;
}
static XVal x_builtin_posix_dl_iterate_phdr(void) {
  XPhdrNames names = {0};
  dl_iterate_phdr(x_dl_phdr_cb, &names);
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal *vals = (XVal *)malloc((names.len ? names.len : 1) * sizeof(XVal));
  if (!vals) x_panic("out of memory");
  for (size_t i = 0; i < names.len; i++) vals[i] = x_make_string(names.names[i], strlen(names.names[i]));
  XVal list = x_make_list((int)names.len, vals);
  XVal out = x_rt_result2(0, list);
  x_gc_suppress = old;
  free(vals);
  for (size_t i = 0; i < names.len; i++) free(names.names[i]);
  free(names.names);
  return out;
}
#endif

static XVal x_builtin_posix_prctl(XVal op_v, XVal a2_v, XVal a3_v, XVal a4_v, XVal a5_v) {
#ifdef _WIN32
  (void)op_v; (void)a2_v; (void)a3_v; (void)a4_v; (void)a5_v;
  return x_raw_unsupported("posix.prctl");
#else
  int op = (int)x_int_arg(op_v, "posix.prctl option");
  unsigned long a2 = (unsigned long)x_int_arg(a2_v, "posix.prctl arg2");
  unsigned long a3 = (unsigned long)x_int_arg(a3_v, "posix.prctl arg3");
  unsigned long a4 = (unsigned long)x_int_arg(a4_v, "posix.prctl arg4");
  unsigned long a5 = (unsigned long)x_int_arg(a5_v, "posix.prctl arg5");
#if defined(__linux__) && defined(SYS_prctl)
  errno = 0;
  long rc = syscall(SYS_prctl, op, a2, a3, a4, a5);
  if (rc == -1) return x_rt_platform_errno_error(errno);
  return x_ok_int((int64_t)rc);
#else
  (void)op; (void)a2; (void)a3; (void)a4; (void)a5;
  return x_raw_unsupported("posix.prctl");
#endif
#endif
}

static XVal x_builtin_posix_ptrace(XVal req_v, XVal pid_v, XVal addr_v, XVal data_v) {
#ifdef _WIN32
  (void)req_v; (void)pid_v; (void)addr_v; (void)data_v;
  return x_raw_unsupported("posix.ptrace");
#else
  int req = (int)x_int_arg(req_v, "posix.ptrace request");
  int64_t pid = x_int_arg(pid_v, "posix.ptrace pid");
  int64_t addr = x_int_arg(addr_v, "posix.ptrace addr");
  int64_t data = x_int_arg(data_v, "posix.ptrace data");
  errno = 0;
  long rc = ptrace((enum __ptrace_request)req, (pid_t)pid, (void *)(intptr_t)addr, (void *)(intptr_t)data);
  if (rc == -1 && errno != 0) return x_rt_platform_errno_error(errno);
  return x_ok_int((int64_t)rc);
#endif
}

static XVal x_builtin_posix_perf_event_open(XVal attr_v, XVal pid_v, XVal cpu_v, XVal group_v, XVal flags_v) {
#ifdef _WIN32
  (void)attr_v; (void)pid_v; (void)cpu_v; (void)group_v; (void)flags_v;
  return x_raw_unsupported("posix.perf_event_open");
#else
#if defined(__linux__) && defined(SYS_perf_event_open)
  XBuilder *b = x_require_bytes(attr_v, "posix.perf_event_open needs Bytes attributes");
  int64_t pid = x_int_arg(pid_v, "posix.perf_event_open pid");
  int64_t cpu = x_int_arg(cpu_v, "posix.perf_event_open cpu");
  int64_t group = x_int_arg(group_v, "posix.perf_event_open group_fd");
  int64_t flags = x_int_arg(flags_v, "posix.perf_event_open flags");
  char *copy = (char *)malloc(b->len ? b->len : 1);
  if (!copy) x_panic("out of memory");
  if (b->len) memcpy(copy, b->data, b->len);
  errno = 0;
  long fd = syscall(SYS_perf_event_open, copy, (pid_t)pid, (int)cpu, (int)group, (unsigned long)flags);
  int err = errno;
  free(copy);
  if (fd < 0) return x_rt_platform_errno_error(err);
  return x_ok_int((int64_t)fd);
#else
  (void)attr_v; (void)pid_v; (void)cpu_v; (void)group_v; (void)flags_v;
  return x_raw_unsupported("posix.perf_event_open");
#endif
#endif
}

static XVal x_builtin_posix_sched_getaffinity(XVal pid_v, XVal len_v) {
#ifdef _WIN32
  (void)pid_v; (void)len_v;
  return x_raw_unsupported("posix.sched_getaffinity");
#else
  int64_t pid = x_int_arg(pid_v, "posix.sched_getaffinity pid");
  int64_t len = x_int_arg(len_v, "posix.sched_getaffinity length");
  if (len <= 0 || len > 65536) return x_rt_errmsg(4, "posix.sched_getaffinity: invalid length");
  unsigned char *buf = (unsigned char *)malloc((size_t)len);
  if (!buf) x_panic("out of memory");
  memset(buf, 0, (size_t)len);
  errno = 0;
  long rc = syscall(SYS_sched_getaffinity, (pid_t)pid, (size_t)len, buf);
  if (rc == -1) { int err = errno; free(buf); return x_rt_platform_errno_error(err); }
  XVal out = x_ok_bytes((const char *)buf, (size_t)len);
  free(buf);
  return out;
#endif
}

#define X_LINUX_URING_SLOTS 16
static struct { int fd; int used; } x_linux_urings[X_LINUX_URING_SLOTS];

static XVal x_builtin_linux_iouring_setup(XVal entries_v) {
#ifdef _WIN32
  (void)entries_v;
  return x_raw_unsupported("linux.io_uring_setup");
#else
#if defined(__linux__) && defined(SYS_io_uring_setup)
  int64_t entries = x_int_arg(entries_v, "io_uring_setup entries");
  if (entries <= 0 || entries > 32768) return x_rt_errmsg(4, "io_uring_setup: invalid entries");
  unsigned char params[256];
  memset(params, 0, sizeof params);
  errno = 0;
  long fd = syscall(SYS_io_uring_setup, (unsigned)entries, params);
  if (fd < 0) return x_rt_platform_errno_error(errno);
  for (int i = 0; i < X_LINUX_URING_SLOTS; i++) {
    if (!x_linux_urings[i].used) {
      x_linux_urings[i].used = 1;
      x_linux_urings[i].fd = (int)fd;
      return x_ok_int((int64_t)i + 1);
    }
  }
  close((int)fd);
  return x_rt_errmsg(10, "io_uring_setup: too many active rings");
#else
  return x_raw_unsupported("linux.io_uring_setup");
#endif
#endif
}

static XVal x_builtin_linux_iouring_enter(XVal handle_v, XVal submit_v, XVal complete_v, XVal flags_v) {
#ifdef _WIN32
  (void)handle_v; (void)submit_v; (void)complete_v; (void)flags_v;
  return x_raw_unsupported("linux.io_uring_enter");
#else
#if defined(__linux__) && defined(SYS_io_uring_enter)
  int64_t handle = x_int_arg(handle_v, "io_uring_enter handle");
  if (handle < 1 || handle > X_LINUX_URING_SLOTS || !x_linux_urings[handle - 1].used)
    return x_rt_errmsg(4, "io_uring_enter: invalid handle");
  unsigned to_submit = (unsigned)x_int_arg(submit_v, "io_uring_enter to_submit");
  unsigned min_complete = (unsigned)x_int_arg(complete_v, "io_uring_enter min_complete");
  unsigned flags = (unsigned)x_int_arg(flags_v, "io_uring_enter flags");
  errno = 0;
  long rc = syscall(SYS_io_uring_enter, x_linux_urings[handle - 1].fd, to_submit, min_complete, flags, NULL, 0);
  if (rc < 0) return x_rt_platform_errno_error(errno);
  return x_ok_int((int64_t)rc);
#else
  return x_raw_unsupported("linux.io_uring_enter");
#endif
#endif
}

static XVal x_builtin_linux_iouring_register(XVal handle_v, XVal op_v, XVal arg_v) {
#ifdef _WIN32
  (void)handle_v; (void)op_v; (void)arg_v;
  return x_raw_unsupported("linux.io_uring_register");
#else
#if defined(__linux__) && defined(SYS_io_uring_register)
  int64_t handle = x_int_arg(handle_v, "io_uring_register handle");
  if (handle < 1 || handle > X_LINUX_URING_SLOTS || !x_linux_urings[handle - 1].used)
    return x_rt_errmsg(4, "io_uring_register: invalid handle");
  unsigned op = (unsigned)x_int_arg(op_v, "io_uring_register opcode");
  unsigned long arg = (unsigned long)x_int_arg(arg_v, "io_uring_register arg");
  errno = 0;
  long rc = syscall(SYS_io_uring_register, x_linux_urings[handle - 1].fd, op, (void *)(uintptr_t)arg, 0);
  if (rc < 0) return x_rt_platform_errno_error(errno);
  return x_ok_int((int64_t)rc);
#else
  return x_raw_unsupported("linux.io_uring_register");
#endif
#endif
}

static XVal x_builtin_linux_iouring_close(XVal handle_v) {
#ifdef _WIN32
  (void)handle_v;
  return x_raw_unsupported("linux.io_uring_close");
#else
  int64_t handle = x_int_arg(handle_v, "io_uring_close handle");
  if (handle < 1 || handle > X_LINUX_URING_SLOTS || !x_linux_urings[handle - 1].used)
    return x_rt_errmsg(4, "io_uring_close: invalid handle");
  close(x_linux_urings[handle - 1].fd);
  x_linux_urings[handle - 1].used = 0;
  return x_ok_unit();
#endif
}

/* ---------------------------- Win32 primitives --------------------- */
static XVal x_builtin_win_get_last_error(void) {
#ifdef _WIN32
  return x_int((int64_t)GetLastError());
#else
  return x_int((int64_t)errno);
#endif
}

static XVal x_builtin_win_set_last_error(XVal code_v) {
  int64_t code = x_int_arg(code_v, "windows.setLastError code");
#ifdef _WIN32
  SetLastError((DWORD)code);
#else
  errno = (int)code;
#endif
  return XV_UNIT;
}

static XVal x_builtin_win_process_heap(void) {
#ifdef _WIN32
  return x_int((int64_t)(uintptr_t)GetProcessHeap());
#else
  return x_int(0);
#endif
}

static XVal x_builtin_win_close_handle(XVal handle_v) {
#ifdef _WIN32
  int64_t h = x_int_arg(handle_v, "windows.CloseHandle handle");
  if (!CloseHandle((HANDLE)(uintptr_t)h)) return x_rt_windows_error(GetLastError());
  return x_ok_unit();
#else
  (void)handle_v;
  return x_raw_unsupported("windows.CloseHandle");
#endif
}

static XVal x_builtin_win_is_processor_feature_present(XVal feature_v) {
  int64_t feature = x_int_arg(feature_v, "windows.IsProcessorFeaturePresent feature");
#ifdef _WIN32
  return x_bool(IsProcessorFeaturePresent((DWORD)feature) != 0);
#else
  (void)feature;
  return x_bool(false);
#endif
}

static XVal x_builtin_win_get_console_mode(XVal handle_v) {
#ifdef _WIN32
  int64_t h = x_int_arg(handle_v, "windows.console.getMode handle");
  DWORD mode = 0;
  if (!GetConsoleMode((HANDLE)(uintptr_t)h, &mode)) return x_rt_windows_error(GetLastError());
  return x_ok_int((int64_t)mode);
#else
  (void)handle_v;
  return x_raw_unsupported("windows.GetConsoleMode");
#endif
}

static XVal x_builtin_win_set_console_mode(XVal handle_v, XVal mode_v) {
#ifdef _WIN32
  int64_t h = x_int_arg(handle_v, "windows.console.setMode handle");
  DWORD mode = (DWORD)x_int_arg(mode_v, "windows.console.setMode mode");
  if (!SetConsoleMode((HANDLE)(uintptr_t)h, mode)) return x_rt_windows_error(GetLastError());
  return x_ok_unit();
#else
  (void)handle_v; (void)mode_v;
  return x_raw_unsupported("windows.SetConsoleMode");
#endif
}

static XVal x_builtin_win_console_cp(XVal output_v) {
#ifdef _WIN32
  bool output = x_rt_bool_val(output_v);
  return x_int((int64_t)(output ? GetConsoleOutputCP() : GetConsoleCP()));
#else
  (void)output_v;
  return x_int(0);
#endif
}

static XVal x_builtin_win_set_console_cp(XVal cp_v, XVal output_v) {
#ifdef _WIN32
  UINT cp = (UINT)x_int_arg(cp_v, "windows.console.setCodePage code page");
  bool output = x_rt_bool_val(output_v);
  BOOL ok = output ? SetConsoleOutputCP(cp) : SetConsoleCP(cp);
  if (!ok) return x_rt_windows_error(GetLastError());
  return x_ok_unit();
#else
  (void)cp_v; (void)output_v;
  return x_raw_unsupported("windows.SetConsoleCP");
#endif
}

static XVal x_builtin_win_set_cursor_position(XVal handle_v, XVal x_v, XVal y_v) {
#ifdef _WIN32
  int64_t h = x_int_arg(handle_v, "windows.console.setCursorPosition handle");
  COORD pos;
  pos.X = (SHORT)x_int_arg(x_v, "windows.console.setCursorPosition x");
  pos.Y = (SHORT)x_int_arg(y_v, "windows.console.setCursorPosition y");
  if (!SetConsoleCursorPosition((HANDLE)(uintptr_t)h, pos)) return x_rt_windows_error(GetLastError());
  return x_ok_unit();
#else
  (void)handle_v; (void)x_v; (void)y_v;
  return x_raw_unsupported("windows.SetConsoleCursorPosition");
#endif
}

static XVal x_builtin_win_set_text_attribute(XVal handle_v, XVal attr_v) {
#ifdef _WIN32
  int64_t h = x_int_arg(handle_v, "windows.console.setTextAttribute handle");
  WORD attr = (WORD)x_int_arg(attr_v, "windows.console.setTextAttribute attribute");
  if (!SetConsoleTextAttribute((HANDLE)(uintptr_t)h, attr)) return x_rt_windows_error(GetLastError());
  return x_ok_unit();
#else
  (void)handle_v; (void)attr_v;
  return x_raw_unsupported("windows.SetConsoleTextAttribute");
#endif
}

static XVal x_builtin_win_fill_console(XVal handle_v, XVal ch_v, XVal attr_v, XVal x_v, XVal y_v, XVal count_v) {
#ifdef _WIN32
  int64_t h = x_int_arg(handle_v, "windows.console.fill handle");
  WCHAR ch = (WCHAR)x_int_arg(ch_v, "windows.console.fill character");
  WORD attr = (WORD)x_int_arg(attr_v, "windows.console.fill attribute");
  (void)attr;
  COORD coord;
  coord.X = (SHORT)x_int_arg(x_v, "windows.console.fill x");
  coord.Y = (SHORT)x_int_arg(y_v, "windows.console.fill y");
  DWORD count = (DWORD)x_int_arg(count_v, "windows.console.fill count");
  DWORD written = 0;
  if (!FillConsoleOutputCharacterW((HANDLE)(uintptr_t)h, ch, count, coord, &written))
    return x_rt_windows_error(GetLastError());
  return x_ok_int((int64_t)written);
#else
  (void)handle_v; (void)ch_v; (void)attr_v; (void)x_v; (void)y_v; (void)count_v;
  return x_raw_unsupported("windows.FillConsoleOutputCharacter");
#endif
}

static XVal x_builtin_win_write_console(XVal handle_v, XVal text_v) {
#ifdef _WIN32
  int64_t h = x_int_arg(handle_v, "windows.console.write handle");
  char *utf8 = x_rt_cstr_from_xval(text_v, "windows.console.write needs a string");
  int wn = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, utf8, -1, NULL, 0);
  if (wn <= 0) { free(utf8); return x_rt_errmsg(4, "windows.console.write: invalid UTF-8"); }
  wchar_t *w = (wchar_t *)malloc((size_t)wn * sizeof(wchar_t));
  if (!w) x_panic("out of memory");
  MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, utf8, -1, w, wn);
  free(utf8);
  DWORD written = 0;
  BOOL ok = WriteConsoleW((HANDLE)(uintptr_t)h, w, (DWORD)(wn - 1), &written, NULL);
  DWORD err = ok ? 0 : GetLastError();
  free(w);
  if (!ok) return x_rt_windows_error(err);
  return x_ok_int((int64_t)written);
#else
  (void)handle_v; (void)text_v;
  return x_raw_unsupported("windows.WriteConsole");
#endif
}

static XVal x_builtin_win_read_console(XVal handle_v, XVal max_v) {
#ifdef _WIN32
  int64_t h = x_int_arg(handle_v, "windows.console.read handle");
  int64_t max_chars = x_int_arg(max_v, "windows.console.read max chars");
  if (max_chars <= 0 || max_chars > 1048576) return x_rt_errmsg(4, "windows.console.read: invalid count");
  wchar_t *w = (wchar_t *)malloc((size_t)max_chars * sizeof(wchar_t));
  if (!w) x_panic("out of memory");
  DWORD got = 0;
  BOOL ok = ReadConsoleW((HANDLE)(uintptr_t)h, w, (DWORD)max_chars, &got, NULL);
  DWORD err = ok ? 0 : GetLastError();
  if (!ok) { free(w); return x_rt_windows_error(err); }
  int n = WideCharToMultiByte(CP_UTF8, 0, w, (int)got, NULL, 0, NULL, NULL);
  char *utf8 = (char *)malloc((size_t)(n > 0 ? n : 1));
  if (!utf8) x_panic("out of memory");
  if (n > 0) WideCharToMultiByte(CP_UTF8, 0, w, (int)got, utf8, n, NULL, NULL);
  free(w);
  XVal out = x_ok_bytes(utf8, (size_t)(n > 0 ? n : 0));
  free(utf8);
  return out;
#else
  (void)handle_v; (void)max_v;
  return x_raw_unsupported("windows.ReadConsole");
#endif
}

static XVal x_builtin_win_volume_label(XVal root_v) {
#ifdef _WIN32
  char *root = x_rt_cstr_from_xval(root_v, "windows.volumeLabel needs a string path");
  wchar_t *wroot = x_rt_wide_from_utf8(root);
  free(root);
  if (!wroot) return x_rt_errmsg(4, "windows.volumeLabel: invalid UTF-8 path");
  wchar_t label[261];
  DWORD serial = 0, maxlen = 0, flags = 0;
  BOOL ok = GetVolumeInformationW(wroot, label, 261, &serial, &maxlen, &flags, NULL, 0);
  DWORD err = ok ? 0 : GetLastError();
  free(wroot);
  if (!ok) return x_rt_windows_error(err);
  char *utf8 = x_rt_utf8_from_wide(label);
  if (!utf8) return x_rt_errmsg(10, "windows.volumeLabel: conversion failed");
  XVal out = x_rt_result2(0, x_make_string(utf8, strlen(utf8)));
  free(utf8);
  return out;
#else
  (void)root_v;
  return x_raw_unsupported("windows.GetVolumeInformation");
#endif
}

static XVal x_builtin_win_rename(XVal handle_v, XVal name_v, XVal replace_v) {
#ifdef _WIN32
  int64_t h = x_int_arg(handle_v, "windows.rename handle");
  char *name = x_rt_cstr_from_xval(name_v, "windows.rename needs a string name");
  bool replace = x_rt_bool_val(replace_v);
  wchar_t *wname = x_rt_wide_from_utf8(name);
  free(name);
  if (!wname) return x_rt_errmsg(4, "windows.rename: invalid UTF-8 name");
  size_t chars = wcslen(wname);
  size_t bytes = sizeof(FILE_RENAME_INFO) + chars * sizeof(wchar_t) + sizeof(wchar_t);
  FILE_RENAME_INFO *info = (FILE_RENAME_INFO *)calloc(1, bytes);
  if (!info) x_panic("out of memory");
  info->ReplaceIfExists = replace ? TRUE : FALSE;
  info->RootDirectory = NULL;
  info->FileNameLength = (DWORD)(chars * sizeof(wchar_t));
  memcpy(info->FileName, wname, chars * sizeof(wchar_t));
  free(wname);
  BOOL ok = SetFileInformationByHandle((HANDLE)(uintptr_t)h, FileRenameInfo, info, (DWORD)bytes);
  DWORD err = ok ? 0 : GetLastError();
  free(info);
  if (!ok) return x_rt_windows_error(err);
  return x_ok_unit();
#else
  (void)handle_v; (void)name_v; (void)replace_v;
  return x_raw_unsupported("windows.SetFileInformationByHandle");
#endif
}

static XVal x_builtin_win_file_info(XVal handle_v, XVal class_v, XVal size_v) {
#ifdef _WIN32
  int64_t h = x_int_arg(handle_v, "windows.fileInfo handle");
  int64_t cls = x_int_arg(class_v, "windows.fileInfo class");
  int64_t size = x_int_arg(size_v, "windows.fileInfo size");
  if (size <= 0 || size > 1048576) return x_rt_errmsg(4, "windows.fileInfo: invalid size");
  char *buf = (char *)malloc((size_t)size);
  if (!buf) x_panic("out of memory");
  BOOL ok = GetFileInformationByHandleEx((HANDLE)(uintptr_t)h, (FILE_INFO_BY_HANDLE_CLASS)cls, buf, (DWORD)size);
  DWORD err = ok ? 0 : GetLastError();
  if (!ok) { free(buf); return x_rt_windows_error(err); }
  XVal out = x_ok_bytes(buf, (size_t)size);
  free(buf);
  return out;
#else
  (void)handle_v; (void)class_v; (void)size_v;
  return x_raw_unsupported("windows.GetFileInformationByHandleEx");
#endif
}

static XVal x_builtin_win_pipe_wait(XVal name_v, XVal timeout_v) {
#ifdef _WIN32
  char *name = x_rt_cstr_from_xval(name_v, "windows.pipeWait needs a string name");
  wchar_t *wname = x_rt_wide_from_utf8(name);
  free(name);
  if (!wname) return x_rt_errmsg(4, "windows.pipeWait: invalid UTF-8 name");
  DWORD timeout = (DWORD)x_int_arg(timeout_v, "windows.pipeWait timeout");
  BOOL ok = WaitNamedPipeW(wname, timeout);
  DWORD err = ok ? 0 : GetLastError();
  free(wname);
  if (!ok) return x_rt_windows_error(err);
  return x_ok_unit();
#else
  (void)name_v; (void)timeout_v;
  return x_raw_unsupported("windows.WaitNamedPipe");
#endif
}

static XVal x_builtin_win_get_regs(void) {
#ifdef _WIN32
  CONTEXT ctx;
  memset(&ctx, 0, sizeof ctx);
  RtlCaptureContext(&ctx);
  int64_t regs[17];
#if defined(_WIN64)
  regs[0] = (int64_t)ctx.Rax; regs[1] = (int64_t)ctx.Rbx; regs[2] = (int64_t)ctx.Rcx;
  regs[3] = (int64_t)ctx.Rdx; regs[4] = (int64_t)ctx.Rsi; regs[5] = (int64_t)ctx.Rdi;
  regs[6] = (int64_t)ctx.Rbp; regs[7] = (int64_t)ctx.Rsp; regs[8] = (int64_t)ctx.R8;
  regs[9] = (int64_t)ctx.R9; regs[10] = (int64_t)ctx.R10; regs[11] = (int64_t)ctx.R11;
  regs[12] = (int64_t)ctx.R12; regs[13] = (int64_t)ctx.R13; regs[14] = (int64_t)ctx.R14;
  regs[15] = (int64_t)ctx.R15; regs[16] = (int64_t)ctx.Rip;
#else
  memset(regs, 0, sizeof regs);
  regs[0] = (int64_t)ctx.Eax; regs[1] = (int64_t)ctx.Ebx; regs[2] = (int64_t)ctx.Ecx;
  regs[3] = (int64_t)ctx.Edx; regs[4] = (int64_t)ctx.Esi; regs[5] = (int64_t)ctx.Edi;
  regs[6] = (int64_t)ctx.Ebp; regs[7] = (int64_t)ctx.Esp; regs[16] = (int64_t)ctx.Eip;
#endif
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal *vals = (XVal *)malloc(17 * sizeof(XVal));
  if (!vals) x_panic("out of memory");
  for (int i = 0; i < 17; i++) vals[i] = x_int(regs[i]);
  XVal list = x_make_list(17, vals);
  XVal out = x_rt_result2(0, list);
  x_gc_suppress = old;
  free(vals);
  return out;
#else
  return x_raw_unsupported("windows.getRegs");
#endif
}

static XVal x_builtin_win_peb(void) {
#ifdef _WIN32
  void *p = NULL;
#if defined(_MSC_VER)
#if defined(_WIN64)
  p = (void *)(uintptr_t)__readgsqword(0x60);
#else
  p = (void *)(uintptr_t)__readfsdword(0x30);
#endif
#elif defined(__x86_64__) || defined(__amd64__)
  __asm__ volatile("movq %%gs:0x60, %0" : "=r"(p));
#elif defined(__i386__)
  __asm__ volatile("movl %%fs:0x30, %0" : "=r"(p));
#endif
  return x_int((int64_t)(uintptr_t)p);
#else
  return x_int(0);
#endif
}

static XVal x_builtin_win_teb(void) {
#ifdef _WIN32
  void *p = NULL;
#if defined(_MSC_VER)
#if defined(_WIN64)
  p = (void *)(uintptr_t)__readgsqword(0x30);
#else
  p = (void *)(uintptr_t)__readfsdword(0x18);
#endif
#elif defined(__x86_64__) || defined(__amd64__)
  __asm__ volatile("movq %%gs:0x30, %0" : "=r"(p));
#elif defined(__i386__)
  __asm__ volatile("movl %%fs:0x18, %0" : "=r"(p));
#endif
  return x_int((int64_t)(uintptr_t)p);
#else
  return x_int(0);
#endif
}

static XVal x_builtin_win_system_directory(void) {
#ifdef _WIN32
  wchar_t buf[520];
  UINT n = GetSystemDirectoryW(buf, 520);
  if (n == 0 || n >= 520) return x_rt_windows_error(GetLastError());
  char *utf8 = x_rt_utf8_from_wide(buf);
  if (!utf8) return x_rt_errmsg(10, "windows.systemDirectory: conversion failed");
  XVal out = x_rt_result2(0, x_make_string(utf8, strlen(utf8)));
  free(utf8);
  return out;
#else
  return x_raw_unsupported("windows.GetSystemDirectory");
#endif
}

static XVal x_builtin_win_reg_query(XVal subkey_v, XVal value_v) {
#ifdef _WIN32
  char *subkey = x_rt_cstr_from_xval(subkey_v, "windows.registry.query needs a string subkey");
  char *value = x_rt_cstr_from_xval(value_v, "windows.registry.query needs a string value name");
  wchar_t *wsub = x_rt_wide_from_utf8(subkey);
  wchar_t *wval = x_rt_wide_from_utf8(value);
  free(subkey); free(value);
  if (!wsub || !wval) { free(wsub); free(wval); return x_rt_errmsg(4, "windows.registry.query: invalid UTF-8"); }
  DWORD got = 0;
  LONG rc = RegGetValueW(HKEY_LOCAL_MACHINE, wsub, wval, RRF_RT_ANY, NULL, NULL, &got);
  if (rc != ERROR_SUCCESS) { DWORD e = (DWORD)rc; free(wsub); free(wval); return x_rt_windows_error(e); }
  unsigned char *data = (unsigned char *)malloc(got ? got : 1);
  if (!data) x_panic("out of memory");
  rc = RegGetValueW(HKEY_LOCAL_MACHINE, wsub, wval, RRF_RT_ANY, NULL, data, &got);
  DWORD err = (DWORD)rc;
  free(wsub); free(wval);
  if (err != ERROR_SUCCESS) { free(data); return x_rt_windows_error(err); }
  XVal out = x_ok_bytes((const char *)data, (size_t)got);
  free(data);
  return out;
#else
  (void)subkey_v; (void)value_v;
  return x_raw_unsupported("windows.registry.query");
#endif
}


/* ---- CPU feature detection (raw CPUID/auxv; no external dependency) ---- */
#if defined(_MSC_VER) && !defined(__clang__)
#include <intrin.h>
#endif

#ifdef __linux__
extern unsigned long getauxval(unsigned long type);
#ifndef AT_HWCAP
#define AT_HWCAP 16
#endif
#ifndef AT_HWCAP2
#define AT_HWCAP2 26
#endif
#endif

static int x_cpu_name_eq(const char *name, const char *feat) {
  for (;;) {
    while (*name == '_' || *name == '-') name++;
    while (*feat == '_' || *feat == '-') feat++;
    char a = *name, b = *feat;
    if (a >= 'A' && a <= 'Z') a = (char)(a + 32);
    if (b >= 'A' && b <= 'Z') b = (char)(b + 32);
    if (a != b) return 0;
    if (a == 0) return 1;
    name++; feat++;
  }
}

#if defined(__x86_64__) || defined(__i386__) || defined(_M_X64) || defined(_M_IX86)
static void x_cpu_cpuid(uint32_t leaf, uint32_t sub, uint32_t *oa, uint32_t *ob, uint32_t *oc, uint32_t *od) {
#if defined(_MSC_VER) && !defined(__clang__)
  int regs[4];
  __cpuidex(regs, (int)leaf, (int)sub);
  *oa = (uint32_t)regs[0]; *ob = (uint32_t)regs[1];
  *oc = (uint32_t)regs[2]; *od = (uint32_t)regs[3];
#else
  uint32_t a, b, c, d;
#if defined(__i386__) && !defined(__x86_64__) && defined(__PIC__)
  __asm__ volatile("xchgl %%ebx, %1\n\tcpuid\n\txchgl %%ebx, %1"
      : "=a"(a), "=r"(b), "=c"(c), "=d"(d) : "a"(leaf), "c"(sub) : "memory");
#else
  __asm__ volatile("cpuid"
      : "=a"(a), "=b"(b), "=c"(c), "=d"(d) : "a"(leaf), "c"(sub) : "memory");
#endif
  *oa = a; *ob = b; *oc = c; *od = d;
#endif
}

static uint64_t x_cpu_xgetbv0(void) {
#if defined(_MSC_VER) && !defined(__clang__)
  return (uint64_t)_xgetbv(0);
#else
  uint32_t a, d;
  __asm__ volatile("xgetbv" : "=a"(a), "=d"(d) : "c"(0));
  return ((uint64_t)d << 32) | (uint64_t)a;
#endif
}

typedef struct {
  uint32_t max_basic, max_ext;
  uint32_t l1a, l1b, l1c, l1d;
  uint32_t l7a, l7b, l7c, l7d;
  uint32_t l7_1a, l7_1b, l7_1c, l7_1d;
  uint32_t ext1a, ext1b, ext1c, ext1d;
  uint32_t ext8b;
  uint32_t lda;
  uint32_t l14b, l19b;
  uint32_t avx10_ver;
  int has_avx10;
  uint64_t xcr0;
  int avx_save, avx512_save, amx_save, apx_save;
} XCpuInfo;

static void x_cpu_collect(XCpuInfo *ci) {
  memset(ci, 0, sizeof(*ci));
  uint32_t a, b, c, d;
  x_cpu_cpuid(0, 0, &a, &b, &c, &d);
  ci->max_basic = a;
  if (ci->max_basic >= 1) {
    x_cpu_cpuid(1, 0, &a, &b, &c, &d);
    ci->l1a = a; ci->l1b = b; ci->l1c = c; ci->l1d = d;
  }
  int has_xsave = (ci->l1c >> 27) & 1u;
  int has_avx = (ci->l1c >> 28) & 1u;
  if (has_xsave && has_avx) ci->xcr0 = x_cpu_xgetbv0();
  ci->avx_save = ((ci->xcr0 & 0x6u) == 0x6u);
  ci->avx512_save = ci->avx_save && ((ci->xcr0 & 0xE6u) == 0xE6u);
  ci->amx_save = ((ci->xcr0 & 0x60000u) == 0x60000u);
  ci->apx_save = (ci->xcr0 & 0x80000u) != 0;
  if (ci->max_basic >= 7) {
    x_cpu_cpuid(7, 0, &a, &b, &c, &d);
    ci->l7a = a; ci->l7b = b; ci->l7c = c; ci->l7d = d;
    if (a >= 1) {
      x_cpu_cpuid(7, 1, &a, &b, &c, &d);
      ci->l7_1a = a; ci->l7_1b = b; ci->l7_1c = c; ci->l7_1d = d;
    }
  }
  x_cpu_cpuid(0x80000000u, 0, &a, &b, &c, &d);
  ci->max_ext = a;
  if (ci->max_ext >= 0x80000001u) {
    x_cpu_cpuid(0x80000001u, 0, &a, &b, &c, &d);
    ci->ext1a = a; ci->ext1b = b; ci->ext1c = c; ci->ext1d = d;
  }
  if (ci->max_ext >= 0x80000008u) {
    x_cpu_cpuid(0x80000008u, 0, &a, &b, &c, &d);
    ci->ext8b = b;
  }
  if (ci->max_basic >= 0xD && ci->avx_save) {
    x_cpu_cpuid(0xD, 1, &a, &b, &c, &d);
    ci->lda = a;
  }
  if (ci->max_basic >= 0x14) {
    x_cpu_cpuid(0x14, 0, &a, &b, &c, &d);
    ci->l14b = b;
  }
  if (ci->max_basic >= 0x19) {
    x_cpu_cpuid(0x19, 0, &a, &b, &c, &d);
    ci->l19b = b;
  }
  if (ci->max_basic >= 0x24) {
    x_cpu_cpuid(0x24, 0, &a, &b, &c, &d);
    ci->avx10_ver = b & 0xffu;
    ci->has_avx10 = (ci->l7_1d >> 19) & 1u;
  }
}

#define X_CPU_BIT(v, bit) (((v) >> (bit)) & 1u)
#define X_CPU_FEAT(n, expr) if (x_cpu_name_eq(name, n)) return (expr)

static int x_cpu_lookup_x86(const char *name) {
  XCpuInfo ci;
  x_cpu_collect(&ci);
  const uint32_t l1c = ci.l1c, l1d = ci.l1d, l7b = ci.l7b, l7c = ci.l7c, l7d = ci.l7d;
  const uint32_t l71a = ci.l7_1a, l71d = ci.l7_1d, e1c = ci.ext1c, e1d = ci.ext1d;
  const int avx = ci.avx_save, avx512 = ci.avx512_save, amx = ci.amx_save;
  /* leaf 1 EDX */
  X_CPU_FEAT("fpu", X_CPU_BIT(l1d, 0));
  X_CPU_FEAT("vme", X_CPU_BIT(l1d, 1));
  X_CPU_FEAT("de", X_CPU_BIT(l1d, 2));
  X_CPU_FEAT("pse", X_CPU_BIT(l1d, 3));
  X_CPU_FEAT("tsc", X_CPU_BIT(l1d, 4));
  X_CPU_FEAT("msr", X_CPU_BIT(l1d, 5));
  X_CPU_FEAT("pae", X_CPU_BIT(l1d, 6));
  X_CPU_FEAT("mce", X_CPU_BIT(l1d, 7));
  X_CPU_FEAT("cx8", X_CPU_BIT(l1d, 8));
  X_CPU_FEAT("cmpxchg8b", X_CPU_BIT(l1d, 8));
  X_CPU_FEAT("apic", X_CPU_BIT(l1d, 9));
  X_CPU_FEAT("sep", X_CPU_BIT(l1d, 11));
  X_CPU_FEAT("mtrr", X_CPU_BIT(l1d, 12));
  X_CPU_FEAT("pge", X_CPU_BIT(l1d, 13));
  X_CPU_FEAT("mca", X_CPU_BIT(l1d, 14));
  X_CPU_FEAT("cmov", X_CPU_BIT(l1d, 15));
  X_CPU_FEAT("pat", X_CPU_BIT(l1d, 16));
  X_CPU_FEAT("pse36", X_CPU_BIT(l1d, 17));
  X_CPU_FEAT("psn", X_CPU_BIT(l1d, 18));
  X_CPU_FEAT("clfsh", X_CPU_BIT(l1d, 19));
  X_CPU_FEAT("ds", X_CPU_BIT(l1d, 21));
  X_CPU_FEAT("acpi", X_CPU_BIT(l1d, 22));
  X_CPU_FEAT("mmx", X_CPU_BIT(l1d, 23));
  X_CPU_FEAT("fxsr", X_CPU_BIT(l1d, 24));
  X_CPU_FEAT("sse", X_CPU_BIT(l1d, 25));
  X_CPU_FEAT("sse2", X_CPU_BIT(l1d, 26));
  X_CPU_FEAT("ss", X_CPU_BIT(l1d, 27));
  X_CPU_FEAT("htt", X_CPU_BIT(l1d, 28));
  X_CPU_FEAT("tm", X_CPU_BIT(l1d, 29));
  X_CPU_FEAT("ia64", X_CPU_BIT(l1d, 30));
  X_CPU_FEAT("pbe", X_CPU_BIT(l1d, 31));
  /* leaf 1 ECX */
  X_CPU_FEAT("sse3", X_CPU_BIT(l1c, 0));
  X_CPU_FEAT("pni", X_CPU_BIT(l1c, 0));
  X_CPU_FEAT("pclmul", X_CPU_BIT(l1c, 1));
  X_CPU_FEAT("pclmulqdq", X_CPU_BIT(l1c, 1));
  X_CPU_FEAT("dtes64", X_CPU_BIT(l1c, 2));
  X_CPU_FEAT("monitor", X_CPU_BIT(l1c, 3));
  X_CPU_FEAT("ds_cpl", X_CPU_BIT(l1c, 4));
  X_CPU_FEAT("vmx", X_CPU_BIT(l1c, 5));
  X_CPU_FEAT("smx", X_CPU_BIT(l1c, 6));
  X_CPU_FEAT("est", X_CPU_BIT(l1c, 7));
  X_CPU_FEAT("tm2", X_CPU_BIT(l1c, 8));
  X_CPU_FEAT("ssse3", X_CPU_BIT(l1c, 9));
  X_CPU_FEAT("cnxt_id", X_CPU_BIT(l1c, 10));
  X_CPU_FEAT("sdbg", X_CPU_BIT(l1c, 11));
  X_CPU_FEAT("fma", X_CPU_BIT(l1c, 12) && avx);
  X_CPU_FEAT("cx16", X_CPU_BIT(l1c, 13));
  X_CPU_FEAT("cmpxchg16b", X_CPU_BIT(l1c, 13));
  X_CPU_FEAT("xtpr", X_CPU_BIT(l1c, 14));
  X_CPU_FEAT("pdcm", X_CPU_BIT(l1c, 15));
  X_CPU_FEAT("pcid", X_CPU_BIT(l1c, 17));
  X_CPU_FEAT("dca", X_CPU_BIT(l1c, 18));
  X_CPU_FEAT("sse4.1", X_CPU_BIT(l1c, 19));
  X_CPU_FEAT("sse4_1", X_CPU_BIT(l1c, 19));
  X_CPU_FEAT("sse4.2", X_CPU_BIT(l1c, 20));
  X_CPU_FEAT("sse4_2", X_CPU_BIT(l1c, 20));
  X_CPU_FEAT("x2apic", X_CPU_BIT(l1c, 21));
  X_CPU_FEAT("movbe", X_CPU_BIT(l1c, 22));
  X_CPU_FEAT("popcnt", X_CPU_BIT(l1c, 23));
  X_CPU_FEAT("tsc_deadline", X_CPU_BIT(l1c, 24));
  X_CPU_FEAT("aes", X_CPU_BIT(l1c, 25));
  X_CPU_FEAT("xsave", X_CPU_BIT(l1c, 26) && avx);
  X_CPU_FEAT("osxsave", X_CPU_BIT(l1c, 27));
  X_CPU_FEAT("avx", avx);
  X_CPU_FEAT("f16c", X_CPU_BIT(l1c, 29) && avx);
  X_CPU_FEAT("rdrand", X_CPU_BIT(l1c, 30));
  X_CPU_FEAT("rdrnd", X_CPU_BIT(l1c, 30));
  X_CPU_FEAT("hypervisor", X_CPU_BIT(l1c, 31));
  /* extended leaf 0x80000001 */
  X_CPU_FEAT("sahf", X_CPU_BIT(e1c, 0));
  X_CPU_FEAT("lzcnt", X_CPU_BIT(e1c, 5));
  X_CPU_FEAT("abm", X_CPU_BIT(e1c, 5));
  X_CPU_FEAT("sse4a", X_CPU_BIT(e1c, 6));
  X_CPU_FEAT("prfchw", X_CPU_BIT(e1c, 8));
  X_CPU_FEAT("xop", X_CPU_BIT(e1c, 11) && avx);
  X_CPU_FEAT("lwp", X_CPU_BIT(e1c, 15));
  X_CPU_FEAT("fma4", X_CPU_BIT(e1c, 16) && avx);
  X_CPU_FEAT("tbm", X_CPU_BIT(e1c, 21));
  X_CPU_FEAT("mwaitx", X_CPU_BIT(e1c, 29));
  X_CPU_FEAT("64bit", X_CPU_BIT(e1d, 29));
  X_CPU_FEAT("lm", X_CPU_BIT(e1d, 29));
  X_CPU_FEAT("syscall", X_CPU_BIT(e1d, 11));
  X_CPU_FEAT("nx", X_CPU_BIT(e1d, 20));
  X_CPU_FEAT("pdpe1gb", X_CPU_BIT(e1d, 26));
  X_CPU_FEAT("rdtscp", X_CPU_BIT(e1d, 27));
  /* extended leaf 0x80000008 */
  X_CPU_FEAT("clzero", X_CPU_BIT(ci.ext8b, 0));
  X_CPU_FEAT("rdpru", X_CPU_BIT(ci.ext8b, 4));
  X_CPU_FEAT("wbnoinvd", X_CPU_BIT(ci.ext8b, 9));
  if (ci.max_ext < 0x80000001u) return 0;
  /* leaf 7 subleaf 0 EDX */
  X_CPU_FEAT("avx512_4vnniw", X_CPU_BIT(l7d, 2));
  X_CPU_FEAT("avx512_4fmaps", X_CPU_BIT(l7d, 3));
  X_CPU_FEAT("fsrm", X_CPU_BIT(l7d, 4));
  X_CPU_FEAT("uintr", X_CPU_BIT(l7d, 5));
  X_CPU_FEAT("avx512vp2intersect", X_CPU_BIT(l7d, 8) && avx512);
  X_CPU_FEAT("md_clear", X_CPU_BIT(l7d, 10));
  X_CPU_FEAT("serialize", X_CPU_BIT(l7d, 14));
  X_CPU_FEAT("tsxldtrk", X_CPU_BIT(l7d, 16));
  X_CPU_FEAT("pconfig", X_CPU_BIT(l7d, 18));
  X_CPU_FEAT("amx_bf16", X_CPU_BIT(l7d, 22) && amx);
  X_CPU_FEAT("amx-bf16", X_CPU_BIT(l7d, 22) && amx);
  X_CPU_FEAT("avx512fp16", X_CPU_BIT(l7d, 23) && avx512);
  X_CPU_FEAT("amx_tile", X_CPU_BIT(l7d, 24) && amx);
  X_CPU_FEAT("amx-tile", X_CPU_BIT(l7d, 24) && amx);
  X_CPU_FEAT("amx_int8", X_CPU_BIT(l7d, 25) && amx);
  X_CPU_FEAT("amx-int8", X_CPU_BIT(l7d, 25) && amx);
  /* leaf 7 subleaf 0 EBX */
  X_CPU_FEAT("fsgsbase", X_CPU_BIT(l7b, 0));
  X_CPU_FEAT("sgx", X_CPU_BIT(l7b, 2));
  X_CPU_FEAT("bmi1", X_CPU_BIT(l7b, 3));
  X_CPU_FEAT("bmi", X_CPU_BIT(l7b, 3));
  X_CPU_FEAT("avx2", X_CPU_BIT(l7b, 5) && avx);
  X_CPU_FEAT("smep", X_CPU_BIT(l7b, 7));
  X_CPU_FEAT("bmi2", X_CPU_BIT(l7b, 8));
  X_CPU_FEAT("erms", X_CPU_BIT(l7b, 9));
  X_CPU_FEAT("invpcid", X_CPU_BIT(l7b, 10));
  X_CPU_FEAT("rtm", X_CPU_BIT(l7b, 11));
  X_CPU_FEAT("tsx", X_CPU_BIT(l7b, 11));
  X_CPU_FEAT("mpx", X_CPU_BIT(l7b, 14));
  X_CPU_FEAT("avx512f", X_CPU_BIT(l7b, 16) && avx512);
  X_CPU_FEAT("avx512dq", X_CPU_BIT(l7b, 17) && avx512);
  X_CPU_FEAT("rdseed", X_CPU_BIT(l7b, 18));
  X_CPU_FEAT("adx", X_CPU_BIT(l7b, 19));
  X_CPU_FEAT("smap", X_CPU_BIT(l7b, 20));
  X_CPU_FEAT("avx512ifma", X_CPU_BIT(l7b, 21) && avx512);
  X_CPU_FEAT("clflushopt", X_CPU_BIT(l7b, 23));
  X_CPU_FEAT("clwb", X_CPU_BIT(l7b, 24));
  X_CPU_FEAT("avx512pf", X_CPU_BIT(l7b, 26) && avx512);
  X_CPU_FEAT("avx512er", X_CPU_BIT(l7b, 27) && avx512);
  X_CPU_FEAT("avx512cd", X_CPU_BIT(l7b, 28) && avx512);
  X_CPU_FEAT("sha", X_CPU_BIT(l7b, 29));
  X_CPU_FEAT("avx512bw", X_CPU_BIT(l7b, 30) && avx512);
  X_CPU_FEAT("avx512vl", X_CPU_BIT(l7b, 31) && avx512);
  /* leaf 7 subleaf 0 ECX */
  X_CPU_FEAT("prefetchwt1", X_CPU_BIT(l7c, 0));
  X_CPU_FEAT("avx512vbmi", X_CPU_BIT(l7c, 1) && avx512);
  X_CPU_FEAT("umip", X_CPU_BIT(l7c, 2));
  X_CPU_FEAT("pku", X_CPU_BIT(l7c, 4));
  X_CPU_FEAT("waitpkg", X_CPU_BIT(l7c, 5));
  X_CPU_FEAT("avx512vbmi2", X_CPU_BIT(l7c, 6) && avx512);
  X_CPU_FEAT("shstk", X_CPU_BIT(l7c, 7));
  X_CPU_FEAT("cet_ss", X_CPU_BIT(l7c, 7));
  X_CPU_FEAT("gfni", X_CPU_BIT(l7c, 8));
  X_CPU_FEAT("vaes", X_CPU_BIT(l7c, 9) && avx);
  X_CPU_FEAT("vpclmulqdq", X_CPU_BIT(l7c, 10) && avx);
  X_CPU_FEAT("avx512vnni", X_CPU_BIT(l7c, 11) && avx512);
  X_CPU_FEAT("avx512bitalg", X_CPU_BIT(l7c, 12) && avx512);
  X_CPU_FEAT("avx512vpopcntdq", X_CPU_BIT(l7c, 14) && avx512);
  X_CPU_FEAT("rdpid", X_CPU_BIT(l7c, 22));
  X_CPU_FEAT("kl", X_CPU_BIT(l7c, 23));
  X_CPU_FEAT("cldemote", X_CPU_BIT(l7c, 25));
  X_CPU_FEAT("movdiri", X_CPU_BIT(l7c, 27));
  X_CPU_FEAT("movdir64b", X_CPU_BIT(l7c, 28));
  X_CPU_FEAT("enqcmd", X_CPU_BIT(l7c, 29));
  X_CPU_FEAT("pks", X_CPU_BIT(l7c, 31));
  /* leaf 7 subleaf 1 */
  X_CPU_FEAT("sha512", X_CPU_BIT(l71a, 0));
  X_CPU_FEAT("sm3", X_CPU_BIT(l71a, 1));
  X_CPU_FEAT("sm4", X_CPU_BIT(l71a, 2));
  X_CPU_FEAT("raoint", X_CPU_BIT(l71a, 3));
  X_CPU_FEAT("avxvnni", X_CPU_BIT(l71a, 4) && avx);
  X_CPU_FEAT("avx512bf16", X_CPU_BIT(l71a, 5) && avx512);
  X_CPU_FEAT("cmpccxadd", X_CPU_BIT(l71a, 7));
  X_CPU_FEAT("amx_fp16", X_CPU_BIT(l71a, 21) && amx);
  X_CPU_FEAT("amx-fp16", X_CPU_BIT(l71a, 21) && amx);
  X_CPU_FEAT("hreset", X_CPU_BIT(l71a, 22));
  X_CPU_FEAT("avxifma", X_CPU_BIT(l71a, 23) && avx);
  X_CPU_FEAT("avxvnniint8", X_CPU_BIT(l71d, 4) && avx);
  X_CPU_FEAT("avxneconvert", X_CPU_BIT(l71d, 5) && avx);
  X_CPU_FEAT("amx_complex", X_CPU_BIT(l71d, 8) && amx);
  X_CPU_FEAT("amx-complex", X_CPU_BIT(l71d, 8) && amx);
  X_CPU_FEAT("avxvnniint16", X_CPU_BIT(l71d, 10) && avx);
  X_CPU_FEAT("prefetchi", X_CPU_BIT(l71d, 14) || X_CPU_BIT(ci.ext1a, 20));
  X_CPU_FEAT("usermsr", X_CPU_BIT(l71d, 15));
  X_CPU_FEAT("egpr", X_CPU_BIT(l71d, 21) && ci.apx_save);
  /* leaf 0xD subleaf 1 */
  X_CPU_FEAT("xsaveopt", X_CPU_BIT(ci.lda, 0));
  X_CPU_FEAT("xsavec", X_CPU_BIT(ci.lda, 1));
  X_CPU_FEAT("xsaves", X_CPU_BIT(ci.lda, 3));
  /* leaf 0x14, 0x19, 0x24 */
  X_CPU_FEAT("ptwrite", X_CPU_BIT(ci.l14b, 4));
  X_CPU_FEAT("widekl", X_CPU_BIT(ci.l19b, 2));
  X_CPU_FEAT("avx10.1", ci.has_avx10 && ci.avx10_ver >= 1);
  X_CPU_FEAT("avx10_1", ci.has_avx10 && ci.avx10_ver >= 1);
  X_CPU_FEAT("avx10.2", ci.has_avx10 && ci.avx10_ver >= 2);
  X_CPU_FEAT("avx10_2", ci.has_avx10 && ci.avx10_ver >= 2);
  return 0;
}
#undef X_CPU_BIT
#undef X_CPU_FEAT
#endif /* x86 */

#if defined(__linux__) && (defined(__aarch64__) || defined(__arm__) || defined(__riscv) || defined(__powerpc__) || defined(__powerpc64__) || defined(__s390x__) || defined(__mips__) || defined(__loongarch__))
static int x_cpu_bit64(uint64_t v, unsigned bit) { return (int)((v >> bit) & 1u); }
static int x_cpu_bit32(uint32_t v, unsigned bit) { return (int)((v >> bit) & 1u); }

#define X_CPU_FEAT(n, expr) if (x_cpu_name_eq(name, n)) return (expr)
static int x_cpu_lookup_linux_auxv(const char *name) {
  uint64_t h1 = (uint64_t)getauxval(AT_HWCAP);
  uint64_t h2 = (uint64_t)getauxval(AT_HWCAP2);
#if defined(__aarch64__)
  X_CPU_FEAT("fp", x_cpu_bit64(h1, 0));
  X_CPU_FEAT("asimd", x_cpu_bit64(h1, 1));
  X_CPU_FEAT("neon", x_cpu_bit64(h1, 1));
  X_CPU_FEAT("evtstrm", x_cpu_bit64(h1, 2));
  X_CPU_FEAT("aes", x_cpu_bit64(h1, 3));
  X_CPU_FEAT("pmull", x_cpu_bit64(h1, 4));
  X_CPU_FEAT("sha1", x_cpu_bit64(h1, 5));
  X_CPU_FEAT("sha2", x_cpu_bit64(h1, 6));
  X_CPU_FEAT("crc32", x_cpu_bit64(h1, 7));
  X_CPU_FEAT("atomics", x_cpu_bit64(h1, 8));
  X_CPU_FEAT("lse", x_cpu_bit64(h1, 8));
  X_CPU_FEAT("fphp", x_cpu_bit64(h1, 9));
  X_CPU_FEAT("asimdhp", x_cpu_bit64(h1, 10));
  X_CPU_FEAT("cpuid", x_cpu_bit64(h1, 11));
  X_CPU_FEAT("asimdrdm", x_cpu_bit64(h1, 12));
  X_CPU_FEAT("jscvt", x_cpu_bit64(h1, 13));
  X_CPU_FEAT("jsconv", x_cpu_bit64(h1, 13));
  X_CPU_FEAT("fcma", x_cpu_bit64(h1, 14));
  X_CPU_FEAT("lrcpc", x_cpu_bit64(h1, 15));
  X_CPU_FEAT("rcpc", x_cpu_bit64(h1, 15));
  X_CPU_FEAT("dcpop", x_cpu_bit64(h1, 16));
  X_CPU_FEAT("sha3", x_cpu_bit64(h1, 17));
  X_CPU_FEAT("sm3", x_cpu_bit64(h1, 18));
  X_CPU_FEAT("sm4", x_cpu_bit64(h1, 19));
  X_CPU_FEAT("asimddp", x_cpu_bit64(h1, 20));
  X_CPU_FEAT("dotprod", x_cpu_bit64(h1, 20));
  X_CPU_FEAT("dp", x_cpu_bit64(h1, 20));
  X_CPU_FEAT("sha512", x_cpu_bit64(h1, 21));
  X_CPU_FEAT("sve", x_cpu_bit64(h1, 22));
  X_CPU_FEAT("asimdfhm", x_cpu_bit64(h1, 23));
  X_CPU_FEAT("fhm", x_cpu_bit64(h1, 23));
  X_CPU_FEAT("dit", x_cpu_bit64(h1, 24));
  X_CPU_FEAT("uscat", x_cpu_bit64(h1, 25));
  X_CPU_FEAT("ilrcpc", x_cpu_bit64(h1, 26));
  X_CPU_FEAT("flagm", x_cpu_bit64(h1, 27));
  X_CPU_FEAT("ssbs", x_cpu_bit64(h1, 28));
  X_CPU_FEAT("sb", x_cpu_bit64(h1, 29));
  X_CPU_FEAT("paca", x_cpu_bit64(h1, 30));
  X_CPU_FEAT("pacg", x_cpu_bit64(h1, 31));
  X_CPU_FEAT("dcpodp", x_cpu_bit64(h2, 0));
  X_CPU_FEAT("sve2", x_cpu_bit64(h2, 1));
  X_CPU_FEAT("sveaes", x_cpu_bit64(h2, 2));
  X_CPU_FEAT("svepmull", x_cpu_bit64(h2, 3));
  X_CPU_FEAT("svebitperm", x_cpu_bit64(h2, 4));
  X_CPU_FEAT("svesha3", x_cpu_bit64(h2, 5));
  X_CPU_FEAT("svesm4", x_cpu_bit64(h2, 6));
  X_CPU_FEAT("flagm2", x_cpu_bit64(h2, 7));
  X_CPU_FEAT("frint", x_cpu_bit64(h2, 8));
  X_CPU_FEAT("svei8mm", x_cpu_bit64(h2, 9));
  X_CPU_FEAT("svef32mm", x_cpu_bit64(h2, 10));
  X_CPU_FEAT("svef64mm", x_cpu_bit64(h2, 11));
  X_CPU_FEAT("svebf16", x_cpu_bit64(h2, 12));
  X_CPU_FEAT("i8mm", x_cpu_bit64(h2, 13));
  X_CPU_FEAT("bf16", x_cpu_bit64(h2, 14));
  X_CPU_FEAT("dgh", x_cpu_bit64(h2, 15));
  X_CPU_FEAT("rng", x_cpu_bit64(h2, 16));
  X_CPU_FEAT("bti", x_cpu_bit64(h2, 17));
  X_CPU_FEAT("mte", x_cpu_bit64(h2, 18));
  X_CPU_FEAT("ecv", x_cpu_bit64(h2, 19));
  X_CPU_FEAT("afp", x_cpu_bit64(h2, 20));
  X_CPU_FEAT("rpres", x_cpu_bit64(h2, 21));
  X_CPU_FEAT("sme", x_cpu_bit64(h2, 23));
  X_CPU_FEAT("vfp", x_cpu_bit64(h1, 0));
  X_CPU_FEAT("vfpv3", x_cpu_bit64(h1, 0));
  X_CPU_FEAT("vfpv4", x_cpu_bit64(h1, 0));
  X_CPU_FEAT("v7", 1);
  X_CPU_FEAT("v8", 1);
#elif defined(__arm__)
  X_CPU_FEAT("swp", x_cpu_bit32((uint32_t)h1, 0));
  X_CPU_FEAT("half", x_cpu_bit32((uint32_t)h1, 1));
  X_CPU_FEAT("thumb", x_cpu_bit32((uint32_t)h1, 2));
  X_CPU_FEAT("thumb2", x_cpu_bit32((uint32_t)h1, 2));
  X_CPU_FEAT("fast_mult", x_cpu_bit32((uint32_t)h1, 4));
  X_CPU_FEAT("fpa", x_cpu_bit32((uint32_t)h1, 5));
  X_CPU_FEAT("vfp", x_cpu_bit32((uint32_t)h1, 6));
  X_CPU_FEAT("edsp", x_cpu_bit32((uint32_t)h1, 7));
  X_CPU_FEAT("java", x_cpu_bit32((uint32_t)h1, 8));
  X_CPU_FEAT("iwmmxt", x_cpu_bit32((uint32_t)h1, 9));
  X_CPU_FEAT("crunch", x_cpu_bit32((uint32_t)h1, 10));
  X_CPU_FEAT("thumbee", x_cpu_bit32((uint32_t)h1, 11));
  X_CPU_FEAT("neon", x_cpu_bit32((uint32_t)h1, 12));
  X_CPU_FEAT("simd", x_cpu_bit32((uint32_t)h1, 12));
  X_CPU_FEAT("vfpv3", x_cpu_bit32((uint32_t)h1, 13));
  X_CPU_FEAT("vfpv3d16", x_cpu_bit32((uint32_t)h1, 14));
  X_CPU_FEAT("tls", x_cpu_bit32((uint32_t)h1, 15));
  X_CPU_FEAT("vfpv4", x_cpu_bit32((uint32_t)h1, 16));
  X_CPU_FEAT("idiva", x_cpu_bit32((uint32_t)h1, 17));
  X_CPU_FEAT("idivt", x_cpu_bit32((uint32_t)h1, 18));
  X_CPU_FEAT("idiv", x_cpu_bit32((uint32_t)h1, 17) && x_cpu_bit32((uint32_t)h1, 18));
  X_CPU_FEAT("vfpd32", x_cpu_bit32((uint32_t)h1, 19));
  X_CPU_FEAT("lpae", x_cpu_bit32((uint32_t)h1, 20));
  X_CPU_FEAT("evtstrm", x_cpu_bit32((uint32_t)h1, 21));
  X_CPU_FEAT("fphp", x_cpu_bit32((uint32_t)h1, 22));
  X_CPU_FEAT("asimdhp", x_cpu_bit32((uint32_t)h1, 23));
  X_CPU_FEAT("asimddp", x_cpu_bit32((uint32_t)h1, 24));
  X_CPU_FEAT("asimdfhm", x_cpu_bit32((uint32_t)h1, 25));
  X_CPU_FEAT("asimdbf16", x_cpu_bit32((uint32_t)h1, 26));
  X_CPU_FEAT("i8mm", x_cpu_bit32((uint32_t)h1, 27));
  X_CPU_FEAT("aes", x_cpu_bit32((uint32_t)h2, 0));
  X_CPU_FEAT("pmull", x_cpu_bit32((uint32_t)h2, 1));
  X_CPU_FEAT("sha1", x_cpu_bit32((uint32_t)h2, 2));
  X_CPU_FEAT("sha2", x_cpu_bit32((uint32_t)h2, 3));
  X_CPU_FEAT("crc32", x_cpu_bit32((uint32_t)h2, 4));
  X_CPU_FEAT("sb", x_cpu_bit32((uint32_t)h2, 5));
  X_CPU_FEAT("ssbs", x_cpu_bit32((uint32_t)h2, 6));
  X_CPU_FEAT("fp", x_cpu_bit32((uint32_t)h1, 6));
  X_CPU_FEAT("v7", 1);
#elif defined(__riscv)
  X_CPU_FEAT("a", x_cpu_bit64(h1, 0));
  X_CPU_FEAT("b", x_cpu_bit64(h1, 1));
  X_CPU_FEAT("c", x_cpu_bit64(h1, 2));
  X_CPU_FEAT("d", x_cpu_bit64(h1, 3));
  X_CPU_FEAT("e", x_cpu_bit64(h1, 4));
  X_CPU_FEAT("f", x_cpu_bit64(h1, 5));
  X_CPU_FEAT("g", x_cpu_bit64(h1, 6));
  X_CPU_FEAT("h", x_cpu_bit64(h1, 7));
  X_CPU_FEAT("i", x_cpu_bit64(h1, 8));
  X_CPU_FEAT("m", x_cpu_bit64(h1, 12));
  X_CPU_FEAT("q", x_cpu_bit64(h1, 16));
  X_CPU_FEAT("s", x_cpu_bit64(h1, 18));
  X_CPU_FEAT("u", x_cpu_bit64(h1, 20));
  X_CPU_FEAT("v", x_cpu_bit64(h1, 21));
#elif defined(__powerpc__) || defined(__powerpc64__)
  X_CPU_FEAT("le", x_cpu_bit64(h1, 0));
  X_CPU_FEAT("vsx", x_cpu_bit64(h1, 7));
  X_CPU_FEAT("arch_2_06", x_cpu_bit64(h1, 8));
  X_CPU_FEAT("power6x", x_cpu_bit64(h1, 9));
  X_CPU_FEAT("dfp", x_cpu_bit64(h1, 10));
  X_CPU_FEAT("arch_2_05", x_cpu_bit64(h1, 12));
  X_CPU_FEAT("smt", x_cpu_bit64(h1, 14));
  X_CPU_FEAT("booke", x_cpu_bit64(h1, 15));
  X_CPU_FEAT("cellbe", x_cpu_bit64(h1, 16));
  X_CPU_FEAT("power5+", x_cpu_bit64(h1, 17));
  X_CPU_FEAT("power5", x_cpu_bit64(h1, 18));
  X_CPU_FEAT("power4", x_cpu_bit64(h1, 19));
  X_CPU_FEAT("efpdouble", x_cpu_bit64(h1, 21));
  X_CPU_FEAT("efpsingle", x_cpu_bit64(h1, 22));
  X_CPU_FEAT("spe", x_cpu_bit64(h1, 23));
  X_CPU_FEAT("mmu", x_cpu_bit64(h1, 26));
  X_CPU_FEAT("fpu", x_cpu_bit64(h1, 27));
  X_CPU_FEAT("altivec", x_cpu_bit64(h1, 28));
  X_CPU_FEAT("vmx", x_cpu_bit64(h1, 28));
  X_CPU_FEAT("arch_2_07", x_cpu_bit64(h2, 0));
  X_CPU_FEAT("dscr", x_cpu_bit64(h2, 1));
  X_CPU_FEAT("htm", x_cpu_bit64(h2, 2));
  X_CPU_FEAT("arch_3_00", x_cpu_bit64(h2, 3));
  X_CPU_FEAT("darn", x_cpu_bit64(h2, 7));
  X_CPU_FEAT("ieee128", x_cpu_bit64(h2, 8));
  X_CPU_FEAT("arch_3_1", x_cpu_bit64(h2, 10));
  X_CPU_FEAT("mma", x_cpu_bit64(h2, 11));
  X_CPU_FEAT("scv", x_cpu_bit64(h2, 12));
  X_CPU_FEAT("arch_3_00", x_cpu_bit64(h2, 3));
  X_CPU_FEAT("power8", x_cpu_bit64(h2, 0));
  X_CPU_FEAT("power9", x_cpu_bit64(h2, 3) && x_cpu_bit64(h2, 7));
  X_CPU_FEAT("power10", x_cpu_bit64(h2, 10) && x_cpu_bit64(h2, 11));
#elif defined(__s390x__)
  X_CPU_FEAT("esan3", x_cpu_bit64(h1, 0));
  X_CPU_FEAT("zarch", x_cpu_bit64(h1, 1));
  X_CPU_FEAT("stfle", x_cpu_bit64(h1, 2));
  X_CPU_FEAT("msa", x_cpu_bit64(h1, 3));
  X_CPU_FEAT("ldisp", x_cpu_bit64(h1, 4));
  X_CPU_FEAT("eimm", x_cpu_bit64(h1, 5));
  X_CPU_FEAT("dfp", x_cpu_bit64(h1, 6));
  X_CPU_FEAT("hpage", x_cpu_bit64(h1, 7));
  X_CPU_FEAT("etf3eh", x_cpu_bit64(h1, 8));
  X_CPU_FEAT("high_gprs", x_cpu_bit64(h1, 9));
  X_CPU_FEAT("te", x_cpu_bit64(h1, 10));
  X_CPU_FEAT("vx", x_cpu_bit64(h1, 11));
  X_CPU_FEAT("vxrs", x_cpu_bit64(h1, 11));
  X_CPU_FEAT("vxrs_bcd", x_cpu_bit64(h1, 12));
  X_CPU_FEAT("vxrs_ext", x_cpu_bit64(h1, 13));
  X_CPU_FEAT("gs", x_cpu_bit64(h1, 14));
  X_CPU_FEAT("vxrs_ext2", x_cpu_bit64(h1, 15));
  X_CPU_FEAT("vxrs_pde", x_cpu_bit64(h1, 16));
  X_CPU_FEAT("sort", x_cpu_bit64(h1, 17));
  X_CPU_FEAT("dflt", x_cpu_bit64(h1, 18));
  X_CPU_FEAT("vxrs_pde2", x_cpu_bit64(h1, 19));
  X_CPU_FEAT("nnpa", x_cpu_bit64(h1, 20));
  X_CPU_FEAT("pci", x_cpu_bit64(h1, 21));
  X_CPU_FEAT("pci_mio", x_cpu_bit64(h1, 21));
  X_CPU_FEAT("sie", x_cpu_bit64(h1, 22));
  X_CPU_FEAT("vxe", x_cpu_bit64(h1, 11) && x_cpu_bit64(h1, 13) && x_cpu_bit64(h1, 15));
  X_CPU_FEAT("vxe2", x_cpu_bit64(h1, 19));
#elif defined(__mips__)
  X_CPU_FEAT("r6", x_cpu_bit32((uint32_t)h1, 0));
  X_CPU_FEAT("msa", x_cpu_bit32((uint32_t)h1, 1));
  X_CPU_FEAT("crc32", x_cpu_bit32((uint32_t)h1, 2));
  X_CPU_FEAT("mips16", x_cpu_bit32((uint32_t)h1, 3));
  X_CPU_FEAT("mdmx", x_cpu_bit32((uint32_t)h1, 4));
  X_CPU_FEAT("mips3d", x_cpu_bit32((uint32_t)h1, 5));
  X_CPU_FEAT("smartmips", x_cpu_bit32((uint32_t)h1, 6));
  X_CPU_FEAT("dsp", x_cpu_bit32((uint32_t)h1, 7));
  X_CPU_FEAT("dsp2", x_cpu_bit32((uint32_t)h1, 8));
  X_CPU_FEAT("dsp3", x_cpu_bit32((uint32_t)h1, 9));
  X_CPU_FEAT("mips16e2", x_cpu_bit32((uint32_t)h1, 10));
  X_CPU_FEAT("loongson_mmi", x_cpu_bit32((uint32_t)h1, 11));
  X_CPU_FEAT("loongson_ext", x_cpu_bit32((uint32_t)h1, 12));
  X_CPU_FEAT("loongson_ext2", x_cpu_bit32((uint32_t)h1, 13));
  X_CPU_FEAT("loongson_cpucfg", x_cpu_bit32((uint32_t)h1, 14));
#elif defined(__loongarch__)
  X_CPU_FEAT("cpucfg", x_cpu_bit32((uint32_t)h1, 0));
  X_CPU_FEAT("lam", x_cpu_bit32((uint32_t)h1, 1));
  X_CPU_FEAT("ual", x_cpu_bit32((uint32_t)h1, 2));
  X_CPU_FEAT("fpu", x_cpu_bit32((uint32_t)h1, 3));
  X_CPU_FEAT("lsx", x_cpu_bit32((uint32_t)h1, 4));
  X_CPU_FEAT("lasx", x_cpu_bit32((uint32_t)h1, 5));
  X_CPU_FEAT("crc32", x_cpu_bit32((uint32_t)h1, 6));
  X_CPU_FEAT("complex", x_cpu_bit32((uint32_t)h1, 7));
  X_CPU_FEAT("crypto", x_cpu_bit32((uint32_t)h1, 8));
  X_CPU_FEAT("lvz", x_cpu_bit32((uint32_t)h1, 9));
  X_CPU_FEAT("lbt_x86", x_cpu_bit32((uint32_t)h1, 10));
  X_CPU_FEAT("lbt_arm", x_cpu_bit32((uint32_t)h1, 11));
  X_CPU_FEAT("lbt_mips", x_cpu_bit32((uint32_t)h1, 12));
  X_CPU_FEAT("ptw", x_cpu_bit32((uint32_t)h1, 13));
  X_CPU_FEAT("lspw", x_cpu_bit32((uint32_t)h1, 14));
  X_CPU_FEAT("scq", x_cpu_bit32((uint32_t)h1, 15));
  X_CPU_FEAT("lam_bh", x_cpu_bit32((uint32_t)h1, 16));
#endif
  return 0;
}
#undef X_CPU_FEAT
#endif /* linux auxv archs */

static int x_cpu_feature_lookup(const char *name) {
#if defined(__x86_64__) || defined(__i386__) || defined(_M_X64) || defined(_M_IX86)
  return x_cpu_lookup_x86(name);
#elif defined(__linux__) && (defined(__aarch64__) || defined(__arm__) || defined(__riscv) || defined(__powerpc__) || defined(__powerpc64__) || defined(__s390x__) || defined(__mips__) || defined(__loongarch__))
  return x_cpu_lookup_linux_auxv(name);
#else
  (void)name;
  return 0;
#endif
}

static XVal x_builtin_cpu_feature_detected(XVal name_v) {
  char *name = x_rt_cstr_from_xval(name_v, "arch.cpuFeatureDetected needs a string feature name");
  if (!name) return x_bool(0);
  int found = x_cpu_feature_lookup(name);
  free(name);
  return x_bool(found != 0);
}


/* ------------------------------------------------------------------ */
/* Generic FFI, stack backtraces, and cooperative CPU profiling hooks  */
/* ------------------------------------------------------------------ */

static XVal x_rt_ok_string_list(int n, char *const *items) {
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal *vals = NULL;
  if (n > 0) {
    vals = (XVal *)malloc(sizeof(XVal) * (size_t)n);
    if (!vals) x_panic("out of memory");
    for (int i = 0; i < n; i++)
      vals[i] = x_make_string(items[i] ? items[i] : "", items[i] ? strlen(items[i]) : 0);
  }
  XVal list = x_make_list(n, vals);
  free(vals);
  XVal out = x_rt_result2(0, list);
  x_gc_suppress = old;
  return out;
}

static XVal x_rt_ok_int_list(int n, const int64_t *items) {
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal *vals = NULL;
  if (n > 0) {
    vals = (XVal *)malloc(sizeof(XVal) * (size_t)n);
    if (!vals) x_panic("out of memory");
    for (int i = 0; i < n; i++) vals[i] = x_int(items[i]);
  }
  XVal list = x_make_list(n, vals);
  free(vals);
  XVal out = x_rt_result2(0, list);
  x_gc_suppress = old;
  return out;
}

/* ---- dynamic library / function pointer FFI ---- */

static XVal x_builtin_ffi_load(XVal path_v) {
  char *path = x_rt_cstr_from_xval(path_v, "ffi.load needs a string library path");
#ifdef _WIN32
  HMODULE h;
  if (path[0] == '\0') h = GetModuleHandleW(NULL);
  else {
    wchar_t *w = x_rt_wide_from_utf8(path);
    if (!w) { free(path); return x_rt_errmsg(4, "ffi.load: invalid UTF-8 path"); }
    h = LoadLibraryW(w);
    free(w);
  }
  DWORD err = h ? 0 : GetLastError();
  free(path);
  if (!h) return x_rt_windows_error(err);
  return x_ok_int((int64_t)(uintptr_t)h);
#else
  dlerror();
  void *h = dlopen(path[0] ? path : NULL, RTLD_LAZY | RTLD_LOCAL);
  free(path);
  if (!h) {
    const char *e = dlerror();
    return x_rt_errmsg(10, e ? e : "dlopen failed");
  }
  return x_ok_int((int64_t)(uintptr_t)h);
#endif
}

static XVal x_builtin_ffi_lookup(XVal handle_v, XVal name_v) {
  intptr_t handle = (intptr_t)x_int_arg(handle_v, "ffi.lookup library handle");
  char *name = x_rt_cstr_from_xval(name_v, "ffi.lookup needs a string symbol name");
  if (!handle) { free(name); return x_rt_errmsg(4, "ffi.lookup: null library handle"); }
#ifdef _WIN32
  FARPROC p = GetProcAddress((HMODULE)(uintptr_t)handle, name);
  DWORD err = p ? 0 : GetLastError();
  free(name);
  if (!p) return x_rt_windows_error(err);
  return x_ok_int((int64_t)(uintptr_t)p);
#else
  dlerror();
  void *p = dlsym((void *)(uintptr_t)handle, name);
  free(name);
  if (!p) {
    const char *e = dlerror();
    return x_rt_errmsg(1, e ? e : "symbol not found");
  }
  return x_ok_int((int64_t)(uintptr_t)p);
#endif
}

static XVal x_builtin_ffi_lookup_ordinal(XVal handle_v, XVal ord_v) {
#ifdef _WIN32
  intptr_t handle = (intptr_t)x_int_arg(handle_v, "ffi.lookupOrdinal library handle");
  int64_t ord = x_int_arg(ord_v, "ffi.lookupOrdinal ordinal");
  if (!handle || ord < 0 || ord > 65535) return x_rt_errmsg(4, "ffi.lookupOrdinal: invalid handle or ordinal");
  FARPROC p = GetProcAddress((HMODULE)(uintptr_t)handle, (LPCSTR)(uintptr_t)ord);
  if (!p) return x_rt_windows_error(GetLastError());
  return x_ok_int((int64_t)(uintptr_t)p);
#else
  (void)handle_v; (void)ord_v;
  return x_raw_unsupported("ffi.lookupOrdinal");
#endif
}

static XVal x_builtin_ffi_close(XVal handle_v) {
  intptr_t handle = (intptr_t)x_int_arg(handle_v, "ffi.close library handle");
  if (!handle) return x_ok_unit();
#ifdef _WIN32
  if (!FreeLibrary((HMODULE)(uintptr_t)handle)) return x_rt_windows_error(GetLastError());
  return x_ok_unit();
#else
  if (dlclose((void *)(uintptr_t)handle) != 0) {
    const char *e = dlerror();
    return x_rt_errmsg(10, e ? e : "dlclose failed");
  }
  return x_ok_unit();
#endif
}

typedef int64_t (*x_ffi_fn0_t)(void);
typedef int64_t (*x_ffi_fn1_t)(int64_t);
typedef int64_t (*x_ffi_fn2_t)(int64_t, int64_t);
typedef int64_t (*x_ffi_fn3_t)(int64_t, int64_t, int64_t);
typedef int64_t (*x_ffi_fn4_t)(int64_t, int64_t, int64_t, int64_t);
typedef int64_t (*x_ffi_fn5_t)(int64_t, int64_t, int64_t, int64_t, int64_t);
typedef int64_t (*x_ffi_fn6_t)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t);
typedef int64_t (*x_ffi_fn7_t)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t);
typedef int64_t (*x_ffi_fn8_t)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t);

#define X_FFI_ADDR(v, what) ((uintptr_t)x_int_arg((v), what))

static XVal x_builtin_ffi_call0(XVal addr_v) {
  uintptr_t addr = X_FFI_ADDR(addr_v, "ffi.call0 address");
  if (!addr) return x_int(0);
  union { uintptr_t u; x_ffi_fn0_t f; } c; c.u = addr;
  return x_int((int64_t)c.f());
}
static XVal x_builtin_ffi_call1(XVal addr_v, XVal a1) {
  uintptr_t addr = X_FFI_ADDR(addr_v, "ffi.call1 address");
  if (!addr) return x_int(0);
  int64_t v1 = x_int_arg(a1, "ffi.call1 argument");
  union { uintptr_t u; x_ffi_fn1_t f; } c; c.u = addr;
  return x_int((int64_t)c.f(v1));
}
static XVal x_builtin_ffi_call2(XVal addr_v, XVal a1, XVal a2) {
  uintptr_t addr = X_FFI_ADDR(addr_v, "ffi.call2 address");
  if (!addr) return x_int(0);
  int64_t v1 = x_int_arg(a1, "ffi.call2 argument");
  int64_t v2 = x_int_arg(a2, "ffi.call2 argument");
  union { uintptr_t u; x_ffi_fn2_t f; } c; c.u = addr;
  return x_int((int64_t)c.f(v1, v2));
}
static XVal x_builtin_ffi_call3(XVal addr_v, XVal a1, XVal a2, XVal a3) {
  uintptr_t addr = X_FFI_ADDR(addr_v, "ffi.call3 address");
  if (!addr) return x_int(0);
  int64_t v1 = x_int_arg(a1, "ffi.call3 argument");
  int64_t v2 = x_int_arg(a2, "ffi.call3 argument");
  int64_t v3 = x_int_arg(a3, "ffi.call3 argument");
  union { uintptr_t u; x_ffi_fn3_t f; } c; c.u = addr;
  return x_int((int64_t)c.f(v1, v2, v3));
}
static XVal x_builtin_ffi_call4(XVal addr_v, XVal a1, XVal a2, XVal a3, XVal a4) {
  uintptr_t addr = X_FFI_ADDR(addr_v, "ffi.call4 address");
  if (!addr) return x_int(0);
  int64_t v1 = x_int_arg(a1, "ffi.call4 argument");
  int64_t v2 = x_int_arg(a2, "ffi.call4 argument");
  int64_t v3 = x_int_arg(a3, "ffi.call4 argument");
  int64_t v4 = x_int_arg(a4, "ffi.call4 argument");
  union { uintptr_t u; x_ffi_fn4_t f; } c; c.u = addr;
  return x_int((int64_t)c.f(v1, v2, v3, v4));
}
static XVal x_builtin_ffi_call5(XVal addr_v, XVal a1, XVal a2, XVal a3, XVal a4, XVal a5) {
  uintptr_t addr = X_FFI_ADDR(addr_v, "ffi.call5 address");
  if (!addr) return x_int(0);
  int64_t v1 = x_int_arg(a1, "ffi.call5 argument");
  int64_t v2 = x_int_arg(a2, "ffi.call5 argument");
  int64_t v3 = x_int_arg(a3, "ffi.call5 argument");
  int64_t v4 = x_int_arg(a4, "ffi.call5 argument");
  int64_t v5 = x_int_arg(a5, "ffi.call5 argument");
  union { uintptr_t u; x_ffi_fn5_t f; } c; c.u = addr;
  return x_int((int64_t)c.f(v1, v2, v3, v4, v5));
}
static XVal x_builtin_ffi_call6(XVal addr_v, XVal a1, XVal a2, XVal a3, XVal a4, XVal a5, XVal a6) {
  uintptr_t addr = X_FFI_ADDR(addr_v, "ffi.call6 address");
  if (!addr) return x_int(0);
  int64_t v1 = x_int_arg(a1, "ffi.call6 argument");
  int64_t v2 = x_int_arg(a2, "ffi.call6 argument");
  int64_t v3 = x_int_arg(a3, "ffi.call6 argument");
  int64_t v4 = x_int_arg(a4, "ffi.call6 argument");
  int64_t v5 = x_int_arg(a5, "ffi.call6 argument");
  int64_t v6 = x_int_arg(a6, "ffi.call6 argument");
  union { uintptr_t u; x_ffi_fn6_t f; } c; c.u = addr;
  return x_int((int64_t)c.f(v1, v2, v3, v4, v5, v6));
}
static XVal x_builtin_ffi_call7(XVal addr_v, XVal a1, XVal a2, XVal a3, XVal a4, XVal a5, XVal a6, XVal a7) {
  uintptr_t addr = X_FFI_ADDR(addr_v, "ffi.call7 address");
  if (!addr) return x_int(0);
  int64_t v1 = x_int_arg(a1, "ffi.call7 argument");
  int64_t v2 = x_int_arg(a2, "ffi.call7 argument");
  int64_t v3 = x_int_arg(a3, "ffi.call7 argument");
  int64_t v4 = x_int_arg(a4, "ffi.call7 argument");
  int64_t v5 = x_int_arg(a5, "ffi.call7 argument");
  int64_t v6 = x_int_arg(a6, "ffi.call7 argument");
  int64_t v7 = x_int_arg(a7, "ffi.call7 argument");
  union { uintptr_t u; x_ffi_fn7_t f; } c; c.u = addr;
  return x_int((int64_t)c.f(v1, v2, v3, v4, v5, v6, v7));
}
static XVal x_builtin_ffi_call8(XVal addr_v, XVal a1, XVal a2, XVal a3, XVal a4, XVal a5, XVal a6, XVal a7, XVal a8) {
  uintptr_t addr = X_FFI_ADDR(addr_v, "ffi.call8 address");
  if (!addr) return x_int(0);
  int64_t v1 = x_int_arg(a1, "ffi.call8 argument");
  int64_t v2 = x_int_arg(a2, "ffi.call8 argument");
  int64_t v3 = x_int_arg(a3, "ffi.call8 argument");
  int64_t v4 = x_int_arg(a4, "ffi.call8 argument");
  int64_t v5 = x_int_arg(a5, "ffi.call8 argument");
  int64_t v6 = x_int_arg(a6, "ffi.call8 argument");
  int64_t v7 = x_int_arg(a7, "ffi.call8 argument");
  int64_t v8 = x_int_arg(a8, "ffi.call8 argument");
  union { uintptr_t u; x_ffi_fn8_t f; } c; c.u = addr;
  return x_int((int64_t)c.f(v1, v2, v3, v4, v5, v6, v7, v8));
}
typedef int64_t (*x_ffi_fn9_t)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t);
static XVal x_builtin_ffi_call9(XVal addr_v, XVal a1, XVal a2, XVal a3, XVal a4, XVal a5, XVal a6, XVal a7, XVal a8, XVal a9) {
  uintptr_t addr = X_FFI_ADDR(addr_v, "ffi.call9 address");
  if (!addr) return x_int(0);
  int64_t v1 = x_int_arg(a1, "ffi.call9 argument");
  int64_t v2 = x_int_arg(a2, "ffi.call9 argument");
  int64_t v3 = x_int_arg(a3, "ffi.call9 argument");
  int64_t v4 = x_int_arg(a4, "ffi.call9 argument");
  int64_t v5 = x_int_arg(a5, "ffi.call9 argument");
  int64_t v6 = x_int_arg(a6, "ffi.call9 argument");
  int64_t v7 = x_int_arg(a7, "ffi.call9 argument");
  int64_t v8 = x_int_arg(a8, "ffi.call9 argument");
  int64_t v9 = x_int_arg(a9, "ffi.call9 argument");
  union { uintptr_t u; x_ffi_fn9_t f; } c; c.u = addr;
  return x_int((int64_t)c.f(v1, v2, v3, v4, v5, v6, v7, v8, v9));
}
typedef int64_t (*x_ffi_fn10_t)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t);
static XVal x_builtin_ffi_call10(XVal addr_v, XVal a1, XVal a2, XVal a3, XVal a4, XVal a5, XVal a6, XVal a7, XVal a8, XVal a9, XVal a10) {
  uintptr_t addr = X_FFI_ADDR(addr_v, "ffi.call10 address");
  if (!addr) return x_int(0);
  int64_t v1 = x_int_arg(a1, "ffi.call10 argument");
  int64_t v2 = x_int_arg(a2, "ffi.call10 argument");
  int64_t v3 = x_int_arg(a3, "ffi.call10 argument");
  int64_t v4 = x_int_arg(a4, "ffi.call10 argument");
  int64_t v5 = x_int_arg(a5, "ffi.call10 argument");
  int64_t v6 = x_int_arg(a6, "ffi.call10 argument");
  int64_t v7 = x_int_arg(a7, "ffi.call10 argument");
  int64_t v8 = x_int_arg(a8, "ffi.call10 argument");
  int64_t v9 = x_int_arg(a9, "ffi.call10 argument");
  int64_t v10 = x_int_arg(a10, "ffi.call10 argument");
  union { uintptr_t u; x_ffi_fn10_t f; } c; c.u = addr;
  return x_int((int64_t)c.f(v1, v2, v3, v4, v5, v6, v7, v8, v9, v10));
}
typedef int64_t (*x_ffi_fn12_t)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t);
static XVal x_builtin_ffi_call12(XVal addr_v, XVal a1, XVal a2, XVal a3, XVal a4, XVal a5, XVal a6, XVal a7, XVal a8, XVal a9, XVal a10, XVal a11, XVal a12) {
  uintptr_t addr = X_FFI_ADDR(addr_v, "ffi.call12 address");
  if (!addr) return x_int(0);
  int64_t v1 = x_int_arg(a1, "ffi.call12 argument");
  int64_t v2 = x_int_arg(a2, "ffi.call12 argument");
  int64_t v3 = x_int_arg(a3, "ffi.call12 argument");
  int64_t v4 = x_int_arg(a4, "ffi.call12 argument");
  int64_t v5 = x_int_arg(a5, "ffi.call12 argument");
  int64_t v6 = x_int_arg(a6, "ffi.call12 argument");
  int64_t v7 = x_int_arg(a7, "ffi.call12 argument");
  int64_t v8 = x_int_arg(a8, "ffi.call12 argument");
  int64_t v9 = x_int_arg(a9, "ffi.call12 argument");
  int64_t v10 = x_int_arg(a10, "ffi.call12 argument");
  int64_t v11 = x_int_arg(a11, "ffi.call12 argument");
  int64_t v12 = x_int_arg(a12, "ffi.call12 argument");
  union { uintptr_t u; x_ffi_fn12_t f; } c; c.u = addr;
  return x_int((int64_t)c.f(v1, v2, v3, v4, v5, v6, v7, v8, v9, v10, v11, v12));
}
typedef int64_t (*x_ffi_fn15_t)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t);
static XVal x_builtin_ffi_call15(XVal addr_v, XVal a1, XVal a2, XVal a3, XVal a4, XVal a5, XVal a6, XVal a7, XVal a8, XVal a9, XVal a10, XVal a11, XVal a12, XVal a13, XVal a14, XVal a15) {
  uintptr_t addr = X_FFI_ADDR(addr_v, "ffi.call15 address");
  if (!addr) return x_int(0);
  int64_t v1 = x_int_arg(a1, "ffi.call15 argument");
  int64_t v2 = x_int_arg(a2, "ffi.call15 argument");
  int64_t v3 = x_int_arg(a3, "ffi.call15 argument");
  int64_t v4 = x_int_arg(a4, "ffi.call15 argument");
  int64_t v5 = x_int_arg(a5, "ffi.call15 argument");
  int64_t v6 = x_int_arg(a6, "ffi.call15 argument");
  int64_t v7 = x_int_arg(a7, "ffi.call15 argument");
  int64_t v8 = x_int_arg(a8, "ffi.call15 argument");
  int64_t v9 = x_int_arg(a9, "ffi.call15 argument");
  int64_t v10 = x_int_arg(a10, "ffi.call15 argument");
  int64_t v11 = x_int_arg(a11, "ffi.call15 argument");
  int64_t v12 = x_int_arg(a12, "ffi.call15 argument");
  int64_t v13 = x_int_arg(a13, "ffi.call15 argument");
  int64_t v14 = x_int_arg(a14, "ffi.call15 argument");
  int64_t v15 = x_int_arg(a15, "ffi.call15 argument");
  union { uintptr_t u; x_ffi_fn15_t f; } c; c.u = addr;
  return x_int((int64_t)c.f(v1, v2, v3, v4, v5, v6, v7, v8, v9, v10, v11, v12, v13, v14, v15));
}
typedef int64_t (*x_ffi_fn18_t)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t);
static XVal x_builtin_ffi_call18(XVal addr_v, XVal a1, XVal a2, XVal a3, XVal a4, XVal a5, XVal a6, XVal a7, XVal a8, XVal a9, XVal a10, XVal a11, XVal a12, XVal a13, XVal a14, XVal a15, XVal a16, XVal a17, XVal a18) {
  uintptr_t addr = X_FFI_ADDR(addr_v, "ffi.call18 address");
  if (!addr) return x_int(0);
  int64_t v1 = x_int_arg(a1, "ffi.call18 argument");
  int64_t v2 = x_int_arg(a2, "ffi.call18 argument");
  int64_t v3 = x_int_arg(a3, "ffi.call18 argument");
  int64_t v4 = x_int_arg(a4, "ffi.call18 argument");
  int64_t v5 = x_int_arg(a5, "ffi.call18 argument");
  int64_t v6 = x_int_arg(a6, "ffi.call18 argument");
  int64_t v7 = x_int_arg(a7, "ffi.call18 argument");
  int64_t v8 = x_int_arg(a8, "ffi.call18 argument");
  int64_t v9 = x_int_arg(a9, "ffi.call18 argument");
  int64_t v10 = x_int_arg(a10, "ffi.call18 argument");
  int64_t v11 = x_int_arg(a11, "ffi.call18 argument");
  int64_t v12 = x_int_arg(a12, "ffi.call18 argument");
  int64_t v13 = x_int_arg(a13, "ffi.call18 argument");
  int64_t v14 = x_int_arg(a14, "ffi.call18 argument");
  int64_t v15 = x_int_arg(a15, "ffi.call18 argument");
  int64_t v16 = x_int_arg(a16, "ffi.call18 argument");
  int64_t v17 = x_int_arg(a17, "ffi.call18 argument");
  int64_t v18 = x_int_arg(a18, "ffi.call18 argument");
  union { uintptr_t u; x_ffi_fn18_t f; } c; c.u = addr;
  return x_int((int64_t)c.f(v1, v2, v3, v4, v5, v6, v7, v8, v9, v10, v11, v12, v13, v14, v15, v16, v17, v18));
}
static XVal x_builtin_ffi_last_r2(void) {
  return x_int(0);
}
#undef X_FFI_ADDR

/* ---- stack backtrace capture and symbolization ---- */

static __attribute__((noinline)) int x_stack_capture_pcs(void **pcs, int max) {
  if (max <= 0) return 0;
#ifdef _WIN32
  USHORT n = CaptureStackBackTrace(0, (DWORD)max, pcs, NULL);
  return (int)n;
#elif defined(__linux__) || defined(__APPLE__) || defined(__FreeBSD__)
  int n = backtrace(pcs, max);
  return n < 0 ? 0 : n;
#else
  (void)pcs;
  return 0;
#endif
}

static int x_stack_symbolize_addr(uintptr_t addr, char *out, size_t cap) {
#ifdef _WIN32
  static LONG init_done = 0;
  HANDLE proc = GetCurrentProcess();
  if (init_done == 0) {
    SymSetOptions(SYMOPT_UNDNAME | SYMOPT_DEFERRED_LOADS | SYMOPT_LOAD_LINES);
    wchar_t wpath[4096];
    wchar_t wdir[4096];
    DWORD wlen = GetModuleFileNameW(NULL, wpath, (DWORD)(sizeof wpath / sizeof wpath[0]));
    const wchar_t *search = NULL;
    if (wlen > 0 && wlen < (DWORD)(sizeof wpath / sizeof wpath[0])) {
      wpath[wlen] = L'\0';
      size_t cut = (size_t)wlen;
      while (cut > 0 && wpath[cut - 1] != L'\\' && wpath[cut - 1] != L'/') cut--;
      if (cut > 0) {
        if (cut >= sizeof wdir / sizeof wdir[0]) cut = sizeof wdir / sizeof wdir[0] - 1;
        memcpy(wdir, wpath, cut * sizeof(wchar_t));
        wdir[cut] = L'\0';
        search = wdir;
      }
    }
    if (SymInitializeW(proc, search, TRUE)) {
      if (search) SymSetSearchPathW(proc, search);
      init_done = 1;
    } else init_done = -1;
  }
  if (init_done == 1) {
    unsigned char storage[sizeof(SYMBOL_INFO) + 512];
    memset(storage, 0, sizeof storage);
    SYMBOL_INFO *si = (SYMBOL_INFO *)storage;
    si->SizeOfStruct = (DWORD)sizeof(SYMBOL_INFO);
    si->MaxNameLen = 511;
    DWORD64 disp = 0;
    if (SymFromAddr(proc, (DWORD64)addr, &disp, si)) {
      IMAGEHLP_LINE64 line;
      memset(&line, 0, sizeof line);
      line.SizeOfStruct = sizeof line;
      DWORD ldisp = 0;
      if (SymGetLineFromAddr64(proc, (DWORD64)addr, &ldisp, &line) && line.FileName) {
        snprintf(out, cap, "%s+0x%llx (%s:%lu)", si->Name,
                 (unsigned long long)disp, line.FileName, (unsigned long)line.LineNumber);
      } else {
        snprintf(out, cap, "%s+0x%llx", si->Name, (unsigned long long)disp);
      }
      return 1;
    }
  }
  snprintf(out, cap, "0x%llx", (unsigned long long)addr);
  return 0;
#else
  Dl_info info;
  memset(&info, 0, sizeof info);
  if (dladdr((void *)addr, &info)) {
    if (info.dli_sname) {
      uintptr_t base = (uintptr_t)info.dli_saddr;
      uintptr_t off = addr >= base ? addr - base : 0;
      if (info.dli_fname)
        snprintf(out, cap, "%s!%s+0x%llx", info.dli_fname, info.dli_sname, (unsigned long long)off);
      else
        snprintf(out, cap, "%s+0x%llx", info.dli_sname, (unsigned long long)off);
      return 1;
    }
    if (info.dli_fname) {
      uintptr_t base = (uintptr_t)info.dli_fbase;
      uintptr_t off = addr >= base ? addr - base : 0;
      snprintf(out, cap, "%s+0x%llx", info.dli_fname, (unsigned long long)off);
      return 1;
    }
  }
  snprintf(out, cap, "0x%llx", (unsigned long long)addr);
  return 0;
#endif
}

static __attribute__((noinline)) int x_stack_capture_filtered(void **pcs, int max, int skip, void *marker) {
  int want = max + skip + 8;
  if (want > 256) want = 256;
  void *raw[256];
  int n = x_stack_capture_pcs(raw, want);
  /* The marker is the return address of the runtime builtin's caller (the X
     function that invoked the primitive). Locate that exact frame and drop it
     plus all inner runtime frames; user skip then drops additional callers. */
  int drop = -1;
  if (marker) {
    for (int i = 0; i < n; i++) {
      if (raw[i] == marker) { drop = i + 1; break; }
    }
  }
  if (drop < 0) drop = 4; /* deterministic fallback: capture helpers + caller */
  drop += skip;
  if (drop > n) drop = n;
  int out_n = n - drop;
  if (out_n > max) out_n = max;
  for (int i = 0; i < out_n; i++) pcs[i] = raw[drop + i];
  return out_n;
}

static __attribute__((noinline)) XVal x_builtin_backtrace_addresses(XVal skip_v, XVal max_v) {
  void *marker = __builtin_return_address(0);
  int64_t skip64 = x_int_arg(skip_v, "stacktrace.addresses skip");
  int64_t max64 = x_int_arg(max_v, "stacktrace.addresses max_frames");
  int skip = skip64 < 0 ? 0 : (skip64 > 128 ? 128 : (int)skip64);
  int max = max64 <= 0 ? 32 : (max64 > 128 ? 128 : (int)max64);
  void *pcs[128];
  int n = x_stack_capture_filtered(pcs, max, skip, marker);
  int64_t vals[128];
  for (int i = 0; i < n; i++) vals[i] = (int64_t)(uintptr_t)pcs[i];
  return x_rt_ok_int_list(n, vals);
}

static XVal x_builtin_backtrace_symbolize(XVal addr_v) {
  uintptr_t addr = (uintptr_t)x_int_arg(addr_v, "stacktrace.symbolize address");
  char buf[1200];
  x_stack_symbolize_addr(addr, buf, sizeof buf);
  return x_make_string(buf, strlen(buf));
}

static __attribute__((noinline)) XVal x_builtin_backtrace_capture(XVal skip_v) {
  void *marker = __builtin_return_address(0);
  int64_t skip64 = x_int_arg(skip_v, "stacktrace.capture skip");
  int skip = skip64 < 0 ? 0 : (skip64 > 128 ? 128 : (int)skip64);
  void *pcs[32];
  int n = x_stack_capture_filtered(pcs, 32, skip, marker);
  char bufs[32][1200];
  char *items[32];
  for (int i = 0; i < n; i++) {
    x_stack_symbolize_addr((uintptr_t)pcs[i], bufs[i], sizeof bufs[i]);
    items[i] = bufs[i];
  }
  return x_rt_ok_string_list(n, items);
}

/* ---- cooperative CPU profiling hook ---- */

#define X_PROFILE_MAX_SAMPLES 256
#define X_PROFILE_MAX_DEPTH 32
static uintptr_t x_profile_pcs[X_PROFILE_MAX_SAMPLES][X_PROFILE_MAX_DEPTH];
static int x_profile_depth[X_PROFILE_MAX_SAMPLES];
static int x_profile_count = 0;

static XVal x_builtin_profile_cpu_ns(void) {
#ifdef _WIN32
  FILETIME creation, exit_t, kernel, user;
  if (!GetProcessTimes(GetCurrentProcess(), &creation, &exit_t, &kernel, &user)) return x_int(0);
  uint64_t k = ((uint64_t)kernel.dwHighDateTime << 32) | kernel.dwLowDateTime;
  uint64_t u = ((uint64_t)user.dwHighDateTime << 32) | user.dwLowDateTime;
  return x_int((int64_t)((k + u) * 100ULL));
#else
  struct timespec ts;
  if (clock_gettime(CLOCK_PROCESS_CPUTIME_ID, &ts) != 0) return x_int(0);
  return x_int((int64_t)ts.tv_sec * 1000000000LL + (int64_t)ts.tv_nsec);
#endif
}

static XVal x_builtin_profile_thread_ns(void) {
#ifdef _WIN32
  FILETIME creation, exit_t, kernel, user;
  if (!GetThreadTimes(GetCurrentThread(), &creation, &exit_t, &kernel, &user)) return x_int(0);
  uint64_t k = ((uint64_t)kernel.dwHighDateTime << 32) | kernel.dwLowDateTime;
  uint64_t u = ((uint64_t)user.dwHighDateTime << 32) | user.dwLowDateTime;
  return x_int((int64_t)((k + u) * 100ULL));
#else
  struct timespec ts;
  if (clock_gettime(CLOCK_THREAD_CPUTIME_ID, &ts) != 0) return x_int(0);
  return x_int((int64_t)ts.tv_sec * 1000000000LL + (int64_t)ts.tv_nsec);
#endif
}

static XVal x_builtin_profile_reset(void) {
  x_profile_count = 0;
  return XV_UNIT;
}

static __attribute__((noinline)) XVal x_builtin_profile_record(XVal skip_v) {
  void *marker = __builtin_return_address(0);
  int64_t skip64 = x_int_arg(skip_v, "profile.record skip");
  int skip = skip64 < 0 ? 0 : (skip64 > 128 ? 128 : (int)skip64);
  if (x_profile_count >= X_PROFILE_MAX_SAMPLES)
    return x_rt_errmsg(6, "profile buffer is full");
  void *pcs[X_PROFILE_MAX_DEPTH];
  int n = x_stack_capture_filtered(pcs, X_PROFILE_MAX_DEPTH, skip, marker);
  int slot = x_profile_count++;
  x_profile_depth[slot] = n;
  for (int i = 0; i < n; i++) x_profile_pcs[slot][i] = (uintptr_t)pcs[i];
  return x_ok_unit();
}

static XVal x_builtin_profile_take_raw(void) {
  int n = x_profile_count;
  char *items[X_PROFILE_MAX_SAMPLES];
  char bufs[X_PROFILE_MAX_SAMPLES][X_PROFILE_MAX_DEPTH * 24];
  for (int i = 0; i < n; i++) {
    size_t w = 0;
    bufs[i][0] = '\0';
    for (int j = 0; j < x_profile_depth[i]; j++) {
      int wr = snprintf(bufs[i] + w, sizeof bufs[i] - w, "%s0x%llx",
                        j ? ";" : "", (unsigned long long)x_profile_pcs[i][j]);
      if (wr < 0 || (size_t)wr >= sizeof bufs[i] - w) break;
      w += (size_t)wr;
    }
    items[i] = bufs[i];
  }
  XVal out = x_rt_ok_string_list(n, items);
  x_profile_count = 0;
  return out;
}

static XVal x_builtin_profile_take(void) {
  int n = x_profile_count;
  char *items[X_PROFILE_MAX_SAMPLES];
  char bufs[X_PROFILE_MAX_SAMPLES][1200];
  for (int i = 0; i < n; i++) {
    size_t w = 0;
    bufs[i][0] = '\0';
    for (int j = 0; j < x_profile_depth[i]; j++) {
      char sym[400];
      x_stack_symbolize_addr(x_profile_pcs[i][j], sym, sizeof sym);
      int wr = snprintf(bufs[i] + w, sizeof bufs[i] - w, "%s%s", j ? ";" : "", sym);
      if (wr < 0 || (size_t)wr >= sizeof bufs[i] - w) break;
      w += (size_t)wr;
    }
    items[i] = bufs[i];
  }
  XVal out = x_rt_ok_string_list(n, items);
  x_profile_count = 0;
  return out;
}


/* ------------------------------------------------------------------ */
/* Extended networking: sockets, Unix sockets, DNS records, interfaces */
/* ------------------------------------------------------------------ */

typedef struct { char **items; int n; int cap; } XStrVec;

static void x_sv_push(XStrVec *v, char *s) {
  if (!s) return;
  if (v->n >= v->cap) {
    int nc = v->cap ? v->cap * 2 : 8;
    char **ni = (char **)realloc(v->items, sizeof(char *) * (size_t)nc);
    if (!ni) x_panic("out of memory");
    v->items = ni;
    v->cap = nc;
  }
  v->items[v->n++] = s;
}

static void x_sv_free(XStrVec *v) {
  for (int i = 0; i < v->n; i++) free(v->items[i]);
  free(v->items);
  v->items = NULL; v->n = 0; v->cap = 0;
}

static int x_ext_ci_eq(const char *a, const char *b) {
  while (*a && *b) {
    char ca = *a, cb = *b;
    if (ca >= 'A' && ca <= 'Z') ca = (char)(ca + 32);
    if (cb >= 'A' && cb <= 'Z') cb = (char)(cb + 32);
    if (ca != cb) return 0;
    a++; b++;
  }
  return *a == 0 && *b == 0;
}

static int x_ext_sock_family(const char *s) {
  if (x_ext_ci_eq(s, "inet") || x_ext_ci_eq(s, "ipv4") || x_ext_ci_eq(s, "af_inet")) return AF_INET;
  if (x_ext_ci_eq(s, "inet6") || x_ext_ci_eq(s, "ipv6") || x_ext_ci_eq(s, "af_inet6")) return AF_INET6;
  if (x_ext_ci_eq(s, "unix") || x_ext_ci_eq(s, "local") || x_ext_ci_eq(s, "af_unix")) return AF_UNIX;
#ifndef _WIN32
#ifdef AF_PACKET
  if (x_ext_ci_eq(s, "packet") || x_ext_ci_eq(s, "link") || x_ext_ci_eq(s, "af_packet")) return AF_PACKET;
#endif
#endif
  return -1;
}

static int x_ext_sock_kind(const char *s) {
  if (x_ext_ci_eq(s, "stream")) return SOCK_STREAM;
  if (x_ext_ci_eq(s, "dgram") || x_ext_ci_eq(s, "datagram")) return SOCK_DGRAM;
  if (x_ext_ci_eq(s, "raw")) return SOCK_RAW;
#ifdef SOCK_SEQPACKET
  if (x_ext_ci_eq(s, "seqpacket")) return SOCK_SEQPACKET;
#endif
  return -1;
}

static int x_ext_make_sockaddr(const char *host, int port, int passive,
                               struct sockaddr_storage *ss, socklen_t *slen) {
  memset(ss, 0, sizeof *ss);
  if (port < 0 || port > 65535) return 0;
  if (host[0] == '\0') {
    struct sockaddr_in *sin = (struct sockaddr_in *)ss;
    sin->sin_family = AF_INET;
    sin->sin_port = htons((unsigned short)port);
    sin->sin_addr.s_addr = htonl(INADDR_ANY);
    *slen = (socklen_t)sizeof(struct sockaddr_in);
    return 1;
  }
  struct sockaddr_in *sin = (struct sockaddr_in *)ss;
  if (inet_pton(AF_INET, host, &sin->sin_addr) == 1) {
    sin->sin_family = AF_INET;
    sin->sin_port = htons((unsigned short)port);
    *slen = (socklen_t)sizeof(struct sockaddr_in);
    return 1;
  }
  struct sockaddr_in6 *sin6 = (struct sockaddr_in6 *)ss;
  if (inet_pton(AF_INET6, host, &sin6->sin6_addr) == 1) {
    sin6->sin6_family = AF_INET6;
    sin6->sin6_port = htons((unsigned short)port);
    *slen = (socklen_t)sizeof(struct sockaddr_in6);
    return 1;
  }
  struct addrinfo hints;
  memset(&hints, 0, sizeof hints);
  hints.ai_family = AF_UNSPEC;
  hints.ai_socktype = SOCK_STREAM;
  hints.ai_flags = passive ? AI_PASSIVE : 0;
  struct addrinfo *res = NULL;
  char pbuf[16];
  snprintf(pbuf, sizeof pbuf, "%d", port);
  if (getaddrinfo(host, pbuf, &hints, &res) != 0 || !res) return 0;
  if (res->ai_addrlen > sizeof *ss) { freeaddrinfo(res); return 0; }
  memcpy(ss, res->ai_addr, res->ai_addrlen);
  *slen = (socklen_t)res->ai_addrlen;
  freeaddrinfo(res);
  return 1;
}

static XSocket x_ext_fd_arg(XVal v, const char *what) {
  return (XSocket)(intptr_t)x_int_arg(v, what);
}

#ifdef _WIN32
#ifndef AF_UNIX
#define AF_UNIX 1
#endif
typedef struct { unsigned short sun_family; char sun_path[108]; } XSunAddr;
typedef int XSunLen;
#else
typedef struct sockaddr_un XSunAddr;
typedef socklen_t XSunLen;
#endif

static XVal x_builtin_socket_open(XVal fam_v, XVal kind_v, XVal proto_v) {
  if (!x_net_init()) return x_net_init_error();
  char *fam = x_rt_cstr_from_xval(fam_v, "socket.open needs a string family");
  char *kind = x_rt_cstr_from_xval(kind_v, "socket.open needs a string socket kind");
  int domain = x_ext_sock_family(fam);
  int type = x_ext_sock_kind(kind);
  int protocol = (int)x_int_arg(proto_v, "socket.open protocol");
  free(fam); free(kind);
  if (domain < 0 || type < 0)
    return x_rt_errmsg(4, "socket.open: unsupported address family or socket kind");
  XSocket s = socket(domain, type, protocol);
  if (s == X_INVALID_SOCKET) return x_net_error(x_net_last_error());
  return x_ok_int((int64_t)(intptr_t)s);
}

static XVal x_builtin_socket_close(XVal fd_v) {
  if (!x_net_init()) return x_net_init_error();
  XSocket s = x_ext_fd_arg(fd_v, "socket.close fd");
  if (X_CLOSE_SOCKET(s) != 0) return x_net_error(x_net_last_error());
  return x_ok_unit();
}

static XVal x_builtin_socket_bind(XVal fd_v, XVal host_v, XVal port_v) {
  if (!x_net_init()) return x_net_init_error();
  XSocket s = x_ext_fd_arg(fd_v, "socket.bind fd");
  char *host = x_rt_cstr_from_xval(host_v, "socket.bind needs a host string");
  int64_t port = x_int_arg(port_v, "socket.bind port");
  struct sockaddr_storage ss;
  socklen_t slen = 0;
  int ok = x_ext_make_sockaddr(host, (int)port, 1, &ss, &slen);
  free(host);
  if (!ok) return x_rt_errmsg(4, "socket.bind: invalid address or port");
  if (bind(s, (struct sockaddr *)&ss, slen) != 0) return x_net_error(x_net_last_error());
  return x_ok_unit();
}

static XVal x_builtin_socket_connect(XVal fd_v, XVal host_v, XVal port_v) {
  if (!x_net_init()) return x_net_init_error();
  XSocket s = x_ext_fd_arg(fd_v, "socket.connect fd");
  char *host = x_rt_cstr_from_xval(host_v, "socket.connect needs a host string");
  int64_t port = x_int_arg(port_v, "socket.connect port");
  struct sockaddr_storage ss;
  socklen_t slen = 0;
  int ok = x_ext_make_sockaddr(host, (int)port, 0, &ss, &slen);
  free(host);
  if (!ok) return x_rt_errmsg(4, "socket.connect: invalid address or port");
  x_gil_release();
  int crc = connect(s, (struct sockaddr *)&ss, slen);
  int cerr = crc != 0 ? x_net_last_error() : 0;
  x_gil_acquire();
  if (crc != 0) return x_net_error(cerr);
  return x_ok_unit();
}

static XVal x_builtin_socket_listen(XVal fd_v, XVal backlog_v) {
  if (!x_net_init()) return x_net_init_error();
  XSocket s = x_ext_fd_arg(fd_v, "socket.listen fd");
  int64_t backlog = x_int_arg(backlog_v, "socket.listen backlog");
  if (backlog < 1 || backlog > 4096) backlog = 128;
  if (listen(s, (int)backlog) != 0) return x_net_error(x_net_last_error());
  return x_ok_unit();
}

static XVal x_builtin_socket_accept(XVal fd_v) {
  if (!x_net_init()) return x_net_init_error();
  XSocket s = x_ext_fd_arg(fd_v, "socket.accept fd");
  struct sockaddr_storage ss;
#ifdef _WIN32
  int slen = (int)sizeof ss;
#else
  socklen_t slen = (socklen_t)sizeof ss;
#endif
  x_gil_release();
  XSocket c = accept(s, (struct sockaddr *)&ss, &slen);
  int aerr = c == X_INVALID_SOCKET ? x_net_last_error() : 0;
  x_gil_acquire();
  if (c == X_INVALID_SOCKET) return x_net_error(aerr);
  return x_ok_int((int64_t)(intptr_t)c);
}

static XVal x_builtin_socket_send(XVal fd_v, XVal bytes_v) {
  if (!x_net_init()) return x_net_init_error();
  XSocket s = x_ext_fd_arg(fd_v, "socket.send fd");
  XBuilder *b = x_require_bytes(bytes_v, "socket.send needs Bytes");
  size_t len = b->len;
  char *copy = (char *)malloc(len ? len : 1);
  if (!copy) x_panic("out of memory");
  if (len) memcpy(copy, b->data, len);
  long long rc = 0;
  int serr = 0;
  x_gil_release();
  rc = (long long)send(s, copy, (int)len, 0);
  if (rc < 0) serr = x_net_last_error();
  x_gil_acquire();
  free(copy);
  if (rc < 0) return x_net_error(serr);
  return x_ok_int((int64_t)rc);
}

static XVal x_builtin_socket_recv(XVal fd_v, XVal max_v) {
  if (!x_net_init()) return x_net_init_error();
  XSocket s = x_ext_fd_arg(fd_v, "socket.recv fd");
  int64_t max = x_int_arg(max_v, "socket.recv max length");
  if (max < 0 || max > 1073741824LL) return x_rt_errmsg(4, "socket.recv: invalid length");
  char *buf = (char *)malloc((size_t)(max ? max : 1));
  if (!buf) x_panic("out of memory");
  x_gil_release();
  long long rc = (long long)recv(s, buf, (int)max, 0);
  int rerr = rc < 0 ? x_net_last_error() : 0;
  x_gil_acquire();
  if (rc < 0) {
    free(buf);
    return x_net_error(rerr);
  }
  XVal out = x_ok_bytes(buf, (size_t)rc);
  free(buf);
  return out;
}

static XVal x_builtin_socket_sendto(XVal fd_v, XVal bytes_v, XVal host_v, XVal port_v) {
  if (!x_net_init()) return x_net_init_error();
  XSocket s = x_ext_fd_arg(fd_v, "socket.sendto fd");
  XBuilder *b = x_require_bytes(bytes_v, "socket.sendto needs Bytes");
  char *host = x_rt_cstr_from_xval(host_v, "socket.sendto needs a host string");
  int64_t port = x_int_arg(port_v, "socket.sendto port");
  struct sockaddr_storage ss;
  socklen_t slen = 0;
  int ok = x_ext_make_sockaddr(host, (int)port, 0, &ss, &slen);
  free(host);
  if (!ok) return x_rt_errmsg(4, "socket.sendto: invalid address or port");
  size_t blen = b->len;
  char *copy = (char *)malloc(blen ? blen : 1);
  if (!copy) x_panic("out of memory");
  if (blen) memcpy(copy, b->data, blen);
  long long rc = 0;
  int serr = 0;
  x_gil_release();
  rc = (long long)sendto(s, copy, (int)blen, 0,
                         (struct sockaddr *)&ss, (int)slen);
  if (rc < 0) serr = x_net_last_error();
  x_gil_acquire();
  free(copy);
  if (rc < 0) return x_net_error(serr);
  return x_ok_int((int64_t)rc);
}

static XVal x_builtin_socket_recvfrom(XVal fd_v, XVal max_v) {
  if (!x_net_init()) return x_net_init_error();
  XSocket s = x_ext_fd_arg(fd_v, "socket.recvfrom fd");
  int64_t max = x_int_arg(max_v, "socket.recvfrom max length");
  if (max < 0 || max > 1073741824LL) return x_rt_errmsg(4, "socket.recvfrom: invalid length");
  char *buf = (char *)malloc((size_t)(max ? max : 1));
  if (!buf) x_panic("out of memory");
  struct sockaddr_storage ss;
  memset(&ss, 0, sizeof ss);
#ifdef _WIN32
  int slen = (int)sizeof ss;
#else
  socklen_t slen = (socklen_t)sizeof ss;
#endif
  x_gil_release();
  long long rc = (long long)recvfrom(s, buf, (int)max, 0, (struct sockaddr *)&ss, &slen);
  int rerr = rc < 0 ? x_net_last_error() : 0;
  x_gil_acquire();
  if (rc < 0) {
    free(buf);
    return x_net_error(rerr);
  }
  char host[INET6_ADDRSTRLEN];
  host[0] = '\0';
  int port = 0;
  if (ss.ss_family == AF_INET) {
    struct sockaddr_in *sin = (struct sockaddr_in *)&ss;
    inet_ntop(AF_INET, &sin->sin_addr, host, sizeof host);
    port = (int)ntohs(sin->sin_port);
  } else if (ss.ss_family == AF_INET6) {
    struct sockaddr_in6 *sin6 = (struct sockaddr_in6 *)&ss;
    inet_ntop(AF_INET6, &sin6->sin6_addr, host, sizeof host);
    port = (int)ntohs(sin6->sin6_port);
  }
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal data = x_rt_bytes_from_data(buf, (size_t)rc);
  XVal vals[3] = { data, x_make_string(host, strlen(host)), x_int((int64_t)port) };
  XVal tup = x_make_tuple(3, vals);
  XVal out = x_rt_result2(0, tup);
  x_gc_suppress = old;
  free(buf);
  return out;
}

static XVal x_builtin_socket_get_option(XVal fd_v, XVal level_v, XVal name_v, XVal max_v) {
  if (!x_net_init()) return x_net_init_error();
  XSocket s = x_ext_fd_arg(fd_v, "socket.getOption fd");
  int level = (int)x_int_arg(level_v, "socket.getOption level");
  int name = (int)x_int_arg(name_v, "socket.getOption option");
  int64_t max = x_int_arg(max_v, "socket.getOption max length");
  if (max < 0 || max > 1073741824LL) return x_rt_errmsg(4, "socket.getOption: invalid length");
  char *buf = (char *)malloc((size_t)(max ? max : 1));
  if (!buf) x_panic("out of memory");
#ifdef _WIN32
  int len = (int)max;
  int rc = getsockopt(s, level, name, buf, &len);
#else
  socklen_t len = (socklen_t)max;
  int rc = getsockopt(s, level, name, buf, &len);
#endif
  if (rc != 0) {
    int err = x_net_last_error();
    free(buf);
    return x_net_error(err);
  }
  XVal out = x_ok_bytes(buf, (size_t)len);
  free(buf);
  return out;
}

static XVal x_builtin_socket_set_option(XVal fd_v, XVal level_v, XVal name_v, XVal bytes_v) {
  if (!x_net_init()) return x_net_init_error();
  XSocket s = x_ext_fd_arg(fd_v, "socket.setOption fd");
  int level = (int)x_int_arg(level_v, "socket.setOption level");
  int name = (int)x_int_arg(name_v, "socket.setOption option");
  XBuilder *b = x_require_bytes(bytes_v, "socket.setOption needs Bytes");
#ifdef _WIN32
  int rc = setsockopt(s, level, name, (const char *)b->data, (int)b->len);
#else
  int rc = setsockopt(s, level, name, (const void *)b->data, (socklen_t)b->len);
#endif
  if (rc != 0) return x_net_error(x_net_last_error());
  return x_ok_unit();
}

static int x_ext_opt_level(const char *s) {
  if (x_ext_ci_eq(s, "socket") || x_ext_ci_eq(s, "sol_socket")) return SOL_SOCKET;
  if (x_ext_ci_eq(s, "ip") || x_ext_ci_eq(s, "ipv4") || x_ext_ci_eq(s, "ipproto_ip")) return IPPROTO_IP;
  if (x_ext_ci_eq(s, "ipv6") || x_ext_ci_eq(s, "ipproto_ipv6")) return IPPROTO_IPV6;
  if (x_ext_ci_eq(s, "tcp") || x_ext_ci_eq(s, "ipproto_tcp")) return IPPROTO_TCP;
#ifdef IPPROTO_UDP
  if (x_ext_ci_eq(s, "udp") || x_ext_ci_eq(s, "ipproto_udp")) return IPPROTO_UDP;
#endif
  return -1;
}

static int x_ext_opt_name(int level, const char *s) {
  if (level == SOL_SOCKET) {
    if (x_ext_ci_eq(s, "reuseaddr")) return SO_REUSEADDR;
    if (x_ext_ci_eq(s, "keepalive")) return SO_KEEPALIVE;
    if (x_ext_ci_eq(s, "broadcast")) return SO_BROADCAST;
    if (x_ext_ci_eq(s, "rcvbuf")) return SO_RCVBUF;
    if (x_ext_ci_eq(s, "sndbuf")) return SO_SNDBUF;
    if (x_ext_ci_eq(s, "error")) return SO_ERROR;
    if (x_ext_ci_eq(s, "type")) return SO_TYPE;
    if (x_ext_ci_eq(s, "debug")) return SO_DEBUG;
#ifdef SO_REUSEPORT
    if (x_ext_ci_eq(s, "reuseport")) return SO_REUSEPORT;
#endif
#ifdef SO_ACCEPTCONN
    if (x_ext_ci_eq(s, "acceptconn")) return SO_ACCEPTCONN;
#endif
    return -1;
  }
  if (level == IPPROTO_TCP) {
#ifdef TCP_NODELAY
    if (x_ext_ci_eq(s, "nodelay")) return TCP_NODELAY;
#endif
    return -1;
  }
  return -1;
}

static XVal x_builtin_socket_set_option_int(XVal fd_v, XVal level_v, XVal name_v, XVal value_v) {
  if (!x_net_init()) return x_net_init_error();
  XSocket s = x_ext_fd_arg(fd_v, "socket.setOptionInt fd");
  char *ls = x_rt_cstr_from_xval(level_v, "socket.setOptionInt needs a level string");
  char *ns = x_rt_cstr_from_xval(name_v, "socket.setOptionInt needs an option string");
  int level = x_ext_opt_level(ls);
  int name = level >= 0 ? x_ext_opt_name(level, ns) : -1;
  free(ls); free(ns);
  if (level < 0 || name < 0) return x_rt_errmsg(4, "socket.setOptionInt: unknown level or option");
  int val = (int)x_int_arg(value_v, "socket.setOptionInt value");
  int rc = setsockopt(s, level, name, (const char *)&val, (socklen_t)sizeof val);
  if (rc != 0) return x_net_error(x_net_last_error());
  return x_ok_unit();
}

static XVal x_builtin_socket_get_option_int(XVal fd_v, XVal level_v, XVal name_v) {
  if (!x_net_init()) return x_net_init_error();
  XSocket s = x_ext_fd_arg(fd_v, "socket.getOptionInt fd");
  char *ls = x_rt_cstr_from_xval(level_v, "socket.getOptionInt needs a level string");
  char *ns = x_rt_cstr_from_xval(name_v, "socket.getOptionInt needs an option string");
  int level = x_ext_opt_level(ls);
  int name = level >= 0 ? x_ext_opt_name(level, ns) : -1;
  free(ls); free(ns);
  if (level < 0 || name < 0) return x_rt_errmsg(4, "socket.getOptionInt: unknown level or option");
  int val = 0;
#ifdef _WIN32
  int len = (int)sizeof val;
#else
  socklen_t len = (socklen_t)sizeof val;
#endif
  if (getsockopt(s, level, name, (char *)&val, &len) != 0)
    return x_net_error(x_net_last_error());
  return x_ok_int((int64_t)val);
}

static XVal x_builtin_socket_pair(XVal kind_v) {
#ifdef _WIN32
  (void)kind_v;
  return x_raw_unsupported("socket.pair");
#else
  char *kind = x_rt_cstr_from_xval(kind_v, "socket.pair needs a kind string");
  int type = x_ext_sock_kind(kind);
  free(kind);
  if (type < 0) return x_rt_errmsg(4, "socket.pair: unsupported socket kind");
  int sv[2] = { -1, -1 };
  if (socketpair(AF_UNIX, type, 0, sv) != 0) return x_net_error(errno);
  int64_t vals[2] = { (int64_t)sv[0], (int64_t)sv[1] };
  return x_rt_ok_int_list(2, vals);
#endif
}

/* ---- Unix domain sockets ---- */

static int x_ext_unix_addr(const char *path, XSunAddr *sun, XSunLen *len) {
  memset(sun, 0, sizeof *sun);
  /* Windows AF_UNIX sockets take a filesystem path (converted to UTF-16 by
     the kernel) when WSASocketW was created without WSA_FLAG_NO_HANDLE_INHERIT
     path restrictions; the ANSI sockaddr_un layout matches the kernel's
     expectation for the bind path length. */
  size_t plen = strlen(path);
  if (plen == 0 || plen >= sizeof sun->sun_path) return 0;
  sun->sun_family = (unsigned short)AF_UNIX;
  memcpy(sun->sun_path, path, plen + 1);
  *len = (XSunLen)(offsetof(XSunAddr, sun_path) + plen + 1);
#ifdef _WIN32
  /* Windows expects the exact length of the path (without trailing NUL)
     for AF_UNIX bind/connect; including the NUL makes bind fail with
     WSAEINVAL in some builds. */
  *len = (XSunLen)(offsetof(XSunAddr, sun_path) + plen);
#endif
  return 1;
}

static XVal x_builtin_net_unix_socket(XVal kind_v) {
  if (!x_net_init()) return x_net_init_error();
  char *kind = x_rt_cstr_from_xval(kind_v, "net.unixSocket needs a kind string");
  int type = x_ext_sock_kind(kind);
  free(kind);
  if (type < 0) return x_rt_errmsg(4, "net.unixSocket: unsupported socket kind");
#ifdef _WIN32
  SOCKET s = socket(AF_UNIX, type, 0);
  if (s == INVALID_SOCKET) return x_net_error(WSAGetLastError());
  return x_ok_int((int64_t)(uintptr_t)s);
#else
  int s = socket(AF_UNIX, type, 0);
  if (s < 0) return x_net_error(errno);
  return x_ok_int((int64_t)s);
#endif
}

static XVal x_builtin_net_unix_bind(XVal fd_v, XVal path_v) {
  if (!x_net_init()) return x_net_init_error();
#ifdef _WIN32
  SOCKET s = (SOCKET)(uintptr_t)x_int_arg(fd_v, "net.unixBind fd");
#else
  int s = (int)x_int_arg(fd_v, "net.unixBind fd");
#endif
  char *path = x_rt_cstr_from_xval(path_v, "net.unixBind needs a path string");
  XSunAddr sun;
  XSunLen len = 0;
  int ok = x_ext_unix_addr(path, &sun, &len);
  free(path);
  if (!ok) return x_rt_errmsg(4, "net.unixBind: invalid socket path");
  if (bind(s, (struct sockaddr *)&sun, len) != 0) return x_net_error(x_net_last_error());
  return x_ok_unit();
}

static XVal x_builtin_net_unix_connect(XVal fd_v, XVal path_v) {
  if (!x_net_init()) return x_net_init_error();
#ifdef _WIN32
  SOCKET s = (SOCKET)(uintptr_t)x_int_arg(fd_v, "net.unixConnect fd");
#else
  int s = (int)x_int_arg(fd_v, "net.unixConnect fd");
#endif
  char *path = x_rt_cstr_from_xval(path_v, "net.unixConnect needs a path string");
  XSunAddr sun;
  XSunLen len = 0;
  int ok = x_ext_unix_addr(path, &sun, &len);
  free(path);
  if (!ok) return x_rt_errmsg(4, "net.unixConnect: invalid socket path");
  x_gil_release();
  int crc = connect(s, (struct sockaddr *)&sun, len);
  int cerr = crc != 0 ? x_net_last_error() : 0;
  x_gil_acquire();
  if (crc != 0) return x_net_error(cerr);
  return x_ok_unit();
}

static XVal x_builtin_net_unix_listen(XVal fd_v, XVal backlog_v) {
  if (!x_net_init()) return x_net_init_error();
#ifdef _WIN32
  SOCKET s = (SOCKET)(uintptr_t)x_int_arg(fd_v, "net.unixListen fd");
#else
  int s = (int)x_int_arg(fd_v, "net.unixListen fd");
#endif
  int64_t backlog = x_int_arg(backlog_v, "net.unixListen backlog");
  if (backlog < 1 || backlog > 4096) backlog = 128;
  x_gil_release();
  int lrc = listen(s, (int)backlog);
  int lerr = lrc != 0 ? x_net_last_error() : 0;
  x_gil_acquire();
  if (lrc != 0) return x_net_error(lerr);
  return x_ok_unit();
}

static XVal x_builtin_net_unix_accept(XVal fd_v) {
  if (!x_net_init()) return x_net_init_error();
#ifdef _WIN32
  SOCKET s = (SOCKET)(uintptr_t)x_int_arg(fd_v, "net.unixAccept fd");
  x_gil_release();
  SOCKET c = accept(s, NULL, NULL);
  int aerr = c == INVALID_SOCKET ? WSAGetLastError() : 0;
  x_gil_acquire();
  if (c == INVALID_SOCKET) return x_net_error(aerr);
  return x_ok_int((int64_t)(uintptr_t)c);
#else
  int s = (int)x_int_arg(fd_v, "net.unixAccept fd");
  x_gil_release();
  int c = accept(s, NULL, NULL);
  int aerr = c < 0 ? errno : 0;
  x_gil_acquire();
  if (c < 0) return x_net_error(aerr);
  return x_ok_int((int64_t)c);
#endif
}

#ifdef _WIN32
static XVal x_ext_win_loopback_pair(int type) {
  if (type == SOCK_STREAM) {
    SOCKET ls = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
    if (ls == INVALID_SOCKET) return x_net_error(WSAGetLastError());
    struct sockaddr_in sa;
    memset(&sa, 0, sizeof sa);
    sa.sin_family = AF_INET;
    sa.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    sa.sin_port = 0;
    if (bind(ls, (struct sockaddr *)&sa, (int)sizeof sa) != 0) {
      int e = WSAGetLastError(); closesocket(ls); return x_net_error(e);
    }
    int alen = (int)sizeof sa;
    if (getsockname(ls, (struct sockaddr *)&sa, &alen) != 0) {
      int e = WSAGetLastError(); closesocket(ls); return x_net_error(e);
    }
    if (listen(ls, 1) != 0) {
      int e = WSAGetLastError(); closesocket(ls); return x_net_error(e);
    }
    SOCKET c = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
    if (c == INVALID_SOCKET) {
      int e = WSAGetLastError(); closesocket(ls); return x_net_error(e);
    }
    if (connect(c, (struct sockaddr *)&sa, (int)sizeof sa) != 0) {
      int e = WSAGetLastError(); closesocket(c); closesocket(ls); return x_net_error(e);
    }
    SOCKET a = accept(ls, NULL, NULL);
    int ee = WSAGetLastError();
    closesocket(ls);
    if (a == INVALID_SOCKET) { closesocket(c); return x_net_error(ee); }
    int64_t vals[2] = { (int64_t)(uintptr_t)a, (int64_t)(uintptr_t)c };
    return x_rt_ok_int_list(2, vals);
  }
  if (type == SOCK_DGRAM) {
    SOCKET a = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
    SOCKET b = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
    if (a == INVALID_SOCKET || b == INVALID_SOCKET) {
      int e = WSAGetLastError(); if (a != INVALID_SOCKET) closesocket(a); if (b != INVALID_SOCKET) closesocket(b);
      return x_net_error(e);
    }
    struct sockaddr_in sa, sb;
    memset(&sa, 0, sizeof sa); memset(&sb, 0, sizeof sb);
    sa.sin_family = AF_INET; sa.sin_addr.s_addr = htonl(INADDR_LOOPBACK); sa.sin_port = 0;
    sb = sa;
    if (bind(a, (struct sockaddr *)&sa, (int)sizeof sa) != 0 ||
        bind(b, (struct sockaddr *)&sb, (int)sizeof sb) != 0) {
      int e = WSAGetLastError(); closesocket(a); closesocket(b); return x_net_error(e);
    }
    int alen = (int)sizeof sa, blen = (int)sizeof sb;
    if (getsockname(a, (struct sockaddr *)&sa, &alen) != 0 ||
        getsockname(b, (struct sockaddr *)&sb, &blen) != 0) {
      int e = WSAGetLastError(); closesocket(a); closesocket(b); return x_net_error(e);
    }
    if (connect(a, (struct sockaddr *)&sb, blen) != 0 ||
        connect(b, (struct sockaddr *)&sa, alen) != 0) {
      int e = WSAGetLastError(); closesocket(a); closesocket(b); return x_net_error(e);
    }
    int64_t vals[2] = { (int64_t)(uintptr_t)a, (int64_t)(uintptr_t)b };
    return x_rt_ok_int_list(2, vals);
  }
  return x_rt_errmsg(7, "net.unixSocketpair: unsupported socket kind on Windows");
}
#endif

static XVal x_builtin_net_unix_socketpair(XVal kind_v) {
  if (!x_net_init()) return x_net_init_error();
  char *kind = x_rt_cstr_from_xval(kind_v, "net.unixSocketpair needs a kind string");
  int type = x_ext_sock_kind(kind);
  free(kind);
  if (type < 0) return x_rt_errmsg(4, "net.unixSocketpair: unsupported socket kind");
#ifdef _WIN32
  return x_ext_win_loopback_pair(type);
#else
  int sv[2] = { -1, -1 };
  if (socketpair(AF_UNIX, type, 0, sv) != 0) return x_net_error(errno);
  int64_t vals[2] = { (int64_t)sv[0], (int64_t)sv[1] };
  return x_rt_ok_int_list(2, vals);
#endif
}

static XVal x_builtin_net_unix_sendto(XVal fd_v, XVal bytes_v, XVal path_v) {
  if (!x_net_init()) return x_net_init_error();
#ifdef _WIN32
  SOCKET s = (SOCKET)(uintptr_t)x_int_arg(fd_v, "net.unixSendto fd");
#else
  int s = (int)x_int_arg(fd_v, "net.unixSendto fd");
#endif
  XBuilder *b = x_require_bytes(bytes_v, "net.unixSendto needs Bytes");
  char *path = x_rt_cstr_from_xval(path_v, "net.unixSendto needs a path string");
  XSunAddr sun;
  XSunLen len = 0;
  int ok = x_ext_unix_addr(path, &sun, &len);
  free(path);
  if (!ok) return x_rt_errmsg(4, "net.unixSendto: invalid socket path");
  size_t blen = b->len;
  char *copy = (char *)malloc(blen ? blen : 1);
  if (!copy) x_panic("out of memory");
  if (blen) memcpy(copy, b->data, blen);
#ifdef _WIN32
  int rc = 0;
  int serr = 0;
  x_gil_release();
  rc = sendto(s, copy, (int)blen, 0, (struct sockaddr *)&sun, len);
  if (rc == SOCKET_ERROR) serr = WSAGetLastError();
  x_gil_acquire();
  free(copy);
  if (rc == SOCKET_ERROR) return x_net_error(serr);
  return x_ok_int((int64_t)rc);
#else
  ssize_t rc = 0;
  int serr = 0;
  x_gil_release();
  rc = sendto(s, copy, blen, 0, (struct sockaddr *)&sun, len);
  if (rc < 0) serr = errno;
  x_gil_acquire();
  free(copy);
  if (rc < 0) return x_net_error(serr);
  return x_ok_int((int64_t)rc);
#endif
}

static XVal x_builtin_net_unix_recvfrom(XVal fd_v, XVal max_v) {
  if (!x_net_init()) return x_net_init_error();
#ifdef _WIN32
  SOCKET s = (SOCKET)(uintptr_t)x_int_arg(fd_v, "net.unixRecvfrom fd");
#else
  int s = (int)x_int_arg(fd_v, "net.unixRecvfrom fd");
#endif
  int64_t max = x_int_arg(max_v, "net.unixRecvfrom max length");
  if (max < 0 || max > 1073741824LL) return x_rt_errmsg(4, "net.unixRecvfrom: invalid length");
  char *buf = (char *)malloc((size_t)(max ? max : 1));
  if (!buf) x_panic("out of memory");
  XSunAddr sun;
  memset(&sun, 0, sizeof sun);
  XSunLen slen = (XSunLen)sizeof sun;
#ifdef _WIN32
  x_gil_release();
  int rc = recvfrom(s, buf, (int)max, 0, (struct sockaddr *)&sun, &slen);
  int rerr = rc == SOCKET_ERROR ? WSAGetLastError() : 0;
  x_gil_acquire();
  if (rc == SOCKET_ERROR) {
    free(buf);
    return x_net_error(rerr);
  }
#else
  x_gil_release();
  ssize_t rc = recvfrom(s, buf, (size_t)max, 0, (struct sockaddr *)&sun, &slen);
  int rerr = rc < 0 ? errno : 0;
  x_gil_acquire();
  if (rc < 0) {
    free(buf);
    return x_net_error(rerr);
  }
#endif
  char pathbuf[sizeof sun.sun_path + 1];
  size_t plen = 0;
  if ((size_t)slen > offsetof(XSunAddr, sun_path)) {
    plen = (size_t)slen - offsetof(XSunAddr, sun_path);
    if (plen > sizeof sun.sun_path) plen = sizeof sun.sun_path;
    memcpy(pathbuf, sun.sun_path, plen);
    pathbuf[plen] = '\0';
    if (plen > 0 && pathbuf[0] == '\0') {
      /* abstract namespace: represent leading NUL as '@' */
      pathbuf[0] = '@';
    }
  } else {
    pathbuf[0] = '\0';
  }
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal data = x_rt_bytes_from_data(buf, (size_t)rc);
  XVal vals[2] = { data, x_make_string(pathbuf, strlen(pathbuf)) };
  XVal tup = x_make_tuple(2, vals);
  XVal out = x_rt_result2(0, tup);
  x_gc_suppress = old;
  free(buf);
  return out;
}

/* ---- socket address, duplication, and IO handle export ---- */

static XSocket x_ext_dup_socket(XSocket s) {
#ifdef _WIN32
  WSAPROTOCOL_INFOW info;
  memset(&info, 0, sizeof info);
  if (WSADuplicateSocketW(s, GetCurrentProcessId(), &info) != 0)
    return INVALID_SOCKET;
  return WSASocketW(info.iAddressFamily, info.iSocketType, info.iProtocol, &info, 0, 0);
#else
  return dup(s);
#endif
}

static XVal x_ext_socket_address(XSocket s, int peer) {
  struct sockaddr_storage ss;
  memset(&ss, 0, sizeof ss);
  XSunLen slen = (XSunLen)sizeof ss;
  int rc = peer ? getpeername(s, (struct sockaddr *)&ss, &slen)
                : getsockname(s, (struct sockaddr *)&ss, &slen);
  if (rc != 0) return x_net_error(x_net_last_error());
  char host[INET6_ADDRSTRLEN + 128];
  host[0] = '\0';
  int port = 0;
  int fam = (int)((struct sockaddr *)&ss)->sa_family;
  if (fam == AF_INET) {
    struct sockaddr_in *sin = (struct sockaddr_in *)&ss;
    inet_ntop(AF_INET, &sin->sin_addr, host, sizeof host);
    port = (int)ntohs(sin->sin_port);
  } else if (fam == AF_INET6) {
    struct sockaddr_in6 *sin6 = (struct sockaddr_in6 *)&ss;
    inet_ntop(AF_INET6, &sin6->sin6_addr, host, sizeof host);
    port = (int)ntohs(sin6->sin6_port);
  } else if (fam == AF_UNIX) {
    XSunAddr *sun = (XSunAddr *)&ss;
    size_t off = offsetof(XSunAddr, sun_path);
    size_t plen = (size_t)slen > off ? (size_t)slen - off : 0;
    if (plen > sizeof sun->sun_path) plen = sizeof sun->sun_path;
    if (plen > sizeof host - 1) plen = sizeof host - 1;
    memcpy(host, sun->sun_path, plen);
    host[plen] = '\0';
    if (plen > 0 && host[0] == '\0') host[0] = '@';
    port = 0;
  } else {
    return x_rt_errmsg(7, "socket address: unsupported address family");
  }
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal vals[2] = { x_make_string(host, strlen(host)), x_int((int64_t)port) };
  XVal tup = x_make_tuple(2, vals);
  XVal out = x_rt_result2(0, tup);
  x_gc_suppress = old;
  return out;
}

static XVal x_builtin_socket_getsockname(XVal fd_v) {
  if (!x_net_init()) return x_net_init_error();
  return x_ext_socket_address(x_ext_fd_arg(fd_v, "socket.getsockname fd"), 0);
}

static XVal x_builtin_socket_getpeername(XVal fd_v) {
  if (!x_net_init()) return x_net_init_error();
  return x_ext_socket_address(x_ext_fd_arg(fd_v, "socket.getpeername fd"), 1);
}

static XVal x_builtin_socket_address(XVal fd_v, XVal peer_v) {
  if (!x_net_init()) return x_net_init_error();
  return x_ext_socket_address(x_ext_fd_arg(fd_v, "socket.address fd"), x_bool_req(peer_v, "socket.address peer flag") ? 1 : 0);
}

static XVal x_builtin_socket_dup(XVal fd_v) {
  if (!x_net_init()) return x_net_init_error();
  XSocket s = x_ext_fd_arg(fd_v, "socket.dup fd");
  XSocket ns = x_ext_dup_socket(s);
  if (ns == X_INVALID_SOCKET) return x_net_error(x_net_last_error());
  return x_ok_int((int64_t)(intptr_t)ns);
}

static XVal x_builtin_io_from_fd(XVal fd_v) {
  if (!x_net_init()) return x_net_init_error();
  XSocket s = x_ext_fd_arg(fd_v, "io.from_fd fd");
#ifdef _WIN32
  XSocket ns = x_ext_dup_socket(s);
  if (ns == X_INVALID_SOCKET) return x_net_error(x_net_last_error());
  XFileSlot *slot = x_file_alloc_slot();
  if (!slot) { closesocket(ns); return x_rt_errmsg(10, "io.from_fd: too many open handles"); }
  slot->kind = 1;
  slot->sock = (intptr_t)ns;
  slot->clearsock = x_net_dup_socket(ns);
  return x_ok_int((int64_t)(slot - x_files) + 1);
#else
  int stype = 0;
  socklen_t sl = (socklen_t)sizeof stype;
  int is_sock = getsockopt(s, SOL_SOCKET, SO_TYPE, &stype, &sl) == 0;
  XSocket ns = is_sock ? x_ext_dup_socket(s) : dup(s);
  if (ns == X_INVALID_SOCKET) return x_net_error(x_net_last_error());
  XFileSlot *slot = x_file_alloc_slot();
  if (!slot) { close(ns); return x_rt_errmsg(10, "io.from_fd: too many open handles"); }
  slot->kind = is_sock ? 1 : 2;
  if (is_sock) {
    slot->sock = (intptr_t)ns;
    slot->clearsock = x_net_dup_socket(ns);
  } else {
    slot->rawfd = ns;
  }
  return x_ok_int((int64_t)(slot - x_files) + 1);
#endif
}

static XVal x_builtin_io_fd(XVal handle_v) {
  int64_t handle = x_int_arg(handle_v, "io.fd handle");
  XFileSlot *slot = x_file_slot(handle, false);
  if (!slot) return x_rt_errmsg(11, "io.fd: handle is closed or invalid");
  if (slot->kind == 1) return x_ok_int((int64_t)slot->sock);
  if (slot->kind == 2) return x_ok_int((int64_t)slot->rawfd);
  if (!slot->fp) return x_rt_errmsg(11, "io.fd: handle has no descriptor");
#ifdef _WIN32
  int fd = _fileno(slot->fp);
#else
  int fd = fileno(slot->fp);
#endif
  if (fd < 0) return x_rt_errmsg(10, "io.fd: handle has no descriptor");
  return x_ok_int((int64_t)fd);
}

/* ---- DNS record lookups (A/AAAA/CNAME/MX/NS/TXT/SRV/PTR) ---- */

static int x_dns_type_from_name(const char *s) {
  if (x_ext_ci_eq(s, "A")) return 1;
  if (x_ext_ci_eq(s, "NS")) return 2;
  if (x_ext_ci_eq(s, "CNAME")) return 5;
  if (x_ext_ci_eq(s, "PTR")) return 12;
  if (x_ext_ci_eq(s, "MX")) return 15;
  if (x_ext_ci_eq(s, "TXT")) return 16;
  if (x_ext_ci_eq(s, "AAAA")) return 28;
  if (x_ext_ci_eq(s, "SRV")) return 33;
  return -1;
}

#ifndef _WIN32
typedef int (*x_res_query_fn_t)(const char *, int, int, unsigned char *, int);

static x_res_query_fn_t x_ext_res_query_fn(void) {
  static x_res_query_fn_t fn = NULL;
  static int tried = 0;
  if (!tried) {
    tried = 1;
    void *sym = dlsym(RTLD_DEFAULT, "res_query");
    if (!sym) {
      void *h = dlopen("libresolv.so.2", RTLD_LAZY);
      if (!h) h = dlopen("libresolv.dylib", RTLD_LAZY);
      if (h) sym = dlsym(h, "res_query");
    }
    if (sym) {
      union { void *p; x_res_query_fn_t f; } c;
      c.p = sym;
      fn = c.f;
    }
  }
  return fn;
}

static int x_dns_name_end(const unsigned char *msg, int len, int off) {
  int guard = 0;
  while (off >= 0 && off < len && guard++ < 512) {
    unsigned char c = msg[off];
    if (c == 0) return off + 1;
    if ((c & 0xC0) == 0xC0) return (off + 2 <= len) ? off + 2 : -1;
    if (c & 0xC0) return -1;
    off += 1 + c;
  }
  return -1;
}

static int x_dns_decode_name(const unsigned char *msg, int len, int off, char *out, size_t cap) {
  size_t w = 0;
  int guard = 0;
  int jumped = 0;
  int end = -1;
  while (off >= 0 && off < len && guard++ < 512) {
    unsigned char c = msg[off];
    if (c == 0) {
      if (!jumped) end = off + 1;
      break;
    }
    if ((c & 0xC0) == 0xC0) {
      if (off + 1 >= len) return -1;
      if (!jumped) { end = off + 2; jumped = 1; }
      off = ((c & 0x3F) << 8) | msg[off + 1];
      continue;
    }
    if (c & 0xC0) return -1;
    off++;
    if (off + c > len) return -1;
    if (w > 0) {
      if (w + 1 >= cap) return -1;
      out[w++] = '.';
    }
    if (w + c >= cap) return -1;
    memcpy(out + w, msg + off, c);
    w += c;
    off += c;
  }
  if (end < 0) {
    if (jumped) end = off;
    else return -1;
  }
  out[w] = '\0';
  return end;
}

static int x_dns_parse_answers(const unsigned char *msg, int len, int qtype, XStrVec *out) {
  if (len < 12) return -1;
  int qd = (msg[4] << 8) | msg[5];
  int an = (msg[6] << 8) | msg[7];
  int off = 12;
  for (int i = 0; i < qd; i++) {
    off = x_dns_name_end(msg, len, off);
    if (off < 0 || off + 4 > len) return -1;
    off += 4;
  }
  for (int i = 0; i < an; i++) {
    off = x_dns_name_end(msg, len, off);
    if (off < 0 || off + 10 > len) return -1;
    int type = (msg[off] << 8) | msg[off + 1];
    int cls = (msg[off + 2] << 8) | msg[off + 3];
    int rdlen = (msg[off + 8] << 8) | msg[off + 9];
    off += 10;
    if (off + rdlen > len) return -1;
    int rdata = off;
    if (cls == 1 && type == qtype) {
      if (type == 1 && rdlen >= 4) {
        char buf[INET_ADDRSTRLEN];
        if (inet_ntop(AF_INET, msg + rdata, buf, sizeof buf)) {
          char *cp = (char *)malloc(strlen(buf) + 1);
          if (!cp) x_panic("out of memory");
          strcpy(cp, buf);
          x_sv_push(out, cp);
        }
      } else if (type == 28 && rdlen >= 16) {
        char buf[INET6_ADDRSTRLEN];
        if (inet_ntop(AF_INET6, msg + rdata, buf, sizeof buf)) {
          char *cp = (char *)malloc(strlen(buf) + 1);
          if (!cp) x_panic("out of memory");
          strcpy(cp, buf);
          x_sv_push(out, cp);
        }
      } else if (type == 15 && rdlen >= 3) {
        unsigned pref = (unsigned)((msg[rdata] << 8) | msg[rdata + 1]);
        char name[1024];
        if (x_dns_decode_name(msg, len, rdata + 2, name, sizeof name) >= 0) {
          char *s = (char *)malloc(strlen(name) + 32);
          if (!s) x_panic("out of memory");
          snprintf(s, strlen(name) + 32, "%u|%s", pref, name);
          x_sv_push(out, s);
        }
      } else if (type == 33 && rdlen >= 7) {
        unsigned pri = (unsigned)((msg[rdata] << 8) | msg[rdata + 1]);
        unsigned weight = (unsigned)((msg[rdata + 2] << 8) | msg[rdata + 3]);
        unsigned port = (unsigned)((msg[rdata + 4] << 8) | msg[rdata + 5]);
        char target[1024];
        if (x_dns_decode_name(msg, len, rdata + 6, target, sizeof target) >= 0) {
          char *s = (char *)malloc(strlen(target) + 64);
          if (!s) x_panic("out of memory");
          snprintf(s, strlen(target) + 64, "%u|%u|%u|%s", pri, weight, port, target);
          x_sv_push(out, s);
        }
      } else if (type == 16) {
        char *s = (char *)malloc((size_t)rdlen + 1);
        if (!s) x_panic("out of memory");
        size_t w = 0;
        int p = rdata;
        int end = rdata + rdlen;
        while (p < end) {
          int l = msg[p++];
          if (p + l > end) break;
          memcpy(s + w, msg + p, (size_t)l);
          w += (size_t)l;
          p += l;
        }
        s[w] = '\0';
        x_sv_push(out, s);
      } else if (type == 2 || type == 5 || type == 12) {
        char name[1024];
        if (x_dns_decode_name(msg, len, rdata, name, sizeof name) >= 0) {
          char *s = (char *)malloc(strlen(name) + 1);
          if (!s) x_panic("out of memory");
          strcpy(s, name);
          x_sv_push(out, s);
        }
      }
    }
    off += rdlen;
  }
  return 0;
}
#endif

static XVal x_builtin_net_dns_lookup(XVal name_v, XVal kind_v) {
  char *name = x_rt_cstr_from_xval(name_v, "net.dnsLookup needs a name string");
  char *kind = x_rt_cstr_from_xval(kind_v, "net.dnsLookup needs a record type string");
  int qtype = x_dns_type_from_name(kind);
  free(kind);
  if (qtype < 0) { free(name); return x_rt_errmsg(4, "net.dnsLookup: unsupported record type"); }
  XStrVec out;
  memset(&out, 0, sizeof out);
#ifdef _WIN32
  if (!x_net_init()) { free(name); return x_net_init_error(); }
  wchar_t *wname = x_rt_wide_from_utf8(name);
  free(name);
  if (!wname) return x_rt_errmsg(4, "net.dnsLookup: invalid UTF-8 name");
  PDNS_RECORDW res = NULL;
  DNS_STATUS rc = DnsQuery_W(wname, (WORD)qtype, DNS_QUERY_STANDARD, NULL, (PDNS_RECORD *)&res, NULL);
  free(wname);
  if (rc != 0) {
    if (rc == DNS_ERROR_RCODE_NAME_ERROR) return x_rt_errmsg(1, "DNS name not found");
    return x_rt_windows_error((DWORD)rc);
  }
  for (PDNS_RECORDW r = res; r; r = r->pNext) {
    if (r->wType != (WORD)qtype) continue;
    if (qtype == 1) {
      char buf[INET_ADDRSTRLEN];
      if (inet_ntop(AF_INET, &r->Data.A.IpAddress, buf, sizeof buf)) {
        char *s = (char *)malloc(strlen(buf) + 1);
        if (!s) x_panic("out of memory");
        strcpy(s, buf);
        x_sv_push(&out, s);
      }
    } else if (qtype == 28) {
      char buf[INET6_ADDRSTRLEN];
      if (inet_ntop(AF_INET6, &r->Data.AAAA.Ip6Address, buf, sizeof buf)) {
        char *s = (char *)malloc(strlen(buf) + 1);
        if (!s) x_panic("out of memory");
        strcpy(s, buf);
        x_sv_push(&out, s);
      }
    } else if (qtype == 15) {
      char *host = x_rt_utf8_from_wide(r->Data.MX.pNameExchange);
      if (host) {
        size_t n = strlen(host) + 32;
        char *s = (char *)malloc(n);
        if (!s) x_panic("out of memory");
        snprintf(s, n, "%u|%s", (unsigned)r->Data.MX.wPreference, host);
        free(host);
        x_sv_push(&out, s);
      }
    } else if (qtype == 33) {
      char *host = x_rt_utf8_from_wide(r->Data.SRV.pNameTarget);
      if (host) {
        size_t n = strlen(host) + 64;
        char *s = (char *)malloc(n);
        if (!s) x_panic("out of memory");
        snprintf(s, n, "%u|%u|%u|%s", (unsigned)r->Data.SRV.wPriority,
                 (unsigned)r->Data.SRV.wWeight, (unsigned)r->Data.SRV.wPort, host);
        free(host);
        x_sv_push(&out, s);
      }
    } else if (qtype == 16) {
      size_t total = 0;
      DWORD cnt = r->Data.TXT.dwStringCount;
      for (DWORD i = 0; i < cnt; i++) {
        char *u = x_rt_utf8_from_wide(r->Data.TXT.pStringArray[i]);
        if (u) { total += strlen(u); free(u); }
      }
      char *s = (char *)malloc(total + 1);
      if (!s) x_panic("out of memory");
      s[0] = '\0';
      size_t w = 0;
      for (DWORD i = 0; i < cnt; i++) {
        char *u = x_rt_utf8_from_wide(r->Data.TXT.pStringArray[i]);
        if (u) { size_t l = strlen(u); memcpy(s + w, u, l); w += l; free(u); }
      }
      s[w] = '\0';
      x_sv_push(&out, s);
    } else if (qtype == 2 || qtype == 5 || qtype == 12) {
      char *host = x_rt_utf8_from_wide(r->Data.PTR.pNameHost);
      if (host) x_sv_push(&out, host);
    }
  }
  if (res) DnsRecordListFree((PDNS_RECORD)res, DnsFreeRecordList);
#else
  x_res_query_fn_t rq = x_ext_res_query_fn();
  if (!rq) { free(name); return x_rt_errmsg(7, "net.dnsLookup: resolver unavailable"); }
  unsigned char answer[8192];
  int rc = rq(name, 1, qtype, answer, (int)sizeof answer);
  free(name);
  if (rc < 0) return x_rt_errmsg(1, "DNS lookup failed");
  if (x_dns_parse_answers(answer, rc, qtype, &out) != 0) {
    x_sv_free(&out);
    return x_rt_errmsg(10, "malformed DNS response");
  }
#endif
  XVal result = x_rt_ok_string_list(out.n, out.items);
  x_sv_free(&out);
  return result;
}

/* ---- network interface enumeration ---- */

static char *x_ext_if_line(const char *name, unsigned idx, unsigned flags,
                           const char *fam, const char *addr, const char *mask,
                           const char *bcast, const char *mac, unsigned mtu) {
  char *buf = (char *)malloc(1024);
  if (!buf) x_panic("out of memory");
  snprintf(buf, 1024, "%s|%u|%u|%s|%s|%s|%s|%s|%u",
           name ? name : "", idx, flags, fam ? fam : "",
           addr ? addr : "", mask ? mask : "", bcast ? bcast : "", mac ? mac : "", mtu);
  return buf;
}

#ifndef _WIN32
static unsigned x_ext_posix_if_flags(unsigned f) {
  unsigned r = 0;
  if (f & IFF_UP) r |= 1u;
  if (f & IFF_BROADCAST) r |= 2u;
  if (f & IFF_LOOPBACK) r |= 4u;
  if (f & IFF_POINTOPOINT) r |= 8u;
  if (f & IFF_MULTICAST) r |= 16u;
#ifdef IFF_RUNNING
  if (f & IFF_RUNNING) r |= 32u;
#else
  if (f & IFF_UP) r |= 32u;
#endif
  return r;
}

typedef struct {
  char name[IFNAMSIZ];
  unsigned idx;
  unsigned flags;
  unsigned mtu;
  char mac[64];
} XIfInfoCache;

typedef struct {
  XIfInfoCache items[128];
  int n;
} XIfInfoCacheList;

static XIfInfoCache *x_ext_if_cache_find(XIfInfoCacheList *c, const char *name) {
  for (int i = 0; i < c->n; i++)
    if (strcmp(c->items[i].name, name) == 0) return &c->items[i];
  return NULL;
}

static unsigned x_ext_posix_get_mtu(int sock, const char *name) {
#ifdef SIOCGIFMTU
  if (sock < 0) return 0;
  struct ifreq ifr;
  memset(&ifr, 0, sizeof ifr);
  strncpy(ifr.ifr_name, name, IFNAMSIZ - 1);
  if (ioctl(sock, SIOCGIFMTU, &ifr) == 0) return (unsigned)ifr.ifr_mtu;
#else
  (void)sock; (void)name;
#endif
  return 0;
}

static XIfInfoCache *x_ext_if_cache_get(XIfInfoCacheList *c, const char *name,
                                        int mtu_sock, unsigned ifflags) {
  XIfInfoCache *it = x_ext_if_cache_find(c, name);
  if (it) return it;
  if (c->n >= 128) return NULL;
  it = &c->items[c->n++];
  memset(it, 0, sizeof *it);
  snprintf(it->name, sizeof it->name, "%s", name ? name : "");
  it->idx = if_nametoindex(name);
  it->flags = x_ext_posix_if_flags(ifflags);
  it->mtu = x_ext_posix_get_mtu(mtu_sock, name);
  return it;
}

#ifdef __linux__
static int x_ext_is_hex_str(const char *s) {
  if (!*s) return 0;
  for (const char *p = s; *p; p++)
    if (!((*p >= '0' && *p <= '9') || (*p >= 'a' && *p <= 'f') || (*p >= 'A' && *p <= 'F'))) return 0;
  return 1;
}

static void x_ext_emit_multicast_proc(XStrVec *out, XIfInfoCacheList *cache) {
  FILE *f = fopen("/proc/net/igmp", "r");
  if (f) {
    char line[1024];
    if (fgets(line, sizeof line, f)) {
      unsigned cur_idx = 0;
      char cur_name[IFNAMSIZ];
      cur_name[0] = '\0';
      while (fgets(line, sizeof line, f)) {
        if (line[0] != ' ' && line[0] != '\t') {
          unsigned idx = 0;
          char dev[64];
          if (sscanf(line, "%u %63s", &idx, dev) == 2) {
            size_t l = strlen(dev);
            if (l > 0 && dev[l - 1] == ':') dev[l - 1] = '\0';
            cur_idx = idx;
            snprintf(cur_name, sizeof cur_name, "%s", dev);
          }
          continue;
        }
        char *p = line;
        while (*p == ' ' || *p == '\t') p++;
        char tok[64];
        if (sscanf(p, "%63s", tok) != 1) continue;
        if (strlen(tok) != 8 || !x_ext_is_hex_str(tok)) continue;
        unsigned long v = strtoul(tok, NULL, 16);
        uint32_t g = (uint32_t)v;
        unsigned char ab[4];
        memcpy(ab, &g, 4);
        char addr[INET6_ADDRSTRLEN];
        if (!inet_ntop(AF_INET, ab, addr, sizeof addr)) continue;
        XIfInfoCache *ci = x_ext_if_cache_find(cache, cur_name);
        unsigned idx = ci ? ci->idx : cur_idx;
        unsigned flags = ci ? ci->flags : 16u;
        unsigned mtu = ci ? ci->mtu : 0;
        const char *mac = ci ? ci->mac : "";
        x_sv_push(out, x_ext_if_line(cur_name, idx, flags, "multicast", addr, "", "", mac, mtu));
      }
    }
    fclose(f);
  }
  f = fopen("/proc/net/igmp6", "r");
  if (f) {
    char line[1024];
    while (fgets(line, sizeof line, f)) {
      char hex[64], dev[64];
      int idx = 0;
      if (sscanf(line, "%63s %d %63s", hex, &idx, dev) != 3) continue;
      if (strlen(hex) != 32 || !x_ext_is_hex_str(hex)) continue;
      unsigned char ab[16];
      for (int i = 0; i < 16; i++) {
        char b[3] = { hex[i * 2], hex[i * 2 + 1], 0 };
        ab[i] = (unsigned char)strtoul(b, NULL, 16);
      }
      char addr[INET6_ADDRSTRLEN];
      if (!inet_ntop(AF_INET6, ab, addr, sizeof addr)) continue;
      XIfInfoCache *ci = x_ext_if_cache_find(cache, dev);
      unsigned cidx = ci ? ci->idx : (unsigned)idx;
      unsigned flags = ci ? ci->flags : 16u;
      unsigned mtu = ci ? ci->mtu : 0;
      const char *mac = ci ? ci->mac : "";
      x_sv_push(out, x_ext_if_line(dev, cidx, flags, "multicast", addr, "", "", mac, mtu));
    }
    fclose(f);
  }
}
#endif
#endif

static XVal x_builtin_net_interfaces(void) {
#ifdef _WIN32
  if (!x_net_init()) return x_net_init_error();
  ULONG buflen = 16384;
  IP_ADAPTER_ADDRESSES *addrs = NULL;
  ULONG rc = ERROR_BUFFER_OVERFLOW;
  for (int tries = 0; tries < 6; tries++) {
    addrs = (IP_ADAPTER_ADDRESSES *)malloc(buflen ? buflen : 16384);
    if (!addrs) x_panic("out of memory");
    rc = GetAdaptersAddresses(AF_UNSPEC, GAA_FLAG_INCLUDE_PREFIX, NULL, addrs, &buflen);
    if (rc != ERROR_BUFFER_OVERFLOW) break;
    free(addrs);
    addrs = NULL;
  }
  if (rc != NO_ERROR || !addrs) {
    free(addrs);
    return x_net_error((int)rc);
  }
  XStrVec out;
  memset(&out, 0, sizeof out);
  for (IP_ADAPTER_ADDRESSES *a = addrs; a; a = a->Next) {
    char *name = x_rt_utf8_from_wide(a->FriendlyName);
    if (!name) {
      name = (char *)malloc(strlen(a->AdapterName) + 1);
      if (!name) x_panic("out of memory");
      strcpy(name, a->AdapterName);
    }
    unsigned flags = 0;
    if (a->OperStatus == IfOperStatusUp) flags |= 1u | 32u;
    if (a->IfType == IF_TYPE_SOFTWARE_LOOPBACK) flags |= 4u;
    flags |= 16u;
    unsigned mtu = (unsigned)a->Mtu;
    char mac[128];
    mac[0] = '\0';
    for (ULONG i = 0; i < a->PhysicalAddressLength && i < 32; i++)
      snprintf(mac + i * 2, sizeof mac - i * 2, "%02x", (unsigned)a->PhysicalAddress[i]);
    int lines = 0;
    for (IP_ADAPTER_UNICAST_ADDRESS *u = a->FirstUnicastAddress; u; u = u->Next) {
      struct sockaddr *sa = u->Address.lpSockaddr;
      if (!sa) continue;
      char addr[INET6_ADDRSTRLEN];
      char mask[INET6_ADDRSTRLEN];
      addr[0] = '\0'; mask[0] = '\0';
      const char *fam = NULL;
      unsigned char mb[16];
      memset(mb, 0, sizeof mb);
      int prefix = (int)u->OnLinkPrefixLength;
      if (prefix < 0) prefix = 0;
      if (prefix > 128) prefix = 128;
      for (int b = 0; b < prefix; b++) mb[b / 8] |= (unsigned char)(0x80u >> (b % 8));
      if (sa->sa_family == AF_INET) {
        fam = "ipv4";
        struct sockaddr_in *sin = (struct sockaddr_in *)sa;
        inet_ntop(AF_INET, &sin->sin_addr, addr, sizeof addr);
        if (prefix > 32) prefix = 32;
        memset(mb, 0, sizeof mb);
        for (int b = 0; b < prefix; b++) mb[b / 8] |= (unsigned char)(0x80u >> (b % 8));
        inet_ntop(AF_INET, mb, mask, sizeof mask);
      } else if (sa->sa_family == AF_INET6) {
        fam = "ipv6";
        struct sockaddr_in6 *sin6 = (struct sockaddr_in6 *)sa;
        inet_ntop(AF_INET6, &sin6->sin6_addr, addr, sizeof addr);
        inet_ntop(AF_INET6, mb, mask, sizeof mask);
      } else continue;
      x_sv_push(&out, x_ext_if_line(name, (unsigned)a->IfIndex, flags, fam, addr, mask, "", mac, mtu));
      lines++;
    }
    if (lines == 0)
      x_sv_push(&out, x_ext_if_line(name, (unsigned)a->IfIndex, flags, "link", "", "", "", mac, mtu));
    for (IP_ADAPTER_MULTICAST_ADDRESS *m = a->FirstMulticastAddress; m; m = m->Next) {
      struct sockaddr *sa = m->Address.lpSockaddr;
      if (!sa) continue;
      char maddr[INET6_ADDRSTRLEN];
      maddr[0] = '\0';
      if (sa->sa_family == AF_INET) {
        struct sockaddr_in *sin = (struct sockaddr_in *)sa;
        inet_ntop(AF_INET, &sin->sin_addr, maddr, sizeof maddr);
      } else if (sa->sa_family == AF_INET6) {
        struct sockaddr_in6 *sin6 = (struct sockaddr_in6 *)sa;
        inet_ntop(AF_INET6, &sin6->sin6_addr, maddr, sizeof maddr);
      } else continue;
      x_sv_push(&out, x_ext_if_line(name, (unsigned)a->IfIndex, flags, "multicast", maddr, "", "", mac, mtu));
    }
    free(name);
  }
  free(addrs);
  XVal result = x_rt_ok_string_list(out.n, out.items);
  x_sv_free(&out);
  return result;
#else
  if (!x_net_init()) return x_net_init_error();
  struct ifaddrs *ifs = NULL;
  if (getifaddrs(&ifs) != 0) return x_net_error(errno);
  XStrVec out;
  memset(&out, 0, sizeof out);
  XIfInfoCacheList cache;
  memset(&cache, 0, sizeof cache);
  int mtu_sock = socket(AF_INET, SOCK_DGRAM, 0);
  for (struct ifaddrs *ifa = ifs; ifa; ifa = ifa->ifa_next) {
    if (!ifa->ifa_addr) continue;
    int fam = ifa->ifa_addr->sa_family;
    const char *fname = NULL;
    char addr[INET6_ADDRSTRLEN] = "";
    char mask[INET6_ADDRSTRLEN] = "";
    char bcast[INET6_ADDRSTRLEN] = "";
    char mac[64] = "";
    if (fam == AF_INET) {
      fname = "ipv4";
      struct sockaddr_in *sin = (struct sockaddr_in *)ifa->ifa_addr;
      inet_ntop(AF_INET, &sin->sin_addr, addr, sizeof addr);
      if (ifa->ifa_netmask) {
        struct sockaddr_in *sm = (struct sockaddr_in *)ifa->ifa_netmask;
        inet_ntop(AF_INET, &sm->sin_addr, mask, sizeof mask);
      }
      if ((ifa->ifa_flags & IFF_BROADCAST) && ifa->ifa_broadaddr) {
        struct sockaddr_in *sb = (struct sockaddr_in *)ifa->ifa_broadaddr;
        inet_ntop(AF_INET, &sb->sin_addr, bcast, sizeof bcast);
      } else if ((ifa->ifa_flags & IFF_POINTOPOINT) && ifa->ifa_dstaddr) {
        struct sockaddr_in *sb = (struct sockaddr_in *)ifa->ifa_dstaddr;
        inet_ntop(AF_INET, &sb->sin_addr, bcast, sizeof bcast);
      }
    } else if (fam == AF_INET6) {
      fname = "ipv6";
      struct sockaddr_in6 *sin6 = (struct sockaddr_in6 *)ifa->ifa_addr;
      inet_ntop(AF_INET6, &sin6->sin6_addr, addr, sizeof addr);
      if (ifa->ifa_netmask) {
        struct sockaddr_in6 *sm = (struct sockaddr_in6 *)ifa->ifa_netmask;
        inet_ntop(AF_INET6, &sm->sin6_addr, mask, sizeof mask);
      }
      if ((ifa->ifa_flags & IFF_BROADCAST) && ifa->ifa_broadaddr) {
        struct sockaddr_in6 *sb = (struct sockaddr_in6 *)ifa->ifa_broadaddr;
        inet_ntop(AF_INET6, &sb->sin6_addr, bcast, sizeof bcast);
      } else if ((ifa->ifa_flags & IFF_POINTOPOINT) && ifa->ifa_dstaddr) {
        struct sockaddr_in6 *sb = (struct sockaddr_in6 *)ifa->ifa_dstaddr;
        inet_ntop(AF_INET6, &sb->sin6_addr, bcast, sizeof bcast);
      }
    }
#ifdef AF_PACKET
    else if (fam == AF_PACKET) {
      fname = "link";
      struct sockaddr_ll *sll = (struct sockaddr_ll *)ifa->ifa_addr;
      unsigned halen = sll->sll_halen;
      if (halen > 8) halen = 8;
      for (unsigned i = 0; i < halen; i++)
        snprintf(mac + i * 2, sizeof mac - i * 2, "%02x", (unsigned)sll->sll_addr[i]);
    }
#endif
    else continue;
    XIfInfoCache *ci = x_ext_if_cache_get(&cache, ifa->ifa_name, mtu_sock, (unsigned)ifa->ifa_flags);
    if (ci) {
      if (mac[0] != '\0') snprintf(ci->mac, sizeof ci->mac, "%s", mac);
      else snprintf(mac, sizeof mac, "%s", ci->mac);
    }
    unsigned idx = ci ? ci->idx : (unsigned)if_nametoindex(ifa->ifa_name);
    unsigned flags = x_ext_posix_if_flags((unsigned)ifa->ifa_flags);
    unsigned mtu = ci ? ci->mtu : 0;
    x_sv_push(&out, x_ext_if_line(ifa->ifa_name, idx, flags, fname, addr, mask, bcast, mac, mtu));
  }
  if (mtu_sock >= 0) close(mtu_sock);
  freeifaddrs(ifs);
#ifdef __linux__
  x_ext_emit_multicast_proc(&out, &cache);
#endif
  XVal result = x_rt_ok_string_list(out.n, out.items);
  x_sv_free(&out);
  return result;
#endif
}


/* ---- FFI memory and string buffer helpers ---- */

static XVal x_builtin_ffi_alloc(XVal size_v) {
  int64_t size = x_int_arg(size_v, "ffi.alloc size");
  if (size < 0 || size > 1073741824LL) return x_rt_errmsg(4, "ffi.alloc: invalid size");
  void *p = calloc(1, (size_t)(size ? size : 1));
  if (!p) return x_rt_errmsg(10, "ffi.alloc: out of memory");
  return x_ok_int((int64_t)(uintptr_t)p);
}

static XVal x_builtin_ffi_free(XVal ptr_v) {
  void *p = (void *)(uintptr_t)x_int_arg(ptr_v, "ffi.free pointer");
  free(p);
  return XV_UNIT;
}

static XVal x_builtin_ffi_read(XVal ptr_v, XVal len_v) {
  uintptr_t ptr = (uintptr_t)x_int_arg(ptr_v, "ffi.read pointer");
  int64_t len = x_int_arg(len_v, "ffi.read length");
  if (!ptr && len > 0) return x_rt_errmsg(4, "ffi.read: null pointer");
  if (len < 0 || len > 1073741824LL) return x_rt_errmsg(4, "ffi.read: invalid length");
  return x_ok_bytes((const char *)ptr, (size_t)len);
}

static XVal x_builtin_ffi_write(XVal ptr_v, XVal bytes_v) {
  uintptr_t ptr = (uintptr_t)x_int_arg(ptr_v, "ffi.write pointer");
  XBuilder *b = x_require_bytes(bytes_v, "ffi.write needs Bytes");
  if (!ptr && b->len > 0) return x_rt_errmsg(4, "ffi.write: null pointer");
  if (b->len > 0) memcpy((void *)ptr, b->data, b->len);
  return x_ok_unit();
}

static XVal x_builtin_ffi_alloc_utf8(XVal text_v) {
  XStr *s = x_require_string(text_v, "ffi.allocUtf8 needs a string");
  char *p = (char *)malloc(s->len + 1);
  if (!p) return x_rt_errmsg(10, "ffi.allocUtf8: out of memory");
  memcpy(p, s->data, s->len);
  p[s->len] = '\0';
  return x_ok_int((int64_t)(uintptr_t)p);
}

#if !defined(_WIN32)
static wchar_t *x_ext_posix_wstr_from_utf8(const char *s) {
  size_t n = strlen(s);
  wchar_t *out = (wchar_t *)malloc((n + 1) * sizeof(wchar_t));
  if (!out) return NULL;
  size_t i = 0, w = 0;
  while (i < n) {
    unsigned char c = (unsigned char)s[i];
    unsigned cp = 0;
    if (c < 0x80) { cp = c; i += 1; }
    else if ((c & 0xE0) == 0xC0 && i + 1 < n) {
      cp = ((unsigned)(c & 0x1F) << 6) | ((unsigned)(s[i + 1] & 0x3F) & 0x3Fu); i += 2;
    } else if ((c & 0xF0) == 0xE0 && i + 2 < n) {
      cp = ((unsigned)(c & 0x0F) << 12) | (((unsigned)(s[i + 1] & 0x3F)) << 6) | (unsigned)(s[i + 2] & 0x3F); i += 3;
    } else if ((c & 0xF8) == 0xF0 && i + 3 < n) {
      cp = ((unsigned)(c & 0x07) << 18) | (((unsigned)(s[i + 1] & 0x3F)) << 12) | (((unsigned)(s[i + 2] & 0x3F)) << 6) | (unsigned)(s[i + 3] & 0x3F); i += 4;
    } else { cp = 0xFFFD; i += 1; }
    out[w++] = (wchar_t)cp;
  }
  out[w] = 0;
  return out;
}
#endif

static XVal x_builtin_ffi_alloc_wide(XVal text_v) {
  XStr *s = x_require_string(text_v, "ffi.allocWide needs a string");
  char *txt = (char *)malloc(s->len + 1);
  if (!txt) return x_rt_errmsg(10, "ffi.allocWide: out of memory");
  memcpy(txt, s->data, s->len);
  txt[s->len] = '\0';
#ifdef _WIN32
  wchar_t *w = x_rt_wide_from_utf8(txt);
#else
  wchar_t *w = x_ext_posix_wstr_from_utf8(txt);
#endif
  free(txt);
  if (!w) return x_rt_errmsg(4, "ffi.allocWide: invalid UTF-8");
  return x_ok_int((int64_t)(uintptr_t)w);
}

static XVal x_builtin_ffi_read_utf8(XVal ptr_v, XVal max_v) {
  const char *p = (const char *)(uintptr_t)x_int_arg(ptr_v, "ffi.readUtf8 pointer");
  int64_t max = x_int_arg(max_v, "ffi.readUtf8 max length");
  if (!p) return x_rt_errmsg(4, "ffi.readUtf8: null pointer");
  size_t limit = max > 0 ? (size_t)max : (size_t)1048576;
  size_t n = 0;
  while (n < limit && p[n] != '\0') n++;
  return x_rt_result2(0, x_make_string(p, n));
}

static XVal x_builtin_ffi_read_wide(XVal ptr_v, XVal max_v) {
  const wchar_t *wp = (const wchar_t *)(uintptr_t)x_int_arg(ptr_v, "ffi.readWide pointer");
  int64_t max = x_int_arg(max_v, "ffi.readWide max chars");
  if (!wp) return x_rt_errmsg(4, "ffi.readWide: null pointer");
#ifdef _WIN32
  size_t limit = max > 0 ? (size_t)max : (size_t)65536;
  size_t n = 0;
  while (n < limit && wp[n] != 0) n++;
  wchar_t *tmp = (wchar_t *)malloc((n + 1) * sizeof(wchar_t));
  if (!tmp) return x_rt_errmsg(10, "ffi.readWide: out of memory");
  memcpy(tmp, wp, n * sizeof(wchar_t));
  tmp[n] = 0;
  char *utf8 = x_rt_utf8_from_wide(tmp);
  free(tmp);
  if (!utf8) return x_rt_errmsg(4, "ffi.readWide: conversion failed");
  XVal out = x_rt_result2(0, x_make_string(utf8, strlen(utf8)));
  free(utf8);
  return out;
#else
  size_t limit = max > 0 ? (size_t)max : (size_t)65536;
  size_t n = 0;
  while (n < limit && wp[n] != 0) n++;
  char *buf = (char *)malloc(n * 4 + 1);
  if (!buf) return x_rt_errmsg(10, "ffi.readWide: out of memory");
  size_t w = 0;
  for (size_t i = 0; i < n; i++) {
    unsigned long cp = (unsigned long)wp[i];
    if (cp < 0x80) buf[w++] = (char)cp;
    else if (cp < 0x800) { buf[w++] = (char)(0xC0 | (cp >> 6)); buf[w++] = (char)(0x80 | (cp & 0x3F)); }
    else if (cp < 0x10000) { buf[w++] = (char)(0xE0 | (cp >> 12)); buf[w++] = (char)(0x80 | ((cp >> 6) & 0x3F)); buf[w++] = (char)(0x80 | (cp & 0x3F)); }
    else { buf[w++] = (char)(0xF0 | (cp >> 18)); buf[w++] = (char)(0x80 | ((cp >> 12) & 0x3F)); buf[w++] = (char)(0x80 | ((cp >> 6) & 0x3F)); buf[w++] = (char)(0x80 | (cp & 0x3F)); }
  }
  XVal out = x_rt_result2(0, x_make_string(buf, w));
  free(buf);
  return out;
#endif
}


/* ---- Cross-platform native memory helpers (_runtime_mem_*) ---- */

static size_t x_mem_utf8_to_utf16(const char *s, uint16_t *out) {
  size_t w = 0;
  size_t i = 0;
  size_t n = strlen(s);
  while (i < n) {
    unsigned char c = (unsigned char)s[i];
    unsigned cp;
    if (c < 0x80) { cp = c; i += 1; }
    else if ((c & 0xE0) == 0xC0 && i + 1 < n) {
      cp = ((unsigned)(c & 0x1F) << 6) | (unsigned)(s[i + 1] & 0x3F); i += 2;
    } else if ((c & 0xF0) == 0xE0 && i + 2 < n) {
      cp = ((unsigned)(c & 0x0F) << 12) | ((unsigned)(s[i + 1] & 0x3F) << 6) | (unsigned)(s[i + 2] & 0x3F); i += 3;
    } else if ((c & 0xF8) == 0xF0 && i + 3 < n) {
      cp = ((unsigned)(c & 0x07) << 18) | ((unsigned)(s[i + 1] & 0x3F) << 12) | ((unsigned)(s[i + 2] & 0x3F) << 6) | (unsigned)(s[i + 3] & 0x3F); i += 4;
    } else { cp = 0xFFFD; i += 1; }
    if (out) {
      if (cp <= 0xFFFF) out[w] = (uint16_t)cp;
      else {
        unsigned v = cp - 0x10000;
        out[w] = (uint16_t)(0xD800 + (v >> 10));
        out[w + 1] = (uint16_t)(0xDC00 + (v & 0x3FF));
      }
    }
    w += cp <= 0xFFFF ? 1 : 2;
  }
  if (out) out[w] = 0;
  return w;
}

static size_t x_mem_utf16_to_utf8(const uint16_t *src, char *out) {
  size_t w = 0;
  size_t i = 0;
  while (src[i] != 0) {
    unsigned cp = src[i++];
    if (cp >= 0xD800 && cp <= 0xDBFF && src[i] >= 0xDC00 && src[i] <= 0xDFFF) {
      unsigned lo = src[i++];
      cp = 0x10000 + ((cp - 0xD800) << 10) + (lo - 0xDC00);
    } else if (cp >= 0xD800 && cp <= 0xDFFF) {
      cp = 0xFFFD;
    }
    if (cp < 0x80) {
      if (out) out[w] = (char)cp;
      w += 1;
    } else if (cp < 0x800) {
      if (out) {
        out[w] = (char)(0xC0 | (cp >> 6));
        out[w + 1] = (char)(0x80 | (cp & 0x3F));
      }
      w += 2;
    } else if (cp < 0x10000) {
      if (out) {
        out[w] = (char)(0xE0 | (cp >> 12));
        out[w + 1] = (char)(0x80 | ((cp >> 6) & 0x3F));
        out[w + 2] = (char)(0x80 | (cp & 0x3F));
      }
      w += 3;
    } else {
      if (out) {
        out[w] = (char)(0xF0 | (cp >> 18));
        out[w + 1] = (char)(0x80 | ((cp >> 12) & 0x3F));
        out[w + 2] = (char)(0x80 | ((cp >> 6) & 0x3F));
        out[w + 3] = (char)(0x80 | (cp & 0x3F));
      }
      w += 4;
    }
  }
  if (out) out[w] = '\0';
  return w;
}

static XVal x_builtin_mem_alloc(XVal size_v) {
  int64_t size = x_int_arg(size_v, "mem.alloc size");
  if (size < 0 || size > 1073741824LL) x_panic("mem.alloc: invalid size");
  void *p = calloc(1, (size_t)(size ? size : 1));
  if (!p) x_panic("out of memory");
  return x_int((int64_t)(uintptr_t)p);
}

static XVal x_builtin_mem_free(XVal ptr_v) {
  void *p = (void *)(uintptr_t)x_int_arg(ptr_v, "mem.free pointer");
  free(p);
  return XV_UNIT;
}

static XVal x_builtin_mem_read(XVal ptr_v, XVal len_v) {
  uintptr_t ptr = (uintptr_t)x_int_arg(ptr_v, "mem.read pointer");
  int64_t len = x_int_arg(len_v, "mem.read length");
  if (len < 0 || len > 1073741824LL) x_panic("mem.read: invalid length");
  if (!ptr || len == 0) return x_rt_bytes_from_data("", 0);
  return x_rt_bytes_from_data((const char *)ptr, (size_t)len);
}

static XVal x_builtin_mem_write(XVal ptr_v, XVal bytes_v) {
  uintptr_t ptr = (uintptr_t)x_int_arg(ptr_v, "mem.write pointer");
  XBuilder *b = x_require_bytes(bytes_v, "mem.write needs Bytes");
  if (!ptr) return x_int(0);
  if (b->len > 0) memcpy((void *)ptr, b->data, b->len);
  return x_int((int64_t)b->len);
}

static XVal x_builtin_mem_write_u32(XVal ptr_v, XVal val_v) {
  uintptr_t ptr = (uintptr_t)x_int_arg(ptr_v, "mem.writeU32 pointer");
  uint32_t v = (uint32_t)x_int_arg(val_v, "mem.writeU32 value");
  if (ptr) memcpy((void *)ptr, &v, sizeof v);
  return x_int(4);
}

static XVal x_builtin_mem_read_cstr(XVal ptr_v) {
  const char *p = (const char *)(uintptr_t)x_int_arg(ptr_v, "mem.readCstr pointer");
  if (!p) return x_make_string("", 0);
  return x_make_string(p, strlen(p));
}

static XVal x_builtin_mem_read_wstr(XVal ptr_v) {
  const uint16_t *p = (const uint16_t *)(uintptr_t)x_int_arg(ptr_v, "mem.readWstr pointer");
  if (!p) return x_make_string("", 0);
  size_t need = x_mem_utf16_to_utf8(p, NULL);
  char *buf = (char *)malloc(need + 1);
  if (!buf) x_panic("out of memory");
  x_mem_utf16_to_utf8(p, buf);
  XVal out = x_make_string(buf, need);
  free(buf);
  return out;
}

static XVal x_builtin_mem_write_cstr(XVal ptr_v, XVal text_v) {
  char *p = (char *)(uintptr_t)x_int_arg(ptr_v, "mem.writeCstr pointer");
  XStr *s = x_require_string(text_v, "mem.writeCstr needs a string");
  if (!p) return x_int(0);
  memcpy(p, s->data, s->len);
  p[s->len] = '\0';
  return x_int((int64_t)(s->len + 1));
}

static XVal x_builtin_mem_write_wstr(XVal ptr_v, XVal text_v) {
  uint16_t *p = (uint16_t *)(uintptr_t)x_int_arg(ptr_v, "mem.writeWstr pointer");
  XStr *s = x_require_string(text_v, "mem.writeWstr needs a string");
  if (!p) return x_int(0);
  char *txt = (char *)malloc(s->len + 1);
  if (!txt) x_panic("out of memory");
  memcpy(txt, s->data, s->len);
  txt[s->len] = '\0';
  size_t units = x_mem_utf8_to_utf16(txt, p);
  free(txt);
  return x_int((int64_t)((units + 1) * 2));
}

static XVal x_builtin_mem_alloc_wstr(XVal text_v) {
  XStr *s = x_require_string(text_v, "mem.allocWstr needs a string");
  char *txt = (char *)malloc(s->len + 1);
  if (!txt) x_panic("out of memory");
  memcpy(txt, s->data, s->len);
  txt[s->len] = '\0';
  size_t units = x_mem_utf8_to_utf16(txt, NULL);
  uint16_t *buf = (uint16_t *)malloc((units + 1) * sizeof(uint16_t));
  if (!buf) x_panic("out of memory");
  x_mem_utf8_to_utf16(txt, buf);
  free(txt);
  return x_int((int64_t)(uintptr_t)buf);
}

static XVal x_builtin_mem_alloc_cstr(XVal text_v) {
  XStr *s = x_require_string(text_v, "mem.allocCstr needs a string");
  char *buf = (char *)malloc(s->len + 1);
  if (!buf) x_panic("out of memory");
  memcpy(buf, s->data, s->len);
  buf[s->len] = '\0';
  return x_int((int64_t)(uintptr_t)buf);
}

/* ---- FFI callback trampoline registry (up to 4 integer arguments) ---- */

static int64_t x_ffi_cb_invoke(int id, int64_t a1, int64_t a2, int64_t a3, int64_t a4) {
  if (id < 0 || id >= 32 || !x_ffi_cb_used[id]) return 0;
  XVal fn = x_ffi_cb_closures[id];
  int argc = x_ffi_cb_argc[id];
  XVal args[4];
  args[0] = x_int(a1); args[1] = x_int(a2); args[2] = x_int(a3); args[3] = x_int(a4);
  XVal ret;
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  ret = x_call_closure(fn, argc, args, NULL);
  x_gc_suppress = old;
  if (x_has_throw()) { x_clear_throw(); return 0; }
  if (xv_is_ptr(ret)) return 0;
  if (x_tag(ret) == XV_TAG_INT) return (int64_t)x_small_int_value(ret);
  if (x_tag(ret) == XV_TAG_BOOL) return ret == XV_TRUE ? 1 : 0;
  if (x_tag(ret) == XV_TAG_CHAR) return (int64_t)x_char_value(ret);
  return 0;
}

typedef int64_t (*x_ffi_cb_thunk_t)(int64_t, int64_t, int64_t, int64_t);

static int64_t x_ffi_cb_thunk_0(int64_t a1, int64_t a2, int64_t a3, int64_t a4) { return x_ffi_cb_invoke(0, a1, a2, a3, a4); }
static int64_t x_ffi_cb_thunk_1(int64_t a1, int64_t a2, int64_t a3, int64_t a4) { return x_ffi_cb_invoke(1, a1, a2, a3, a4); }
static int64_t x_ffi_cb_thunk_2(int64_t a1, int64_t a2, int64_t a3, int64_t a4) { return x_ffi_cb_invoke(2, a1, a2, a3, a4); }
static int64_t x_ffi_cb_thunk_3(int64_t a1, int64_t a2, int64_t a3, int64_t a4) { return x_ffi_cb_invoke(3, a1, a2, a3, a4); }
static int64_t x_ffi_cb_thunk_4(int64_t a1, int64_t a2, int64_t a3, int64_t a4) { return x_ffi_cb_invoke(4, a1, a2, a3, a4); }
static int64_t x_ffi_cb_thunk_5(int64_t a1, int64_t a2, int64_t a3, int64_t a4) { return x_ffi_cb_invoke(5, a1, a2, a3, a4); }
static int64_t x_ffi_cb_thunk_6(int64_t a1, int64_t a2, int64_t a3, int64_t a4) { return x_ffi_cb_invoke(6, a1, a2, a3, a4); }
static int64_t x_ffi_cb_thunk_7(int64_t a1, int64_t a2, int64_t a3, int64_t a4) { return x_ffi_cb_invoke(7, a1, a2, a3, a4); }
static int64_t x_ffi_cb_thunk_8(int64_t a1, int64_t a2, int64_t a3, int64_t a4) { return x_ffi_cb_invoke(8, a1, a2, a3, a4); }
static int64_t x_ffi_cb_thunk_9(int64_t a1, int64_t a2, int64_t a3, int64_t a4) { return x_ffi_cb_invoke(9, a1, a2, a3, a4); }
static int64_t x_ffi_cb_thunk_10(int64_t a1, int64_t a2, int64_t a3, int64_t a4) { return x_ffi_cb_invoke(10, a1, a2, a3, a4); }
static int64_t x_ffi_cb_thunk_11(int64_t a1, int64_t a2, int64_t a3, int64_t a4) { return x_ffi_cb_invoke(11, a1, a2, a3, a4); }
static int64_t x_ffi_cb_thunk_12(int64_t a1, int64_t a2, int64_t a3, int64_t a4) { return x_ffi_cb_invoke(12, a1, a2, a3, a4); }
static int64_t x_ffi_cb_thunk_13(int64_t a1, int64_t a2, int64_t a3, int64_t a4) { return x_ffi_cb_invoke(13, a1, a2, a3, a4); }
static int64_t x_ffi_cb_thunk_14(int64_t a1, int64_t a2, int64_t a3, int64_t a4) { return x_ffi_cb_invoke(14, a1, a2, a3, a4); }
static int64_t x_ffi_cb_thunk_15(int64_t a1, int64_t a2, int64_t a3, int64_t a4) { return x_ffi_cb_invoke(15, a1, a2, a3, a4); }
static int64_t x_ffi_cb_thunk_16(int64_t a1, int64_t a2, int64_t a3, int64_t a4) { return x_ffi_cb_invoke(16, a1, a2, a3, a4); }
static int64_t x_ffi_cb_thunk_17(int64_t a1, int64_t a2, int64_t a3, int64_t a4) { return x_ffi_cb_invoke(17, a1, a2, a3, a4); }
static int64_t x_ffi_cb_thunk_18(int64_t a1, int64_t a2, int64_t a3, int64_t a4) { return x_ffi_cb_invoke(18, a1, a2, a3, a4); }
static int64_t x_ffi_cb_thunk_19(int64_t a1, int64_t a2, int64_t a3, int64_t a4) { return x_ffi_cb_invoke(19, a1, a2, a3, a4); }
static int64_t x_ffi_cb_thunk_20(int64_t a1, int64_t a2, int64_t a3, int64_t a4) { return x_ffi_cb_invoke(20, a1, a2, a3, a4); }
static int64_t x_ffi_cb_thunk_21(int64_t a1, int64_t a2, int64_t a3, int64_t a4) { return x_ffi_cb_invoke(21, a1, a2, a3, a4); }
static int64_t x_ffi_cb_thunk_22(int64_t a1, int64_t a2, int64_t a3, int64_t a4) { return x_ffi_cb_invoke(22, a1, a2, a3, a4); }
static int64_t x_ffi_cb_thunk_23(int64_t a1, int64_t a2, int64_t a3, int64_t a4) { return x_ffi_cb_invoke(23, a1, a2, a3, a4); }
static int64_t x_ffi_cb_thunk_24(int64_t a1, int64_t a2, int64_t a3, int64_t a4) { return x_ffi_cb_invoke(24, a1, a2, a3, a4); }
static int64_t x_ffi_cb_thunk_25(int64_t a1, int64_t a2, int64_t a3, int64_t a4) { return x_ffi_cb_invoke(25, a1, a2, a3, a4); }
static int64_t x_ffi_cb_thunk_26(int64_t a1, int64_t a2, int64_t a3, int64_t a4) { return x_ffi_cb_invoke(26, a1, a2, a3, a4); }
static int64_t x_ffi_cb_thunk_27(int64_t a1, int64_t a2, int64_t a3, int64_t a4) { return x_ffi_cb_invoke(27, a1, a2, a3, a4); }
static int64_t x_ffi_cb_thunk_28(int64_t a1, int64_t a2, int64_t a3, int64_t a4) { return x_ffi_cb_invoke(28, a1, a2, a3, a4); }
static int64_t x_ffi_cb_thunk_29(int64_t a1, int64_t a2, int64_t a3, int64_t a4) { return x_ffi_cb_invoke(29, a1, a2, a3, a4); }
static int64_t x_ffi_cb_thunk_30(int64_t a1, int64_t a2, int64_t a3, int64_t a4) { return x_ffi_cb_invoke(30, a1, a2, a3, a4); }
static int64_t x_ffi_cb_thunk_31(int64_t a1, int64_t a2, int64_t a3, int64_t a4) { return x_ffi_cb_invoke(31, a1, a2, a3, a4); }

static x_ffi_cb_thunk_t const x_ffi_cb_thunks[32] = { x_ffi_cb_thunk_0, x_ffi_cb_thunk_1, x_ffi_cb_thunk_2, x_ffi_cb_thunk_3, x_ffi_cb_thunk_4, x_ffi_cb_thunk_5, x_ffi_cb_thunk_6, x_ffi_cb_thunk_7, x_ffi_cb_thunk_8, x_ffi_cb_thunk_9, x_ffi_cb_thunk_10, x_ffi_cb_thunk_11, x_ffi_cb_thunk_12, x_ffi_cb_thunk_13, x_ffi_cb_thunk_14, x_ffi_cb_thunk_15, x_ffi_cb_thunk_16, x_ffi_cb_thunk_17, x_ffi_cb_thunk_18, x_ffi_cb_thunk_19, x_ffi_cb_thunk_20, x_ffi_cb_thunk_21, x_ffi_cb_thunk_22, x_ffi_cb_thunk_23, x_ffi_cb_thunk_24, x_ffi_cb_thunk_25, x_ffi_cb_thunk_26, x_ffi_cb_thunk_27, x_ffi_cb_thunk_28, x_ffi_cb_thunk_29, x_ffi_cb_thunk_30, x_ffi_cb_thunk_31 };

static XVal x_builtin_ffi_callback(XVal closure_v, XVal argc_v) {
  int64_t argc = x_int_arg(argc_v, "ffi.callback argument count");
  if (argc < 0 || argc > 4)
    return x_rt_errmsg(4, "ffi.callback supports 0 to 4 integer arguments");
  int slot = -1;
  for (int i = 0; i < 32; i++) if (!x_ffi_cb_used[i]) { slot = i; break; }
  if (slot < 0) return x_rt_errmsg(6, "ffi.callback: callback slots exhausted");
  x_ffi_cb_used[slot] = 1;
  x_ffi_cb_argc[slot] = (int)argc;
  x_ffi_cb_closures[slot] = closure_v;
  union { x_ffi_cb_thunk_t f; uintptr_t u; } conv;
  conv.f = x_ffi_cb_thunks[slot];
  return x_ok_int((int64_t)conv.u);
}

static XVal x_builtin_ffi_callback_release(XVal addr_v) {
  intptr_t addr = (intptr_t)x_int_arg(addr_v, "ffi.callbackRelease address");
  for (int i = 0; i < 32; i++) {
    union { x_ffi_cb_thunk_t f; uintptr_t u; } conv;
    conv.f = x_ffi_cb_thunks[i];
    if ((intptr_t)conv.u == addr) {
      x_ffi_cb_used[i] = 0;
      x_ffi_cb_closures[i] = XV_NONE;
      return x_ok_unit();
    }
  }
  return x_rt_errmsg(1, "ffi.callbackRelease: unknown callback address");
}


/* ------------------------------------------------------------------ */
/* x86 hardware primitives (CPUID, TSC, RDRAND/RDSEED, MXCSR/XCR,      */
/* cache flush, FXSAVE/XSAVE, TSX, CMPXCHG16B, AMX tiles)              */
/* ------------------------------------------------------------------ */

#if defined(__x86_64__) || defined(__i386__)
#define X_X86_ARCH 1
#else
#define X_X86_ARCH 0
#endif

static void x_x86_cpuid_raw(uint32_t leaf, uint32_t subleaf,
                            uint32_t *a, uint32_t *b, uint32_t *c, uint32_t *d) {
#if X_X86_ARCH
  uint32_t ra = leaf, rb = 0, rc = subleaf, rd = 0;
#ifdef __x86_64__
  __asm__ volatile("cpuid"
                   : "=a"(ra), "=b"(rb), "=c"(rc), "=d"(rd)
                   : "0"(leaf), "2"(subleaf)
                   : "memory");
#else
  __asm__ volatile("xchgl %%ebx, %1\n\tcpuid\n\txchgl %%ebx, %1"
                   : "+a"(ra), "=r"(rb), "+c"(rc), "=d"(rd)
                   : "memory");
#endif
  *a = ra; *b = rb; *c = rc; *d = rd;
#else
  (void)leaf; (void)subleaf;
  *a = *b = *c = *d = 0;
#endif
}

static int x_x86_leaf0_max(void) {
  uint32_t a, b, c, d;
  x_x86_cpuid_raw(0, 0, &a, &b, &c, &d);
  return (int)a;
}

static int x_x86_leaf1_ecx_bit(int bit) {
  if (x_x86_leaf0_max() < 1) return 0;
  uint32_t a, b, c, d;
  x_x86_cpuid_raw(1, 0, &a, &b, &c, &d);
  return (int)((c >> bit) & 1u);
}

static int x_x86_leaf1_edx_bit(int bit) {
  if (x_x86_leaf0_max() < 1) return 0;
  uint32_t a, b, c, d;
  x_x86_cpuid_raw(1, 0, &a, &b, &c, &d);
  return (int)((d >> bit) & 1u);
}

static int x_x86_leaf7_ebx_bit(int bit) {
  if (x_x86_leaf0_max() < 7) return 0;
  uint32_t a, b, c, d;
  x_x86_cpuid_raw(7, 0, &a, &b, &c, &d);
  return (int)((b >> bit) & 1u);
}

static int x_x86_leaf7_edx_bit(int bit) {
  if (x_x86_leaf0_max() < 7) return 0;
  uint32_t a, b, c, d;
  x_x86_cpuid_raw(7, 0, &a, &b, &c, &d);
  return (int)((d >> bit) & 1u);
}

static int x_x86_leaf_d_sub1_eax_bit(int bit) {
  if (x_x86_leaf0_max() < 0xD) return 0;
  uint32_t a, b, c, d;
  x_x86_cpuid_raw(0xD, 1, &a, &b, &c, &d);
  return (int)((a >> bit) & 1u);
}

static int x_x86_has_osxsave(void) {
  return x_x86_leaf1_ecx_bit(26) && x_x86_leaf1_ecx_bit(27);
}

static int x_x86_cpl0(void) {
#if X_X86_ARCH
  unsigned short cs = 0;
  __asm__ volatile("movw %%cs, %0" : "=r"(cs));
  return (cs & 3u) == 0;
#else
  return 0;
#endif
}

static uint64_t x_x86_xgetbv_raw(uint32_t xcr) {
#if X_X86_ARCH
  uint32_t lo = 0, hi = 0;
  __asm__ volatile("xgetbv" : "=a"(lo), "=d"(hi) : "c"(xcr) : "memory");
  return ((uint64_t)hi << 32) | lo;
#else
  (void)xcr;
  return 0;
#endif
}

static int x_x86_amx_ok(void) {
  if (!x_x86_leaf7_edx_bit(24)) return 0;
  if (!x_x86_has_osxsave()) return 0;
  uint64_t xcr0 = x_x86_xgetbv_raw(0);
  return (xcr0 & 0x60000ULL) == 0x60000ULL;
}

static XVal x_x86_tuple4_u32(uint32_t a, uint32_t b, uint32_t c, uint32_t d) {
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal vals[4] = { x_int((int64_t)a), x_int((int64_t)b), x_int((int64_t)c), x_int((int64_t)d) };
  XVal out = x_make_tuple(4, vals);
  x_gc_suppress = old;
  return out;
}

static XVal x_x86_tuple2_int(int64_t a, int64_t b) {
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal vals[2] = { x_int(a), x_int(b) };
  XVal out = x_make_tuple(2, vals);
  x_gc_suppress = old;
  return out;
}

static XVal x_x86_tuple2_bool_int(bool ok, int64_t v) {
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal vals[2] = { x_bool(ok), x_int(v) };
  XVal out = x_make_tuple(2, vals);
  x_gc_suppress = old;
  return out;
}

static XVal x_builtin_x86_cpuid(XVal leaf_v, XVal subleaf_v) {
  uint32_t a, b, c, d;
  uint32_t leaf = (uint32_t)x_int_arg(leaf_v, "x86.cpuid leaf");
  uint32_t sub = (uint32_t)x_int_arg(subleaf_v, "x86.cpuid subleaf");
  x_x86_cpuid_raw(leaf, sub, &a, &b, &c, &d);
  return x_x86_tuple4_u32(a, b, c, d);
}

static uint64_t x_x86_rdtsc_raw(void) {
#if X_X86_ARCH
  uint32_t lo = 0, hi = 0;
  __asm__ volatile("rdtsc" : "=a"(lo), "=d"(hi) :: "memory");
  return ((uint64_t)hi << 32) | lo;
#else
  return 0;
#endif
}

static XVal x_builtin_x86_rdtsc(void) {
  return x_int((int64_t)x_x86_rdtsc_raw());
}

static XVal x_builtin_x86_rdtscp(void) {
#if X_X86_ARCH
  uint32_t a, b, c, d;
  x_x86_cpuid_raw(0x80000000u, 0, &a, &b, &c, &d);
  int has = 0;
  if (a >= 0x80000001u) {
    x_x86_cpuid_raw(0x80000001u, 0, &a, &b, &c, &d);
    has = (int)((d >> 27) & 1u);
  }
  if (has) {
    uint32_t lo = 0, hi = 0, aux = 0;
    __asm__ volatile("rdtscp" : "=a"(lo), "=d"(hi), "=c"(aux) :: "memory");
    uint64_t tsc = ((uint64_t)hi << 32) | lo;
    return x_x86_tuple2_int((int64_t)tsc, (int64_t)aux);
  }
#endif
  return x_x86_tuple2_int((int64_t)x_x86_rdtsc_raw(), 0);
}

static int x_x86_rdrand_step(int width, uint64_t *out) {
#if X_X86_ARCH
  unsigned char ok = 0;
  if (width == 16) {
    uint16_t v = 0;
    __asm__ volatile("rdrand %0\n\tsetc %1" : "=r"(v), "=q"(ok));
    if (ok) { *out = (uint64_t)v; return 1; }
  } else if (width == 32) {
    uint32_t v = 0;
    __asm__ volatile("rdrand %0\n\tsetc %1" : "=r"(v), "=q"(ok));
    if (ok) { *out = (uint64_t)v; return 1; }
  } else if (width == 64) {
    uint64_t v = 0;
    __asm__ volatile("rdrand %0\n\tsetc %1" : "=r"(v), "=q"(ok));
    if (ok) { *out = v; return 1; }
  }
#else
  (void)width; (void)out;
#endif
  return 0;
}

static XVal x_builtin_x86_rdrand(XVal width_v) {
  int64_t width = x_int_arg(width_v, "x86.rdrand width");
  if (width != 16 && width != 32 && width != 64)
    return x_x86_tuple2_bool_int(false, 0);
  if (!x_x86_leaf1_ecx_bit(30))
    return x_x86_tuple2_bool_int(false, 0);
  uint64_t v = 0;
  for (int i = 0; i < 32; i++) {
    if (x_x86_rdrand_step((int)width, &v))
      return x_x86_tuple2_bool_int(true, (int64_t)v);
  }
  return x_x86_tuple2_bool_int(false, 0);
}

static int x_x86_rdseed_step(int width, uint64_t *out) {
#if X_X86_ARCH
  unsigned char ok = 0;
  if (width == 16) {
    uint16_t v = 0;
    __asm__ volatile("rdseed %0\n\tsetc %1" : "=r"(v), "=q"(ok));
    if (ok) { *out = (uint64_t)v; return 1; }
  } else if (width == 32) {
    uint32_t v = 0;
    __asm__ volatile("rdseed %0\n\tsetc %1" : "=r"(v), "=q"(ok));
    if (ok) { *out = (uint64_t)v; return 1; }
  } else if (width == 64) {
    uint64_t v = 0;
    __asm__ volatile("rdseed %0\n\tsetc %1" : "=r"(v), "=q"(ok));
    if (ok) { *out = v; return 1; }
  }
#else
  (void)width; (void)out;
#endif
  return 0;
}

static XVal x_builtin_x86_rdseed(XVal width_v) {
  int64_t width = x_int_arg(width_v, "x86.rdseed width");
  if (width != 16 && width != 32 && width != 64)
    return x_x86_tuple2_bool_int(false, 0);
  if (!x_x86_leaf7_ebx_bit(18))
    return x_x86_tuple2_bool_int(false, 0);
  uint64_t v = 0;
  for (int i = 0; i < 32; i++) {
    if (x_x86_rdseed_step((int)width, &v))
      return x_x86_tuple2_bool_int(true, (int64_t)v);
  }
  return x_x86_tuple2_bool_int(false, 0);
}

static XVal x_builtin_x86_get_mxcsr(void) {
#if X_X86_ARCH
  uint32_t v = 0;
  __asm__ volatile("stmxcsr %0" : "=m"(v) :: "memory");
  return x_int((int64_t)v);
#else
  return x_int(0);
#endif
}

static XVal x_builtin_x86_set_mxcsr(XVal v_v) {
  uint32_t v = (uint32_t)x_int_arg(v_v, "x86.set_mxcsr value");
#if X_X86_ARCH
  __asm__ volatile("ldmxcsr %0" :: "m"(v) : "memory");
#else
  (void)v;
#endif
  return XV_UNIT;
}

static XVal x_builtin_x86_xgetbv(XVal xcr_v) {
  uint32_t xcr = (uint32_t)x_int_arg(xcr_v, "x86.xgetbv xcr");
  if (!x_x86_has_osxsave()) return x_int(0);
  if (xcr != 0) return x_int(0);
  return x_int((int64_t)x_x86_xgetbv_raw(xcr));
}

static XVal x_builtin_x86_xsetbv(XVal xcr_v, XVal v_v) {
  uint32_t xcr = (uint32_t)x_int_arg(xcr_v, "x86.xsetbv xcr");
  uint64_t v = (uint64_t)x_int_arg(v_v, "x86.xsetbv value");
#if X_X86_ARCH
  /* XSETBV is privileged (ring 0). In user mode report failure instead of
     faulting with #GP. */
  if (!x_x86_cpl0()) return x_bool(false);
  if (!x_x86_has_osxsave()) return x_bool(false);
  uint32_t lo = (uint32_t)v, hi = (uint32_t)(v >> 32);
  __asm__ volatile("xsetbv" :: "a"(lo), "d"(hi), "c"(xcr) : "memory");
  return x_bool(true);
#else
  (void)xcr; (void)v;
  return x_bool(false);
#endif
}

static uint8_t *x_x86_mem_ptr(XVal mem_v, XVal offset_v) {
  uintptr_t base = (uintptr_t)x_int_arg(mem_v, "x86 memory pointer");
  int64_t off = x_int_arg(offset_v, "x86 memory offset");
  return (uint8_t *)(base + (intptr_t)off);
}

static XVal x_builtin_x86_clflush(XVal mem_v, XVal off_v) {
  uint8_t *p = x_x86_mem_ptr(mem_v, off_v);
#if X_X86_ARCH
  if (p) __asm__ volatile("clflush (%0)" :: "r"(p) : "memory");
#else
  (void)p;
#endif
  return XV_UNIT;
}

static XVal x_builtin_x86_clflushopt(XVal mem_v, XVal off_v) {
  uint8_t *p = x_x86_mem_ptr(mem_v, off_v);
#if X_X86_ARCH
  if (p) {
    if (x_x86_leaf7_ebx_bit(23)) __asm__ volatile("clflushopt (%0)" :: "r"(p) : "memory");
    else __asm__ volatile("clflush (%0)" :: "r"(p) : "memory");
  }
#else
  (void)p;
#endif
  return XV_UNIT;
}

static XVal x_builtin_x86_clwb(XVal mem_v, XVal off_v) {
  uint8_t *p = x_x86_mem_ptr(mem_v, off_v);
#if X_X86_ARCH
  if (p) {
    if (x_x86_leaf7_ebx_bit(24)) __asm__ volatile("clwb (%0)" :: "r"(p) : "memory");
    else __asm__ volatile("clflush (%0)" :: "r"(p) : "memory");
  }
#else
  (void)p;
#endif
  return XV_UNIT;
}

static XVal x_builtin_x86_fxsave(XVal mem_v, XVal off_v) {
  uint8_t *p = x_x86_mem_ptr(mem_v, off_v);
#if X_X86_ARCH
  if (p && ((uintptr_t)p & 15u) == 0 && x_x86_leaf1_edx_bit(24)) {
#ifdef __x86_64__
    __asm__ volatile("fxsave64 (%0)" :: "r"(p) : "memory");
#else
    __asm__ volatile("fxsave (%0)" :: "r"(p) : "memory");
#endif
  }
#else
  (void)p;
#endif
  return XV_UNIT;
}

static XVal x_builtin_x86_fxrstor(XVal mem_v, XVal off_v) {
  uint8_t *p = x_x86_mem_ptr(mem_v, off_v);
#if X_X86_ARCH
  if (p && ((uintptr_t)p & 15u) == 0 && x_x86_leaf1_edx_bit(24)) {
#ifdef __x86_64__
    __asm__ volatile("fxrstor64 (%0)" :: "r"(p) : "memory");
#else
    __asm__ volatile("fxrstor (%0)" :: "r"(p) : "memory");
#endif
  }
#else
  (void)p;
#endif
  return XV_UNIT;
}

static int x_x86_xsave_ok(uint8_t *p) {
  return p && ((uintptr_t)p & 63u) == 0 && x_x86_has_osxsave();
}

static uint64_t x_x86_xsave_mask(XVal mask_v) {
  uint64_t mask = (uint64_t)x_int_arg(mask_v, "x86.xsave state mask");
  uint64_t xcr0 = x_x86_xgetbv_raw(0);
  mask &= xcr0;
  if (mask == 0) mask = xcr0 & 3u;
  return mask;
}

static XVal x_builtin_x86_xsave(XVal mem_v, XVal off_v, XVal mask_v) {
  uint8_t *p = x_x86_mem_ptr(mem_v, off_v);
#if X_X86_ARCH
  if (x_x86_xsave_ok(p)) {
    uint64_t m = x_x86_xsave_mask(mask_v);
    uint32_t lo = (uint32_t)m, hi = (uint32_t)(m >> 32);
#ifdef __x86_64__
    __asm__ volatile("xsave64 (%0)" :: "r"(p), "a"(lo), "d"(hi) : "memory");
#else
    __asm__ volatile("xsave (%0)" :: "r"(p), "a"(lo), "d"(hi) : "memory");
#endif
  }
#else
  (void)p; (void)mask_v;
#endif
  return XV_UNIT;
}

static XVal x_builtin_x86_xsaveopt(XVal mem_v, XVal off_v, XVal mask_v) {
  uint8_t *p = x_x86_mem_ptr(mem_v, off_v);
#if X_X86_ARCH
  if (x_x86_xsave_ok(p)) {
    uint64_t m = x_x86_xsave_mask(mask_v);
    uint32_t lo = (uint32_t)m, hi = (uint32_t)(m >> 32);
    if (x_x86_leaf_d_sub1_eax_bit(0))
      __asm__ volatile("xsaveopt64 (%0)" :: "r"(p), "a"(lo), "d"(hi) : "memory");
    else
      __asm__ volatile("xsave64 (%0)" :: "r"(p), "a"(lo), "d"(hi) : "memory");
  }
#else
  (void)p; (void)mask_v;
#endif
  return XV_UNIT;
}

static XVal x_builtin_x86_xsavec(XVal mem_v, XVal off_v, XVal mask_v) {
  uint8_t *p = x_x86_mem_ptr(mem_v, off_v);
#if X_X86_ARCH
  if (x_x86_xsave_ok(p)) {
    uint64_t m = x_x86_xsave_mask(mask_v);
    uint32_t lo = (uint32_t)m, hi = (uint32_t)(m >> 32);
    if (x_x86_leaf_d_sub1_eax_bit(1))
      __asm__ volatile("xsavec (%0)" :: "r"(p), "a"(lo), "d"(hi) : "memory");
    else
      __asm__ volatile("xsave64 (%0)" :: "r"(p), "a"(lo), "d"(hi) : "memory");
  }
#else
  (void)p; (void)mask_v;
#endif
  return XV_UNIT;
}

static XVal x_builtin_x86_xsaves(XVal mem_v, XVal off_v, XVal mask_v) {
  uint8_t *p = x_x86_mem_ptr(mem_v, off_v);
#if X_X86_ARCH
  if (x_x86_xsave_ok(p)) {
    uint64_t m = x_x86_xsave_mask(mask_v);
    uint32_t lo = (uint32_t)m, hi = (uint32_t)(m >> 32);
    if (x_x86_cpl0() && x_x86_leaf_d_sub1_eax_bit(3))
      __asm__ volatile("xsaves64 (%0)" :: "r"(p), "a"(lo), "d"(hi) : "memory");
    else
      __asm__ volatile("xsave64 (%0)" :: "r"(p), "a"(lo), "d"(hi) : "memory");
  }
#else
  (void)p; (void)mask_v;
#endif
  return XV_UNIT;
}

static XVal x_builtin_x86_xrstor(XVal mem_v, XVal off_v, XVal mask_v) {
  uint8_t *p = x_x86_mem_ptr(mem_v, off_v);
#if X_X86_ARCH
  if (x_x86_xsave_ok(p)) {
    uint64_t m = x_x86_xsave_mask(mask_v);
    uint32_t lo = (uint32_t)m, hi = (uint32_t)(m >> 32);
#ifdef __x86_64__
    __asm__ volatile("xrstor64 (%0)" :: "r"(p), "a"(lo), "d"(hi) : "memory");
#else
    __asm__ volatile("xrstor (%0)" :: "r"(p), "a"(lo), "d"(hi) : "memory");
#endif
  }
#else
  (void)p; (void)mask_v;
#endif
  return XV_UNIT;
}

static XVal x_builtin_x86_xrstors(XVal mem_v, XVal off_v, XVal mask_v) {
  uint8_t *p = x_x86_mem_ptr(mem_v, off_v);
#if X_X86_ARCH
  if (x_x86_xsave_ok(p)) {
    uint64_t m = x_x86_xsave_mask(mask_v);
    uint32_t lo = (uint32_t)m, hi = (uint32_t)(m >> 32);
    if (x_x86_cpl0() && x_x86_leaf_d_sub1_eax_bit(3))
      __asm__ volatile("xrstors64 (%0)" :: "r"(p), "a"(lo), "d"(hi) : "memory");
    else
      __asm__ volatile("xrstor64 (%0)" :: "r"(p), "a"(lo), "d"(hi) : "memory");
  }
#else
  (void)p; (void)mask_v;
#endif
  return XV_UNIT;
}

static int x_x86_rtm_ok(void) {
  return x_x86_leaf7_ebx_bit(11);
}

static int x_x86_in_txn(void) {
#if X_X86_ARCH
  unsigned char z = 1;
  __asm__ volatile("xtest\n\tsetz %0" : "=q"(z));
  return z == 0;
#else
  return 0;
#endif
}

static XVal x_builtin_x86_xbegin(void) {
#if X_X86_ARCH
  if (!x_x86_rtm_ok()) return x_int(0);
  uint32_t status = 0;
  __asm__ volatile(
    "xbegin 1f\n\t"
    "movl $-1, %0\n\t"
    "jmp 2f\n\t"
    "1:\n\t"
    "movl %%eax, %0\n\t"
    "2:\n\t"
    : "=&a"(status) :: "cc", "memory");
  return x_int((int64_t)status);
#else
  return x_int(0);
#endif
}

static XVal x_builtin_x86_xend(void) {
#if X_X86_ARCH
  if (x_x86_rtm_ok() && x_x86_in_txn()) __asm__ volatile("xend" ::: "memory");
#endif
  return XV_UNIT;
}

static XVal x_builtin_x86_xtest(void) {
#if X_X86_ARCH
  if (!x_x86_rtm_ok()) return x_bool(false);
  return x_bool(x_x86_in_txn());
#else
  return x_bool(false);
#endif
}

#define X_X86_XABORT_CASE(N) case N: __asm__ volatile("xabort $" #N ::: "memory"); break;
static XVal x_builtin_x86_xabort(XVal code_v) {
  int64_t code = x_int_arg(code_v, "x86.xabort code");
#if X_X86_ARCH
  if (!x_x86_rtm_ok() || !x_x86_in_txn()) return XV_UNIT;
  switch ((int)(code & 0xff)) {
    X_X86_XABORT_CASE(0)
    X_X86_XABORT_CASE(1)
    X_X86_XABORT_CASE(2)
    X_X86_XABORT_CASE(3)
    X_X86_XABORT_CASE(4)
    X_X86_XABORT_CASE(5)
    X_X86_XABORT_CASE(6)
    X_X86_XABORT_CASE(7)
    X_X86_XABORT_CASE(8)
    X_X86_XABORT_CASE(9)
    X_X86_XABORT_CASE(10)
    X_X86_XABORT_CASE(11)
    X_X86_XABORT_CASE(12)
    X_X86_XABORT_CASE(13)
    X_X86_XABORT_CASE(14)
    X_X86_XABORT_CASE(15)
    X_X86_XABORT_CASE(16)
    X_X86_XABORT_CASE(17)
    X_X86_XABORT_CASE(18)
    X_X86_XABORT_CASE(19)
    X_X86_XABORT_CASE(20)
    X_X86_XABORT_CASE(21)
    X_X86_XABORT_CASE(22)
    X_X86_XABORT_CASE(23)
    X_X86_XABORT_CASE(24)
    X_X86_XABORT_CASE(25)
    X_X86_XABORT_CASE(26)
    X_X86_XABORT_CASE(27)
    X_X86_XABORT_CASE(28)
    X_X86_XABORT_CASE(29)
    X_X86_XABORT_CASE(30)
    X_X86_XABORT_CASE(31)
    X_X86_XABORT_CASE(32)
    X_X86_XABORT_CASE(33)
    X_X86_XABORT_CASE(34)
    X_X86_XABORT_CASE(35)
    X_X86_XABORT_CASE(36)
    X_X86_XABORT_CASE(37)
    X_X86_XABORT_CASE(38)
    X_X86_XABORT_CASE(39)
    X_X86_XABORT_CASE(40)
    X_X86_XABORT_CASE(41)
    X_X86_XABORT_CASE(42)
    X_X86_XABORT_CASE(43)
    X_X86_XABORT_CASE(44)
    X_X86_XABORT_CASE(45)
    X_X86_XABORT_CASE(46)
    X_X86_XABORT_CASE(47)
    X_X86_XABORT_CASE(48)
    X_X86_XABORT_CASE(49)
    X_X86_XABORT_CASE(50)
    X_X86_XABORT_CASE(51)
    X_X86_XABORT_CASE(52)
    X_X86_XABORT_CASE(53)
    X_X86_XABORT_CASE(54)
    X_X86_XABORT_CASE(55)
    X_X86_XABORT_CASE(56)
    X_X86_XABORT_CASE(57)
    X_X86_XABORT_CASE(58)
    X_X86_XABORT_CASE(59)
    X_X86_XABORT_CASE(60)
    X_X86_XABORT_CASE(61)
    X_X86_XABORT_CASE(62)
    X_X86_XABORT_CASE(63)
    X_X86_XABORT_CASE(64)
    X_X86_XABORT_CASE(65)
    X_X86_XABORT_CASE(66)
    X_X86_XABORT_CASE(67)
    X_X86_XABORT_CASE(68)
    X_X86_XABORT_CASE(69)
    X_X86_XABORT_CASE(70)
    X_X86_XABORT_CASE(71)
    X_X86_XABORT_CASE(72)
    X_X86_XABORT_CASE(73)
    X_X86_XABORT_CASE(74)
    X_X86_XABORT_CASE(75)
    X_X86_XABORT_CASE(76)
    X_X86_XABORT_CASE(77)
    X_X86_XABORT_CASE(78)
    X_X86_XABORT_CASE(79)
    X_X86_XABORT_CASE(80)
    X_X86_XABORT_CASE(81)
    X_X86_XABORT_CASE(82)
    X_X86_XABORT_CASE(83)
    X_X86_XABORT_CASE(84)
    X_X86_XABORT_CASE(85)
    X_X86_XABORT_CASE(86)
    X_X86_XABORT_CASE(87)
    X_X86_XABORT_CASE(88)
    X_X86_XABORT_CASE(89)
    X_X86_XABORT_CASE(90)
    X_X86_XABORT_CASE(91)
    X_X86_XABORT_CASE(92)
    X_X86_XABORT_CASE(93)
    X_X86_XABORT_CASE(94)
    X_X86_XABORT_CASE(95)
    X_X86_XABORT_CASE(96)
    X_X86_XABORT_CASE(97)
    X_X86_XABORT_CASE(98)
    X_X86_XABORT_CASE(99)
    X_X86_XABORT_CASE(100)
    X_X86_XABORT_CASE(101)
    X_X86_XABORT_CASE(102)
    X_X86_XABORT_CASE(103)
    X_X86_XABORT_CASE(104)
    X_X86_XABORT_CASE(105)
    X_X86_XABORT_CASE(106)
    X_X86_XABORT_CASE(107)
    X_X86_XABORT_CASE(108)
    X_X86_XABORT_CASE(109)
    X_X86_XABORT_CASE(110)
    X_X86_XABORT_CASE(111)
    X_X86_XABORT_CASE(112)
    X_X86_XABORT_CASE(113)
    X_X86_XABORT_CASE(114)
    X_X86_XABORT_CASE(115)
    X_X86_XABORT_CASE(116)
    X_X86_XABORT_CASE(117)
    X_X86_XABORT_CASE(118)
    X_X86_XABORT_CASE(119)
    X_X86_XABORT_CASE(120)
    X_X86_XABORT_CASE(121)
    X_X86_XABORT_CASE(122)
    X_X86_XABORT_CASE(123)
    X_X86_XABORT_CASE(124)
    X_X86_XABORT_CASE(125)
    X_X86_XABORT_CASE(126)
    X_X86_XABORT_CASE(127)
    X_X86_XABORT_CASE(128)
    X_X86_XABORT_CASE(129)
    X_X86_XABORT_CASE(130)
    X_X86_XABORT_CASE(131)
    X_X86_XABORT_CASE(132)
    X_X86_XABORT_CASE(133)
    X_X86_XABORT_CASE(134)
    X_X86_XABORT_CASE(135)
    X_X86_XABORT_CASE(136)
    X_X86_XABORT_CASE(137)
    X_X86_XABORT_CASE(138)
    X_X86_XABORT_CASE(139)
    X_X86_XABORT_CASE(140)
    X_X86_XABORT_CASE(141)
    X_X86_XABORT_CASE(142)
    X_X86_XABORT_CASE(143)
    X_X86_XABORT_CASE(144)
    X_X86_XABORT_CASE(145)
    X_X86_XABORT_CASE(146)
    X_X86_XABORT_CASE(147)
    X_X86_XABORT_CASE(148)
    X_X86_XABORT_CASE(149)
    X_X86_XABORT_CASE(150)
    X_X86_XABORT_CASE(151)
    X_X86_XABORT_CASE(152)
    X_X86_XABORT_CASE(153)
    X_X86_XABORT_CASE(154)
    X_X86_XABORT_CASE(155)
    X_X86_XABORT_CASE(156)
    X_X86_XABORT_CASE(157)
    X_X86_XABORT_CASE(158)
    X_X86_XABORT_CASE(159)
    X_X86_XABORT_CASE(160)
    X_X86_XABORT_CASE(161)
    X_X86_XABORT_CASE(162)
    X_X86_XABORT_CASE(163)
    X_X86_XABORT_CASE(164)
    X_X86_XABORT_CASE(165)
    X_X86_XABORT_CASE(166)
    X_X86_XABORT_CASE(167)
    X_X86_XABORT_CASE(168)
    X_X86_XABORT_CASE(169)
    X_X86_XABORT_CASE(170)
    X_X86_XABORT_CASE(171)
    X_X86_XABORT_CASE(172)
    X_X86_XABORT_CASE(173)
    X_X86_XABORT_CASE(174)
    X_X86_XABORT_CASE(175)
    X_X86_XABORT_CASE(176)
    X_X86_XABORT_CASE(177)
    X_X86_XABORT_CASE(178)
    X_X86_XABORT_CASE(179)
    X_X86_XABORT_CASE(180)
    X_X86_XABORT_CASE(181)
    X_X86_XABORT_CASE(182)
    X_X86_XABORT_CASE(183)
    X_X86_XABORT_CASE(184)
    X_X86_XABORT_CASE(185)
    X_X86_XABORT_CASE(186)
    X_X86_XABORT_CASE(187)
    X_X86_XABORT_CASE(188)
    X_X86_XABORT_CASE(189)
    X_X86_XABORT_CASE(190)
    X_X86_XABORT_CASE(191)
    X_X86_XABORT_CASE(192)
    X_X86_XABORT_CASE(193)
    X_X86_XABORT_CASE(194)
    X_X86_XABORT_CASE(195)
    X_X86_XABORT_CASE(196)
    X_X86_XABORT_CASE(197)
    X_X86_XABORT_CASE(198)
    X_X86_XABORT_CASE(199)
    X_X86_XABORT_CASE(200)
    X_X86_XABORT_CASE(201)
    X_X86_XABORT_CASE(202)
    X_X86_XABORT_CASE(203)
    X_X86_XABORT_CASE(204)
    X_X86_XABORT_CASE(205)
    X_X86_XABORT_CASE(206)
    X_X86_XABORT_CASE(207)
    X_X86_XABORT_CASE(208)
    X_X86_XABORT_CASE(209)
    X_X86_XABORT_CASE(210)
    X_X86_XABORT_CASE(211)
    X_X86_XABORT_CASE(212)
    X_X86_XABORT_CASE(213)
    X_X86_XABORT_CASE(214)
    X_X86_XABORT_CASE(215)
    X_X86_XABORT_CASE(216)
    X_X86_XABORT_CASE(217)
    X_X86_XABORT_CASE(218)
    X_X86_XABORT_CASE(219)
    X_X86_XABORT_CASE(220)
    X_X86_XABORT_CASE(221)
    X_X86_XABORT_CASE(222)
    X_X86_XABORT_CASE(223)
    X_X86_XABORT_CASE(224)
    X_X86_XABORT_CASE(225)
    X_X86_XABORT_CASE(226)
    X_X86_XABORT_CASE(227)
    X_X86_XABORT_CASE(228)
    X_X86_XABORT_CASE(229)
    X_X86_XABORT_CASE(230)
    X_X86_XABORT_CASE(231)
    X_X86_XABORT_CASE(232)
    X_X86_XABORT_CASE(233)
    X_X86_XABORT_CASE(234)
    X_X86_XABORT_CASE(235)
    X_X86_XABORT_CASE(236)
    X_X86_XABORT_CASE(237)
    X_X86_XABORT_CASE(238)
    X_X86_XABORT_CASE(239)
    X_X86_XABORT_CASE(240)
    X_X86_XABORT_CASE(241)
    X_X86_XABORT_CASE(242)
    X_X86_XABORT_CASE(243)
    X_X86_XABORT_CASE(244)
    X_X86_XABORT_CASE(245)
    X_X86_XABORT_CASE(246)
    X_X86_XABORT_CASE(247)
    X_X86_XABORT_CASE(248)
    X_X86_XABORT_CASE(249)
    X_X86_XABORT_CASE(250)
    X_X86_XABORT_CASE(251)
    X_X86_XABORT_CASE(252)
    X_X86_XABORT_CASE(253)
    X_X86_XABORT_CASE(254)
    X_X86_XABORT_CASE(255)
    default: break;
  }
#else
  (void)code;
#endif
  return XV_UNIT;
}

static XVal x_builtin_x86_cmpxchg16b(XVal mem_v, XVal off_v, XVal elo_v, XVal ehi_v,
                                     XVal nlo_v, XVal nhi_v) {
  uint8_t *p = x_x86_mem_ptr(mem_v, off_v);
  uint64_t exp_lo = (uint64_t)x_int_arg(elo_v, "x86.cmpxchg16b expected low");
  uint64_t exp_hi = (uint64_t)x_int_arg(ehi_v, "x86.cmpxchg16b expected high");
  uint64_t new_lo = (uint64_t)x_int_arg(nlo_v, "x86.cmpxchg16b new low");
  uint64_t new_hi = (uint64_t)x_int_arg(nhi_v, "x86.cmpxchg16b new high");
#if defined(__x86_64__)
  if (!p || ((uintptr_t)p & 15u) != 0) {
    bool old = x_gc_suppress;
    x_gc_suppress = true;
    XVal vals[3] = { x_bool(false), x_int((int64_t)exp_lo), x_int((int64_t)exp_hi) };
    XVal out = x_make_tuple(3, vals);
    x_gc_suppress = old;
    return out;
  }
  uint64_t rax = exp_lo, rdx = exp_hi, rbx = new_lo, rcx = new_hi;
  unsigned char ok = 0;
  __asm__ volatile(
    "lock cmpxchg16b (%[ptr])\n\t"
    "setz %[ok]"
    : [ok] "=q"(ok), "+a"(rax), "+d"(rdx), "+b"(rbx), "+c"(rcx)
    : [ptr] "r"(p)
    : "cc", "memory");
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal vals[3] = { x_bool(ok != 0), x_int((int64_t)rax), x_int((int64_t)rdx) };
  XVal out = x_make_tuple(3, vals);
  x_gc_suppress = old;
  return out;
#else
  (void)p; (void)new_lo; (void)new_hi;
  bool old = x_gc_suppress;
  x_gc_suppress = true;
  XVal vals[3] = { x_bool(false), x_int((int64_t)exp_lo), x_int((int64_t)exp_hi) };
  XVal out = x_make_tuple(3, vals);
  x_gc_suppress = old;
  return out;
#endif
}

static XVal x_builtin_x86_tile_loadconfig(XVal mem_v, XVal off_v) {
  uint8_t *p = x_x86_mem_ptr(mem_v, off_v);
#if X_X86_ARCH
  if (p && ((uintptr_t)p & 63u) == 0 && x_x86_amx_ok())
    __asm__ volatile(".intel_syntax noprefix\nldtilecfg [rdx]\n.att_syntax prefix" :: "d"(p) : "memory");
#else
  (void)p;
#endif
  return XV_UNIT;
}

static XVal x_builtin_x86_tile_storeconfig(XVal mem_v, XVal off_v) {
  uint8_t *p = x_x86_mem_ptr(mem_v, off_v);
#if X_X86_ARCH
  if (p && ((uintptr_t)p & 63u) == 0 && x_x86_amx_ok())
    __asm__ volatile(".intel_syntax noprefix\nsttilecfg [rdx]\n.att_syntax prefix" :: "d"(p) : "memory");
#else
  (void)p;
#endif
  return XV_UNIT;
}

static XVal x_builtin_x86_tile_release(void) {
#if X_X86_ARCH
  if (x_x86_amx_ok())
    __asm__ volatile(".intel_syntax noprefix\ntilerelease\n.att_syntax prefix" ::: "memory");
#endif
  return XV_UNIT;
}

#define X_AMX_TILEZERO_CASE(N) case N: __asm__ volatile(".intel_syntax noprefix\ntilezero tmm" #N "\n.att_syntax prefix" ::: "memory"); return XV_UNIT;
static XVal x_builtin_x86_tile_zero(XVal tmm_v) {
  int tmm = (int)x_int_arg(tmm_v, "x86.tile_zero tmm");
#if X_X86_ARCH
  if (!x_x86_amx_ok() || tmm < 0 || tmm > 7) return XV_UNIT;
  switch (tmm) {
    X_AMX_TILEZERO_CASE(0) X_AMX_TILEZERO_CASE(1) X_AMX_TILEZERO_CASE(2) X_AMX_TILEZERO_CASE(3)
    X_AMX_TILEZERO_CASE(4) X_AMX_TILEZERO_CASE(5) X_AMX_TILEZERO_CASE(6) X_AMX_TILEZERO_CASE(7)
    default: break;
  }
#else
  (void)tmm;
#endif
  return XV_UNIT;
}

static XVal x_builtin_x86_tile_loadd(XVal tmm_v, XVal mem_v, XVal off_v, XVal stride_v) {
  int tmm = (int)x_int_arg(tmm_v, "x86.tile_loadd tmm");
  uint8_t *p = x_x86_mem_ptr(mem_v, off_v);
  uint64_t stride = (uint64_t)x_int_arg(stride_v, "x86.tile_loadd stride");
#if X_X86_ARCH
  if (!x_x86_amx_ok() || tmm < 0 || tmm > 7 || !p) return XV_UNIT;
  switch (tmm) {
    case 0: __asm__ volatile(".intel_syntax noprefix\ntileloadd tmm0, [rdx + rcx]\n.att_syntax prefix" :: "d"(p), "c"(stride) : "memory"); break;
    case 1: __asm__ volatile(".intel_syntax noprefix\ntileloadd tmm1, [rdx + rcx]\n.att_syntax prefix" :: "d"(p), "c"(stride) : "memory"); break;
    case 2: __asm__ volatile(".intel_syntax noprefix\ntileloadd tmm2, [rdx + rcx]\n.att_syntax prefix" :: "d"(p), "c"(stride) : "memory"); break;
    case 3: __asm__ volatile(".intel_syntax noprefix\ntileloadd tmm3, [rdx + rcx]\n.att_syntax prefix" :: "d"(p), "c"(stride) : "memory"); break;
    case 4: __asm__ volatile(".intel_syntax noprefix\ntileloadd tmm4, [rdx + rcx]\n.att_syntax prefix" :: "d"(p), "c"(stride) : "memory"); break;
    case 5: __asm__ volatile(".intel_syntax noprefix\ntileloadd tmm5, [rdx + rcx]\n.att_syntax prefix" :: "d"(p), "c"(stride) : "memory"); break;
    case 6: __asm__ volatile(".intel_syntax noprefix\ntileloadd tmm6, [rdx + rcx]\n.att_syntax prefix" :: "d"(p), "c"(stride) : "memory"); break;
    case 7: __asm__ volatile(".intel_syntax noprefix\ntileloadd tmm7, [rdx + rcx]\n.att_syntax prefix" :: "d"(p), "c"(stride) : "memory"); break;
    default: break;
  }
#else
  (void)tmm; (void)p; (void)stride;
#endif
  return XV_UNIT;
}

static XVal x_builtin_x86_tile_stored(XVal tmm_v, XVal mem_v, XVal off_v, XVal stride_v) {
  int tmm = (int)x_int_arg(tmm_v, "x86.tile_stored tmm");
  uint8_t *p = x_x86_mem_ptr(mem_v, off_v);
  uint64_t stride = (uint64_t)x_int_arg(stride_v, "x86.tile_stored stride");
#if X_X86_ARCH
  if (!x_x86_amx_ok() || tmm < 0 || tmm > 7 || !p) return XV_UNIT;
  switch (tmm) {
    case 0: __asm__ volatile(".intel_syntax noprefix\ntilestored [rdx + rcx], tmm0\n.att_syntax prefix" :: "d"(p), "c"(stride) : "memory"); break;
    case 1: __asm__ volatile(".intel_syntax noprefix\ntilestored [rdx + rcx], tmm1\n.att_syntax prefix" :: "d"(p), "c"(stride) : "memory"); break;
    case 2: __asm__ volatile(".intel_syntax noprefix\ntilestored [rdx + rcx], tmm2\n.att_syntax prefix" :: "d"(p), "c"(stride) : "memory"); break;
    case 3: __asm__ volatile(".intel_syntax noprefix\ntilestored [rdx + rcx], tmm3\n.att_syntax prefix" :: "d"(p), "c"(stride) : "memory"); break;
    case 4: __asm__ volatile(".intel_syntax noprefix\ntilestored [rdx + rcx], tmm4\n.att_syntax prefix" :: "d"(p), "c"(stride) : "memory"); break;
    case 5: __asm__ volatile(".intel_syntax noprefix\ntilestored [rdx + rcx], tmm5\n.att_syntax prefix" :: "d"(p), "c"(stride) : "memory"); break;
    case 6: __asm__ volatile(".intel_syntax noprefix\ntilestored [rdx + rcx], tmm6\n.att_syntax prefix" :: "d"(p), "c"(stride) : "memory"); break;
    case 7: __asm__ volatile(".intel_syntax noprefix\ntilestored [rdx + rcx], tmm7\n.att_syntax prefix" :: "d"(p), "c"(stride) : "memory"); break;
    default: break;
  }
#else
  (void)tmm; (void)p; (void)stride;
#endif
  return XV_UNIT;
}

static XVal x_builtin_x86_tile_dpbf16ps(XVal d_v, XVal s1_v, XVal s2_v) {
  int d = (int)x_int_arg(d_v, "x86.tile_dpbf16ps dst");
  int s1 = (int)x_int_arg(s1_v, "x86.tile_dpbf16ps src1");
  int s2 = (int)x_int_arg(s2_v, "x86.tile_dpbf16ps src2");
  if (!x_x86_amx_ok()) return XV_UNIT;
  if (d < 0 || d > 7 || s1 < 0 || s1 > 7 || s2 < 0 || s2 > 7) return XV_UNIT;
  if (d == s1 || d == s2 || s1 == s2) return XV_UNIT;
  switch (d * 64 + s1 * 8 + s2) {
    case 10: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm1, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 11: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm1, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 12: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm1, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 13: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm1, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 14: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm1, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 15: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm1, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 17: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm2, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 19: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm2, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 20: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm2, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 21: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm2, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 22: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm2, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 23: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm2, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 25: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm3, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 26: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm3, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 28: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm3, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 29: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm3, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 30: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm3, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 31: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm3, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 33: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm4, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 34: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm4, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 35: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm4, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 37: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm4, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 38: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm4, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 39: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm4, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 41: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm5, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 42: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm5, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 43: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm5, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 44: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm5, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 46: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm5, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 47: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm5, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 49: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm6, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 50: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm6, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 51: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm6, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 52: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm6, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 53: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm6, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 55: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm6, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 57: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm7, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 58: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm7, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 59: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm7, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 60: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm7, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 61: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm7, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 62: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm0, tmm7, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 66: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm0, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 67: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm0, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 68: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm0, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 69: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm0, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 70: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm0, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 71: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm0, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 80: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm2, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 83: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm2, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 84: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm2, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 85: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm2, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 86: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm2, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 87: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm2, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 88: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm3, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 90: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm3, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 92: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm3, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 93: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm3, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 94: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm3, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 95: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm3, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 96: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm4, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 98: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm4, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 99: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm4, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 101: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm4, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 102: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm4, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 103: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm4, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 104: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm5, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 106: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm5, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 107: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm5, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 108: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm5, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 110: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm5, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 111: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm5, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 112: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm6, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 114: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm6, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 115: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm6, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 116: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm6, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 117: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm6, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 119: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm6, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 120: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm7, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 122: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm7, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 123: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm7, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 124: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm7, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 125: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm7, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 126: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm1, tmm7, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 129: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm0, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 131: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm0, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 132: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm0, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 133: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm0, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 134: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm0, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 135: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm0, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 136: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm1, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 139: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm1, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 140: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm1, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 141: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm1, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 142: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm1, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 143: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm1, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 152: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm3, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 153: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm3, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 156: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm3, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 157: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm3, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 158: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm3, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 159: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm3, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 160: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm4, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 161: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm4, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 163: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm4, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 165: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm4, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 166: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm4, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 167: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm4, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 168: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm5, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 169: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm5, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 171: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm5, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 172: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm5, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 174: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm5, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 175: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm5, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 176: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm6, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 177: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm6, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 179: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm6, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 180: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm6, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 181: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm6, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 183: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm6, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 184: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm7, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 185: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm7, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 187: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm7, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 188: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm7, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 189: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm7, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 190: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm2, tmm7, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 193: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm0, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 194: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm0, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 196: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm0, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 197: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm0, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 198: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm0, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 199: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm0, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 200: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm1, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 202: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm1, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 204: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm1, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 205: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm1, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 206: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm1, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 207: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm1, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 208: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm2, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 209: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm2, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 212: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm2, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 213: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm2, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 214: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm2, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 215: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm2, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 224: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm4, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 225: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm4, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 226: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm4, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 229: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm4, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 230: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm4, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 231: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm4, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 232: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm5, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 233: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm5, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 234: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm5, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 236: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm5, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 238: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm5, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 239: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm5, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 240: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm6, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 241: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm6, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 242: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm6, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 244: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm6, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 245: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm6, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 247: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm6, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 248: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm7, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 249: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm7, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 250: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm7, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 252: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm7, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 253: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm7, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 254: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm3, tmm7, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 257: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm0, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 258: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm0, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 259: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm0, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 261: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm0, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 262: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm0, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 263: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm0, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 264: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm1, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 266: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm1, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 267: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm1, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 269: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm1, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 270: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm1, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 271: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm1, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 272: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm2, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 273: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm2, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 275: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm2, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 277: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm2, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 278: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm2, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 279: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm2, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 280: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm3, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 281: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm3, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 282: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm3, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 285: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm3, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 286: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm3, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 287: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm3, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 296: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm5, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 297: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm5, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 298: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm5, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 299: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm5, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 302: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm5, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 303: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm5, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 304: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm6, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 305: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm6, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 306: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm6, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 307: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm6, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 309: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm6, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 311: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm6, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 312: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm7, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 313: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm7, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 314: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm7, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 315: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm7, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 317: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm7, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 318: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm4, tmm7, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 321: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm0, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 322: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm0, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 323: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm0, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 324: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm0, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 326: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm0, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 327: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm0, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 328: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm1, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 330: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm1, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 331: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm1, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 332: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm1, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 334: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm1, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 335: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm1, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 336: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm2, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 337: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm2, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 339: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm2, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 340: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm2, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 342: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm2, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 343: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm2, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 344: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm3, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 345: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm3, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 346: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm3, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 348: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm3, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 350: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm3, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 351: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm3, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 352: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm4, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 353: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm4, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 354: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm4, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 355: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm4, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 358: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm4, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 359: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm4, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 368: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm6, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 369: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm6, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 370: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm6, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 371: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm6, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 372: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm6, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 375: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm6, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 376: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm7, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 377: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm7, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 378: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm7, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 379: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm7, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 380: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm7, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 382: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm5, tmm7, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 385: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm0, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 386: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm0, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 387: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm0, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 388: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm0, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 389: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm0, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 391: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm0, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 392: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm1, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 394: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm1, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 395: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm1, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 396: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm1, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 397: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm1, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 399: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm1, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 400: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm2, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 401: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm2, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 403: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm2, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 404: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm2, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 405: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm2, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 407: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm2, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 408: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm3, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 409: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm3, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 410: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm3, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 412: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm3, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 413: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm3, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 415: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm3, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 416: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm4, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 417: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm4, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 418: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm4, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 419: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm4, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 421: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm4, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 423: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm4, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 424: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm5, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 425: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm5, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 426: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm5, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 427: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm5, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 428: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm5, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 431: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm5, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 440: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm7, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 441: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm7, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 442: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm7, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 443: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm7, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 444: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm7, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 445: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm6, tmm7, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 449: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm0, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 450: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm0, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 451: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm0, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 452: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm0, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 453: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm0, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 454: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm0, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 456: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm1, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 458: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm1, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 459: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm1, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 460: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm1, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 461: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm1, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 462: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm1, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 464: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm2, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 465: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm2, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 467: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm2, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 468: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm2, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 469: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm2, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 470: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm2, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 472: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm3, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 473: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm3, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 474: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm3, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 476: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm3, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 477: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm3, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 478: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm3, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 480: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm4, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 481: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm4, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 482: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm4, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 483: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm4, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 485: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm4, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 486: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm4, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 488: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm5, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 489: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm5, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 490: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm5, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 491: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm5, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 492: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm5, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 494: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm5, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 496: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm6, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 497: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm6, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 498: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm6, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 499: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm6, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 500: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm6, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 501: __asm__ volatile(".intel_syntax noprefix\ntdpbf16ps tmm7, tmm6, tmm5\n.att_syntax prefix" ::: "memory"); break;
    default: break;
  }
  return XV_UNIT;
}

static XVal x_builtin_x86_tile_dpfp16ps(XVal d_v, XVal s1_v, XVal s2_v) {
  int d = (int)x_int_arg(d_v, "x86.tile_dpfp16ps dst");
  int s1 = (int)x_int_arg(s1_v, "x86.tile_dpfp16ps src1");
  int s2 = (int)x_int_arg(s2_v, "x86.tile_dpfp16ps src2");
  if (!x_x86_amx_ok()) return XV_UNIT;
  if (d < 0 || d > 7 || s1 < 0 || s1 > 7 || s2 < 0 || s2 > 7) return XV_UNIT;
  if (d == s1 || d == s2 || s1 == s2) return XV_UNIT;
  switch (d * 64 + s1 * 8 + s2) {
    case 10: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm1, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 11: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm1, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 12: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm1, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 13: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm1, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 14: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm1, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 15: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm1, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 17: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm2, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 19: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm2, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 20: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm2, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 21: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm2, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 22: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm2, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 23: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm2, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 25: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm3, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 26: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm3, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 28: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm3, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 29: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm3, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 30: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm3, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 31: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm3, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 33: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm4, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 34: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm4, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 35: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm4, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 37: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm4, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 38: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm4, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 39: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm4, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 41: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm5, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 42: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm5, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 43: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm5, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 44: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm5, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 46: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm5, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 47: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm5, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 49: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm6, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 50: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm6, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 51: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm6, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 52: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm6, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 53: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm6, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 55: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm6, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 57: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm7, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 58: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm7, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 59: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm7, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 60: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm7, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 61: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm7, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 62: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm0, tmm7, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 66: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm0, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 67: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm0, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 68: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm0, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 69: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm0, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 70: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm0, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 71: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm0, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 80: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm2, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 83: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm2, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 84: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm2, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 85: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm2, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 86: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm2, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 87: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm2, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 88: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm3, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 90: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm3, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 92: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm3, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 93: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm3, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 94: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm3, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 95: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm3, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 96: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm4, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 98: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm4, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 99: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm4, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 101: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm4, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 102: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm4, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 103: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm4, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 104: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm5, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 106: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm5, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 107: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm5, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 108: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm5, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 110: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm5, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 111: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm5, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 112: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm6, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 114: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm6, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 115: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm6, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 116: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm6, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 117: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm6, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 119: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm6, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 120: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm7, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 122: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm7, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 123: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm7, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 124: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm7, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 125: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm7, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 126: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm1, tmm7, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 129: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm0, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 131: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm0, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 132: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm0, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 133: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm0, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 134: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm0, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 135: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm0, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 136: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm1, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 139: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm1, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 140: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm1, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 141: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm1, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 142: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm1, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 143: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm1, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 152: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm3, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 153: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm3, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 156: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm3, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 157: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm3, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 158: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm3, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 159: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm3, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 160: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm4, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 161: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm4, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 163: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm4, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 165: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm4, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 166: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm4, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 167: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm4, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 168: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm5, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 169: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm5, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 171: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm5, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 172: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm5, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 174: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm5, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 175: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm5, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 176: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm6, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 177: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm6, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 179: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm6, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 180: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm6, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 181: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm6, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 183: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm6, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 184: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm7, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 185: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm7, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 187: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm7, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 188: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm7, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 189: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm7, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 190: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm2, tmm7, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 193: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm0, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 194: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm0, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 196: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm0, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 197: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm0, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 198: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm0, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 199: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm0, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 200: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm1, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 202: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm1, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 204: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm1, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 205: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm1, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 206: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm1, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 207: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm1, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 208: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm2, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 209: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm2, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 212: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm2, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 213: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm2, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 214: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm2, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 215: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm2, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 224: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm4, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 225: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm4, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 226: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm4, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 229: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm4, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 230: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm4, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 231: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm4, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 232: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm5, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 233: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm5, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 234: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm5, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 236: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm5, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 238: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm5, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 239: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm5, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 240: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm6, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 241: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm6, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 242: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm6, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 244: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm6, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 245: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm6, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 247: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm6, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 248: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm7, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 249: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm7, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 250: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm7, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 252: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm7, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 253: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm7, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 254: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm3, tmm7, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 257: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm0, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 258: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm0, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 259: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm0, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 261: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm0, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 262: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm0, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 263: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm0, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 264: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm1, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 266: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm1, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 267: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm1, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 269: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm1, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 270: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm1, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 271: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm1, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 272: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm2, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 273: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm2, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 275: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm2, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 277: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm2, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 278: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm2, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 279: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm2, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 280: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm3, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 281: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm3, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 282: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm3, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 285: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm3, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 286: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm3, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 287: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm3, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 296: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm5, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 297: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm5, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 298: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm5, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 299: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm5, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 302: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm5, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 303: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm5, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 304: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm6, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 305: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm6, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 306: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm6, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 307: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm6, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 309: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm6, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 311: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm6, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 312: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm7, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 313: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm7, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 314: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm7, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 315: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm7, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 317: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm7, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 318: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm4, tmm7, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 321: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm0, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 322: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm0, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 323: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm0, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 324: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm0, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 326: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm0, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 327: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm0, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 328: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm1, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 330: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm1, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 331: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm1, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 332: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm1, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 334: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm1, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 335: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm1, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 336: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm2, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 337: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm2, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 339: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm2, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 340: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm2, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 342: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm2, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 343: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm2, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 344: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm3, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 345: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm3, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 346: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm3, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 348: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm3, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 350: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm3, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 351: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm3, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 352: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm4, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 353: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm4, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 354: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm4, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 355: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm4, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 358: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm4, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 359: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm4, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 368: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm6, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 369: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm6, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 370: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm6, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 371: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm6, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 372: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm6, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 375: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm6, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 376: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm7, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 377: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm7, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 378: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm7, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 379: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm7, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 380: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm7, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 382: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm5, tmm7, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 385: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm0, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 386: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm0, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 387: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm0, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 388: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm0, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 389: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm0, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 391: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm0, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 392: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm1, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 394: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm1, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 395: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm1, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 396: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm1, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 397: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm1, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 399: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm1, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 400: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm2, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 401: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm2, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 403: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm2, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 404: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm2, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 405: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm2, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 407: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm2, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 408: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm3, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 409: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm3, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 410: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm3, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 412: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm3, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 413: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm3, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 415: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm3, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 416: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm4, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 417: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm4, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 418: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm4, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 419: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm4, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 421: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm4, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 423: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm4, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 424: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm5, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 425: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm5, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 426: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm5, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 427: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm5, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 428: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm5, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 431: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm5, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 440: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm7, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 441: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm7, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 442: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm7, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 443: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm7, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 444: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm7, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 445: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm6, tmm7, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 449: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm0, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 450: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm0, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 451: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm0, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 452: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm0, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 453: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm0, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 454: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm0, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 456: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm1, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 458: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm1, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 459: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm1, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 460: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm1, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 461: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm1, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 462: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm1, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 464: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm2, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 465: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm2, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 467: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm2, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 468: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm2, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 469: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm2, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 470: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm2, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 472: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm3, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 473: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm3, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 474: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm3, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 476: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm3, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 477: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm3, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 478: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm3, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 480: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm4, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 481: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm4, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 482: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm4, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 483: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm4, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 485: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm4, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 486: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm4, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 488: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm5, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 489: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm5, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 490: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm5, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 491: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm5, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 492: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm5, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 494: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm5, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 496: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm6, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 497: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm6, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 498: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm6, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 499: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm6, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 500: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm6, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 501: __asm__ volatile(".intel_syntax noprefix\ntdpfp16ps tmm7, tmm6, tmm5\n.att_syntax prefix" ::: "memory"); break;
    default: break;
  }
  return XV_UNIT;
}

static XVal x_builtin_x86_tile_dpbssd(XVal d_v, XVal s1_v, XVal s2_v) {
  int d = (int)x_int_arg(d_v, "x86.tile_dpbssd dst");
  int s1 = (int)x_int_arg(s1_v, "x86.tile_dpbssd src1");
  int s2 = (int)x_int_arg(s2_v, "x86.tile_dpbssd src2");
  if (!x_x86_amx_ok()) return XV_UNIT;
  if (d < 0 || d > 7 || s1 < 0 || s1 > 7 || s2 < 0 || s2 > 7) return XV_UNIT;
  if (d == s1 || d == s2 || s1 == s2) return XV_UNIT;
  switch (d * 64 + s1 * 8 + s2) {
    case 10: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm1, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 11: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm1, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 12: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm1, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 13: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm1, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 14: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm1, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 15: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm1, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 17: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm2, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 19: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm2, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 20: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm2, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 21: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm2, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 22: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm2, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 23: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm2, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 25: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm3, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 26: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm3, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 28: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm3, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 29: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm3, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 30: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm3, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 31: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm3, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 33: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm4, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 34: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm4, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 35: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm4, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 37: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm4, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 38: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm4, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 39: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm4, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 41: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm5, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 42: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm5, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 43: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm5, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 44: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm5, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 46: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm5, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 47: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm5, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 49: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm6, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 50: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm6, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 51: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm6, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 52: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm6, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 53: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm6, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 55: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm6, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 57: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm7, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 58: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm7, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 59: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm7, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 60: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm7, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 61: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm7, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 62: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm0, tmm7, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 66: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm0, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 67: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm0, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 68: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm0, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 69: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm0, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 70: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm0, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 71: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm0, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 80: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm2, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 83: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm2, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 84: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm2, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 85: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm2, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 86: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm2, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 87: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm2, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 88: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm3, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 90: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm3, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 92: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm3, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 93: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm3, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 94: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm3, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 95: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm3, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 96: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm4, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 98: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm4, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 99: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm4, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 101: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm4, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 102: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm4, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 103: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm4, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 104: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm5, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 106: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm5, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 107: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm5, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 108: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm5, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 110: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm5, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 111: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm5, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 112: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm6, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 114: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm6, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 115: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm6, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 116: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm6, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 117: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm6, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 119: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm6, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 120: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm7, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 122: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm7, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 123: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm7, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 124: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm7, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 125: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm7, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 126: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm1, tmm7, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 129: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm0, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 131: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm0, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 132: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm0, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 133: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm0, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 134: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm0, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 135: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm0, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 136: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm1, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 139: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm1, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 140: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm1, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 141: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm1, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 142: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm1, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 143: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm1, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 152: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm3, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 153: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm3, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 156: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm3, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 157: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm3, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 158: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm3, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 159: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm3, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 160: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm4, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 161: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm4, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 163: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm4, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 165: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm4, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 166: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm4, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 167: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm4, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 168: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm5, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 169: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm5, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 171: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm5, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 172: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm5, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 174: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm5, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 175: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm5, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 176: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm6, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 177: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm6, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 179: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm6, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 180: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm6, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 181: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm6, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 183: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm6, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 184: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm7, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 185: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm7, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 187: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm7, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 188: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm7, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 189: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm7, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 190: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm2, tmm7, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 193: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm0, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 194: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm0, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 196: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm0, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 197: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm0, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 198: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm0, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 199: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm0, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 200: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm1, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 202: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm1, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 204: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm1, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 205: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm1, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 206: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm1, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 207: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm1, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 208: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm2, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 209: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm2, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 212: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm2, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 213: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm2, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 214: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm2, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 215: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm2, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 224: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm4, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 225: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm4, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 226: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm4, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 229: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm4, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 230: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm4, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 231: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm4, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 232: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm5, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 233: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm5, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 234: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm5, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 236: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm5, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 238: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm5, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 239: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm5, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 240: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm6, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 241: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm6, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 242: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm6, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 244: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm6, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 245: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm6, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 247: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm6, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 248: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm7, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 249: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm7, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 250: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm7, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 252: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm7, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 253: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm7, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 254: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm3, tmm7, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 257: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm0, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 258: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm0, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 259: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm0, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 261: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm0, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 262: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm0, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 263: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm0, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 264: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm1, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 266: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm1, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 267: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm1, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 269: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm1, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 270: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm1, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 271: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm1, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 272: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm2, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 273: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm2, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 275: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm2, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 277: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm2, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 278: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm2, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 279: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm2, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 280: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm3, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 281: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm3, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 282: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm3, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 285: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm3, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 286: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm3, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 287: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm3, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 296: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm5, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 297: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm5, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 298: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm5, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 299: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm5, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 302: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm5, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 303: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm5, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 304: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm6, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 305: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm6, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 306: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm6, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 307: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm6, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 309: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm6, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 311: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm6, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 312: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm7, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 313: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm7, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 314: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm7, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 315: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm7, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 317: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm7, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 318: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm4, tmm7, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 321: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm0, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 322: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm0, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 323: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm0, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 324: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm0, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 326: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm0, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 327: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm0, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 328: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm1, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 330: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm1, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 331: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm1, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 332: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm1, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 334: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm1, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 335: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm1, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 336: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm2, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 337: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm2, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 339: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm2, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 340: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm2, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 342: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm2, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 343: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm2, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 344: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm3, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 345: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm3, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 346: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm3, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 348: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm3, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 350: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm3, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 351: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm3, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 352: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm4, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 353: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm4, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 354: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm4, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 355: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm4, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 358: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm4, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 359: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm4, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 368: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm6, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 369: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm6, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 370: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm6, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 371: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm6, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 372: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm6, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 375: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm6, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 376: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm7, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 377: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm7, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 378: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm7, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 379: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm7, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 380: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm7, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 382: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm5, tmm7, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 385: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm0, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 386: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm0, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 387: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm0, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 388: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm0, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 389: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm0, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 391: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm0, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 392: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm1, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 394: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm1, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 395: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm1, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 396: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm1, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 397: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm1, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 399: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm1, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 400: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm2, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 401: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm2, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 403: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm2, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 404: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm2, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 405: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm2, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 407: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm2, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 408: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm3, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 409: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm3, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 410: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm3, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 412: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm3, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 413: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm3, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 415: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm3, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 416: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm4, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 417: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm4, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 418: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm4, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 419: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm4, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 421: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm4, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 423: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm4, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 424: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm5, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 425: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm5, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 426: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm5, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 427: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm5, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 428: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm5, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 431: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm5, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 440: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm7, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 441: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm7, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 442: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm7, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 443: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm7, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 444: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm7, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 445: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm6, tmm7, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 449: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm0, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 450: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm0, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 451: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm0, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 452: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm0, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 453: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm0, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 454: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm0, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 456: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm1, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 458: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm1, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 459: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm1, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 460: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm1, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 461: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm1, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 462: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm1, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 464: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm2, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 465: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm2, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 467: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm2, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 468: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm2, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 469: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm2, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 470: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm2, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 472: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm3, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 473: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm3, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 474: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm3, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 476: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm3, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 477: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm3, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 478: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm3, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 480: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm4, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 481: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm4, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 482: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm4, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 483: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm4, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 485: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm4, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 486: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm4, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 488: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm5, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 489: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm5, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 490: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm5, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 491: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm5, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 492: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm5, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 494: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm5, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 496: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm6, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 497: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm6, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 498: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm6, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 499: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm6, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 500: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm6, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 501: __asm__ volatile(".intel_syntax noprefix\ntdpbssd tmm7, tmm6, tmm5\n.att_syntax prefix" ::: "memory"); break;
    default: break;
  }
  return XV_UNIT;
}

static XVal x_builtin_x86_tile_dpbsud(XVal d_v, XVal s1_v, XVal s2_v) {
  int d = (int)x_int_arg(d_v, "x86.tile_dpbsud dst");
  int s1 = (int)x_int_arg(s1_v, "x86.tile_dpbsud src1");
  int s2 = (int)x_int_arg(s2_v, "x86.tile_dpbsud src2");
  if (!x_x86_amx_ok()) return XV_UNIT;
  if (d < 0 || d > 7 || s1 < 0 || s1 > 7 || s2 < 0 || s2 > 7) return XV_UNIT;
  if (d == s1 || d == s2 || s1 == s2) return XV_UNIT;
  switch (d * 64 + s1 * 8 + s2) {
    case 10: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm1, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 11: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm1, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 12: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm1, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 13: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm1, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 14: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm1, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 15: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm1, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 17: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm2, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 19: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm2, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 20: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm2, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 21: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm2, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 22: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm2, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 23: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm2, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 25: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm3, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 26: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm3, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 28: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm3, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 29: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm3, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 30: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm3, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 31: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm3, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 33: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm4, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 34: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm4, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 35: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm4, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 37: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm4, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 38: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm4, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 39: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm4, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 41: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm5, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 42: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm5, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 43: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm5, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 44: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm5, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 46: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm5, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 47: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm5, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 49: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm6, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 50: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm6, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 51: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm6, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 52: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm6, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 53: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm6, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 55: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm6, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 57: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm7, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 58: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm7, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 59: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm7, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 60: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm7, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 61: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm7, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 62: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm0, tmm7, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 66: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm0, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 67: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm0, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 68: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm0, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 69: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm0, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 70: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm0, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 71: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm0, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 80: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm2, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 83: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm2, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 84: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm2, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 85: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm2, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 86: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm2, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 87: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm2, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 88: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm3, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 90: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm3, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 92: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm3, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 93: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm3, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 94: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm3, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 95: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm3, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 96: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm4, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 98: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm4, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 99: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm4, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 101: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm4, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 102: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm4, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 103: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm4, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 104: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm5, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 106: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm5, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 107: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm5, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 108: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm5, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 110: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm5, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 111: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm5, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 112: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm6, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 114: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm6, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 115: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm6, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 116: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm6, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 117: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm6, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 119: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm6, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 120: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm7, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 122: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm7, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 123: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm7, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 124: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm7, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 125: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm7, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 126: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm1, tmm7, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 129: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm0, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 131: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm0, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 132: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm0, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 133: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm0, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 134: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm0, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 135: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm0, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 136: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm1, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 139: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm1, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 140: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm1, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 141: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm1, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 142: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm1, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 143: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm1, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 152: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm3, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 153: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm3, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 156: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm3, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 157: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm3, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 158: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm3, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 159: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm3, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 160: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm4, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 161: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm4, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 163: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm4, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 165: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm4, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 166: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm4, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 167: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm4, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 168: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm5, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 169: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm5, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 171: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm5, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 172: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm5, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 174: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm5, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 175: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm5, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 176: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm6, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 177: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm6, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 179: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm6, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 180: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm6, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 181: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm6, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 183: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm6, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 184: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm7, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 185: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm7, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 187: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm7, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 188: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm7, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 189: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm7, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 190: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm2, tmm7, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 193: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm0, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 194: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm0, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 196: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm0, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 197: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm0, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 198: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm0, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 199: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm0, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 200: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm1, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 202: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm1, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 204: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm1, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 205: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm1, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 206: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm1, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 207: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm1, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 208: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm2, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 209: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm2, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 212: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm2, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 213: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm2, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 214: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm2, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 215: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm2, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 224: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm4, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 225: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm4, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 226: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm4, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 229: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm4, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 230: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm4, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 231: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm4, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 232: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm5, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 233: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm5, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 234: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm5, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 236: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm5, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 238: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm5, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 239: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm5, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 240: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm6, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 241: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm6, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 242: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm6, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 244: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm6, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 245: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm6, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 247: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm6, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 248: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm7, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 249: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm7, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 250: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm7, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 252: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm7, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 253: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm7, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 254: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm3, tmm7, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 257: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm0, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 258: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm0, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 259: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm0, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 261: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm0, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 262: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm0, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 263: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm0, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 264: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm1, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 266: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm1, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 267: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm1, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 269: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm1, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 270: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm1, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 271: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm1, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 272: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm2, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 273: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm2, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 275: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm2, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 277: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm2, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 278: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm2, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 279: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm2, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 280: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm3, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 281: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm3, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 282: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm3, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 285: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm3, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 286: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm3, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 287: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm3, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 296: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm5, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 297: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm5, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 298: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm5, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 299: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm5, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 302: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm5, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 303: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm5, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 304: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm6, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 305: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm6, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 306: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm6, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 307: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm6, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 309: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm6, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 311: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm6, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 312: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm7, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 313: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm7, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 314: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm7, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 315: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm7, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 317: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm7, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 318: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm4, tmm7, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 321: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm0, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 322: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm0, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 323: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm0, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 324: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm0, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 326: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm0, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 327: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm0, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 328: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm1, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 330: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm1, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 331: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm1, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 332: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm1, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 334: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm1, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 335: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm1, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 336: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm2, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 337: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm2, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 339: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm2, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 340: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm2, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 342: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm2, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 343: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm2, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 344: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm3, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 345: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm3, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 346: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm3, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 348: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm3, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 350: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm3, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 351: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm3, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 352: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm4, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 353: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm4, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 354: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm4, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 355: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm4, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 358: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm4, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 359: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm4, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 368: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm6, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 369: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm6, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 370: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm6, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 371: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm6, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 372: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm6, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 375: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm6, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 376: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm7, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 377: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm7, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 378: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm7, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 379: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm7, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 380: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm7, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 382: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm5, tmm7, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 385: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm0, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 386: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm0, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 387: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm0, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 388: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm0, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 389: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm0, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 391: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm0, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 392: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm1, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 394: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm1, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 395: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm1, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 396: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm1, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 397: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm1, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 399: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm1, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 400: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm2, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 401: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm2, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 403: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm2, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 404: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm2, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 405: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm2, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 407: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm2, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 408: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm3, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 409: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm3, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 410: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm3, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 412: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm3, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 413: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm3, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 415: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm3, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 416: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm4, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 417: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm4, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 418: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm4, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 419: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm4, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 421: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm4, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 423: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm4, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 424: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm5, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 425: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm5, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 426: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm5, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 427: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm5, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 428: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm5, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 431: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm5, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 440: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm7, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 441: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm7, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 442: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm7, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 443: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm7, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 444: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm7, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 445: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm6, tmm7, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 449: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm0, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 450: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm0, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 451: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm0, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 452: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm0, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 453: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm0, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 454: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm0, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 456: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm1, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 458: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm1, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 459: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm1, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 460: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm1, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 461: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm1, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 462: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm1, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 464: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm2, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 465: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm2, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 467: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm2, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 468: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm2, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 469: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm2, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 470: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm2, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 472: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm3, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 473: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm3, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 474: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm3, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 476: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm3, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 477: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm3, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 478: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm3, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 480: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm4, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 481: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm4, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 482: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm4, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 483: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm4, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 485: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm4, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 486: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm4, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 488: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm5, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 489: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm5, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 490: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm5, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 491: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm5, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 492: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm5, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 494: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm5, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 496: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm6, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 497: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm6, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 498: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm6, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 499: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm6, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 500: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm6, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 501: __asm__ volatile(".intel_syntax noprefix\ntdpbsud tmm7, tmm6, tmm5\n.att_syntax prefix" ::: "memory"); break;
    default: break;
  }
  return XV_UNIT;
}

static XVal x_builtin_x86_tile_dpbusd(XVal d_v, XVal s1_v, XVal s2_v) {
  int d = (int)x_int_arg(d_v, "x86.tile_dpbusd dst");
  int s1 = (int)x_int_arg(s1_v, "x86.tile_dpbusd src1");
  int s2 = (int)x_int_arg(s2_v, "x86.tile_dpbusd src2");
  if (!x_x86_amx_ok()) return XV_UNIT;
  if (d < 0 || d > 7 || s1 < 0 || s1 > 7 || s2 < 0 || s2 > 7) return XV_UNIT;
  if (d == s1 || d == s2 || s1 == s2) return XV_UNIT;
  switch (d * 64 + s1 * 8 + s2) {
    case 10: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm1, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 11: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm1, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 12: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm1, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 13: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm1, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 14: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm1, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 15: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm1, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 17: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm2, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 19: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm2, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 20: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm2, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 21: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm2, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 22: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm2, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 23: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm2, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 25: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm3, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 26: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm3, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 28: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm3, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 29: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm3, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 30: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm3, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 31: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm3, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 33: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm4, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 34: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm4, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 35: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm4, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 37: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm4, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 38: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm4, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 39: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm4, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 41: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm5, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 42: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm5, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 43: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm5, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 44: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm5, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 46: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm5, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 47: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm5, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 49: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm6, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 50: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm6, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 51: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm6, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 52: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm6, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 53: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm6, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 55: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm6, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 57: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm7, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 58: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm7, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 59: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm7, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 60: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm7, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 61: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm7, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 62: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm0, tmm7, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 66: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm0, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 67: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm0, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 68: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm0, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 69: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm0, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 70: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm0, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 71: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm0, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 80: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm2, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 83: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm2, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 84: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm2, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 85: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm2, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 86: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm2, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 87: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm2, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 88: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm3, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 90: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm3, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 92: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm3, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 93: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm3, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 94: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm3, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 95: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm3, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 96: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm4, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 98: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm4, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 99: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm4, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 101: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm4, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 102: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm4, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 103: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm4, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 104: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm5, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 106: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm5, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 107: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm5, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 108: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm5, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 110: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm5, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 111: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm5, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 112: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm6, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 114: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm6, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 115: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm6, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 116: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm6, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 117: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm6, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 119: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm6, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 120: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm7, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 122: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm7, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 123: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm7, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 124: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm7, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 125: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm7, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 126: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm1, tmm7, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 129: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm0, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 131: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm0, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 132: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm0, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 133: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm0, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 134: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm0, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 135: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm0, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 136: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm1, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 139: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm1, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 140: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm1, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 141: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm1, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 142: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm1, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 143: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm1, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 152: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm3, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 153: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm3, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 156: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm3, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 157: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm3, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 158: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm3, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 159: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm3, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 160: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm4, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 161: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm4, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 163: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm4, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 165: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm4, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 166: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm4, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 167: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm4, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 168: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm5, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 169: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm5, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 171: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm5, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 172: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm5, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 174: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm5, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 175: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm5, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 176: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm6, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 177: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm6, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 179: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm6, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 180: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm6, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 181: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm6, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 183: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm6, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 184: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm7, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 185: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm7, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 187: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm7, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 188: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm7, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 189: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm7, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 190: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm2, tmm7, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 193: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm0, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 194: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm0, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 196: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm0, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 197: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm0, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 198: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm0, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 199: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm0, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 200: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm1, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 202: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm1, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 204: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm1, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 205: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm1, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 206: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm1, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 207: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm1, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 208: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm2, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 209: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm2, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 212: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm2, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 213: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm2, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 214: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm2, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 215: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm2, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 224: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm4, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 225: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm4, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 226: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm4, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 229: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm4, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 230: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm4, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 231: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm4, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 232: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm5, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 233: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm5, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 234: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm5, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 236: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm5, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 238: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm5, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 239: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm5, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 240: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm6, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 241: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm6, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 242: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm6, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 244: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm6, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 245: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm6, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 247: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm6, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 248: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm7, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 249: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm7, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 250: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm7, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 252: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm7, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 253: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm7, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 254: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm3, tmm7, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 257: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm0, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 258: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm0, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 259: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm0, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 261: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm0, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 262: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm0, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 263: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm0, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 264: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm1, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 266: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm1, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 267: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm1, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 269: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm1, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 270: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm1, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 271: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm1, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 272: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm2, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 273: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm2, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 275: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm2, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 277: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm2, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 278: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm2, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 279: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm2, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 280: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm3, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 281: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm3, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 282: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm3, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 285: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm3, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 286: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm3, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 287: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm3, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 296: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm5, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 297: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm5, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 298: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm5, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 299: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm5, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 302: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm5, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 303: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm5, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 304: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm6, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 305: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm6, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 306: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm6, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 307: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm6, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 309: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm6, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 311: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm6, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 312: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm7, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 313: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm7, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 314: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm7, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 315: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm7, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 317: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm7, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 318: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm4, tmm7, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 321: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm0, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 322: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm0, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 323: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm0, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 324: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm0, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 326: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm0, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 327: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm0, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 328: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm1, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 330: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm1, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 331: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm1, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 332: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm1, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 334: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm1, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 335: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm1, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 336: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm2, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 337: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm2, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 339: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm2, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 340: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm2, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 342: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm2, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 343: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm2, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 344: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm3, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 345: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm3, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 346: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm3, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 348: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm3, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 350: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm3, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 351: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm3, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 352: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm4, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 353: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm4, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 354: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm4, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 355: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm4, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 358: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm4, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 359: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm4, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 368: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm6, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 369: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm6, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 370: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm6, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 371: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm6, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 372: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm6, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 375: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm6, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 376: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm7, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 377: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm7, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 378: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm7, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 379: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm7, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 380: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm7, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 382: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm5, tmm7, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 385: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm0, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 386: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm0, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 387: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm0, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 388: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm0, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 389: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm0, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 391: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm0, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 392: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm1, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 394: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm1, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 395: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm1, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 396: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm1, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 397: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm1, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 399: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm1, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 400: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm2, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 401: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm2, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 403: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm2, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 404: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm2, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 405: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm2, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 407: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm2, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 408: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm3, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 409: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm3, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 410: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm3, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 412: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm3, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 413: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm3, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 415: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm3, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 416: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm4, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 417: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm4, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 418: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm4, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 419: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm4, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 421: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm4, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 423: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm4, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 424: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm5, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 425: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm5, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 426: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm5, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 427: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm5, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 428: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm5, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 431: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm5, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 440: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm7, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 441: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm7, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 442: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm7, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 443: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm7, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 444: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm7, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 445: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm6, tmm7, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 449: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm0, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 450: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm0, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 451: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm0, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 452: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm0, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 453: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm0, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 454: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm0, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 456: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm1, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 458: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm1, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 459: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm1, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 460: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm1, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 461: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm1, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 462: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm1, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 464: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm2, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 465: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm2, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 467: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm2, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 468: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm2, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 469: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm2, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 470: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm2, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 472: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm3, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 473: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm3, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 474: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm3, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 476: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm3, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 477: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm3, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 478: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm3, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 480: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm4, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 481: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm4, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 482: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm4, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 483: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm4, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 485: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm4, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 486: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm4, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 488: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm5, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 489: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm5, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 490: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm5, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 491: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm5, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 492: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm5, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 494: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm5, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 496: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm6, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 497: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm6, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 498: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm6, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 499: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm6, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 500: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm6, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 501: __asm__ volatile(".intel_syntax noprefix\ntdpbusd tmm7, tmm6, tmm5\n.att_syntax prefix" ::: "memory"); break;
    default: break;
  }
  return XV_UNIT;
}

static XVal x_builtin_x86_tile_dpbuud(XVal d_v, XVal s1_v, XVal s2_v) {
  int d = (int)x_int_arg(d_v, "x86.tile_dpbuud dst");
  int s1 = (int)x_int_arg(s1_v, "x86.tile_dpbuud src1");
  int s2 = (int)x_int_arg(s2_v, "x86.tile_dpbuud src2");
  if (!x_x86_amx_ok()) return XV_UNIT;
  if (d < 0 || d > 7 || s1 < 0 || s1 > 7 || s2 < 0 || s2 > 7) return XV_UNIT;
  if (d == s1 || d == s2 || s1 == s2) return XV_UNIT;
  switch (d * 64 + s1 * 8 + s2) {
    case 10: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm1, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 11: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm1, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 12: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm1, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 13: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm1, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 14: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm1, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 15: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm1, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 17: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm2, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 19: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm2, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 20: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm2, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 21: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm2, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 22: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm2, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 23: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm2, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 25: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm3, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 26: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm3, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 28: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm3, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 29: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm3, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 30: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm3, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 31: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm3, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 33: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm4, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 34: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm4, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 35: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm4, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 37: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm4, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 38: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm4, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 39: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm4, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 41: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm5, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 42: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm5, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 43: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm5, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 44: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm5, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 46: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm5, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 47: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm5, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 49: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm6, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 50: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm6, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 51: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm6, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 52: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm6, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 53: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm6, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 55: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm6, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 57: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm7, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 58: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm7, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 59: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm7, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 60: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm7, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 61: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm7, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 62: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm0, tmm7, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 66: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm0, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 67: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm0, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 68: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm0, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 69: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm0, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 70: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm0, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 71: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm0, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 80: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm2, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 83: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm2, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 84: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm2, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 85: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm2, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 86: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm2, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 87: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm2, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 88: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm3, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 90: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm3, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 92: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm3, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 93: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm3, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 94: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm3, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 95: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm3, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 96: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm4, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 98: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm4, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 99: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm4, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 101: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm4, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 102: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm4, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 103: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm4, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 104: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm5, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 106: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm5, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 107: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm5, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 108: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm5, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 110: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm5, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 111: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm5, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 112: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm6, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 114: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm6, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 115: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm6, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 116: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm6, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 117: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm6, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 119: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm6, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 120: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm7, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 122: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm7, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 123: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm7, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 124: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm7, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 125: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm7, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 126: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm1, tmm7, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 129: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm0, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 131: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm0, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 132: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm0, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 133: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm0, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 134: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm0, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 135: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm0, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 136: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm1, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 139: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm1, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 140: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm1, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 141: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm1, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 142: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm1, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 143: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm1, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 152: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm3, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 153: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm3, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 156: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm3, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 157: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm3, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 158: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm3, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 159: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm3, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 160: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm4, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 161: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm4, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 163: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm4, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 165: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm4, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 166: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm4, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 167: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm4, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 168: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm5, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 169: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm5, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 171: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm5, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 172: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm5, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 174: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm5, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 175: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm5, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 176: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm6, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 177: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm6, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 179: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm6, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 180: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm6, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 181: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm6, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 183: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm6, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 184: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm7, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 185: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm7, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 187: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm7, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 188: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm7, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 189: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm7, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 190: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm2, tmm7, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 193: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm0, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 194: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm0, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 196: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm0, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 197: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm0, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 198: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm0, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 199: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm0, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 200: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm1, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 202: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm1, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 204: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm1, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 205: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm1, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 206: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm1, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 207: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm1, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 208: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm2, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 209: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm2, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 212: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm2, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 213: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm2, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 214: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm2, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 215: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm2, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 224: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm4, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 225: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm4, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 226: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm4, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 229: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm4, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 230: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm4, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 231: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm4, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 232: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm5, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 233: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm5, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 234: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm5, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 236: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm5, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 238: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm5, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 239: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm5, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 240: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm6, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 241: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm6, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 242: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm6, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 244: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm6, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 245: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm6, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 247: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm6, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 248: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm7, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 249: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm7, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 250: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm7, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 252: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm7, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 253: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm7, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 254: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm3, tmm7, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 257: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm0, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 258: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm0, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 259: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm0, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 261: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm0, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 262: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm0, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 263: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm0, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 264: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm1, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 266: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm1, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 267: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm1, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 269: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm1, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 270: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm1, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 271: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm1, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 272: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm2, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 273: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm2, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 275: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm2, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 277: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm2, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 278: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm2, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 279: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm2, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 280: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm3, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 281: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm3, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 282: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm3, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 285: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm3, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 286: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm3, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 287: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm3, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 296: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm5, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 297: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm5, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 298: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm5, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 299: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm5, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 302: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm5, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 303: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm5, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 304: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm6, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 305: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm6, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 306: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm6, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 307: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm6, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 309: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm6, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 311: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm6, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 312: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm7, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 313: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm7, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 314: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm7, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 315: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm7, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 317: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm7, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 318: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm4, tmm7, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 321: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm0, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 322: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm0, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 323: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm0, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 324: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm0, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 326: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm0, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 327: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm0, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 328: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm1, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 330: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm1, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 331: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm1, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 332: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm1, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 334: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm1, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 335: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm1, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 336: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm2, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 337: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm2, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 339: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm2, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 340: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm2, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 342: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm2, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 343: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm2, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 344: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm3, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 345: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm3, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 346: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm3, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 348: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm3, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 350: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm3, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 351: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm3, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 352: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm4, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 353: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm4, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 354: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm4, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 355: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm4, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 358: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm4, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 359: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm4, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 368: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm6, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 369: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm6, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 370: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm6, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 371: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm6, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 372: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm6, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 375: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm6, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 376: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm7, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 377: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm7, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 378: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm7, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 379: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm7, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 380: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm7, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 382: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm5, tmm7, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 385: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm0, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 386: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm0, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 387: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm0, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 388: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm0, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 389: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm0, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 391: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm0, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 392: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm1, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 394: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm1, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 395: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm1, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 396: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm1, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 397: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm1, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 399: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm1, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 400: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm2, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 401: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm2, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 403: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm2, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 404: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm2, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 405: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm2, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 407: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm2, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 408: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm3, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 409: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm3, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 410: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm3, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 412: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm3, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 413: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm3, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 415: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm3, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 416: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm4, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 417: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm4, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 418: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm4, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 419: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm4, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 421: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm4, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 423: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm4, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 424: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm5, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 425: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm5, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 426: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm5, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 427: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm5, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 428: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm5, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 431: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm5, tmm7\n.att_syntax prefix" ::: "memory"); break;
    case 440: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm7, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 441: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm7, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 442: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm7, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 443: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm7, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 444: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm7, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 445: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm6, tmm7, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 449: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm0, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 450: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm0, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 451: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm0, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 452: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm0, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 453: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm0, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 454: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm0, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 456: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm1, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 458: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm1, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 459: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm1, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 460: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm1, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 461: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm1, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 462: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm1, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 464: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm2, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 465: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm2, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 467: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm2, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 468: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm2, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 469: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm2, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 470: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm2, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 472: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm3, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 473: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm3, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 474: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm3, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 476: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm3, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 477: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm3, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 478: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm3, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 480: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm4, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 481: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm4, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 482: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm4, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 483: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm4, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 485: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm4, tmm5\n.att_syntax prefix" ::: "memory"); break;
    case 486: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm4, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 488: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm5, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 489: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm5, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 490: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm5, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 491: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm5, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 492: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm5, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 494: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm5, tmm6\n.att_syntax prefix" ::: "memory"); break;
    case 496: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm6, tmm0\n.att_syntax prefix" ::: "memory"); break;
    case 497: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm6, tmm1\n.att_syntax prefix" ::: "memory"); break;
    case 498: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm6, tmm2\n.att_syntax prefix" ::: "memory"); break;
    case 499: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm6, tmm3\n.att_syntax prefix" ::: "memory"); break;
    case 500: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm6, tmm4\n.att_syntax prefix" ::: "memory"); break;
    case 501: __asm__ volatile(".intel_syntax noprefix\ntdpbuud tmm7, tmm6, tmm5\n.att_syntax prefix" ::: "memory"); break;
    default: break;
  }
  return XV_UNIT;
}


|xc}
