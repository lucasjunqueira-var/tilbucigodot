# How the TilBuci Godot add-on works

This document describes the internal architecture of the TilBuci Player add-on for
Godot 4.4 and newer: how a movie ZIP becomes a running interactive surface, which
subsystems exist, how the action engine executes movie scripts, and which limitations
come from the compatibility profile. It is meant for integrators who need to embed
the player in a Godot project and for developers extending the add-on.

The add-on is distributed as the `addons/tilbuci` folder. Copy it into a Godot
project, enable `TilBuci Player` in **Project > Project Settings > Plugins**, and the
`TilBuci: import movie (.zip)...` item appears in the **Project** tool menu. A
step-by-step setup guide (install, import, surface and playback) is available in
`howtouse.md`.

**Godot version:** the add-on supports **Godot 4.4 or newer** (GDScript only, no C#
required) and is validated on **4.4.stable** and **4.7.2**. The floor comes from
`static var` (Godot 4.1) and `Callable.get_argument_count()` (Godot 4.2), so 4.4 is
the first version declared and tested as supported. `plugin.cfg` carries no version
guard; the host project's `config/features` is what makes Godot warn when a project
was saved by a newer engine.

## 1. Folder layout

```text
addons/tilbuci/
  plugin.cfg                  editor plug-in entry point (INI)
  plugin.gd                   @tool script: import/list/validate menu items
  core/                       logging, easing and small utilities
  fonts/                      four OTF families embedded for text instances
  import/                     ZIP importer and compatibility/media validators
  instances/                  on-screen instance node, payload factory, displays
  media/                      runtime media loader and font resolution
  model/                      movie, scene, collection, layout, contraptions, ...
  runtime/                    TilBuciSurface, 3D wrapper, target and overlays
  script/                     action engine, action groups, profile and catalog
  script/action_catalog.json  generated catalog of every TilBuci action
  script/profile.json         compatibility profiles and media policy
  shaders/                    accessibility filter shader
```

Everything the player needs at runtime lives under this folder, including the fonts:
exported games never depend on fonts installed in the operating system.

## 2. High-level flow

```text
EDITOR (plugin.gd)                         RUNTIME (host scene)
---------------------------------          ------------------------------------------
Import menu -> ImportFlow.run             TilBuciSurface (Control)
  MovieImporter.import_zip (ZIPReader)      |- backdrop ColorRect (movie bgcolor)
  MovieValidator.validate (actions)         |- SubViewportContainer (letterbox)
  MediaValidator.validate (formats)         |    |- SubViewport (logical size)
  repository manifest (tilbuci_import.json) |         |- stage (clips)
                                            |              |- world (zoom/pan)
                                            |                   |- instances
                                            |- overlays: background/cover/interface/
                                            |  menu/messages/inventory/battle/dflow/
                                            |  zoom
                                            |- target crosshair
                                            |- notices
                                            `- accessibility filter
```

Import happens once, in the editor; playback only reads the extracted folder. The
runtime never transcodes or rewrites media.

## 3. Project settings

| Setting | Default | Purpose |
|---|---|---|
| `tilbuci/profile` | `godot-core` | Profile used by import validation. `godot-extended` unlocks optional actions. |
| `tilbuci/log_level` | `info` | `debug`, `info`, `warning`, `error` or `none`. |
| `tilbuci/texture_cache_mb` | `512` | Texture cache budget in MB. `0` disables LRU eviction. |

All three are read lazily on first use, so they can be changed before the first
surface is created. `TilBuciLog.set_min_severity()` and
`TilBuciMediaLoader.set_texture_budget()` override them at runtime.

## 4. Import pipeline

### 4.1 `TilBuciMovieImporter`

`addons/tilbuci/import/movie_importer.gd` is format neutral: it extracts files and
locates the movie root (the folder holding `movie.json`).

1. Opens the ZIP with `ZIPReader`.
2. Computes the SHA-256 of the file and uses the first 16 hex characters as the
   destination folder name, so importing the same ZIP twice is idempotent.
3. Extracts every entry under `user://tilbuci/movies/<digest16>/`, skipping entries
   whose path would escape the destination (`safe_relative_path`).
