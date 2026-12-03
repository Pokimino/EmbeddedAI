# STM32Cube.AI dans CubeIDE

J’ai commencé avec le CNN Keras du cours, en suivant l’import et la génération C des pages 23 à 31 de `EmbeddedAI.pdf`. J’ai ensuite importé le MLP TFLite sur la même STM32L4R9 Discovery pour l’essai UART des pages 38 à 40.

| Modèle | Entrée et couches | Chiffres de Cube.AI |
|---|---|---|
| CNN `MNIST_NN_C2_16_10.h5` | F32 `1×28×28×1`, Conv2D à deux filtres, MaxPooling, dense 16 avec ReLU, puis dense 10 avec softmax | 6 478 paramètres, 25 912 octets de poids, 3 868 octets d’activations, 23 874 MACC. [Rapport CNN](../EMBEDDED/X-CUBE-AI/App/minst_generate_report.txt) |
| MLP `5dense-mnist-10class-finetuned.tflite` | F32 `1×784`, cinq couches denses | 575 050 paramètres, 607 528 octets de poids compressés, 5 184 octets d’activations, 576 160 MACC selon Cube.AI. [Rapport MLP](../EMBEDDED/X-CUBE-AI/App/mnist_generate_report.txt) |

Le H5 du cours et le TFLite ont chacun le MD5 indiqué dans leur rapport d’import. Le TFLite vient de `emnist.ipynb`, qui charge MNIST. Pour le MLP, Cube.AI 10.2.0 utilise la compression `Low` et des tables `lut8_float` pour trois couches. Les entrées et les sorties restent en F32. Les 618 754 octets de Flash et 8 164 octets de RAM du rapport concernent le moteur et le réseau. [Notebook](../emnist.ipynb) · [Taille du firmware complet](validation.md#mémoire-des-firmwares-stm32)

## Identifier le bon firmware

| Révision Git | Ce que lance `main.c` | Modèle |
|---|---|---|
| [`566285c`](https://github.com/Pokimino/EmbeddedAI/commit/566285c) | `MX_X_CUBE_AI_Init`, puis `MX_X_CUBE_AI_Process` | CNN du cours |
| [`86473bf`](https://github.com/Pokimino/EmbeddedAI/commit/86473bf) | Les mêmes fonctions, réseau `mnist` régénéré | MLP de l’essai UART |
| Dépôt actuel | `APP_AIFES_Init`, puis `APP_AIFES_Process` | [MLP AIfES Q7](stm32-aifes.md) |

## Mon essai UART

Le firmware Cube.AI initialise le réseau avec `ai_mnist_create_and_init`. Il reçoit les 784 pixels F32 little-endian sur USART2, appelle `ai_mnist_run` et renvoie les scores sur dix octets. Comme dans le `code-post-process.txt` du cours, chaque score est multiplié par 255 avant la conversion. La diapo 23 montre les dix scores F32, soit 40 octets. Le format utilisé ici est celui du code d’appui.

Côté PC, le script prend l’indice du score maximal et le compare au label. J’ai obtenu **97/100** avec le MLP sur les 100 premières images. Les trois erreurs correspondent aux indices 33, 49 et 65 à partir de zéro. [Trace du MLP sur STM32](../test-stm32-actuel.log)

Le firmware CNN de `566285c` a été recompilé. Sur PC, le H5 classe correctement **9 635 images sur 10 000**. Le test série propre à cette révision reste à faire.

## Rejouer les essais Cube.AI

Depuis la racine du dépôt, préparer la révision du CNN dans un dossier séparé.

```sh
git worktree add --detach ../EmbeddedAI-cubeai-cnn 566285c
```

1. Importer `../EmbeddedAI-cubeai-cnn/EMBEDDED` comme projet existant dans CubeIDE, puis compiler et flasher. Le projet contient le C généré et le runtime Cortex-M4.
2. Repérer le port ST-LINK à **115200 bauds**. Depuis le dépôt principal, remplacer `COM5` par le port détecté et lancer le client. [Client UART](../Connection_STM32.py)

```sh
python -m pip install numpy pyserial
python -m serial.tools.list_ports
python -u Connection_STM32.py --port COM5 --model cnn --firmware-ref 566285c --count 100 --report test-cubeai-cnn.json
```

Pour le MLP, créer la copie avec `git worktree add --detach ../EmbeddedAI-cubeai-mlp 86473bf`. Une fois ce firmware flashé, lancer le client avec `--model mlp --firmware-ref 86473bf`. Le JSON enregistre la révision déclarée à la commande, les dix octets reçus, la classe prédite et le label.

Pour refaire l’import, sélectionner X-CUBE-AI 10.2.0 dans CubeMX avec **Application Template**, reprendre le H5 du cours ou le TFLite du MLP, puis resélectionner les deux NPY comme données de validation. Les chemins de l’IOC historique viennent du poste sur lequel le projet a été généré.

Dans les deux essais Cube.AI, le client envoie les pixels avec leur normalisation d’origine dans `[0, 1]`. Sur le PC, le MLP F32 donne aussi 97/100 avec ces entrées et 100/100 avec centrage sur le même lot. Pour mesurer l’effet du Q7, j’utilise la comparaison F32/Q7 sur le jeu complet avec le même prétraitement. [Comparaison](analyse.md#pourquoi-deux-formats-numériques)
