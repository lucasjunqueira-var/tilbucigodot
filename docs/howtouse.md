# How to use the TilBuci Godot add-on

This guide walks through the four steps needed to play a TilBuci movie inside a
Godot project:

1. install the add-on;
2. import a movie ZIP;
3. add a `TilBuciSurface` to a scene;
4. load and start the movie.

It documents only what ships in this package (`addons/tilbuci`). For the internal
architecture, see `howitworks.md`.

## Requirements

- **Godot 4.4 or newer** (standard build, GDScript only; C# is not required).
- A TilBuci movie exported as a **ZIP** file.
- Media inside the ZIP in formats Godot can load: PNG/JPG/WEBP/SVG pictures,
  MP3/OGG/WAV audio, Ogg Theora video and TTF/OTF/WOFF/WOFF2 fonts. There is no
  transcoding; refused media is reported during import.

## 1. Install the add-on

1. Locate the `addons/tilbuci` folder in this package.
2. Copy it into the root of your Godot project, keeping the path exactly
   `res://addons/tilbuci`. The folder must contain `plugin.cfg` directly:

   ```text
   <your project>/
     project.godot
     addons/
       tilbuci/
         plugin.cfg
         plugin.gd
         ...
   ```

3. Open the project in Godot and go to **Project > Project Settings > Plugins**.
4. Enable **TilBuci Player** (the `Enable` checkbox).
5. Confirm the installation: the **Project** menu (the tool menu next to
   *Project Settings*) now contains:

   - `TilBuci: import movie (.zip)...`
   - `TilBuci: list imported movies`
   - `TilBuci: validate imported movies`

If the entries do not appear, check the **Output** panel for script errors and make
sure `plugin.cfg` is at `res://addons/tilbuci/plugin.cfg` (not one folder deeper).

### Optional project settings

The add-on reads three settings lazily; add them to `project.godot` (or through
**Project Settings > General**) before playing:

```ini
[tilbuci]

profile="godot-core"
log_level="info"
texture_cache_mb=512
```

| Setting | Default | Meaning |
|---|---|---|
| `profile` | `godot-core` | Compatibility profile used when validating imports. `godot-extended` enables the optional actions. |
| `log_level` | `info` | `debug`, `info`, `warning`, `error` or `none`. |
| `texture_cache_mb` | `512` | Texture cache budget in MB; `0` disables eviction. |

## 2. Import a movie

The movie is imported once and extracted outside `res://`, under the project's
`user://tilbuci/movies` folder, so it does not bloat the project or the export.

1. Open **Project > TilBuci: import movie (.zip)...**.
2. Pick the movie ZIP. It may contain `movie.json` at the archive root or inside a
   single top-level folder; the importer finds the movie root itself.
3. Read the report dialog:
   - **runs**: the movie is compatible with the selected profile and was imported;
   - **runs_with_warnings**: the movie works but some actions or media were
     reported; confirm to keep it, or cancel to remove the import;
   - **blocked**: the movie needs actions the profile refuses; it is removed from
     the repository.
4. Note the **movie id** shown in the report. It is the value declared in
   `movie.json` and the one used later to load the movie.
5. Use **TilBuci: list imported movies** to see ids and folders, and
   **TilBuci: validate imported movies** to re-run the profile check at any time.

The import writes a `tilbuci_import.json` manifest next to the extracted files.
Importing the same ZIP again reuses the same folder.

### Importing from code

You can import without the editor menu, which is useful for automated setup:

```gdscript
var report := TilBuciMovieImporter.import_zip("/absolute/path/my_movie.zip")
if not report.ok:
	push_error("import failed: " + report.error)
else:
	print("imported movie: ", report.movie_id)
```

`TilBuciMovieImporter` is a global class from the add-on. The ZIP path can be any
path the OS can read (it does not need to be inside the project). `import_zip` only
extracts the archive; the profile validation shown by the editor menu is performed
by `TilBuciImportFlow.run()`, which also removes refused imports. Use it when you
need the same checks from code.

## 3. Add a TilBuciSurface to a scene

A `TilBuciSurface` is a `Control` that plays one movie and letterboxes it inside its
own rectangle. You can add it in the editor or create it from code.

### Option A: through the editor

> **The scene root must be a `Control`, and both the root and the surface must fill
> the window.** Two common traps:
> - the **2D Scene** template creates a `Node2D` root. A `Control` child of a
>   `Node2D` has no parent rectangle, so anchors do not work and the surface stays
>   at 0×0;
> - a bare `Control` starts at 40×40. If only the surface is set to Full Rect, it
>   fills those 40×40 and the movie appears in a small square.

1. Create the scene with a `Control` root: **Scene > New Scene**, then choose
   **User Interface** (the root already comes in Full Rect) or **Other Node** and
   pick `Control`. Name it `Main`.
2. **Make the root fill the window.** With `Main` selected, open the **Inspector**,
   set **Control > Layout > Layout Mode** to **Anchors** if it is in **Position**,
   then set **Anchors Preset** to **Full Rect** (the same preset is in the 2D
   toolbar's **Layout** menu). Alternatively, set **Layout > Transform > Size** to
   the window size, for example 1280×720.
3. Select the root and add a child node with **Add Child Node**, searching for
   `TilBuciSurface` (the add-on registers it as a global class).
   - Alternatively, add a plain `Control` and attach
     `res://addons/tilbuci/runtime/tb_surface.gd` to it.
4. **Make the surface fill the root.** With the surface selected, set **Layout
   Mode** to **Anchors** (a new `Control` starts in Position, where the anchors
   presets are not offered) and **Anchors Preset** to **Full Rect**. In code it is
   `surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)`.
5. In the **Inspector**, set `autoload_movie_id` to the movie id from step 2.
   `autoload_movie_zip` is an alternative: it takes a ZIP path, imports it at
   runtime and then plays it.
6. Press **F5** (Run Project) or **F6** (Run Current Scene). The movie starts as
   soon as the surface enters the scene tree.

A `Node2D` root can still be used if the surface gets an explicit size: select it,
open **Layout > Transform** and set **Size** (for example 1920×1080). Anchors will
not work in that setup.

Useful exported properties at this point:

| Property | Default | Effect |
|---|---|---|
| `autoload_movie_id` | empty | loads this imported movie on `_ready` |
| `autoload_movie_zip` | empty | imports and plays this ZIP on `_ready` |
| `orientation_mode` | `auto` | `auto`, `horizontal` or `vertical` layout |
| `draw_movie_background` | `true` | paints the movie screen colour; `false` leaves the surface transparent |
| `show_profile_notices` | `true` | shows notices for refused media/actions |
| `accept_gamepad` | `true` | translates joypad input to movie inputs |
| `click_through` | `false` | only interactive movie content captures the mouse; empty areas reach controls behind |
| `allow_host_calls` | `true` | allows `system.calljs` to reach host callbacks |

### Transparent background and click-through

Two properties change how the surface relates to the host scene. Both can be set in
the Inspector or at runtime, and both apply immediately.

**`draw_movie_background`** (default `true`) draws a full-rect backdrop with the movie
screen colour (`movie.screen.bgcolor`). Set it to `false` to keep the surface
transparent: the movie viewport is always transparent, so whatever the host draws
behind the surface (a `ColorRect`, a background video, a 3D scene, another control)
becomes visible around and behind the movie content.

- Editor: select the surface, Inspector > uncheck **Draw Movie Background**.
- Code: `surface.draw_movie_background = false`.
- The movie still draws its own instances, backgrounds and covers; only the screen
  colour backdrop is removed.
- The host must draw something behind the surface; a transparent surface over an
  empty window shows the window clear colour.

**`click_through`** (default `false`) controls pointer routing. By default the whole
surface rectangle captures the mouse. With `click_through = true`, the surface stops
capturing the rectangle and routes the pointer manually: clicks over interactive
movie content go to the movie, and clicks over empty areas reach the Godot controls
behind the surface.

- Editor: select the surface, Inspector > check **Click Through**.
- Code: `surface.click_through = true`.
- Interactive content keeps the click: the visible target, decision-flow buttons,
  interface elements with an action, and the topmost instance whose definition has an
  action. Transparent pixels are not evaluated, so an interactive instance always
  holds the click over its whole rectangle.
- While a modal panel is open (instance zoom, menu, inventory, battle or decision
  flow), the surface temporarily returns to normal routing so the panel buttons work,
  then returns to pass-through when the panel closes.
- Keyboard and joypad input are unaffected; only the mouse is routed this way.
- Hosts that manage the pointer themselves can ask
  `surface.pointer_hits_movie(point)` or `stage_pointer_hits_movie(stage_point)`.

```gdscript
surface.draw_movie_background = false  # host background shows through
surface.click_through = true           # empty areas reach controls behind
```

### Option B: from code

```gdscript
extends Control

@export var movie_id: String = "my_movie"

var surface: TilBuciSurface


func _ready() -> void:
	surface = TilBuciSurface.new()
	surface.name = "Surface"
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	surface.draw_movie_background = true   # false: show the host scene behind
	surface.click_through = false          # true: let empty areas click through
	add_child(surface)

	surface.movie_loaded.connect(_on_movie_loaded)
	surface.load_failed.connect(_on_load_failed)

	if not surface.load_movie_id(movie_id):
		push_error("Movie '%s' is not imported in this project." % movie_id)


func _on_movie_loaded(id: String) -> void:
	print("movie loaded: ", id)


func _on_load_failed(reason: String) -> void:
	push_error("movie failed to load: " + reason)
```

The host `Control` (the node with this script) must also fill the window; the
snippet only sizes the surface inside it. Always add the surface to the scene tree
before loading it: the action engine creates timers and interface nodes on the
surface, and some movie actions (`acstart`) require a node inside the tree.

## 4. Start the movie

With the surface in the scene, there are three ways to start playback:

1. **Inspector**: set `autoload_movie_id` (or `autoload_movie_zip`) and run the
   project.
2. **Code, by id**: `surface.load_movie_id("my_movie")`.
3. **Code, from a ZIP**: `surface.load_zip("/absolute/path/my_movie.zip")`, which
   imports the ZIP into `user://tilbuci/movies` and plays it immediately.

A successful load emits `movie_loaded`; failures emit `load_failed` with a stable
reason code (`movie_not_found:...`, `start_scene_missing:...`, `import_failed:...`).
The return value of the loading calls is `true`/`false` for the same purpose.

Once loaded, the movie plays automatically (unless the scene is static) and responds
to keyboard, mouse and joypad input according to the movie's own input map.

### Controlling playback from the host

```gdscript
surface.pause()
surface.play()
surface.goto_scene("scene_id")
surface.load_keyframe(2)
surface.next_keyframe()
surface.previous_keyframe()
```

The surface also exposes the movie variables and the action runner:

```gdscript
surface.tilbuci_setstring("player", "Godot")
var score := surface.tilbuci_getint("score")
surface.run({"ac": "scene.load", "param": ["intro"]})
surface.run('{"ac": "string.set", "param": ["name", "Godot"]}')
```

### Reacting to the movie

```gdscript
surface.scene_changed.connect(func(scene_id: String) -> void: print("scene: ", scene_id))
surface.instance_activated.connect(func(name: String) -> void: print("clicked: ", name))
surface.action_failed.connect(func(action: String, reason: String) -> void:
	push_warning("%s refused: %s" % [action, reason]))
```

`action_failed` reports actions refused by the profile, unknown action names and
missing host callbacks; the movie keeps running.

### Host callbacks from movie scripts

If the movie uses `system.calljs`, register the callback before it runs:

```gdscript
surface.register_host_call("saveScore", func(value: int) -> void:
	print("score: ", value))
```

Every `system.calljs` also emits `external_called(name, args)` (while host calls are
allowed), even when no callback is registered.

## 5. Playing more than one movie

Each surface plays exactly one movie. You can have several surfaces in a scene (or
switch movies on the same surface with `load_movie_id`). Only one surface receives
keyboard/joypad input at a time; a newly added surface takes focus automatically and
`surface.set_focus()` switches back.

```gdscript
second_surface.load_movie_id("other_movie")
second_surface.set_focus()
```

Movies are opened from the repository, which scans `user://tilbuci/movies` on first
use. If you import a ZIP while the program is running, `load_zip` registers the new
folder automatically.

## 6. Rendering the movie in 3D

`TilBuciSurface3D` wraps a surface into a `SubViewport` rendered on a `QuadMesh`, so
the movie can be placed, rotated and scaled as a 3D object. Add it as a `Node3D`,
set `movie_id` (or `zip_path`) and choose how pointer input is delivered
(`input_mode = area3d`, `raycast` or `none`). See `howitworks.md`, section 14, for the
full property list.

## Troubleshooting

| Symptom | Likely cause and fix |
|---|---|
| `movie_not_found:<id>` | The movie is not imported in **this** project. `user://` is per project name; import the ZIP again after renaming/moving the project. |
| Import dialog says `profile_blocked` | The movie uses actions the current profile refuses. Review the report, or switch `tilbuci/profile` to `godot-extended` and import again. |
| "runs with warnings" dialog | The movie works, but some actions/media were reported. Accept to keep it or cancel to discard the import. |
| Gray window / **Anchors Preset** missing | The scene root is a `Node2D`, or the surface is in **Position** layout mode. Use a `Control` root and set the surface **Layout Mode** to **Anchors**, or give it an explicit **Size**. |
| Movie in a small square | The scene root (`Main`) is not Full Rect, so the surface fills only the root. Select the root and set **Anchors Preset** to **Full Rect** (or set **Layout > Transform > Size** to the window size). |
| Black screen, no errors | The surface has no size. Set it to Full Rect under a `Control` root, or give it an explicit size; check `draw_movie_background`. |
| Video error "export it as Ogg Theora" | The movie contains a video codec Godot cannot load. Re-export the video as `.ogv` (a `.mp4` file that actually contains Theora is accepted). |
| Keyboard/joypad does nothing | Only the focused surface receives input; call `set_focus()`. Make sure the surface is inside the scene tree. |
| Keyframes never advance | The scene may be static (`staticsc`) or paused; call `play()`. |
| Text uses the wrong font | The four built-in families ship with the add-on; movie-specific fonts must be inside the ZIP under `media/font/`. |
| Nothing appears after enabling the plugin | `plugin.cfg` must be at `res://addons/tilbuci/plugin.cfg`; check the Output panel for errors and restart the editor. |

## Checklist

- [ ] `addons/tilbuci/plugin.cfg` exists and the plugin is enabled.
- [ ] The ZIP was imported and the report was accepted.
- [ ] The movie id is set on `autoload_movie_id` or passed to `load_movie_id`.
- [ ] The surface is inside the scene tree and has a non-zero size.
- [ ] The scene root is a `Control` and is **Full Rect** (a bare `Control` is 40×40).
- [ ] The surface layout mode is **Anchors** and it is **Full Rect** (or it has an explicit size).
- [ ] Optional settings (`profile`, `log_level`, `texture_cache_mb`) are defined.
- [ ] The project runs on Godot 4.4 or newer.
