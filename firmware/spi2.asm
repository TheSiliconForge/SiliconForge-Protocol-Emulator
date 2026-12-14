pin cs 3
pin sck 0
pin mosi 1
pin miso 2
high cs 10
high sck 30
low cs 30
pull
bit:
out mosi 28
low sck 3
in miso 27
high sck 1
loop 8 bit
push
high cs 30
halt
