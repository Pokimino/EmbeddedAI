"""Recréer les paramètres C F32 et Q7 à partir du TFLite versionné."""

import argparse
import hashlib
import json
from pathlib import Path

import numpy as np
import tflite


ROOT = Path(__file__).resolve().parents[1]
MODEL = ROOT / "aifes_artifacts" / "5dense-mnist-10class-finetuned.tflite"


def checked_bytes(path, expected_sha):
    data = path.read_bytes()
    if hashlib.sha256(data).hexdigest() != expected_sha:
        raise ValueError(f"{path} ne correspond pas au SHA-256 du manifeste.")
    return data


def dense_parameters(data, dimensions):
    model = tflite.Model.GetRootAsModel(data, 0)
    graph = model.Subgraphs(0)
    values = []
    for layer, (inputs, outputs) in enumerate(zip(dimensions, dimensions[1:])):
        operation = graph.Operators(layer)
        if model.OperatorCodes(operation.OpcodeIndex()).BuiltinCode() != tflite.BuiltinOperator.FULLY_CONNECTED:
            raise ValueError(f"Couche {layer} : opération dense attendue.")

        parameters = []
        for slot, shape in ((1, (outputs, inputs)), (2, (outputs,))):
            tensor = graph.Tensors(operation.Inputs(slot))
            if tensor.Type() != tflite.TensorType.FLOAT32 or tuple(tensor.ShapeAsNumpy()) != shape:
                raise ValueError(f"Couche {layer} : tenseur F32 de forme {shape} attendu.")
            raw = model.Buffers(tensor.Buffer()).DataAsNumpy().tobytes()
            parameters.append(np.frombuffer(raw, dtype="<f4").reshape(shape))
        weights, bias = parameters
        values.extend((weights.T.copy(), bias.copy()))
    return values


def export_f32(values, destination):
    with destination.open("w", encoding="ascii", newline="\n") as out:
        out.write("/* Original TFLite F32 parameters. Weights indexed [input][output]. */\n")
        for index, array in enumerate(values):
            name = f"{'w' if index % 2 == 0 else 'b'}{index // 2 + 1}"
            flat = array.ravel()
            out.write(f"static const float {name}[{flat.size}] = {{\n")
            for start in range(0, flat.size, 8):
                row = ", ".join(float(value).hex() + "f" for value in flat[start:start + 8])
                out.write(f"    {row},\n")
            out.write("};\n\n")
        out.write("static const float *const weights[] = {w1, w2, w3, w4, w5};\n")
        out.write("static const float *const biases[] = {b1, b2, b3, b4, b5};\n")


def export_q7(values, images, settings, destination):
    from aifes.tools.model_conversion import Layer, quantize_model_q7

    indices = np.random.default_rng(settings["seed"]).choice(
        len(images), settings["count"], replace=False
    )
    if hashlib.sha256(indices.astype("<i8").tobytes()).hexdigest() != settings["indices_sha256"]:
        raise ValueError("Indices de calibration différents de ceux du manifeste.")
    inputs = images[indices].reshape(len(indices), -1).astype(np.float32) / 255.0 - 0.5
    layers = []
    for index in range(len(values) // 2):
        layers.extend((Layer.DENSE_WT, Layer.RELU if index < 4 else Layer.SOFTMAX))
    result_params, param_scales, quantized = quantize_model_q7(layers, values, inputs)

    count = len(layers) // 2
    with destination.open("w", encoding="ascii", newline="\n") as out:
        out.write("/* Generated from supplied TFLite. Const weights reside in Flash. */\n")
        for dtype, name, params in (
            ("aimath_q7_params_t", "result_params", result_params),
            ("aimath_q7_params_t", "weight_params", param_scales[::2]),
            ("aimath_q31_params_t", "bias_params", param_scales[1::2]),
        ):
            values_str = ", ".join("{%d,%d}" % tuple(pair) for pair in params)
            out.write(f"static {dtype} {name}[{len(params)}] = {{{values_str}}};\n")
        for index, array in enumerate(quantized):
            dtype, name = ("int8_t", "weight") if index % 2 == 0 else ("int32_t", "bias")
            flat = array.ravel()
            out.write(f"static const {dtype} {name}_{index // 2}[{flat.size}] = {{\n")
            for start in range(0, flat.size, 32):
                row = ",".join(str(int(value)) for value in flat[start:start + 32])
                out.write(row + ",\n")
            out.write("};\n")
        for name, dtype, prefix in (("weights", "int8_t", "weight"), ("biases", "int32_t", "bias")):
            pointers = ",".join(f"{prefix}_{i}" for i in range(count))
            out.write(f"static const {dtype} * const {name}[{count}] = {{{pointers}}};\n")


def verify_output(path, reference):
    generated = path.read_bytes()
    if generated != reference.read_bytes().replace(b"\r\n", b"\n"):
        raise ValueError(f"{path.name} diffère de la version embarquée.")
    print(f"{path.name} : identique à la version embarquée (SHA-256 {hashlib.sha256(generated).hexdigest()}).")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, required=True, help="Dossier de sortie.")
    parser.add_argument("--mnist", type=Path, help="Fichier mnist.npz pour régénérer aussi le Q7.")
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)

    manifest = json.loads((ROOT / "aifes_artifacts" / "manifest.json").read_text())
    values = dense_parameters(checked_bytes(MODEL, manifest["model_sha256"]), manifest["architecture"])
    f32 = args.out / "mnist_f32_weights.inc"
    export_f32(values, f32)
    verify_output(f32, ROOT / "FPGA/vitis/aifes_arm/src" / f32.name)
    if args.mnist:
        checked_bytes(args.mnist, manifest["mnist_sha256"])
        q7 = args.out / "mnist_q7_weights.inc"
        with np.load(args.mnist, allow_pickle=False) as dataset:
            export_q7(values, dataset["x_train"], manifest["calibration"], q7)
        verify_output(q7, ROOT / "EMBEDDED/Core/Src" / q7.name)


if __name__ == "__main__":
    main()
