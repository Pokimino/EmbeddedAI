# Attendus du cours et éléments de validation

La matrice se réfère à **EmbeddedAI.pdf** et **ProjetAIfES.pdf**, les deux supports de Mines Saint-Étienne utilisés pendant le projet. Chaque preuve indique le modèle, l’environnement et le résultat de l’essai.

| Attendu du cours | Réalisation et preuve dans le dépôt | État |
|---|---|---|
| Importer et analyser le CNN Keras dans Cube.AI. EmbeddedAI, p. 23–31. | Le H5 du cours correspond à l’empreinte du rapport `minst`. Le modèle a 6 478 paramètres. Le rapport donne les types, les tailles et les 23 874 MACC. [Rapport CNN](../EMBEDDED/X-CUBE-AI/App/minst_generate_report.txt) | Import et génération établis. |
| Générer le C et exécuter MNIST sur STM32 avec une liaison UART. EmbeddedAI, p. 23 et 38–40. | Deux états Cube.AI construits. Le code suit le fichier d’appui du cours pour la sortie UART sur dix octets. L’essai publié à 97/100 utilise le **MLP**. [Guide et révisions](stm32-cubeai.md) · [Log STM32](../test-stm32-actuel.log) | Preuve sur carte pour le MLP. Trace propre au CNN à joindre. |
| Expliquer les contraintes de Flash et de RAM. EmbeddedAI, p. 13–16 et 31–37. | Rapports Cube.AI, tailles de firmwares reconstruites et budget du modèle F32 puis Q7. [Mesures mémoire](#mémoire-des-firmwares-stm32) · [Analyse Q7 et F32](analyse.md) | Traité. |
| Convertir le modèle et expliquer les trois niveaux d’AIfES. ProjetAIfES, p. 2–10 et 12. | Export du même fichier TFLite vers F32 et Q7, description de `ailayer_t`, du `forward` et du noyau `linear`. [Export](../tools/export_mnist_weights.py) · [Analyse du C](stm32-aifes.md#les-trois-niveaux-du-code-aifes) | Les deux fichiers de poids C ont été régénérés à l’octet près. |
| Déployer le MLP MNIST avec AIfES, en réservant la mémoire d’inférence. ProjetAIfES, p. 12–13. | Graphe, espace de travail statique et autotest de démarrage. Sur STM32, 100/100 classes et 100/100 vecteurs de scores exacts. [Firmware](../EMBEDDED/Core/Src/mnist_aifes.c) · [Trace UART](../test-aifes-20261113T132407Z.json) | Établi sur carte en Q7. |
| Déployer la méthode AIfES sur Zynq. ProjetAIfES, p. 2 et 10. | Référence Cortex-A9 et cinq couches denses impliquant 122 appels au moteur FPGA par image. Test de cohérence des dix scores sur la première image. [Sources](../FPGA/vitis/aifes_arm/) · [Log carte](benchmark-zedboard.txt) | Déploiement établi. Reconstruction depuis un clone dans Vivado/Vitis à rejouer. |

La diapo 23 représente dix scores F32 sur UART. Le fichier d’appui `code-post-process.txt` fourni pour l’exercice transmet dix scores convertis en octets, comme le code Cube.AI du dépôt. Le format testé et ses limites sont précisés dans le [guide CubeIDE](stm32-cubeai.md).

## Mémoire des firmwares STM32

Les trois ELF ont été reconstruits à partir des sources, avec ARM GCC 12.2.1 / newlib nano, les configurations Debug et le linker STM32 du dépôt. La Flash est estimée par les sections `text + data`. La RAM ci-dessous correspond à `data + bss`, avec 4 096 octets réservés au tas et à la pile.

| Firmware | Révision source | Flash | RAM statique et réserve |
|---|---|---:|---:|
| Cube.AI CNN | [566285c](https://github.com/Pokimino/EmbeddedAI/commit/566285c) | 76 748 octets | 12 280 octets |
| Cube.AI MLP | [86473bf](https://github.com/Pokimino/EmbeddedAI/commit/86473bf) | 655 432 octets | 14 440 octets |
| AIfES Q7 | [9601497](https://github.com/Pokimino/EmbeddedAI/commit/9601497) | 618 644 octets | 16 300 octets |

## Vérifications numériques et matérielles

- **Cube.AI.** Le log donne les sorties des 100 premières images, avec trois erreurs aux indices 33, 49 et 65 à partir de zéro. Le CNN H5 a aussi été exécuté sur PC à partir de ses couches et poids, avec 9 635 bonnes classes sur 10 000.
- **AIfES.** Le [test hôte](../tools/verify_aifes_q7.py) recompile le C versionné et vérifie les dix scores sur chacune des 10 000 images. Il contrôle ensuite les valeurs enregistrées sur STM32. Le [rapport F32/Q7](../aifes_artifacts/numerical_validation.json) détaille les comparaisons de précision sous le même prétraitement.
- **RTL et intégration Zynq.** Les cinq bancs SystemVerilog du projet ont été rejoués dans Icarus avec des modèles comportementaux F32. Les résultats couvrent notamment les 512 sorties de la première couche et le groupe final de deux neurones. Le test BRAM a donné 3,0 et 5,5 sur la ZedBoard. Le benchmark sur carte valide les 122 groupes, la classe et la tolérance entre les scores des deux modes. [Bancs de simulation](../FPGA/vivado/AiEfs/AiEfs.srcs/sim_1/new/) · [Benchmark](benchmark-zedboard.txt)
- **Jeu MNIST sur ZedBoard.** L’essai UART du 30 novembre 2026 a donné 100/100 sur les 100 premières images. Le [client UART](../Connection_AIfES_ZedBoard.py) permet de rejouer le test. Le JSON d’origine reste à joindre au dépôt.

## Contrôles de clôture

1. Rejouer [la version CNN Cube.AI](stm32-cubeai.md#rejouer-les-essais-cubeai) et joindre son JSON UART. Le benchmark du MLP reste la mesure de la seconde génération.
2. Relancer le [flot ZedBoard depuis un clone](reproduction-fpga.md) et conserver les rapports Vivado d’utilisation et de timing. Joindre le rapport UART ZedBoard produit sur carte.
