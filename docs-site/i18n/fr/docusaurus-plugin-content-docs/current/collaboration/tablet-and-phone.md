# Travailler sur tablette ou téléphone

<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: CC-BY-4.0
-->

La même application et le même projet partagé vous suivent d'un ordinateur à une tablette en
plateau puis à un téléphone dans votre poche. L'espace de travail s'adapte à l'écran sur lequel il
tourne plutôt que de proposer une application séparée et réduite.

## Sur tablette

Une tablette assez large conserve l'espace de travail complet décrit dans
[L'espace de travail](../getting-started/workspace-tour.md) : la barre d'outils, les panneaux
latéraux, la zone centrale, la barre d'état, le sélecteur de mode en bas. Les panneaux latéraux
restent **redimensionnables en glissant leur bord**, exactement comme sur ordinateur, ce qui
permet d'élargir la liste des séquences ou de la réduire pour laisser plus de place à la page —
selon ce que demandent la taille de l'écran et la tâche du moment. Une tablette tenue plus étroite
qu'environ 800 pixels — à la verticale, ou en écran partagé — bascule vers la disposition
compacte décrite ensuite. C'est l'appareil naturel pour
un assistant réalisateur suivant le plan de travail en plateau, ou une scripte consignant les
prises, le tout pendant que ses modifications se synchronisent avec celles des autres dès qu'une
connexion existe.

Le [mode Plateau](../modes/on-set.md) est fait pour cela. Il n'attend pas le seuil compact
ci-dessus : il mesure la zone où il est dessiné et choisit sa propre disposition **téléphone**
(moins de 720 pixels), **tablette à la verticale** (de 720 à 1099 pixels, où une feuille s'ouvre
en tiroir à côté du plan) ou **trois colonnes** (1100 pixels et plus). Ses commandes sont plus
grandes sur un écran tactile que sur un ordinateur.

## Sur téléphone

L'écran d'un téléphone est trop étroit pour la même disposition côte à côte, si bien que l'espace de
travail bascule vers une **disposition compacte** : les panneaux latéraux ne sont plus affichés en
dock à côté de la zone centrale mais rangés derrière leurs propres commandes de barre d'outils,
ouverts un par un par-dessus le contenu plutôt qu'à côté — sur un téléphone, le panneau de gauche
ouvert occupe toute la largeur, et le panneau de droite monte du bas de l'écran en feuille. La barre
d'outils abandonne aussi le titre du projet et le nom du mode, et, sur un téléphone, range
**Exporter**, les réglages du projet et l'**Aide** dans son menu **⋮**. Le mode Scénario en
particulier redispose sa page à la largeur plus étroite plutôt que de réduire toute la mise en page
à une taille illisible. Le sélecteur de mode, les commandes essentielles de la barre d'outils, ainsi
que les [indicateurs de synchronisation et de présence](how-collaboration-works.md), restent tous
accessibles.

Sur un téléphone, le panneau de droite (inspecteur, versions, aide) est une **feuille** en bas de
l'écran :

- Sélectionner quelque chose au centre l'ouvre sur la **moitié basse**, ce que vous avez
  sélectionné restant visible au-dessus ; sélectionnez autre chose et la feuille suit sans bouger.
  Le bouton de panneau de la barre d'outils l'ouvre sur **tout** l'écran, comme l'**Aide** des modes
  Budget et Production, dont l'aide est un onglet de ce panneau. Les autres modes affichent leur
  aide dans une fenêtre à part.
- Glissez sa **poignée** ou sa rangée d'onglets pour changer sa hauteur, ou touchez la poignée pour
  passer de la moitié à la totalité et inversement. Glissez-la nettement sous le milieu, ou d'un
  geste vif vers le bas, pour la fermer ; faire défiler son contenu ne la déplace pas.
- Toucher un champ de texte de la feuille la déploie sur tout l'écran. Pendant que vous saisissez
  ailleurs, la feuille s'efface et revient au départ du clavier.
- Clavier ouvert, le sélecteur de mode et la barre d'état sont masqués pour laisser de la place.

Un panneau qui couvre l'écran s'efface aussi de lui-même :

- Choisir quelque chose dans le panneau de gauche (une séquence, un plan, un jour de tournage, une
  fiche), ou y créer une fiche, un plan ou un jour, **ferme le panneau** et montre ce que vous
  avez choisi.
- Le mode **Ressources** s'ouvre sur ses listes, et y revient dès qu'aucune fiche n'est choisie.
- Le bouton ou le geste **retour** d'un téléphone Android ferme le panneau ouvert avant de quitter
  le projet. Dans Ressources, il revient aux listes, puis quitte le projet depuis celles-ci. Le
  bouton retour de la barre d'outils quitte toujours le projet.

Certaines fenêtres montent elles aussi du bas de l'écran en feuilles : étiqueter un passage, choisir
un décor, un plan, un poste de l'équipe, une caméra ou un objectif, une personne pour une tâche, une
note, un conflit, ce qu'un plan au sol montre (**Affichage**), les autres modes et leur ordre, et
choisir quoi exporter ou importer. Glissez-en une vers le bas, touchez au-dessus ou utilisez le
bouton retour pour la fermer. Les autres, dont les options d'un export, restent au milieu de
l'écran.

Quelques éléments n'existent pas sur téléphone : le scénario s'écrit dans l'éditeur stylé seulement
(pas de mode Fountain brut), et les vues **Storyboard** et **Plans au sol** du découpage s'y [lisent
seulement](../modes/shot-list.md#lire-sur-une-fenêtre-étroite), comme sur une tablette en
disposition compacte : pour les dessiner et les modifier, il faut une fenêtre large.

![Le dépouillement sur un téléphone, l'inspecteur ouvert sur la moitié basse](/img/screenshots/phone-breakdown-inspector.png)

### Les modes sur un téléphone

La bande du bas montre **quatre modes et Plus**, chacun avec son nom. **Plus** ouvre une feuille avec
les autres modes ; choisissez-en un, et la bande affiche son icône et son nom à la place de **Plus**
jusqu'à ce que vous le quittiez. Touchez-le de nouveau pour atteindre les autres. Tant que vous n'en
décidez pas autrement, les quatre sont **Scénario**, **Planning**, **Plateau** et **Production**.

![La bande, la feuille des autres modes, et le choix de leur ordre](/img/screenshots/phone-modes.png)

Pour choisir les modes qui restent dans la bande, touchez **Plus**, puis **Choisir l'ordre des
modes**. Glissez un mode par sa poignée : les quatre premiers sont dans la bande, les autres dans
**Plus**. Chaque déplacement est gardé aussitôt. **Ordre classique** remet tout en place ; il ne
paraît qu'une fois l'ordre modifié.

Cet ordre ne vaut que pour l'appareil où vous l'avez choisi : il n'est partagé ni avec le projet ni
avec vos autres appareils. Il ne compte que si la fenêtre est aussi étroite qu'un téléphone tenu à la
verticale ; plus large, elle montre tous les modes, dans l'ordre habituel.

## Exporter depuis un téléphone

Choisissez **Exporter** (dans le menu ⋮ sur un téléphone), puis le document : un PDF, un tableur,
un fichier Fountain ou un paquet de projet portable. Ce sont les mêmes formats que sur ordinateur,
décrits dans [Exporter votre travail](../exports/exporting-your-work.md) ; seule la destination du
fichier diffère.

Sur un téléphone ou une tablette **Android**, l'application demande ensuite où va l'export :

- **Enregistrer sur l'appareil** : le système demande où ranger le fichier, dans la mémoire du
  téléphone ou dans une application de stockage en ligne qu'il propose. Un export en plusieurs
  fichiers, comme les feuilles de service, demande un dossier une seule fois et les y écrit tous.
  Un fichier de même nom déjà présent est remplacé.
- **Partager** : le menu de partage du système envoie le fichier à une autre application ou à une
  autre personne, par courriel par exemple.

Refermer la question, ou l'écran du système, n'exporte rien.

Sur un **iPhone ou un iPad**, l'export passe directement par le **menu de partage**, qui propose
aussi de l'enregistrer dans Fichiers.

## Rejoindre et partager sur petit écran

Rejoindre un projet partagé sur une tablette ou un téléphone privilégie la caméra : l'écran [pour
rejoindre](joining-a-project.md) s'ouvre directement sur son onglet **Scanner (tablette)** plutôt
que sur un champ où coller un lien, car saisir un long lien d'invitation sur un clavier tactile est
exactement la difficulté que le scan évite. Changer un projet de relais peut aussi scanner le QR
d'un relais de la même façon. Héberger un relais soi-même, en revanche, reste une fonctionnalité
d'ordinateur — voir [Partager un projet](sharing-a-project.md).
