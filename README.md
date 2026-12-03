# EmbeddedAI — MNIST sur STM32 et ZedBoard

Projet d’IA embarquée de Youssef Zaimi (Pokimino) à Mines Saint-Étienne.

J’ai commencé sous CubeIDE avec le CNN du cours, puis j’ai porté le MLP sur STM32L4R9. Pour faire tenir ses paramètres en Flash avec AIfES, je suis passé au Q7. Sur ZedBoard, j’ai gardé le F32 et les mêmes poids pour comparer l’inférence sur Cortex-A9 à celle avec les couches denses sur le FPGA.

[English](docs/overview-en.md) · [Mes essais](docs/validation.md) · [Mes choix de conception](docs/analyse.md)

## Architecture ARM–FPGA

J’ai d’abord testé un neurone, puis une couche 2×2 commandée par AXI-Lite. Dans le montage final, le pilote C charge une BRAM à deux ports et lance le moteur SystemVerilog. Le moteur calcule **jusqu’à huit sorties F32 en parallèle** et sert aux cinq couches denses. Le Cortex-A9 enchaîne les couches AIfES et calcule les ReLU et la softmax.

```mermaid
flowchart LR
    PC["PC · images MNIST"] <-->|UART| PS["Cortex-A9 · AIfES"]
    PS <-->|AXI-Lite · commande et statut| PL["FPGA · moteur dense 8 voies"]
    PS <-->|AXI BRAM · port A| RAM["BRAM · 32 Kio"]
    PL <-->|port B| RAM
```

L’addition et la multiplication F32 utilisent les IP AMD. Dans AIfES, le pointeur `linear` de la couche dense permet de passer du calcul ARM au pilote FPGA. [RTL et bancs de simulation](FPGA/vivado/AiEfs/AiEfs.srcs/) · [IP AXI/BRAM](FPGA/vivado/ip_repo/dense_tile_ip_1_0/) · [Pilote C](FPGA/vitis/aifes_arm/src/dense_tile_bram.c)

## Résultats

| Essai | Résultat |
|---|---|
| CNN du cours dans STM32Cube.AI | H5 importé et firmware compilé. Sur PC, **96,35 % sur 10 000 images**. [Rapport Cube.AI](EMBEDDED/X-CUBE-AI/App/minst_generate_report.txt) |
| MLP dans STM32Cube.AI | **97/100** sur les 100 premières images envoyées au STM32. [Trace UART](test-stm32-actuel.log) |
| Même MLP en AIfES Q7 sur STM32 | **100/100** sur le même lot et dix scores par image identiques à la référence C sur PC. Paramètres de **2,30 Mo en F32 à 0,58 Mo en Q7**. [Trace UART](test-aifes-20261113T132407Z.json) |
| Même MLP en AIfES F32 sur ZedBoard | **31,260 ms sur ARM**, **276,767 ms avec le FPGA**. Une même image, 20 répétitions par mode et UART hors du chrono. [Benchmark](docs/benchmark-zedboard.txt) |

En déportant les couches denses, j’obtiens un temps d’inférence **8,85 fois plus long** sur le cas mesuré. J’ai séparé les temps de chargement, d’attente et de lecture pour comprendre l’écart. Le Cortex-A9 remplit la BRAM 122 fois par image et cette boucle prend **94,5 %** du temps profilé. C’est le transfert des données que je regarderais en premier pour la suite. [Détail des mesures](docs/analyse.md#comparaison-arm-seul-et-arm--fpga-sur-la-zedboard)

Le test UART séparé sur ZedBoard donne **100/100 sur les 100 premières images**. [Copie du rapport UART](docs/preuves/test-zedboard-20261130T151737Z-copie.json)

## Reproduire le projet

1. Construire le CNN ou le MLP avec CubeIDE et lancer le test série. [STM32Cube.AI](docs/stm32-cubeai.md)
2. Flasher le firmware Q7 ou refaire les vérifications sur PC. [AIfES sur STM32](docs/stm32-aifes.md)
3. Ouvrir le design Vivado et lancer le test BRAM ou le benchmark dans Vitis. [ZedBoard](docs/reproduction-fpga.md)

Le MLP suit l’architecture **784 → 512 → 256 → 128 → 64 → 10**. [Modèle TFLite](aifes_artifacts/5dense-mnist-10class-finetuned.tflite) · [Script de conversion](tools/export_mnist_weights.py)
