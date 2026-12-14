# Combined register read. TX = write address, register, read address
pin scl 0
pin sda 1
wait1 scl 90
low sda 90
low scl 45
pull
addr:
out sda 42
high scl 1
wait1 scl 60
low scl 44
loop 8 addr
high sda 45
high scl 1
wait1 scl 60
jhigh sda nack
low scl 45
pull
regbyte:
out sda 42
high scl 1
wait1 scl 60
low scl 44
loop 8 regbyte
high sda 45
high scl 1
wait1 scl 60
jhigh sda nack
low scl 45
high sda 45
high scl 1
wait1 scl 60
low sda 60
low scl 45
pull
readaddr:
out sda 42
high scl 1
wait1 scl 60
low scl 44
loop 8 readaddr
high sda 45
high scl 1
wait1 scl 60
jhigh sda nack
low scl 90
read:
high scl 1
wait1 scl 30
in sda 30
low scl 90
loop 8 read
push
high scl 1
wait1 scl 60
low scl 45
low sda 45
high scl 1
wait1 scl 60
high sda 90
halt
nack:
low scl 45
low sda 45
high scl 1
wait1 scl 60
high sda 90
fail
