/* Z4DD for the Steam Zero/ZX Legacy Collection without Cheat Engine: Lua 5.3 inside the game, with the few Cheat Engine
   commands z4dd.lua uses (ce.lua). Works as dinput8.dll (the game loads it; the one function it needs is passed on to
   Windows) or renamed to Z4DD.asi with an ASI loader. Built by tools/build_dll.py. */
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <mmsystem.h>
#include <string.h>
#include "lua.h"
#include "lauxlib.h"
#include "lualib.h"
#include "ce_lua.h"                                               /* dll/ce.lua as bytes, made by tools/build_dll.py */

/* ---- memory: through the system, so a wrong address gives nil and never a crash (as in Cheat Engine) ---- */
static int get(UINT_PTR a, void *to, size_t n) { SIZE_T r = 0; return ReadProcessMemory(GetCurrentProcess(), (void *)a, to, n, &r) && r == n; }
static int put(UINT_PTR a, const void *from, size_t n) { SIZE_T r = 0; return WriteProcessMemory(GetCurrentProcess(), (void *)a, from, n, &r) && r == n; }
#define ADDR(L) ((UINT_PTR)luaL_checkinteger(L, 1))
#define MOST 0x100000

static int l_readInteger(lua_State *L) { unsigned v; if (get(ADDR(L), &v, sizeof v)) lua_pushinteger(L, v); else lua_pushnil(L); return 1; }
static int l_readBytes(lua_State *L) {                            /* address, count, as a table */
  lua_Integer n = luaL_optinteger(L, 2, 1); int table = lua_toboolean(L, 3);
  luaL_argcheck(L, n >= 1 && n <= (table ? MOST : 200), 2, "count");
  unsigned char few[256], *b = n <= (lua_Integer)sizeof few ? few : lua_newuserdata(L, (size_t)n);
  if (!get(ADDR(L), b, (size_t)n)) { lua_pushnil(L); return 1; }
  if (!table) { luaL_checkstack(L, (int)n, "readBytes"); for (int i = 0; i < n; i++) lua_pushinteger(L, b[i]); return (int)n; }
  lua_createtable(L, (int)n, 0);
  for (int i = 0; i < n; i++) { lua_pushinteger(L, b[i]); lua_rawseti(L, -2, i + 1); }
  return 1;
}
static int l_writeBytes(lua_State *L) {                           /* address, table of bytes or byte, byte, ...: always in one write */
  int table = lua_istable(L, 2); lua_Integer n = table ? (lua_Integer)lua_rawlen(L, 2) : lua_gettop(L) - 1;
  if (n == 0) return 0;
  luaL_argcheck(L, n > 0 && n <= MOST, 2, "count");
  unsigned char few[256], *b = n <= (lua_Integer)sizeof few ? few : lua_newuserdata(L, (size_t)n);
  for (int i = 0; i < n; i++) {
    if (table) { lua_rawgeti(L, 2, i + 1); b[i] = (unsigned char)luaL_checkinteger(L, -1); lua_pop(L, 1); }
    else b[i] = (unsigned char)luaL_checkinteger(L, i + 2);
  }
  lua_pushboolean(L, put(ADDR(L), b, (size_t)n)); return 1;
}

/* ---- time, keys, sound ---- */
static int l_ms(lua_State *L) {                                   /* milliseconds, with fractions */
  LARGE_INTEGER f, c; QueryPerformanceFrequency(&f); QueryPerformanceCounter(&c);
  lua_pushnumber(L, (double)c.QuadPart * 1000.0 / (double)f.QuadPart); return 1;
}
static int l_sleep(lua_State *L) { Sleep((DWORD)luaL_checkinteger(L, 1)); return 0; }
static int l_key_down(lua_State *L) { lua_pushboolean(L, GetAsyncKeyState((int)luaL_checkinteger(L, 1)) & 0x8000); return 1; }
static int l_in_front(lua_State *L) { DWORD p = 0; GetWindowThreadProcessId(GetForegroundWindow(), &p); lua_pushboolean(L, p == GetCurrentProcessId()); return 1; }
static DWORD WINAPI beeps(void *on) { if (on) Beep(880, 120); else { Beep(440, 90); Sleep(60); Beep(440, 90); } return 0; }
static int l_beep(lua_State *L) { HANDLE h = CreateThread(NULL, 0, beeps, (void *)(UINT_PTR)lua_toboolean(L, 1), 0, NULL); if (h) CloseHandle(h); return 0; }

#define F(n) { #n, l_##n }
static const luaL_Reg api[] = { F(readInteger), F(readBytes), F(writeBytes), F(ms), F(sleep), F(key_down), F(in_front), F(beep), { NULL, NULL } };

static HMODULE self;
static DWORD WINAPI run(void *unused) {
  char path[MAX_PATH], name[64]; (void)unused;
  wsprintfA(name, "Z4DD_DLL_%lu", GetCurrentProcessId());         /* both as dinput8.dll and as .asi: only the first one runs */
  if (!CreateMutexA(NULL, FALSE, name) || GetLastError() == ERROR_ALREADY_EXISTS) return 0;
  DWORD n = GetModuleFileNameA(self, path, MAX_PATH); char *cut = n && n < MAX_PATH ? strrchr(path, '\\') : NULL;
  if (!cut) return 0;
  cut[1] = 0;
  lua_State *L = luaL_newstate(); if (!L) return 0;
  timeBeginPeriod(1);
  SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_HIGHEST); /* as the table's thread: it must see every frame */
  luaL_openlibs(L);
  luaL_newlib(L, api); lua_pushstring(L, path); lua_setfield(L, -2, "folder"); lua_setglobal(L, "Z4DD_DLL");
  if (luaL_loadbufferx(L, (const char *)ce_lua, sizeof ce_lua, "@ce.lua", "t") || lua_pcall(L, 0, 0, 0)) OutputDebugStringA(lua_tostring(L, -1));
  lua_close(L); timeEndPeriod(1);
  return 0;
}
typedef HRESULT (WINAPI *create_fn)(HINSTANCE, DWORD, const void *, void **, void *);
__declspec(dllexport) HRESULT WINAPI DirectInput8Create(HINSTANCE a, DWORD b, const void *c, void **d, void *e) {
  static create_fn real;
  if (!real) {
    char p[MAX_PATH]; UINT n = GetSystemDirectoryA(p, MAX_PATH - 16);
    if (n && n < MAX_PATH - 16) { strcpy(p + n, "\\dinput8.dll"); HMODULE h = LoadLibraryA(p); if (h) real = (create_fn)(void *)GetProcAddress(h, "DirectInput8Create"); }
  }
  return real ? real(a, b, c, d, e) : E_FAIL;
}
BOOL WINAPI DllMain(HINSTANCE h, DWORD why, LPVOID unused) {
  (void)unused;
  if (why == DLL_PROCESS_ATTACH) {
    HMODULE pin; self = h; DisableThreadLibraryCalls(h);
    GetModuleHandleExA(GET_MODULE_HANDLE_EX_FLAG_PIN | GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS, (const char *)h, &pin);
    HANDLE t = CreateThread(NULL, 0, run, NULL, 0, NULL); if (t) CloseHandle(t);
  }
  return TRUE;
}
