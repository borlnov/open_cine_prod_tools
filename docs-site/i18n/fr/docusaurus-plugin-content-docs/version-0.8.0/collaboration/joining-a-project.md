# Rejoindre un projet

<!--
SPDX-FileCopyrightText: 2026 Benoit Rolandeau <borlnov.obsessio@gmail.com>

SPDX-License-Identifier: CC-BY-4.0
-->

Rejoindre est la façon dont un projet partagé arrive sur un appareil qui ne l'a pas encore — une
nouvelle tablette en plateau, l'ordinateur portable d'un producteur, quiconque a reçu l'invitation
depuis [Partager un projet](sharing-a-project.md).

## Ouvrir l'écran pour rejoindre

Depuis la barre d'outils de l'écran d'accueil, choisissez **Rejoindre un projet partagé…** (sur
un téléphone, elle se trouve dans le menu **⋮** de la barre d'outils). Contrairement à
l'ouverture d'un projet, rejoindre n'a pas besoin d'en avoir déjà un sur votre appareil — c'est
tout l'intérêt — l'action est donc accessible à tout moment depuis l'écran d'accueil, pas depuis
l'intérieur d'un projet qu'il vous faudrait déjà avoir.

L'écran qui s'ouvre s'intitule « Rejoindre un projet partagé », avec un badge « Aucune copie
locale » et deux onglets : **Scanner (tablette)** et **Saisir manuellement**.

![L'écran pour rejoindre un projet partagé](/img/screenshots/collab-join.png)

## Scanner ou coller l'invitation

Il vous faut l'invitation que quelqu'un vous a partagée, sous quelque forme qu'elle vous soit
parvenue :

- **Sur une tablette ou un téléphone**, l'écran s'ouvre sur l'onglet **Scanner (tablette)**, qui
  propose un scan à la caméra : pointez la caméra vers le code QR affiché sur l'écran de partage
  de l'appareil qui vous invite. La première fois, l'appareil demande à
  utiliser la caméra. Si vous refusez, l'onglet indique que l'application n'y a pas accès et
  propose **Autoriser la caméra**, qui redemande, ou ouvre les réglages de l'application quand
  l'appareil ne demande plus. Vous pouvez aussi l'y autoriser vous-même, ou coller le lien dans
  **Saisir manuellement**.
- **Sur ordinateur**, l'écran s'ouvre sur **Saisir manuellement** : collez le **Lien
  d'invitation** que vous avez reçu dans ce champ, puis choisissez **Rejoindre**. Un ordinateur
  n'a pas de scan ici — son onglet de scan indique seulement « Caméra indisponible ».

Les deux méthodes aboutissent à la même invitation ; il n'y a rien d'autre à configurer. Un
bandeau à l'écran rappelle ce que fait rejoindre : cela crée une copie locale complète du projet
en téléchargeant l'instantané du relais, puis continue de se synchroniser, et une nouvelle carte
apparaît à l'accueil une fois terminé. Si le code ou le lien n'est pas une invitation valide, un
message en bas de l'écran indique qu'il est impossible de rejoindre le projet et vous invite à
vérifier le lien d'invitation.

## Ce que rejoindre fait réellement

Valider l'invitation :

1. Demande où le projet atterrit : sur ordinateur, un sélecteur de dossier vous laisse choisir —
   il propose le dossier où vous avez enregistré un projet en dernier, et son bouton de
   validation indique **Rejoindre ici** — et le projet crée son propre dossier à l'intérieur de
   celui que vous choisissez ; sur tablette ou téléphone, où il n'y a pas de telle fenêtre, il
   est placé automatiquement aux côtés de vos autres projets. Annuler le sélecteur annule
   l'opération.
2. Affiche un panneau de progression — « Connexion au relais… », « Récupération du projet… »,
   « Ouverture… » — pendant qu'il télécharge le contenu actuel du projet depuis le relais indiqué
   dans l'invitation, dans un nouveau fichier de projet à cet endroit, et enregistre le couplage
   du projet, de sorte que votre appareil se synchronise désormais avec le même relais que tous
   ceux qui l'ont rejoint. Un bouton **Annuler** l'interrompt.
3. Se termine sur « Projet récupéré », avec un bouton **Ouvrir** qui vous emmène dans le projet.

À partir de là, votre appareil se comporte comme n'importe quel autre détenant le projet : il en a
une copie complète, fonctionne hors ligne, et synchronise ses modifications dès qu'il peut à
nouveau joindre le relais — voir
[Comment fonctionne la collaboration](how-collaboration-works.md) pour ce que cela signifie au
quotidien.

## Un projet déjà présent sur votre appareil

Si le projet est déjà sur votre appareil, rejoindre ne crée pas une seconde copie : le panneau de
progression devient « Ce projet est déjà sur cet appareil », avec deux choix.

- **Ouvrir** ouvre la copie que vous avez déjà et la relie à l'invitation que vous venez
  d'utiliser, pour qu'elle continue de se synchroniser à partir de là.
- **Remplacer par une copie neuve** supprime la copie de votre appareil et télécharge à nouveau
  le projet. Une confirmation indique d'abord ce que cela coûte : tout ce que cette copie contient
  et que le relais n'a jamais reçu est perdu. Ne l'utilisez que si la copie est abîmée, ou si
  vous êtes sûr que tout ce qu'elle contient a déjà été synchronisé. Sur un ordinateur, seul le
  fichier du projet est supprimé : les autres fichiers rangés dans son dossier restent en place.

**Fermer** laisse tout en l'état. Un autre projet qui porte simplement le même nom ne gêne pas :
le nouveau est placé dans un dossier numéroté à côté (`Nom (2)`).

## Si la connexion coupe, ou si le téléphone se verrouille

Un téléchargement qui n'atteint pas le relais est relancé tout seul, jusqu'à trois fois de plus
(après 2, 5 et 10 secondes), et aussitôt que l'application revient au premier plan après un
verrouillage du téléphone ou un passage en arrière-plan. Le panneau reste sur « Récupération du
projet… » et ajoute « Nouvelle tentative… » en dessous. Une connexion qui ne reçoit aucune
réponse est abandonnée au bout de dix secondes au lieu de rester suspendue. **Annuler** arrête
les nouvelles tentatives.

## Si la récupération échoue

Quand elle échoue vraiment, le panneau reste à l'écran au lieu de disparaître : il dit ce qui s'est
passé et quoi faire, et propose **Fermer** ou **Réessayer** (qui rejoint à nouveau la même
invitation).

- **Impossible de joindre le projet** — l'appareil qui partage le projet n'a pas répondu, même
  après plusieurs tentatives. Vérifiez qu'il est allumé et sur le même réseau que vous, et que son
  pare-feu autorise l'application (sur l'ordinateur qui partage, autorisez Open Cine Prod Tools
  sur les réseaux privés). Si le relais a changé de place, demandez une invitation à jour (voir
  [Le relais de plateau](on-set-server.md)).