4. Finds the root and writes `tilbuci_import.json` with `digest`, `files`,
   `imported_at`, `movie_dir`, `movie_id` and `source_zip`.
5. `list_imported()` reads those manifests; `remove_imported()` deletes the folder
   and the manifest.

`TilBuciSurface.load_zip()` calls the same importer, registers the fresh folder in
the repository and then loads it, so a host can play a ZIP without touching the
editor.

### 4.2 Validation

`TilBuciImportFlow.run()` chains importer and validators and returns
`ok`, `stage`, `status`, `profile`, `movie_id`, `movie_dir`, `report`, `lines`,
`removed` and `error`.

- Status `runs`: the movie can be imported.
- Status `runs_with_warnings`: the editor asks for confirmation; a host may call
  `run(..., accept_warnings = true)`.
- Status `blocked`: the import is removed from the repository unless the caller
  passes `remove_rejected = false`.

`TilBuciMovieValidator` walks every action list in the movie (`acstart`, `scstart`,
`ackeyframes`, instance actions, `contraptions.json`, `narrative.json`, named
actions) and classifies each action name against the profile. `TilBuciMediaValidator`
checks the media tree and reports accepted, refused and suspicious files. Both
produce severity `error`, `warning` or `info` entries plus human-readable lines.

### 4.3 Repository

`TilBuciMovieRepository` scans `user://tilbuci/movies` on first use, indexes
`movie_id -> movie_dir`, and caches parsed `TilBuciMovie` objects in memory.
`find_dir()` resolves an id, `open()` parses and caches, `register()` adds imports
made at runtime.

## 5. Movie data model

```text
movie.json            metadata, screen, timing, fonts, inputs, named actions
contraptions.json     backgrounds, covers, interfaces, menus, messages, targets,
                      dflow, inventory ("inv"), battle ("bs"), music, sounds
narrative.json        items, cards, characters, dialogues, inventory state
strings.json          $string groups
scene/<ID>.json       keyframes, navigation, acstart/ackeyframes/loop/staticsc
collection/<ID>.json  assets (pictures, videos, sounds, text, shapes, ...)
media/...             pictures, audio, video, fonts, HTML
```

Model classes mirror these files one to one:

- `TilBuciMovie` (movie.json) exposes `time` (keyframe duration), `origin`,
  `animation` (default easing), `screen`, `inputs`, `actions` (named actions),
  `fonts`, `scstart` and `acstart`, and lazy `scene()`/`collection()` caches.
- `TilBuciScene` parses keyframes into an array of dictionaries, plus
  `navigation`, `dflow`, `loop` and `static_scene` (`staticsc`).
- `TilBuciCollection` and `TilBuciAsset` describe media collections; asset file
  entries use the `@1`..`@5` variants, and the player always uses `@1`.
- `TilBuciInstanceDef` + `TilBuciLayout` hold the per-orientation layout
  (x/y/width/height/alpha/rotation/order/color/text properties).
- `TilBuciScreen` computes the logical size from `big`/`small`/`type`
  (`landscape`, `portrait` or `both`).
- `TilBuciVersionAdapter` normalises movie.json across format versions. Version 25
  is the documented baseline, 27 is the maximum supported; older movies only get
  missing fields filled, newer ones are reported as warnings. Fields that may be
  empty arrays (`inputs`, `plugins`, `actions`) are coerced to the internal shape.

## 6. The player surface

`TilBuciSurface` (`addons/tilbuci/runtime/tb_surface.gd`) is a `Control` that plays
exactly one movie. Internally it builds:

- a `ColorRect` backdrop painted with `movie.screen.bgcolor` (optional);
- a `SubViewportContainer` that scales a `SubViewport` kept at the movie logical
  resolution;
