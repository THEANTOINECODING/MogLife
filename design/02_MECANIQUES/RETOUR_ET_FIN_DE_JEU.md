# Retour et fin de jeu : maîtrise, quêtes du jour, calendrier, Invasion de Kevins, Ascension, clubs

Demande d'Antoine (22/11/2026) : « met en place les 5, fait tout de manière extrêmement qualitative ». But : que le
jeu dure beaucoup plus longtemps **sans ralentir** la progression actuelle (seuils des boss inchangés). On ajoute
des objectifs, pas de l'attente. Décision : D139 (`DECISIONS.md`). Tous les chiffres sont des hypothèses ❓ à régler
pendant l'alpha ; ils sont tous dans `src/shared/Config/`.

Choix d'Antoine (22/11) :
- Ascension : **seuils de Mog + revanche du Dieu du Pump**, plus dur à chaque cran (il gagne une attaque par cran) ;
  le corps grossit encore un peu, avec une limite.
- Clubs : **mondiaux, nom libre filtré par Roblox**.
- Maîtrise : **style + petit bonus de Mog** sur la machine (+2 % par niveau, +20 % au maximum).
- Calendrier : **rien n'est perdu** (on compte les jours joués, pas les jours d'affilée).

Règles qui ne changent pas : le serveur décide de tout ; pas de remise à zéro (rebirth) ; rien ne se vend en
puissance ; aucune pénalité d'absence ; chaque activité a son propre mini-jeu ; textes en anglais dans `Texts.luau`.

## 1. Maîtrise des exercices

Chaque machine a sa maîtrise, de 0 à 10. On gagne de l'XP de maîtrise **en jouant bien** cette machine :
- chaque répétition : Perfect 3, Good 2, Miss 0 ;
- fin de série : bonus selon la note (S 20, A 12, B 6, C 2).

Rangs (un par niveau, chacun sa couleur) : Bronze, Silver, Gold, Platinum, Emerald, Ruby, Diamond, Obsidian,
Cosmic, **Legend**. Seuils cumulés : 100, 300, 600, 1 000, 1 600, 2 500, 3 700, 5 300, 7 500, 10 500 XP (≈ 150
séries bien jouées pour Legend sur une machine, ≈ 1 h 30 ; ≈ 9 h pour tout).

