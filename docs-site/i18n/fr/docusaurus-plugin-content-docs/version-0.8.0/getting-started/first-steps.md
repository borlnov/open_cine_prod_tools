# Premiers pas

<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: CC-BY-4.0
-->

Au lancement, l'application ouvre son **écran d'accueil** : la porte d'entrée vers vos projets.

![L'écran d'accueil et une carte de projet récent](/img/screenshots/home.png)

## L'écran d'accueil

L'accueil présente une **grille de cartes**, une par projet récent (jusqu'à dix). Chaque carte
porte une teinte « affiche » tirée d'une petite palette, calculée à partir du chemin du fichier :
un projet garde donc **la même couleur** d'un lancement à l'autre et d'une machine à l'autre.
Une pastille **⟨N épisodes⟩** apparaît sur les projets qui en comptent plusieurs.

En haut de l'accueil, deux actions :

- **Nouveau** — créer un projet. L'application écrit alors un fichier `.ocpt` à l'emplacement
  que vous choisissez.
- **Ouvrir…** — sélectionner un fichier `.ocpt` existant sur le disque.

Cliquer sur une carte rouvre le projet correspondant. Le menu **⋮** d'une carte mène aussi
droit aux **paramètres du projet**, et permet d'**exporter** le projet en paquet portable sans même
l'ouvrir.

## Créer votre premier projet

1. Cliquez sur **Nouveau**.
2. Choisissez où enregistrer le fichier `.ocpt` et donnez-lui un nom.
3. L'application ouvre l'**espace de travail** sur le mode Scénario.

Vous êtes prêt·e à écrire. Un nouveau projet commence avec un seul épisode ; vous pourrez le
transformer en série plus tard (voir [Projets et épisodes](../concepts/projects-and-episodes.md)).

## Importer plutôt que partir de zéro

Si vous avez déjà un scénario, l'accueil propose un bouton **Importer…** avec deux choix :

- **Un projet** — un paquet `.ocptz` qu'on vous a envoyé.
- **Un scénario** — un fichier `.fountain`, `.fdx` (Final Draft) ou `.celtx` (Celtx). Les deux
  derniers sont convertis en Fountain à l'import.

L'import d'un projet demande où le ranger. Le projet reçoit un dossier à son nom, à l'endroit que
vous choisissez. Si le dossier choisi porte déjà le nom du projet et qu'il est vide, le projet y est
dépaqueté directement, au lieu d'un second dossier du même nom. Une fois le projet dépaqueté, une
notification indique le dossier où il a été écrit, puis le projet s'ouvre.

Sur un téléphone ou une tablette, rien n'est demandé : le projet est écrit dans l'espace propre à
l'application, comme tous ceux de l'appareil, puis s'ouvre. **Ouvrir…** copie le fichier choisi
dans ce même espace : votre travail va dans la copie, et le fichier choisi reste tel quel. Choisir
une seconde fois le même fichier ou le même paquet crée un second projet, sauf si le projet est
partagé : c'est alors celui déjà présent sur l'appareil qui s'ouvre.

## Se repérer ensuite

L'espace de travail est le même cadre autour de tous les outils. La page
[L'espace de travail](workspace-tour.md) en fait le tour.
