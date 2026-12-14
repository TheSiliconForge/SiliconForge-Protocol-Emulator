pin cs 3
pin sck 0
pin mosi 1
pin miso 2
high cs 10
high sck 30
low cs 30
pull
bit:
low sck 1
out mosi 29
high sck 3
in miso 26
loop 8 bit
push
high cs 30
halt
