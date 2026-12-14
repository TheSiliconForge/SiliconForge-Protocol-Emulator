pin cs 3
pin sck 0
pin mosi 1
pin miso 2
low sck 30
low cs 30
pull
bit:
high sck 1
out mosi 29
low sck 15
in miso 14
loop 8 bit
push
high cs 30
halt