- a `stage` control (clips content) and a `world` control that receives the
  scene-level zoom and pan;
- instance nodes (`TilBuciInstanceNode`) inside `world`;
- one overlay per contraption family and the accessibility filter.

Because the SubViewport keeps the logical resolution, instance coordinates map 1:1
to the movie data and the container only scales the result, producing the letterbox:

```text
factor      = min(surface.width / logical.width, surface.height / logical.height)
container   = logical * factor, centred inside the surface
```

`display_rect()` returns that fitted rectangle and `logical_position()` converts a
surface point back to movie coordinates, undoing both letterbox and scene pan/zoom.

### 6.1 Orientation

`orientation_mode` is `auto`, `horizontal` or `vertical`. In `auto`, landscape-only
movies stay horizontal, portrait-only movies stay vertical, and `both` movies follow
the surface aspect ratio (`height > width` means vertical). When the orientation
changes, layout is re-applied from the movie's per-orientation block without
rebuilding payloads or restarting media.

### 6.2 Layers

Instances and overlays live in fixed z-index bands, wide enough for the per-instance
`order` value (clamped below 500):

| Band | Value | Content |
|---|---|---|
| background | 0 | background contraption |
| content | 500 | scene instances |
| cover | 1000 | splash/loading covers |
| messages | 1500 | message contraption |
| menu | 2000 | menu contraption |
| interface | 2500 | interface contraptions |
| decision flow | 2600 | dflow buttons |
| inventory | 2700 | inventory panel |
| battle | 2800 | card battle panel |
| zoom | 2900 | `instance.zoom` curtain |
| target | 3000 | keyboard/gamepad crosshair |
| notices | 3500 | profile notices |
| accessibility | 4000 | filter shader overlay |

Godot selects mouse targets by tree order, so the surface mirrors the visual order in
the tree whenever an instance order changes.

## 7. Loading and playback lifecycle

```text
load_movie_id(id) -> repository.open(id) -> load_movie(movie)
load_movie                                        (tb_surface.gd)
  clear()                                          free instances, timers, audio
  animation_mode = movie.animation
  contraptions.json / narrative.json loaded
  goto_scene(movie.start_scene)
    movie.scstart
    build keyframe 0
    scene.acstart
  movie.acstart
  keyframe timer starts (movie.time)
```

- `goto_scene` stops the keyframe timer, hides decision flow, menu and instance zoom
  (the Haxe player removes contraptions on every scene load), rebuilds keyframe 0
  and runs `scstart` then `acstart`. A scene change from a previous scene animates;
  the very first load is instant.
- `load_keyframe(index)` applies the keyframe layout, emits `keyframe_changed`,
  resumes playback and restarts the timer.
- On timeout, the player runs `ackeyframes[current]`, then advances to the next
  keyframe, clamps to `scene.loop` at the end, and for `staticsc` scenes reloads the
  same keyframe. Actions executed inside those events may change scene/keyframe; the
  new load owns the timer, so the timeout handler bails out.
- Reentrancy (`_moving`) is guarded: a scene/keyframe change requested while another
  is being applied is ignored and logged.

The keyframe `Timer` is created once per surface and reused, avoiding allocation
churn at one keyframe every `movie.time` (0.5-1 s in typical movies).

### 7.1 Instances

`_build_keyframe()` reuses nodes by name:

- new names create a `TilBuciInstanceNode`, resolve collection/asset, wire
  `media_resolver` (honours `replace.setfile`) and `text_parser` (honours `$vars`
  and `replace.setstring`), and add the node to `world`;
- existing names receive the new definition and animate to the new layout;
- names absent from the keyframe animate out and leave `_instances`.

