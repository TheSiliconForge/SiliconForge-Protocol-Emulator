from assembler import assemble

assert assemble("x:\nhigh 3 256\nloop 8 x\nhalt") == [0x23ff, 0x91c0, 0]
for bad in ["pin", "high 1", "", "halt\n"*65, "jump 1", "delay 0", "low 15 1", "loop 65 0",
            "x:\nx:\nhalt", "in 13 1", "fail 1", "jump missing"]:
    try:
        assemble(bad)
    except ValueError:
        continue
    raise AssertionError(bad)
print("assembler checks passed")

from host import Host, gpio_transfer

# Record command bits as an external host would send them.
pins = {"sclk": 0}
bits = []
reply = iter(f"{0x1234:032b}")


def clock(value):
    if value:
        assert pins["cs"] == 0 and pins["sclk"] == 0
        bits.append(str(pins["mosi"]))
    pins["sclk"] = value


link = gpio_transfer(lambda v: pins.update(cs=v), clock, lambda v: pins.update(mosi=v),
                     lambda: next(reply), lambda: None)
host = Host(link)
assert host.cmd(9, 1, 3) == 0x1234
assert int("".join(bits), 2) == 0x89030000
assert pins["cs"] == 1 and pins["sclk"] == 0
for invalid in [([], 1, 0, []), ([0], 1, 2, []), ([0], 1, 0, [1]*5)]:
    try:
        host.load(invalid)
    except ValueError:
        continue
    raise AssertionError(invalid)
print("GPIO framing and host validation passed")
