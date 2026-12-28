# Ressources

<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: CC-BY-4.0
-->

Le mode Ressources répond à la question : « qui tourne le film, où, et avec quoi ? » Il
s'organise en quatre onglets dans le panneau de gauche — **Personnes**, **Rôles** (le casting),
**Lieux** et **Éléments**. Sélectionner une fiche ouvre au centre sa feuille éditable (qui est
elle-même l'inspecteur), avec un onglet **Versions** partagé à droite. Sur une fenêtre étroite
(téléphone, petite tablette), les listes et leurs boutons d'ajout sont dans le panneau de gauche :
une tablette l'ouvre avec le bouton du panneau de gauche de la barre d'outils, et un téléphone
s'ouvre dessus, le ferme quand vous choisissez ou créez une fiche, et y revient avec ce bouton ou
le bouton retour d'Android. Une fiche s'y lit sur une seule colonne : la photo au-dessus des champs,
et les cartes les unes sous les autres.

![Le mode Ressources et une fiche de personne](/img/screenshots/resources.png)

## Le carnet d'adresses (Personnes)

Personnes est votre liste de contacts maîtresse. Une personne n'apparaît qu'**une fois**, quel
que soit le nombre de casquettes qu'elle porte : la même personne peut être un rôle du casting,
un poste de l'équipe et le propriétaire d'un décor, sans que son nom soit jamais recopié.

- **Photo** : l'avatar de l'en-tête est un emplacement, pas un champ. Tant qu'il est vide, le
  toucher ouvre un menu pour **Ajouter une photo…** et choisir une couleur de repli. Dès qu'il
  montre une image, le toucher ouvre la photo en grand, et le bouton **…** dans son coin propose
  **Remplacer la photo…**, **Retirer la photo** et la couleur. La photo apparaît d'elle-même dans
  la liste et sur l'avatar du casting.
- **Édition** : les champs libres s'enregistrent seuls, avec un court délai. Un champ mal rempli
  (une adresse e-mail invalide, par exemple) est **signalé** sans refuser ce que vous avez tapé.
- **Suppression** : la feuille se termine par **Supprimer cette personne**, qui **demande
  d'abord** confirmation. Elle efface ses informations personnelles, sa photo et ses documents
  (voir [Ce qu'efface la suppression d'une personne](#effacement-personne)).

## Le casting (Rôles)

Rôles est la liste du casting. Les rôles sont **réconciliés depuis le scénario** plutôt que
saisis : chaque personnage du script — qu'il soit signalé dans un dialogue ou seulement nommé en
majuscules dans une action — reçoit un rôle. On peut aussi en ajouter à la main.

**Distribuer un rôle**, c'est le relier à une personne (jamais recopier un nom). Cela passe par
les **candidatures**, sur la feuille du rôle :

- La feuille du rôle liste qui a été vu pour le personnage. Chaque candidature porte un statut,
  une date d'audition, des notes privées, et le classement de la direction de casting.
- Huit statuts : *repéré, à rencontrer, vu, présélectionné, retenu, non retenu, s'est désisté,
  indisponible*. L'ordre est une commodité de lecture, pas un parcours imposé. Un candidat que
  vous ajoutez démarre en *repéré*.
- **Retenir** une candidature distribue le rôle et bascule automatiquement les autres
  candidatures encore en lice sur « non retenu ». La candidature retenue est épinglée en tête.

**La garde-robe d'un rôle** (ce qu'un rôle porte, transporte, avec quoi il est maquillé) s'ajoute
depuis la feuille du rôle, puisée dans le même catalogue d'**Éléments**. Supprimer un rôle ne
supprime jamais l'élément : un manteau survit au personnage qui l'a porté.

## Décors et sous-décors

Un **décor** (lieu) contient un ou plusieurs **sous-décors** ; le sous-décor est ce qui
appartient au lieu. Le lieu d'un sous-décor se choisit à sa création et ne se change qu'en
**déplaçant** le sous-décor vers un autre lieu — un sous-décor mal classé se répare, il ne se
supprime pas. Les séquences se relient à des sous-décors. Le **code** d'un sous-décor (A, B… AA)
est attribué par l'application, numéroté sur tout le projet, et jamais saisi.

## Le catalogue des éléments

Un **élément** est tout ce qui doit être présent un jour de tournage et n'est pas une personne :
accessoires, costumes, véhicules, animaux… dans un seul catalogue, avec une catégorie et une
sous-catégorie libre. Les mêmes colonnes de suivi s'appliquent à tout : propriétaire, qui
l'apporte, sécurisé, prêt, rendu, et où. Son **code** (par exemple PRP-3) est attribué par
l'application et réécrit si vous changez sa catégorie.

### Quand un élément loué ou emprunté doit repartir

Sur la feuille d'un élément **loué** ou **emprunté**, la carte **Suivi** propose **À rendre le** :
choisissez le jour puis, si vous la connaissez, l'**Heure**. La croix efface les deux. Si
vous changez la provenance de l'élément, la date n'est plus affichée ni annoncée, mais elle est
conservée.

Dans la liste, le jour venu, l'élément affiche **À rendre 18:00** (ou **À rendre aujourd'hui**
quand aucune heure n'est donnée) en ambre, à la place de son état de suivi. La mention passe à
**Retour dépassé** en rouge à partir de l'heure indiquée, ou dès le lendemain s'il n'y en a pas.
Cocher **Rendu** la retire. La recherche trouve aussi ces mots.

### Ce qu'a tourné un boîtier

Dès que le mode Plateau a enregistré des prises avec un élément comme boîtier d'une caméra, la
feuille de cet élément (catégorie *Image*) montre une carte **Au plateau** : **En service : caméra
A** tant qu'il est le dernier boîtier noté sur cette caméra et qu'il n'est pas rendu, et **Reels :
A001, A002** pour les reels qu'il a enregistrés.

## Photos et documents

Une personne, un décor et un élément peuvent avoir des photos : celle d'une personne ou d'un
élément depuis l'emplacement en tête de la fiche, les **Photos de repérage** d'un décor avec
**+ Ajouter une photo**. La carte **Droit à l'image** d'une personne et la carte **Autorisation de
tournage** d'un décor reçoivent un document avec **Ajouter un document…**, qu'on retire
avec **Retirer ce document**. L'autorisation propose aussi **Remplacer le document…** ; sur la
carte **Droit à l'image**, retirez le document, puis ajoutez le nouveau. [Le budget](budget.md)
fait de même avec les justificatifs.

Chaque fichier ajouté est **copié dans le projet**, dans un dossier `assets` à côté du fichier
`.ocpt`. Votre fichier d'origine, sur votre disque, n'est jamais modifié, déplacé ni supprimé, et le
projet ne le suit pas : pour prendre une version plus récente, remplacez-le dans le projet.

- Une **photo** est réduite (2048 pixels sur le grand côté, 2 Mo au plus). JPG, PNG, WEBP, BMP et
  GIF sont acceptés.
- Un **document** est copié tel quel : PDF, JPG, PNG, WEBP, BMP ou GIF, **20 Mo au plus**. Un
  fichier trop lourd, d'un autre type ou illisible est refusé avec un message, et rien n'est ajouté.

Retirer ou remplacer un fichier l'enlève de la fiche mais garde l'ancienne copie dans le dossier,
et sur le relais d'un projet partagé : seule la suppression d'une personne efface des fichiers.

Touchez une photo d'une fiche pour la voir en grand. **Ouvrir**, sous un document, en confie une
copie à l'application par défaut de l'ordinateur, ou au menu de partage sur un téléphone ou une
tablette ; les changements faits là ne reviennent pas dans le projet.

### Dans un projet partagé

- La **petite version** de chaque photo arrive d'avance sur tous les appareils. La grande est
  téléchargée quand quelqu'un ouvre la photo, qui montre la petite en attendant.
- Un **document** n'arrive qu'avec son nom. Touchez **Télécharger** pour le faire venir, puis
  **Ouvrir**. Sans connexion au relais, un message dit que le téléchargement a échoué : réessayez
  une fois connecté. Un document téléchargé reste sur votre appareil.

**Chaque membre d'un projet partagé peut ouvrir tous les documents**, quoi qu'ils contiennent. Ne
les charger qu'à la demande économise de la place et ne protège rien. Ne partagez un projet qu'avec
des personnes qui peuvent tout y lire.

Un projet fait avec une version antérieure ne faisait que désigner vos fichiers. L'application les
copie d'elle-même, en arrière-plan, à l'ouverture du projet (ou à la restauration d'une version) sur
un appareil qui les a. Dans un projet partagé, ou qui l'a été, votre appareil ne copie pas un
fichier qu'un autre appareil a désigné, et dans un projet que vous avez rejoint par une invitation,
il n'en copie aucun que le projet ne faisait que désigner. Un fichier resté sans copie (introuvable,
de plus de 20 Mo, d'un autre type, illisible) est **Fichier introuvable** sur les autres appareils :
ajoutez-le de nouveau.

### Ce qu'efface la suppression d'une personne {#effacement-personne}

Supprimer une personne supprime aussi sa photo et ses documents du dossier du projet et, dans un
projet partagé, de tous les autres appareils et du relais. Vos fichiers d'origine ne sont pas
touchés. L'effacement n'atteint **pas** :

- un appareil qui n'ouvre plus jamais le projet, ou ne se reconnecte plus ;
- un appareil resté sur une version antérieure de l'application : il garde les fichiers ;
- les justificatifs du budget et les photos de raccord qui nomment ou montrent la personne : ils
  tiennent à l'écriture ou au tournage. Vous pouvez les retirer vous-même, mais cela n'efface pas
  non plus les fichiers : les copies restent dans les dossiers du projet, et sur le relais d'un
  projet partagé ;
- un fichier qu'une autre fiche détient aussi (la même image ajoutée deux fois) : il reste avec
  cette fiche, et sur le relais ;
- un projet qui n'est plus partagé : les autres appareils ne sont pas prévenus ;
- un paquet (`.ocptz`) déjà exporté, ou une copie du dossier du projet faite à la main ;
- un relais trop ancien pour supprimer des fichiers, tant qu'il n'est pas mis à jour ;
- la copie qu'une autre application a gardée d'un document ouvert ou partagé ;
- une sauvegarde de la base de données du relais faite avant la suppression.

**Ce qu'un relais garde du passé.** Un relais détient aussi les anciennes modifications du projet et
une copie complète de celui-ci. Quand tout le monde a mis à jour l'application, et que le relais est
à jour lui aussi, les informations de la personne supprimée en sortent également, à la prochaine
connexion d'un appareil. Un relais qui n'est pas mis à jour les garde. Un appareil resté sur une
version antérieure de l'application peut aussi les y remettre, en partageant de nouveau le projet ou
en changeant son relais.

Un appareil qui garde une modification en attente d'une version plus récente de l'application ne
nettoie pas le relais ; un autre appareil s'en charge.

## Confirmations

Chaque suppression sur une feuille — personne, rôle, sous-décor, élément — et **Retirer ce
candidat** demandent d'abord confirmation, par un dialogue dont le libellé varie selon l'action.
Retirer une photo ou un document d'une fiche aussi : dans un projet partagé, il disparaît pour
tous les membres.

## Les deux documents

- **Classeur (XLSX)** à quatre feuilles : personnes, rôles, décors, éléments. La feuille des
  éléments indique dans la colonne **À rendre le** quand un élément loué ou emprunté doit repartir.
- **Liste de contacts (PDF)** — toute l'équipe et le casting sur une feuille à faire circuler,
  groupés par département. Il n'y a délibérément **aucune adresse postale**, puisque cette
  feuille circule auprès de tout le monde.

Une recherche dans la barre d'outils filtre la liste de l'onglet actif, en ignorant les accents
(« lea » trouve « Léa »).

## L'aide

La première fois que vous ouvrez le mode Ressources sur un appareil, une courte aide s'ouvre
d'elle-même : six pages que l'on fait défiler (ou que l'on parcourt avec **Précédent** /
**Suivant**, ou les flèches du clavier), sur les quatre listes, les rôles qui viennent du scénario,
le choix d'un comédien parmi les candidats, les indisponibilités, le matériel à rendre, et les
photos et documents. **Passer** ou **Terminer**, ou Échap, la ferme, et le mode ne montre alors
plus l'aide de lui-même.

- Cochez **Ne plus afficher l'aide à l'ouverture des modes** pour couper l'aide automatique de tous
  les modes.
- **Aide de ce mode**, dans le menu **⋮** de la barre d'outils, la rouvre à tout moment.
- Dans les réglages de l'application, l'interrupteur **Aide** remet l'aide automatique : chaque
  mode montre alors de nouveau son aide à sa prochaine ouverture.
- Elle ne s'ouvre pas d'elle-même pendant que vous regardez une ancienne version, ni quand vous
  arrivez d'un autre mode ou d'un conflit pour voir une fiche précise ; elle attend l'ouverture
  suivante.

Elle est gardée sur l'appareil, jamais dans le projet.