`TilBuciInstanceNode` keeps the payload (TextureRect, VideoStreamPlayer,
AudioStreamPlayer, RichTextLabel, shape/spritemap display, ...), applies
`instance.set*` fixed properties with precedence over the keyframe layout until
`instance.clear*`/`clearall`, runs collection playback (`asset.time` plus
`asset.action` with a one-second timer), handles clicks, hover, drag and
`instance.zoom`, and tweens with the movie easing (`movie.animation` or
`animation.method`).

## 8. Input model

Movie input events (`keyup`, `keydown`, `keyleft`, `keyright`, `keyspace`,
`keyenter`, `swiperight`, ...) are mapped by `movie.json` to values. The surface
dispatches an event as follows:

1. If the target is visible, arrows and the trigger button move/activate the target.
2. Otherwise the value is resolved as a built-in command (`up`, `down`, `left`,
   `right`, `nin`, `nout`, `nextkf`, `prevkf`, `firstkf`, `lastkf`, `target`,
   `nothing`) or as the name of a movie action.
3. `_HADINTERACTION` becomes true after the first dispatch.

Keyboard, joypad buttons and analog sticks are handled by the surface; gamepad
buttons/sticks are translated to the same keyboard events, with a dead zone of `0.5`
and edge detection for axes. `accept_gamepad = false` disables that translation.
Only one surface per tree receives input at a time: `set_focus()` switches, and a new
surface takes focus automatically.

`click_through = true` makes non-interactive areas release the mouse to Godot
controls behind the surface; `pointer_hits_movie()` and `stage_pointer_hits_movie()`
expose the decision for hosts that arbitrate the pointer themselves.

## 9. Action engine

`TilBuciScriptEngine` (`addons/tilbuci/script/tb_script_engine.gd`) executes TilBuci
action lists.

### 9.1 Parsing

`TilBuciActionList.parse()` accepts an already parsed `Array`/`Dictionary` or a JSON
string containing an object (single action) or an array (list, nested arrays
allowed). Parsed strings are memoised in a 512-entry cache with hit/miss counters,
because movie data repeats the same action blocks across keyframes.

`run(value)` accepts text, object or list. Each entry must be a dictionary with an
`ac` field; `param` is the positional argument array, and actions may carry `events`
(handlers receive the whole action dictionary as second argument and run the
relevant event through `run_event`).

### 9.2 Handlers

Ten group scripts register handlers at engine creation:

```text
script/actions/tb_actions_variables.gd     value variables and if.* conditionals
script/actions/tb_actions_scene.gd         scene load/navigate/zoom/move/shake
script/actions/tb_actions_instance.gd      instance.* (layout, media, text, zoom)
script/actions/tb_actions_array.gd         array.*
script/actions/tb_actions_replace.gd       replace.*
script/actions/tb_actions_accessibility.gd accessibility.*
script/actions/tb_actions_contraptions.gd  contraption.* (background/cover/interface/
                                           menu), music and sound
script/actions/tb_actions_narrative.gd     inventory, battle and dialogue actions
script/actions/tb_actions_data.gd          data.*, snippets, system.calljs, timers
script/actions/tb_actions_target.gd        target.*
```

Each handler returns a boolean. `false` stops the current list (used by conditional
actions and failed gates); missing or refused actions do not stop the movie.

### 9.3 Unknown, blocked and no-op actions

```text
handler exists           -> run it
blocked by profile       -> warning + action_failed("blocked") + run "error" event
no effect on a Godot host-> info, keep running
unknown action           -> error + action_failed("not_implemented") + "error" event
```

Blocked names (web/PWA/embed/QR, sharing, analytics, e-learning, showtime, remote
`data.*`, `call.*`, CSS, overlay, browser conditionals) and harmless no-ops
(`system.quit`, kiosk, install, `analytics.event`) are declared in the engine and
mirrored by `profile.json`, which the validator uses. Unknown actions are reported
instead of failing silently.

### 9.4 Timers

`timer.set` creates a Godot `Timer` on the surface. TilBuci semantics are preserved:
`stp` is the number of ticks, the last tick also runs the `end` event, and `stp <= 1`
means fire once. Timers are named, replaceable and cleared with `clear`/`clearall`
or when another movie is loaded.

