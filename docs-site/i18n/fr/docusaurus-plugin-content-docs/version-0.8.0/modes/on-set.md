# Plateau

<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: CC-BY-4.0
-->

## À quoi sert ce mode

Le mode Plateau suit le tournage **depuis le plateau lui-même** : quel plan se tourne
aujourd'hui, comment s'est passée chaque prise, et de quoi le plan suivant aura besoin. Il se
place entre le plan de travail et le budget dans le sélecteur de mode, car il lit le plan de
travail (ce qui est prévu pour la journée) et le découpage (ce qu'est chaque plan) et y réécrit
ce qui s'est réellement passé.

Il est pensé pour un **téléphone ou une tablette tenus d'une main**, dans une équipe où chacun
regarde le même tournage depuis son métier. Tout se touche avec de grandes zones tactiles, et
chaque geste est transmis aux autres appareils de l'équipe en une seconde environ quand le projet
est [partagé](../collaboration/sharing-a-project.md).

![L'écran de prise de la scripte sur un téléphone](/img/screenshots/on-set-phone-take.png)

Comme le plan de travail, le mode lit **tous les épisodes à la fois** : une journée de tournage
n'appartient à aucun épisode, il n'y a donc pas de sélecteur d'épisode ici.

## La journée et votre rôle

Le mode suit **une journée de tournage à la fois**. À l'ouverture, il choisit la journée
d'aujourd'hui ; à défaut la prochaine à venir, à défaut la dernière tournée. Un projet sans
journée de tournage affiche **Aucune journée de tournage planifiée** et un bouton **Ouvrir le
Planning**, car aucun plan ne peut être désigné sans journée.

La pastille de la barre d'outils (par exemple `J2 · Scripte`) ouvre la feuille **Journée**, où
vous choisissez :

- **La journée** que vous suivez. Ce n'est qu'un affichage : en changer ne déplace rien chez les
  autres.
- **Votre rôle.** Il y en a sept, et le choix n'est retenu que sur votre appareil.
- **La taille du texte** (Normal, Grand, Très grand), elle aussi propre à votre appareil.
- L'option **Suivi des cartes**, décrite [plus bas](#suivre-les-cartes).

Un rôle est **un affichage, pas une permission**. En changer ne fait rien perdre, et les mêmes
données se présentent autrement : la scripte voit les verdicts, le chef opérateur voit les
caméras, l'ingénieur du son voit les enregistreurs (voir [Les sept rôles](#les-sept-rôles)).

## À suivre et le plan en cours

**À suivre** liste les blocs de la journée dans l'ordre et les heures du plan de travail. Un plan
est une ligne à toucher ; un [son seul](#sons-seuls) prévu montre un micro ; un repas ou un
déplacement est une ligne grise qui ne donne que son heure.

Toucher un plan l'**affiche** : une bannière en haut montre toujours le code du plan et sa
description, et le plan en cours de la journée ne change pas. La scripte et la réalisation appuient
ensuite sur **En faire le plan en cours** pour en faire le plan tourné, et tous les appareils de
l'équipe le suivent ; ce bouton n'est pas proposé aux autres rôles, qui ne changent jamais le plan
en cours. Un plan que l'on regarde est marqué **Consulté**, et **Direct ▸** ramène au plan en cours.

Pour le plan en cours :

- **Valider le plan** dit qu'il est terminé. Le statut du plan dans le découpage devient *tourné*,
  et le plan de travail l'affiche aussi. **Annuler la validation** revient en arrière, et **À
  refaire** marque le plan à retourner.
- Un plan sans prise affiche **Aucune prise pour ce plan**.
- Le bouton central de la barre du bas est le prochain geste utile : **Prise n** pour lancer la
  prise suivante, **Direct ▸** pendant que vous consultez un autre plan, ou `3/8 ▸` — plans faits
  sur plans prévus — une fois le plan en cours validé et un autre plan à suivre.

La barre d'état compte les plans validés de la journée.

## La prise

Une **prise** est un essai d'un plan. Chacune a un numéro, la journée où elle a été faite, un
chronomètre et le verdict de la scripte.

- **Démarrer / Arrêter** lance le chronomètre de la prise. Il continue de tourner si vous quittez
  le mode et y revenez. La durée est écrite à l'arrêt.
- **Bonne**, **En partie** et **Pas bonne** sont les verdicts : **En partie** est pour la prise
  qui a du bon et du moins bon. Toucher le verdict qu'une prise a déjà l'efface
  (**Sans verdict**).
- **Cerclée** marque *la prise que la réalisation garde pour le montage*. Son numéro est entouré
  dans le journal et sur le rapport. Un plan qui a des prises, dont aucune n'est cerclée, et qui
  n'est pas encore validé affiche un rappel, **Aucune prise cerclée**, pour ne pas oublier le
  choix.
- **‹ et ›** passent en revue les prises précédentes du plan. Une prise passée n'a pas de
  chronomètre.
- Le menu **⋯** propose **Sauter au numéro…** (quand le clap a pris de l'avance sur
  l'application ; on ne saute que vers le haut), la **Légende des marques** et **Supprimer la
  prise**, qui demande confirmation : tout autre geste sur une prise se défait par le suivant.
  Supprimer la dernière prise d'un plan rend son numéro à la suivante.

Dans un [aperçu en lecture seule](../concepts/read-only-preview.md), les marques s'affichent et
tout bouton qui écrirait est retiré.

### Les notes sur une prise

**Ajouter une note** ouvre une feuille de phrases toutes prêtes, présentées en **pastilles** :
*Flou*, *Perche dans le champ*, *Bafouille*, *Regard*, *Faux départ*, *Incomplète*,
*Préférée*… Elles sont rangées par famille (Image, Son, Jeu, Texte, Raccord, Forme,
Réalisation, Autres) ; les plus utilisées viennent d'abord sous **Les plus utilisées**, et vous
pouvez chercher, ou taper la vôtre avec **Créer**. Une pastille touchée par erreur s'enlève par
sa croix.

L'application pose **au plus une question**, et seulement quand il y a matière à hésiter :
**Qui ?** pour une note de texte sur un plan à plusieurs personnages, **Quelle caméra ?** pour
une note d'image sur une prise à deux caméras ou plus, **Quel micro ?** pour une note de son
quand les enregistreurs portent plusieurs micros. Chaque question a sa sortie (**Sans préciser**,
**Toutes**).

Les notes s'affichent sur l'écran de la prise et dans le journal, et s'impriment sur le [rapport
scripte](#le-rapport-scripte).

### Le journal des prises

**Prises**, dans la barre du bas, ouvre le journal, en trois segments : **Ce plan** (ses prises,
la plus récente d'abord, avec le numéro cerclé, le verdict et la durée), **La séquence** (les
autres plans de la séquence qui ont des prises ; touchez-en un pour le consulter) et **Sons
seuls**.

## Caméras, enregistreurs et reels

Sous la ligne des verdicts, la **ligne des appareils** résume ceux qui enregistrent la prise (un
carré par caméra, puis **N numéros à vérifier** ou **Numéros vérifiés**). Elle ouvre **Appareils
· prise N**, qui contient une carte par **caméra** et par **enregistreur**.

- Un appareil se déclare la première fois qu'on en a besoin : **Ajouter un appareil** demande
  **Caméra** ou **Enregistreur**, et propose la prochaine lettre libre. La première caméra, `A`,
  et le premier enregistreur, `Son`, naissent avec la première prise.
- Un **Reel** est le numéro qu'un appareil écrit dans les noms de ses fichiers (`A003` ; pour un
  enregistreur, un **Dossier** du jour comme `261209`). Il n'est jamais réutilisé. **Nouveau
  reel** (ou **Nouveau dossier**) ouvre le suivant, et le numéro de fichier repart au premier
  clip.
- Chaque prise porte le **numéro de fichier** de chaque appareil. Un appareil qui numérote **À la
  suite** se voit proposer le numéro qui suit le dernier (`C012`, puis `C013`) ; un appareil
  **Comme le clap** suit le plan et la prise. Utilisez − et + ou saisissez le numéro.
- Un numéro est **à vérifier** (cadre en pointillés, cadenas ouvert) jusqu'à ce que vous le
  **vérifiiez** avec l'équipe (cadre plein, cadenas fermé). Vérifier un numéro vérifie aussi les
  numéros précédents non vérifiés du même appareil et du même reel, et dit combien (**Vérifié,
  ainsi que N prises précédentes**, avec **Annuler**).
- Si vous corrigez un numéro, l'application demande **Décaler aussi les N prises suivantes ?**
  pour que les fichiers suivants suivent : **Décaler**, ou **Celle-ci seulement**.
- Chaque appareil a aussi son propre avis, **Bonne**, **En partie** ou **Pas bonne**. Il ne change
  jamais le
  verdict de la scripte sur la prise.
- **Focale montée** note la focale d'une caméra : touchez-la pour la saisir, ou choisissez l'une des
  focales déjà saisies sur le projet, ou prévues au découpage. Quand le découpage prévoit une
  focale, elle est proposée là et rien n'est écrit avant que vous enregistriez. **Micros…** liste
  ceux d'un enregistreur par genre (**Perche**, **Cravate (HF)**, **Appoint**, **Autre**), une
  cravate nommant le personnage qui la porte.
- **Boîtier** dit quel boîtier est une caméra, parmi les éléments **Image** des Ressources qui ne
  sont pas rendus : ceux déjà utilisés sur une prise viennent d'abord, chacun avec son code et, le
  cas échéant, son retour. Choisissez **Aucun boîtier**, ou saisissez un **Nouveau boîtier** pour
  l'ajouter aux Ressources comme matériel possédé ; un nom qui existe déjà monte cet élément. Le
  choix vaut pour cette prise et se reporte sur les suivantes, les prises précédentes gardent le
  leur, et aucun numéro de fichier ne change.
- **Avec son** / **Sans son** : une prise peut être mise sans son pour elle seule. Un plan prévu
  sans son au découpage commence là, et ce que vous réglez au plateau vaut pour les prises
  suivantes alors que le découpage reste tel qu'il était prévu.

Le **chef opérateur** et le **son** n'ont pas besoin de la ligne des appareils : sous chacun de
leurs appareils, **une ligne d'équipement** dit ce qui y est monté. Sur une caméra, elle donne le
boîtier (**Boîtier…**, en tirets, tant qu'aucun n'est monté), suivi de **retour 18:00** ou
**retour aujourd'hui** quand un boîtier loué ou emprunté repart aujourd'hui, de **retour dépassé**
une fois ce moment passé, ou de **rendu** quand il est marqué rendu alors que la caméra le porte
encore ; puis la focale (**Focale…**, en tirets, tant qu'aucune n'est montée, ou **50 mm prévue**
quand le découpage en prévoyait une ; **prévue 50 mm** en gris à côté d'une autre focale montée,
quand la prise n'a qu'une caméra), puis la carte (seulement avec le suivi des cartes activé), le
reel et le numéro de fichier avec son cadenas ; sur un enregistreur, le dossier du jour, le numéro
de fichier, son cadenas et le nombre de micros. Touchez le boîtier ou la focale pour le changer, ou
le reste pour ouvrir la feuille des appareils. Celle-ci ne contient que les caméras pour le chef
opérateur, et que le réglage du son et les enregistreurs pour le son ; une dernière ligne (**Son · N
enregistreurs**, **Image · N caméras**) montre les appareils de l'autre métier quand vous les
voulez.

Un appareil qui a des prises ne peut pas être supprimé ; **Retirer de cette prise** n'ôte que sa
ligne d'une prise, et demande d'abord confirmation.

### Suivre les cartes

L'image et le son changent souvent de carte entre deux prises. S'ils se servent de l'application
pour noter leurs déchargements, activez **Suivi des cartes** dans la feuille **Journée** : il
vaut pour **toute l'équipe**, et il est désactivé par défaut. Tout ce qui touche aux cartes est
absent tant qu'il est désactivé, sauf pour le chef opérateur et le son : ils trouvent une ligne en
tirets **Suivi des cartes · désactivé**, à la place de la ligne des cartes de leur écran, qui
ouvre l'option ; l'option se trouve aussi sous les rôles de la feuille **Journée** pour eux.

Une fois activé, la ligne des cartes du chef opérateur et du son dit ce que demandent les
cartes de leur métier, avec un triangle rouge pour les cartes **à décharger** (**1 carte d'hier à
décharger**) et un triangle ambre pour les cartes en **une seule copie** ; elle ne passe jamais au
vert. Elle ouvre **Cartes**, qui liste les cartes physiques (**Image** et **Son**), chacune avec son
état : *à décharger*, *une seule copie*, *dans la caméra A*, *réutilisable*. **Déchargée** marque
le reel d'une carte comme copié, **+ 1 copie** ajoute une copie, et **Changer de carte…** dit
quelle carte est maintenant dans un appareil ; l'application propose alors de reprendre le reel
si la carte n'a pas été formatée. La scripte et la réalisation reçoivent une alerte en haut de
leur écran : **N cartes d'hier ne sont pas déchargées**, ou **N cartes à décharger avant de
partir** une fois le dernier plan de la journée validé.

## Sons seuls

Un son seul n'a **pas d'image** : une ambiance, un silence du décor, un bruit, ou des répliques
enregistrées sans caméra (ce que le métier appelle aussi un son seul ou *wild track*). Il y en a
deux sortes.

- **Prévu** au découpage (un plan de nature *Texte*, *Ambiance*, *Silence du décor* ou *Bruit*) :
  il apparaît dans **À suivre** avec un micro, se tourne comme n'importe quel plan (**Son seul**
  remplace le bouton Prise) et se valide par **Valider le son seul**.
- **Improvisé** au plateau : **Nouveau son seul** dans le journal propose **Texte**,
  **Ambiance**, **Silence du décor** et **Bruit**. Son chronomètre démarre aussitôt. Il a un
  libellé facultatif et **Rattaché à** — des séquences, un plan (et l'une de ses prises), un lieu
  ou un décor — ou **Rattaché à rien**.

Seul le texte porte un verdict et un cercle. Un son seul a des lignes d'enregistreur et aucune
ligne de caméra, et consomme le numéro suivant de chaque enregistreur.

## Un plan ajouté au plateau

Quand la réalisation ajoute un plan que le scénario n'avait pas prévu, **Nouveau plan**, au pied de
**À suivre**, annonce le code qu'il aura (par exemple `2/5`) et demande sa séquence. **Reprendre le
plan en cours** en copie les personnages, la valeur de plan et la focale. **Pour la suite** place le
nouveau plan juste après le plan en cours ; **Tourner maintenant**, réservé à la scripte et à la
réalisation, fait de même et en fait le plan en cours. Le plan est marqué **ajouté au tournage**, et
sa feuille s'ouvre aussitôt pour que vous remplissiez sa valeur, son cadre, son mouvement de caméra,
ses personnages et sa note. **Marquer comme complet** retire la marque. Le découpage compte ensuite
un plan ordinaire, à vérifier.

Si deux appareils ajoutent un plan à la même séquence presque en même temps, l'application ne
les **fusionne jamais** : une bannière orange dit **Nom a aussi ajouté un plan à la séquence N**
et propose **Garder les deux** ou **Supprimer le mien**.

## Texte, raccords, photos et tous les plans

La barre du bas donne aussi accès à :

- **Texte** — l'épisode entier, noms, didascalies et répliques en retrait, avec le passage du plan
  marqué et la vue ouverte dessus.
  **Noter un changement de texte** ouvre les notes de la prise, prêtes pour une note de texte.
- **Raccords** — ce qui doit être identique d'un plan au suivant, rangé par **sujet** : Raccord,
  Costume, Coiffure et maquillage, Accessoires, Décor, Axe et regards, Texte, Pour le montage.
  Une note se rapporte au plan ou à toute la séquence, et peut nommer un personnage.
- **Photo** — dans la vue des raccords, **Photo** prend un cliché (ou en choisit un dans la
  galerie ; un ordinateur ouvre un sélecteur de fichier). La feuille **Que montre la photo ?**
  demande sa portée (ce plan ou toute la séquence), son sujet, un personnage et une légende
  facultative. La photo est réduite à une taille adaptée au plateau, et elle est **partagée par
  le relais** avec l'équipe : une vignette qui n'est pas encore arrivée dit **Sur le réseau**,
  **En attente d'envoi** ou **Sur un autre appareil**.
- **Tous les plans** — une recherche dans tous les plans de l'épisode, avec **Tournés
  seulement** pour ne garder que les plans déjà tournés, et un filtre par séquence.

## Les sept rôles

Chaque rôle a son propre corps sous la bannière du plan, alimenté par les mêmes prises :

- **Scripte** — la prise, son verdict, **Cerclée**, les notes, les appareils et **Valider le
  plan**. C'est le rôle par défaut.
- **Chef opérateur** — une ligne par caméra avec son avis, un bouton de note sur la famille
  image, le boîtier, la focale, la carte, le reel et le numéro de fichier de chaque caméra, l'état
  des cartes, les vignettes du **storyboard** du plan et un **plan au sol** en lecture seule du
  décor. Une prise réglée sans son le dit dans son titre.
- **Réalisation / 1er assistant** — le verdict et le cercle, les notes avec leurs croix, **Valider
  le plan** et **Nouveau plan**, puis les [vignettes et le plan au sol](#les-images-du-plan) du
  plan.
- **Son** — le réglage **Avec son** / **Sans son**, une ligne par enregistreur, les notes de son,
  l'état des cartes, **Sons seuls du jour**, avec le dossier, le numéro de fichier et les micros
  de chaque enregistreur sous sa ligne.
- **Production / régie** — le prochain repas, le prochain déplacement et où il mène, la fin
  prévue, **N plans tournés sur M** et les plans **à compléter**, **À rendre** (le matériel
  loué ou emprunté qui repart aujourd'hui ou dont le retour est dépassé, avec le jour prévu quand
  il est antérieur à aujourd'hui, quand il y en a), puis ce que les séquences
  suivantes demandent à la production, à l'intendance et aux véhicules.
- **HMC** et **Décor / accessoires / effets** — deux segments, **À préparer** et **Raccords** :
  les éléments du dépouillement pour la séquence en cours (en tête, marquée **En cours**) et les
  **deux séquences suivantes** (costumes et maquillage par personnage, avec la dernière photo de
  ce personnage ; ou accessoires, décor, véhicules, animaux et matériel spécial), et la vue des
  raccords restreinte aux sujets du rôle. **Décor / accessoires / effets** trouve aussi les
  [vignettes et le plan au sol](#les-images-du-plan) du plan en haut de **À préparer**.

Avant la première prise, les lignes de verdict laissent place à **Aucune prise pour ce plan** ;
ce qui ne dépend d'aucune prise reste (le storyboard, les notes sur la séquence, la
préparation). Les rôles qui préparent la suite n'ont pas besoin de plan en cours.

### Les images du plan

Le chef opérateur, la réalisation et le rôle Décor / accessoires / effets trouvent les vignettes du
**storyboard** du plan, côte à côte, et son **plan au sol**, quand il en a. Les flèches et les
étiquettes des panneaux sont dessinées sur les vignettes, en plein écran et sur la fiche du plan.
Dans un projet partagé, les images sont téléchargées d'avance et s'affichent donc hors ligne : voir
[les images du projet](shot-list.md#les-images-du-projet).

Touchez une vignette pour lire les panneaux en plein écran : balayez de l'un à l'autre, ou utilisez
les flèches **Image précédente** et **Image suivante**, et pincez pour zoomer (une image zoomée se
déplace sous le doigt au lieu de changer de page). La ligne du haut donne le plan et le rang du
panneau parmi ceux du plan. Touchez le plan au sol pour l'ouvrir en plein écran.

![L'écran de la réalisation sur un téléphone, avec les vignettes et le plan au sol du plan](/img/screenshots/on-set-phone-director.png)

## Trois dispositions, selon la largeur

Le mode mesure **la zone où il est dessiné**, pas l'écran, et choisit une disposition. Les
données et les gestes sont les mêmes dans les trois.

- **Téléphone** (moins de 720 px) : une colonne centrée, avec une barre en bas. Les feuilles
  recouvrent la zone du plan.
- **Tablette à la verticale** (de 720 à 1099 px) : la même barre en bas, mais une feuille
  s'ouvre en **tiroir sur les 60 % de droite** de la zone, si bien que le plan reste visible à
  côté du texte ou des raccords.
- **Large** (1100 px et plus) : **trois colonnes**, sans barre du bas. **À suivre** à gauche, le
  plan au centre avec ses prises en dessous, et à droite une colonne **Texte · Raccords ·
  Prises**, dont le bord gauche se tire. Le geste central du rôle devient un grand bouton à côté
  de la bannière.

![Les trois colonnes de la scripte sur une fenêtre large](/img/screenshots/on-set-wide.png)

Dans la disposition large, le centre du chef opérateur, de la réalisation et du rôle Décor /
accessoires / effets montre un plan au sol plus grand. Quand le plan en a un et que la fenêtre est
assez grande (environ 1380 px avec les colonnes à leur largeur d'origine), le centre se partage en
deux moitiés : le reste de l'écran du rôle d'un côté, les vignettes du storyboard et le plan au sol
de l'autre. Sinon, comme sur une tablette, tout se suit dans une seule colonne, sur toute la largeur
du centre.

![La disposition du chef opérateur sur une fenêtre large](/img/screenshots/on-set-dop.png)

Le seuil de la disposition compacte décrit dans [Travailler sur tablette ou
téléphone](../collaboration/tablet-and-phone.md) relève de l'espace de travail ; ce mode choisit
ensuite parmi ses propres trois dispositions.

## L'aide

La première fois que vous ouvrez le mode Plateau sur un appareil, une courte aide s'ouvre
d'elle-même : quatre pages que l'on fait défiler (ou avec **Précédent** / **Suivant**, ou les
flèches du clavier), montrant le plan en cours et **À suivre**, comment noter une prise, la barre
du bas (ou les trois colonnes sur une grande fenêtre), puis la journée, votre rôle et la taille du
texte. Les deuxième et troisième pages suivent votre rôle : la scripte voit le chrono et les
verdicts, la réalisation les verdicts sous forme de marques, l'image et le son l'avis de leur propre
appareil, et les autres rôles le seul geste que propose leur gros bouton. **Passer**, **Terminer**
ou Échap la ferme, et le mode ne la remontre plus de lui-même.

- Cochez **Ne plus afficher l'aide à l'ouverture des modes** pour couper l'aide automatique de
  tous les modes.
- **Aide de ce mode**, dans le menu **⋮** de la barre d'outils, la rouvre à tout moment.
- Dans les réglages de l'application, l'interrupteur **Aide** rétablit l'aide automatique : chaque
  mode remontre alors son aide à sa prochaine ouverture.
- Elle ne s'ouvre pas d'elle-même pendant la lecture d'une ancienne version, tant qu'un volet est
  ouvert, ou si le projet n'a aucune journée de tournage ; elle attend la prochaine ouverture.

Ce réglage reste sur l'appareil, jamais dans le projet.

## Le rapport scripte

Le contrôle **Exporter** du mode propose **Exporter le tournage**, avec un seul document : le
**rapport scripte**, un PDF en paysage, une partie par journée de tournage, qui liste chaque
prise de chaque plan dans l'ordre où elle a été tournée. Sa carte reste grisée, avec sa raison,
tant qu'aucune prise n'est enregistrée. Un aperçu en lecture seule peut l'exporter.

Sa fenêtre d'options demande :

- **Les journées** : la journée que vous suivez, **Toutes les journées**, ou **Choisir les
  journées**.
- **L'ordre des plans** : **Ordre de tournage** (un plan refait apparaît là où il a été refait),
  **Ordre du scénario** (l'ordre du scénario, les prises d'un plan rassemblées sur toutes les
  journées), ou les deux.
- Le format de page et la page de titre.

Chaque prise montre son cercle, son verdict, son heure, sa durée, ses notes et, pour chaque
appareil, le reel et le fichier avec l'avis de l'appareil, et une marque quand le numéro n'est
pas vérifié. Les notes de raccord s'impriment près de leur plan. Chaque journée se termine par un
résumé : plans tournés, refaits et à refaire, temps utile face au temps prévu, faux départs et
prises incomplètes, sons seuls, et reels encore à décharger.
