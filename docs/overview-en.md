# EmbeddedAI — MNIST on STM32 and ZedBoard

I started with the course CNN in STM32Cube.AI, then ran a five-layer MLP on the STM32L4R9. The original FP32 parameters exceeded the STM32’s 2 MiB of internal flash, so I used AIfES Q7 on that board. On ZedBoard I kept FP32 for both the Cortex-A9 and FPGA runs, using the same model and inputs.

## ARM and FPGA

I first tested a floating-point neuron and a 2×2 layer over AXI-Lite. I then built an eight-lane SystemVerilog engine to run each of the five dense layers. The Cortex-A9 starts the engine over AXI-Lite and exchanges data through dual-port BRAM. It still runs the AIfES graph, ReLU and softmax. [RTL and testbenches](../FPGA/vivado/AiEfs/AiEfs.srcs/) · [Packaged IP](../FPGA/vivado/ip_repo/dense_tile_ip_1_0/) · [BRAM driver](../FPGA/vitis/aifes_arm/src/dense_tile_bram.c)

## What I measured

| Board test | Result |
|---|---|
| Q7 on STM32, first 100 MNIST images over UART | 100 correct classes and 100 exact score-vector matches with the host C implementation |
| FP32 on ZedBoard, same image and 20 runs per mode | 31.260 ms on ARM · 276.767 ms on ARM + FPGA |

The hybrid run took 8.85 times as long in this test. I timed the load, wait and read stages separately to see where the extra time went. The Cortex-A9 fills the BRAM 122 times per image, and the load loop takes 94.5% of the profiled runtime. I would start by measuring that copy on its own and then testing burst transfers. [Benchmark log](benchmark-zedboard.txt) · [Design notes](analyse.md) · [FPGA implementation reports](validation.md#implémentation-fpga-finale)

[French README and build guides](../README.md)
