In this tutorial, we will create a new Godot project to import a movie created in TilBuci. Newer versions of the software will include a direct exporter, but for now, the method shown here allows you to turn your movies into Godot projects.

First, create your project in Godot. `TilBuciSurface` works in versions **4.4 and later**, in any rendering mode, including **"Compatibility"**.

Now, copy the contents of the addon into your project folder.

Back in Godot, go to **Project Settings**, open the **Plugins** tab, and enable **"TilBuci Player"**.

Go to the **Project** menu and select **Tools > TilBuci: import movie (.zip)**. Now select the ZIP file of your exported movie. For this example, we will use a movie featuring an example of the dialogue system.

In our initial scene, create a root node using **Other Node**. Choose a **`Control`** node and rename it to `Main`. With `Main` selected, go to the Inspector and select **Full Rect** under **Anchors Preset**. Save the scene.

Add a child node to `Main` of type **`TilBuciSurface`**. Apply the same **Full Rect** setting to this node under **Anchors Preset** (if this option does not appear in the Inspector, change the **Layout Mode** setting to **Anchors**). Finally, still in the Inspector, type your movie's ID in **Autoload Movie ID** (`dialogue` in our case).

Now just save the scene and test the project (**F5**). If you used the `dialogue` movie, you will notice that you can interact both by clicking the elements on the screen and by moving the cursor with the arrow keys or a gamepad. To activate an element, press the **Spacebar** or the first button on the controller while the cursor is over it. The cursor speed can be adjusted in the `TilBuciSurface` Inspector.

Here are a few details about the `dialogue` movie that you can check out if you import it into your TilBuci installation:

- It uses dynamic text loading to switch between languages.
- It uses path replacement to swap the images displayed according to the selected language.
- The dialogue scene uses a video as the background—during editing, TilBuci uses the `.mp4` version of the videos, but we keep the **Ogg Theora (`.ogv`)** versions (which is the format accepted by Godot) in the same folder with the same name (you can delete the `.mp4` versions from your project to save space, if needed).
````[cite: 2]