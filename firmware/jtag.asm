# TAP reset, enter Shift-DR, scan eight bits LSB first, update and idle.
pin tck 0
pin tms 1
pin tdi 2
pin tdo 3
low tck 10
high tms 10
reset:
high tck 30
low tck 29
loop 5 reset
low tms 30
high tck 30
low tck 1
high tms 29
high tck 30
low tck 1
low tms 29
high tck 30
low tck 30
high tck 30
low tck 1
pull
shift:
outr tdi 28
high tck 3
inr tdo 27
low tck 1
loop 7 shift
high tms 1
outr tdi 27
high tck 3
inr tdo 27
low tck 30
high tck 30
low tck 1
low tms 29
high tck 30
low tck 1
push
halt
