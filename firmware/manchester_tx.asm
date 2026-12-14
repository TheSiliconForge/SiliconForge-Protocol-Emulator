# High idle. Two start intervals, then MSB followed by its complement.
pin line 4
high line 30
pull
low line 60
high line 60
bit:
out line 29
jhigh line one
high line 28
jump next
one:
low line 29
next:
loop 8 bit
high line 60
halt
