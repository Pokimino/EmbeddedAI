# Analyse technique

## Du CNN du cours au MLP embarqué

STM32Cube.AI a généré le code du CNN Keras du cours, puis celui du MLP
TFLite. Les deux réseaux ont des architectures et des besoins mémoire
différents. Le log UART à 97/100 provient du MLP compressé avec Cube.AI,
évalué avec les pixels dans `[0, 1]`. Le passage à AIfES conserve ce MLP
et rétablit le centrage du notebook d’entraînement. [Rapports et protocole Cube.AI](stm32-cubeai.md)

## Pourquoi deux formats numériques

Le point fixe Q7 répond à une contrainte de mémoire du STM32L4R9. Le
modèle possède 574 080 poids et 970 biais. Stockés en F32, ils occupent
2 300 200 octets, soit à eux seuls plus que les 2 Mio de Flash interne.
Les poids Q7 et les biais int32 occupent 577 960 octets. Cette représentation
réduit d'environ 4× la taille des paramètres et laisse de la place au
firmware. La calibration du Q7 a utilisé 4 096 images du jeu
d'entraînement. Le [manifeste](../aifes_artifacts/manifest.json) fixe la
provenance du modèle, la révision AIfES et le prétraitement.

Sur les firmwares complets reconstruits, la Flash passe de 655 432 octets pour le MLP Cube.AI déjà compressé à 618 644 octets pour AIfES Q7, soit une baisse de 5,6 %. La RAM statique avec réserve passe de 14 440 à 16 300 octets. [Mesures mémoire](validation.md#mémoire-des-firmwares-stm32)

La DDR de la ZedBoard permet de conserver les paramètres F32 d'origine.
La version Cortex-A9 sert de référence pour évaluer le déport en PL à
format numérique comparable. Elle permet de distinguer les effets de
l'architecture matérielle de ceux de la quantification.

Sur les 10 000 images évaluées **sur PC**, le F32 centré classe correctement
9 780 images et le Q7 en classe 9 783. Les deux variantes prédisent la même
classe pour 9 962 images. Trois classifications de différence sur ce lot
illustrent la proximité de l’exactitude globale malgré des écarts possibles
sur les scores individuels. Le F32 avec des entrées non centrées donne
8 994 bonnes classifications. Le centrage est donc essentiel pour comparer
les formats sous les mêmes conditions.
Sur STM32, le test UART a porté sur les 100 premières images, avec
100 bonnes classes et une égalité des scores Q7 avec la référence C sur PC.
[Résultats sur PC](../aifes_artifacts/numerical_validation.json)

Le [notebook](../emnist.ipynb) affiche 97,77 % sur son jeu de test rééquilibré à 892 images par chiffre, soit 8 920 images. Les mesures PC ci-dessus utilisent le jeu MNIST complet de 10 000 images.

## Quel calcul déporter

Une couche dense calcule `y[j] = somme_i(x[i] × W[i][j]) + biais[j]`.
La première couche représente 401 408 des 574 080 multiplications-accumulations
du réseau, soit **69,9 %**. C'est la principale cible de calcul, même si
sa part dans le temps ARM doit encore être mesurée. Dans AIfES,
chaque couche dense appelle le calcul linéaire via son pointeur de
fonction `linear`. Le modèle F32 exporté fournit les couches et leurs
paramètres. Le portage branche `dense_tile_linear` sur ce point d'entrée
pour les cinq couches denses. Cette fonction charge la BRAM, pilote
le moteur et copie les résultats dans le tenseur de sortie. L'ARM gère
la succession des couches et applique les ReLU et la softmax d'AIfES.

| Étape | Question vérifiée |
|---|---|
| Neurone F32 en simulation | Le produit et l'addition s'enchaînent-ils correctement malgré la latence des IP ? |
| Couche `2 → 2` sur la ZedBoard | Le logiciel envoie-t-il les bons mots via AXI et récupère-t-il les deux flottants calculés ? [Programme de test](../FPGA/vitis/examples/dense_f32_axi_test.c) |
| Couche `784 → 512` en simulation, un neurone | Les compteurs parcourent-ils bien toutes les entrées et les sorties, jusqu'au dernier poids ? |
| Moteur à huit neurones en simulation | Le moteur lit-il la BRAM au bon cycle et écrit-il seulement les sorties demandées, y compris pour un groupe de deux ? |
| BRAM partagée sur carte | Le test synthétique renvoie 3,0 et 5,5 aux emplacements des résultats. |
| Premier MNIST hybride sur carte | Classe 7 dans les deux modes, 122/122 groupes FPGA terminés, écart maximal affiché à 0 millionième sur les dix scores. Une seule image. |
| MNIST hybride par Python et UART | 100 bonnes classes sur les 100 premières images, comme la référence F32 sur PC pour le même lot. Ce test vérifie les classes renvoyées par la carte. |

L’essai UART du 30 novembre 2026 couvre les indices MNIST 0 à 99.
La référence F32 sur PC reconnaît
975 des 1 000 premières images et 9 780 des 10 000. Le résultat sur 100
images dépend donc du lot choisi.

La version séquentielle réutilise un multiplicateur et un additionneur
pour toutes les sorties. Le test XSim `784 → 512` avec des poids
de test a terminé à **80,36 ms simulées** à 100 MHz. Ce temps couvre la
couche seule, dans un testbench à mémoire synchrone. Il dépasse déjà
les **31,276 ms mesurées sur carte pour le réseau entièrement ARM**.
Le coût de l'attente du résultat F32 avant chaque nouvelle accumulation
motive la mise en parallèle des sorties.

Le moteur à huit neurones travaille sur **huit sorties d'une même couche
en parallèle**, en partageant une entrée `x[i]`. Chaque neurone conserve
l'ordre des produits et ajoute le biais à la fin, comme la fonction F32
AIfES. La synthèse séparée des IP d'addition et de multiplication
donnait deux DSP chacune, soit quatre DSP par neurone. Le design final
routé utilise **32 DSP sur 220**. [Utilisation et timing](validation.md#implémentation-fpga-finale)
La dernière couche produit dix sorties et demande deux groupes, de
huit et de deux. Ce cas a été couvert en simulation.

## Pourquoi une BRAM partagée avant un DMA

Les seuls poids de la première couche occupent 1 605 632 octets. Le
design utilise la BRAM comme tampon d'un groupe, avec un port accessible
par l'ARM et un port pour le moteur. AXI-Lite transmet seulement les
dimensions et la commande. Un lot de 784 entrées occupe
`4 × (8 + 9 × 784) = 28 256` octets dans un segment de 32 Kio. Il reste
de la place pour les huit résultats à partir de `0x7000`.

Ce montage simplifie la validation et montre le chemin complet
ARM → mémoire → calcul → mémoire → ARM. Il oblige aussi l'ARM à charger
la BRAM pour chaque groupe. Avec la disposition actuelle, on recopie
les entrées à chaque groupe, on remplit les voies inactives avec des
zéros et le moteur lit les mots de poids sur un port 32 bits.

| Couche | MAC utiles | Groupes de 8 | Octets écrits par l'ARM selon le format actuel |
|---|---:|---:|---:|
| 784 → 512 | 401 408 | 64 | 1 808 384 |
| 512 → 256 | 131 072 | 32 | 590 848 |
| 256 → 128 | 32 768 | 16 | 147 968 |
| 128 → 64 | 8 192 | 8 | 37 120 |
| 64 → 10 | 640 | 2 | 4 672 |
| **Total par image** | **574 080** | **122** | **2 588 992** |

Le volume est la charge utile calculée à partir des 647 248 écritures
de mots du pilote, avec `4 × (8 + 9 × n_in) × ceil(n_out / 8)` octets
par couche. Elle correspond aux écritures du tampon. Les transactions
de contrôle, les résultats et le protocole AXI s’y ajoutent.

## Comparaison ARM seul et ARM + FPGA sur la ZedBoard

Un même exécutable Vitis alterne entre les deux chemins F32 sur la
première image MNIST (classe 7). Après une inférence de chauffe par mode,
il mesure 20 inférences par mode au compteur global du Cortex-A9
(CPU 666 666 687 Hz, diviseur du compteur 1, compilation `-O2`). La mesure couvre
l'inférence complète, hors initialisation et UART. Le programme vérifie
les 122 groupes du chemin hybride, la classe et l'écart des dix scores
avec une tolérance absolue de 0,0001.

| Chemin F32 | Moyenne | Minimum | Maximum |
|---|---:|---:|---:|
| ARM seul | 31,260 ms | 31,181 ms | 31,321 ms |
| ARM + FPGA | 276,767 ms | 276,744 ms | 276,816 ms |

Le chemin hybride prend **8,85 fois plus de temps** sur cet essai,
soit un rapport `temps ARM / temps hybride` de 0,113. Les cinq
inférences instrumentées suivantes détaillent où passe le temps.

| Poste | Temps moyen | Part du total instrumenté |
|---|---:|---:|
| Chargement de la BRAM | 261,771 ms | 94,53 % |
| Commande du moteur et attente de `DONE` | 14,628 ms | 5,28 % |
| Lecture des résultats | 0,407 ms | 0,15 % |
| Reste (dont activations et coût de mesure) | 0,102 ms | 0,04 % |
| **Total instrumenté** | **276,909 ms** | **100 %** |

Les temps affichés sont tronqués à la microseconde, ce qui explique
l'écart de 1 µs entre le total et la somme des postes. La phase
d'attente inclut la commande et le polling logiciel en plus du calcul.
[Log du benchmark sur carte](benchmark-zedboard.txt)

Le chargement seul dure **environ 8,4 fois l'inférence complète sur
ARM**. À chaque groupe, le Cortex-A9 lit les poids en DDR, prépare les
entrées et les poids et écrit le tampon mot par mot. Le temps mesuré
englobe ces opérations. L'ARM seul utilise directement les poids pour
ses produits et ses sommes. À chargement identique, même supprimer
toute la phase commande et attente économiserait environ 5,3 %.
Réorganiser les données pour un transfert en rafale, par exemple avec
DMA, ou réutiliser les données présentes dans la BRAM vise directement
le poste dominant. À calcul et lecture constants, il resterait environ
16 ms pour charger les données avant d’atteindre la latence ARM. Avec
la même charge utile, ce seuil correspond à environ 161 Mo/s pour
l’ensemble de la préparation et du transfert. Le débit observé pour
cette boucle est d’environ 9,9 Mo/s, lecture et préparation des poids
comprises. Le chronométrage du transfert seul demanderait une mesure
séparée.
