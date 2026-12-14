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
