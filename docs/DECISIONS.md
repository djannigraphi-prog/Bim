
## V1-1011-S — Refonte BimShop : décisions du fondateur (10/11/2026)

- Barre du bas en 3 boutons : Messages · « + » (Mes projets ; Peni et « Écrire à Peni » restent dans Projet) · BimShop.
  Compacte (≈ 250 × 48 px sur 390 px), flottante, effet vitre.
- Commandes : retirées de la barre, icône panier en haut du BimShop. Notifications et profil : en-tête de Messages.
- Commentaires réels sur les publications BimShop. Aucun auteur ne peut supprimer son commentaire. Un commentaire
  signalé par le marchand est masqué provisoirement, vérifié par l'équipe, puis supprimé définitivement ou conservé
  avec une enquête sur le profil du marchand (le commentaire peut alerter sur une arnaque ou un produit dangereux).
- Téléchargement : photos seulement, avec filigrane discret (symbole B + nom de la boutique). Vidéos : téléchargement
  fermé en V1 (pas de traitement vidéo sur le serveur).
- Fonctionnalités de Projet, Messages et BimShop inchangées, hors éléments masqués en V1 (stories, Reels, Lives…).
- Maquette de validation : canvas « BimShop refonte ». Code : pas avant validation de la maquette par le fondateur.

## V1-1011-P — Interface Projet « Mon parcours » (idées du fondateur, 10/11/2026)

- L'onglet du bouton « + » devient « Mon parcours » : sélecteur de projet en tête (« Mon parcours ⌄ »), carte du
  projet courant (pourcentage), carte de jeu en étapes (étapes réussies avec étoiles, Peni sur l'étape en cours,
  étapes suivantes verrouillées, coffre BIM à la fin), message de Peni « Bienvenue à l'étape N », « Mes autres
  projets en cours » et « Mes objectifs atteints ».
- Écran d'une étape : « Étape N / 6 : nom », description, tâches à cocher avec progression.
- Les options du projet (programme, offres des marchands, photos avant / après, signalements, pause) passent dans le
  sélecteur « Mon parcours ⌄ ».
- À trancher avant le code : règle des étoiles par étape (proposition : 1 étoile ≥ 50 % des tâches, 2 ≥ 75 %, 3 = 100 %)
  et passage de la carte actuelle (jours et coffres hebdomadaires) à 6 étapes.
- Barre du bas : on garde la décision V1-1011-S (Messages · + · BimShop), pas l'icône Accueil de l'image d'idées.

## V1-1011-C — Mise en œuvre de la refonte (10/11/2026)

- Barre du bas V1 : 196 × 44 px, centrée, effet vitre ; le « + » est une simple icône (plus de cercle rouge).
- Étoiles d'une étape : 1 à 50 %, 2 à 75 %, 3 à 100 % des tâches prévues ; jours du programme regroupés en 6 étapes
  (moins si le programme a moins de 6 jours). Calcul dans l'app, sans changer les règles du programme.
- Carte du parcours : décor dessiné et perspective dans l'app (pas d'images générées) ; chaque étape s'ouvre sur son
  écran (tâches du jour, emploi du temps, journées faites et à venir).
- Photos et vidéos du BimShop : format d'origine gardé de 9:16 à 1,91:1 (remplace « carré ou portrait » du 19/10).
  Pas encore de copie de l'original en pleine résolution ni de versions multiples (coût de stockage et de calcul) : à
  décider avec l'hébergement.
- Téléchargement : photo avec filigrane (B + nom de la boutique) fabriquée par le serveur ; enregistrée via la feuille
  de partage du téléphone (pas de nouvelle dépendance). Vidéos : jamais.