### 9.5 Variables, strings and replacements

The engine keeps `TilBuciVariables` (bool/int/float/string plus arrays with a
cursor), `TilBuciSnippetStore` (runtime snippet groups loaded by `snippets.load`),
`TilBuciLocalStore` (per-movie persistence) and three text stores: the current
`strings.json` group, `string.loadfile` values and `replace.setstring`/`setfile`
substitutions. `${...}`-style references are resolved by the text parser:
`$name` (string), `#name` (number), `?name` (bool), plus `_CONTENT*` and
`_HADINTERACTION` aliases.

### 9.6 Host callbacks

`system.calljs` is the bridge to the host:

- `surface.register_host_call(name, callable)` registers a callback;
- every `calljs` emits `external_called(name, args)`, even without a callback;
- the callback receives the arguments, extra arguments are dropped and missing ones
  use the callable defaults, mirroring JavaScript;
- `allow_host_calls = false`, an unknown name or an invalid callable produce
  `action_failed` with a specific reason.

### 9.7 Action catalog

`script/action_catalog.json` is a read-only catalogue generated from the Haxe
sources: 395 actions in 34 groups, with parameter signatures, events and profile
flags (`engine_only`, `assist_only`, `blocked`, ...). `TilBuciActionCatalog` exposes
`actions()`, `groups()`, `count()` and `summary()`; the engine includes the summary
in its startup log line.

## 10. Compatibility profiles and media policy

`script/profile.json` is the single source of truth for what runs:

```text
profiles.godot-core      blocked_actions, blocked_prefixes, noop_actions,
                         extended_actions, ignored_actions
profiles.godot-extended  empty blocked lists; the platform-specific actions are
                         in ignored_actions/ignored_prefixes (warnings)
media                    accepted formats per kind
reasons / prefix_reasons human-readable explanation per action or prefix
```

`TilBuciProfile` loads it once and exposes `is_blocked()`, `is_extended()`,
`is_noop()`, `is_ignored()`, `reason()` and `media_formats()`. `godot-core` also
blocks everything listed as extended, so a movie validated for the extended profile
is reported when the project uses the core one.

`godot-extended` has empty blocked lists: actions the host cannot run are reported
as warnings (and the runtime skips them), so the movie can be imported after the
confirmation dialog. Unsupported media formats still block both profiles.

### 10.1 Media policy (no transcoding)

| Kind | Accepted | Refused / special |
|---|---|---|
| picture | png, jpg, jpeg, webp, svg | gif, bmp, tiff, ico (refused) |
| audio | mp3, ogg, wav | other extensions refused |
| video | ogv (Ogg Theora) | other codecs refused; a `.mp4` that actually contains Ogg Theora is accepted |
| font | ttf, otf, woff, woff2 | otherwise refused |
| html / embed | — | no webview in the Godot host: ignored with a warning |

The video check reads the first bytes of the file: an Ogg page whose first packet is
a Theora identification header is accepted regardless of the extension. There is no
transcoding; the author must export compatible media.

### 10.2 Profile notices

Refused media and blocked actions are reported through `TilBuciLog` and, when
`show_profile_notices` is on, through a non-blocking notice list (at most five
entries, with deduplication keys). Notices never stop the movie; they explain what
was dropped.

## 11. Media loading

`TilBuciMediaLoader` builds resources directly from files in `user://` (media lives
outside `res://`), bypassing the Godot import pipeline:

- textures: `Image.load_from_file()` + `ImageTexture`;
- audio: `AudioStreamMP3`, `AudioStreamOggVorbis` or `AudioStreamWAV` from a buffer;
- fonts: `FontFile.load_dynamic_font()`;
- video: `VideoStreamTheora` pointing at the file.

Every kind has a cache keyed by path. Textures are additionally accounted in bytes
and kept under a budget:

