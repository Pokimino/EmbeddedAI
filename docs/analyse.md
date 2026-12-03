# Mes choix sur STM32 et ZedBoard

## Du CNN du cours au MLP embarqué

J’ai commencé par importer le CNN du cours dans Cube.AI et générer son code C. Ensuite, j’ai importé le MLP et je l’ai testé sur le STM32 en envoyant les images par UART. C’est ce deuxième firmware qui donne 97 bonnes réponses sur les 100 premières images, avec les pixels restés dans `[0, 1]`. Quand je suis passé à AIfES, j’ai gardé le MLP et repris le centrage du notebook, qui soustrait 0,5 aux pixels déjà normalisés. [Imports et essai UART](stm32-cubeai.md)

## Pourquoi deux formats numériques

Pour passer le MLP dans AIfES sur STM32, j’ai d’abord regardé la taille des paramètres. Les 574 080 poids et 970 biais occupent **2 300 200 octets en F32**. La Flash interne fait 2 Mio. En Q7, avec les poids sur 8 bits et les biais sur 32 bits, les mêmes couches demandent **577 960 octets**. C’est ce qui m’a fait choisir le Q7 sur STM32. La calibration s’appuie sur 4 096 images du jeu d’entraînement. [Paramètres de conversion](../aifes_artifacts/manifest.json)

