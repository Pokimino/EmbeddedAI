# EmbeddedAI — MNIST on STM32 and ZedBoard

For this project at Mines Saint-Étienne, I started with the course CNN in STM32Cube.AI, then ran a five-layer MLP on the STM32L4R9. I used the same MLP for the AIfES Q7 port and the F32 implementation on ZedBoard.

## ARM and FPGA

I built a SystemVerilog dense engine around AMD floating-point IP on the Zynq-7020. It calculates up to eight outputs in parallel and runs each of the five dense layers. The Cortex-A9 starts it over AXI-Lite and exchanges data through dual-port BRAM. [RTL and testbenches](../FPGA/vivado/AiEfs/AiEfs.srcs/) · [Packaged IP](../FPGA/vivado/ip_repo/dense_tile_ip_1_0/)

The C driver plugs into AIfES at the dense layer’s `linear` function. The Cortex-A9 still runs the graph, ReLU and softmax. [AIfES integration](../FPGA/vitis/aifes_arm/src/mnist_f32.c) · [BRAM driver](../FPGA/vitis/aifes_arm/src/dense_tile_bram.c)

## Board tests

| Measurement | Result |
|---|---|
| Q7 STM32 UART, first 100 MNIST images | 100 correct classes and 100 exact score-vector matches against the host C backend |
| ZedBoard F32, 20 runs per mode on the same image | 31.260 ms Cortex-A9 only · 276.767 ms Cortex-A9 + FPGA |
| Hybrid profiling | 94.5% of the measured time spent in the BRAM load loop |

I measured both ZedBoard modes in the same application, with UART outside the timed section. The ARM makes 122 BRAM loads per image. That loop accounts for most of the hybrid runtime. [Benchmark log](benchmark-zedboard.txt) · [Technical analysis](analyse.md)

[French README and build guides](../README.md)
