pin rx 3
wait0 rx 1
delay 259
jhigh rx bad
delay 260
bits:
delay 265
inr rx 255
loop 8 bits
delay 265
jhigh rx good
bad:
fail
good:
push
halt