```text
tilbuci/texture_cache_mb (default 512, 0 = unlimited)
TilBuciMediaLoader.set_texture_budget(bytes) -> evicted entries
TilBuciMediaLoader.trim_texture_cache(keep)  -> LRU eviction count
TilBuciMediaLoader.cache_stats()             -> hits, misses, sizes, bytes
TilBuciMediaLoader.clear_cache()
```

Evicting a cache entry does not destroy a texture still used by a payload: Godot
keeps referenced resources alive, and the cache simply stops holding it.

`TilBuciFonts` resolves the font family stored in each text layout. Four families are
embedded (`fonts/*.otf`); movie.json `fonts` entries override them or add new ones.
A missing movie font falls back to the embedded family of the same name and logs a
warning; unknown names fall back to Godot's default font.

## 12. Contraptions and narrative

| Contraption | Implementation | Notes |
|---|---|---|
| background | `TilBuciBackgroundContraption` | full-screen image behind instances |
| cover | `TilBuciCoverContraption` | splash/loading image above content; can absorb clicks |
| interface | `TilBuciInterfaceContraption` | pictures, spritemap and text; elements run movie actions |
| menu | `TilBuciMenuOverlay` | Haxe gap maths; stores the 1-based option in an int variable and runs the select actions |
| messages | reserved layer | the z band exists, but no `contraption.message` handler is registered in this version |
| inventory | `TilBuciInventoryOverlay` | 3 rows x 4 boxes, key row plus two consumable rows |
| battle | `TilBuciBattleOverlay` | up to 5 attributes and 5 visible cards; runs win/loose events |
| decision flow | `TilBuciDflowOverlay` | buttons drawn at the last keyframe, above interfaces |
| instance zoom | `TilBuciZoomOverlay` | 50% black curtain, media fitted with a 10 px margin |
| target | `TilBuciTarget` | crosshair in screen space; custom graphics from `targets` |
| accessibility | `TilBuciAccessibilityDisplay` | full-viewport shader overlay |
| notices | `TilBuciNoticeOverlay` | profile notices, never blocks input |

`TilBuciContraptions` indexes `contraptions.json` groups by id; groups not yet typed
are kept raw so new files never break parsing. `TilBuciNarrative` holds the item and
card catalogue plus the live inventory (at most 4 key items and 8 consumables), shared
by the `inventory.*` actions and the inventory panel.

Dialogue actions keep a folder/group state, apply speaker and text to instances and
reapply the active dialogue only on the scene/keyframe where it was started, so a
keyframe reload does not leak dialogue into another scene.

## 13. Public API quick reference

### 13.1 Signals

| Signal | When |
|---|---|
| `movie_loaded(movie_id)` | `load_movie` finished parsing and started the movie |
| `scene_changed(scene_id)` | `goto_scene` applied a scene |
| `keyframe_changed(index)` | a keyframe was applied |
| `instance_activated(name)` | an instance was clicked/triggered |
| `hover_changed(name, hovered)` | pointer entered/left an interactive instance |
| `background_changed(id)` | background shown/hidden |
| `interface_changed(id, visible)` | interface shown/hidden |
| `interface_activated(action)` | interface element clicked |
| `load_failed(reason)` | loading failed; `reason` is a stable code |
| `action_failed(action, reason)` | an action was blocked, unknown or a host call failed |
| `external_called(name, args)` | every `system.calljs`, even without a callback |

### 13.2 Loading and state

```gdscript
var surface := TilBuciSurface.new()
surface.size = Vector2(1280, 720)
add_child(surface)

surface.load_movie_id("my_movie")            # already imported
surface.load_zip("/abs/path/my_movie.zip")   # imports and plays
surface.load_movie(parsed_movie)             # TilBuciMovie instance
```

