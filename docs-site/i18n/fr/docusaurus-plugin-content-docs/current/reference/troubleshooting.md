# Dépannage

<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: CC-BY-4.0
-->

## Windows refuse de lancer l'application (SmartScreen)

Comme l'application n'est pas signée, SmartScreen affiche « Windows a protégé votre
ordinateur » au premier lancement. Cliquez sur **Informations complémentaires**, puis sur
**Exécuter quand même**. L'avertissement ne réapparaît plus ensuite.

## macOS refuse de lancer l'application (Gatekeeper)

Faites un clic droit sur l'application dans `Applications`, choisissez **Ouvrir**, puis à
nouveau **Ouvrir**. Voir la [page Installation](../getting-started/installation.md) pour
l'alternative en ligne de commande. Rappel : le build macOS n'a jamais été testé.

## « Ce fichier a été créé par une version plus récente »

Un projet enregistré par une version **plus récente** de l'application ne peut pas être ouvert
par une version plus ancienne : le fichier est **refusé, pas abîmé**, et laissé intact. Mettez
l'application à jour vers la dernière version, puis rouvrez le fichier.

## « Ce fichier doit être migré »

À l'inverse, un projet dans un **ancien format** demande une migration avant de s'ouvrir.
L'application vous le fait confirmer et indique où elle garde une **copie de sauvegarde**
(un fichier `.backup-v<n>.ocpt` posé à côté de l'original) avant de migrer. Sans sauvegarde, pas
de migration.

## Une photo ou un document n'apparaît pas

Le projet garde sa propre copie de chaque fichier, dans le dossier `assets` à côté du `.ocpt`.

- Un document montre **Télécharger** : il n'est pas encore sur cet appareil. Touchez-le en étant
  connecté au relais. Le message en dessous dit pourquoi quand rien n'arrive.
- **Pas encore sur le relais** : l'appareil qui l'a ajouté ne l'a pas envoyé. Ouvrez-y le projet en
  étant connecté.
- **Ce relais ne transporte pas les fichiers.** Le relais vient d'une version antérieure et ne
  transporte aucun fichier, pas même les photos. Mettez-le à jour : voir [Si vous faites tourner
  votre propre serveur
  relais](../collaboration/sharing-a-project.md#si-vous-faites-tourner-votre-propre-serveur-relais).
- **Le relais n'accepte pas un fichier aussi lourd** : le relais est ancien ou a une limite plus
  basse. Voir [Si vous faites tourner votre propre serveur
  relais](../collaboration/sharing-a-project.md#si-vous-faites-tourner-votre-propre-serveur-relais).
- **Fichier introuvable** : le projet a été copié sans son dossier `assets`, ou un ancien fichier
  n'a jamais été copié dans le projet. Ajoutez-le de nouveau depuis la fiche.

Pour les [images de storyboard et les fonds de plan au
sol](../modes/shot-list.md#les-images-du-projet), une image signalée absente de l'appareil n'est
pas encore arrivée, ou a été copiée sans son dossier `assets`. Une ancienne image d'un projet
partagé peut aussi n'avoir jamais été copiée : remplacez-la.

## La correction orthographique ne souligne rien

Deux réglages doivent être actifs : la **langue du scénario** (réglages du projet — pas
**Aucune**) et **Afficher la correction** (menu **⋮**). Voir [Correction orthographique et
dictionnaire](../concepts/spell-check-and-dictionary.md).

## Un envoi de projet signale des fichiers manquants

Avant d'écrire un paquet `.ocptz`, l'application vérifie les fichiers du projet et vous prévient
si certains manquent sur cet appareil, les documents jamais téléchargés compris. Vous pouvez
poursuivre malgré tout : le paquet portera alors leurs noms, sans les fichiers absents.
