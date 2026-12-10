// Local experiment only: detect controller activity through GameInput in the background.
// This file intentionally uses a hand-written minimal vtable and dynamic loading so it stays
// independent of the Windows SDK GameInput headers.

#include "gameinput.h"

#include <cmath>
#include <cstdarg>
#include <cstdint>
#include <cstdio>
#include <cstring>

namespace {

constexpr uint32_t GI_KIND_CONTROLLER = 0x0000000E;
constexpr uint32_t GI_ENABLE_BACKGROUND_INPUT = 0x00000040;

struct UnknownLikeVtbl {
    HRESULT(WINAPI* QueryInterface)(void*, const void*, void**);
    ULONG(WINAPI* AddRef)(void*);
    ULONG(WINAPI* Release)(void*);
};
struct UnknownLike { UnknownLikeVtbl* vtbl; };

struct GameInputVtbl {
    HRESULT(WINAPI* QueryInterface)(void*, const void*, void**);
    ULONG(WINAPI* AddRef)(void*);
    ULONG(WINAPI* Release)(void*);
    uint64_t(WINAPI* GetCurrentTimestamp)(void*);
    HRESULT(WINAPI* GetCurrentReading)(void*, uint32_t, void*, void**);
    HRESULT(WINAPI* GetNextReading)(void*, void*, uint32_t, void*, void**);
    HRESULT(WINAPI* GetPreviousReading)(void*, void*, uint32_t, void*, void**);
    HRESULT(WINAPI* GetTemporalReading)(void*, uint64_t, void*, void**);
    HRESULT(WINAPI* RegisterReadingCallback)(void*, void*, uint32_t, float, void*, void*, uint64_t*);
    HRESULT(WINAPI* RegisterDeviceCallback)(void*, void*, uint32_t, uint32_t, uint32_t, void*, void*, uint64_t*);
    HRESULT(WINAPI* RegisterSystemButtonCallback)(void*, void*, uint32_t, void*, void*, uint64_t*);
    HRESULT(WINAPI* RegisterKeyboardLayoutCallback)(void*, void*, void*, void*, uint64_t*);
    void(WINAPI* StopCallback)(void*, uint64_t);
    bool(WINAPI* UnregisterCallback)(void*, uint64_t, uint64_t);
    HRESULT(WINAPI* CreateDispatcher)(void*, void**);
    HRESULT(WINAPI* CreateAggregateDevice)(void*, uint32_t, void**);
    HRESULT(WINAPI* FindDeviceFromId)(void*, const void*, void**);
    HRESULT(WINAPI* FindDeviceFromObject)(void*, void*, void**);
    HRESULT(WINAPI* FindDeviceFromPlatformHandle)(void*, void*, void**);
    HRESULT(WINAPI* FindDeviceFromPlatformString)(void*, const wchar_t*, void**);
    HRESULT(WINAPI* EnableOemDeviceSupport)(void*, uint16_t, uint16_t, uint8_t, uint8_t);
    void(WINAPI* SetFocusPolicy)(void*, uint32_t);
};
struct GameInput { GameInputVtbl* vtbl; };

struct GameInputReadingVtbl {
    HRESULT(WINAPI* QueryInterface)(void*, const void*, void**);
    ULONG(WINAPI* AddRef)(void*);
    ULONG(WINAPI* Release)(void*);
    uint32_t(WINAPI* GetInputKind)(void*);
    uint64_t(WINAPI* GetSequenceNumber)(void*, uint32_t);
    uint64_t(WINAPI* GetTimestamp)(void*);
    void(WINAPI* GetDevice)(void*, void**);
    bool(WINAPI* GetRawReport)(void*, void**);
    uint32_t(WINAPI* GetControllerAxisCount)(void*);
    uint32_t(WINAPI* GetControllerAxisState)(void*, uint32_t, float*);
    uint32_t(WINAPI* GetControllerButtonCount)(void*);
    uint32_t(WINAPI* GetControllerButtonState)(void*, uint32_t, bool*);
    uint32_t(WINAPI* GetControllerSwitchCount)(void*);
    uint32_t(WINAPI* GetControllerSwitchState)(void*, uint32_t, int32_t*);
};
struct GameInputReading { GameInputReadingVtbl* vtbl; };

using GameInputCreateFn = HRESULT(WINAPI*)(GameInput**);

struct GameInputApi {
    bool tried = false;
    GameInputCreateFn create = nullptr;
    GameInput* input = nullptr;
};

void Dbg(const char* fmt, ...) {
    char enabled[8] = {};
    if (!GetEnvironmentVariableA("BATTERYHUB_GAMEINPUT_DEBUG", enabled, sizeof(enabled))) return;

    char dir[MAX_PATH] = {};
    if (!GetTempPathA(MAX_PATH, dir)) return;
    char path[MAX_PATH] = {};
    snprintf(path, sizeof(path), "%swirelessbattery-gameinput.log", dir);

    FILE* f = fopen(path, "a");
    if (!f) return;
    va_list ap;
    va_start(ap, fmt);
    vfprintf(f, fmt, ap);
    va_end(ap);
    fputc('\n', f);
    fclose(f);
}

GameInputApi& Api() {
    static GameInputApi api;
    if (api.tried) return api;
    api.tried = true;

    HMODULE dll = LoadLibraryExW(L"gameinput.dll", nullptr, LOAD_LIBRARY_SEARCH_SYSTEM32);
    if (!dll) {
        Dbg("create: LoadLibrary failed, err=%lu", GetLastError());
        return api;
    }
    api.create = reinterpret_cast<GameInputCreateFn>(GetProcAddress(dll, "GameInputCreate"));
    if (!api.create) {
        Dbg("create: GameInputCreate missing, err=%lu", GetLastError());
        return api;
    }

    HRESULT hr = api.create(&api.input);
    Dbg("create: hr=0x%08lx input=%p", (unsigned long)hr, (void*)api.input);
    if (FAILED(hr) || !api.input) {
        api.input = nullptr;
        return api;
    }

    // GameInput v3: 0x40 is GameInputEnableBackgroundInput. Later runtimes replace
    // SetFocusPolicy with EnableBackgroundInput; for this local test v3 style is enough.
    if (api.input->vtbl->SetFocusPolicy) {
        api.input->vtbl->SetFocusPolicy(api.input, GI_ENABLE_BACKGROUND_INPUT);
        Dbg("focus: SetFocusPolicy(0x40)");
    }
    return api;
}

struct State {
    void* dev = nullptr;
    uint32_t axes = 0, buttons = 0, switches = 0;
    float axis[32] = {};
    bool button[64] = {};
    int32_t sw[16] = {};
    bool valid = false;
};

State g_prev;

void ReleaseDevice(void* dev) {
    if (!dev) return;
    auto* u = reinterpret_cast<UnknownLike*>(dev);
    if (u->vtbl && u->vtbl->Release) u->vtbl->Release(dev);
}

bool Changed(const State& a, const State& b) {
    if (!b.valid) return true;
    if (a.dev != b.dev || a.axes != b.axes || a.buttons != b.buttons || a.switches != b.switches) return true;
    if (std::memcmp(a.button, b.button, (size_t)a.buttons) != 0) return true;
    if (std::memcmp(a.sw, b.sw, (size_t)a.switches * sizeof(a.sw[0])) != 0) return true;
    for (uint32_t i = 0; i < a.axes; ++i) {
        const double d = a.axis[i] - b.axis[i];
        if (d > 0.05 || d < -0.05) return true;
    }
    return false;
}

}  // namespace

