"""Check battle model motion in local Omega Ruby USA Rev 2 data with Unicorn 2.

Reads the decompressed ExeFS code, RomFS DllBattle.cro and a/0/0/8. Only
the current PB member is decompressed. No assets or game code are written.
"""

import argparse
import struct
from collections import Counter
from pathlib import Path

from encounter_reference import call
from fishing_reference import expect, run, write
from trainer_reference import BATTLE
from travel_reference import ACTOR, BASE, CODE, MODULE, read_reference
from unicorn import UC_ARCH_ARM, UC_MODE_ARM, Uc
from unicorn import arm_const as arm

TABLE = ACTOR + 0x1000
R0, R5 = arm.UC_ARM_REG_R0, arm.UC_ARM_REG_R5


def u16(data, offset):
    return struct.unpack_from("<H", data, offset)[0]


def u32(data, offset):
    return struct.unpack_from("<I", data, offset)[0]


def machine(code, battle):
    cpu = Uc(UC_ARCH_ARM, UC_MODE_ARM)
    cpu.mem_map(BASE, 0xE00000)
    cpu.mem_write(BASE, code)
    cpu.mem_write(MODULE, battle)
    access = arm.UC_ARM_REG_C1_C0_2
    cpu.reg_write(access, cpu.reg_read(access) | (15 << 20))
    cpu.reg_write(arm.UC_ARM_REG_FPEXC, 1 << 30)
    # Resolve the seven local jump table entries used by the idle rate code.
    table, count = struct.unpack_from("<II", battle, 0xC8)
    bases = [u32(battle, table + 12 * i) for i in range(count)]
    table, count = struct.unpack_from("<II", battle, 0x128)
    for i in range(count):
        src, kind, offset = struct.unpack_from("<III", battle, table + 12 * i)
        dest = bases[src & 15] + (src >> 4)
        if 0x638E8 <= dest < 0x63904:
            write(cpu, MODULE + dest, MODULE + bases[(kind >> 8) & 15] + offset)
    # Check the CRO imports for the HP band and the model action setter.
    table, count = struct.unpack_from("<II", battle, 0x110)
    imports = {}
    for i in range(count):
        address, entry = struct.unpack_from("<II", battle, table + 8 * i)
        while True:
            dest = u32(battle, entry)
            imports[bases[dest & 15] + (dest >> 4)] = address >> 4
            if battle[entry + 5]:
                break
            entry += 12
    expect((imports[0x85C], imports[0xA84]), (0x255CC0, 0x36FBFC), "battle imports")
    return cpu


def idle(cpu):
    checked = 0
    for maximum in (1, 5, 19, 20, 21, 101, 714):
        for hp in range(maximum + 1):
            band = call(cpu, BASE + 0x255CC0, hp, maximum)
            expect(band, 0 if 2 * hp > maximum else 1 if 5 * hp > maximum else 2 if hp else 3, "HP band")
            for status in range(7):
                # Enter with the status byte and the default 1.0 multiplier.
                # For healthy battlers supply the result of the actual HP
                # routine in place of materializing two battle accessor calls.
                cpu.reg_write(R0, status)
                cpu.reg_write(arm.UC_ARM_REG_S16, 0x3F800000)
                run(cpu, MODULE + 0x638D8, MODULE + (0x63970 if status else 0x6390C))
                if not status:
                    cpu.reg_write(R0, band)
                    run(cpu, MODULE + 0x63960, MODULE + 0x63970)
                value = struct.unpack("<f", struct.pack("<I", cpu.reg_read(arm.UC_ARM_REG_S16)))[0]
                expect(value, 0 if status == 3 else 0.5 if status or hp * 5 <= maximum else 1, "idle rate")
                checked += 1
    print(f"{checked} idle rates checked, including exact one-fifth HP and frozen status")


def unpack(data):
    if data[0] != 0x11:
        return data
    length = u32(data, 0) >> 8
    index, out = 4, bytearray()
    while len(out) < length:
        mask = data[index]
        index += 1
        for shift in range(7, -1, -1):
            if len(out) >= length:
                break
            token = data[index]
            index += 1
            if not mask & (1 << shift):
                out.append(token)
                continue
            if token < 16:
                token = token << 8 | data[index]
                index += 1
                size = 17 + (token >> 4)
            elif token < 32:
                token = (token & 15) << 16 | data[index] << 8 | data[index + 1]
                index += 2
                size = 273 + (token >> 4)
            else:
                size = 1 + (token >> 4)
            back = ((token & 15) << 8) + data[index] + 1
            index += 1
            if back > len(out) or len(out) + size > length:
                raise ValueError("Invalid LZ11 match")
            start = len(out) - back
            piece = out[start : start + size]
            out.extend((piece * ((size + back - 1) // back))[:size])
    return bytes(out)


def catalog(cpu, archive):
    prefix = archive.read(64)
    expect(prefix[:4], b"CRAG", "GARC magic")
    expect(u16(prefix, 36), 8067, "GARC members")
    data = u32(prefix, 16)
    header = prefix + archive.read(data - len(prefix))
    table = 28 + u32(header, 32) + 12

    def member(n):
        entry = table + u32(header, 40 + 4 * n)
        archive.seek(data + u32(header, entry + 4))
        return archive.read(u32(header, entry + 12))

    species = member(0)
    count, empty = Counter(), 0
    frames = {}
    write(cpu, ACTOR + 0x30, TABLE)
    for i in range(1008):
        pb = unpack(member(8 + 8 * i))
        expect(pb[:2], b"PB", "battle container")
        part = pb[u32(pb, 4) : u32(pb, 8)]
        if not u32(part, 0):
            empty += 1
            continue
        expect(u32(part, 0), 29, "slot count")
        # The model caller adds two to the zero-based action. Run its
        # original bounds check and directory lookup on the actual table.
        cpu.mem_write(TABLE, part[:120])
        frames[i] = {}
        for action in range(29):
            cpu.reg_write(R0, ACTOR)
            cpu.reg_write(R5, action)
            run(cpu, BASE + 0x372858, BASE + 0x372860)
            offset = cpu.reg_read(R0)
            slot = action + 1
            expect(offset, u32(part, 4 + 4 * slot) if slot < 29 else 0, "PB slot")
            if offset:
                count[slot] += 1
                frames[i][slot] = u16(part, offset + 2)
    expect((len(frames), empty), (998, 10), "model banks")
    slots = (1, 2, 4, 5, 6, 7, 9, 10, 11, 13, 14, 15, 17, 18)
    expect([count[k] for k in slots], [998, 516, 676, 676, 676, 320, 927, 122, 6, 977, 174, 47, 997, 947], "coverage")
    for number, lengths in (
        (25, [34, 32, 15, 12, 20, 0, 55, 60, 0, 54, 55, 0, 20, 48]),
        (150, [90, 90, 15, 20, 25, 0, 40, 0, 0, 60, 60, 50, 20, 50]),
    ):
        bank = frames[u16(species, (number - 1) * 4)]
        expect([bank.get(slot, 0) for slot in slots], lengths, f"species {number} end frames")
    print(f"{len(frames)} banks, {empty} empty records, {len(frames) * 29} ARM lookups including missing slots")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("code", type=Path)
    parser.add_argument("battle", type=Path)
    parser.add_argument("models", type=Path)
    args = parser.parse_args()
    cpu = machine(read_reference(args.code, CODE), read_reference(args.battle, BATTLE))
    idle(cpu)
    with args.models.open("rb") as models:
        catalog(cpu, models)


if __name__ == "__main__":
    main()