Sur les firmwares complets compilés, le gain de Flash est de 5,6 % par rapport au MLP Cube.AI déjà compressé. Je passe de 655 432 à 618 644 octets de Flash. La RAM statique avec réserve passe de 14 440 à 16 300 octets. La comparaison d’environ 4× porte sur les paramètres F32 bruts et les paramètres Q7. [Mesures mémoire](validation.md#mémoire-des-firmwares-stm32)

J’ai gardé le F32 sur ZedBoard. Les poids tiennent en DDR et je peux mesurer les deux chemins à partir du même modèle, avec les mêmes entrées et les mêmes poids.

Sur PC, avec le même centrage, le F32 donne **9 780/10 000** et le Q7 **9 783/10 000**. Les deux formats donnent la même classe sur 9 962 images. Le résultat m’intéressait surtout pour vérifier que je pouvais réduire la mémoire en gardant une précision proche. En F32 avec les pixels non centrés, le total descend à 8 994/10 000. Le prétraitement a donc un effet bien visible. [Comparaison PC](../aifes_artifacts/numerical_validation.json)

Le notebook affiche 97,77 % sur son jeu rééquilibré à 8 920 images. La comparaison F32/Q7 ci-dessus reprend les 10 000 images du jeu de test MNIST. Pour l’essai sur STM32, j’ai pris les 100 premières. La carte a renvoyé les 100 bonnes classes et les mêmes scores Q7 que la référence C sur PC. [Notebook](../emnist.ipynb) · [Trace STM32](../test-aifes-20261113T132407Z.json)

## Quel calcul déporter

Mon point de départ était le calcul d’un neurone, `y[j] = somme_i(x[i] × W[i][j]) + biais[j]`. J’ai testé les IP d’addition et de multiplication F32, puis leur enchaînement dans `neuron_f32`. Avec la couche 2×2, j’ai pu vérifier en plus que l’ARM écrivait les bonnes valeurs dans les registres de l’IP et relisait les deux sorties attendues, 3,0 et 5,5. [Programme du test 2×2](../FPGA/vitis/examples/dense_f32_axi_test.c)

J’ai ensuite repris le même neurone pour une couche de 784 entrées et 512 sorties. Je voulais vérifier que la logique parcourait tous les poids jusqu’à la dernière sortie. Le banc XSim a validé les 512 sorties en **80,36 ms simulées** à 100 MHz. Cette couche seule, avec les poids et la mémoire du banc, prenait déjà plus de temps que les **31,276 ms** mesurées pour le MLP complet sur ARM. Avec un neurone réutilisé à chaque sortie, il faut attendre le résultat F32 avant de poursuivre l’accumulation. C’est ce qui m’a amené à travailler sur plusieurs sorties à la fois. [Bancs de simulation](../FPGA/vivado/AiEfs/AiEfs.srcs/sim_1/new/)

J’ai retenu huit neurones en parallèle. Ils lisent la même entrée `x[i]` et chacun avance avec ses propres poids. Le moteur garde l’ordre des produits et ajoute le biais à la fin, comme le calcul F32 d’AIfES. D’après les synthèses du multiplicateur et de l’additionneur, je comptais quatre DSP par neurone. Vivado donne **32 DSP sur 220** pour le design final routé. Pour la dernière couche, les dix sorties passent en deux groupes de huit et deux. Le banc du moteur couvre ce groupe partiel. [Utilisation et timing](validation.md#implémentation-fpga-finale)

La première couche représente **401 408 MAC sur 574 080**, soit 69,9 % des MAC du réseau. Pour garder l’enchaînement des couches d’AIfES, j’ai branché `dense_tile_linear` à la place du calcul linéaire via le pointeur `linear` d’AIfES. Le pilote charge le tampon, commande le moteur et recopie les sorties dans le tenseur. AIfES continue à enchaîner les couches, les ReLU et la softmax sur l’ARM. [Intégration AIfES](../FPGA/vitis/aifes_arm/src/mnist_f32.c) · [Pilote](../FPGA/vitis/aifes_arm/src/dense_tile_bram.c)

Sur carte, j’ai repris les valeurs du test 2×2 pour vérifier la BRAM partagée. Les deux résultats étaient toujours 3,0 et 5,5. Sur la première image MNIST, les deux modes ont trouvé la classe 7 et les 122 groupes FPGA se sont terminés. L’écart maximal affiché sur les dix scores était de zéro millionième. Le test UART a ensuite renvoyé les **100 bonnes classes sur les 100 premières images**. Sur le PC, le même F32 donne 100/100 sur ce lot, 975/1 000 sur les mille premières et 9 780/10 000 sur le jeu complet. [Essais sur carte](validation.md)

## Pourquoi une BRAM partagée avant un DMA

J’ai commencé avec deux ports de BRAM pour vérifier le trajet des données entre le Cortex-A9 et le moteur. L’ARM écrit par le port A, le moteur travaille par le port B et AXI-Lite sert à régler les dimensions et à lancer le calcul. Les seuls poids de la première couche occupent 1 605 632 octets. L’idée est donc de charger les poids d’un groupe de sorties à la fois.

Pour 784 entrées, j’écris huit biais, puis un pixel et huit poids par entrée. Le tampon prend `4 × (8 + 9 × 784) = 28 256` octets dans les 32 Kio de BRAM. Les résultats commencent à l’offset `0x7000`. L’ARM recharge les entrées à chaque groupe et complète avec des zéros quand il reste moins de huit sorties.

| Couche | MAC utiles | Groupes de 8 | Octets écrits dans le tampon |
|---|---:|---:|---:|
| 784 → 512 | 401 408 | 64 | 1 808 384 |
| 512 → 256 | 131 072 | 32 | 590 848 |
| 256 → 128 | 32 768 | 16 | 147 968 |
| 128 → 64 | 8 192 | 8 | 37 120 |
| 64 → 10 | 640 | 2 | 4 672 |
| **Total par image** | **574 080** | **122** | **2 588 992** |

Pour retrouver ce volume, je compte `4 × (8 + 9 × n_in) × ceil(n_out / 8)` octets par couche. Le total correspond à 647 248 écritures de mots. Les transactions de commande et la lecture des résultats viennent s’y ajouter. [Disposition du tampon et registres](reproduction-fpga.md)

## Comparaison ARM seul et ARM + FPGA sur la ZedBoard

Pour comparer les temps, j’ai lancé les deux chemins dans le même exécutable Vitis sur la première image MNIST, de classe 7. Après une chauffe par mode, le programme fait 20 mesures de chaque côté. Le chrono est pris sur le compteur global du Cortex-A9 à 666 666 687 Hz, avec un diviseur de 1 et une compilation en `-O2`. Il couvre l’inférence hors initialisation et UART. À chaque passage hybride, je vérifie que les 122 groupes ont abouti et que les dix scores concordent avec les scores ARM à 0,0001 près.

| Chemin F32 | Moyenne | Minimum | Maximum |
|---|---:|---:|---:|
| ARM seul | 31,260 ms | 31,181 ms | 31,321 ms |
| ARM + FPGA | 276,767 ms | 276,744 ms | 276,816 ms |

Avec le FPGA, l’inférence prend **8,85 fois plus de temps** sur cet essai. Je me suis demandé si je perdais surtout du temps à attendre le moteur ou à lui préparer les données. J’ai donc séparé les temps sur cinq inférences instrumentées. [Sortie du benchmark](benchmark-zedboard.txt)

| Poste | Temps moyen | Part du total instrumenté |
|---|---:|---:|
| Chargement de la BRAM | 261,771 ms | 94,53 % |
| Commande et attente de `DONE` | 14,628 ms | 5,28 % |
| Lecture des résultats | 0,407 ms | 0,15 % |
| Reste, dont activations et coût de mesure | 0,102 ms | 0,04 % |
| **Total instrumenté** | **276,909 ms** | **100 %** |

Le chargement prend à lui seul 8,4 fois le temps de l’inférence sur ARM. Dans ce poste, je compte la lecture des poids en DDR, la préparation des mots et les écritures successives en BRAM. Le chrono autour de `DONE` couvre la commande et le polling en plus du calcul. Même si cette attente tombait à zéro, le gain sur le total hybride serait de l’ordre de 5,3 %. Les temps du log sont tronqués à la microseconde, d’où la microseconde d’écart entre le total et la somme des postes.

Je mesurerais d’abord le coût des écritures avec un tampon déjà préparé en DDR. Ça me donnerait une mesure du transfert à comparer au temps de la boucle entière. Ensuite, je testerais le transfert en rafale, par exemple avec un DMA, ou la réutilisation des entrées en BRAM entre deux groupes. Avec le reste du temps hybride actuel, il faudrait ramener le chargement à **environ 16 ms** pour rejoindre le temps ARM. Pour 2,59 Mo par image, ça donne un objectif d’environ **161 Mo/s** pour la préparation et la copie ensemble. La boucle actuelle est autour de **9,9 Mo/s** pour ces deux opérations.