Ce que ça rapporte :
- **+2 % de Mog par niveau sur cette machine** (+20 % à Legend), multiplié comme les autres bonus ;
- **aura de maîtrise sur la machine** pendant la série, à la couleur du rang, visible par tous (anneau au sol,
  étincelles, plus riche à chaque rang ; flammes à partir de Diamond, couronne d'éclairs à Legend) ;
- **titres** : un au niveau Emerald (5), un à Legend (10) pour chaque machine, et « Mastery Machine » quand les 6 sont
  Legend ;
- **montée de niveau** : grande annonce (rayons, nouveau rang, bonus), pose de victoire du personnage visible par tous.

Où le voir : barre de maîtrise sur l'écran de fin de série (XP gagné, barre qui se remplit, rang) et fenêtre
**Mastery** dans le menu (les 6 machines, rang, barre, bonus actuel, prochaine récompense).

## 2. Quêtes du jour et calendrier

**Quêtes du jour** : 3 quêtes par jour (jour UTC), tirées pour chaque joueur parmi celles qu'il peut faire à son
stade (jamais une machine verrouillée, jamais une quête qui demande un autre joueur). Exemples : finir 4 séries,
faire 40 Perfect, finir 2 séries à telle machine, aider 3 habitants, obtenir A ou mieux, participer à un événement de
ville. Chaque quête rapporte du Cash (selon le stade) ; les 3 réclamées donnent un aliment boost gratuit. Ce qui est
réussi mais pas réclamé est versé le lendemain, jamais perdu. Une séance de 10 à 20 minutes suffit.

**Calendrier** : chaque jour où l'on joue au moins 3 minutes avance d'une case, **même avec des trous** (rien n'est
perdu, aucune série à tenir). 30 cases : Cash, aliments boost, et des récompenses exclusives aux cases 7, 14, 21 et 30
(effets de style qu'on ne peut pas acheter, titre « Loyal Lifter » à 30). Après 30, un nouveau cycle commence avec
les mêmes cases de Cash et d'aliments ; titres aux 60e et 100e jours joués.

Les deux se trouvent dans la fenêtre des récompenses (case Rewards du menu), avec un onglet **Today** à côté des
défis de la semaine.

## 3. Invasion de Kevins (événement de serveur)

Un nouvel événement de ville, tiré comme les autres. Des dizaines de clones de Kevin envahissent la place en prenant
des poses ridicules. Mécanique propre à l'événement : chaque Kevin **gonfle sa pose** à intervalles ; un joueur à
côté qui appuie sur **MOG** pendant que le Kevin pose le « mogge » : le Kevin est soufflé et s'envole en tournoyant.
Appuyer au mauvais moment fait rater (court délai). Le serveur décide (horaire des poses, distance).
- Compteur commun du serveur : repousser N Kevins (selon le nombre de joueurs) avant la fin du temps.
- Dernières 25 secondes : **King Kevin**, un Kevin géant ; chaque mog réussi lui retire des points ; il faut le
  mogger ensemble (points selon le nombre de joueurs, faisable seul).
- Récompense : Cash pour chaque Kevin moggé, bonus de victoire du serveur, titre « Kevin Buster » au meilleur.
- Réglages livrés (❓, `Config/Events.luau` `KevinInvasion`) : 90 s ; 12 Kevins à la fois ; objectif 10 + 5 par
  joueur ; préparation 0,7 s puis pose 1,5 s ; portée 16 studs ; raté : 0,9 s de blocage ; King Kevin au compteur ou
  25 s avant la fin, 4 + 2 mogs par joueur, un mog par joueur et par pose.

## 4. Ascension (après le GOD MOGGER)

10 crans au-dessus du GOD MOGGER, sans remise à zéro. Pour passer un cran : avoir le Mog du seuil **et** battre le
Dieu du Pump en revanche « Ascension N », plus dur à chaque cran (une attaque ou une règle de plus par cran, plus de
points de vie). Une défaite contre une revanche d'Ascension ne fait jamais perdre de Mog ❓.

Seuils ❓ : 130 k, 185 k, 260 k, 360 k, 500 k, 690 k, 950 k, 1,3 M, 1,8 M, 2,5 M Mog.

À chaque cran : cérémonie, **titre**, **aura d'Ascension** de plus en plus folle (couleur et taille par cran),
**badge** (numéros à créer par Antoine), du Cash, et le corps un peu plus grand (+2 % par cran, plafonné à +15 %
pour passer les portes). Classement mondial de l'Ascension (cran, puis Mog) sur le tableau de la place.

**Livré (D139)** — réglages dans `src/shared/Config/Ascension.luau` :
- par cran : vie du dieu +8 %, dégâts +4 %, pauses −3 % (au plus −30 %) ;
- règles cumulées, une par cran : 1 colonnes dès l'échauffement · 2 cinq éclairs · 3 anneaux en manche 2 · 4 il
  enchaîne parfois deux attaques (30 %) · 5 dalles en manche 3 · 6 orage à 2 cercles sûrs · 7 char de shake à
  l'échauffement · 8 cercle sacré plus rare · 9 javelots plus rapides, +20 % d'enchaînements · 10 suplex final plus
  rapide ;
- Cash ❓ : 1 500, 2 000 … 6 000 ; titres : Ascended, Cloud Lifter, Sky Pumper, Storm Flexer, Star Bencher, Comet
  Curler, Nebula Bro, Galaxy Gainer, Cosmic Mogger, Beyond Gods ;
- corps : +1,2 % par cran, +12 % au maximum (divergence : +15 % ne passerait plus la plus petite porte, D139) ;
- aura : anneau, étincelles, lumière ; orbes dès le cran 3 ; auréole dès le 6 ; éclairs dès le 8 ; arc-en-ciel au 10.

## 5. Clubs de gym (mondiaux)

- **Créer** un club (coût en Cash ❓, à partir du stade 2) : nom libre (3 à 20 caractères) filtré par Roblox
  (`TextService`), refiltré à chaque affichage ; emblème choisi dans une liste (icône + couleur). 10 membres max ❓.
- **Rejoindre** : invitation d'un membre présent sur le serveur, ou **code du club** (6 caractères, à donner à un ami
  d'un autre serveur). Quitter à tout moment ; si le chef part, le plus ancien membre devient chef ; un club vide est
  supprimé.
- **Ensemble** : le nom du club s'affiche sous le surnom ; un membre du club présent sur le serveur compte comme un ami
  pour le bonus d'équipe (même plafond, pas de cumul).
- **Mog du club de la semaine** : le Mog des exercices de tous les membres s'additionne. Coffre du club à 3 paliers
  (chaque membre réclame sa part) et **classement mondial des clubs** de la semaine (fenêtre Club et tableau).

**Livré (D139)** — réglages dans `src/shared/Config/Clubs.luau` (tous ❓) :
- création : 5 000 Cash, dès Gym Rat ; 12 icônes, 8 couleurs ; nom refusé si le filtre de Roblox le modifie ;
- 10 membres ; code de 6 caractères ; invitation valable 25 s ; étiquette sous le surnom à moins de 60 studs ;
- coffre : paliers 10 k / 60 k / 250 k Mog du club ; part = 1 / 2,5 / 5 × la base du stade du membre (40 → 700
  Cash) ; une part par palier et par semaine et par joueur, même en changeant de club ;
- classement : 10 meilleurs clubs de la semaine, dans la fenêtre Club seulement (pas encore sur le tableau ❓).
