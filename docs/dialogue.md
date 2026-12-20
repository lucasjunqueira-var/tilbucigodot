# Converting an exported movie into a Godot project

In this tutorial, we will create a new Godot project to import a movie created in TilBuci. Newer versions of the software will include a direct exporter, but for now, the method shown here allows you to turn your movies into Godot projects.

To download the example files listed below, visit [ https://tilbuci.com.br/site/tilbuci-godot-examples/](https://tilbuci.com.br/site/tilbuci-godot-examples/).

First, create your project in Godot. `TilBuciSurface` works in versions **4.4 and later**, in any rendering mode, including **"Compatibility"**. Now, copy the contents of the addon into your project folder.

Back in Godot, go to **Project Settings**, open the **Plugins** tab, and enable **"TilBuci Player"**.

<img width="1207" height="745" alt="enableplayer" src="https://github.com/user-attachments/assets/23861755-19c2-45f4-a4bf-75f4d4275385" />

Go to the **Project** menu and select **Tools > TilBuci: import movie (.zip)**. Now select the ZIP file of your exported movie. For this example, we will use a movie featuring an example of the dialogue system.

<img width="1152" height="703" alt="importdialogue" src="https://github.com/user-attachments/assets/c1a2472b-72f6-429d-bfb7-68b90c50e360" />

In our initial scene, create a root node using **Other Node**. Choose a **`Control`** node and rename it to `Main`. With `Main` selected, go to the Inspector and select **Full Rect** under **Anchors Preset**. Save the scene.

<img width="1413" height="855" alt="02" src="https://github.com/user-attachments/assets/37de1dac-ce43-4e6b-a197-b43fd406aab1" />

Add a child node to `Main` of type **`TilBuciSurface`**. Apply the same **Full Rect** setting to this node under **Anchors Preset** (if this option does not appear in the Inspector, change the **Layout Mode** setting to **Anchors**). Finally, still in the Inspector, type your movie's ID in **Autoload Movie ID** (`dialogue` in our case).

<img width="911" height="757" alt="tilbucisurfacenode" src="https://github.com/user-attachments/assets/55a41157-2fb6-411b-b7f5-9ced93c3fc49" />

<img width="370" height="391" alt="dialogue" src="https://github.com/user-attachments/assets/6cc56bac-b1c9-45a6-8c09-1f879e2f9879" />

Now just save the scene and test the project (**F5**). If you used the `dialogue` movie, you will notice that you can interact both by clicking the elements on the screen and by moving the cursor with the arrow keys or a gamepad. To activate an element, press the **Spacebar** or the first button on the controller while the cursor is over it. The cursor speed can be adjusted in the `TilBuciSurface` Inspector.

Here are a few details about the `dialogue` movie that you can check out if you import it into your TilBuci installation:

- It uses dynamic text loading to switch between languages.
- It uses path replacement to swap the images displayed according to the selected language.
- The dialogue scene uses a video as the background—during editing, TilBuci uses the `.mp4` version of the videos, but we keep the **Ogg Theora (`.ogv`)** versions (which is the format accepted by Godot) in the same folder with the same name (you can delete the `.mp4` versions from your project to save space, if needed).
