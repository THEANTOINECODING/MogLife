# Zone de saison : Swole Pole, le village de Noël (D140)

Demande d'Antoine (22/11/2026) : un endroit **à l'opposé du Colisée**, vu comme un événement de mise à jour, dans
l'esprit de Noël, avec **trois boss** musclés dans le style MOG LIFE, **trois nouveaux mini-jeux** et trois
récompenses. La zone sera **remplacée** au fil de l'année (lapin de Pâques, camp des surfeurs l'été…). Décision :
D140 (`DECISIONS.md`). Tous les chiffres sont des hypothèses ❓, dans `src/shared/Config/Seasons.luau`.

Choix d'Antoine (22/11) :
- Combats : **Mog-off** pour le chef des lutins et le renne, **combat d'arène en direct** pour le Père Noël (comme le
  Dieu du Pump) avec sa propre finale.
- Période : **seulement en décembre** (du 1er décembre au 6 janvier, heure UTC) ; fermée le reste du temps. Les
  objets gagnés restent pour toujours.
- Maison : **décoration complète**, visible par tous, que le propriétaire allume ou éteint.
- Défaite : **comme les boss de stade** (Cash et 15 % du Mog perdus, jamais sous le Mog du stade atteint ; défaite
  automatique si le Mog demandé manque ; rien en revanche contre un boss déjà battu).

## 1. Une zone de saison, remplaçable

