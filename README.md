# sado_Atlas

*English below.*

Addon pour **WoW Forever** : les **biomes** de la zone où tu es et un atlas des zones, donjons, raids, boss et objets situationnels (objets qui marchent dans un biome ou contre un type d'ennemi).

## Ce que ça fait
- **Petite boîte** : les biomes de la zone ou de l'aile actuelle, avec leurs icônes. Déplaçable, verrouillable, transparente quand la souris n'est pas dessus.
- **Atlas** (`/satlas` ou bouton de la minicarte), sombre, onglets en haut, avec une recherche (zone, boss, objet) :
  - **Zones** : chaque zone et sous-zone avec ses biomes, filtrables par biome.
  - **Donjons / Raids** : les instances à gauche, les boss par aile au milieu (type, famille, biomes), la fiche du boss à droite. Pour les raids Forever (Hyjal Summit, The Barrow Deeps, Onyxia), la fiche montre les modèles 3D de chaque ennemi et ses capacités au survol.
  - **Objets** : tous les objets situationnels, triés par biome ou par type, avec leur origine (boss, quête, vendeur, craft). Filtres « dans mes sacs » et « utilisable par moi » (classe et spé détectée).
- **Recherche** : mots (« undead 40-60 », « 40+ »), info-bulle des mobs avec leur modèle 3D au survol, page de chaque objet (où il sert).
- **Rappel d'objets (expérimental)** : quand tu entres dans une zone ou une aile et qu'un objet de tes sacs marche mieux dans son biome, une fenêtre te propose de l'équiper, puis de remettre ton objet habituel. Les rappels au ciblage d'un boss ou d'un monstre (type de créature) marchent probablement mal à cause des restrictions de l'API du jeu : ils sont décochés par défaut. Tout se règle à la première ouverture ou avec `/satlas setup`.
- **Français et anglais** : la langue suit celle du client.

## Installation
1. Télécharge le zip de la dernière version (Releases).
2. Décompresse le dossier `sado_Atlas` dans `World of Warcraft/_forever_/Interface/AddOns/`.
3. Relance le jeu.

## Commandes
`/satlas` atlas · `/satlas box` boîte · `/satlas lock` verrouiller · `/satlas alpha 50` opacité · `/satlas minimap` bouton · `/satlas setup` rappels et profils · `/satlas reminder` rappels on/off · `/satlas icons` icônes · `/satlas reset` positions

## À savoir
- Les biomes viennent des données du jeu. Les ailes de The Barrow Deeps marquées `??` sont des hypothèses : l'addon apprend la bonne aile quand tu cibles le boss.
- Les retours sont bienvenus : Discord **_sad0**.

---

# sado_Atlas (English)

Addon for **WoW Forever**: the **biomes** of the zone you are in and an atlas of zones, dungeons, raids, bosses and situational items (items that work in a biome or against an enemy type).

- **Info box**: biomes of the current zone or wing.
- **Atlas** (`/satlas`), dark, tabs on top, with a search box (zone, boss, item): zones by biome, dungeon and raid bosses by wing (type, family, biomes; 3D models and abilities for the Forever raids), every situational item with where it comes from (filters: in my bags, usable by me, from your class and spec).
- **Search** with mob tooltips and 3D models on mouse over, and a page per item.
- **Item reminder (experimental)**: when you enter a zone or wing where an item in your bags works better (its biome), a popup offers to equip it, then to put your usual item back. Reminders on a targeted boss or monster likely fail on the game's API restrictions: off by default.
- English and French, following the client.

Install: unzip `sado_Atlas` into `World of Warcraft/_forever_/Interface/AddOns/` and restart the game. Feedback: Discord **_sad0**.
