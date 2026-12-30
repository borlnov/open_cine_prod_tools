# Conflits, alertes et noms

<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: CC-BY-4.0
-->

Sur un [projet partagé](how-collaboration-works.md), deux personnes peuvent modifier la même chose
avant que l'une ait vu le changement de l'autre. Cette page explique ce que fait alors
l'application, ce qu'elle vous demande de trancher, et les quelques points qu'elle signale ensuite.
Rien de tout cela ne vous empêche jamais de travailler : une question attend qu'on y réponde, et le
projet continue entre-temps.

## Ce qui devient un conflit

Quand deux appareils changent la même chose sans avoir vu le changement de l'autre, l'application
regarde **ce qui** a été changé.

| Ce qui a changé | Ce qui se passe |
| --- | --- |
| Des champs différents d'une même fiche | Les deux changements restent. Rien à trancher. |
| Une valeur courte — un nom, une date, une heure, un montant, un statut, un lien | La dernière modification reste, et la valeur remplacée est listée pour que vous puissiez la reprendre. Rien à trancher. |
| Un texte plus long — notes, description, cadre d'un plan, notes d'une journée | **Un conflit.** Les deux versions sont gardées et quelqu'un choisit. |
| Un passage du scénario que deux personnes ont réécrit | **Un conflit.** |
| Une fiche supprimée par une personne pendant qu'une autre la modifiait | **Un conflit.** |
| Quelque chose ajouté par une personne dans une fiche qu'une autre a supprimée | **Un conflit**, sur la fiche supprimée. |

Rien n'est jeté pour faire disparaître un conflit : la version qui n'est pas restée est conservée
dans la carte jusqu'à ce que le conflit soit réglé, et trente jours après.

## L'onglet Conflits

Chaque mode a un onglet **Conflits** dans son panneau de droite, à côté de **Versions**. Le nombre
sur l'onglet est celui des conflits en attente. L'onglet montre les conflits du mode où vous êtes ;
un sélecteur en haut, **Tous les modes**, affiche ceux de tous les modes.

On vous signale un conflit à quatre endroits, jamais par une boîte de dialogue qui vous
interrompt :

- le nombre sur l'onglet Conflits ;
- une petite pastille sur l'icône de chaque mode qui a un conflit, dans la barre du bas (sur un
  téléphone, les modes que la barre ne montre pas mettent la leur sur **Plus**) ;
- un nombre dans le panneau de l'indicateur de synchronisation, avec une action **Voir** qui ouvre
  l'onglet ;
- un bref avis quand arrive un conflit qui touche quelque chose que **vous** avez modifié, disant
  qui l'a changé ou supprimé en même temps que vous.

Chaque conflit est une **carte**. Elle dit où se trouve la chose (mode, puis fiche, puis champ),
quelle version est **restée** et laquelle est **perdue**, qui a écrit chacune et quand, et ce que
vous pouvez faire. **Aller à l'objet** vous amène à la fiche elle-même, dans son mode.

### Trancher

Pour un texte, une carte propose trois réponses :

- **Garder** — la version restée reste. L'autre est archivée avec la carte.
- **Prendre l'autre** — la version mise de côté remplace celle qui était restée.
- **Modifier…** — ouvre un éditeur qui montre côte à côte la version actuelle et la version
  perdue, pour écrire le résultat à la main.

Remplacer tout le texte du scénario par celui de l'autre est la seule réponse qui demande d'abord
une confirmation, car elle remplace tout ce qui a été écrit depuis.

Quand une fiche a été supprimée pendant que quelqu'un la modifiait, les réponses sont
**Restaurer** et **Laisser supprimé**. Restaurer ramène la fiche avec les modifications qui lui
avaient été faites ; Laisser supprimé la garde supprimée. Une séquence du scénario fait exception :
elle a été supprimée parce que son titre a quitté le texte, elle ne peut donc pas être ramenée, et
sa carte ne propose que **Laisser supprimé**.

