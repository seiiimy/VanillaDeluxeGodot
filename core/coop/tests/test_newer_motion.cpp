// Standalone motion and snapshot tests. No images, ROM or actor factory needed.
#include "../newer_motion.h"

using namespace newer;
using namespace newer::motion;

// A cheap integer waveform keeps tests independent of SDK trigonometry. All
// cardinal angles agree with the native lookup table.
struct Angles {
    int sin(int a) const {
        a &= 65535;
        int y = a & 32767;
        if (y > 16384) y = 32768 - y;
        return (a >= 32768 ? -y : y) / 4;
    }
};

static uint32_t run(Bank &bank, int count) {
    uint32_t digest = 2166136261u;
    while (count--) {
        for (unsigned i = 0; i < bank.count; ++i) {
            Group &g = bank.groups[i];
            if (!g.enabled(1)) continue;
            for (unsigned j = 0; j < g.model.amount; ++j) {
                Member &m = bank.members[g.first + j];
                if (m.gone) continue;
                Point pos = g.point(j, Angles{});
                digest = (digest ^ uint32_t(pos.x)) * 16777619;
                digest = (digest ^ uint32_t(pos.y)) * 16777619;
                digest = (digest ^ uint32_t(m.id)) * 16777619;
                m.previous = pos;
                if (g.time == 333 && g.model.kind == 67) m.gone = true;
            }
            ++g.time;
        }
    }
    return digest;
}

int main() {
    uint8_t records[64] = {};
    records[16] = 67;
    records[18] = 1;
    records[28] = 2;
    records[29] = 1;
    records[32] = 66;
    records[34] = 10;
    Bank bank{};
    Point origin{1328 * Unit, -320 * Unit};
    if (!bank.add(0x30083300, origin, 0, records, 4)) return 1;
    if (!bank.add(0x22000201, origin, 1, records, 4)) return 2;
    if (bank.size != 11 || bank.count != 2 || bank.groups[1].enabled(0)) return 3;
    Group &g = bank.groups[0];
    Point p = g.point(0, Angles{});
    if (p.x != 1360 * Unit || p.y != -304 * Unit || g.model.kind != 67) return 4;
    g.time = 200;
    if (g.point(0, Angles{}).x != (1360 + 48) * Unit) return 5;
    g.time = 600;
    if (g.point(0, Angles{}).x != (1360 - 48) * Unit) return 6;
    g.time = 0;
    bank.members[0].id = 328;
    run(bank, 160);
    const Bank saved = bank;
    const uint32_t digest = run(bank, 500);
    if (!bank.members[0].gone || saved.members[0].gone) return 7;
    bank = saved;
    if (digest != run(bank, 500) || !bank.members[0].gone) return 8;
    bank = saved;
    ++bank.members[0].id;
    if (digest == run(bank, 500)) return 9;
    if (bank.add(0, origin, 0, records, 1) || bank.add(2, origin, 0, records, 3) ||
        bank.add(0, origin, 65, records, 4)) return 10;
    // Recursive settings must roll the allocation back, not leave half a group.
    records[48] = 43;
    records[49] = 1;
    records[50] = 1;
    records[52] = 2;
    if (bank.add(2, origin, 0, records, 4) || bank.count != 2 || bank.size != 11) return 11;
    records[52] = 1;
    if (!bank.add(2, origin, 0, records, 4) || bank.size != 22 || bank.count != 4 ||
        bank.groups[3].parent != 12) return 12;
    // A single segment with an initial ramp. The loop starts at cruise speed.
    struct Way { int mId, mFirstPointIndex, mPointCount; } way{3, 0, 2};
    struct Node { int mX, mY, mTargetSpeed, mSpeedPerCall; };
    Node nodes[2] = {{40, 20, 8, 1}, {140, 20, 8, 1}};
    Rails<Way, Node> rails{&way, nodes, 1, 2};
    g.command = 0x03000020;
    if (follow(rails, g, 0, 0) != 132 * 256) return 13;
    if (!follow(rails, g, 64 * 256, &p) || p.x != 72 * Unit || p.y != -20 * Unit) return 14;
    g.command = 0x03000030;
    if (follow(rails, g, 0, 0) != 200 * 256) return 15;
    if (!follow(rails, g, 150 * 256, &p) || p.x != 90 * Unit) return 16;
    g.command = 0x05000030;
    if (follow(rails, g, 0, 0) != 0) return 17;
    return 0;
}
