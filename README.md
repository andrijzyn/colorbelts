# Colorful Belts 2

A Factorio 2.1 mod: belts are colored by what they carry. Download it from the
[mod portal](https://mods.factorio.com/mod/ColorfulBelts2).

It is an update of [Colorful Belts](https://mods.factorio.com/mod/ColorfulBelts) by DellAquila
(graphics idea by drd_avel).

## Automatic mode (default)

- Every belt is recolored by the item it carries. The world view and the map both change.
- Ores and the items smelted directly from them get the ore's map color. Mods that recolor ores
  (e.g. Realistic Ores) therefore recolor the belts too.
- Each color has its own map color, so parallel belt lines are easy to tell apart.
- Belts remember what they carried. A belt with sparse or mixed items does not flicker.
- Recoloring keeps items, wires and circuit settings. A mined colored belt gives the plain belt.
  Blueprints and the pipette use the plain belt.
- The work per tick is fixed (60 belts by default). Areas where nothing changes are checked less
  and less often.

## Classic mode

Turn off the startup setting "Automatic coloring by content" to get the original mod's behavior:
craftable colored belts in 11 colors, recipes to remove the color, and recycler support.

## Settings

| Setting | Type | Default | What it does |
|---|---|---|---|
| Automatic coloring by content | startup | on | Automatic mode; off = classic mode |
| Paint belts in the world view | startup | on | Off: belts look normal and are colored only on the map |
| Colors | startup | all 11 | Classic mode: which colors to create |
| Belt tiers | startup | all | Comma-separated belt names to color |
| Recipes to remove color | startup | on | Classic mode: recipes back to the plain belt |
| Item → color | map | empty | Overrides, e.g. `copper-plate=green, iron-plate=rust, stone=none`; colors: grey, red, white, blue, green, black, purple, yellow, orange, cyan, rust, or `ore-<ore item>` |
| Uncolor belts with other items | map | on | A colored belt that now carries an item with no color turns plain |
| Belt memory | map | 20 | How many scans a belt remembers what it carried |
| Belts checked per tick | map | 60 | Raise it to color a big base faster (60 ≈ 0.2 ms per tick) |

Console command: `/cb2-rescan` rescans all belts; `/cb2-rescan forget` also clears the belt
memory.

## Compatibility

- Factorissimo 3: colored belts connect to factory entrances. A belt that is linked to a factory
  entrance keeps its color: recoloring it would make Factorissimo rebuild the link and drop the
  items in transit on the floor. Fixed in 1.3.1
  ([report](https://mods.factorio.com/mod/ColorfulBelts2/discussion/6b11e68e6a289895331e3023)).

## Reporting a problem

Open an issue here or on the mod portal. Please include:

- the mod version;
- the other mods in use (or `factorio-current.log`);
- what you did and what happened.

## Building

`./build.sh` writes `dist/ColorfulBelts2_<version>.zip`, ready to upload. It needs Python 3.
The version comes from `info.json`. Add a `changelog.txt` entry for every release.

## License

Public domain ([Unlicense](LICENSE)), like the original mod.
