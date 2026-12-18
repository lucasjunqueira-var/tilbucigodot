# How the TilBuci Godot add-on works

`addons/tilbuci` is a GDScript-only add-on for Godot 4.4+. It has two entry
points: the editor plug-in (`plugin.gd`) imports and validates movie ZIP files,
and `TilBuciSurface` plays an imported movie inside a Godot scene.

## Folder layout

```text
addons/tilbuci/
  plugin.cfg / plugin.gd       editor plug-in and tool menu
  core/                        logging, easing and small utilities
  fonts/                       embedded OTF families
  import/                      ZIP importer, import flow and validators
  instances/                   instance node, payload factory and displays
  media/                       media loader and font resolver
  model/                       movie data model and repository
  runtime/                     surface, 3D wrapper, target and overlays
  script/                      action engine, groups, profile and catalog
  script/actions/              action handler groups
  shaders/                     accessibility filter shader
```

The folder is self-contained: exports use the embedded fonts, the action data
and the profile JSON from this directory.

## 1. Import and validation

`plugin.gd` adds three **Project** tool-menu items: import a ZIP, list imported
movies and validate imported movies. The active compatibility profile comes
from `ProjectSettings` `tilbuci/profile` (`godot-core` by default). Blocked
movies are rejected; movies with warnings require confirmation. Dialog output is
capped to avoid oversized windows while the full report goes to the Output log.

`import/import_flow.gd` chains:

1. `movie_importer.gd` — opens the ZIP with `ZIPReader`, writes files to
   `user://tilbuci/movies/<digest16>/`, blocks path escapes and writes
   `tilbuci_import.json` (`digest`, `files`, `imported_at`, `movie_dir`,
   `movie_id`, `source_zip`). The first 16 hex chars of the ZIP SHA-256 make
   repeated imports idempotent.
2. `movie_validator.gd` — walks every action list in the movie and checks each
   action against the profile (blocked, extended, warning or allowed).
3. `media_validator.gd` — scans media folders and classifies files (accepted,
   refused, ignored or unknown).

`ImportFlow` returns `ok`, `stage`, `status` (`runs`, `runs_with_warnings` or
`blocked`), `profile`, `movie_id`, `movie_dir`, `report`, `lines`, `removed` and
`error`. `TilBuciMovieRepository` indexes `user://tilbuci/movies` by movie id,
caches parsed movies and registers imports made at runtime.

### Profiles and media policy

`script/profile.json` is the source of truth; `TilBuciProfile` exposes it to
the importer and validators.

| Profile | Behavior |
|---|---|
| `godot-core` | Refuses blocked actions and prefixes; `extended_actions` is empty. |
| `godot-extended` | Moves unsupported/blocked actions and prefixes to ignored lists: import warning, runtime skip. |

Media rules (`media` in `profile.json`):

| Kind | Accepted |
|---|---|
| picture | png, jpg, jpeg, webp, svg |
| audio | mp3, ogg, wav |
| video | ogv (Ogg Theora) |
| font | ttf, otf, woff, woff2 |

Video lookup order in the loader and validator:

1. `.ogv` plays as-is.
2. Any other extension looks for a sibling `.ogv` with the same stem.
3. Without a companion, the file is accepted when its content is an Ogg Theora
   container (`OggS` header + `theora` packet), regardless of extension.
4. Otherwise the video is refused.

There is no transcoding. HTML/embed content is ignored with a warning. Refused
media and blocked actions are logged and, when `show_profile_notices` is true,
shown in a non-blocking notice overlay.

## 2. Movie model

`model/` mirrors the movie files:

- `TilBuciMovie` (`movie.json`): metadata, screen, timing, origin, animation,
  inputs, named actions, fonts, `scstart`/`acstart`, lazy scenes/collections.
- `TilBuciScene`: keyframes, navigation, decision flow, `loop` and `staticsc`.
- `TilBuciCollection`, `TilBuciAsset`, `TilBuciInstanceDef`, `TilBuciLayout`:
  media entries, layout per orientation and per-instance properties.
- `TilBuciScreen`: logical size from `big`/`small`/`type` (`landscape`,
  `portrait`, `both`).
