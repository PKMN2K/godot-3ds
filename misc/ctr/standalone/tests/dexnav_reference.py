"""Optional offline DexNav and Rock Smash measurements on local USA Rev 2 inputs.

Use the decompressed .code, DllField.cro, DllFieldEventContactEncount.cro,
and the four unmodified archives documented in the standalone README.
No reference bytes are written to a file or passed to the game.
"""

import argparse
import struct
import subprocess
import tempfile
from pathlib import Path

from creature_reference import unpack
from encounter_reference import R0, R4, R6, SP
from fishing_reference import ZONES, expect, run, word, write
from travel_reference import ACTOR, BASE, CODE, FIELD, MODULE, STACK, read_reference
from unicorn import UC_ARCH_ARM, UC_MODE_ARM, Uc
from unicorn import arm_const as arm

CONTACT = "f6a1372925c19fcec446154bf008156e7566fb5714f50578a71c4c9376706970"
SCRIPTS = "3b9a5a975c4d17571222719a17db66774557696401fee315e57049a258582200"
PATTERNS = "3315876c834197181344f6cd98391a15cfdf4c27100a96919d55b9afbadc268a"
EFFECTS = "e0830c602a7abc959f96146b33730c2b7ce1221e237f8a100770a8e983e8f3e8"


def integer(data, index):
    return struct.unpack_from("<I", data, index)[0]


def count(data, index):
    return struct.unpack_from("<H", data, index)[0]


def members(data):
    payload = integer(data, 16)
    entries = 40 + integer(data, 32)
    for i in range(count(data, 36)):
        entry = entries + integer(data, 40 + 4 * i)
        start = payload + integer(data, entry + 4)
        yield data[start : start + integer(data, entry + 12)]


def parts(data):
    offsets = [integer(data, 4 + 4 * i) for i in range(count(data, 2) + 1)]
    return [data[a:b] for a, b in zip(offsets, offsets[1:])]


def measure_steps(cpu, contact):
    cpu.reg_write(R4, ACTOR)
    run(cpu, BASE + 0x13470, BASE + 0x13488)
    expect(struct.unpack("<3I", cpu.mem_read(ACTOR + 0xCC, 12)), (50, 20, 50), "charge, interval, gate")
    for active in (0, 1):
        write(cpu, ACTOR + 0xA0, active)
        for step in range(1, 53):
            cpu.reg_write(SP, STACK)
            cpu.reg_write(R0, ACTOR)
            due = not active and step % 20 == 0
            run(cpu, BASE + 0x30230C, BASE + (0x30235C if due else 0x3023C8))
            if due:
                expect(cpu.reg_read(R0), 100, "spontaneous draw")
                for ticket in range(100):
                    cpu.reg_write(R0, ticket)
                    run(cpu, BASE + 0x302360, BASE + (0x30236C if ticket < 50 else 0x3023C4))
                run(cpu, BASE + 0x3023C4, BASE + 0x3023C8)
            expect(word(cpu, ACTOR + 0x34), 0 if active else step % 20, "passive steps")
            cpu.reg_write(R0, ACTOR)
            run(cpu, BASE + 0x3E4758, BASE + 0x3E476C)
            expect(cpu.reg_read(R0), int(step >= 50), "manual gate")
            expect(word(cpu, ACTOR + 0x38), min(50, step), "charge saturation")
        cpu.reg_write(R0, ACTOR)
        run(cpu, BASE + 0x30251C, BASE + 0x302524)
        write(cpu, ACTOR + 0x34, 0)
    event = 0xE00000
    cpu.mem_write(event, contact)
    for status in range(7):
        cpu.reg_write(R4, ACTOR)
        write(cpu, ACTOR + 0x1C, ACTOR + 0x1000)
        write(cpu, ACTOR + 0x11D0, status)
        run(cpu, event + 0x504, event + (0x5D4 if status in [1, 5] else 0x520))
    cpu.reg_write(R0, ACTOR)
    run(cpu, BASE + 0x30253C, BASE + 0x302544)
    expect(word(cpu, ACTOR + 0x38), 50, "successful contact")
    print("Verified charge, step cadence, all 100 passive tickets and contact outcomes.")


