# Comment fonctionne la collaboration

<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: CC-BY-4.0
-->

Un projet peut être **partagé** : le réalisateur sur un ordinateur portable, l'assistant
réalisateur sur une tablette en plateau, un producteur chez lui, tous travaillant sur le même
projet, chacun sur son propre appareil. Cette page explique ce que cela signifie avant d'ouvrir
les écrans de partage eux-mêmes.

## Chaque appareil garde le projet en entier

Il n'existe pas de serveur détenant « le vrai » projet dont votre appareil ne ferait qu'emprunter
un aperçu. Chaque appareil qui rejoint un projet partagé en garde une **copie complète** — le
scénario, le dépouillement, les ressources, le plan de travail, le budget, tout — et reste
entièrement utilisable avec cette seule copie, sans aucune connexion. L'exception porte sur
certains fichiers : un document, un justificatif ou la grande version d'une photo se télécharge
quand vous le demandez (voir [Photos et
documents](../modes/resources.md#dans-un-projet-partagé)).

C'est ce qui permet à l'application de fonctionner sur un plateau sans réseau : vous continuez à
écrire, à taguer des plans, à déplacer des personnes sur le plan de travail, et chaque changement
est enregistré localement exactement comme dans un projet que vous n'auriez jamais partagé.

## Les modifications s'empilent et se fondent à la reconnexion

Tant que vous êtes hors ligne, vos modifications s'empilent simplement sur votre appareil. Dès
qu'une connexion au relais du projet partagé revient — wifi, partage de connexion, réseau de
plateau — votre appareil envoie ses modifications en attente et reçoit celles que les autres ont
faites entre-temps. Les deux côtés se retrouvent avec le même projet.

Deux personnes peuvent modifier sans risque **des champs différents d'une même fiche** en même
temps — le réalisateur ajustant le cadre d'un plan pendant que l'assistant réalisateur fixe son
jour de tournage, par exemple — et les deux changements survivent ; ni l'un ni l'autre n'écrase
l'autre.

Quand deux personnes modifient le **même** champ avant d'avoir vu le changement de l'autre, ce qui
se passe dépend de ce que le champ contient. Une valeur courte — un nom, une date, un montant, un
statut — revient à la dernière modification, et la valeur remplacée est gardée dans une liste
discrète que vous pouvez consulter et reprendre. Un texte plus long — notes, description, cadre
d'un plan — n'est jamais perdu en silence : les deux versions sont gardées et l'application vous
demande de choisir. Il en va de même pour une fiche supprimée par quelqu'un pendant qu'un autre la
modifiait, et pour un passage du scénario que deux personnes ont réécrit en même temps. Le partage
ne bloque toujours pas votre travail en attendant ce choix : la question attend simplement dans
l'onglet **Conflits** que quelqu'un y réponde. [Conflits, alertes et noms](conflicts-and-alerts.md)
détaille chaque cas et la façon de le régler.

Le texte du scénario est fusionné ligne à ligne, comme le ferait un outil de gestion de versions :
deux personnes qui tapent dans des passages différents ne se heurtent jamais, et ce qu'un collègue
écrit ailleurs dans le texte apparaît dans votre éditeur sans déplacer votre curseur.

## L'indicateur d'état de synchronisation

Une fois un projet partagé, un petit indicateur se place dans la barre d'état de l'espace de
travail, visible depuis chaque mode. Il indique en un coup d'œil où en est votre appareil par
rapport au reste du projet :

- **En sync** — tout ce que vous et les autres avez fait est réconcilié ; rien n'est en
  attente.
- **Synchronisation…** — des modifications sont en train d'être envoyées ou reçues.
- **Hors ligne · 3 modifications en attente** — le nombre indique combien de vos propres
  modifications attendent encore d'être envoyées. C'est normal et attendu dès que l'appareil n'a
  pas de connexion au relais ; rien n'est perdu, cela n'est simplement pas encore parti. Quand le
  nombre n'est pas connu, l'indicateur affiche « Hors ligne · modifications en attente ».
- **Erreur de synchronisation** — quelque chose que le relais lui-même a refusé, qui mérite un
  coup d'œil plutôt qu'une simple coupure de connexion ; le panneau ci-dessous le détaille sous la
  forme « Erreur du relais : … ».

Cliquez sur l'indicateur pour ouvrir un panneau de quatre actions : **Synchroniser maintenant** ;
**Afficher le QR d'invitation** et **Ré-appairer…**, qui ouvrent toutes deux l'[écran de
partage](sharing-a-project.md) du projet ; et **Changer de relais…**, qui pointe le projet vers un
autre relais (voir [Le relais de plateau](on-set-server.md)). L'indicateur, et son panneau,
n'apparaissent qu'une fois le projet partagé — un projet non partagé n'affiche ni l'un ni l'autre.
Sur un projet ouvert en aperçu en lecture seule, le panneau est là, mais ses actions sont
retirées.

## La présence : qui d'autre l'a ouvert

Une grappe de petits avatars ronds dans la barre d'outils supérieure, juste avant **Exporter**,
montre chaque appareil ayant actuellement le projet ouvert, le vôtre compris — jamais les
personnes qui en possèdent simplement une copie quelque part, seulement celles qui l'ont ouvert à
l'instant. Chaque avatar porte l'initiale du nom de l'appareil ou, à défaut, de son système
(par exemple L pour Linux, W pour Windows) ; au-delà de trois, les autres se replient dans une
pastille « +2 ». Survolez un avatar pour voir son nom et son mode, ou cliquez sur la grappe pour
ouvrir la liste « Sur ce projet », avec le nombre de connectés et, pour chaque appareil, son nom —
ou, à défaut, le système et les trois derniers caractères de son identifiant, comme « Linux · a3f »
— et **le mode** dans lequel il travaille (Scénario, Planning, Budget…), ce qui suffit souvent à
lui seul à savoir s'il est prudent, par exemple, de réordonner le planning.

Il n'y a pas de comptes. La première fois que vous partagez un projet ou que vous en rejoignez un,
l'application demande **un nom pour la synchro** — le vôtre, ou celui de l'appareil, comme « Julie »
ou « Tablette régie ». **Plus tard** permet de passer (elle redemande la fois suivante), et vous
pouvez le changer à tout moment dans les réglages de l'application. Avec un nom, l'avatar en porte
l'initiale et la liste l'affiche ; sans nom, un appareil se distingue par sa propre couleur, par
l'initiale de son système et par un court identifiant comme « Linux · a3f ». Le vôtre est toujours
listé en premier, cerclé de la couleur d'accent et marqué « Vous ». La présence est entièrement en
direct — elle ne dit rien de qui *a* modifié quelque chose, seulement de qui est *actuellement* sur
le projet — et disparaît avec l'indicateur de synchronisation sur un projet non partagé.

Ce même nom sert à l'onglet Conflits et aux alertes pour dire qui a fait quoi.

## Pour la suite

- [Conflits, alertes et noms](conflicts-and-alerts.md) pour ce qui se passe quand deux personnes
  touchent à la même chose.
- [Partager un projet](sharing-a-project.md) pour inviter le reste de l'équipe.
- [Rejoindre un projet](joining-a-project.md) pour l'appareil qui reçoit l'invitation.
- [Le relais de plateau](on-set-server.md) pour un tournage avec son propre relais local.
- [Travailler sur tablette ou téléphone](tablet-and-phone.md) pour les dispositions sur petit
  écran.
