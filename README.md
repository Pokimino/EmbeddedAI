# EmbeddedAI — MNIST sur STM32 et ZedBoard

Projet d’IA embarquée de Youssef Zaimi (Pokimino) à Mines Saint-Étienne. J’ai commencé par le CNN du cours dans STM32Cube.AI, puis déployé un MLP sur STM32L4R9. J’ai repris ce MLP en Q7 avec AIfES sur le STM32, puis en F32 sur une ZedBoard pour déporter ses couches denses dans le FPGA.

[English](docs/overview-en.md) · [Validation](docs/validation.md) · [Analyse](docs/analyse.md)

## Architecture ARM–FPGA

Sur le Zynq-7020, le Cortex-A9 exécute AIfES, les ReLU et la softmax. Pour les couches denses, le pilote C remplit la BRAM puis lance le calcul. Le même moteur SystemVerilog traite **jusqu’à huit sorties F32 en parallèle** dans chacune des cinq couches.

```mermaid
flowchart LR
    PC["PC · images MNIST"] <-->|UART| PS["Cortex-A9 · AIfES"]
    PS <-->|AXI-Lite · commande et statut| PL["FPGA · moteur dense 8 voies"]
    PS <-->|AXI BRAM · port A| RAM["BRAM · 32 Kio"]
    PL <-->|port B| RAM
```

Le moteur s’appuie sur les IP AMD pour l’addition et la multiplication F32. Le choix du calcul ARM ou FPGA se fait au niveau de la fonction `linear` d’AIfES. [RTL et bancs de simulation](FPGA/vivado/AiEfs/AiEfs.srcs/) · [IP AXI/BRAM](FPGA/vivado/ip_repo/dense_tile_ip_1_0/) · [Pilote C](FPGA/vitis/aifes_arm/src/dense_tile_bram.c)

## Résultats

| Déploiement | Résultat et preuve |
|---|---|
| STM32Cube.AI, CNN du cours | H5 importé et firmware construit. **96,35 % sur 10 000 images sur PC**. [Génération CNN](EMBEDDED/X-CUBE-AI/App/minst_generate_report.txt) |
| STM32Cube.AI, MLP compressé | **97/100** classifications sur STM32 par UART. [Log de l’essai sur carte](test-stm32-actuel.log) |
| AIfES Q7, même MLP sur STM32 | **100/100** sur carte, avec accord exact des dix scores par image avec la référence C. Les paramètres passent de **2,30 Mo en F32 à 0,58 Mo en Q7**. [Rapport UART](test-aifes-20261113T132407Z.json) |
| AIfES F32, même MLP sur ZedBoard | **31,260 ms ARM seul**, **276,767 ms ARM + FPGA**. Les deux modes traitent la même image, hors UART, sur 20 répétitions chacun. [Benchmark sur carte](docs/benchmark-zedboard.txt). **100/100** sur les 100 premières images par UART. [Copie du rapport UART](docs/preuves/test-zedboard-20261130T151737Z-copie.json) |

En mode hybride, l’ARM charge la BRAM **122 fois par image**, pour **2,59 Mo d’écritures**. Cette boucle prend **94,5 %** du temps profilé et explique pourquoi l’inférence hybride est plus lente sur ce design. [Détail des mesures](docs/analyse.md#comparaison-arm-seul-et-arm--fpga-sur-la-zedboard)

## Reproduire le projet

1. Construire le CNN ou le MLP avec CubeIDE et lancer le test série. [STM32Cube.AI](docs/stm32-cubeai.md)
2. Flasher le firmware Q7 ou refaire les vérifications sur PC. [AIfES sur STM32](docs/stm32-aifes.md)
3. Reconstruire le design Vivado et lancer le test BRAM ou le benchmark dans Vitis. [ZedBoard](docs/reproduction-fpga.md)

Le MLP suit l’architecture **784 → 512 → 256 → 128 → 64 → 10**. Les deux versions AIfES utilisent le même modèle entraîné. [TFLite](aifes_artifacts/5dense-mnist-10class-finetuned.tflite) · [Script de conversion](tools/export_mnist_weights.py)
