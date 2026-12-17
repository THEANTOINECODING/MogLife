# Mise en ligne de MOG LIFE — guide pas à pas (préparé le 09/12/2026)

Tout ce qu'Antoine doit faire pour publier le jeu, dans l'ordre. Durée totale estimée : environ 1 h 30, plus les badges, étalés sur plusieurs jours (voir étape 6).
Les textes à coller sont prêts dans `design/PAGE_DU_JEU.md`. Les images sont prêtes dans `assets/export/`.

> ⚠ La saison de Noël (village SWOLE POLE, 3 boss) ferme le **6 janvier** (UTC). Chaque jour de retard est un jour de saison perdu.

---

## Étape 1 — Studio a bien le dernier code (5 min)

1. Ouvrir le terminal dans le dossier `MogLife` et lancer `rojo serve`. Si c'est déjà lancé par Claude, ne rien faire.
2. Dans Studio : onglet **Plugins → Rojo → Connect**. Le panneau doit afficher « MogLife — localhost:34872 ».
3. Vérification rapide : lancer **Play**. L'écran de chargement doit montrer le GOD MOGGER qui fait des curls. Arrêter **Stop**.

## Étape 2 — Publier la place (5 min)

1. Studio : **Fichier → Publier sur Roblox** (ou Alt+P).
2. Choisir l'expérience existante **MOG LIFE** (place 103855142580510). Ne pas en créer une nouvelle, sinon les produits Robux, les Game Pass et les badges ne marcheront pas.
3. Attendre « Publication terminée ».

Avant chaque nouvelle publication, refaire l'étape 1 : sans Rojo connecté, Studio publie un vieux code.

## Étape 3 — Informations de base (15 min)

Creator Hub → **Creations** → MOG LIFE → **Configure** (ou Configure Experience).

