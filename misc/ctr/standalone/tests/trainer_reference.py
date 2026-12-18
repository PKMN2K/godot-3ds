"""Measure trainer decisions in local, unmodified Omega Ruby USA Rev 2 files.

The AMX handler is the one in the supplied ExeFS. The only native callback
answers controlled battle queries. No scripts or trainer data are exported.
"""

import argparse
import struct
from collections import Counter
from pathlib import Path

from encounter_reference import LR, R0, R1, R2, R3, R4, R5, SP
from fishing_reference import expect, run, word, write
from travel_reference import ACTOR, BASE, CODE, MODULE, RETURN, STACK, read_reference
from unicorn import UC_ARCH_ARM, UC_HOOK_CODE, UC_MODE_ARM, Uc
from unicorn import arm_const as arm

BATTLE = "330170f6b71d9df5cad1245a30b95f9c0a9804811057960aab3ea62bfb638375"
SCRIPTS = "22525b3289d024acf9c99244ac179884816b05c4cf011aae6945bcabc30847dc"
TRAINERS = "424fc3fa67221fc5987879dcbf7d41b6deb030b6970e2e7b8fbbe885c7ba4c28"
BUFFER, CALLBACK = 0x700000, 0xB10000
PC = arm.UC_ARM_REG_PC


def entries(blob):
    def u32(offset):
        return struct.unpack_from("<I", blob, offset)[0]

    table = 28 + u32(32) + 12
    for i in range(struct.unpack_from("<H", blob, 36)[0]):
        record = table + u32(40 + 4 * i)
        start = u32(16) + u32(record + 4)
        yield blob[start : start + u32(record + 12)]


def catalog(blob):
    rows = list(entries(blob))[1:]
    expect(len(rows), 949, "trainers")
    expect({len(r) for r in rows}, {24}, "record size")
    counts = Counter(struct.unpack_from("<I", row, 16)[0] for row in rows)
    expect(
        counts,
        {0: 118, 1: 291, 3: 56, 5: 254, 7: 84, 128: 19, 129: 31, 131: 5, 133: 62, 135: 19, 256: 6, 257: 4},
        "trainer flags",
    )
    bags = [struct.unpack_from("<4H", row, 8) for row in rows]
    print(f"{len(rows)} trainers, {len(counts)} profiles, {sum(any(bag) for bag in bags)} nonempty bags")


