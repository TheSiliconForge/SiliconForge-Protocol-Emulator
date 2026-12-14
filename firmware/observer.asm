# Wait for first successful echo. Mirror a dedicated input to a dedicated output.
sync
jhigh 8 set
low 8 1
halt
set:
high 8 1
halt