Quand quelqu'un a ajouté des choses dans ce qui a été supprimé — « Léa y ajoutait ou modifiait
2 plans et 1 décor » — la carte le dit en toutes lettres, par type, et **Voir où** liste les
emplacements. Restaurer la fiche ramène ce travail avec elle ; la laisser supprimée le garde
caché. Les plans ajoutés à une séquence coupée ne sont pas perdus : ils apparaissent sous **Plans
orphelins** dans le découpage.

### Dans le scénario

Dans le scénario, seule la version restée figure dans le texte : le scénario reste donc toujours
valide et exportable. Une barre ambre verticale, dans la marge gauche, longe chaque passage qui a un
conflit ; cliquez dessus pour ouvrir la carte sur place (la source Fountain teinte le passage à la
place). La liste des séquences marque la séquence d'une pastille, et l'inspecteur dit combien de
passages de la séquence sont en conflit, avec un **Voir** qui ouvre l'onglet. Pendant que vous
tapez, ce qu'un collègue écrit ailleurs est fusionné dans votre éditeur sans déplacer votre curseur
; si le passage sous votre curseur a changé, un bref avis dit qui l'a modifié.

### Après votre décision

Un conflit tranché passe dans la section **Résolus**, en bas de l'onglet, repliée, avec qui a
décidé quoi et la version écartée. Il y reste **30 jours**, puis disparaît. Comme il reste
consultable, **Prendre l'autre** n'est pas un saut dans le vide. Si deux personnes tranchent le même
conflit différemment pendant qu'elles sont hors ligne, la carte se rouvre, dit qui a décidé quoi, et
vous laisse choisir parmi les issues.

### Les valeurs courtes écrasées

La section **Écrasés automatiquement**, repliée elle aussi et sans nombre sur l'onglet, liste les
valeurs courtes qu'une modification plus récente a remplacées, regroupées par fiche. **Reprendre**
remet l'ancienne valeur en place ; c'est une modification ordinaire, que vos collègues verront comme
telle.

### Travailler hors ligne

Un conflit n'est trouvé que lorsque les deux appareils se retrouvent. Hors ligne, vous continuez
simplement : vos modifications attendent sur votre appareil, et quand la connexion revient,
l'application les fusionne. Un éventuel conflit apparaît alors comme n'importe quel autre, et rien
n'est perdu entre-temps. Un projet ouvert en aperçu en lecture seule montre les cartes mais retire
toutes les réponses.

## Les noms

Les cartes, les avis et la liste de présence disent **qui** a fait quelque chose par le nom de
l'appareil. La première fois que vous partagez un projet ou que vous en rejoignez un, l'application
demande « Comment vous présenter aux autres ? » — votre nom, ou celui de l'appareil, comme « Julie »
ou « Tablette régie ». **Plus tard** passe cette étape, et elle redemande la fois suivante. Vous
pouvez changer le nom à tout moment dans les réglages de l'application, sous **Nom pour la
synchro**. Un appareil sans nom se reconnaît à son système et à un court identifiant, comme « Linux
· a3f », ou apparaît comme « Appareil sans nom · a3f » quand son système est inconnu. Deux appareils
qui portent le même nom l'affichent chacun suivi de leur court identifiant. Sur votre propre
appareil, une carte dit « Vous ».

## Les alertes

Un conflit est une question sur quelque chose que deux personnes ont changé en même temps. Une
**alerte** est autre chose : un point que l'application remarque dans le projet une fois les
changements fusionnés, et que vous voudrez peut-être regarder. Une alerte n'est jamais un conflit,
n'est jamais comptée avec eux, et ne s'accompagne jamais d'une pastille ni d'un avis.

Dans un projet partagé, l'onglet **Alertes** apparaît dans le panneau de droite des modes que les
alertes concernent — aujourd'hui les **ressources**, le **budget** et la **production** — à côté de
Versions, avec un petit nombre grisé. Un mode qu'aucune alerte ne peut concerner, et un projet non
partagé, n'ont pas cet onglet. L'onglet montre les alertes du mode où vous êtes : les personnes,
lieux, décors, éléments, rôles et périodes des ressources, les écritures de caisse, engagements et
défraiements du budget, et les tâches de la production.

