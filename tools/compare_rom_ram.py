"""Compare the RAM addresses two GBA ROMs use (32-bit constants in the ROM).

Usage: python tools/compare_rom_ram.py A.zip B.zip
If both ROMs hold the same RAM constants about equally often, they share the memory map.
Addresses reached as base + offset show 0 counts; their nearest base is printed instead.
"""
import sys, zipfile, struct, collections
def rom(p):
    z = zipfile.ZipFile(p); n = [x for x in z.namelist() if x.lower().endswith('.gba')][0]
    return z.read(n)
J = rom(sys.argv[1]); U = rom(sys.argv[2])
print("sizes", len(J), len(U), J[0xAC:0xB0], U[0xAC:0xB0])
def lits(b):
    c = collections.Counter()
    for i in range(0, len(b) - 3, 4):
        v = struct.unpack_from('<I', b, i)[0]
        if 0x02000000 <= v < 0x02040000 or 0x03000000 <= v < 0x03008000: c[v] += 1
    return c
cj, cu = lits(J), lits(U)
keys = set(cj) | set(cu)
same = sum(1 for k in keys if cj[k] == cu[k])
print("distinct RAM literals J", len(cj), "US", len(cu), "union", len(keys))
print("identical count", same, "only J", sum(1 for k in keys if cu[k]==0), "only US", sum(1 for k in keys if cj[k]==0))
diff = sorted((k for k in keys if cj[k] != cu[k]), key=lambda k: -abs(cj[k]-cu[k]))
print("biggest count differences:")
for k in diff[:15]: print(f"  {k:08X} J{cj[k]:4d} US{cu[k]:4d}")
mine = [0x02035918,0x0202F610,0x0203660D,0x0202E910,0x020366C0,0x020366C3,0x020366DF,0x020366E0,0x020366E6,0x020366A4,0x0203A4D4,0x0203A4E4,0x02036660,0x0203A4A0]
print("script addresses (literal count J/US; 0 = reached via a base + offset):")
for a in mine: print(f"  {a:08X} {cj[a]}/{cu[a]}")
# nearest literal at or below each address = likely struct base
for a in mine:
    bj = max((k for k in cj if k <= a and a-k < 0x400), default=None)
    bu = max((k for k in cu if k <= a and a-k < 0x400), default=None)
    print(f"  base for {a:08X}: J {bj and hex(bj)} US {bu and hex(bu)}")
