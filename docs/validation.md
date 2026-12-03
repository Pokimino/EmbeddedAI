# Mes essais et mes mesures

## STM32

Dans Cube.AI, j’ai importé le CNN du cours puis le MLP. Le code généré du CNN compile depuis `566285c` et le H5 donne 9 635 bonnes réponses sur 10 000 images sur PC. Le test UART de cette révision reste à faire. Pour le MLP, le journal est celui de mon essai sur carte avec `86473bf`, à 97/100. [Rapport CNN](../EMBEDDED/X-CUBE-AI/App/minst_generate_report.txt) · [Trace UART du MLP](../test-stm32-actuel.log) · [Révisions et procédure](stm32-cubeai.md)

En passant à AIfES, j’ai repris le même TFLite et le découpage en couches et noyaux présenté dans `ProjetAIfES.pdf` aux pages 2 à 10 et 12 à 13. Sur STM32, mon essai Q7 donne 100/100 sur les 100 premières images. La comparaison avec le C sur PC donne aussi les dix mêmes scores sur chaque trame. Le script de vérification recompile le C et compare les scores des 10 000 images sur PC avant de vérifier les trames STM32. [Trace Q7](../test-aifes-20261113T132407Z.json) · [Vérification PC](../tools/verify_aifes_q7.py) · [Chaîne de calcul AIfES](stm32-aifes.md#les-trois-niveaux-du-code-aifes) · [Export des poids](../tools/export_mnist_weights.py)

## Réponses UART par image

Les tailles s’appliquent à la réponse pour une image, une fois la liaison synchronisée.

| Firmware | Réponse | Taille |
|---|---|---:|
| [STM32Cube.AI](stm32-cubeai.md#mon-essai-uart) | Dix scores codés en octets, comme dans le code d’appui du cours | 10 octets |
| [AIfES Q7 sur STM32](stm32-aifes.md#test-sur-carte) | Un statut et dix scores codés en octets avec un décalage de 128 | 11 octets |
| [AIfES F32 hybride sur ZedBoard](reproduction-fpga.md#test-uart-avec-python) | Un statut et l’indice prédit | 2 octets |

## Mémoire des firmwares STM32

Les valeurs ci-dessous viennent des ELF reconstruits avec ARM GCC 12.2.1, newlib nano et les réglages Debug du dépôt. La Flash correspond à `text + data`. La RAM comprend `data + bss`, avec les 4 096 octets réservés au tas et à la pile.

| Firmware | Révision source | Flash | RAM statique et réserve |
|---|---|---:|---:|
| Cube.AI CNN | [566285c](https://github.com/Pokimino/EmbeddedAI/commit/566285c) | 76 748 octets | 12 280 octets |
| Cube.AI MLP | [86473bf](https://github.com/Pokimino/EmbeddedAI/commit/86473bf) | 655 432 octets | 14 440 octets |
| AIfES Q7 | [9601497](https://github.com/Pokimino/EmbeddedAI/commit/9601497) | 618 644 octets | 16 300 octets |

Le passage de Cube.AI au Q7 réduit la Flash du MLP d’environ 5,6 % avec ces réglages. Le MLP Cube.AI utilise déjà la compression `Low`. [Comparaison avec les paramètres F32 bruts](analyse.md#pourquoi-deux-formats-numériques)

## ZedBoard

J’ai avancé du neurone en simulation jusqu’aux cinq couches denses sur carte. Le banc de la couche séquentielle vérifie les 512 sorties et le banc du moteur à huit neurones couvre aussi la dernière couche avec un groupe de deux sorties. Les cinq bancs passent aussi dans Icarus avec des modèles comportementaux F32. [Bancs de simulation](../FPGA/vivado/AiEfs/AiEfs.srcs/sim_1/new/)

J’ai repris le test 2×2 pour vérifier la liaison entre l’ARM et la BRAM. J’ai obtenu à nouveau 3,0 et 5,5 sur la carte. Pour le benchmark complet, l’application compare la classe et les dix scores ARM/FPGA sur la première image et vérifie que les 122 groupes ont abouti. [Programme du premier test AXI-Lite](../FPGA/vitis/examples/dense_f32_axi_test.c) · [Test BRAM](../FPGA/vitis/dense_tile_bram_test/) · [Journal du benchmark](benchmark-zedboard.txt)

Le 30 novembre 2026, j’ai aussi envoyé les 100 premières images de MNIST par UART. La ZedBoard a renvoyé les 100 bonnes classes. [Client Python](../Connection_AIfES_ZedBoard.py) · [Copie du JSON de l’essai](preuves/test-zedboard-20261130T151737Z-copie.json)

## Implémentation FPGA finale

Après routage du design BRAM final le 3 décembre 2026, j’ai exporté les rapports Vivado pour voir ce que le moteur et son intégration occupaient sur le XC7Z020.

| Ressource | Utilisée | Disponible | Occupation |
|---|---:|---:|---:|
| LUT | 6 797 | 53 200 | 12,78 % |
| Registres | 9 774 | 106 400 | 9,19 % |
| Tuiles BRAM | 8 | 140 | 5,71 % |
| DSP | 32 | 220 | 14,55 % |

Le rapport donne un WNS de **+1,391 ns** et un WHS de **+0,017 ns**. Les sommes des marges négatives de setup et de hold sont nulles. Les contraintes temporelles de ce design sont tenues. Les contrôles d’horloge et de contraintes internes comptent chacun zéro endpoint signalé. [Utilisation après routage](preuves/zedboard-utilization.rpt) · [Timing après routage](preuves/zedboard-timing.rpt)
