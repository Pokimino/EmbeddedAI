# EmbeddedAI — inférence MNIST sur STM32 et Zynq

Déploiement du même MLP entraîné sur STM32L4R9 et ZedBoard. Le modèle a cinq
couches denses `784 → 512 → 256 → 128 → 64 → 10`, quatre ReLU et une softmax.
Chaque image MNIST est aplatie en 784 valeurs et centrée avec
`pixel / 255 - 0,5`. Les couches et le modèle entraîné sont conservés lors
du portage. La version STM32 utilise AIfES Q7 et la référence Zynq
AIfES F32 sur Cortex-A9.

| Configuration | État de la validation |
|---|---|
| STM32L4R9, AIfES Q7 | 100/100 classifications correctes sur les 100 images testées par UART. Les dix scores Q7 correspondent à la référence C sur PC pour chacune. |
| ZedBoard, AIfES F32 sur Cortex-A9 | Première image MNIST reconnue sur carte. Référence de latence relevée : 31,276 ms par inférence, moyenne de 100 répétitions de cette image. |
| ZedBoard, bloc FPGA F32 `2 → 2` piloté par AXI-Lite | Résultats vérifiés sur carte : 3,0 et 5,5. |
| ZedBoard, AIfES F32 hybride sur ARM et FPGA | Test BRAM validé sur carte (3,0 et 5,5). Sur la première image, les chemins ARM et hybride donnent la classe 7 avec 122 groupes FPGA terminés. Le test UART de l'hybride donne 100/100 bonnes classes sur les 100 premières images MNIST. |

Les choix numériques, les décisions d'architecture et la méthode de
mesure sont détaillés dans [l'analyse technique](docs/analyse.md). La
[procédure FPGA](docs/reproduction-fpga.md) décrit les fichiers à
conserver, le câblage et le test Vitis.

Sur la ZedBoard, le benchmark de 20 inférences par mode donne **31,260 ms
sur ARM seul** et **276,767 ms en mode hybride**. L'hybride prend 8,85 fois
plus de temps. Le chargement de la BRAM représente 94,5 % du temps de
l'hybride dans la série instrumentée. [Log du benchmark](docs/benchmark-zedboard.txt)

## Test STM32

Construire et flasher le projet [EMBEDDED](EMBEDDED/) avec STM32CubeIDE.
Brancher le port série ST-LINK et, depuis la racine du dépôt, exécuter :

```sh
python -m pip install numpy pyserial
python -m serial.tools.list_ports
python -u Connection_AIfES.py --port /dev/cu.usbmodemXXXX --count 100
```

Remplacer le port par celui de la carte. Le script utilise les fichiers de
test MNIST du dépôt, affiche la classe attendue et la classe reçue et produit
un rapport JSON. Les paramètres de conversion figurent dans
[manifest.json](aifes_artifacts/manifest.json). Les mesures sur 10 000 images
du [rapport numérique](aifes_artifacts/numerical_validation.json) ont été
faites sur PC.

## Test ZedBoard

Les outils utilisés sont Vivado et Vitis Unified 2024.2. Le Cortex-A9 utilise
un domaine `standalone`. Le flot est **bitstream + XSA → plateforme Vitis →
application de test**, avec sortie UART à 115200 bauds. Les sources de cette
partie sont à placer sous `FPGA/` lors de l'import décrit dans la
[procédure de reproduction](docs/reproduction-fpga.md).

Une fois l'application UART chargée sur la ZedBoard, fermer le terminal
série et lancer le script Python depuis la racine du dépôt. Remplacer
`COM5` par le port de la carte.

```sh
python -m pip install numpy pyserial
python -m serial.tools.list_ports
python -u Connection_AIfES_ZedBoard.py --port COM5 --count 100
```

Le script centre les pixels déjà normalisés, envoie l'image à la carte et
compare la classe renvoyée au label MNIST. Les résultats sont conservés
dans `test-zedboard-*.json`.
