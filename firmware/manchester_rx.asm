# Sample both halves via the pad. Reject missing mid-bit transitions.
pin line 4
wait0 line 135
bit:
in line 5
jhigh line first_high
delay 24
jhigh line valid
bad:
fail
first_high:
delay 24
jhigh line bad
valid:
delay 28
loop 8 bit
push
halt
