# Reproduire le déploiement sur ZedBoard

La cible est une ZedBoard avec un Zynq-7020 `xc7z020clg484-1`. Le projet a été construit avec Vivado et Vitis Unified **2024.2**, puis exécuté sur le Cortex-A9 `ps7_cortexa9_0` en mode standalone.

| Fichier ou dossier | Rôle |
|---|---|
| [AiEfs.xpr](../FPGA/vivado/AiEfs/AiEfs.xpr) et `AiEfs.srcs` | Projet Vivado, block design, configurations des IP et bancs de simulation. Le block design final utilise `dense_tile_ip`. |
| [ip_repo](../FPGA/vivado/ip_repo/) | Packages de la démonstration dense 2×2 et du moteur BRAM. Les deux déclarent leurs IP flottantes via des fichiers `.xci`. |
| [dense_f32_axi_test.c](../FPGA/vitis/examples/dense_f32_axi_test.c) | Programme du premier essai 2×2 sur carte. Utiliser le montage de démonstration avec l’IP AXI-Lite 2×2 et ses registres à la base 0x43C00000. |
| [dense_tile_bram_test](../FPGA/vitis/dense_tile_bram_test/) | Test programmé depuis le Cortex-A9. `src/UserConfig.cmake` référence `../test.c`. |
| [aifes_arm](../FPGA/vitis/aifes_arm/) | MLP F32 AIfES, pilote PS–PL et application de benchmark. Le point d’entrée actif est `src/main.c`, configuré à `-O2`. |
| [main_zedboard_uart.c](../FPGA/vitis/aifes_arm/examples/main_zedboard_uart.c) | Point d’entrée alternatif pour tester des images envoyées par Python. |

## Projet Vivado et export matériel

1. Installer les fichiers de carte ZedBoard dans Vivado, puis ouvrir `AiEfs.xpr`. Le projet utilise le board part `avnet.com:zedboard:part0:1.4`. Les chemins du catalogue d’IP pointent vers `../ip_repo` par rapport au dossier du projet.
2. Ouvrir `design_1.bd`, faire **Validate Design**, puis générer les produits du block design. Recréer le wrapper `design_1_wrapper` depuis le block design, avec **Let Vivado manage wrapper and auto-update**. Garder ce wrapper comme top.
3. Lancer une synthèse complète, puis l’implémentation et la génération du bitstream. Le point de contrôle incrémental `neuron_f32.dcp` appartient à un ancien essai. Si la copie de travail le référence encore, supprimer cette référence des réglages de synthèse avant de relancer.
4. Exporter le matériel avec le bitstream dans `aiefs_avecbram.xsa`. Pour rejouer la mesure déjà faite sur carte, on peut partir du XSA validé lors du projet. Ce fichier est conservé à part du dépôt.

L’interface de commande et la fenêtre de données sont distinctes. Le maître PS `M_AXI_GP0` passe par le SmartConnect vers le contrôleur BRAM et l’IP dense. L’ARM accède à la BRAM via le port A. Le moteur lit et écrit par le port B. Il adresse des mots de 32 bits. Le concaténateur ajoute deux bits de poids faible à zéro pour convertir en adresses d’octets.

| Interface | Adresses utilisées |
|---|---|
| BRAM pour les biais, entrées et poids | Base `0x40000000`, fenêtre de 32 Kio |
| Sorties du moteur dans la BRAM | Base BRAM + `0x7000` |
| Commande du moteur | `0x43C00000`, `CTRL + 0x00`, `STATUS + 0x04`, `N_IN + 0x08`, `N_OUT + 0x0C` |

Le tampon commence par huit biais. Pour chaque entrée, il contient ensuite un mot `x[i]` et huit poids. Les bits 0 à 2 de `STATUS` indiquent respectivement `DONE`, `BUSY` et `ERROR`. Le test BRAM vérifie le placement des mots puis les sorties 3,0 et 5,5.

## Plateforme et exécution dans Vitis

1. Créer une plateforme à partir du XSA sous le nom **embedded2**. Sélectionner le domaine `standalone_ps7_cortexa9_0` des deux composants Vitis versionnés. Compiler la plateforme et importer les deux composants.
2. Dans la configuration de lancement, programmer le bitstream avant l’ELF et utiliser le `ps7_init.tcl` de la plateforme. Lors de la mise au point, la sélection d’un script de l’IP en guise d’initialisation PS provoquait l’erreur `invalid command name "ps7_init"`.
3. Construire et lancer `dense_tile_bram_test`. Lire le résultat sur le terminal série à 115200 bauds. Attendu : `PASS dense_tile_bram` avec `0x40400000` et `0x40B00000`.
4. Construire et lancer `aifes_arm` avec le `src/main.c` du dépôt pour exécuter le benchmark ARM et FPGA sur la même image. Garder le réglage `-O2`. Le log vérifie le nombre de groupes, la classe et la tolérance sur les dix scores. [Benchmark sur carte](benchmark-zedboard.txt)

Les deux applications utilisent le même XSA et le même bitstream. Les guides AMD couvrent la gestion du block design et la création de plateforme depuis le XSA. [Vivado UG892](https://docs.amd.com/r/2024.2-English/ug892-vivado-design-flows-overview/BD) · [Vitis UG1400](https://docs.amd.com/r/2024.2-English/ug1400-vitis-embedded/Creating-a-Platform-Component-from-XSA)

## Bancs de simulation

Dans Vivado, générer les produits des IP flottantes, sélectionner le module à tester comme top de simulation dans `sim_1`, puis lancer **Run Behavioral Simulation**. Utiliser `run all` pour aller jusqu’au verdict du banc.

| Top de simulation | Vérification |
|---|---|
| `fp_mul_f32_tb` | Produits F32, y compris valeurs négatives. |
| `neuron_f32_tb` | Accumulation des produits et ajout du biais. |
| `dense_f32_tb` dans `design_f32_tb.sv` | Couche 2×2, sorties 3,0 et 5,5. |
| `dense_mnist_f32_tb` | Couche séquentielle, 784 entrées et 512 sorties. |
| `dense_tile_f32_tb` | Huit voies, cinq dimensions d’entrée et dernier groupe partiel de deux sorties. |

[Sources des bancs](../FPGA/vivado/AiEfs/AiEfs.srcs/sim_1/new/)

## Test UART avec Python

Dans une copie du composant `aifes_arm`, remplacer le contenu de `src/main.c` par celui de `examples/main_zedboard_uart.c` pour n’avoir qu’un point d’entrée dans le build. Construire et lancer l’ELF, puis fermer le terminal série. Depuis la racine du dépôt, avec NumPy et pySerial installés :

```sh
python -m serial.tools.list_ports
python -u Connection_AIfES_ZedBoard.py --port COM5 --count 100
```

Remplacer `COM5` par le port de la ZedBoard. Le client envoie 784 pixels centrés à 115200 bauds. Le firmware renvoie un statut et la classe après avoir traité les 122 groupes des cinq couches. Le script écrit un JSON daté. Conserver ce fichier pour rattacher le test d’exactitude à l’exécution sur carte.
