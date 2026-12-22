# PS/2 device-to-host frame. Both lines idle high with external pull-ups.
# Follow the falling edges of the device clock. The PC carries parity.
pin clock 5
pin data 6
wait1 clock 1
wait0 clock 1
jhigh data bad
wait1 clock 1

# Start with even parity (zero ones). A one toggles the next loop target.
even:
wait0 clock 1
inr data 1
jhigh data next_odd
next_even:
wait1 clock 1
loop 8 even
# Eight bits with even parity require a high parity bit.
wait0 clock 1
jhigh data stop
fail

odd:
wait0 clock 1
inr data 1
jhigh data next_even
next_odd:
wait1 clock 1
loop 8 odd
# Eight bits with odd parity require a low parity bit.
wait0 clock 1
jhigh data bad

stop:
wait1 clock 1
wait0 clock 1
jhigh data good
bad:
fail
good:
push
halt
