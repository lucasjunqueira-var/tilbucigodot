# TilBuci Player - How to use

Plays TilBuci movie ZIPs in Godot 4.4+. For internals, see `howitworks.md`.

## Install

1. Copy `addons/tilbuci` to the project root (`res://addons/tilbuci`), or install
   **TilBuci Player** from AssetLib.
2. Enable **TilBuci Player** in **Project > Project Settings > Plugins**.
3. Use the new **Project** menu items:
   - **TilBuci: import movie (.zip)...**
   - **TilBuci: list imported movies**
   - **TilBuci: validate imported movies**

The add-on is pure GDScript (no GDExtension). Media must be: pictures
PNG/JPG/JPEG/WebP/SVG; audio MP3/OGG/WAV; video Ogg Theora (`.ogv`, or a Theora
file with any extension); fonts TTF/OTF/WOFF/WOFF2. There is no transcoding.

## Project settings

```ini
[tilbuci]

profile="godot-core"
log_level="info"
texture_cache_mb=512
movies_dir="res://tilbuci/movies"
```

- `profile`: `godot-core` (strict) or `godot-extended` (unsupported actions
  become import warnings and are skipped at runtime). Unsupported media blocks
  import in both profiles.
- `log_level`: `debug`, `info`, `warning`, `error` or `none`.
- `texture_cache_mb`: texture cache budget; `0` disables eviction.
- `movies_dir`: project folder that stores imported movies (default
  `res://tilbuci/movies`).

## Import a movie

1. Run **Project > TilBuci: import movie (.zip)...** and pick the ZIP.
2. Read the report:
   - `runs`: imported.
   - `runs_with_warnings`: confirm to import, cancel to remove it.
   - `blocked`: refused and removed.
3. Note the movie `id` (declared in `movie.json`) for the surface.

Imported movies are project assets stored under `res://tilbuci/movies/<movie_id>/`
inside the project (or `tilbuci/movies_dir`). Copying the project folder copies
the movies. Importing a ZIP whose movie id is already imported reuses the
existing files without rewriting them (`reused` in the report); run
**import movie** again to reimport and replace the movie. The report shows 16
lines; the full report goes to **Output**. Use **list imported movies** and
**validate imported movies** to inspect the movies or re-run the check.

```gdscript
var result := TilBuciImportFlow.run(zip_path, "godot-extended", true, true)
# result.ok, result.status, result.movie_id, result.reused, result.lines
# pass true as the 5th argument to reimport an existing movie

var report := TilBuciMovieImporter.import_zip(zip_path)  # extract/reuse only
```

## Add a surface

1. Create a scene with a **Control** root (not the 2D Scene template), then set
   the root to **Full Rect**.
2. Add a child **TilBuciSurface** and set it to **Full Rect**.
3. Set `autoload_movie_id` to the movie id (or `autoload_movie_zip` to a ZIP
   path; the id wins when both are set).
4. Run the project.

A `Node2D` root or a root left at its default 40x40 size breaks anchors and
leaves the movie hidden or tiny.

```gdscript
extends Control


func _ready() -> void:
	var surface := TilBuciSurface.new()
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(surface)
	surface.load_movie_id("my_movie")
```

| Property | Default | Effect |
|---|---|---|
| `autoload_movie_id` | empty | loads this imported movie on ready |
| `autoload_movie_zip` | empty | imports (when writable) and plays this ZIP on ready |
| `orientation_mode` | `auto` | `auto`, `horizontal` or `vertical` |
| `draw_movie_background` | `true` | `false` keeps the surface transparent |
| `show_profile_notices` | `true` | shows notices for refused media/actions |
| `accept_gamepad` | `true` | maps joypad buttons/sticks to movie inputs |
| `target_speed` | `2.0` | smooth target speed multiplier (diagonals keep the same total speed) |
| `input_capture_mode` | `normal` | keyboard/gamepad routing: `normal`, `capture` or `capture_pass` |
| `click_through` | `false` | empty areas pass clicks to controls behind |
| `allow_host_calls` | `true` | allows `system.calljs` host callbacks |

`movie.json.highlight` (a colour such as `"0xFF9900"`) draws a glow around
instances that have a click action while the mouse hovers them or the target
passes over them. Leave it empty to disable the glow.

An instance `alttext` (scene keyframe) shows a popup when the mouse or the
target hovers it. The popup uses `movie.json.theme` `headerFillColor` for the
background and `headerFontSize` / `headerTextColor` for the text; a dark tooltip
style is used when those entries are absent.

Paragraph text that overflows its instance box is clipped without a scrollbar;
use the `instance.scroll*` actions to scroll the content.

When the movie shows the target, arrows/d-pad/left stick move it (taps glide one
step, holding continues after 0.35 s and diagonals keep the same total speed).
Space/gamepad A activates whatever is under the target: a dragged instance, form
field/button, message option, menu option, interface element or scene instance.
The mouse and the target both feed `hover_changed`, the `highlight` glow and the
`alttext` popup; target hover takes priority when both rest on different
instances.

## Keyboard and gamepad capture

`input_capture_mode` controls keyboard/gamepad priority for the focused surface:

| Value | Effect |
|---|---|
| `normal` | Godot's default event routing (default). |
| `capture` | Handles keyboard/gamepad first in `_input` and consumes them, so GUI, shortcuts and `_unhandled_input` in the rest of the scene do not receive them. |
| `capture_pass` | Handles them first but lets the event continue to the rest of the scene. |

