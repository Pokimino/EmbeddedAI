"""Recompiler AIfES sur PC et contrôler les scores Q7 du dépôt."""

import argparse
import ctypes
import json
from pathlib import Path
import subprocess
import sys
import tempfile

import numpy as np


ROOT = Path(__file__).resolve().parents[1]
STM32 = ROOT / "EMBEDDED"


def compile_model(cc, directory):
    aifes = STM32 / "AIfES"
    mac = sys.platform == "darwin"
    library = Path(directory) / ("mnist_aifes.dylib" if mac else "mnist_aifes.so")
    sources = [STM32 / "Core/Src/mnist_aifes.c", *sorted(aifes.rglob("*.c"))]
    subprocess.run([
        cc, "-dynamiclib" if mac else "-shared", "-fPIC", "-O2", "-std=gnu11",
        "-I", str(aifes), "-I", str(STM32 / "Core/Inc"),
        *map(str, sources), "-lm", "-o", str(library),
    ], check=True)
    return ctypes.CDLL(str(library))


def predict_all(model, images):
    float_pointer = ctypes.POINTER(ctypes.c_float)
    int_pointer = ctypes.POINTER(ctypes.c_int8)
    model.mnist_aifes_predict.argtypes = [float_pointer, int_pointer]
    model.mnist_aifes_predict.restype = ctypes.c_int
    if model.mnist_aifes_init() != 0:
        raise RuntimeError("Échec de l'initialisation du modèle Q7.")

    output = np.empty((len(images), 10), dtype=np.int8)
    for index, (image, scores) in enumerate(zip(images, output)):
        result = model.mnist_aifes_predict(
            image.ctypes.data_as(float_pointer), scores.ctypes.data_as(int_pointer)
        )
        if result != 0:
            raise RuntimeError(f"Image {index} : code d'inférence {result}.")
    return output


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cc", default="cc", help="Compilateur C sur Linux ou macOS.")
    args = parser.parse_args()
    images = np.load(ROOT / "MNIST_xtest_NN_C2_16_10.npy", allow_pickle=False)
    images = images.reshape(-1, 784).astype(np.float32) - 0.5
    labels = np.load(ROOT / "MNIST_ytest_NN_C2_16_10.npy", allow_pickle=False).argmax(axis=1)
    reference = np.load(ROOT / "aifes_q7_expected.npy", allow_pickle=False)
    with tempfile.TemporaryDirectory() as temp:
        output = predict_all(compile_model(args.cc, temp), images)

    if not np.array_equal(output, reference):
        raise SystemExit("Les scores calculés diffèrent de la référence Q7 du dépôt.")
    predicted = output.argmax(axis=1)
    print(f"Référence Q7 : {len(output)}/{len(output)} vecteurs identiques.")
    for count in (100, 1000, len(output)):
        correct = np.count_nonzero(predicted[:count] == labels[:count])
        print(f"Classification Q7 sur PC : {correct}/{count}.")

    report = json.loads((ROOT / "test-aifes-20261113T132407Z.json").read_text())
    for row in report["rows"]:
        index = row["index"]
        if (row["expected_class"] != labels[index]
                or row["prediction"] != predicted[index]
                or not np.array_equal(np.array(row["scores_u8"]) - 128, output[index])):
            raise SystemExit(f"Écart avec la trace STM32 à l'image {index}.")
    print(f"Trace STM32 : {len(report['rows'])} trames avec dix scores identiques.")


if __name__ == "__main__":
    main()