DWORD LastGameInputActivityTick() {
    static DWORD last = 0;
    GameInputApi& api = Api();
    if (!api.input) return last;

    void* rawReading = nullptr;
    const HRESULT hr = api.input->vtbl->GetCurrentReading(api.input, GI_KIND_CONTROLLER, nullptr, &rawReading);
    if (FAILED(hr) || !rawReading) {
        Dbg("read: hr=0x%08lx", (unsigned long)hr);
        return last;
    }

    auto* reading = reinterpret_cast<GameInputReading*>(rawReading);
    State cur;
    reading->vtbl->GetDevice(reading, &cur.dev);
    if (cur.dev) {
        auto* u = reinterpret_cast<UnknownLike*>(cur.dev);
        if (u->vtbl && u->vtbl->AddRef) u->vtbl->AddRef(cur.dev);
    }

    cur.axes = reading->vtbl->GetControllerAxisCount(reading);
    if (cur.axes > 32) cur.axes = 32;
    if (cur.axes) reading->vtbl->GetControllerAxisState(reading, cur.axes, cur.axis);

    cur.buttons = reading->vtbl->GetControllerButtonCount(reading);
    if (cur.buttons > 64) cur.buttons = 64;
    if (cur.buttons) reading->vtbl->GetControllerButtonState(reading, cur.buttons, cur.button);

    cur.switches = reading->vtbl->GetControllerSwitchCount(reading);
    if (cur.switches > 16) cur.switches = 16;
    if (cur.switches) reading->vtbl->GetControllerSwitchState(reading, cur.switches, cur.sw);

    cur.valid = true;
    const bool changed = g_prev.valid && Changed(cur, g_prev);
    if (changed) last = GetTickCount();

    Dbg("read: kind=0x%04x dev=%p ts=%llu seq=%llu axes=%u buttons=%u switches=%u changed=%d",
        reading->vtbl->GetInputKind(reading), cur.dev,
        (unsigned long long)reading->vtbl->GetTimestamp(reading),
        (unsigned long long)reading->vtbl->GetSequenceNumber(reading, GI_KIND_CONTROLLER),
        cur.axes, cur.buttons, cur.switches, changed ? 1 : 0);

    ReleaseDevice(g_prev.dev);
    g_prev = cur;
    reading->vtbl->Release(reading);
    return last;
}
