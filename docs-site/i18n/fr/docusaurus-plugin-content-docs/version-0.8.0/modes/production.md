# Production

<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: CC-BY-4.0
-->

## À quoi sert ce mode

Le mode Production tient la production elle-même : les **jalons**, qui sont les dates que le projet
ne peut pas déplacer (le premier jour de tournage, le montage image définitif, un festival), et les
**tâches** qu'il reste à faire avant (demander une autorisation, réserver un bateau, écrire le
dossier de presse).

Un seul plan sert tout le projet, série ou non : il n'y a donc ni sélecteur d'épisode ni panneau de
gauche. C'est une liste de dates et une liste de choses à faire, pas un outil de gestion de
projet : les tâches ne sont pas liées entre elles, n'ont pas de sous-tâches et ne se rangent jamais
à la main. Leur place vient de leurs dates. L'application n'envoie aucun rappel.

Le plan se lit dans l'une de deux vues, choisie en haut : **Chronologie** ou **Tableau**.
L'application retient votre choix sur cet appareil. À côté se trouvent la liste des personnes qui
[filtre les tâches](#filtrer-par-personne) et le bouton **Nouveau**.

![La chronologie, avec une tâche en retard sélectionnée et sa fiche à droite](/img/screenshots/production-timeline.png)

Un plan vide propose deux boutons à la place : **Nouvelle tâche** et **Nouveau jalon**.

## Les jalons

Un jalon a un **nom**, une **date** et une **description**. Créez-en un avec **Nouveau**, puis
**Jalon** : il est daté de trente jours après aujourd'hui, sa fiche s'ouvre dans le panneau de
droite, et vous y tapez son nom.

La fiche dit aussi à quelle distance est la date (**Dans 12 jours**, **Aujourd'hui**, **Il y a 12
jours**) et combien de ses tâches sont terminées. **Tâche pour ce jalon** crée une tâche déjà
rangée sous lui.

Déplacer un jalon **ne déplace pas ses tâches**. Celles dont l'échéance tombe désormais après lui
sont marquées **Après le jalon**, et vous décidez de ce qu'il faut déplacer.

**Supprimer le jalon** demande confirmation et ne supprime aucune tâche : la boîte de dialogue dit
combien sont gardées, et elles passent dans **Sans jalon**.

## Les tâches

Créez une tâche avec **Nouveau**, puis **Tâche**. Elle commence aujourd'hui, a une échéance une
semaine plus tard, aujourd'hui compris, est **À faire** et n'a pas de jalon. Une tâche créée depuis
la fiche d'un jalon s'arrête aussi à ce jalon, quand sa date est encore à venir et tombe dans cette
semaine.

Cliquez sur une tâche pour ouvrir sa fiche :

- le titre et la **Description** ;
- son statut : **À faire**, **En cours** ou **Terminé** ;
- **Début** et **Échéance**, deux jours du calendrier, tous deux inclus. Un début posé après
  l'échéance la repousse à cette date ; une échéance posée avant le début le ramène à cette date ;
- **Jalon** : celui sous lequel elle se range, ou **Sans jalon** ;
- **Attribuée à** : une ou plusieurs personnes des [Ressources](resources.md). **Personne** ouvre la
  liste, où l'on cherche un nom ou un poste ; la croix à côté d'un nom la retire. Supprimer une
  personne dans les Ressources la retire aussi de ses tâches ;
- **Supprimer la tâche**, qui demande confirmation.

Une tâche est **en retard** tant qu'elle n'est pas terminée et que son échéance est passée. Elle est
**après son jalon** quand son échéance tombe après la date du jalon, terminée ou non. La fiche dit
les deux, avec le nombre de jours ; sur la chronologie et le tableau, une tâche montre une seule
marque, **Retard** d'abord.

La barre d'état du bas compte en rouge les tâches en retard, toutes les tâches et les terminées,
quel que soit le filtre, et nomme le prochain jalon qui n'est pas passé, avec les jours qui en
séparent.

## La chronologie

La chronologie liste les jalons par date, chacun suivi de ses tâches, puis les tâches **Sans
jalon** quand il y en a. À côté d'un jalon se lisent sa date et, pour ses tâches, combien sont
terminées sur combien. La flèche devant lui replie le groupe : un trait fin montre alors l'étendue
de ses tâches.

À droite, chaque **barre** est une tâche et chaque **losange** un jalon, sur les mois et les
semaines. Un trait pointillé sur la ligne d'une tâche marque le jour de son jalon, et un trait
vertical **aujourd'hui**. Les jours de tournage sont colorés en fond : ils sont lus dans le
[Planning](schedule.md), jours annulés exclus, et ne se modifient pas ici. Une légende sous la
chronologie explique les couleurs, ainsi que le bout orange d'une barre dont l'échéance suit son
jalon. Une date d'une autre année que celle d'aujourd'hui porte son année.

**Semaines** et **Mois** fixent deux largeurs de jour, les boutons voisins zooment en arrière et
en avant, et **Aujourd’hui** ramène le présent à l'écran. Pour zoomer librement, pincez à deux
doigts sur un écran tactile ou un pavé tactile, ou maintenez **Ctrl** (**Cmd** sur un Mac) en
tournant la molette : ce qui est sous les doigts ou le pointeur y reste. Un téléphone n'a pas les
boutons de zoom. La largeur est retenue sur l'appareil, et l'en-tête numérote chaque jour, ou
seulement certaines semaines et certains mois, selon la place. Le défilement se fait dans les deux
sens ; sur un ordinateur, **Maj** avec la molette
défile sur les côtés, comme la barre de défilement. Passer au tableau et revenir montre les mêmes
jours et les mêmes lignes.

### Déplacer des dates sur la chronologie

À la souris :

- faites glisser une barre pour déplacer la tâche, sans changer sa durée ;
- faites glisser l'un de ses bords pour changer son début ou son échéance, jamais en dessous d'un
  jour (sur une barre très courte, prenez-le juste au-delà du bord : toute la barre la déplace) ;
- faites glisser un losange pour déplacer un jalon, seul.

Les dates s'affichent à côté de ce que vous faites glisser. Rien n'est enregistré avant que vous
lâchiez, et **Échap** annule. La chronologie ne défile pas d'elle-même quand vous atteignez son
bord.

Au clavier, sur une barre ou un losange que vous avez cliqué : **←** et **→** le déplacent d'un
jour, et **Maj** avec elles déplace l'échéance d'une tâche. **Entrée** ou **Espace** sélectionne
celui qui a le focus.

Au doigt, un balayage fait défiler. **Maintenez** une barre, puis faites-la glisser pour la
déplacer. **Touchez** la barre d'une tâche, puis tirez l'une des **poignées rondes** à ses
extrémités pour changer son début ou son échéance. La souris peut aussi tirer les poignées. Tant
qu'un élément est tenu, il est légèrement transparent, avec une ombre. Sur un téléphone, les lignes
défilent au besoin pour garder au-dessus du volet la barre que vous avez touchée.

## Le tableau

![Le tableau, une colonne par statut](/img/screenshots/production-board.png)

Le tableau a une colonne par statut : **À faire**, **En cours** et **Terminé**. Les deux premières
sont rangées par échéance, la plus proche en premier ; **Terminé**, la plus récente en premier. Une
carte donne le titre, le jalon, les personnes, l'échéance et la marque **Retard** ou **Après le
jalon**.

Changez un statut en faisant glisser une carte dans une autre colonne (maintenez-la d'abord au
doigt), ou par le menu de la carte, **Passer à « … »**. **Échap** annule un glissement.

## Filtrer par personne

La liste en haut des deux vues montre les tâches de **Toutes les personnes**, les tâches **Non
attribuées**, ou celles d'une personne qui en a une. Les jalons restent sur la chronologie. Le
filtre revient à **Toutes les personnes** quand il masquerait la tâche que vous ouvrez ou créez, ou
quand sa personne n'a plus de tâche. Il n'est pas retenu.

## Les exports

La commande **Exporter** de la barre d'outils propose deux documents, en plus du paquet de projet :

- **Chronologie de production** (PDF) : les jalons, les tâches avec les initiales des personnes qui
  les portent, et les jours de tournage, sur des pages en paysage au format de page du projet. Elle
  couvre les mois entiers des jalons et des tâches exportés, du premier au dernier ; un jour de
  tournage en dehors n'y paraît pas. Le retard est aussi écrit en toutes lettres, pour rester
  lisible en noir et blanc.
- **Classeur des tâches** (XLSX) : une ligne par tâche, avec son jalon, son début, son échéance, son
  statut et les personnes.

Chacun demande d'abord deux choses : **Tâches de** (**Toutes les personnes** ou une seule) et
**Inclure les tâches terminées**, coché au départ. Le filtre de l'écran n'a pas d'effet sur eux.
Avec les tâches de tout le monde, le PDF garde tous les jalons, même sans tâche ; limité à une
personne, il ne garde que ceux qui portent une de ses tâches.

## Sur un téléphone

![La chronologie sur un téléphone](/img/screenshots/production-timeline-phone.png)

L'en-tête passe sur deux lignes, la colonne des noms est plus étroite (une marque y est une icône,
et les personnes, les dates et les comptes sont omis), la légende n'est pas affichée, et
**Nouveau** est le bouton rond **+** en bas. Toucher une tâche ou un jalon ouvre sa fiche sur la
moitié basse de l'écran, ce que vous avez choisi restant visible.

