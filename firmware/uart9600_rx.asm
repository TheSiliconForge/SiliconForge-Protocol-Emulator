pin rx 3
wait0 rx 1
delay 3124
jhigh rx bad
delay 2153
bits:
delay 4096
inr rx 1
delay 2152
loop 8 bits
delay 4096
jhigh rx good
bad:
fail
good:
push
halt
