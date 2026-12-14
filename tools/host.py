"""Host adapter expects transfer(bytes) -> bytes, one CS pulse per transfer."""


class Host:
    def __init__(self, transfer):
        self.transfer = transfer

    def cmd(self, op, core=0, addr=0, data=0):
        frame = bytes([op | core << 7, addr]) + data.to_bytes(2, "big")
        reply = self.transfer(frame)
        if len(reply) != 4:
            raise IOError("short frame")
        return int.from_bytes(reply[2:], "big")

    def load(self, *programs):
        """Each tuple contains (assembled words, drive mask, open drain mask, TX bytes)."""
        if not 1 <= len(programs) <= 2:
            raise ValueError("need one or two images")
        start = (1 << len(programs))-1
        used = 0
        for i, (words, mask, od, payload) in enumerate(programs):
            if (not 1 <= len(words) <= 64 or mask & used or mask >> 15
                    or od >> 8 or od & ~mask or len(payload) > 4
                    or any(not 0 <= w < 65536 for w in words)
                    or any(not 0 <= b < 256 for b in payload)):
                raise ValueError("invalid image, pin assignment or payload")
            used |= mask
            start |= len(words) << (2+7*i)
        self.cmd(1)
        for i, (words, mask, od, payload) in enumerate(programs):
            for a, word in enumerate(words):
                self.cmd(2, i, a, word)
                if self.cmd(9, i, a) != word:
                    raise IOError("program readback failed")
            self.cmd(3, i, data=mask)
            self.cmd(4, i, data=od)
            for byte in payload:
                self.send(i, byte)
        self.cmd(5, data=start)
        if self.cmd(8) & 0xc000 != 0x4000:
            raise IOError("start rejected")

    def send(self, core, byte):
        if self.cmd(8, core) & 8:
            raise BufferError("TX full")
        self.cmd(6, core, data=byte)

    def receive(self, core):
        if not self.cmd(8, core) & 4:
            raise BufferError("RX empty")
        return self.cmd(7, core) & 255


def gpio_transfer(cs, sclk, mosi, miso, pause):
    """Build a mode-0 adapter from GPIO setters, a data getter and half-cycle wait."""
    cs(1)
    sclk(0)
    mosi(0)
    pause()

    def transfer(frame):
        if len(frame) != 4:
            raise ValueError("expected one 32-bit frame")
        result = 0
        cs(0)
        try:
            pause()
            for byte in frame:
                for shift in range(7, -1, -1):
                    mosi((byte >> shift) & 1)
                    pause()
                    sclk(1)
                    result = (result << 1) | int(miso())
                    pause()
                    sclk(0)
            pause()
        finally:
            cs(1)
            sclk(0)
            pause()
        return result.to_bytes(4, "big")

    return transfer