![La fiche d'une tâche sur la moitié basse d'un écran de téléphone](/img/screenshots/production-sheet-phone.png)

Sur le tableau, une colonne occupe presque toute la largeur : balayez pour atteindre les autres. Une
carte tenue près d'un bord fait venir la colonne suivante. **Exporter** et **Aide** sont dans le
menu **⋮**. Voir aussi [Travailler sur tablette ou
téléphone](../collaboration/tablet-and-phone.md).

## Sur un projet partagé

Chaque ligne et chaque carte en conflit est marquée, et l'onglet **Conflits** du panneau de droite
le règle. Un onglet **Alertes** signale une tâche dont l'échéance précède son début, ce qui
n'arrive que lorsque deux appareils ont changé chacun l'une des deux dates : la chronologie et le
tableau la montrent alors sur son jour d'échéance jusqu'à ce que vous la corrigiez. Voir
[Conflits, alertes et noms](../collaboration/conflicts-and-alerts.md).

## Regarder une ancienne version

Pendant que vous [prévisualisez une version](../concepts/read-only-preview.md), le plan est en
lecture seule : pas de **Nouveau**, rien ne se fait glisser, une carte n'a pas de menu, une fiche ne
se modifie ni ne se supprime. Les deux vues, les exports et l'aide restent.