Other useful calls: `goto_scene(id)`, `load_keyframe(index)`, `next_keyframe()`,
`previous_keyframe()`, `play()`, `pause()`, `run(script_value)`,
`instance_node(name)`, `instance_names()`, `logical_size()`, `display_rect()`,
`logical_position(point)`, `orientation()`. Named actions declared in movie.json run
through `surface.engine.run_named_action(name)`.

`run()` accepts the JSON text used by TilBuci, an action dictionary or an action
array, so hosts can trigger movie logic directly:

```gdscript
surface.run('{"ac": "string.set", "param": ["name", "Godot"]}')
surface.run({"ac": "scene.load", "param": ["intro"]})
surface.run([{"ac": "instance.setvisible", "param": ["logo", "false"]}])
```

### 13.3 Variables and host calls

```gdscript
surface.tilbuci_setstring("player", "Godot")
surface.tilbuci_setint("score", 10)
surface.tilbuci_setbool("seen", true)
var score := surface.tilbuci_getint("score")
var info := surface.tilbuci_getinfo()   # movie id/name, scene id/name, keyframe

surface.register_host_call("saveScore", func(value: int) -> void:
	print("score: ", value))
```

### 13.4 Contraptions and target

`show_background(id)`, `hide_background()`, `show_cover(id)`, `hide_cover()`,
`show_interface(id, x, y)`, `hide_interface(id)`, `hide_all_interfaces()`,
`set_interface_text()`, `set_interface_frame()`, `play_interface_animation()`,
`show_menu(id, labels, variable, select_actions, placement, px, py)`, `hide_menu()`,
`show_inventory(events)`, `hide_inventory()`, `show_battle(...)`, `hide_battle()`,
`show_target()`, `hide_target()`, `toggle_target()`, `move_target(direction)`,
`trigger_target()`, `set_target_graphic(id)`, `clear_target_graphic()`,
`instance_zoom(name)`, `close_zoom()`.

Music and sound helpers: `music_play(id)`, `music_pause()`, `music_stop()`,
`music_volume(0..100)`, `sound_play(id)`, `sound_pause()`, `sound_stop()`,
`sound_volume(0..100)`.

### 13.5 Exported properties

| Property | Default | Effect |
|---|---|---|
| `autoload_movie_id` / `autoload_movie_zip` | empty | load on `_ready` |
| `orientation_mode` | `auto` | `auto`, `horizontal`, `vertical` |
| `show_profile_notices` | `true` | on-screen notices for refused media/actions |
| `accept_gamepad` | `true` | translate joypad buttons/sticks to movie inputs |
| `target_speed` | `2.0` | multiplier for target movement while a key is held |
| `allow_host_calls` | `true` | allow `system.calljs` to reach host callbacks |
| `draw_movie_background` | `true` | paint `movie.screen.bgcolor`; `false` keeps the surface transparent |
| `click_through` | `false` | let non-interactive areas fall through to controls behind |

## 14. 3D surfaces

`TilBuciSurface3D` wraps a surface inside a `SubViewport` rendered on a `QuadMesh`:

- `quad_size` (default 1.92 x 1.08 m, a 16:9 frame) is adjusted to the movie aspect
  when `auto_size_from_movie` is on;
- `render_size` is the viewport resolution (default 1920 x 1080);
- `input_mode` is `area3d` (Area3D input events), `raycast` (manual ray test) or
  `none`; pointer positions are mapped from the 3D hit point to viewport coordinates
  (`invert_y` flips the vertical axis);
- `update_mode` is `always`, `when_visible` or `once`;
- `transparent_background` clears the viewport without the movie background;
- keyboard and joypad events are forwarded to the wrapped surface;
- `auto_import_from_exemplos` (default `true`) tries `../exemplos/<movie_id>.zip`
  when the repository has no movie yet; disable it in production builds.

## 15. Persistence

| Path | Content |
|---|---|
| `user://tilbuci/movies/<digest16>/` | extracted movie plus `tilbuci_import.json` |
| `user://tilbuci/data/<movie_id>/*.json` | `data.*local`, `runtime.savedata/loaddata` and states |

