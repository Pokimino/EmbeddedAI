# Reproduction FPGA — Vivado et Vitis Unified 2024.2

## Récupérer la version du PC de l'école

Sur le PC Windows, exporter le XSA **avec** le bitstream et noter les
adresses dans Address Editor. Faire une archive Vivado par **File →
Project → Archive**. Garder aussi une copie du dépôt d'IP personnalisé
`ip_repo`, même s'il se trouve à côté du projet : vérifier sa présence
dans la sauvegarde. Pour Vitis, récupérer les sources et paramètres du
projet ARM F32, de l'application hybride UART et du test BRAM. Ouvrir le ZIP sur le
Mac avant de quitter le poste. Le Mac sert à relire, versionner et
pousser les fichiers. La reconstruction et le passage sur carte se font
sur un poste équipé de Vivado/Vitis 2024.2.

Séparer l'archive de sauvegarde du lot à versionner. Proposition de
rangement au moment de l'import :

| Chemin | À conserver dans Git |
|---|---|
| `FPGA/vivado/` | Block Design `design_1.bd`, sources RTL et testbenches, contraintes utilisées, fichiers `.xci` autonomes nécessaires et point d'entrée du projet (Tcl de recréation ou projet ouvert avec chemins relatifs). |
| `FPGA/vivado/ip_repo/` | `component.xml` de chaque IP référencée, fichiers Verilog du périphérique packagé, RTL utilisateur, `.xci` enfants, et métadonnées ou Tcl référencés par le package. Conserver l'arborescence des fichiers autour de `component.xml`. |
| `FPGA/vitis/aifes_arm/` | Sources C, moteur hybride `dense_tile_bram.c/.h`, point d'entrée UART `main_zedboard_uart.c`, modèle F32 ou procédure testée pour régénérer les poids, configuration CMake, script linker et réglages utiles sans chemins absolus. |
| `FPGA/vitis/dense_tile_bram_test/` | C du test BRAM et configuration du composant. |
| `FPGA/results/` | Logs de validation, rapports JSON issus du test sur carte et rapports Vivado disponibles, avec version et contexte. |
| `Connection_AIfES_ZedBoard.py` | Script du test MNIST par UART, à la racine avec les fichiers de test. |

Si un RTL est déjà inclus dans une IP packagée, garder une seule source
de vérité et faire pointer le projet et la simulation dessus. Vérifier
que les chemins du catalogue conduisent au bon `ip_repo` lors de la
réouverture. Pour les versions Vivado, voir le [guide AMD sur le contrôle
de version des BD](https://docs.amd.com/r/2024.2-English/ug892-vivado-design-flows-overview/BD).

Garder le bitstream, le XSA, l'ELF, les archives et les dossiers de build
dans la sauvegarde de transfert. Une release dédiée est une option si
le professeur veut des binaires prêts à charger. Pour Git, ajouter
explicitement les fichiers utiles. Les dossiers Vivado `.runs`,
`.cache`, `.gen`, `.sim`, `.hw`, `.ip_user_files`, `.Xil` et les
dossiers de build et d'export Vitis sont régénérables. Les `.srcs`
contiennent souvent le `.bd` et du RTL : vérifier leur contenu avant
de les filtrer.

## Reconstruire et valider

1. Ouvrir ou recréer le projet Vivado, déclarer le dépôt d'IP relatif
   au projet, ouvrir le BD et vérifier les références IP. Comparer les
   paramètres et l'adressage avec le design transféré avant de générer
   les produits du BD et le bitstream. Vérifier le timing et exporter
   le XSA avec le bitstream.
2. Dans Vitis, utiliser une plateforme construite avec ce XSA. La
   plateforme du test BRAM est `embedded2`.
   Construire le domaine `standalone` sur `ps7_cortexa9_0`, programmer
   le FPGA, puis lancer l'ELF du test. Consulter la console UART à
   115200 bauds.
3. Rejouer le test BRAM `2 → 2`, puis passer au modèle réel seulement
   après validation. Le test compare les résultats aux mots F32
   `0x40400000` et `0x40B00000`.
4. Pour le test Python, compiler `main_zedboard_uart.c` comme unique
   point d'entrée et lier le modèle F32 au moteur hybride, avec les traces
   de débogage série désactivées. Utiliser le même XSA et bitstream que
   pour le test BRAM. Libérer le port série avant de lancer
   `Connection_AIfES_ZedBoard.py` à 115200 bauds.

Raccordement de la version à huit neurones : le maître `M_AXI_GP0` du PS
accède à l'AXI BRAM Controller et à `dense_tile_ip`. Le contrôleur BRAM
utilise le port A, le moteur utilise le port B à un cycle de lecture.
Le moteur donne une adresse en mots. Avec le BMG câblé en octets, le
Concat multiplie cet indice par quatre. Dérouler le dessin dans Vivado
et confirmer que seuls DDR et FIXED_IO sont externes, hors autres ports
délibérément prévus.

| Adresse de base du dernier export | Valeur |
|---|---|
| AXI BRAM Controller | `0x40000000` |
| Commande `dense_tile_ip` | `0x43C00000` |

Les offsets de contrôle sont `CTRL=0x00` (écrire 1), `STATUS=0x04`
(`DONE`, `BUSY`, `ERROR` aux bits 0 à 2), `N_IN=0x08` et `N_OUT=0x0C`.
Le tampon est composé de huit biais, puis de lignes de neuf mots
`[x_i, w_i0, …, w_i7]`. La zone de résultats commence à
`BRAM_BASE + 0x7000`. Les adresses sont relatives au bitstream chargé.

Sur le premier test BRAM, Vitis sélectionnait automatiquement
`dense_tile_ip.tcl` comme script d'initialisation du PS. Le remplacement
par le `ps7_init.tcl` du XSA a permis de lancer l'ELF. Pour le mode
hybride, sélectionner explicitement le nouveau bitstream et le même
script d'initialisation dans la configuration de lancement.

## Rejouer le benchmark

Faire une copie de l'application hybride UART. Compiler
`main_benchmark.c` comme unique point d'entrée, avec les versions du
pilote BRAM et de `bench_timer.h` fournies pour le benchmark et l'image
`mnist_f32_test.inc`. Utiliser le même bitstream et le même XSA.
Lancer depuis Vitis et relever le log sur le terminal à 115200 bauds.
Conserver la fréquence CPU affichée et le niveau d'optimisation du build
pour la comparaison. [Sortie du benchmark sur carte](benchmark-zedboard.txt)