## L'aide

La première fois que vous ouvrez le mode Production sur un appareil, une courte aide s'ouvre
d'elle-même : trois pages que l'on fait défiler (ou que l'on parcourt avec **Précédent** /
**Suivant**, ou les flèches du clavier), sur les jalons et les tâches, la chronologie, puis le
tableau et les exports. **Passer** ou **Terminer**, ou Échap, la ferme, et le mode ne montre alors
plus l'aide de lui-même.

- Cochez **Ne plus afficher l'aide à l'ouverture des modes** pour couper l'aide automatique de tous
  les modes.
- **Aide de ce mode** est le bouton en haut de l'onglet **Aide** du panneau de droite. Le **?** de
  la barre d'outils ouvre cet onglet ; sur un téléphone, c'est l'entrée **Aide** du menu **⋮**. Il
  reste proposé pendant que vous regardez une ancienne version.
- Dans les réglages de l'application, l'interrupteur **Aide** remet l'aide automatique : chaque
  mode montre alors de nouveau son aide à sa prochaine ouverture.
- Elle ne s'ouvre pas d'elle-même pendant que vous regardez une ancienne version, ni quand vous
  arrivez d'ailleurs pour voir un objet précis (un conflit, par exemple) ; elle attend l'ouverture
  suivante.

Elle est gardée sur l'appareil, jamais dans le projet.
