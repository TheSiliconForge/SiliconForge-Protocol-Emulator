"""Extract the first stretched transaction from the Icarus i2c_tb trace."""
from pathlib import Path

tick = 16666  # ps
signals = [("bus", 0, "SCL"), ("oe", 0, "SCL drive low"), ("bus", 1, "SDA"),
           ("bus", 2, "UART TX")]
traces = [[] for _ in signals]
ids = {}
scope = []
with Path("build/i2c.vcd").open() as stream:
    for line in stream:
        if line.startswith("$scope"):
            scope.append(line.split()[2])
        elif line.startswith("$upscope"):
            scope.pop()
        elif line.startswith("$var") and scope == ["system_tb"]:
            _, _, _, code, name, *_ = line.split()
            if name in ("bus", "oe"):
                ids[code] = name
        elif line.startswith("#"):
            t = int(line[1:]) / tick
        elif line.startswith("b"):
            bits, code = line[1:].split()
            if code not in ids or not set(bits) <= set("01"):
                continue
            for (name, bit, _), trace in zip(signals, traces):
                if ids[code] == name:
                    level = (int(bits, 2) >> bit) & 1
                    if not trace or trace[-1][1] != level:
                        trace.append((t, level))

start = next(t for t, y in traces[2] if not y)
lo, hi = start-300, start+6900
edge = next(t for t, y in traces[3] if t >= lo and not y)
assert 0 < edge-start < 100
assert all(y == 0 for t, y in traces[0] if start+100 < t < start+6000)


def x(t):
    return 175+(t-lo)/7.2


svg = ['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1220 420" width="1220" height="420">',
       '<rect width="1220" height="420" fill="#f7fafc"/>',
       '<g font-family="DejaVu Sans, sans-serif" fill="#122e44">']


def label(px, py, text, size=16):
    svg.append(f'<text x="{px}" y="{py}" font-size="{size}">{text}</text>')


label(24, 36, "A UART frame fits inside one stretched I²C clock", 24)
label(24, 65, "RTL simulation   /   60 MHz nominal   /   Time relative to START", 15)
for us in range(0, 111, 10):
    px = x(start+60*us)
    svg.append(f'<path stroke="#cad8e4" d="M{px},87 V370"/>')
    label(px-6, 396, str(us), 14)
label(1176, 396, "µs", 14)
for i, ((_, _, title), trace) in enumerate(zip(signals, traces)):
    y = 131+72*i
    label(25, y-8, title)
    level = [v for t, v in trace if t <= lo][-1]
    path = f"M175,{y-32*level}"
    for t, v in trace:
        if lo < t < hi:
            path += f" H{x(t):.2f} V{y-32*v}"
    color = "#107765" if i == 3 else "#205994"
    svg.append(f'<path d="{path} H1175" fill="none" stroke="{color}" stroke-width="2.8"/>')
for i, name in enumerate(["start", *reversed("01010010"), "stop"]):
    center = edge+521*(i+0.5)
    level = [v for t, v in traces[3] if t <= center][-1]
    assert level == (0 if i == 0 else 1 if i == 9 else int(name))
    label(x(center)-len(name)*4, 369, name, 14)
svg.append("</g></svg>")
Path("docs/concurrency.svg").write_text("\n".join(svg)+"\n")
