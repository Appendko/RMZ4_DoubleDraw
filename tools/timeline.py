"""Record a timeline of game-state bytes while the game runs (BizHawk or mGBA bridge).

Each line is printed when any watched value (other than the timers) changes.
    from timeline import Timeline
    t = Timeline(bridge); t.run(frames=600, step=2)
"""
import struct

FIELDS = [
    # name, address, length
    ("gmode", 0x0202F610, 4),      # GameState mode[4] (candidate)
    ("gF614", 0x0202F614, 2),
    ("stage", 0x0202E910, 1),
    ("E914", 0x0202E914, 1),
    ("zmode", 0x0203660C, 4),      # Zero entity mode[4]
    ("zFC", 0x020366FC, 5),        # 0x020366FC..0x02036700 (incl. "ready0")
    ("ready12", 0x02036701, 2),
    ("hp", 0x020366A4, 1),
    ("inv", 0x02036694, 1),
    ("wep", 0x020366C0, 4),        # type, sub, ?, item
    ("ED98", 0x0202ED98, 1),
    ("DBF8", 0x0202DBF8, 1),
    ("music", 0x0203D520, 2),
]


class Timeline:
    def __init__(self, bridge, fields=FIELDS):
        self.b = bridge
        self.fields = fields
        self.last = None
        self.rows = []

    def sample(self):
        vals = {}
        for name, addr, n in self.fields:
            vals[name] = self.b.rr(addr, n).hex()
        igt = self.b.r32(0x02035918)
        return igt, vals

    def run(self, frames, step=2, label="", quiet=False):
        done = 0
        while done < frames:
            f = self.b.wait(step)
            done += step
            igt, vals = self.sample()
            if vals != self.last:
                changed = [k for k in vals if self.last is None or vals[k] != self.last[k]]
                line = "%-10s f=%-6d igt=%-7d %s" % (label, f, igt,
                        " ".join("%s=%s" % (k, vals[k]) for k in vals))
                self.rows.append((f, igt, dict(vals), changed))
                if not quiet:
                    print(line + "   <" + ",".join(changed) + ">")
                self.last = vals
        return self.rows
