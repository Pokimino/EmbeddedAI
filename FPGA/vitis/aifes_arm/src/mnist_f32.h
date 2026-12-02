#ifndef MNIST_F32_H
#define MNIST_F32_H

enum { MNIST_PIXELS = 784, MNIST_CLASSES = 10 };

/* Call once before inference. Returns zero on success. */
int mnist_f32_init(void);

/* Input: 784 pixels normalized to [-0.5, 0.5].
 * Output: 10 float32 softmax scores.
 */
int mnist_f32_predict(float input[MNIST_PIXELS], float output[MNIST_CLASSES]);

#endif
