#include "xil_io.h"
#include "xil_printf.h"

#define BRAM_BASE  0x40000000U
#define TILE_BASE  0x43C00000U

int main(void)
{
    // 8 biais, puis 2 lignes de 9 mots (x[i] + 8 poids).
    // Les mots non renseignés sont initialisés à zéro.
    static const u32 input_words[26] = {
        [0]  = 0x40A00000U, // biais 0 = 5
        [1]  = 0xBF000000U, // biais 1 = -0.5
        [8]  = 0x40000000U, // x[0] = 2
        [9]  = 0x40400000U, // W[0][0] = 3
        [10] = 0x3F800000U, // W[0][1] = 1
        [17] = 0xC0800000U, // x[1] = -4
        [18] = 0x40000000U, // W[1][0] = 2
        [19] = 0xBF800000U  // W[1][1] = -1
    };

    xil_printf("\r\nDense tile F32 / BRAM\r\n");

    for (unsigned i = 0; i < 26; ++i)
        Xil_Out32(BRAM_BASE + 4U * i, input_words[i]);

    // Remplit la zone de sortie pour détecter une écriture manquante.
    Xil_Out32(BRAM_BASE + 0x7000U, 0xDEADBEEFU);
    Xil_Out32(BRAM_BASE + 0x7004U, 0xDEADBEEFU);

    for (unsigned i = 0; i < 26; ++i) {
        if (Xil_In32(BRAM_BASE + 4U * i) != input_words[i]) {
            xil_printf("FAIL BRAM mot %d\r\n", (int)i);
            return 1;
        }
    }

    Xil_Out32(TILE_BASE + 0x08U, 2U); // N_IN
    Xil_Out32(TILE_BASE + 0x0CU, 2U); // N_OUT
    Xil_Out32(TILE_BASE + 0x00U, 1U); // START

    u32 status = 0;
    for (unsigned i = 0; i < 1000000U; ++i) {
        status = Xil_In32(TILE_BASE + 0x04U);
        if ((status & 0x05U) != 0U) // DONE ou ERROR
            break;
    }

    if ((status & 0x07U) != 1U) {
        xil_printf("FAIL STATUS=0x%x\r\n", (unsigned)status);
        return 1;
    }
    

    u32 y0 = Xil_In32(BRAM_BASE + 0x7000U);
    u32 y1 = Xil_In32(BRAM_BASE + 0x7004U);
    xil_printf("y[0]=0x%08x y[1]=0x%08x\r\n",
               (unsigned)y0, (unsigned)y1);

    if (y0 != 0x40400000U || y1 != 0x40B00000U) {
        xil_printf("FAIL dense_tile_bram\r\n");
        return 1;
    }

    xil_printf("PASS dense_tile_bram. Resultats : 3.0 et 5.5\r\n");
    return 0;
}