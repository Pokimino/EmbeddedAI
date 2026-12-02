#include <stdint.h>
#include "aifes_basic.h"
#include "mnist_f32.h"
#include "mnist_f32_weights.inc"
#include "dense_tile_bram.h"


static uint16_t input_shape[] = {1, MNIST_PIXELS};
static uint16_t output_shape[] = {1, MNIST_CLASSES};
static ailayer_input_f32_t input_layer = {
    .input_dim = 2,
    .input_shape = input_shape,
};
static ailayer_dense_f32_t dense_layers[5];
static ailayer_relu_f32_t relu_layers[4];
static ailayer_softmax_f32_t softmax_layer;
static aimodel_t model;

/* Space for intermediate tensors, with at least 4-byte alignment. */
static uint32_t workspace[2048];

int mnist_f32_init(void)
{
    static const uint16_t units[] = {512, 256, 128, 64, MNIST_CLASSES};
    model.input_layer = ailayer_input_f32_default(&input_layer);
    ailayer_t *layer = model.input_layer;

    for (unsigned i = 0; i < 5; ++i) {
        dense_layers[i].neurons = units[i];
        /* The AIfES API uses a void pointer. Inference only reads the weights. */
        dense_layers[i].weights.data = (void *)weights[i];
        dense_layers[i].bias.data = (void *)biases[i];
        layer = ailayer_dense_f32_default(&dense_layers[i], layer);
        if (i < 4)
            layer = ailayer_relu_f32_default(&relu_layers[i], layer);
    }
    model.output_layer = ailayer_softmax_f32_default(&softmax_layer, layer);

    if (aialgo_compile_model(&model) != 0)
        return 1;

    uint32_t required = aialgo_sizeof_inference_memory(&model);
    if (required > sizeof(workspace))
        return 2;

    return aialgo_schedule_inference_memory(&model, workspace, required);
}

static int fpga_enabled;

void mnist_f32_use_fpga(int enable)
{
    fpga_enabled = enable;
    for (unsigned i = 0; i < 5; ++i)
        dense_layers[i].linear = enable ? dense_tile_linear : aimath_f32_default_linear;
}

int mnist_f32_predict(float input[MNIST_PIXELS], float output[MNIST_CLASSES])
{
    aitensor_t in = AITENSOR_2D_F32(input_shape, input);
    aitensor_t out = AITENSOR_2D_F32(output_shape, output);
    if (fpga_enabled)
        dense_tile_begin_inference();

    int status = aialgo_inference_model(&model, &in, &out);
    if (fpga_enabled && dense_tile_error() != 0)
        return 10 + dense_tile_error();

    return status;
}
