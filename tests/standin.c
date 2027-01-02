/* Stand-in for the Steam game: a memory picture of the running program at its real address, a 60 Hz game clock and the real DLL.
   standin.exe DLL IMAGE CASE [SPRITES]   (CASE: normal | late | version | menu | traits). No window and no real keys: the DLL's questions are answered here.
   IMAGE: 0x140000000 to 0x142B00000 of the running game, Zero in a stage; it belongs to the game and is not in this repo. */
#include <windows.h>
#include <mmsystem.h>
#include <stdio.h>
#include <string.h>
#define BASE ((BYTE *)0x140000000)
#define SIZE 0x2B00000
#define ZERO (BASE + 0x2541100)
#define IGT (*(volatile DWORD *)(BASE + 0x252166C))
static volatile int keys, front = 1, beep_on, beep_off, running = 1;
static volatile BYTE *weapon = ZERO + 0x134, *typec = ZERO + 0x154;
static SHORT WINAPI my_key(int k) { return keys && (k == 0x11 || k == '0') ? (SHORT)0x8000 : 0; }
static DWORD WINAPI my_thread(HWND w, DWORD *p) { (void)w; *p = front ? GetCurrentProcessId() : 4; return 1; }
static BOOL WINAPI my_beep(DWORD f, DWORD ms) { (void)ms; if (f > 600) beep_on++; else beep_off++; return TRUE; }
static DWORD WINAPI clock60(void *u) {
  LARGE_INTEGER f, t, n; (void)u; QueryPerformanceFrequency(&f); QueryPerformanceCounter(&t); SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_HIGHEST);
  for (;;) { t.QuadPart += f.QuadPart / 60; do { Sleep(1); QueryPerformanceCounter(&n); } while (n.QuadPart < t.QuadPart); if (running) IGT++; }
  return 0;
}
static void swap(HMODULE m, const char *name, void *to) {
  BYTE *b = (BYTE *)m; IMAGE_NT_HEADERS *nt = (IMAGE_NT_HEADERS *)(b + ((IMAGE_DOS_HEADER *)b)->e_lfanew); DWORD old;
  IMAGE_IMPORT_DESCRIPTOR *d = (IMAGE_IMPORT_DESCRIPTOR *)(b + nt->OptionalHeader.DataDirectory[1].VirtualAddress);
  for (; d->Name; d++) for (int i = 0; ((ULONGLONG *)(b + d->OriginalFirstThunk))[i]; i++) {
    ULONGLONG n = ((ULONGLONG *)(b + d->OriginalFirstThunk))[i]; void **f = (void **)(b + d->FirstThunk) + i;
    if (!(n >> 63) && !strcmp((char *)b + n + 2, name)) { VirtualProtect(f, 8, PAGE_READWRITE, &old); *f = to; return; }
  }
  printf("not imported: %s\n", name);
}
static int differ(const BYTE *image, int show) {          /* changed places, without the clock */
  int n = 0; DWORD last = 0;
  for (DWORD i = 0; i < SIZE; i++) if (BASE[i] != image[i] && (i < 0x252166C || i > 0x252166F)) { if (show && (!last || i > last + 16)) printf("      changed from %09llX on\n", (ULONGLONG)BASE + i); last = i; n++; }
  return n;
}
static int bad; static void check(const char *what, int ok) { printf("%s %s\n", ok ? "ok   " : "FAIL ", what); bad += !ok; }
static void press(void) { keys = 1; Sleep(80); keys = 0; Sleep(500); }
static int stolen(void) { return weapon[0] >= 3 && weapon[0] <= 7 && weapon[0] == weapon[1]; }
int main(int argc, char **argv) {
  if (argc < 4) return 2;
  setvbuf(stdout, NULL, _IONBF, 0); timeBeginPeriod(1);
  const char *c = argv[3]; DWORD got; BYTE *image = VirtualAlloc(NULL, SIZE, MEM_COMMIT, PAGE_READWRITE);
  HANDLE f = CreateFileA(argv[2], GENERIC_READ, FILE_SHARE_READ, NULL, OPEN_EXISTING, 0, NULL);
  if (!ReadFile(f, image, SIZE, &got, NULL) || got != SIZE || VirtualAlloc(BASE, SIZE, MEM_COMMIT | MEM_RESERVE, PAGE_READWRITE) != BASE) { puts("no image"); return 2; }
  if (argc > 4) {                                         /* SPRITES: 0xF24000 bytes from 0x141B96000 and 0x8000000 from 0x7220000, with a shield in use */
    f = CreateFileA(argv[4], GENERIC_READ, FILE_SHARE_READ, NULL, OPEN_EXISTING, 0, NULL);
    BYTE *heap = VirtualAlloc((void *)0x7220000, 0x8000000, MEM_COMMIT | MEM_RESERVE, PAGE_READWRITE);
    if (heap != (BYTE *)0x7220000 || !ReadFile(f, image + 0x1B96000, 0xF24000, &got, NULL) || got != 0xF24000 || !ReadFile(f, heap, 0x8000000, &got, NULL) || got != 0x8000000) { puts("no sprites"); return 2; }
  }
  BYTE *owner = VirtualAlloc(NULL, 0x1000, MEM_COMMIT, PAGE_READWRITE); *(BYTE **)(owner + 0x50) = VirtualAlloc(NULL, 0x800000, MEM_COMMIT, PAGE_READWRITE);
  *(BYTE **)(image + 0x2A00A40) = owner;                  /* the pictures on the screen: empty */
  image[0x2541119] = 0; image[0x254111A] = 0; image[0x2541218] = 16; image[0x2541234] = image[0x2541235] = 1; image[0x2541237] = 0;   /* Zero lives, walks, has his saber */
  if (!strcmp(c, "version")) image[0x178] ^= 1;
  if (!strcmp(c, "menu")) image[0x2541460 + 0x10] = 9;    /* another game of the collection uses this memory */
  if (strcmp(c, "late")) memcpy(BASE, image, SIZE);
  CreateThread(NULL, 0, clock60, NULL, 0, NULL);
  HMODULE m = LoadLibraryA(argv[1]); if (!m) { printf("DLL not loaded: %lu\n", GetLastError()); return 1; }
  swap(m, "GetAsyncKeyState", my_key); swap(m, "GetWindowThreadProcessId", my_thread); swap(m, "Beep", my_beep);
  typedef HRESULT (WINAPI *create)(HINSTANCE, DWORD, const void *, void **, void *); create di = (create)(void *)GetProcAddress(m, "DirectInput8Create");
  static const GUID id = { 0xBF798031, 0x483A, 0x4DA2, { 0xAA, 0x99, 0x5D, 0x64, 0xED, 0x36, 0x97, 0x00 } }; void *o = NULL;
  check("DirectInput8Create is passed on to Windows", di && di((HINSTANCE)GetModuleHandleA("kernel32.dll"), 0x800, &id, &o, NULL) == 0 && o);
  Sleep(1500);
  if (!strcmp(c, "version") || !strcmp(c, "menu")) { Sleep(4000); check("another version / another game: nothing is written", !differ(image, 1)); press(); press(); check("also after off and on", !differ(image, 1)); return bad; }
  if (!strcmp(c, "late")) { IGT = 0; int n = 0; for (DWORD i = 0; i < SIZE; i++) n += BASE[i] && (i < 0x252166C || i > 0x252166F); check("nothing is written before the game is there", !n); memcpy(BASE, image, SIZE); Sleep(2000); }
  if (!strcmp(c, "traits")) {                             /* a new pair with traits every second, and the switch used in between */
    int rolls = 0; DWORD w = 0, from = IGT; while (IGT - from < 2400) { if (*(DWORD *)weapon != w) { w = *(DWORD *)weapon; rolls++; } if ((IGT - from) % 90 == 0) { *typec ^= 1; Sleep(20); } Sleep(5); }
    printf("      %d weapon changes\n", rolls); check("40 seconds of random pairs with traits", rolls > 40 && stolen()); press(); check("off", beep_off == 2); return bad;
  }
  printf("      weapon %02X%02X, before %02X%02X\n", weapon[0], weapon[3], image[0x2541234], image[0x2541237]);
  check("on by itself: a stolen weapon, full ammo, attack type C", stolen() && ZERO[0x15A] == 0xFF && ZERO[0x153] == 2);
  BYTE one[4]; memcpy(one, (void *)weapon, 4); *typec ^= 1; Sleep(500);
  check("switching changes to the other weapon, of another type", stolen() && weapon[0] != one[0]); *typec ^= 1; Sleep(500);
  check("and back", !memcmp(one, (void *)weapon, 4));
  weapon[0] = 1; Sleep(900); check("a lost weapon comes back", !memcmp(one, (void *)weapon, 4));
  ZERO[0x15A] = 3; Sleep(200); check("ammo stays full", ZERO[0x15A] == 0xFF);
  differ(image, 1);
  front = 0; press(); check("keys for another window do not count", !beep_off); front = 1;
  press(); check("hotkey: off", beep_off == 2); ZERO[0x15A] = 3; weapon[0] = 1; Sleep(1500); check("off: nothing is written any more", ZERO[0x15A] == 3 && weapon[0] == 1);
  press(); Sleep(500); check("on again", beep_on == 2 && stolen() && ZERO[0x15A] == 0xFF);
  int rolls = 0; DWORD w = *(DWORD *)weapon, from = IGT; while (IGT - from < 1500) { if (*(DWORD *)weapon != w) { w = *(DWORD *)weapon; rolls++; printf("      new weapon %02X%02X after %lu frames\n", weapon[0], weapon[3], IGT - from); } Sleep(5); }
  check("new weapons every 10 seconds of play (setting of this test)", rolls == 2);
  running = 0; w = *(DWORD *)weapon; int same = 1; for (int i = 0; i < 110; i++) { Sleep(100); same &= *(DWORD *)weapon == w; } check("clock stands still (pause): no new weapon in 11 seconds", same); running = 1;
  Sleep(1200); return bad;
}
