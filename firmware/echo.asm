# Invert and loop back via the pad. Stall on empty TX or full RX.
pin pad 4
next:
pull
invert
shift:
out pad 4
in pad 1
loop 8 shift
push
signal
jump next
