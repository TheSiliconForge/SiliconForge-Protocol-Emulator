# Mode 0, MSB first, point-to-point. Preload four reply bytes.
# Controller holds CS low for 32 clocks. Allow time for synchronized edges.
pin sck 0
pin mosi 1
pin miso 2
pin cs 3
wait0 cs 1
pull
byte0:
out miso 1
wait1 sck 1
jhigh cs aborted
in mosi 1
wait0 sck 1
loop 8 byte0
push
pull
byte1:
out miso 1
wait1 sck 1
jhigh cs aborted
in mosi 1
wait0 sck 1
loop 8 byte1
push
pull
byte2:
out miso 1
wait1 sck 1
jhigh cs aborted
in mosi 1
wait0 sck 1
loop 8 byte2
push
pull
byte3:
out miso 1
wait1 sck 1
jhigh cs aborted
in mosi 1
wait0 sck 1
loop 8 byte3
push
release
halt
aborted:
fail
