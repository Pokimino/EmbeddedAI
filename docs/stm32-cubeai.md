# STM32Cube.AI dans CubeIDE

Les pages 23 à 31 et 38 à 40 du support `EmbeddedAI.pdf` présentent la chaîne MNIST, de l’import Keras à l’échange UART. Le dépôt conserve deux générations successives pour la STM32L4R9 Discovery.

| Génération | Entrée et modèle | Rapport Cube.AI |
|---|---|---|
| CNN du cours | `MNIST_NN_C2_16_10.h5`. Entrée F32 `1×28×28×1`, Conv2D à deux filtres, MaxPooling, dense 16 avec ReLU, puis dense 10 avec softmax. | 6 478 paramètres, 25 912 octets de poids, 3 868 octets d’activations, 23 874 MACC. [Rapport `minst`](../EMBEDDED/X-CUBE-AI/App/minst_generate_report.txt) |
| MLP utilisé ensuite | `5dense-mnist-10class-finetuned.tflite`. Entrée F32 `1×784`, cinq couches denses. | 575 050 paramètres, 607 528 octets de poids compressés, 5 184 octets d’activations, 576 160 MACC selon l’outil. [Rapport `mnist`](../EMBEDDED/X-CUBE-AI/App/mnist_generate_report.txt) |

Le modèle H5 fourni par le cours et le TFLite versionné ont chacun le MD5 indiqué dans leur rapport de génération. Le TFLite provient du [notebook `emnist.ipynb`](../emnist.ipynb), qui charge **MNIST**. Pour le MLP, X-CUBE-AI 10.2.0 utilise la compression `Low` et des tables `lut8_float` pour trois couches. Le code conserve ses entrées et sorties F32. Les 618 754 octets de Flash et 8 164 octets de RAM du rapport sont des estimations pour le moteur et le réseau. Les totaux du firmware complet se lisent au lien.

## Identifier le bon firmware

| État Git | Application démarrée dans `main.c` | Usage |
|---|---|---|
| `566285c` | `MX_X_CUBE_AI_Init`, puis `MX_X_CUBE_AI_Process` | Première génération Cube.AI pour le CNN du cours. [Historique](https://github.com/Pokimino/EmbeddedAI/commit/566285c) |
| `86473bf` | Mêmes points d’entrée, réseau `mnist` régénéré pour le MLP | Rejouer la référence UART historique. [Commit et log](https://github.com/Pokimino/EmbeddedAI/commit/86473bf) |
| Version actuelle | `APP_AIFES_Init`, puis `APP_AIFES_Process` | Utiliser le [test Q7](stm32-aifes.md). |

Le firmware Cube.AI initialise le réseau avec `ai_mnist_create_and_init`, reçoit 784 pixels F32 little-endian sur USART2, appelle `ai_mnist_run`, puis envoie les dix scores convertis en octets par multiplication par 255. Le PC décode ces octets et compare l’argmax au label. La [trace du MLP](../test-stm32-actuel.log) contient 100 évaluations, dont **97 correctes**. Les trois erreurs se situent aux indices 33, 49 et 65 à partir de zéro, et les 100 labels correspondent aux fichiers MNIST du dépôt.

La page 23 du cours représente dix scores F32 sur UART, soit **40 octets**. Le fichier d’appui `code-post-process.txt` fourni avec le cours envoie, comme le firmware historique, **10 octets**. L’audit a vérifié que la fonction de traitement de sortie versionnée correspond à cet extrait fourni. Un retour UART de 40 octets demande une adaptation du C et du lecteur Python si cette interprétation de la diapo est retenue pour le rendu.

Le rapport du CNN atteste l’import et la génération du code. L’audit a relié un ELF depuis la révision CNN et évalué le H5 sur PC avec les 10 000 images du dépôt, avec **9 635 classes correctes**. Une trace UART propre au CNN permettrait de documenter son exécution sur carte.

## Rejouer les essais Cube.AI

Depuis la racine du dépôt, créer la copie correspondant au firmware voulu. Pour le CNN du cours :

```sh
git worktree add --detach ../EmbeddedAI-cubeai-cnn 566285c
```

1. Importer `../EmbeddedAI-cubeai-cnn/EMBEDDED` dans un espace de travail CubeIDE dédié. Construire les sources versionnées avec le runtime Cortex-M4 fourni, puis flasher. Le projet historique contient déjà le C généré du CNN.
2. Relancer le firmware et repérer le port série ST-LINK à **115200 bauds**. Utiliser le [client actuel](../Connection_STM32.py) depuis le dépôt principal et remplacer `COM5` par le port détecté.

```sh
python -m pip install numpy pyserial
python -m serial.tools.list_ports
python -u Connection_STM32.py --port COM5 --model cnn --firmware-ref 566285c --count 100 --report test-cubeai-cnn.json
```

Le rapport enregistre les dix octets de chaque réponse, la classe prédite et le label. Le modèle et la révision dans le JSON décrivent le firmware déclaré lors du lancement, puisque le protocole historique est commun au CNN et au MLP. Joindre le rapport avec la révision du firmware effectivement flashé.

Pour rejouer le MLP, créer la copie avec `git worktree add --detach ../EmbeddedAI-cubeai-mlp 86473bf`, la construire dans CubeIDE puis utiliser `--model mlp --firmware-ref 86473bf` avec le client. Le script transmet les pixels du jeu de test sans centrage dans les deux cas.

Pour refaire un import dans CubeMX, sélectionner X-CUBE-AI 10.2.0 et **Application Template**, reprendre le modèle approprié, puis resélectionner les deux NPY comme données de validation. Les chemins de l’IOC historique proviennent du poste d’origine. Pour le CNN, utiliser le H5 fourni avec le cours.

La comparaison de précision entre ce log et le Q7 cumule le changement de moteur, de représentation et de prétraitement. Sur PC, le MLP F32 donne aussi 97/100 sans centrage et 100/100 avec centrage sur ces 100 images. Une comparaison numérique contrôlée utilise le même lot et le même centrage. [Analyse des résultats](analyse.md)
