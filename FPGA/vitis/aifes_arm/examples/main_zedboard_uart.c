#include <math.h>
#include "xuartps_hw.h"
#include "mnist_f32.h"
#include "dense_tile_bram.h"

void mnist_f32_use_fpga(int enable);

#define UART_BASE 0xE0001000U /* PS UART1, déjà initialisé par Vitis. */
enum { REQUEST = 0xAB, GROUPS_PER_IMAGE = 122 };

int main(void)
{
    static float input[MNIST_PIXELS];
    float scores[MNIST_CLASSES];
    const int init_status = mnist_f32_init();

    if (init_status == 0)
        mnist_f32_use_fpga(1);

    for (;;) {
        if (XUartPs_RecvByte(UART_BASE) != REQUEST)
            continue;

        XUartPs_SendByte(UART_BASE, 'A');
        XUartPs_SendByte(UART_BASE, 'I');
        XUartPs_SendByte(UART_BASE, 'F');
        XUartPs_SendByte(UART_BASE, 'Z');
        XUartPs_SendByte(UART_BASE, init_status == 0 ? 0 : 1);
        if (init_status != 0)
            continue;

        // Python envoie 784 F32 little endian, comme le Cortex-A9.
        unsigned char *bytes = (unsigned char *)input;
        for (unsigned i = 0; i < sizeof input; ++i)
            bytes[i] = XUartPs_RecvByte(UART_BASE);

        int status = mnist_f32_predict(input, scores);
        if (status == 0 && dense_tile_groups() != GROUPS_PER_IMAGE)
            status = 20;

        unsigned predicted = 0;
        if (status == 0) {
            for (unsigned i = 0; i < MNIST_CLASSES; ++i) {
                if (!isfinite(scores[i])) {
                    status = 21;
                    break;
                }
                if (scores[i] > scores[predicted])
                    predicted = i;
            }
        }

        XUartPs_SendByte(UART_BASE, (u8)status);
        XUartPs_SendByte(UART_BASE, status == 0 ? (u8)predicted : 0xFF);
    }
}