- **Place** : coin nord-est, à l'opposé du Colisée (sud-ouest). Une porte dans la haie de la ville, au coin, mène au
  village par une allée. Le Mur des Colosses fait le tour de la zone (un second cercle, comme autour du Colisée).
  **Portail monumental** (novembre 2026, demande d'Antoine) entre les deux bouts du mur, là où le mur droit de la ville
  rejoint le cercle du village : deux tours sucre d'orge de ~70 studs coiffées d'un sapin décoré, arche de glace
  cerclée d'or, linteau en pain d'épices avec un haltère doré géant et une grande étoile, couronne et cloche au
  milieu, sucres d'orge géants, deux bonshommes de neige gardiens qui font les biceps. L'arche reste toujours ouverte
  (plus de mur de neige, demande d'Antoine du 29 novembre 2026). `tools/seasons/christmas.py` vérifie que les tours tombent sur les bouts du mur.
- **Ce qui reste d'une saison à l'autre** : l'emplacement, le mur, la porte, l'allée, l'arrêt de bus ; le moteur des
  boss de saison (`SeasonService`, `BossService`) ; la règle « fermée hors saison ».
- **Ce qui change** : le contenu du dossier `world/Map/Season/` (généré par `tools/build_map.py`) et la saison
  décrite dans `Config/Seasons.luau` (dates, boss, récompenses, couleurs, textes).
- **Hors saison** : on peut se promener dans le village (plus de mur de neige depuis le 29 novembre 2026), un panneau
  dit quand la saison ouvre ; les boss ne peuvent pas être défiés (le serveur vérifie la date) ; les récompenses déjà gagnées restent portées et utilisables.
- **Dans Studio** : `DevCommands` « Season » force l'ouverture ou la fermeture pour tester.

## 2. Le village

Ambiance Noël de bout en bout : sol et toits enneigés, sapins décorés, guirlandes qui clignotent, sucres d'orge
géants, cadeaux empilés, lanternes chaudes, neige qui tombe dans la zone, ambiance sonore propre.
- **L'allée des sucres d'orge** depuis la porte, bordée de lanternes et de bonshommes de neige musclés.
- **L'atelier des lutins** (chef des lutins) : maison en pain d'épices, tapis roulant de cadeaux, établi.
- **L'écurie des rennes** (renne) : grange rouge, mangeoire, haltères en bois.
- **La patinoire du Père Noël** (Père Noël) : piste de glace ronde, sapin géant au centre, gradins de neige.

**Réalisation (v2, novembre 2026).** Tout le village est modelé dans Blender (`tools/blender/props_season.py`,
export `Props_Season.fbx`) ; la carte le pose avec `tools/seasons/christmas.py`. Les pièces dont le nom finit par
`_Snow`, `_Ice`, `_Glow`, `_Gold`, `_Bulb1…4` reçoivent une vraie matière Roblox (neige, glace, néon, or, ampoules).
Effets pendant la saison, côté client (`src/client/SeasonFx.luau`, réglages `Seasons.Fx`) : neige en deux couches
qui suit la caméra, aura du grand sapin (étincelles dorées qui montent, traînées en spirale jusqu'à l'étoile, anneau
qui pulse au sol, lumière chaude), étoiles qui scintillent, fumée de la cheminée de l'atelier, ampoules 3D qui
clignotent. Les effets s'éteignent loin de la caméra (téléphones).

## 3. Les boss

| Boss | Débloqué après | Mog demandé ❓ | Combat | Récompense de première victoire |
|---|---|---:|---|---|
| **Jingles, chef des lutins** | Brayan le Bronzé | 4 000 | Mog-off, mini-jeu `Snowball` | Maison de Noël + 150 Cash |
| **Rudolph, le renne bodybuildé** | Monsieur Pas-Les-Jambes | 40 000 | Mog-off, mini-jeu `Antlers` | Bois de renne et nez rouge (accessoire) + 400 Cash |
| **Swole Santa** | Le Dieu du Pump | 120 000 | Combat à la patinoire + finale `SleighLift` | Tenue de Père Noël (qualité Robux) + 1 500 Cash |

- Nom du renne : **Rudolph**, choix d'Antoine du 08/12/2026 (D143). Claude avait signalé que « Rudolph the Red-Nosed
  Reindeer » est un personnage protégé ; Antoine assume ce risque. Le personnage reste notre propre design (bodybuildé,
  bois de lutteur, aucun texte ni chanson repris).
- Les boss de saison **ne font pas monter de stade** : ce sont des défis à côté de la progression.
- Victoires, revanches et défaites suivent les règles des boss de stade (`BOSS.md`), dont le D131 (plus de perte de Mog
  après plusieurs défaites d'affilée).
- Chaque boss a sa présentation la première fois qu'on l'approche.

## 4. Les mini-jeux (gestes jamais utilisés ailleurs)

### Jingles : `Snowball` (bataille de boules de neige)
Geste : **lance-pierre**. Poser le pouce, tirer en arrière (la flèche de visée montre l'arc), lâcher pour lancer. Un
lutin surgit derrière un des murs de neige ; le toucher en plein = Perfect, de justesse = Good, à côté ou trop tard =
raté. Souris : même geste ; manette : stick pour viser, A pour lancer.
- Manche 2 : des lutins **porteurs de cadeaux** surgissent aussi, à ne pas toucher.
- Manche 3 : **vent** (la flèche en haut montre sa force) qui dévie la boule ; lutins qui se déplacent.

### Rudolph : `Antlers` (corne contre corne)
Geste : **tourner**. Le doigt fait le tour du centre (comme un volant ou une molette) pour faire pivoter nos bois ;
il faut les **caler sur l'angle des bois de Rudolph** et tenir un court instant. Vite et pile = Perfect. Clavier :
gauche/droite ; manette : stick (l'angle du stick).
- Manche 2 : Rudolph **force** : son angle glisse pendant qu'on le suit.
- Manche 3 : **double prise** : deux angles à caler d'affilée, moins de temps.

**Réalisation (29 novembre 2026).** `src/client/Minigames/Antlers.luau`, réglages dans `Balance.Minigames.Antlers` :
le doigt tourne autour du cadran (n'importe où, sauf tout près du centre), nos bois suivent ; calés à 9° près
pendant 0,35 s = CLAC. Perfect en moins de 1,1 s, Good ensuite, raté après 2,6 s. Un angle qui glisse ne se cale pas
tout seul : il faut avoir tourné depuis son apparition. Vérifié en pilotant le module (inactif : raté ; lent : Good ;
précis : Perfect, aux trois manches). Pas encore joué au doigt ni vu à l'écran. Réglages ❓.

### Swole Santa : combat à la patinoire, puis `SleighLift`
Trois manches d'attaques à esquiver sur la glace (on glisse un peu) : cadeaux qui tombent (ombre au sol), boules de
neige géantes qui roulent, charge du traîneau, sucres d'orge boomerang, tempête de neige où seuls les cercles de
lanternes protègent. Il prend des coups quand on touche ses points faibles (cloches dorées qui apparaissent).
Finale « **Soulever le traîneau** » : geste à **deux pouces en équilibre** : appuyer à gauche et à droite pour lever
chaque bout du traîneau chargé de Santa ; la barre doit rester droite pendant qu'elle monte. Penché trop longtemps :
le traîneau retombe, on recommence plus vite.

**Réalisation (novembre 2026).** `SantaService` (serveur) tire et date les attaques, juge les coups d'après la
position du joueur, pose les cloches et tient les vies ; `SantaController` dessine tout pour le combattant et les
spectateurs (Santa animé par son squelette, zones au sol, cadeaux, boule de neige, traîneau, sucre d'orge, lanternes
de la tempête, cloches) ; objets dans `src/client/SantaProps.luau`. Cloche touchée = 25 dégâts ; charge du traîneau
→ Santa étourdi et une cloche tombe. Sortir de la piste : remis sur la glace (petite pénalité). Une seule patinoire,
donc un seul combat à la fois. Finale : run `SleighLift` (6 paliers à réussir, 3 de marge, un raté = le traîneau
plonge et blesse) ; le joueur soulève le traîneau avec Santa debout dedans (`BossFights/SleighLift.luau`). Défaite et
victoire : `BossService.EndSeasonArena` (Cash et 15 % du Mog comme un boss de stade, D131 compris ; première victoire
→ récompense). Studio : `DevCommands` « Santa » (Start, Round, Win, Lose, State, Heal) sans enjeu. Glace glissante
(`Santa.Ice`, chez le combattant : élan et glissade avant l'arrêt) et sons du combat (`Sounds.Sfx.Santa*`, sons déjà
vérifiés réutilisés, musique de boss) ajoutés le 29/11 ; vérifié que les sons se déclenchent, pas encore écouté ni
glissé à l'écran. Badges des 3 boss : emplacements dans `Config/Badges.luau` (`SeasonBosses`), à créer par Antoine. Réglages ❓ dans `Config/Santa.luau` et `Balance.Minigames.SleighLift`.

## 5. Les récompenses

- **Maison de Noël** (`Unlocks.XmasHouse`) : neige sur le toit, guirlandes lumineuses qui clignotent sur le toit et
  la façade, couronne sur la porte, sapin décoré et bonhomme de neige musclé dans le jardin. Visible par tous ; le
  propriétaire l'allume ou l'éteint (réglage sauvegardé). Elle reste toute l'année.
- **Bois de renne et nez rouge** (accessoire, catégorie Accessory) : se porte comme les autres objets de style.
- **Tenue de Père Noël** : ensemble complet (haut, bas) au niveau des tenues Robux (silhouette, détails, effet
  « neige dorée » visible par tous), jamais vendu. Bonnet compris.

**Réalisation des modèles (29/11/2026).** Construits sur les 14 corps de stade par `tools/blender/build_style.py`
(lancé sans écran : `blender -b assets/blender/wardrobe.blend --python tools/blender/build_style.py`) :
- bois de renne : `accessories.py` (deux bois ramifiés, pointes ivoire, grelots d'or, nez rouge brillant) ;
- tenue de Swole Santa : `premium_looks.py`, `SantaSuit` (manteau de velours à fourrure, ceinture à boucle d'or,
  flocon et boutons lumineux, courte cape doublée de vert avec flocons d'or lumineux, bonnet à pompon lumineux ;
  pantalon, ceinture, bottes à revers de fourrure). Néons et peau : `StyleSets.Glow/Skin.SantaSuit`, reliés par
  `StyleItems.fxSet` (la tenue n'est pas un ensemble vendu).
Pour les voir dans le jeu : importer `assets/export/characters/MogLife_Update.fbx` dans Studio, puis lancer
`tools/install_characters.luau` (qui active `StylePieces.pending.luau`). Avant l'import, seuls les blocs de secours
existent (sur un avatar Roblox sans corps de stade). Pas d'effet de particules « neige dorée » en plus des néons :
❓ à ajouter si Antoine le veut (Auras / Footsteps comme les tenues Robux).
