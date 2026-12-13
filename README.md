# sado_Atlas

*English below.*

Addon pour **WoW Forever** : les **biomes** de la zone où tu es, le **type** de ta cible, et un atlas des zones, donjons, raids, boss et objets situationnels (objets qui marchent dans un biome ou contre un type d'ennemi).

## Ce que ça fait
- **Petite boîte** : les biomes de la zone ou de l'aile actuelle, avec leurs icônes, et le type de ta cible (élémentaire, démon…). Déplaçable, verrouillable, transparente quand la souris n'est pas dessus.
- **Atlas** (`/satlas` ou bouton de la minicarte) :
  - **Zones** : chaque zone et sous-zone avec ses biomes, filtrables par biome.
  - **Donjons / Raids** : la liste des boss par aile, avec le type, la famille et les biomes de chacun. Pour les raids Forever (Hyjal Summit, The Barrow Deeps, Onyxia), il y a aussi les modèles 3D de chaque ennemi et ses capacités au survol.
  - **Objets** : tous les objets situationnels, triés par biome ou par type, avec leur origine (boss, quête, vendeur, craft).
- **Rappel d'objets (expérimental)** : quand tu cibles un boss de raid hors combat et qu'un objet de tes sacs marche mieux contre lui (ou dans le biome), une fenêtre te propose de l'équiper ou de l'utiliser. Elle propose aussi de remettre ton objet habituel après le boss. Tout se règle à la première ouverture ou avec `/satlas setup`.
- **Français et anglais** : la langue suit celle du client.

## Installation
1. Télécharge le zip de la dernière version (Releases).
2. Décompresse le dossier `sado_Atlas` dans `World of Warcraft/_forever_/Interface/AddOns/`.
3. Relance le jeu.

## Commandes
`/satlas` atlas · `/satlas box` boîte · `/satlas lock` verrouiller · `/satlas alpha 50` opacité · `/satlas minimap` bouton · `/satlas setup` rappels et profils · `/satlas reminder` rappels on/off · `/satlas icons` icônes · `/satlas reset` positions

## À savoir
- En combat, le jeu masque le type des PNJ aux addons. La boîte garde le type lu avant le pull. Une cible prise en plein combat affiche « type masqué ».
- Les biomes viennent des données du jeu. Les ailes de The Barrow Deeps marquées `??` sont des hypothèses : l'addon apprend la bonne aile quand tu cibles le boss.
- Les retours sont bienvenus : Discord **_sad0**.

---

# sado_Atlas (English)

Addon for **WoW Forever**: the **biomes** of the zone you are in, the **creature type** of your target, and an atlas of zones, dungeons, raids, bosses and situational items (items that work in a biome or against an enemy type).

- **Info box**: biomes of the current zone or wing, and your target's type.
- **Atlas** (`/satlas`): zones by biome, dungeon and raid bosses by wing (type, family, biomes; 3D models and abilities for the Forever raids), every situational item with where it comes from.
- **Item reminder (experimental)**: out of combat, when you target a raid boss and an item in your bags works better against it, a popup offers to equip or use it, then to put your usual item back.
- English and French, following the client.

Install: unzip `sado_Atlas` into `World of Warcraft/_forever_/Interface/AddOns/` and restart the game. Feedback: Discord **_sad0**.
