"""SiliconForge assembler. One instruction per line, decimal or 0x literals."""
from pathlib import Path
import sys

OPS = "halt low high out outr in inr wait0 wait1 loop jump pull push delay jhigh".split()
SPECIAL = "signal sync release fail invert".split()


def assemble(source):
    names, lines = {}, []
    for raw in source.splitlines():
        parts = raw.partition("#")[0].replace(",", " ").split()
        if not parts:
            continue
        if parts[0].endswith(":") or parts[0] == "pin":
            alias = parts[0] == "pin"
            name = parts[1] if alias else parts[0][:-1]
            if not name.isidentifier() or name in names or len(parts) != (3 if alias else 1):
                raise ValueError(raw)
            names[name] = int(parts[2], 0) if alias else len(lines)
        else:
            lines.append(parts)
    if not 1 <= len(lines) <= 64:
        raise ValueError("expected 1..64 words")
    words = []
    for op, *args in lines:
        def arg(i, lo, hi):
            s = args[i]
            v = names[s] if s in names else int(s, 0)
            if not lo <= v <= hi:
                raise ValueError(f"{op} operand {s} outside {lo}..{hi}")
            return v

        if op in SPECIAL:
            n, w = 0, 0xf000 + SPECIAL.index(op)
        else:
            code = OPS.index(op)
            w, n = code << 12, 0
            if 1 <= code <= 8:
                n = 2
                w |= arg(0, 0, 14 if code <= 4 else 12) << 8
                w |= arg(1, 1, 256) - 1
            elif op in ("jump", "loop", "jhigh"):
                n = 1 if op == "jump" else 2
                w |= arg(n-1, 0, len(lines)-1)
                if op == "loop":
                    w |= (arg(0, 1, 64)-1) << 6
                if op == "jhigh":
                    w |= arg(0, 0, 12) << 8
            elif op == "delay":
                n = 1
                w |= arg(0, 1, 4096)-1
        if len(args) != n:
            raise ValueError(op + " operand count")
        words.append(w)
    return words


if __name__ == "__main__":
    for filename in sys.argv[1:]:
        path = Path(filename)
        image = assemble(path.read_text())
        print(path.stem, len(image), "words")
        Path("build").mkdir(exist_ok=True)
        Path("build", path.stem + ".hex").write_text(
            "".join(f"{w:04x}\n" for w in image))
