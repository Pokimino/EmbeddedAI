# AIfES Q7 sur STM32L4R9

Pour passer de Cube.AI à AIfES, je suis reparti des paramètres du même TFLite. Le notebook contient l’export Keras/TFLite et l’essai du convertisseur AIfES F32 du cours. Les 574 080 poids et 970 biais prennent 2 300 200 octets en F32 et la Flash interne fait 2 Mio. En Q7, les poids sur 8 bits et les biais sur 32 bits prennent 577 960 octets. Je peux ainsi garder les cinq couches denses, quatre ReLU et la softmax sur STM32. [Notebook](../emnist.ipynb)

La calibration utilise 4 096 images du jeu d’entraînement avec la graine 42. Chaque échelle Q7 a un décalage `s` et un point zéro `z`, avec `x ≈ (q - z) × 2^(-s)`. Les produits sont accumulés en 32 bits, puis le résultat est remis à l’échelle pour le tenseur suivant. [Provenance du modèle, calibration et révision AIfES](../aifes_artifacts/manifest.json)

## Les trois niveaux du code AIfES

Pour comprendre où changer le calcul d’une couche dense, j’ai suivi l’appel depuis le modèle jusqu’à la multiplication matrice-vecteur.

1. `aimodel_t` relie les couches du graphe. Chaque `ailayer_t` donne accès à son résultat et à ses fonctions `forward` et `backward`. [Structures AIfES](../EMBEDDED/AIfES/core/aifes_core.h)
2. Le `forward` de la couche dense récupère les tenseurs d’entrée, de poids et de biais. Il les transmet à la fonction `linear` de la couche. [Couche dense](../EMBEDDED/AIfES/basic/base/ailayer/ailayer_dense.c)
3. Sur STM32, `ailayer_dense_wt_q7_default` sélectionne le noyau `aimath_q7_default_linear32_bt`, avec les poids rangés par sortie. Sur ZedBoard, j’ai utilisé ce même point d’entrée pour brancher le pilote FPGA sur le modèle F32. [Constructeurs des couches](../EMBEDDED/AIfES/basic/default/ailayer/ailayer_dense_default.c)

Le code du modèle instancie les couches et appelle `aialgo_compile_model`. Il calcule ensuite l’espace de travail avant de planifier la mémoire d’inférence. Le firmware réserve un tampon de 4 096 octets alignés. La compilation du modèle sur PC donne un besoin de 1 588 octets. L’application STM32 fait aussi un autotest sur la première image de MNIST au démarrage avant de recevoir les images par UART. [Code du modèle](../EMBEDDED/Core/Src/mnist_aifes.c) · [Application STM32](../EMBEDDED/Core/Src/app_aifes.c)

## Test sur carte

Importer `EMBEDDED` comme projet STM32CubeIDE existant et flasher le firmware. Le point d’entrée est `main.c`. En cas de régénération avec CubeMX, garder les sources applicatives du dépôt.

Depuis la racine du dépôt, installer NumPy et pySerial et repérer le port série. Remplacer `COM5` par le port utilisé, par exemple `/dev/cu.usbmodem…` sur macOS. Fermer le terminal série avant de lancer le script.

```sh
python -m pip install numpy pyserial
python -m serial.tools.list_ports
python -u Connection_AIfES.py --port COM5 --count 100
```

Le client attend la signature `AIF7`, vérifie les empreintes des deux NPY et envoie 784 pixels F32 centrés. J’ai obtenu **100 bonnes classes sur les 100 premières images**. Pour ces 100 réponses, les dix scores Q7 reçus coïncident aussi avec la référence C sur PC. [Journal UART du STM32](../test-aifes-20261113T132407Z.json)

Sur les 10 000 images du jeu de test sur PC, le F32 centré donne 97,80 % et le Q7 97,83 %. Le test sur carte couvre les premières images de ce jeu. [Détail de la comparaison](../aifes_artifacts/numerical_validation.json)

## Vérifier et régénérer depuis les sources

Sur Linux ou macOS avec un compilateur C, ce script recompile le moteur AIfES. Il compare les 100 000 scores calculés sur PC aux [scores de référence](../aifes_q7_expected.npy), puis vérifie ceux des 100 trames STM32 publiées.

```sh
python -m pip install numpy
python tools/verify_aifes_q7.py
```

Pour régénérer les poids F32 de la ZedBoard, le script lit le TFLite et compare le fichier C produit au fichier embarqué.

```sh
python -m pip install tflite==2.18.0
python tools/export_mnist_weights.py --out ../EmbeddedAI-weights
```

Pour obtenir aussi les poids Q7, utiliser les outils AIfES à la révision du manifeste et le jeu MNIST à empreinte connue. Le fichier public MNIST distribué par Keras correspond à cette empreinte.

```sh
python -m pip install "https://raw.githubusercontent.com/Fraunhofer-IMS/AIfES_for_Arduino/ef23a8d674f05c10d095520122c7a724f123e16e/etc/python/aifes_tools.zip"
python -c "from urllib.request import urlretrieve; urlretrieve('https://storage.googleapis.com/tensorflow/tf-keras-datasets/mnist.npz', '../mnist.npz')"
python tools/export_mnist_weights.py --out ../EmbeddedAI-weights --mnist ../mnist.npz
```
