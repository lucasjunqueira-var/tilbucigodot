# Using TilBuci to add an interface to your game

In addition to being used for directly exporting TilBuci movies to the Godot engine, `TilBuciSurface` can also be used to add UI elements to your games built on this platform. In this tutorial, we will explore this feature by adding a small interface to the well-known **"Isometric Game"** example, which can be downloaded at [https://store.godotengine.org/asset/godot-foundation/isometric-game-demo/](https://store.godotengine.org/asset/godot-foundation/isometric-game-demo/).

To download the example files listed below, visit [ https://tilbuci.com.br/site/tilbuci-godot-examples/](https://tilbuci.com.br/site/tilbuci-godot-examples/).

After unzipping the project files, copy the TilBuci addon into the project folder.

<img width="1377" height="461" alt="copyaddon" src="https://github.com/user-attachments/assets/b446561c-6a96-4ed1-8d78-d26567cefbf7" />

Now, open the game in Godot (we are using version **4.7** in this tutorial). In the **Project** menu, go to **Project Settings**. In the window that opens, select the **Plugins** tab and enable **"TilBuci Player"**.

<img width="1207" height="745" alt="enableplayer" src="https://github.com/user-attachments/assets/5d687a46-2b4a-4e0f-9916-e3871691853f" />

The next step is to return to the **Project** menu and go to **Tools > TilBuci: import movie (.zip)**. The file selection window will appear. For this tutorial, we will only import a single movie called `presentation.zip`. In your own projects, you can use as many movies as you want, splitting your UI production into multiple stages if necessary. The `presentation` movie only handles click-based interactions, but TilBuci can manage keyboard and gamepad interactions as well.

<img width="1152" height="697" alt="presentation" src="https://github.com/user-attachments/assets/0bee6dd5-e3ef-40ef-8846-ea6ba48f4fdc" />

Notice that the contents of the imported movie have been extracted inside your project. If you ever need to update an already imported movie, simply import the new version again.

In our game scene, right-click the root node, select **Add Child Node**, and add a **`CanvasLayer`**, which we will rename to `InterfaceLayer`. To ensure it stays above all other elements, set its **Layer** value in the Inspector to `10`.

<img width="552" height="535" alt="addnode" src="https://github.com/user-attachments/assets/09632648-d084-477b-b00a-fb717dec223c" />

<img width="922" height="757" alt="canvaslayer" src="https://github.com/user-attachments/assets/51d8bc01-6a3a-4f67-8332-6c54c123bb8c" />

Now, add a child node to `InterfaceLayer` of type **`TilBuciSurface`**. With this `TilBuciSurface` selected, go to the Inspector, open the **Layout** options, and select **Full Rect**.

<img width="911" height="757" alt="tilbucisurfacenode" src="https://github.com/user-attachments/assets/cb0ef9d4-f151-4b6c-880c-f0fb89ce4b55" />

Here, let's quickly check the actions in the `presentation` movie to pass through a feature we need. While editing the movie in TilBuci, under the movie startup actions, create an action of type **"call a custom javascript method"** (this action will be renamed to **"call a custom method on host"** in the next version of TilBuci). The action we will execute will be named `blockkeyboard`, with no parameters, to block interaction with the game as soon as the movie starts playing. Next, in the `menu` scene—where the menu icon appears large—set the click event on it to execute the `allowkeyboard` function to re-enable game interaction as soon as the menu icon moves to the top corner. Similarly, in the `smallmenu` scene, clicking the menu locks interaction again, and in the `bigtext` scene, clicking the menu re-enables interaction with the game. You can send commands both from TilBuci to Godot and from Godot to the loaded TilBuci movie.

<img width="1908" height="963" alt="callcustom" src="https://github.com/user-attachments/assets/062d57ce-0997-48da-b333-a4391f8e0e9e" />

Now, back in Godot, we need to implement the functions that will be called. Add a script to our `InterfaceLayer` with the following code:

<img width="522" height="748" alt="addscript" src="https://github.com/user-attachments/assets/c6f346e3-8b8c-4183-950c-545df8184070" />


```gdscript
extends CanvasLayer

@onready var surface: TilBuciSurface = $TilBuciSurface
@onready var goblin: CharacterBody2D = get_node_or_null("../Walls/Goblin")

func _ready() -> void:
	surface.allow_host_calls = true
	surface.register_host_call("blockkeyboard", _block_keyboard)
	surface.register_host_call("allowkeyboard", _allow_keyboard)
	surface.load_movie_id("presentation")

func _block_keyboard() -> void:
	if goblin != null:
		goblin.set_keyboard_blocked(true)
	surface.input_capture_mode = TilBuciSurface.INPUT_CAPTURE_BLOCK

func _allow_keyboard() -> void:
	if goblin != null:
		goblin.set_keyboard_blocked(false)
	surface.input_capture_mode = TilBuciSurface.INPUT_CAPTURE_NORMAL
```

In this code, we grab a reference to our `TilBuciSurface`, register the functions to be called by the loaded movie, and then load the imported movie with the ID `"presentation"`. Note that we could have set the movie ID in the `TilBuciSurface` Inspector properties, but doing so would cause it to load *before* the callable functions are registered—and since one of them runs as soon as the movie loads, that would throw an error.

One quirk of the **"Isometric Game"** example we are using is that the goblin uses keyboard polling for movement (`motion.x = Input.get_action_strength(&"move_right") - Input.get_action_strength(&"move_left")`). Because of this, we need one extra adjustment to stop it from moving while interaction is blocked. You must add a flag in `player/goblin.gd`. Open this script (select the `Goblin` node in the scene and click the script icon, or open `res://player/goblin.gd` from the FileSystem) and make two changes:

1. Alongside the variables, right after `last_direction`:

```gdscript
var keyboard_blocked := false

func set_keyboard_blocked(blocked: bool) -> void:
	keyboard_blocked = blocked
	if blocked:
		set_velocity(Vector2.ZERO)
		velocity = Vector2.ZERO
		move_and_slide()
		update_animation("idle")
```

2. In `_physics_process`, read the keyboard only when it is not blocked:

```gdscript
func _physics_process(_delta):
	var motion = Vector2()
	if not keyboard_blocked:
		motion.x = Input.get_action_strength(&"move_right") - Input.get_action_strength(&"move_left")
		motion.y = Input.get_action_strength(&"move_down") - Input.get_action_strength(&"move_up")
		motion.y /= 2
		motion = motion.normalized() * MOTION_SPEED
	set_velocity(motion)
	move_and_slide()
```

The final step before running our test is to select the TilBuciSurface node again, go to the Inspector, and ensure that the "Draw Movie Background" option is unchecked. If it is left checked, the movie's background color will be displayed. By keeping it unchecked, the movie's background will be transparent, allowing us to see our game taking place beneath the surface.

<img width="412" height="461" alt="drawbg" src="https://github.com/user-attachments/assets/adbc56e4-5c0d-4482-81e4-cac23afd0814" />

The integration possibilities between TilBuci movies and the content you build in Godot are vast. Check out the other methods provided by `TilBuciSurface` to learn more.
