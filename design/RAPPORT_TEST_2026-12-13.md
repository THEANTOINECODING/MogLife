# Compte rendu du 13/12/2026 : badges, test « comme un joueur », rythme

## 1. Badges : en place dans le code

`src/shared/Config/Badges.luau` contient les 15 numéros envoyés :

| Badge | Clé dans le code | Numéro |
|---|---|---|
| Kevin Mogged | Bosses.Kevin | 2733798399302911 |
| Bronze Breaker | Bosses.Brayan | 2268179881291724 |
| Turbo Tamed | Bosses.CoachTurbo | 41954178360003 |
| Leg Day Avenger | Bosses.NoLegs | 2626579705993431 |
| New King of the Block | Bosses.BlockKing | 2136894302522572 |
| God Slayer | Bosses.PumpGod | 2049501876920197 |
| GOD MOGGER | Stages.GodMogger | 2971193636257121 |
| Swole Santa | SeasonBosses.Santa | 3961697686411706 |
| Snowball Champion | SeasonBosses.ElfChief | 825137892605592 |
| Antler Wrestler | SeasonBosses.Reindeer | 4398758259797889 |
| S-Rank Rep Machine | FirstS | 408507165739868 |
| Ascension I à IV | Ascension[1..4] | 3631967648210683, 3255236664309700, 2600108640442597, 2764463905032755 |

- Ascension V à X : toujours à 0 (badges pas encore créés, rien n'est donné). Rien ne presse.
- Les joueurs reçoivent les badges d'après leur sauvegarde : ceux qui ont déjà battu un boss les auront à leur prochaine connexion.
- **À faire par toi : republier la place** (guide `LANCEMENT.md`, étapes 1 et 2). Tant qu'elle n'est pas republiée, le jeu en ligne a encore les `0`.

## 2. Incident pendant le test (réglé)

Pour jouer « comme un nouveau joueur », j'avais copié ta sauvegarde puis remis ton profil à zéro dans Studio. Studio a fermé la place en plein test (fermeture ou plantage, cause inconnue) : le profil de test (22 Mog, 25 Cash) a été enregistré à la place de ta vraie sauvegarde.
**J'ai tout restauré depuis la copie complète** (Mog 123 675, Cash 22 406, stade 7, 30 objets de style, 6 boss) et vérifié après rechargement.

Pour que ça ne puisse plus arriver : `DataService` a maintenant un mode test réservé à Studio. Avec l'attribut `MockData = true` sur `ServerStorage` (à poser avant de lancer le test), chaque joueur reçoit un profil neuf gardé en mémoire et **jamais sauvegardé**. Le jeu publié n'est pas concerné. L'attribut est retiré à la fin du test.

## 3. Ce que j'ai vu en jouant (nouveau joueur, profil de test)

Je n'ai pu jouer que le début : l'écran de l'ordinateur s'est mis en veille ou verrouillé, Studio a cessé d'afficher l'image puis de recevoir les clics. Le reste du jeu (6 exercices, 8 aides, 7 boss, arènes, événements, duel) avait été vérifié lors de la session précédente.

**Bien :**
- Création du personnage claire : les onglets sont lisibles, « See future me » montre le GOD MOGGER (bonne accroche) et l'onglet Coiffure zoome sur le visage.
- L'intro « Welcome to MUSCLE CITY » survole la ville : on comprend tout de suite où on est.
- Tutoriel : l'objectif est clair (« Do a curl series in your garage », étape 1/4), avec un trait lumineux vers la cible et la barre « Next boss: Kevin 0 / 70 Mog ».
- Premières minutes : une série de curls dure 24 s et rapporte 22 à 27 Mog, soit environ 3 séries pour Kevin. Le bocal de maman rapporte 25 Cash.

**Corrigé directement :**
- **Caméra bouchée à l'arrivée** : sur 7 maisons sur 20, un feu tricolore ou un lampadaire se trouvait entre la caméra et le personnage au premier plan du jeu. Le point d'arrivée est décalé de 4,5 studs (`PlotService`) ; vérifié par calcul sur les 20 maisons avec la vraie position de la caméra après l'intro.

**À décider (je n'ai pas touché) :**
- **Grand mur gris autour de la ville** : dans l'intro et en jeu, une immense paroi grise remplit la moitié du ciel (tribunes ou décor lointain). Ça fait « pas fini » à côté de la ville colorée. Pistes : l'éclaircir, l'abaisser, la cacher dans la brume, ou la remplacer par des collines.
- **L'écran de fin de série bloque le personnage** tant qu'on n'a pas choisi « Keep going » ou « Done ». C'est voulu, mais un nouveau joueur qui veut juste partir doit d'abord cliquer. Option : fermer l'écran tout seul si le joueur bouge le joystick.

## 4. Rythme après le passage à ×1,4 (D158) : simulation

`tools/simulate_economy.luau`, lancé dans Studio avec la configuration actuelle :

| Profil | Kevin | Brayan | Coach Turbo | Monsieur Pas-Les-Jambes | Roi du Quartier | Dieu du Pump |
|---|---|---|---|---|---|---|
| Joueur précis | 1:35 | 8:16 | 30:40 | 1:02:47 | 1:42:56 | prêt vers **2:29** |
| Joueur moyen (aides, événements) | 2:24 | 11:52 | 45:18 | 1:39:04 | 2:15:56 | battu à **3:25** (10 défaites) |
| Joueur moyen avec boosts et pareur | 2:24 | 10:19 | 39:01 | 1:24:13 | 1:49:46 | battu à **2:37** |

- Le joueur précis tombe pile sur ta cible de 2 h 30. **Le joueur moyen met environ 3 h 25**, dont une bonne part perdue en défaites contre les boss.
- **❓ Décision à prendre** : garder ainsi (2 h 30 pour un bon joueur), ou viser 2 h 30 pour le joueur moyen, ce qui revient à peu près à l'ancien rythme (multiplicateur proche de ×1 au lieu de ×1,4 ; à confirmer en relançant la simulation, car le temps ne suit pas exactement les seuils).
- Limite : c'est une estimation (hypothèses déclarées dans le script), pas une vraie partie. Le joueur faible sans aides reste bloqué à Brayan dans la simulation, parce qu'elle ne le fait jamais progresser.

## 5. Fichiers modifiés

- `src/shared/Config/Badges.luau` : les 15 numéros de badges.
- `src/server/Services/PlotService.luau` : point d'arrivée décalé (caméra dégagée).
- `src/server/Services/DataService.luau` : mode test `MockData` (Studio seulement).
- `design/RAPPORT_TEST_2026-12-13.md` : ce compte rendu.

`stylua` et `selene` : 0 erreur. Studio a le même code que `src/` (synchronisé à la main : le plugin Rojo n'était pas connecté).

## 6. Pour toi demain

1. Republier la place, pour que les badges et les correctifs soient en ligne.
2. Décider du rythme (section 4) et du mur gris (section 3).
3. Prix des Game Pass dans le Creator Hub (149 à 399 R$, D158), toujours à changer.
4. La vidéo de la page est en cours de rendu (plusieurs heures). Ne mets pas en ligne l'ancien `video_godmogger.mp4` (aperçu basse définition d'avant les corrections).
5. Reconnecter le plugin Rojo dans Studio.
