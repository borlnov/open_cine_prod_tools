# Budget

<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: CC-BY-4.0
-->

## À quoi sert ce mode

Le Budget est là où vit l'argent de la production, du premier devis jusqu'au partage des
recettes. Il sert deux lecteurs à la fois à partir des mêmes chiffres : une **commission** ou un
financeur qui attend des documents formels, et une petite équipe qui tient un simple livre de
comptes. Il tient quatre choses côte à côte :

- le **devis** — votre budget prévisionnel, rangé selon les catégories du CNC ;
- le **journal de caisse** — chaque euro entré ou sorti du compte, plus ce qui est dû mais pas
  encore payé ;
- le **plan de financement** — ce qui paie le film ;
- le **partage des recettes** — une fois le film gagnant, qui touche quoi.

Le mode s'organise en quatre vues, choisies dans son en-tête : **Tableau de bord**, **Dépenses**,
**Ressources** et **Outils** (qui réunit trois aides : **Flux de trésorerie**, **Régie** et
**Partage**). Un bouton **Nouveau**, dans ce même en-tête, est le point de départ de tout ce que
vous enregistrez.

![Le tableau de bord du budget](/img/screenshots/budget.png)

## La règle de l'argent

Chaque montant est stocké **exactement tel que vous l'avez tapé** et n'est jamais changé en
douce. Quelques conséquences visibles :

- Chaque montant retient s'il a été saisi **TTC** (par défaut) ou **HT**, et quel taux de TVA
  s'applique. Un interrupteur d'en-tête fait basculer le devis d'une base à l'autre.
- Si aucun taux n'est renseigné, l'application laisse les chiffres dérivés **vides** plutôt que
  de deviner. Elle vous dit quels postes un total couvre (« sur 6 des 9 postes ») au lieu
  d'imprimer un faux total.
- L'argent **réellement déplacé** se lit toujours TTC : un solde bancaire n'a qu'une lecture
  honnête.

## Le devis contre la nomenclature CNC

La **nomenclature CNC** est le plan de comptes standard qu'attend une commission française : dix
**postes** de tête (par exemple *Transports, défraiements, régie*). L'application les crée
automatiquement à la première ouverture du budget. Ces dix postes sont un **point de départ, pas
une cage** : on les renomme, réordonne ou supprime comme n'importe quelle ligne.

Pour construire un devis :

1. allez dans la vue **Dépenses** ; ajoutez un poste avec son bouton **Poste** ou utilisez les dix
   du CNC ;
2. touchez **Nouveau** et choisissez **Ajouter une ligne de devis** pour créer une **ligne** (un
   libellé, une quantité, un prix unitaire) sous un poste. Le total d'un poste est la simple somme
   de ses lignes ;
3. au besoin, **Ajouter des lignes depuis le dépouillement**, une autre réponse de **Nouveau**,
   tire les éléments du script, chacun rangé sous son poste.

**Nouveau** est la porte unique de tout ce que vous enregistrez : il demande d'abord ce qui s'est
passé (une ligne de devis à ajouter, une dépense à engager, quelque chose que vous avez payé, un
financement encaissé...), puis affiche le formulaire correspondant. Ouvert depuis une vue, il ne
propose que ce qui s'y rapporte, et **Tout afficher** rend la liste entière. Sur une fenêtre
étroite ou un téléphone, c'est le bouton **+** en bas de l'écran, et le formulaire prend tout
l'écran. Sur un téléphone, continuez à faire défiler
jusqu'au bout d'une vue pour sortir un montant de sous ce bouton.

## Le journal de caisse et les engagements

Le **journal de caisse** (Outils › Flux de trésorerie) est votre vrai livre de comptes : chaque
écriture, débit ou crédit, dans l'ordre où l'argent a bougé, avec un solde courant et un numéro
de pièce (J-001, J-002…). Son solde est toujours celui du compte entier.

- Les **dépenses hors devis sont nommées, pas cachées** : un ticket pour ce que le CNC n'avait
  pas prévu apparaît dans une ligne *Hors devis*, pour que votre total dépensé colle au réel.
- Un **engagement** est une dette : quelque chose commandé et dû mais pas encore payé. Il se
  **solde tout seul** dès que les paiements qui le nomment atteignent le montant dû — pas de
  case « payé » à cocher. La plupart du temps, le bouton d'une ligne est simplement **Payer**,
  suivi du total dû : l'engagement est créé de façon invisible derrière le paiement. On peut aussi
  **Engager cette ligne…** d'abord, et payer par échéances.

