# TilBuci Player for Godot

This addon allows for the import of movies created in TilBuci ([tilbuci.com.br](https://tilbuci.com.br)) into projects built using the Godot engine (version 4.4 or later).

## Tutorials

Check the **docs** folder for examples on how to convert your TilBuci movie into a Godot project ([dialogue.md](docs/dialogue.md)), as well as how to use a TilBuci movie to add an interface to an existing game project ([isometric.md](docs/isometric.md)).

<img width="2394" height="736" alt="tilbucigodot" src="https://github.com/user-attachments/assets/cd35ee19-8f72-49ad-aa49-badc5c06e325" />

## Installation

### From the Asset Library (hopefully soon)

1. Open the **AssetLib** tab in the Godot editor.
2. Search for **TilBuci Player** and install it.

### Manual installation

Copy the `addons/tilbuci` folder into your project, keeping the path exactly `res://addons/tilbuci`:

Then open **Project > Project Settings > Plugins** and enable **TilBuci Player**. The **Project** menu gains the import, list and validate entries.

## Importing a movie

1. Use **Project > TilBuci: import movie (.zip)...** and pick the movie ZIP.
2. Read the compatibility report: `runs`, `runs_with_warnings` or `blocked`.
3. Note the movie id shown in the report.

The ZIP is extracted under the project's `user://tilbuci/movies` folder and is not copied into `res://` or into the export.

## Playing a movie

Add a `TilBuciSurface` node to a scene whose root is a `Control`, make both the root and the surface fill the window (**Anchors Preset > Full Rect**), set `autoload_movie_id` to the imported id, and run the project. From code:

```gdscript
var surface := TilBuciSurface.new()
surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
add_child(surface)
surface.load_movie_id("my_movie")
```

## License

TilBuci Player is licensed under the **Mozilla Public License 2.0**. See
[`LICENSE`](LICENSE) for the full text. Every source file starts with the MPL-2.0
notice.

## Version

We are at version 0.1.0. Consider this software to be in an alpha stage. Please use the issues section of this repository to report bugs and provide suggestions.