def measure_phases(cpu, field):
    expect(list(field[0xF1028:0xF1032]), [7, 6, 5, 4, 3, 6, 5, 4, 3, 2], "cycle limits")
    for chain in range(100):
        rank = min(chain, 4)
        cpu.reg_write(arm.UC_ARM_REG_R9, field[0xF1032 + rank])
        ticks = [91, 81, 71, 61, 21][rank]
        for start, stay, leave in [(0x7B338, 0x7B368, 0x7B348), (0x7B580, 0x7B5B0, 0x7B590)]:
            for value in range(ticks):
                cpu.reg_write(R4, value)
                run(cpu, MODULE + start, MODULE + (leave if value + 1 == ticks else stay))
        write(cpu, ACTOR + 0xA4, chain)
        cpu.reg_write(R4, ACTOR)
        for cycles in range(1, 7 - rank):
            cpu.reg_write(arm.UC_ARM_REG_R7, MODULE + 0xF102D)
            cpu.reg_write(arm.UC_ARM_REG_R9, cycles)
            run(cpu, MODULE + 0x7B468, MODULE + (0x7B480 if cycles == 6 - rank else 0x7B4C0))
        for cycles in range(1, 8 - rank):
            cpu.reg_write(arm.UC_ARM_REG_R7, ACTOR)
            cpu.reg_write(arm.UC_ARM_REG_R9, MODULE + 0xF1028)
            cpu.reg_write(arm.UC_ARM_REG_R10, cycles)
            run(cpu, MODULE + 0x7B74C, MODULE + (0x7B764 if cycles == 7 - rank else 0x7B788))
    cpu.reg_write(R4, ACTOR)
    cpu.reg_write(R6, ACTOR + 4)
    run(cpu, BASE + 0x3025D0, BASE + 0x3025D4)
    expect(cpu.reg_read(R0), 30, "hidden draw")
    for ticket in range(30):
        cpu.reg_write(R4, ACTOR)
        cpu.reg_write(R0, ticket)
        run(cpu, BASE + 0x3025D8, BASE + 0x3025E0)
        for value in (29 + ticket, 30 + ticket):
            cpu.reg_write(R4, value)
            run(cpu, MODULE + 0x7B3BC, MODULE + (0x7B608 if value == 29 + ticket else 0x7B3D0))
    print("Verified both cycle limits and dwell gates for 100 chains and all 30 submerged gaps.")


def measure_rocks(cpu, scripts, zones):
    # Shared field events use compact signed variable-length Pawn cells.
    script = list(members(scripts))[46]
    end = integer(script, 0)
    start = integer(script, 12)
    base = (integer(script, 16) - start) // 4
    cells = []
    value = None
    for b in script[start:end]:
        if value is None:
            value = -1 if b & 64 else 0
        value = value * 128 + (b & 127)
        if b < 128:
            cells.append(value)
            value = None

    def destination(i):
        return i + cells[i + 1] // 4

    for begin, items in [(1244, 1099), (1290, 1190)]:
        expect(cells[begin + 1] >> 16, 3, "outcome bound")
        expect(cells[begin + 2 : begin + 5], [135, 43, 4], "Random")
        table = destination(begin + 5)
        expect(cells[table + 1], 3, "case count")
        cases = {cells[i]: destination(i) for i in range(table + 3, table + 9, 2)}
        expect(destination(cases[0] + 1), 1430, "battle")
        expect(destination(cases[1] + 2), items, "item")
        expect(cells[destination(cases[2])], 89, "empty")
    expect([cells[i] >> 16 for i in [1125, 1131, 1153]], [100, 60, 90], "regular thresholds")
    expect([cells[i] >> 16 for i in [1107, 1115, 1123, 1206]], [5, 3, 3, 4], "item pools")
    run(cpu, MODULE + 0x4CC40, MODULE + 0x4CC44)
    expect(cpu.reg_read(R0), 27, "version")
    expect(cells[1213] >> 16, 26, "alternate version")
    expect(destination(1214), 1230, "Ruby fossil branch")
    for pos, n in [(1102, 5), (1110, 3), (1118, 3), (1201, 4)]:
        idx = base + cells[pos] // 4
        print("Item IDs", cells[idx : idx + n])
    table = list(members(zones))[-1]
    offsets = [integer(table, 4 + i * 4) for i in range(count(table, 2))] + [len(table)]
    for kind in (1, 2):
        ids = [i for i, (p, q) in enumerate(zip(offsets, offsets[1:])) if p != q and table[p + 4] == kind]
        expect(len(ids), 9, "eligible zones")
        print("Rock table", kind, ids)


