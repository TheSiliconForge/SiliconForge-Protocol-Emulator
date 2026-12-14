pin cs 3
pin sck 0
pin mosi 1
pin miso 2
high sck 30
low cs 30
pull
bit:
out mosi 28
low sck 15
in miso 15
high sck 1
loop 8 bit
push
high cs 30
halt
