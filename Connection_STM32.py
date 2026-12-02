"""Tester le firmware historique STM32Cube.AI sur USART2 à 115200 bauds."""

import argparse
from datetime import datetime, timezone
import json
from pathlib import Path

import numpy as np
import serial


REQUEST = b"\xab\x00"
ACKNOWLEDGEMENT = b"\xcd\x00"
PIXELS = 784
CLASSES = 10


def write_exact(port, payload):
    if port.write(payload) != len(payload):
        raise RuntimeError("Écriture UART incomplète.")


def synchronize_uart(port):
    for _ in range(5):
        # Le firmware Cube.AI reçoit deux octets avant de tester le premier.
        write_exact(port, REQUEST)
        reply = port.read(len(ACKNOWLEDGEMENT))
        if reply == ACKNOWLEDGEMENT:
            return
        if reply:
            raise RuntimeError(
                f"Réponse UART {reply!r}. Le firmware STM32Cube.AI historique est attendu."
            )
    raise TimeoutError("Aucune réponse du STM32. Vérifie le port et relance le firmware.")


def evaluate(port, images, labels):
    rows = []
    correct = 0
    for i, (image, label) in enumerate(zip(images, labels)):
        write_exact(port, image.tobytes())
        reply = port.read(CLASSES)
        if len(reply) != CLASSES:
            raise TimeoutError(f"Image {i} : {len(reply)}/{CLASSES} scores reçus.")
        predicted = int(np.frombuffer(reply, dtype=np.uint8).argmax())
        label = int(label)
        correct += int(predicted == label)
        rows.append({
            "index": i,
            "expected": label,
            "predicted": predicted,
            "scores_u8": list(reply),
        })
        print(f"{i + 1:3d}/{len(images)} attendu={label} prédit={predicted} "
              f"accuracy={correct / (i + 1):.2%}", flush=True)
    return rows, correct


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", default="/dev/cu.usbmodem1203", help="Port série ST-LINK.")
    parser.add_argument("--count", type=int, default=100)
    parser.add_argument("--x", default="MNIST_xtest_NN_C2_16_10.npy")
    parser.add_argument("--y", default="MNIST_ytest_NN_C2_16_10.npy")
    parser.add_argument("--model", choices=("cnn", "mlp"), default="mlp",
                        help="Modèle déclaré du firmware chargé.")
    parser.add_argument("--firmware-ref", help="Révision Git déclarée du firmware chargé.")
    parser.add_argument("--report", type=Path)
    args = parser.parse_args()

    images = np.load(args.x, mmap_mode="r", allow_pickle=False)
    labels = np.load(args.y, mmap_mode="r", allow_pickle=False)
    if (images.ndim < 2 or np.prod(images.shape[1:]) != PIXELS
            or labels.shape != (len(images), CLASSES)):
        parser.error("Jeu de test attendu : 784 pixels et un label one-hot par image.")
    if not 1 <= args.count <= len(images):
        parser.error(f"--count doit être compris entre 1 et {len(images)}.")
    images = images[:args.count].reshape(args.count, PIXELS).astype("<f4")
    if not np.isfinite(images).all() or images.min() < 0 or images.max() > 1:
        parser.error("Les pixels du fichier .npy doivent déjà être normalisés à [0,1].")
    labels = labels[:args.count].argmax(axis=1)

    try:
        with serial.Serial(args.port, 115200, timeout=1, write_timeout=10) as port:
            port.reset_input_buffer()
            synchronize_uart(port)
            rows, correct = evaluate(port, images, labels)
    except (RuntimeError, OSError) as exc:
        parser.exit(1, f"Test STM32Cube.AI interrompu : {exc}\n")

    date = datetime.now(timezone.utc)
    report = args.report or Path(f"test-cubeai-{args.model}-{date:%Y%m%dT%H%M%SZ}.json")
    report.write_text(json.dumps({
        "utc": date.isoformat(),
        "backend": "STM32Cube.AI",
        "model_declared": args.model,
        "firmware_ref_declared": args.firmware_ref,
        "samples": len(rows),
        "correct": correct,
        "accuracy": correct / len(rows),
        "preprocessing": "float32(x_npy), sans centrage",
        "uart_output": "10 scores uint8",
        "rows": rows,
    }, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"FINAL : {correct}/{len(rows)} ({correct / len(rows):.2%})")
    print(f"Rapport : {report}")


if __name__ == "__main__":
    main()