- **Invitation refusée** — le lien a expiré ou a été révoqué. Demandez-en un nouveau.
- **Rien à récupérer pour l'instant** — le projet n'a pas été publié sur le relais. Demandez à la
  personne qui le partage de l'ouvrir une fois sur son appareil, puis réessayez.
- **Le projet n'a pas pu être lu** — la copie reçue est abîmée ou incomplète. Réessayez ; si cela
  se répète, demandez à la personne qui partage de le publier à nouveau.
- **Le projet n'a pas pu être ouvert** — il a été téléchargé mais ne peut pas être ouvert sur cet
  appareil. Réessayez, et vérifiez que l'application est à jour.
- **Stockage sécurisé indisponible** — voir ci-dessous.

Un texte collé ou scanné qui n'est pas du tout une invitation est signalé par un court message en
bas de l'écran.

## Linux sans trousseau de clés

La clé d'accès du projet est conservée dans le stockage sécurisé du système. Sous Linux, c'est un
service de secrets comme gnome-keyring, qu'un bureau minimal, une distribution WSL ou une session
lancée sans lui n'exécute pas. L'application démarre et fonctionne sans, mais le partage, la
récupération et la synchronisation ne le peuvent pas : les écrans Partager et Rejoindre affichent
« Le stockage sécurisé est indisponible » à la place de leurs formulaires. Lancez un trousseau
(installer `gnome-keyring` et rouvrir la session est le plus courant ; le paquet `.deb` le
recommande), puis rouvrez l'écran.