- `TilBuciContraptions`: `contraptions.json` groups returned as raw
  contraption entries and indexed by id.
- `TilBuciNarrative`: `narrative.json` items, cards, characters, dialogues and
  live inventory.
- `TilBuciActionList`: parses JSON action text with a small cache.
- `TilBuciVersionAdapter`: normalizes older formats; documented baseline is
  version 25, current maximum is 27, newer files only warn.

## 3. Surface runtime

`TilBuciSurface` (`runtime/tb_surface.gd`) is a `Control` that plays one movie.
It owns a `SubViewport` kept at the movie logical size plus a
`SubViewportContainer` scaled to fit, which produces the letterbox:

```text
factor    = min(surface.width / logical.width, surface.height / logical.height)
container = logical * factor, centered in the surface
```

`display_rect()` returns that fitted rectangle; `logical_position(point)` maps a
surface point back to movie coordinates, undoing letterbox and scene pan/zoom.

### Layers

| Band | z-index | Content |
|---|---|---|
| background | 0 | background contraption |
| content | 500 | scene instances (instance order adds 0..499) |
| cover | 1000 | splash/loading cover |
| messages | 1500 | message contraption |
| menu | 2000 | menu contraption |
| interface | 2500 | interface contraptions |
| dflow | 2600 | decision-flow buttons |
| inventory | 2700 | inventory panel |
| battle | 2800 | card battle panel |
| zoom | 2900 | `instance.zoom` overlay |
| input | 2950 | native inputs, forms, inline controls (below target) |
| target | 3000 | keyboard/gamepad crosshair |
| notices | 3500 | profile notices |
| accessibility | 4000 | filter shader overlay |

### Lifecycle and orientation

`load_movie_id()` or `load_zip()` opens a movie; `load_movie()` clears timers,
instances, audio, contraptions and history, builds the repository models and
loads the start scene. `goto_scene()` stops the keyframe timer, hides panels
(menu, message, form, dflow, zoom), applies keyframe 0 and runs `scstart`, then
`acstart`. A new keyframe returns the movie to playing state.

A single reused `Timer` advances keyframes: on timeout it runs
`ackeyframes[current]`, then advances or loops at `scene.loop`; `staticsc`
scenes reload the same keyframe. `movie.time` is the keyframe duration (`time`
in seconds; `system.setkftime` accepts milliseconds >= 250).

`orientation_mode` is `auto`, `horizontal` or `vertical`. In `auto`, `both`
movies follow the surface aspect ratio. Changing orientation re-applies each
instance layout for the new orientation without rebuilding payloads.

### Instances

`_build_keyframe()` reuses nodes by name: new names create a
`TilBuciInstanceNode`, existing names animate to the new layout, and removed
names animate out. Each instance holds a payload built by
`TilBuciInstanceFactory` from its asset and resolves its media path and text
through the engine (honouring `replace.setfile`, `$variables` and
`replace.setstring`).

`TilBuciInstanceNode` applies keyframe layouts, `instance.set*` fixed overrides,
collection timers/actions, clicks, hover, drag, zoom, text layers, audio/video
playback and layout tweens. `TilBuciSpritemapDisplay` and `TilBuciShapeDisplay`
render those asset types natively.

## 4. Input and target

`movie.json.inputs` maps movie input names (`keyup`, `keydown`, `keyleft`,
`keyright`, `keyspace`, `keyenter`, swipe names, ...) to command values or named
movie actions. The surface handles keyboard, mouse, gamepad d-pad/buttons and
analog sticks; sticks fire on edge crossings with a `0.5` dead zone. Only one
live surface receives keyboard/joypad focus at a time (`set_focus()`).

`TilBuciTarget` is a screen-space crosshair on the target layer. Movement uses
arrows/d-pad/sticks (step = smallest screen dimension / 64, scaled by
`target_speed`); the trigger button activates what is under it:

1. a dragged instance is released;
2. form fields/buttons and inline inputs (focus or button press);
3. an open message option;
4. an open menu option;
5. interface elements;
6. scene instances.

Panels map to the `_menu_` target graphic and interfaces to `_interface_`.
`click_through = true` releases empty areas to Godot controls behind the
surface; `pointer_hits_movie()` exposes the decision. Touchscreen events are
ignored by the surface because the host owns touch input.