def duration(clip):
    # BCH main section, skeletal or material animation dictionary.
    section = integer(clip, 8)
    for kind in (8, 9):
        index = section + kind * 12
        if integer(clip, index + 4):
            array = section + integer(clip, index)
            entry = section + integer(clip, array)
            return int(struct.unpack_from("<f", clip, entry + 8)[0])
    # Empty skeletal tracks in two material-only effects.
    return 0


def check_profiles(patterns, effects):
    rows, stationary, mobile = parts(next(members(patterns)))
    lengths = [[duration(clip) for clip in parts(unpack(member))[1:]] for member in members(effects)]
    expect(lengths[5][:2], [16, 12], "soil tracks")
    expect(lengths[6][:2], [16, 12], "sand tracks")
    expect(lengths[8][:2], [16, 16], "water tracks")
    expected = {}
    for number, model, normal, bonus, route, second in struct.iter_unpack("<HH4B", rows):
        # The lookup stops at the first match, including the generic entry.
        if number in expected:
            continue
        expect(route, second, "same mobile cadence with a bonus")
        times = lengths[model]
        totals = []
        for selector in (normal, bonus):
            requests = []
            for command in stationary[12 * (selector - 1) : 12 * selector]:
                if not command >> 6:
                    break
                requests.extend([times[(command >> 6) - 1]] * (command & 63))
            totals.append((sum(requests), requests[-1]))
        expect(totals[0][1], totals[1][1], "final animation length")
        move = mobile[12 * (route - 1) : 12 * route]
        stops = sum(coordinate != 100 for coordinate in move[2::2])
        expected[number] = (totals[0][0], totals[1][0], times[2], totals[0][1], stops, move[1])
    expect(len(expected), 338, "unique profiles including generic")
    # Compile only the project's pure timing header. Pass no game files to
    # the host compiler. Compare every supported national number, including
    # the first-match rule and fallback for custom species.
    source = """
    #include "dexnav_timing.h"
    #include <cstdio>
    int main() {
        for(int n=0;n<10000;++n) {
            auto p=signal_profile(n);
            std::printf("%d %d %d %d %d %d\\n",p.normal,p.bonus,p.entry,p.last,p.stops,p.ripple_every);
        }
    }
    """
    with tempfile.TemporaryDirectory() as folder:
        binary = Path(folder) / "compare"
        subprocess.run(
            ["c++", "-std=c++20", "-I", str(Path(__file__).resolve().parents[1]), "-x", "c++", "-", "-o", str(binary)],
            input=source,
            text=True,
            check=True,
        )
        measured = subprocess.check_output([str(binary)], text=True).splitlines()
    expect(len(measured), 10000, "compiled profile count")
    for number, line in enumerate(measured):
        expect(tuple(map(int, line.split())), expected.get(number, expected[0]), f"species {number}")
    print("Verified 337 named species and generic timing for all other numbers through 9999.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for source in ("code", "field", "contact", "zones", "scripts", "effects", "patterns"):
        parser.add_argument(source, type=Path)
    args = parser.parse_args()
    cpu = Uc(UC_ARCH_ARM, UC_MODE_ARM)
    cpu.mem_map(BASE, 0xE00000)
    cpu.mem_write(BASE, read_reference(args.code, CODE))
    field = read_reference(args.field, FIELD)
    cpu.mem_write(MODULE, field)
    measure_steps(cpu, read_reference(args.contact, CONTACT))
    measure_phases(cpu, field)
    measure_rocks(cpu, read_reference(args.scripts, SCRIPTS), read_reference(args.zones, ZONES))
    check_profiles(read_reference(args.patterns, PATTERNS), read_reference(args.effects, EFFECTS))
