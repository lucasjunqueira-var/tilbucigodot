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
```

- `profile`: `godot-core` (strict) or `godot-extended` (unsupported actions
  become import warnings and are skipped at runtime). Unsupported media blocks
  import in both profiles.
- `log_level`: `debug`, `info`, `warning`, `error` or `none`.
- `texture_cache_mb`: texture cache budget; `0` disables eviction.

## Import a movie

1. Run **Project > TilBuci: import movie (.zip)...** and pick the ZIP.
2. Read the report:
   - `runs`: imported.
   - `runs_with_warnings`: confirm to import, cancel to remove it.
   - `blocked`: refused and removed.
3. Note the movie `id` (declared in `movie.json`) for the surface.

The ZIP is extracted to `user://tilbuci/movies/<digest>/`. `user://` is per
project name, so import again after renaming or moving the project. The report
shows 16 lines; the full report goes to **Output**. Use **list imported movies**
and **validate imported movies** to inspect the repository or re-run the check.

```gdscript
var result := TilBuciImportFlow.run(zip_path, "godot-extended", true, true)
# result.ok, result.status, result.movie_id, result.lines

var report := TilBuciMovieImporter.import_zip(zip_path)  # extract only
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
| `autoload_movie_zip` | empty | imports and plays this ZIP on ready |
| `orientation_mode` | `auto` | `auto`, `horizontal` or `vertical` |
| `draw_movie_background` | `true` | `false` keeps the surface transparent |
| `show_profile_notices` | `true` | shows notices for refused media/actions |
| `accept_gamepad` | `true` | maps joypad buttons/sticks to movie inputs |
| `target_speed` | `2.0` | target movement speed multiplier |
| `click_through` | `false` | empty areas pass clicks to controls behind |
| `allow_host_calls` | `true` | allows `system.calljs` host callbacks |

## Playback and host API

Start with `load_movie_id(id)`, `load_zip(path)` (imports and plays immediately,
without profile validation) or `load_movie(movie)`. A successful load emits
`movie_loaded`; failures emit `load_failed` with a stable reason. Loading methods
also return `true`/`false`.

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

1. Put the movie ZIP in the project (e.g. `res://movies/my_movie.zip`)
   and include it under **Filters to export non-resource files/folders**.
2. Set `autoload_movie_zip` to that `res://` path, or call `load_zip()` /
   `TilBuciMovieImporter.import_zip()` at runtime.
3. Make sure `user://` is writable on the target platform.

## Troubleshooting

| Symptom | Fix |
|---|---|
| `movie_not_found:<id>` | Import the ZIP in this project (`user://` is per project name). |
| Gray window or surface at 40x40 | Use a `Control` root and set both root and surface to **Full Rect** (or give the surface an explicit size). |
| Black screen | The surface has no size, or `draw_movie_background` is `false` with nothing behind it. |
| `profile_blocked` | Use `godot-extended` for unsupported actions, or fix unsupported media. |
| Video refused | Re-export as Ogg Theora (`.ogv` preferred). |
| Plugin menu missing | `plugin.cfg` must be at `res://addons/tilbuci/plugin.cfg`; restart the editor. |
| Keyboard/joypad ignored | Call `set_focus()`; only one surface receives input. |
| Action does nothing | Unsupported by the host; listen to `action_failed`. |
| Movie missing in export | Include the ZIP as a non-resource file and ensure `user://` is writable. |

TilBuci Player 0.1.0 - Mozilla Public License 2.0.
