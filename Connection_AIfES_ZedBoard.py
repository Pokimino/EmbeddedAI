"""Test MNIST par UART, AIfES F32 avec les couches denses sur ZedBoard."""
import argparse
from datetime import datetime, timezone
import json
from pathlib import Path

import numpy as np
import serial


def recv_exact(port, size):
    data = port.read(size)
    if len(data) != size:
        raise RuntimeError(f"UART : {len(data)}/{size} octets reçus")
    return data


def predict(port, image):
    if port.write(b"\xab") != 1:
        raise RuntimeError("Requête UART incomplète")

    reply = recv_exact(port, 5)
    if reply[:4] != b"AIFZ":
        raise RuntimeError(f"Réponse {reply!r}, firmware AIFZ attendu")
    if reply[4]:
        raise RuntimeError("Échec de l'initialisation AIfES")

    payload = image.tobytes()
    if port.write(payload) != len(payload):
        raise RuntimeError("Image UART incomplète")
    status, predicted = recv_exact(port, 2)
    if status:
        raise RuntimeError(f"Échec d'inférence ZedBoard, code {status}")
    if predicted >= 10:
        raise RuntimeError(f"Classe UART invalide : {predicted}")
    return predicted


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", required=True)
    parser.add_argument("--count", type=int, default=100)
    parser.add_argument("--x", default="MNIST_xtest_NN_C2_16_10.npy")
    parser.add_argument("--y", default="MNIST_ytest_NN_C2_16_10.npy")
    parser.add_argument("--report", type=Path)
    args = parser.parse_args()

    images = np.load(args.x, mmap_mode="r", allow_pickle=False)
    labels = np.load(args.y, mmap_mode="r", allow_pickle=False)
    if (images.ndim < 2 or np.prod(images.shape[1:]) != 784
            or labels.shape != (len(images), 10)):
        parser.error("Fichiers attendus : 784 pixels et un label one-hot par image")
    if not 1 <= args.count <= len(images):
        parser.error(f"--count doit être compris entre 1 et {len(images)}")

    x = images[:args.count].reshape(args.count, 784).astype("<f4")
    if not np.isfinite(x).all() or x.min() < 0.0 or x.max() > 1.0:
        parser.error("Le .npy d'entrée doit contenir les pixels normalisés à [0,1]")
    x -= np.float32(0.5)
    expected = labels[:args.count].argmax(axis=1)
    rows = []
    correct = 0

    print(f"ZedBoard F32 hybride | {args.port} | {args.count} images", flush=True)
    try:
        with serial.Serial(args.port, 115200, timeout=8, write_timeout=10) as port:
            port.reset_input_buffer()
            for i, (image, label) in enumerate(zip(x, expected), 1):
                predicted = predict(port, image)
                label = int(label)
                correct += int(predicted == label)
                rows.append({"index": i - 1, "expected": label, "predicted": predicted})
                print(f"{i:3d}/{args.count} attendu={label} prédit={predicted} "
                      f"accuracy={correct / i:.2%}", flush=True)
    except (RuntimeError, serial.SerialException) as exc:
        parser.exit(1, f"Après {len(rows)}/{args.count} images : {exc}. "
                       "Relance l'ELF avant de réessayer.\n")

    date = datetime.now(timezone.utc)
    report = args.report or Path(f"test-zedboard-{date:%Y%m%dT%H%M%SZ}.json")
    report.write_text(json.dumps({
        "utc": date.isoformat(),
        "backend": "ZedBoard AIfES F32, 5 couches denses FPGA",
        "samples": args.count,
        "correct": correct,
        "accuracy": correct / args.count,
        "preprocessing": "float32(x_npy) - 0.5",
        "rows": rows,
    }, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    print(f"FINAL : {correct}/{args.count} ({correct / args.count:.2%})")
    print(f"Rapport : {report}")


if __name__ == "__main__":
    main()