| Champ | Valeur |
|---|---|
| Name | `MOG LIFE : become a GOD MOGGER 💪🗿` |
| Description | Le bloc anglais de `design/PAGE_DU_JEU.md` |
| Genre | Simulation (ou Comedy / Humor si la liste le propose) |
| Devices | Phone, Tablet, Computer, Console ✅ ; VR ❌ (le jeu n'est pas fait pour la VR) |
| Max Players | **20** (la carte a 20 maisons ; c'est dans **Places → Configure Place → Access**) |
| Server Fill | Roblox optimise (par défaut) |
| Private servers | Au choix : gratuit ou payant (ex. 50 R$/mois) ; pas obligatoire |

**Description en français** : Configure → **Localization** → onglet de traduction des informations du jeu. Choisir le français et coller le bloc français de `PAGE_DU_JEU.md` (le titre peut rester identique).

## Étape 4 — Icône et vignettes (10 min)

Configure → **Places** ou **Basic Info → Icon / Thumbnails** :

- **Icône** (512 × 512) : `assets/export/page/icon_godmogger.png` (le GOD MOGGER en double biceps).
- **Vignettes** (1920 × 1080, jusqu'à 10), dans cet ordre :
  1. `thumb_progression.png` : de Normie à GOD MOGGER, ce qu'on fait dans le jeu ;
  2. `thumb_versus_santa.png` : combat contre Swole Santa (à remonter en 1ʳᵉ position jusqu'au 6 janvier si tu veux mettre Noël en avant) ;
  3. `thumb_versus_pumpgod.png` : combat contre le Dieu du Pump.
  Ce sont des rendus 3D des vrais modèles du jeu, sans texte (version finale du 12/12/2026, D157).

- **Vidéo** (facultative, payante : environ 500 Robux sur le Creator Hub ; 30 s maximum) : `assets/export/page/video_godmogger.mp4`, à ajouter dans la même liste que les vignettes (bouton d'ajout de vidéo). Elle enchaîne les scènes des vignettes en mouvement (garage du Normie, GOD MOGGER, face-à-face Swole Santa, Dieu du Pump, plan final), sans texte ni son (D159). Roblox ne l'affiche pas sur Xbox, PlayStation ni en VR : les vignettes restent indispensables.

Roblox modère les images et les vidéos : compter quelques minutes avant qu'elles apparaissent.

## Étape 5 — Questionnaire de maturité et accès public (15 min)

1. Configure → **Audience** (ou *Maturity & Compliance*) → remplir le questionnaire honnêtement. Contenu du jeu :
   - violence : comique et légère seulement (combats de « regards », boules de neige, plaquage de piano), sans sang ni arme ;
   - pas de contenu romantique, ni de jeux d'argent, ni d'alcool ;
   - chat textuel standard de Roblox ; achats en Robux (produits et Game Pass).
   Résultat attendu : **Minimal** ou **Mild**, donc ouvert à tous les âges.
   > ⚠ **Règles Roblox vérifiées le 17/12/2026** ([Kids and Select](https://create.roblox.com/docs/production/publishing/kids-and-select)) :
   > - **Au lancement, le jeu n'est visible que des 16 ans et plus** (âge vérifié) et des amis de confiance. Il faut un âge vérifié et un compte d'au moins 2 jours.
   > - **Pour les moins de 16 ans**, il faut en plus : identité vérifiée (visage si moins de 18 ans, pièce d'identité sinon), validation en deux étapes, questionnaire complet (Minimal, Mild ou Moderate), **et** soit Roblox Plus / Premium depuis 2 mois, soit 1 000 Robux remboursables, **et** 100 parties uniques de joueurs « très engagés » de 16 ans et plus en 60 jours, puis l'examen de sécurité.
   > - Suivi : Creator Hub → le jeu → **Publish Settings → Manage Audience**. Ces règles valent aussi pour chaque mise à jour.
2. Dans **Publish Settings → Manage Audience → Manage access** : passer l'expérience en **Public**.
3. La console (Xbox, PlayStation) demande aussi ce questionnaire : il doit être rempli pour que la case Console reste cochée.

## Étape 6 — Badges (5 gratuits par jour)

Les règles de Roblox, à revérifier sur la page de création : 5 badges gratuits par 24 h et par expérience, puis 100 R$ le badge supplémentaire.
21 badges sont à créer. Les 5 premiers (stades Gym Rat → Gigachad) existent déjà.

Où : Creator Hub → MOG LIFE → **Associated Items → Badges → Create a Badge**. Pour chacun : image, nom, description, puis **copier son numéro** (Badge ID).

**Jour 1 — les plus vus** (dans l'ordre) :

| Image (`assets/export/badges/`) | Nom | Description |
|---|---|---|
| `Boss_Kevin.png` | Kevin Mogged | You out-mogged Kevin "I'll Start Tomorrow". Today was the day. |
| `Boss_Brayan.png` | Bronze Breaker | You out-mogged Brayan the Bronzed. Not even his tan could save him. |
| `Season_Santa.png` | Swole Santa Lifted | You lifted Swole Santa's sleigh. You're on the strong list! |
| `Season_ElfChief.png` | Snowball Champion | You beat Jingles, Head Elf, in a snowball Mog-off. |
| `Season_Reindeer.png` | Antler Wrestler | You out-mogged Antlerzilla, the Ripped Reindeer, on the ice. |

Les 3 badges de Noël sont en tête, car la saison ferme le 6 janvier.

**Jour 2** :

| Image | Nom | Description |
|---|---|---|
| `Boss_CoachTurbo.png` | Turbo Tamed | You out-mogged Coach Turbo. Whistle confiscated. |
| `Boss_NoLegs.png` | Leg Day Avenger | You out-mogged Mr. No-Legs. Never skip leg day. |
| `Boss_BlockKing.png` | New King of the Block | You out-mogged the King of the Block. The block is yours now. |
| `Boss_PumpGod.png` | God Slayer | You out-mogged the Pump God at the Colosseum. |
| `Stage_GodMogger.png` | GOD MOGGER | You became a GOD MOGGER. Nobody mogs you now. |

**Jour 3** :

| Image | Nom | Description |
|---|---|---|
| `FirstS.png` | S-Rank Rep Machine | You got your first S grade on a full series. |
| `Ascension_1.png` … `Ascension_4.png` | Ascension I … IV | You ascended to rank I (II, III, IV). Back to noodle, stronger than ever. |

**Plus tard** : `Ascension_5.png` … `Ascension_10.png` (Ascension V … X). Ce sont les joueurs les plus avancés : rien ne presse.

Les badges sont donnés d'après la sauvegarde : un joueur qui a déjà battu un boss reçoit le badge à sa prochaine connexion. Créer un badge plus tard ne fait donc rien perdre.

**Ensuite** : donner la liste « nom → Badge ID » à Claude, qui la colle dans `src/shared/Config/Badges.luau`, ou la coller soi-même (les `0` à remplacer). Republier (étape 1 puis étape 2).

## Étape 7 — Traductions (10 min)

Tous les textes du jeu sont traduits à la main dans 16 langues : français, espagnol, portugais, allemand, italien, russe, polonais, turc, indonésien, vietnamien, thaï, japonais, coréen, chinois simplifié, chinois traditionnel, arabe. Chaque joueur voit le jeu dans la langue de son compte Roblox ; les autres langues restent en anglais.

1. Creator Hub → le jeu → **Audience → Localization** (« Localisation »).
2. Onglet **Languages** (« Langues ») : langue source = anglais, puis **Add Language** pour les 16 langues ci-dessus.
3. Onglet **Table Management** (« Gestion des tables ») → **Upload CSV** → `assets/localization/MogLife_localization_1.csv`, confirmer, puis recommencer avec `MogLife_localization_2.csv`. Deux fichiers, car Roblox limite un envoi à 1 000 textes ; le second s'ajoute au premier.
   > **Erreur « Impossible d'appliquer les modifications »** (17/12) : la phrase anglaise a changé, mais Roblox garde l'ancienne sous la même clé (colonne Key). Envoyer ces phrases dans un petit fichier **sans clé**, comme `MogLife_corrections.csv` : le jeu traduit d'après la phrase, jamais d'après la clé.
4. Onglet **Settings** (« Paramètres ») : activer **Use Translated Content**.
5. Republier la place.

Après un changement de texte dans `Texts.luau` : ajouter la traduction dans `tools/localization/<langue>.tsv`, puis lancer `py -3 tools/build_localization.py` (il signale toute phrase sans traduction) et téléverser à nouveau les deux CSV.

## Étape 8 — Vérifier les achats Robux (5 min)

Tout existe déjà : 10 produits (packs de Cash, packs de Mog, boosts, victoire contre un boss, pack de départ) et 8 Game Pass de tenues.

1. Creator Hub → **Monetization → Developer Products** : vérifier que les 10 produits sont **en vente**, avec les prix voulus.
2. **Monetization → Passes** : vérifier que les 8 tenues sont **On Sale**.
3. Icônes : les nouvelles icônes 3D sont dans `assets/export/store_icons/` (`CashSmall.png`, `Pass_GymDragon.png`, etc.). Pour chaque produit ou pass, ouvrir sa page → changer l'image. Ce n'est pas obligatoire pour lancer, mais elles sont bien plus belles que les anciennes.

## Étape 9 — Test final sur ton iPhone (15 min)

Ouvrir le jeu publié depuis l'application Roblox. Regarder :

- l'écran de chargement (curls, barre, astuces non coupées) ;
- la création du personnage, puis le premier exercice et sa note ;
- un service d'aide, puis la boutique de style ;
- le menu (boutons du côté gauche) et une fenêtre de boutique ;
- la caméra : pincer pour reculer, on doit voir tout le personnage.

Noter tout ce qui gêne (texte coupé, bouton trop petit, animation bizarre) et l'envoyer à Claude.

## Étape 10 — Après le lancement

- **Analytics** (Creator Hub → Analytics) : après 2 ou 3 jours, regarder la rétention du jour 1, le temps de jeu et l'entonnoir (tutoriel → Kevin → premier stade). C'est la meilleure base pour décider des réglages.
- **Fin de Noël** : le 6 janvier, retirer le paragraphe 🎄 de la description.
- Ne pas changer `STORE_NAME` dans `DataService`, sinon la progression des joueurs est effacée.

---

## Questions encore ouvertes (n'empêchent pas de lancer)

1. Économie : le rythme vise maintenant 2 h 30 jusqu'au Dieu du Pump (D158, seuils ×1,4). À vérifier avec les vrais joueurs de l'alpha.
2. Prix Robux : tenues à 149-399 R$ (D158), à mettre à jour dans le Creator Hub (Monetization → Passes).
3. Renne de Noël : Antlerzilla (D158).
