# Combined register read. TX = write address, register, read address
pin scl 0
pin sda 1
wait1 scl 240
low sda 240
low scl 180
pull
addr:
out sda 177
high scl 1
wait1 scl 240
low scl 179
loop 8 addr
high sda 180
high scl 1
wait1 scl 240
jhigh sda nack
low scl 180
pull
regbyte:
out sda 177
high scl 1
wait1 scl 240
low scl 179
loop 8 regbyte
high sda 180
high scl 1
wait1 scl 240
jhigh sda nack
low scl 180
high sda 180
high scl 1
wait1 scl 240
low sda 240
low scl 180
pull
readaddr:
out sda 177
high scl 1
wait1 scl 240
low scl 179
loop 8 readaddr
high sda 180
high scl 1
wait1 scl 240
jhigh sda nack
low scl 180
delay 180
read:
high scl 1
wait1 scl 120
in sda 120
low scl 180
delay 180
loop 8 read
push
high scl 1
wait1 scl 240
low scl 180
low sda 180
high scl 1
wait1 scl 240
high sda 240
halt
nack:
low scl 180
low sda 180
high scl 1
wait1 scl 240
high sda 240
fail
