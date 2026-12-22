# Architecture

![Host, two processors and pin ownership](architecture.png)

Start with the [worked example and competition checklist](design-guide.md). The [seven-page draw.io source](architecture.drawio) contains the editable diagrams. The [original Graphviz sketch](architecture.dot) is a separate high-level view.

## RTL map

![Hierarchy of the twelve module instances](implementation.png)

[Detailed pinout and implementation](implementation.md) · [Per-pad drive logic](pin-routing.png)


| Module | Instances | Responsibility |
|---|---:|---|
| [tt_um_siliconforge](../src/project.v) | 1 | Tiny Tapeout ports, two-stage input sampling, reply selection, command and peer-event wiring |
| [host_serial](../src/host_serial.v) | 1 | Count synchronized SCLK edges, latch replies and qualify one commit per CS pulse |
| [launch_control](../src/launch_control.v) | 1 | Check expected lengths and masks, hold configuration and issue global CLEAR or valid START |
| [engine](../src/engine.v) | 2 | Decode, sequence, wait, shift, drive and signal independently |
| [program_store](../src/program_store.v) | 2 | Append sequentially while unlocked, fetch by PC while locked |
| [byte_fifo](../src/byte_fifo.v) | 4 | One TX and one RX queue per engine, four bytes each |
| [pin_router](../src/pin_router.v) | 1 | Apply permissions, lock, reset and open-drain controls to external outputs |

The shared rectangle in the system drawing groups wires. There is no shared instruction bus or arbitration cycle. Each store feeds one engine directly.

## Why two engines?

An I²C target controls how long the controller waits for SCL. A UART transmitter has a deadline regardless of what the target does. Each engine has its own program memory, PC, timer, shift registers, loop state and queues. Neither instruction fetch nor the next output edge depends on a scheduler. One blocked WAIT, PULL or PUSH affects only its own engine. A shared host and global reload keep the hardware interface small.

Two engines can perform two independent instruction streams. A full-duplex UART uses both in our example. Each engine can update multiple pins over successive clocks, but a single instruction writes at most one pin. Exact simultaneous transitions on separate pins require coordination between engines. Both cores can sample the same pad. Neither core can take over a pin mid-program.

## From reset to execution

The wrapper in [project.v](../src/project.v) samples active-low reset and deselection synchronously. Either condition also gates external outputs immediately. Keep reset asserted across rising clock edges. Reset zeroes accessible control state, queue pointers, drive bits and image lengths. It leaves the contents of storage arrays unspecified. Length checks and FIFO pointers prevent old data from being consumed. No initial memory file or power-on register values are required.

| State | Allowed activity | Exit |
|---|---|---|
| Loading | Append words, read back, set masks, queue payloads | A valid START locks both stores and launches selected PCs at zero |
| Running | Poll, enqueue and dequeue through the host while engines issue independently | Each engine can halt or fault independently |
| Halted | Retain last driven levels and readable FIFO data | CLEAR or reset both processors to load again |
| Faulted | Release that engine’s outputs and retain a sticky fault flag | CLEAR or reset both processors |

These are observable behaviors, encoded by lock, running and fault bits. An inactive core remains stopped. The global lock remains set even when both cores have stopped. The host serial interface operates in every state. CLEAR also interrupts a core that stalled indefinitely on a queue.

## Execution path

![Fetch, issue and data paths inside one engine](engine.png)

Each [engine](../src/engine.v) holds 64 writable 16-bit words. There is a single combinational read port per store. While loading, its address comes from the host. During execution, the low six PC bits drive the port. A seventh PC bit distinguishes fall-through at address 64 from a valid jump to zero. A fetch beyond the loaded length faults before any instruction effects. Hardware permits arbitrary raw words, so use the [assembler](../tools/assembler.py) to check operands before loading.

The START commit edge sets running. On the next rising edge each selected engine applies instruction zero. Most instructions advance the PC immediately. Timed operations store N−1 in a 12-bit down-counter. While the counter is nonzero, only the timer advances within the execution path. The PC can already point to the next instruction during a hold. When zero, a branch can select the very next issue address with no pipeline flush.

A separate 16-bit counter covers consecutive unsatisfied pin or peer waits. The 65,536th unsuccessful sample raises a fault, approximately 1.092 ms at 60 MHz. A matching sample on that clock succeeds. The successful wait's programmed delay includes the successful sample clock. PULL and PUSH stall without a timeout, so the host should impose its own transaction deadline.

An eight-bit TX register shifts one bit per OUT or OUTR. An independent RX register collects bits with IN or INR. Software supplies the count and bit order. One six-bit counter handles a counted loop. Each engine can set a sticky event for the other. A peer already waiting sees the signal on the next clock. Events last until CLEAR or reset and therefore implement one-shot rendezvous.

## FIFOs and backpressure

Each engine has four TX bytes and four RX bytes in separate register arrays. Each read/write pointer counts modulo eight. Two low bits select a slot and the high bit distinguishes a full queue from an empty one when the slot numbers coincide. A producer writes only when space exists, and a consumer advances only when a byte is present. Full and empty checks use pre-edge state. A simultaneous operation that would unblock a stalled instruction takes effect on the following clock.

A full TX queue ignores another host write. The driver checks fullness first. A host RX read snapshots the head halfway through the frame and pops on completion only if the snapshot was valid. A byte arriving during an empty read remains available. The host link serves both engines, so continuous high-rate transfers need a throughput budget. At 1 MHz host SCLK a 32-bit command takes at least 32 µs. A status check and data transfer take at least 64 µs, excluding chip-select gaps. Preload the queues for short high-speed bursts.

## Pin routing and timing

The input bank has two sequential sampling stages for all 16 external inputs, including host signals. The engines see the second stage. An asynchronous level captured on edge k becomes usable by the engine on edge k+2. A transition just after edge k may take nearly three clock periods to influence a decision. This is a level sampler. Very short pulses can be missed. External setup, hold, metastability risk, pull-up rise time and board delay need separate analysis.

For each engine, a written pin sets a registered drive bit and value. The wrapper qualifies the drive vector with the configured ownership mask and the global lock. Conflicting masks reject START. A masked-off write still executes internally. The engine cannot affect the physical pin. The dedicated outputs default to zero when unowned.

| UIO request | Output value | Output enable |
|---|---|---|
| Unowned or released | 0 | 0 |
| Push-pull low / high | 0 / 1 | 1 |
| Open-drain low | 0 | 1 |
| Open-drain high | 0 | 0 |

For open drain, read back the physical input to observe the shared line. The design cannot force a high level. External pull-ups are required. The verification environment models a digital wired-AND with ideal pull-ups.

## Area and timing tradeoffs

The two stores contain 2,048 bits. Each is written a word at a time and has an asynchronous read mux. This lets each engine branch every clock but adds a critical path through memory selection and instruction decode. The generic implementation uses flops and muxes. A synchronous SRAM replacement would change timing and require a new fetch design and regression.

The interface does not include generic scratch registers, an ALU, an independent side-set field, or a general pin crossbar. Direct pin indices, two shifters and one loop counter per engine were enough for these examples. The main limits are program depth, one-shot events, single-level loops, host throughput and delayed pad observations. These limits make complex multi-byte parsing and high-speed clock recovery harder. See the [implemented instruction set](isa.md).