Le tableau des dépenses lit chaque poste en six colonnes : **Devis, Engagé, Payé, Reste, Coût
final** et **Écart**. Le *reste à dépenser (estimé)* est un champ de la fiche du poste, dans le
panneau de droite, où un appui sur un poste ouvre ses chiffres ; quand la place manque (fenêtre étroite,
téléphone), chaque poste est une carte qui montre le devis, puis l'engagé, le payé, le reste et l'écart.

## Les justificatifs

Une écriture du journal peut porter un **justificatif** (ticket, facture, relevé bancaire) :
**Joindre un justificatif** ou **Remplacer le justificatif** dans le dialogue de l'écriture. Le
fichier est **copié dans le projet** à l'enregistrement de l'écriture, et votre original n'est pas
touché. PDF, JPG, PNG, WEBP, BMP et GIF sont acceptés, **20 Mo au plus**.

Dans un [projet partagé](../collaboration/how-collaboration-works.md), les autres appareils ne
reçoivent que le nom du justificatif : dans le dialogue de l'écriture, **Télécharger** le fait
venir, puis **Ouvrir** l'affiche. Il faut une connexion au relais. Chaque membre du projet peut
ouvrir tous les justificatifs. Le repère du journal dit quand un justificatif n'est pas sur cet
appareil. Voir aussi [Photos et documents](resources.md#photos-et-documents).

## Le plan de financement et la régie

L'onglet **Ressources** est ce qui paie le film. Il groupe trois familles : **subventions**,
**apports** (en numéraire ou en nature) et **recettes**. Une jauge en pied montre la couverture
en deux tons : ce qui est **promis** et ce qui est **réellement arrivé**. Un apport **en nature**
est *valorisé, pas encaissé* : sa valeur est notée, mais aucun argent n'est attendu contre lui.

La **Régie** (Outils › Régie) est la passe cantine et transport, lue dans deux sens :

- **colonne de gauche, calculée** : ce que chaque journée coûte en repas et en-cas, lu
  directement sur votre plan de travail ;
- **colonne de droite, saisie** : le compte des **défraiements** par personne. Les défraiements
  de transport peuvent être chiffrés à partir d'un **barème** kilométrique.

Une bande propose de **provisionner** ces chiffres calculés dans le devis, sans jamais écraser
un montant que vous avez corrigé à la main.

## Le partage des recettes

La vue **Partage** (Outils › Partage) répartit ce que le film gagne. La règle est arithmétique :
**les recettes entrent, les apports remboursables sont retirés en premier, et seul le reste est
partagé.** La part de chaque participant s'exprime en pour mille. L'application partage au plus
juste, laisse visible le centime restant, et **énonce les parts sans les policer** : si elles ne
font pas 100 %, elle vous le montre plutôt que de bloquer. On paie quelqu'un avec **Enregistrer
un versement** ; le « payé » se lit sur le journal, jamais un compteur stocké.

## L'aide

La première fois que vous ouvrez le Budget sur un appareil, une courte aide s'ouvre d'elle-même :
quatre pages que l'on fait défiler (ou que l'on parcourt avec **Précédent** / **Suivant**, ou les
flèches du clavier), sur le bouton **Nouveau**, les trois chiffres d'un poste, ce qui paie le film
et les outils. **Passer** ou **Terminer**, ou Échap, la ferme, et le mode ne montre alors plus
l'aide de lui-même.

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

## Les quatre exports

Depuis la commande **Exporter**, chacun enregistré par un dialogue natif :

- **Devis** (PDF) — toute la nomenclature CNC, poste par poste. Le seul export qui propose une
  base de TVA.
- **Plan de financement** (PDF) — ce qui paie le film, les apports en nature tenus visiblement à
  part.
- **Journal de caisse** (XLSX) — chaque écriture dans l'ordre où l'argent a bougé, avec son
  numéro de pièce.
- **Rapport financier** (PDF) — le devis lu contre le payé et l'engagé, avec l'écart et une
  ligne *Hors devis*.

Toutes les règles d'honnêteté des écrans valent pour les documents : un total incomplet imprime
une note de couverture, un solde illisible imprime une case vide, et un export impossible (aucun
poste, aucune ressource, aucune écriture) est grisé avec sa raison.
