# AIfES Q7 sur STM32L4R9

Le [notebook d’entraînement](../emnist.ipynb) contient l’export Keras/TFLite et l’essai du convertisseur AIfES F32 présenté dans le cours. Le firmware Q7 utilise les paramètres du TFLite versionné. La calibration Q7 est effectuée sur 4 096 images du jeu **d’entraînement**, avec la graine 42. La révision AIfES et les empreintes des fichiers sont conservées dans le [manifeste](../aifes_artifacts/manifest.json).

Les 574 080 poids et 970 biais occupent **2 300 200 octets en F32**, au-delà des **2 Mio de Flash interne** du STM32L4R9. En Q7, les poids sur 8 bits et les biais sur 32 bits occupent **577 960 octets**, presque quatre fois moins. Le modèle garde les cinq couches denses, quatre ReLU et la softmax. Le Q7 utilise un décalage `s` et un point zéro `z`. La reconstruction suit `x ≈ (q - z) × 2^(-s)`. Les produits sont accumulés en 32 bits, puis remis à l’échelle pour le tenseur suivant.

## Les trois niveaux du code AIfES

| Niveau du cours | Rôle dans le projet |
|---|---|
| Interface commune | `ailayer_t` et `aimodel_t` relient les couches. La couche expose notamment ses pointeurs `forward` et `backward` ainsi que le tenseur `result`. [Structures AIfES](../EMBEDDED/AIfES/core/aifes_core.h) |
| Couche générique | Le `forward` de la couche dense récupère les tenseurs d’entrée, de poids et de biais, puis appelle son pointeur `linear`. [Couche dense](../EMBEDDED/AIfES/basic/base/ailayer/ailayer_dense.c) |
| Implémentation de calcul | `ailayer_dense_wt_q7_default` sélectionne `aimath_q7_default_linear32_bt` pour les poids stockés par sortie. En F32 sur Zynq, le même point d’entrée sélectionne le calcul ARM ou le pilote du FPGA. [Constructeurs des couches](../EMBEDDED/AIfES/basic/default/ailayer/ailayer_dense_default.c) |

[Le code du modèle](../EMBEDDED/Core/Src/mnist_aifes.c) instancie les couches, compile le graphe avec `aialgo_compile_model`, calcule l’espace de travail, puis planifie la mémoire avant l’inférence. Le firmware réserve 4 096 octets alignés pour cet espace. Le modèle compilé sur PC demande 1 588 octets. [L’application](../EMBEDDED/Core/Src/app_aifes.c) exécute un autotest sur la première image MNIST au démarrage et renvoie un statut avec chaque échange UART.

## Test sur carte

Importer `EMBEDDED` comme projet STM32CubeIDE existant, construire et flasher les sources versionnées. L’entrée du firmware se trouve dans `main.c`. Pour retrouver la configuration validée, conserver ces sources applicatives lors d’un éventuel passage dans CubeMX.

Depuis la racine du dépôt, dans un environnement Python avec `numpy` et `pyserial` :

```sh
python -m pip install numpy pyserial
python -m serial.tools.list_ports
python -u Connection_AIfES.py --port COM5 --count 100
```

Remplacer `COM5` par le port détecté, par exemple `/dev/cu.usbmodem…` sur macOS. Libérer le port série avant le test. Le client reconnaît la signature `AIF7`, vérifie les empreintes des deux NPY et envoie 784 pixels F32 centrés. Il compare le label et les dix scores de chaque trame à la référence Q7 versionnée.

Le [test sur carte](../test-aifes-20261113T132407Z.json) a donné **100/100 classes correctes et 100/100 comparaisons exactes des dix scores**. La [validation PC](../aifes_artifacts/numerical_validation.json) couvre les 10 000 images MNIST. Elle donne **97,80 %** en F32 centré et **97,83 %** en Q7. L’audit a recompilé le C versionné et retrouvé les 100 000 scores [de référence Q7](../aifes_q7_expected.npy), ainsi que ces exactitudes par classe.

## Vérifier et régénérer depuis les sources

Sur Linux ou macOS avec un compilateur C, le script recompile le moteur AIfES et vérifie les **10 000 vecteurs Q7** et les **100 trames STM32** du rapport.

```sh
python -m pip install numpy
python tools/verify_aifes_q7.py
```

Pour retrouver les paramètres C F32 de la ZedBoard, installer le lecteur de format TFLite et lancer l’export dans un dossier de travail. Le script lit le TFLite versionné et compare son résultat au fichier de poids embarqué.

```sh
python -m pip install tflite==2.18.0
python tools/export_mnist_weights.py --out ../EmbeddedAI-weights
```

Pour régénérer aussi le Q7, ajouter les outils AIfES à la révision du [manifeste](../aifes_artifacts/manifest.json) et fournir le jeu MNIST à empreinte connue. Le fichier public MNIST distribué par Keras correspond à cette empreinte.

```sh
python -m pip install "https://raw.githubusercontent.com/Fraunhofer-IMS/AIfES_for_Arduino/ef23a8d674f05c10d095520122c7a724f123e16e/etc/python/aifes_tools.zip"
python -c "from urllib.request import urlretrieve; urlretrieve('https://storage.googleapis.com/tensorflow/tf-keras-datasets/mnist.npz', '../mnist.npz')"
python tools/export_mnist_weights.py --out ../EmbeddedAI-weights --mnist ../mnist.npz
```
