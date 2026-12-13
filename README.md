# TilBuci Player for Godot

Plays TilBuci movies exported as ZIP files inside Godot 4.4+ projects.

TilBuci is an authoring tool for interactive multimedia. This add-on brings its
player to Godot: it imports a movie ZIP, validates it against a compatibility
profile, and renders scenes, instances, interfaces, menus, inventory, card
battles, dialogues, targets and accessibility filters while running the movie
action scripts.

## Requirements

- **Godot 4.4 or newer** (standard build, GDScript only; C# is not required).
- A TilBuci movie exported as a **ZIP** file.

## Installation

### From the Asset Library

1. Open the **AssetLib** tab in the Godot editor.
2. Search for **TilBuci Player** and install it.

### Manual installation

Copy the `addons/tilbuci` folder into your project, keeping the path exactly
`res://addons/tilbuci`:

```text
your_project/
  project.godot
  addons/
    tilbuci/
      plugin.cfg
      ...
```

Then open **Project > Project Settings > Plugins** and enable
**TilBuci Player**. The **Project** menu gains the import, list and validate
entries.

## Importing a movie

1. Use **Project > TilBuci: import movie (.zip)...** and pick the movie ZIP.
2. Read the compatibility report: `runs`, `runs_with_warnings` or `blocked`.
3. Note the movie id shown in the report.

The ZIP is extracted under the project's `user://tilbuci/movies` folder and is
not copied into `res://` or into the export.

## Playing a movie

Add a `TilBuciSurface` node to a scene whose root is a `Control`, make both the
root and the surface fill the window (**Anchors Preset > Full Rect**), set
`autoload_movie_id` to the imported id, and run the project. From code:

```gdscript
var surface := TilBuciSurface.new()
surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
add_child(surface)
surface.load_movie_id("my_movie")
```

## Documentation

- [`docs/howtouse.md`](docs/howtouse.md) — install, import, add the surface,
  start playback, host callbacks and troubleshooting.
- [`docs/howitworks.md`](docs/howitworks.md) — architecture, action engine,
  compatibility profiles, media pipeline, layer order, public API and limits.

## Project settings

| Setting | Default | Purpose |
|---|---|---|
| `tilbuci/profile` | `godot-core` | Compatibility profile used by import validation. |
| `tilbuci/log_level` | `info` | `debug`, `info`, `warning`, `error` or `none`. |
| `tilbuci/texture_cache_mb` | `512` | Texture cache budget; `0` disables eviction. |

## License

TilBuci Player is licensed under the **Mozilla Public License 2.0**. See
[`LICENSE`](LICENSE) for the full text. Every source file starts with the MPL-2.0
notice.

## Version

0.1.0
