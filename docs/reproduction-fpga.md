# Refaire le montage sur ZedBoard

J’ai monté ce design avec Vivado et Vitis Unified **2024.2** sur une ZedBoard `xc7z020clg484-1`. J’ai d’abord lancé AIfES sur le Cortex-A9 `ps7_cortexa9_0` en standalone. Une fois la BRAM reliée au moteur, je l’ai testée depuis Vitis et j’ai branché le calcul des couches denses sur le FPGA.

| Fichier ou dossier | Usage |
|---|---|
| [AiEfs.xpr](../FPGA/vivado/AiEfs/AiEfs.xpr) et `AiEfs.srcs` | Projet Vivado, block design, configurations des IP et bancs de simulation. Le design final utilise `dense_tile_ip`. |
| [ip_repo](../FPGA/vivado/ip_repo/) | IP packagées pour le premier essai 2×2 et pour le moteur BRAM. Leurs IP flottantes sont déclarées par les fichiers `.xci`. |
| [dense_f32_axi_test.c](../FPGA/vitis/examples/dense_f32_axi_test.c) | Programme du premier test 2×2 sur carte. Il utilise les registres du montage de démonstration à la base `0x43C00000`. |
| [dense_tile_bram_test](../FPGA/vitis/dense_tile_bram_test/) | Essai sur carte du montage BRAM. `src/UserConfig.cmake` référence `../test.c`. |
| [aifes_arm](../FPGA/vitis/aifes_arm/) | MLP F32 AIfES, pilote PS–PL et benchmark. `src/main.c` est compilé à `-O2`. |
| [main_zedboard_uart.c](../FPGA/vitis/aifes_arm/examples/main_zedboard_uart.c) | Point d’entrée pour recevoir les images de MNIST par UART. |

## Projet Vivado et export matériel

1. Installer les fichiers de carte ZedBoard et ouvrir `AiEfs.xpr`. Le projet utilise `avnet.com:zedboard:part0:1.4` et le catalogue d’IP dans `../ip_repo`, par rapport au dossier du projet Vivado.
2. Ouvrir `design_1.bd`, faire **Validate Design**, puis générer ses produits. Recréer le wrapper `design_1_wrapper` depuis le block design avec **Let Vivado manage wrapper and auto-update** et le garder comme top.
3. Lancer la synthèse, l’implémentation et la génération du bitstream.
4. Exporter le matériel avec le bitstream dans `aiefs_avecbram.xsa`. Le XSA utilisé pour mes mesures est conservé à part du dépôt.

Le PS passe par `M_AXI_GP0` et le SmartConnect pour accéder au contrôleur BRAM et aux registres du moteur. L’ARM utilise le port A de la BRAM. Le moteur utilise le port B pour lire les opérandes et écrire les résultats. Son adresse est un indice de mot de 32 bits. Le concaténateur ajoute deux bits à zéro en bas pour obtenir l’adresse en octets.

| Interface | Adresses utilisées |
|---|---|
| BRAM pour les biais, entrées et poids | Base `0x40000000`, fenêtre de 32 Kio |
| Sorties du moteur dans la BRAM | Base BRAM + `0x7000` |
| Commande du moteur | Base `0x43C00000`, `CTRL + 0x00`, `STATUS + 0x04`, `N_IN + 0x08`, `N_OUT + 0x0C` |

Le tampon commence par huit biais. Pour chaque entrée, il contient ensuite un mot `x[i]` et huit poids. Les bits 0 à 2 de `STATUS` donnent `DONE`, `BUSY` et `ERROR`. Dans le test BRAM, j’ai vérifié le placement des mots puis les deux sorties attendues, 3,0 et 5,5.

## Plateforme et exécution dans Vitis

1. Créer la plateforme `embedded2` à partir du XSA et sélectionner le domaine `standalone_ps7_cortexa9_0`. Compiler la plateforme et importer les deux composants Vitis du dépôt.
2. Configurer le lancement pour charger le bitstream avant l’ELF. Pour initialiser le PS, sélectionner le `ps7_init.tcl` de la plateforme. Lors de mes premiers lancements, Vitis sourçait un script de l’IP et s’arrêtait à `invalid command name "ps7_init"`.
3. Construire et lancer `dense_tile_bram_test`. Sur le terminal série à 115200 bauds, le résultat attendu est `PASS dense_tile_bram` avec `0x40400000` et `0x40B00000`.
4. Construire et lancer `aifes_arm` avec le `src/main.c` du dépôt et le réglage `-O2`. Le benchmark fait tourner ARM et FPGA sur la même image et contrôle la classe, les dix scores et les 122 groupes du mode hybride. [Sortie du benchmark](benchmark-zedboard.txt)

J’ai utilisé le même XSA et le même bitstream pour les deux applications. Mes résultats viennent du projet Vivado/Vitis monté pendant les séances. Le parcours complet de reconstruction à partir d’un clone reste à essayer. [Génération du block design dans Vivado](https://docs.amd.com/r/2024.2-English/ug892-vivado-design-flows-overview/BD) · [Plateforme depuis un XSA dans Vitis](https://docs.amd.com/r/2024.2-English/ug1400-vitis-embedded/Creating-a-Platform-Component-from-XSA)

## Bancs de simulation

Dans Vivado, générer les produits des IP flottantes et choisir le banc comme top de `sim_1`. Lancer **Run Behavioral Simulation**, puis `run all` pour voir le résultat complet.

| Top de simulation | Vérification |
|---|---|
| `fp_mul_f32_tb` | Produits F32, avec des valeurs négatives |
| `neuron_f32_tb` | Accumulation des produits et ajout du biais |
| `dense_f32_tb` dans `design_f32_tb.sv` | Couche 2×2, sorties 3,0 et 5,5 |
| `dense_mnist_f32_tb` | Couche séquentielle, 784 entrées et 512 sorties |
| `dense_tile_f32_tb` | Huit voies, cinq dimensions d’entrée et dernier groupe de deux sorties |

[Sources des bancs](../FPGA/vivado/AiEfs/AiEfs.srcs/sim_1/new/)

## Test UART avec Python

Dans une copie de `aifes_arm`, remplacer le contenu de `src/main.c` par celui de `examples/main_zedboard_uart.c` pour garder un seul point d’entrée. Construire et lancer l’ELF, puis fermer le terminal série. Depuis la racine du dépôt, avec NumPy et pySerial installés, repérer le port et lancer le client.

```sh
python -m serial.tools.list_ports
python -u Connection_AIfES_ZedBoard.py --port COM5 --count 100
```

Remplacer `COM5` par le port de la ZedBoard. Le client envoie les 784 pixels centrés à 115200 bauds. Le firmware traite les 122 groupes des cinq couches et renvoie un statut et la classe. Le client enregistre les réponses dans un JSON daté. [Copie de mon essai sur les 100 premières images](preuves/test-zedboard-20261130T151737Z-copie.json)