Local values keep the web player format (`{"n": name, "t": "S|I|F|B", "v": value}`),
so snippets written for the HTML5 player stay compatible. State files add the scene
id and keyframe index, and the runtime variables are stored as `tilbuci-vars`.

## 16. Logging and diagnostics

`TilBuciLog` is the single entry point. Every entry carries `time`, `severity`,
`source`, `message` and a data dictionary, is printed with a `[TilBuci]` tag, kept in
a 2000-entry ring buffer and forwarded to listeners:

```gdscript
TilBuciLog.add_listener(func(entry: Dictionary) -> void: print(entry))
TilBuciLog.entries()
TilBuciLog.entries_by_severity(TilBuciLog.Severity.WARNING)
TilBuciLog.last_entry()
TilBuciLog.clear()
```

Errors use `push_error` and warnings use `push_warning`, so they also appear in the
editor's debugger. `action_failed` and `load_failed` turn the important cases into
signals for the host.

## 17. Cost model and limits

- Supported engine: Godot 4.4 or newer; validated on 4.4.stable and 4.7.2.
- Each surface owns a SubViewport, so playing N movies costs N render targets.
- Media is decoded on the main thread; the caches avoid decoding the same file twice.
- The texture cache is bounded (default 512 MB) with LRU eviction; a scene with very
  large pictures may reload textures after eviction.
- The action list cache holds 512 parsed strings; movies with more distinct action
  blocks simply fall back to parsing.
- z-index bands reserve 500 units per layer; instance `order` values are clamped below
  that, keeping the total inside Godot's -4096..4096 range.
- Timing nodes are reused while nodes are reused: one keyframe timer per surface and
  one collection timer per instance, instead of a new timer per keyframe.
- Profile limits: no web/PWA/embed/QR, no remote data, no sharing/e-learning/showtime,
  no CSS or page overlays, no video transcoding; analytics is a reported no-op.
- The colorblind accessibility filters are simplified matrices (documented fidelity
  level B); grayscale and contrast are close to the reference player.

## 18. Failure codes

`load_failed` and import reports use stable codes that are safe to match:

| Code | Meaning |
|---|---|
| `zip_not_found`, `zip_open_failed:N`, `zip_empty` | the ZIP could not be read |
| `movie_json_missing`, `movie_json_invalid` | malformed movie folder |
| `movie_not_found:<id>` | id not registered in the repository |
| `start_scene_missing:<id>` | `movie.json` start scene is absent |
| `scene_not_found:<id>` | `scene.load`/`goto_scene` target is absent |
| `keyframe_out_of_range:N` | keyframe index outside the scene |
| `no_movie`, `movie_null` | operation before a movie was loaded |
| `profile_runs_with_warnings`, `profile_blocked` | import status from `ImportFlow` |

## 19. Where to look

| Concern | File |
|---|---|
| Editor plug-in, import menu | `plugin.gd` |
| Import pipeline | `import/import_flow.gd`, `import/movie_importer.gd` |
| Profile and media validation | `import/movie_validator.gd`, `import/media_validator.gd` |
| Movie/scene/collection models | `model/tb_movie.gd`, `model/tb_scene.gd`, `model/tb_collection.gd` |
| Surface, layers, input, timeline | `runtime/tb_surface.gd` |
| Action execution | `script/tb_script_engine.gd`, `script/actions/*.gd` |
| Profile data | `script/profile.json`, `script/tb_profile.gd` |
| Action catalogue | `script/action_catalog.json`, `script/tb_action_catalog.gd` |
| Media and fonts | `media/tb_media_loader.gd`, `media/tb_fonts.gd` |
| Contraption panels | `runtime/tb_*_overlay.gd`, `runtime/tb_*_contraption.gd` |
| 3D wrapper | `runtime/tb_surface_3d.gd` |
| Logging | `core/tb_log.gd` |
