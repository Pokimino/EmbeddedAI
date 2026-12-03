#include "xil_io.h"
#include "xil_printf.h"

/* Match the Base Address assigned to dense_f32_axi in Vivado. */
#define DENSE_BASE 0x43C00000U

int main(void)
{
    static const u32 config[] = {
        0x40000000U, 0xc0800000U, // x = [2, -4]
        0x40400000U, 0x3f800000U, // W[0] = [3,  1]
        0x40000000U, 0xbf800000U, // W[1] = [2, -1]
        0x40a00000U, 0xbf000000U  // biais = [5, -0.5]
    };

    xil_printf("\r\nDense F32 2x2 / AXI-Lite\r\n");

    for (unsigned i = 0; i < 8; ++i) {
        UINTPTR addr = DENSE_BASE + 0x10U + 4U * i;
        Xil_Out32(addr, config[i]);
        if (Xil_In32(addr) != config[i]) {
            xil_printf("FAIL registre %d\r\n", (int)i);
            return 1;
        }
    }

    Xil_Out32(DENSE_BASE, 1U);
    unsigned polls = 0;
    while ((Xil_In32(DENSE_BASE + 4U) & 1U) == 0U) {
        if (++polls == 1000000U) {
            xil_printf("FAIL timeout DONE\r\n");
            return 1;
        }
    }

    u32 y0 = Xil_In32(DENSE_BASE + 0x30U);
    u32 y1 = Xil_In32(DENSE_BASE + 0x34U);
    xil_printf("y[0]=0x%08x y[1]=0x%08x\r\n", (unsigned)y0, (unsigned)y1);

    if (y0 != 0x40400000U || y1 != 0x40b00000U) {
        xil_printf("FAIL dense_f32_axi\r\n");
        return 1;
    }

    xil_printf("PASS dense_f32_axi. Resultats : 3.0 et 5.5\r\n");
    return 0;
}