## 5. Action engine

`TilBuciScriptEngine` (`script/tb_script_engine.gd`) executes TilBuci action
lists. `run(value)` accepts JSON text, a single action dictionary or an array;
each action has `ac`, `param` and optional event blocks (`then`, `else`,
`select`, `tick`, `end`, `success`, `error`, `ok`, `cancel`, ...). Handlers
return a boolean: `false` stops the current list. Refused/unknown actions are
reported but do not stop the movie.

```text
handler exists    -> run it
blocked profile   -> warning + action_failed("blocked") + "error" event
no-op action      -> info, keep running
unknown action    -> error + action_failed("not_implemented") + "error" event
```

`TilBuciActionCatalog` loads `script/action_catalog.json`: 395 actions grouped
in 34 groups with parameter signatures, events and flags; the engine logs its
summary at startup. Handler groups live in `script/actions/`:

| File | Main groups/actions |
|---|---|
| `tb_actions_variables.gd` | bool, int, float, string values and `if.*` conditionals |
| `tb_actions_scene.gd` | `movie.load`, `scene.*`, `timer.*`, `snippets.*`, `run` |
| `tb_actions_instance.gd` | `instance.*` |
| `tb_actions_array.gd` | `array.*` and JSON/string file helpers |
| `tb_actions_input.gd` | `input.*` native dialogs and inline fields |
| `tb_actions_replace.gd` | `replace.*`, `if.replace*` |
| `tb_actions_accessibility.gd` | `accessibility.*` |
| `tb_actions_contraptions.gd` | `contraption.*`, music and sound |
| `tb_actions_narrative.gd` | `inventory.*`, `battle.*`, `dialogue.*` |
| `tb_actions_data.gd` | `data.*`, `runtime.*`, `system.*` |
| `tb_actions_target.gd` | `target.*` |
| `tb_actions_debug.gd` | `trace` |

The engine keeps `TilBuciVariables` (typed variables plus arrays with cursor),
`TilBuciSnippetStore` (runtime snippet groups) and `TilBuciLocalStore`
(per-movie persistence). Text resolution supports `$name` (string), `#name`
(number), `?name` (boolean), `_CONTENT*`, `_HADINTERACTION`, string groups,
loaded string files and `replace.setstring`/`replace.setfile`. Replacement keys
are kept literal and clear/if actions check substituted then literal names.

`timer.set` creates a Godot `Timer` on the surface: `stp` is the number of ticks
and the last tick runs `end`; `timer.clear(name)` removes a timer (false for an
unknown name) and `timer.clearall` removes all of them. Timers are also cleared
on movie load/clear.

`system.calljs` is the host bridge: `surface.register_host_call(name, callable)`
registers a callback, every call emits `external_called(name, args)`, extra
arguments are dropped and `allow_host_calls = false` blocks delivery.

## 6. Media and fonts

`TilBuciMediaLoader` loads files directly from `user://` (outside `res://`):

- textures via `Image.load_from_file()` + `ImageTexture`;
- audio via `AudioStreamMP3`, `AudioStreamOggVorbis` or `AudioStreamWAV`;
- fonts via `FontFile.load_dynamic_font()`;
- video via `VideoStreamTheora`;
- pictures from `media/picture` via the shared `resolve_picture_path()` /
  `load_movie_picture()` helpers, which apply the movie path resolver.

All kinds are cached by path; textures have a byte-accounted LRU budget
(`tilbuci/texture_cache_mb`, default 512 MB, 0 disables eviction).
`cache_stats()`, `set_texture_budget()` and `clear_cache()` expose diagnostics
and control. `TilBuciFonts` resolves movie fonts, falling back to the four
embedded families for known names or Godot's default font.

## 7. Contraptions and overlays

