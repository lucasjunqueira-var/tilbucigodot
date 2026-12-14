# How to use the TilBuci Player add-on

This guide covers installing the add-on, choosing a compatibility profile,
importing a movie, adding a `TilBuciSurface` to a scene, starting playback and
shipping the movie with an export. It documents only the add-on in this package;
for the internal architecture see `howitworks.md`.

There are two distinct layers, and most confusion comes from mixing them:

- **Editor import** — the **Project** menu validates the movie against a profile
  before importing it. A movie with blocked actions (or unsupported media) is
  refused by the `godot-core` profile.
- **Runtime playback** — when a movie runs, unsupported actions are skipped and
  reported. This happens in both profiles, regardless of how the movie was loaded.

## Quick start

1. Copy `addons/tilbuci` into your project and enable **TilBuci Player**.
2. Import the movie ZIP with **Project > TilBuci: import movie (.zip)...**.
3. Create a scene with a **`Control`** root, add a **`TilBuciSurface`** and make
   **both** fill the window.
4. Set `autoload_movie_id` on the surface and run the project.

The two most common setup mistakes are using the **2D Scene** template (which
creates a `Node2D` root) and leaving the root `Control` at its default 40×40 size.

## 1. Requirements

- **Godot 4.4 or newer**, standard build (GDScript only; C# is not required).
- A TilBuci movie exported as a **ZIP** file.
- Media inside the ZIP in formats Godot can load:
  - pictures: PNG, JPG/JPEG, WebP, SVG;
  - audio: MP3, OGG, WAV;
  - video: **Ogg Theora** (`.ogv`, or a file with another extension — including
    `.mp4` — whose content is an Ogg/Theora container);
  - fonts: TTF, OTF, WOFF, WOFF2.
- HTML/embed assets are accepted with a warning; the Godot host has no webview.

The add-on does **not** transcode media. Unsupported media is reported during
import and blocked by both profiles.

The add-on is pure GDScript: there is no GDExtension and no native library to
build or ship.

## 2. Install the add-on

### From the Asset Library

1. Open the **AssetLib** tab in the Godot editor.
2. Search for **TilBuci Player** and install it.

### Manual installation

Copy the `addons/tilbuci` folder into your project root, keeping the exact path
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
**TilBuci Player**. The **Project** menu gains:

- **TilBuci: import movie (.zip)...**
- **TilBuci: list imported movies**
- **TilBuci: validate imported movies**

If the entries do not appear, check the **Output** panel for script errors and
confirm that `plugin.cfg` is at `res://addons/tilbuci/plugin.cfg` (not one folder
deeper). Restart the editor after moving the folder.

### Project settings

The add-on reads three settings lazily:

| Setting | Default | Purpose |
|---|---|---|
| `tilbuci/profile` | `godot-core` | Compatibility profile used by the editor import. |
| `tilbuci/log_level` | `info` | `debug`, `info`, `warning`, `error` or `none`. |
| `tilbuci/texture_cache_mb` | `512` | Texture cache budget; `0` disables eviction. |

Add them to `project.godot`:

```ini
[tilbuci]

profile="godot-core"
log_level="info"
texture_cache_mb=512
```

The same values can be set in **Project > Project Settings** after the section
exists in `project.godot`. `TilBuciLog.set_min_severity()` and
`TilBuciMediaLoader.set_texture_budget()` override them at runtime.

## 3. Choose the compatibility profile

The editor import uses the profile named by `tilbuci/profile`. The profile is read
on every import; an unknown name falls back to `godot-core`.

| Profile | Unsupported actions | Unsupported media | Editor import |
|---|---|---|---|
| `godot-core` (default) | errors — the movie is refused | errors — the movie is refused | strict |
| `godot-extended` | warnings — the actions are skipped at runtime | errors — the movie is refused | allowed after the warning confirmation |

`godot-extended` has empty blocked lists. Actions the Godot host cannot run
(server-side state, login, ServerCall, social sharing, web/PWA/embed, QR, CSS and
similar) become **warnings** in the report. When one of them is executed, the
runtime logs it, emits `action_failed("blocked")`, runs the action's `error` event
if present, and continues — the action is not executed.

To use it, set:

```ini
[tilbuci]

profile="godot-extended"
```

and import the movie again. If you edit `project.godot` while the editor is open,
reopen the project so the setting is reloaded.

Media policy is independent of the profile: a real MP4/WebM video still blocks the
import in both profiles, because Godot cannot decode it. `.mp4` files that are
actually Ogg Theora are accepted by the content probe.

## 4. Import a movie

1. Use **Project > TilBuci: import movie (.zip)...** and pick the ZIP.
2. Read the report:
   - **runs**: the movie is compatible and was imported;
   - **runs_with_warnings**: the movie was imported but some actions or media were
     reported; confirm to keep it or cancel to remove it;
   - **blocked**: the movie needs something the profile refuses; it is removed.
3. Note the **movie id** shown in the report. It is the `id` declared in
   `movie.json`.
4. Use **TilBuci: list imported movies** to see ids and folders, and
   **TilBuci: validate imported movies** to re-run the profile check.

The ZIP may have `movie.json` at its root or inside a single top-level folder; the
importer finds the movie root. The ZIP is extracted under the project's
`user://tilbuci/movies/<digest>/` folder, together with a `tilbuci_import.json`
manifest. Importing the same ZIP again reuses the same folder. The ZIP is not
copied into `res://` and is not needed after the import.

`user://` is **per project name**. Renaming or moving the project makes previously
imported movies invisible; import the ZIP again in the new project.

Large reports: the dialog shows the first 16 lines and the full list is printed to
the **Output** panel, so a movie with hundreds of occurrences cannot grow the
dialog past the screen.

### Importing from code

`TilBuciMovieImporter` only extracts the ZIP; it does **not** run the profile
validation:

```gdscript
var report := TilBuciMovieImporter.import_zip("/absolute/path/my_movie.zip")
if not report.ok:
	push_error("import failed: " + report.error)
else:
	print("imported movie: ", report.movie_id)
```

`TilBuciImportFlow.run()` is the same path used by the editor menu (import +
profile validation + optional removal):

```gdscript
var result := TilBuciImportFlow.run(
		"/absolute/path/my_movie.zip", "godot-extended", true, false)
# result.ok, result.status, result.profile, result.lines, result.removed
```

The `accept_warnings` argument decides whether `runs_with_warnings` is accepted;
`remove_rejected` decides whether a blocked import is deleted from the repository.

## 5. Add a TilBuciSurface to a scene

A `TilBuciSurface` is a `Control` that plays one movie. It keeps an internal
viewport at the movie logical resolution and letterboxes it inside its rectangle.

> **The scene root must be a `Control`, and both the root and the surface must fill
> the window.**
> - The **2D Scene** template creates a `Node2D` root. A `Control` child of a
>   `Node2D` has no parent rectangle, so anchors do not work and the surface stays
>   at 0×0 (only the window clear colour is visible).
> - A bare `Control` starts at 40×40. If only the surface is set to Full Rect, it
>   fills those 40×40 and the movie appears in a small square.

### Option A: through the editor

1. Create the scene with a `Control` root: **Scene > New Scene > User Interface**
   (the root already comes in Full Rect) or **Other Node** and pick `Control`.
   Name it `Main`.
2. **Make the root fill the window.** With `Main` selected, open the **Inspector**,
   set **Control > Layout > Layout Mode** to **Anchors** if it is in **Position**,
   then set **Anchors Preset** to **Full Rect** (the same preset is in the 2D
   toolbar's **Layout** menu). Alternatively, set **Layout > Transform > Size** to
   the window size, for example 1280×720.
3. Select the root and add a child with **Add Child Node**, searching for
   `TilBuciSurface` (the add-on registers it as a global class).
   - Alternatively, add a plain `Control` and attach
     `res://addons/tilbuci/runtime/tb_surface.gd` to it.
4. **Make the surface fill the root.** With the surface selected, set **Layout
   Mode** to **Anchors** (a new `Control` starts in Position, where the anchors
   presets are not offered) and **Anchors Preset** to **Full Rect**.
5. In the **Inspector**, set `autoload_movie_id` to the imported id.
   `autoload_movie_zip` is an alternative: it takes a ZIP path, imports it at
   runtime and plays it. When both are filled, `autoload_movie_id` wins.
6. Press **F5** (Run Project) or **F6** (Run Current Scene). The movie starts as
   soon as the surface enters the scene tree.

A `Node2D` root can still be used if the surface gets an explicit size: select it,
open **Layout > Transform** and set **Size** (for example 1920×1080). Anchors will
not work in that setup.

### Option B: from code

```gdscript
extends Control

@export var movie_id: String = "my_movie"

var surface: TilBuciSurface


func _ready() -> void:
	surface = TilBuciSurface.new()
	surface.name = "Surface"
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	surface.draw_movie_background = true
	surface.click_through = false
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
snippet sizes only the surface inside it. Always add the surface to the scene tree
before loading it: the action engine creates timers and interface nodes on the
surface, and some movie actions (`acstart`) require a node inside the tree.

### Useful exported properties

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
| `target_speed` | `2.0` | multiplier for target movement while a key is held |

## 6. Start and control playback

There are three ways to start a movie:

1. **Inspector**: set `autoload_movie_id` (or `autoload_movie_zip`) and run.
2. **By id**: `surface.load_movie_id("my_movie")`.
3. **From a ZIP**: `surface.load_zip("/absolute/path/my_movie.zip")`. This imports
   the ZIP into `user://tilbuci/movies` and plays it immediately. It uses the
   importer only and **does not run the profile validation**; the editor menu is
   the validated path.

A successful load emits `movie_loaded`; failures emit `load_failed` with a stable
reason (`movie_not_found:<id>`, `start_scene_missing:<id>`, `import_failed:...`).
The loading calls also return `true`/`false`.

### Signals

| Signal | When |
|---|---|
| `movie_loaded(movie_id)` | the movie was parsed and started |
| `scene_changed(scene_id)` | a scene was applied |
| `keyframe_changed(index)` | a keyframe was applied |
| `instance_activated(name)` | an instance was clicked/triggered |
| `hover_changed(name, hovered)` | pointer entered/left an interactive instance |
| `background_changed(id)` | background shown/hidden |
| `interface_changed(id, visible)` | interface shown/hidden |
| `interface_activated(action)` | interface element clicked |
| `load_failed(reason)` | loading failed; `reason` is a stable code |
| `action_failed(action, reason)` | an action was blocked, unknown or a host call failed |
| `external_called(name, args)` | every `system.calljs` while host calls are allowed |

### Playback control

```gdscript
surface.pause()
surface.play()
surface.goto_scene("scene_id")
surface.load_keyframe(2)
surface.next_keyframe()
surface.previous_keyframe()
```

`instance_node(name)`, `instance_names()`, `logical_size()`, `display_rect()` and
`logical_position(point)` expose the current state and coordinate conversion.

### Variables and movie scripts

```gdscript
surface.tilbuci_setstring("player", "Godot")
surface.tilbuci_setint("score", 10)
surface.tilbuci_setbool("seen", true)
var score := surface.tilbuci_getint("score")
var info := surface.tilbuci_getinfo()   # movie id/name, scene id/name, keyframe

surface.run({"ac": "scene.load", "param": ["intro"]})
surface.run('{"ac": "string.set", "param": ["name", "Godot"]}')
surface.run([{"ac": "instance.setvisible", "param": ["logo", "false"]}])
```

Named actions declared in `movie.json` run through
`surface.engine.run_named_action(name)`.

### Host callbacks

```gdscript
surface.register_host_call("saveScore", func(value: int) -> void:
	print("score: ", value))
```

Every `system.calljs` emits `external_called(name, args)` while host calls are
allowed, even without a registered callback. An unknown name, an invalid callable
or `allow_host_calls = false` produces `action_failed` with a specific reason.

### Several movies

Each surface plays one movie. You can have several surfaces in a scene, or switch
movies on the same surface with `load_movie_id`. Only one surface receives
keyboard/joypad input at a time; a new surface takes focus automatically and
`surface.set_focus()` switches back.

## 7. Transparent background and click-through

Two properties change how the surface relates to the host scene. Both can be set in
the Inspector or at runtime, and both apply immediately.

**`draw_movie_background`** (default `true`) draws a full-rect backdrop with the
movie screen colour (`movie.screen.bgcolor`). Set it to `false` to keep the surface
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
  interface elements with an action, and the topmost instance whose definition has
  an action. Transparent pixels are not evaluated, so an interactive instance
  always holds the click over its whole rectangle.
- While a modal panel is open (instance zoom, menu, inventory, battle or decision
  flow), the surface temporarily returns to normal routing so the panel buttons
  work, then returns to pass-through when the panel closes.
- Keyboard and joypad input are unaffected; only the mouse is routed this way.
- Hosts that manage the pointer themselves can ask
  `surface.pointer_hits_movie(point)` or `stage_pointer_hits_movie(stage_point)`.

```gdscript
surface.draw_movie_background = false  # host background shows through
surface.click_through = true           # empty areas reach controls behind
```

## 8. Playing a movie in 3D

`TilBuciSurface3D` wraps a surface into a `SubViewport` rendered on a `QuadMesh`, so
the movie can be placed, rotated and scaled as a 3D object:

- `movie_id` or `zip_path` select the movie;
- `auto_import_from_exemplos` (default `true`) falls back to a sibling
  `../exemplos/<movie_id>.zip` when the repository has no movie; it is a
  development convenience, so disable it for released games;
- `quad_size` (default 1.92 × 1.08 m, a 16:9 frame) follows the movie aspect when
  `auto_size_from_movie` is on;
- `render_size` is the viewport resolution (default 1920×1080);
- `input_mode` is `area3d`, `raycast` or `none`; pointer positions are mapped from
  the 3D hit point to viewport coordinates (`invert_y` flips the vertical axis);
- `update_mode` is `always`, `when_visible` or `once`;
- `transparent_background` clears the viewport without the movie background;
- keyboard and joypad events are forwarded to the wrapped surface.

See `howitworks.md`, section 14, for the full property list.

## 9. Shipping a movie with an export

Imported movies live in `user://tilbuci/movies`, outside the project. To ship a
movie with an exported game:

1. Add the movie ZIP to the project (for example under `res://movies/`) and make
   sure the export preset includes it. ZIP files are non-resource files, so add
   `movies/*.zip` to the preset's **Filters to export non-resource files/folders**
   (or keep the default `all_resources` plus that include filter).
2. Set `autoload_movie_zip` on the surface to the `res://movies/my_movie.zip` path.
   The first run imports it into `user://` and plays it.
3. Alternatively, import the ZIP at runtime with `surface.load_zip(path)` or with
   `TilBuciMovieImporter.import_zip(path)` before `load_movie_id`.

`user://` must be writable on the target platform. The add-on itself is pure
GDScript and needs no native library in the export.

## 10. Troubleshooting

| Symptom | Likely cause and fix |
|---|---|
| `movie_not_found:<id>` | The movie is not imported in **this** project. `user://` is per project name; import the ZIP again after renaming/moving the project. |
| Import says `profile_blocked` | The movie uses actions the current profile refuses, or unsupported media. With `tilbuci/profile="godot-extended"`, unsupported actions become warnings and the import is allowed after confirmation; media errors still block. |
| “runs with warnings” dialog | The movie works, but some actions/media were reported. Accept to keep it or cancel to discard the import. |
| Report dialog is short | The dialog is capped at 16 lines; the full report is in the **Output** panel. |
| Gray window / **Anchors Preset** missing | The scene root is a `Node2D`, or the surface is in **Position** layout mode. Use a `Control` root and set the surface **Layout Mode** to **Anchors**, or give it an explicit **Size**. |
| Movie in a small square | The scene root (`Main`) is not Full Rect, so the surface fills only the root. Select the root and set **Anchors Preset** to **Full Rect** (or its **Size** to the window size). |
| Black screen, no errors | The surface has no size. Set it to Full Rect under a `Control` root, or give it an explicit size; check `draw_movie_background`. |
| Video error “export it as Ogg Theora” | The video is a real MP4/WebM. Re-export it as Ogg Theora (`.ogv`, or a Theora container with any extension — the content probe decides). |
| Audio or picture refused | Use MP3/OGG/WAV for audio and PNG/JPG/WebP/SVG for pictures. |
| Text uses the wrong font | The four built-in families ship with the add-on; movie-specific fonts must be inside the ZIP under `media/font/` in TTF/OTF/WOFF/WOFF2. |
| Keyboard/joypad does nothing | Only the focused surface receives input; call `set_focus()`. Make sure the surface is inside the scene tree. |
| Keyframes never advance | The scene may be static (`staticsc`) or paused; call `play()`. |
| Nothing appears after enabling the plugin | `plugin.cfg` must be at `res://addons/tilbuci/plugin.cfg`; check the Output panel and restart the editor. |
| An action does nothing at runtime | It is unsupported by the host. The runtime emits `action_failed` and continues; under `godot-core` the editor import would have refused the movie. |
| Movie missing in the exported game | The ZIP is not in the export, or `user://` is not writable. Include the ZIP as a non-resource file and use `autoload_movie_zip`, or import at runtime. |

## 11. Checklist

- [ ] `addons/tilbuci/plugin.cfg` exists and the plugin is enabled.
- [ ] `tilbuci/profile` is set (`godot-core` or `godot-extended`).
- [ ] The ZIP was imported and the report was accepted.
- [ ] The movie id is set on `autoload_movie_id` or passed to `load_movie_id`.
- [ ] The scene root is a `Control` and is **Full Rect** (a bare `Control` is 40×40).
- [ ] The surface layout mode is **Anchors** and it is **Full Rect** (or it has an explicit size).
- [ ] The surface is inside the scene tree before loading.
- [ ] Optional settings (`log_level`, `texture_cache_mb`) are defined.
- [ ] The project runs on Godot 4.4 or newer.
- [ ] For exports, the movie ZIP is included or imported at runtime and `user://` is writable.

## Version and license

TilBuci Player 0.1.0. Licensed under the Mozilla Public License 2.0; every source
file starts with the MPL-2.0 notice. See `LICENSE` in the distribution repository.
