pin cs 3
pin sck 0
pin mosi 1
pin miso 2
low sck 30
low cs 30
pull
bit:
out mosi 28
high sck 15
in miso 15
low sck 1
loop 8 bit
push
high cs 30
halt