| Element | Runtime class | Behavior |
|---|---|---|
| background | `TilBuciBackgroundContraption` | full-screen image behind content |
| cover | `TilBuciCoverContraption` | full-screen image above content; `click` blocks input |
| interface | `TilBuciInterfaceContraption` | background, pictures, spritemap, text and `playback` element |
| playback | inside interface | play/pause graphics + progress; instance or scene playback |
| message | `TilBuciMessageOverlay` | 50% curtain; centered panel, text and up to 3 buttons |
| menu | `TilBuciMenuOverlay` | option stack; stores 1-based choice and runs `select` |
| inputs/forms | `TilBuciInputOverlay` | native dialogs, inline fields and native form controls |
| inventory | `TilBuciInventoryOverlay` | key items and consumables panels |
| battle | `TilBuciBattleOverlay` | attributes, cards and win/loose events |
| dflow | `TilBuciDflowOverlay` | flow buttons on the last keyframe |
| zoom | `TilBuciZoomOverlay` | `instance.zoom` curtain and fitted media |
| target | `TilBuciTarget` | crosshair and navigation |
| notices | `TilBuciNoticeOverlay` | profile notices |
| accessibility | `TilBuciAccessibilityDisplay` | viewport shader overlay |

`TilBuciMessageOverlay` draws the panel using the message background native
size, places text at `gap`, stacks up to three buttons bottom-up and reacts to
mouse clicks or the target. Selection stores the zero-based index in the
configured int variable and runs `select`; `contraption.messagehide` or a scene
change hides it. `contraption.interfacepbinstance` links an interface playback
element to an instance's play/pause and media time; `contraption.interfacepbscene`
links it to scene playback.

`TilBuciInputOverlay` uses native Godot controls and reads simple colors from
`movie.json.theme` (`rootFillColor`, header/text/footer colors). Forms and
inputs sit below the target, so the target can focus fields and press OK/Cancel.

## 8. Host API and 3D wrapper

`TilBuciSurface` signals: `movie_loaded`, `scene_changed`, `keyframe_changed`,
`instance_activated`, `hover_changed`, `background_changed`,
`interface_changed`, `interface_activated`, `load_failed`, `action_failed` and
`external_called`.

Main methods: `load_movie_id`, `load_zip`, `load_movie`, `goto_scene`,
`load_keyframe`, `next_keyframe`, `previous_keyframe`, `play`, `pause`, `run`,
`instance_node`, `logical_size`, `display_rect`, `logical_position`,
`orientation`, `show_background`, `hide_background`, `show_cover`, `hide_cover`,
`show_interface`, `hide_interface`, `show_message`, `hide_message`, `show_menu`,
`hide_menu`, `show_form`, `hide_form`, `show_inventory`, `hide_inventory`,
`show_battle`, `hide_battle`, target methods, `tilbuci_set*/get*` variable
bridge, `tilbuci_getinfo()` and `register_host_call()`.

Exported properties: `autoload_movie_zip`, `autoload_movie_id`,
`orientation_mode`, `show_profile_notices`, `accept_gamepad`, `target_speed`,
`allow_host_calls`, `draw_movie_background` and `click_through`.

`TilBuciSurface3D` renders a surface into a `QuadMesh` with `quad_size`,
`render_size`, `auto_size_from_movie`, `transparent_background`, `invert_y`,
`update_mode` (`always`, `when_visible`, `once`) and `input_mode` (`area3d`,
`raycast`, `none`).

## 9. Persistence and logging

| Path | Content |
|---|---|
| `user://tilbuci/movies/<digest16>/` | extracted movie and `tilbuci_import.json` |
| `user://tilbuci/data/<movie_id>/*.json` | local data, saved states and quick states |

Local JSON keeps the web player value format (`n`, `t`, `v`); state files store
variables, scene id and keyframe.

`TilBuciLog` is the single logger. Entries carry time, severity, source, message
and data, print with a `[TilBuci]` tag, stay in a 2000-entry ring buffer and go
to listeners (`add_listener`, `entries`, `entries_by_severity`, `last_entry`,
`clear`). Errors use `push_error` and warnings use `push_warning`.

Stable `load_failed`/import codes include `zip_not_found`, `zip_open_failed:N`,
`zip_empty`, `movie_json_missing`, `movie_json_invalid`, `movie_not_found:<id>`,
`start_scene_missing:<id>`, `scene_not_found:<id>`, `keyframe_out_of_range:N`,
`no_movie`, `movie_null` and the import statuses `profile_runs_with_warnings`
and `profile_blocked`.