def native(cpu, battle):
    cpu.mem_write(MODULE, battle)
    cpu.reg_write(SP, STACK)
    cpu.reg_write(R0, ACTOR)
    run(cpu, MODULE + 0xA8D90, MODULE + 0xA8DE8)
    expect([word(cpu, ACTOR + 0xD0 + 4 * i) for i in range(40)], [100] * 40, "initial scores")
    expect(cpu.mem_read(ACTOR + 0x170, 40), bytes([1]) * 40, "unused slots")
    for bit, script in ((0, 5), (1, 1), (2, 6), (7, 4), (8, 0), (14, 3)):
        cpu.reg_write(R4, ACTOR)
        write(cpu, ACTOR + 16, bit)
        run(cpu, MODULE + 0xA89B8, MODULE + 0xA8A94)
        expect(cpu.reg_read(R5), script, "script index")
    # Different columns on two foes tie for the maximum. An ally below
    # the baseline is disqualified even when both enemy scores are negative.
    for high in (103, -5):
        for ticket, expected in enumerate(((0, 2), (2, 1))):
            cpu.reg_write(SP, STACK)
            cpu.reg_write(R0, ACTOR)
            cpu.mem_write(ACTOR + 0xC2, b"\x01")
            for target, slot, value in [(0, 2, high), (2, 1, high), (3, 2, 99), (2, 0, high - 1)]:
                n = 4 * target + slot
                write(cpu, ACTOR + 0xD0 + 4 * n, value & 0xFFFFFFFF)
                cpu.mem_write(ACTOR + 0x170 + n, b"\0")
            cpu.emu_start(MODULE + 0xA911C, MODULE + 0xA91E8, count=1500)
            expect(cpu.reg_read(PC), MODULE + 0xA91E8, "tie draw")
            expect(cpu.reg_read(R0), 2, "ties")
            cpu.reg_write(R0, ticket)
            run(cpu, MODULE + 0xA91EC, MODULE + 0xA9248)
            expect((cpu.reg_read(R0), cpu.reg_read(R4)), expected, "target and slot")

    expect(list(battle[0xDB267:0xDB26B]), [6, 4, 2, 1], "bag gates")
    for maximum in (19, 20, 101, 356):
        for current in (maximum // 4, maximum // 4 + 1):
            cpu.reg_write(R0, maximum)
            cpu.reg_write(R4, current)
            run(cpu, MODULE + 0x6F44, MODULE + (0x6F50 if current <= maximum // 4 else 0x7154))
    # Resume immediately after the random draw to cover each branch.
    for offset, limit, threshold, yes, no in [
        (0xA794, 3, 2, 0xA850, 0xA7D8),
        (0xE2CC, 3, 1, 0xE30C, 0xE2F4),
        (0xE2E8, 2, 1, 0xE30C, 0xE2F4),
    ]:
        for ticket in range(limit):
            cpu.reg_write(R0, ticket)
            run(cpu, MODULE + offset, MODULE + (yes if ticket < threshold else no))
    print("Native score matrix, profile dispatch, pair selection, bag gates and switch draws passed")


def call(cpu, offset, *args):
    cpu.reg_write(LR, RETURN)
    cpu.reg_write(SP, STACK)
    for reg, value in zip((R0, R1, R2, R3), args):
        cpu.reg_write(reg, value & 0xFFFFFFFF)
    cpu.emu_start(BASE + offset, RETURN, count=5000000)
    expect(cpu.reg_read(PC), RETURN, "AMX return")
    expect(cpu.reg_read(R0), 0, "AMX result")


def load_script(cpu, script):
    size = struct.unpack_from("<I", script)[0]
    cpu.mem_write(ACTOR, bytes(0x1000))
    cpu.mem_write(BUFFER, script[:size])
    call(cpu, 0x405BB4, ACTOR, BUFFER)
    write(cpu, BUFFER + 0x3C, CALLBACK)
    call(cpu, 0x406190, ACTOR, 0, 0)


def score(
    cpu,
    rule=0,
    damage=0,
    strength=0,
    ko=0,
    match=7,
    hp=100,
    foe=100,
    ally=0,
    double=0,
    partner=100,
    status=0,
    age=0,
    draw=128,
    capped=0,
):
    data = BUFFER + word(cpu, BUFFER + 16)
    cpu.mem_write(data, struct.pack("<3I", 0x1234, 33, 0))

    def answer(machine, pc, size, context):
        args = machine.reg_read(R1)
        op, a, b = struct.unpack("<3I", machine.mem_read(args + 8, 12))
        if 4 <= op <= 7:
            value = (foe, hp, 100, partner)[a]
            result = (value < b, value > b, value == b, value != b)[op - 4]
        elif op == 30:
            result = match >= 9 if a == 9 else match <= 5 if a == 5 else match == a
        else:
            result = {
                0: draw < a,
                1: draw > a,
                8: status and a == 0,
                22: damage,
                24: strength,
                29: 1,
                36: capped,
                38: ko,
                48: age,
                50: int(ally or double),
                55: rule,
                60: ally,
                87: 3,
                88: draw < a,
                89: draw > a,
            }.get(op, 0)
        machine.reg_write(R0, int(result))
        machine.reg_write(PC, machine.reg_read(LR))

    hook = cpu.hook_add(UC_HOOK_CODE, answer, begin=CALLBACK, end=CALLBACK)
    try:
        call(cpu, 0x403308, ACTOR, 0, -1)
    finally:
        cpu.hook_del(hook)
    return struct.unpack("<i", cpu.mem_read(data + 8, 4))[0]


def measure(cpu, scripts):
    expect(len(scripts), 7, "scripts")
    load_script(cpu, scripts[5])
    expect(score(cpu, damage=1, match=0), -10, "immune")
    for rule in (32, 37, 132):
        expect(score(cpu, rule), -8, "full recovery")
    for rule in (1, 33, 66, 67):
        expect(score(cpu, rule, status=1), -10, "already afflicted")
    expect(score(cpu, 10, capped=1), -10, "stat cap")
    expect(score(cpu, 158, damage=1, age=1), -10, "late Fake Out")
    expect(score(cpu, 28), -10, "no reserves")
    expect(score(cpu, 176), -20, "no ally")
    expect(score(cpu, 309), -10, "single Heal Pulse")
    load_script(cpu, scripts[1])
    expect(score(cpu, damage=1, strength=1), -1, "weaker hit")
    expect(score(cpu, damage=1, strength=1, ko=1), 2, "weaker knockout")
    for draw in (179, 180, 229, 230):
        bonus = draw < 230
        expect(score(cpu, damage=1, strength=2, ko=1, draw=draw), 3 * bonus, "knockout")
        expect(score(cpu, 103, damage=1, strength=2, ko=1, draw=draw), 8 * bonus, "priority knockout")
        expect(score(cpu, damage=1, strength=2, match=9, draw=draw), 2 * (draw < 180), "quadruple")
        expect(score(cpu, damage=1, strength=2, match=8, draw=draw), 0, "double")
    load_script(cpu, scripts[6])
    for draw in (127, 128, 179, 180, 229, 230):
        expect(score(cpu, 32, hp=49, draw=draw), 2 * (draw < 128), "recovery")
        expect(score(cpu, 32, hp=81, draw=draw), -5, "early recovery")
        expect(score(cpu, 158, damage=1, draw=draw), 2 * (draw < 230), "Fake Out")
        expect(score(cpu, 10, hp=39, draw=draw), -2 * (draw < 230), "low HP boost")
        expect(score(cpu, 10, hp=55, draw=draw), -2 * (draw < 180), "medium HP boost")
    load_script(cpu, scripts[4])
    expect(score(cpu, damage=1, ally=1), -20, "friendly fire")
    expect(score(cpu, 176, ally=1), 0, "Helping Hand")
    expect(score(cpu, 309, double=1), -12, "heal foe")
    for draw in (50, 51, 127, 128):
        expect(score(cpu, 309, ally=1, partner=49, draw=draw), 2 * (draw < 128), "heal partner")
        expect(score(cpu, 309, ally=1, partner=100, draw=draw), -int(draw > 50), "healthy partner")
    load_script(cpu, scripts[0])
    expect(score(cpu, damage=1), 1, "lenient opening")
    for draw in (149, 150, 219, 220):
        expect(score(cpu, damage=1, age=1, foe=19, draw=draw), -int(draw < 220), "lenient low HP")
        expect(score(cpu, damage=1, age=1, foe=39, draw=draw), -int(draw < 150), "lenient medium HP")
    load_script(cpu, scripts[3])
    expect(score(cpu, damage=1, ally=1), -20, "special ally guard")
    print("Controlled scoring cases passed in six local AMX scripts")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("code", "battle", "scripts", "trainers"):
        parser.add_argument(name, type=Path)
    args = parser.parse_args()
    cpu = Uc(UC_ARCH_ARM, UC_MODE_ARM)
    cpu.mem_map(BASE, 0xE00000)
    cpu.mem_write(BASE, read_reference(args.code, CODE))
    catalog(read_reference(args.trainers, TRAINERS))
    native(cpu, read_reference(args.battle, BATTLE))
    measure(cpu, list(entries(read_reference(args.scripts, SCRIPTS))))


if __name__ == "__main__":
    main()