Il y en a de deux sortes.

**Les doublons.** Deux personnes ont chacune ajouté à la main la même chose sans le savoir : deux
personnes de même nom, deux lieux de même nom et de même ville, deux décors d'un même lieu et d'un
même nom, deux éléments d'une même catégorie et d'un même nom, deux rôles d'un même nom. La carte
dit ce que l'application en pense — « 2 personnes semblent être la même » — et liste chacune avec
son emplacement, qui l'a ajoutée et quelques valeurs qui les distinguent (une adresse e-mail, un
numéro de téléphone, une ville). **Voir** vous amène à chacune. Deux choses de même nom ajoutées par
une même personne, ou qu'une adresse e-mail ou un numéro de téléphone distingue, ne sont jamais
signalées : c'est voulu.

- **Fusionner** n'est proposé que pour les rôles. Il réunit les rôles en un seul : distribution,
  plans, dépouillement et planning passent à celui qui reste, et les autres sont supprimés. Il
  demande d'abord une confirmation.
- **Ce n'est pas un doublon** retire l'alerte **pour tout le monde** sur le projet. Elle ne revient
  que si l'une des choses comparées change.

Pour les personnes, lieux, décors et éléments, l'application ne fusionne jamais rien d'elle-même :
vous choisissez lequel garder et supprimez l'autre dans son propre mode.

**Les contradictions.** Quelque chose qu'une fusion a laissé et qui n'a pas de sens, dit en une
phrase avec un **Voir** — une écriture de caisse qui a à la fois un débit et un crédit, une période
qui se termine avant d'avoir commencé, une tâche dont l'échéance précède son début, un engagement
rattaché à une ligne de budget d'un autre poste. Corrigez la fiche ; l'alerte disparaît d'elle-même.

## Quand une personne est supprimée

Supprimer une personne efface ses informations personnelles — coordonnées, adresse et notes — et
cela ne peut pas être annulé. Dans un projet partagé, l'effacement se propage à tous les appareils.
Restaurer une ancienne version du projet ne ramène jamais la personne, sur aucun appareil, et ce
qu'un conflit ou une décision avait enregistré à son sujet est effacé. Si quelqu'un modifiait la
fiche d'une personne pendant qu'un autre l'effaçait, aucun conflit n'est créé : l'effacement
l'emporte, et les informations sont vides sur tous les appareils. Une alerte écartée au sujet de
cette personne est elle aussi abandonnée.

Sa photo et ses documents sont aussi supprimés de tous les appareils et du relais, avec les limites
dites dans [Ce qu'efface la suppression d'une
personne](../modes/resources.md#effacement-personne).

## Tous les appareils doivent se mettre à jour ensemble

Tous les appareils d'un projet partagé doivent utiliser une version de l'application qui connaît les
conflits. Un appareil resté sur une version plus ancienne garde son travail et peut encore
l'envoyer, mais **il ne reçoit plus** ce que font les autres : son indicateur le montre hors ligne
jusqu'à sa mise à jour. Ce qu'il envoie est appliqué quand c'est possible, et le panneau de
synchronisation des autres le dit : « Un appareil utilise une version plus ancienne de l'app. Ses
modifications s'appliqueront dès qu'il sera mis à jour ; rien d'autre n'est bloqué. » Ses
modifications faites en même temps que celles d'un autre ne sont pas repérées comme des conflits. Un
appareil sur une version plus récente que la vôtre dit l'inverse — « Mettez celle-ci à jour pour
appliquer ses modifications. » — et attend que vous la mettiez à jour. Mettez à jour tous les
appareils, tablettes de plateau comprises, avant un tournage partagé.

## Pour la suite

- [Comment fonctionne la collaboration](how-collaboration-works.md) pour la vue d'ensemble du
  partage.
- [Versions du projet](../concepts/project-versions.md) pour garder un point de repère avant une
  modification délicate.
