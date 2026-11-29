#include <new>
#include <stddef.h>

extern "C" {
void* __cdecl malloc(size_t size);
void __cdecl free(void* ptr);
void* __cdecl _aligned_malloc(size_t size, size_t alignment);
void __cdecl _aligned_free(void* ptr);
double __cdecl strtod(const char* nptr, char** endptr);
[[noreturn]] void __cdecl abort(void);

typedef struct { void* Ptr; } SHIM_SRWLOCK;
typedef struct { void* Ptr; } SHIM_CONDITION_VARIABLE;

void __stdcall AcquireSRWLockExclusive(SHIM_SRWLOCK* lock);
void __stdcall ReleaseSRWLockExclusive(SHIM_SRWLOCK* lock);
int __stdcall SleepConditionVariableSRW(
    SHIM_CONDITION_VARIABLE* cond,
    SHIM_SRWLOCK* lock,
    unsigned long timeout_ms,
    unsigned long flags
);
void __stdcall WakeAllConditionVariable(SHIM_CONDITION_VARIABLE* cond);
}

extern "C" int _fltused = 0x9875;

extern "C" unsigned __int64 __security_cookie = 0x2B992DDFA232ULL;
extern "C" void __cdecl __security_check_cookie(unsigned __int64 cookie) {
    if (cookie != __security_cookie) {
        abort();
    }
}

static SHIM_SRWLOCK g_init_lock = { nullptr };
static SHIM_CONDITION_VARIABLE g_init_cv = { nullptr };

extern "C" __int32 _Init_thread_epoch = -2147483647 - 1;

extern "C" void __cdecl _Init_thread_header(volatile __int32* pOnce) {
    AcquireSRWLockExclusive(&g_init_lock);
    while (true) {
        __int32 val = *pOnce;
        if (val == -1) {
            SleepConditionVariableSRW(&g_init_cv, &g_init_lock, 0xFFFFFFFFu, 0);
            continue;
        }
        if (val == 0) {
            *pOnce = -1;
        }
        break;
    }
    ReleaseSRWLockExclusive(&g_init_lock);
}

extern "C" void __cdecl _Init_thread_footer(volatile __int32* pOnce) {
    AcquireSRWLockExclusive(&g_init_lock);
    *pOnce = _Init_thread_epoch;
    ReleaseSRWLockExclusive(&g_init_lock);
    WakeAllConditionVariable(&g_init_cv);
}

extern "C" void __cdecl _Init_thread_abort(volatile __int32* pOnce) {
    AcquireSRWLockExclusive(&g_init_lock);
    *pOnce = 0;
    ReleaseSRWLockExclusive(&g_init_lock);
    WakeAllConditionVariable(&g_init_cv);
}

extern "C" bool __tls_guard = false;
extern "C" void __cdecl __dyn_tls_on_demand_init(void) {}

extern "C" [[noreturn]] void __cdecl __std_terminate(void) {
    abort();
}

extern "C" int __cdecl __uncaught_exceptions(void) {
    return 0;
}

extern "C" int __cdecl _CrtSetReportMode(int, int) {
    return 0;
}

extern "C" void* __cdecl _CrtSetReportFile(int, void*) {
    return nullptr;
}

extern "C" double __cdecl _strtold_l(const char* nptr, char** endptr, void*) {
    return strtod(nptr, endptr);
}

struct __type_info_node {
    void* _MemPtr;
    __type_info_node* _Next;
};
__type_info_node __type_info_root_node = { nullptr, nullptr };

struct __std_type_info_data {
    const char* _UndecoratedName;
    char _DecoratedName[1];
};

class type_info {
public:
    virtual ~type_info() noexcept;
private:
    mutable __std_type_info_data _Data;
};

type_info::~type_info() noexcept {}

static void* shim_alloc(size_t size) {
    void* p = malloc(size ? size : 1);
    if (!p) abort();
    return p;
}

static void* shim_aligned_alloc(size_t size, size_t alignment) {
    if (alignment < sizeof(void*)) alignment = sizeof(void*);
    void* p = _aligned_malloc(size ? size : 1, alignment);
    if (!p) abort();
    return p;
}

void* __cdecl operator new(size_t size) {
    return shim_alloc(size);
}

void* __cdecl operator new[](size_t size) {
    return shim_alloc(size);
}

void* __cdecl operator new(size_t size, const std::nothrow_t&) noexcept {
    return malloc(size ? size : 1);
}

void* __cdecl operator new[](size_t size, const std::nothrow_t&) noexcept {
    return malloc(size ? size : 1);
}

void* __cdecl operator new(size_t size, std::align_val_t alignment) {
    return shim_aligned_alloc(size, static_cast<size_t>(alignment));
}

void* __cdecl operator new[](size_t size, std::align_val_t alignment) {
    return shim_aligned_alloc(size, static_cast<size_t>(alignment));
}

void* __cdecl operator new(size_t size, std::align_val_t alignment, const std::nothrow_t&) noexcept {
    size_t a = static_cast<size_t>(alignment);
    if (a < sizeof(void*)) a = sizeof(void*);
    return _aligned_malloc(size ? size : 1, a);
}

void* __cdecl operator new[](size_t size, std::align_val_t alignment, const std::nothrow_t&) noexcept {
    size_t a = static_cast<size_t>(alignment);
    if (a < sizeof(void*)) a = sizeof(void*);
    return _aligned_malloc(size ? size : 1, a);
}

void __cdecl operator delete(void* ptr) noexcept {
    free(ptr);
}

void __cdecl operator delete(void* ptr, size_t) noexcept {
    free(ptr);
}

void __cdecl operator delete[](void* ptr) noexcept {
    free(ptr);
}

void __cdecl operator delete[](void* ptr, size_t) noexcept {
    free(ptr);
}

void __cdecl operator delete(void* ptr, std::align_val_t) noexcept {
    _aligned_free(ptr);
}

void __cdecl operator delete(void* ptr, size_t, std::align_val_t) noexcept {
    _aligned_free(ptr);
}

void __cdecl operator delete[](void* ptr, std::align_val_t) noexcept {
    _aligned_free(ptr);
}

void __cdecl operator delete[](void* ptr, size_t, std::align_val_t) noexcept {
    _aligned_free(ptr);
}