Dialogs, inline inputs and forms inside the movie keep receiving keys. Capture
runs at `_input`, so nodes that handle `_input` before the surface in tree order
can still see the event; nodes that poll `Input.is_action_pressed()` directly
are unaffected.

```gdscript
surface.input_capture_mode = TilBuciSurface.INPUT_CAPTURE_BLOCK
```

## Playback and host API

Start with `load_movie_id(id)`, `load_zip(path)` (imports the ZIP into the project
when writable without profile validation and reuses an existing import; an
exported game can only reuse a movie already imported in the editor) or
`load_movie(movie)`. A successful load emits `movie_loaded`; failures emit
`load_failed` with a stable reason. Loading methods also return `true`/`false`.

Signals: `movie_loaded(id)`, `scene_changed(id)`, `keyframe_changed(index)`,
`instance_activated(name)`, `hover_changed(name, hovered)`,
`background_changed(id)`, `interface_changed(id, visible)`,
`interface_activated(action)`, `load_failed(reason)`,
`action_failed(action, reason)` and `external_called(name, args)`.

```gdscript
surface.pause()
surface.play()
surface.goto_scene("scene_id")
surface.load_keyframe(2)
surface.next_keyframe()
surface.previous_keyframe()

surface.tilbuci_setstring("player", "Godot")
surface.tilbuci_setint("score", 10)
surface.tilbuci_setbool("seen", true)
var score := surface.tilbuci_getint("score")
var info := surface.tilbuci_getinfo()  # movie, scene and keyframe info

surface.run({"ac": "scene.load", "param": ["intro"]})
surface.run('{"ac": "string.set", "param": ["name", "Godot"]}')
surface.run([{"ac": "instance.setvisible", "param": ["logo", "false"]}])

surface.register_host_call("saveScore", func(value: int) -> void:
	print("score: ", value)
)
```

`instance_node(name)`, `instance_names()`, `logical_size()`, `display_rect()`
and `logical_position(point)` expose the current state and coordinates.

Each surface plays one movie. With several surfaces, the newest gets keyboard
and joypad focus; call `surface.set_focus()` to switch.

## Transparent background and click-through

```gdscript
surface.draw_movie_background = false  # host background shows through
surface.click_through = true           # empty areas reach controls behind
```

With `draw_movie_background = false`, only the movie screen colour backdrop is
removed; the host must draw something behind the surface. With
`click_through = true`, only interactive movie content captures the mouse and
open panels restore normal routing; `pointer_hits_movie(point)` and
`stage_pointer_hits_movie(stage_point)` expose the decision.

## 3D surface

Add a **TilBuciSurface3D** (`Node3D`) and set `movie_id` or `zip_path`.

| Property | Default | Effect |
|---|---|---|
| `movie_id`, `zip_path` | empty | movie to play; `zip_path` wins |
| `quad_size` | `1.92 x 1.08` | quad size in metres |
| `render_size` | `1920 x 1080` | viewport resolution |
| `auto_size_from_movie` | `true` | adjust quad height to the movie aspect |
| `transparent_background` | `false` | transparent viewport |
| `invert_y` | `true` | flip vertical pointer mapping |
| `update_mode` | `always` | `always`, `when_visible` or `once` |
| `input_mode` | `area3d` | `area3d`, `raycast` or `none` |

It forwards keyboard and joypad input and exposes `load_movie_id`, `load_zip`,
`run`, `register_host_call`, `tilbuci_*` and `push_pointer_at(hit_global, pressed)`.

## Export

1. Import the movie in the editor. Its files live under `res://tilbuci/movies/`
   and are part of the project.
2. Set `autoload_movie_id` (recommended) or call `load_movie_id()`.
   `autoload_movie_zip` / `load_zip()` can reuse a movie already imported into
   the project, but cannot extract a new one from the read-only `res://` in an
   exported game.
3. `user://` is only used for local data/saves and must be writable on the
   target platform.

No manual export filter is needed: the add-on export plug-in packs raw videos
(`.ogv` and Theora `.mp4`) automatically; JSON, pictures, audio and fonts use
Godot's resources.

## Troubleshooting

| Symptom | Fix |
|---|---|
| `movie_not_found:<id>` | Import the ZIP in this project; imported movies live under `res://tilbuci/movies`. |
| `root_read_only` | Import the movie in the editor before exporting; exported `res://` is read-only. |
| Gray window or surface at 40x40 | Use a `Control` root and set both root and surface to **Full Rect** (or give the surface an explicit size). |
| Black screen | The surface has no size, or `draw_movie_background` is `false` with nothing behind it. |
| `profile_blocked` | Use `godot-extended` for unsupported actions, or fix unsupported media. |
| Video refused | Re-export as Ogg Theora (`.ogv` preferred). |
| Plugin menu missing | `plugin.cfg` must be at `res://addons/tilbuci/plugin.cfg`; restart the editor. |
| Keyboard/joypad ignored | Call `set_focus()`; only one surface receives input. |
| Action does nothing | Unsupported by the host; listen to `action_failed`. |
| Movie missing in export | Import it before exporting; the addon export plug-in packs raw videos automatically. |

TilBuci Player 0.1.0 - Mozilla Public License 2.0.
