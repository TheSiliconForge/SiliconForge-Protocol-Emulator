"""Construct programs and pin traces together, without decoding RTL words."""
from pathlib import Path
from random import Random
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from assembler import assemble, OPS, SPECIAL

SEED = 2718
CASES = 128


def scenario(rng, index):
    # Build a schedule from source-level operations. Only the DUT receives
    # assembler output. The reference unrolls loops and expands wall time.
    source, trace = [], []
    value = drive = event = received = status = 0
    pins = rng.getrandbits(13)
    peer = 0

    def hold(ticks=1):
        trace.extend([(pins, peer, value, drive, event, status, received)] * ticks)

    payload = rng.getrandbits(8)
    status = 1
    source.extend(["pull", "invert"])
    hold(2)
    tx = payload ^ 255
    rx = 0
    for _ in range(8):
        target, sample = rng.randrange(15), rng.randrange(13)
        width, duration = rng.randint(1, 9), rng.randint(1, 9)
        reverse = rng.randrange(2)
        source.append(f"{'outr' if reverse else 'out'} {target} {width}")
        bit = tx & 1 if reverse else tx >> 7
        tx = tx >> 1 if reverse else (tx << 1) & 255
        drive |= 1 << target
        value = (value & ~(1 << target)) | (bit << target)
        hold(width)
        reverse = rng.randrange(2)
        pins = rng.getrandbits(13)
        source.append(f"{'inr' if reverse else 'in'} {sample} {duration}")
        bit = (pins >> sample) & 1
        rx = (rx >> 1) | (bit << 7) if reverse else ((rx << 1) & 255) | bit
        hold(duration)

    source.append("push")
    status, received = 5, rx
    hold()
    for level in (0, 1):
        pin, duration = rng.randrange(13), rng.randint(1, 8)
        source.append(f"wait{level} {pin} {duration}")
        pins = (1 - level) << pin
        hold(rng.randrange(10))
        pins = level << pin
        hold(duration)
    source.extend(["sync", "signal", "release"])
    hold(rng.randrange(10))
    peer = 1
    hold()
    event = 1
    hold()
    drive = 0
    hold()

    # One branch chooses a pin level. A counted pulse train follows it.
    chosen, target = rng.randrange(13), rng.randrange(15)
    pins = rng.getrandbits(13)
    source.extend([f"jhigh {chosen} set", f"low {target} 1", "jump pulses",
                   "set:", f"high {target} 1", "pulses:"])
    hold()
    high = (pins >> chosen) & 1
    drive = 1 << target
    value = (value & ~drive) | (high << target)
    hold(1 if high else 2)
    count, width = rng.randint(1, 16), rng.randint(1, 12)
    source.extend([f"high {target} {width}", f"low {target} 1", f"loop {count} pulses"])
    for _ in range(count):
        value |= drive
        hold(width)
        value &= ~drive
        hold(2)  # LOW followed by the one-clock loop instruction
    delay = rng.randint(1, 128)
    source.append(f"delay {delay}")
    hold(delay)
    if index % 2:
        source.append("fail")
        drive, status = 0, 6
    else:
        source.append("halt")
        status = 4
    hold(3)
    return source, payload, trace


def main():
    rng = Random(SEED)
    mnemonics = set()
    with Path("build/isa.txt").open("w") as out:
        print(CASES, file=out)
        for index in range(CASES):
            source, payload, trace = scenario(rng, index)
            mnemonics.update(s.split()[0] for s in source if not s.endswith(":"))
            words = assemble("\n".join(source))
            print(len(words), len(trace), payload, file=out)
            print(*words, file=out)
            for row in trace:
                print(*row, file=out)
    assert mnemonics == set(OPS + SPECIAL)
    print(f"Generated {CASES} programs with seed {SEED}, {len(mnemonics)} mnemonics")


if __name__ == "__main__":
    main()
