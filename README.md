<p align="center">
  <img src="assets/ui/makeshift_christmas_logo.png" alt="MAKESHIFT CHRISTMAS logo" width="650">
</p>

<h1 align="center">MAKESHIFT CHRISTMAS</h1>

<p align="center">
  <strong>A Christmas horror adventure filled with puzzles and unexpected twists.</strong>
</p>

<p align="center">
  <strong>SHIFT Game Jam 2026</strong> · <strong>Godot 4.7</strong> · <strong>3D / First-person</strong> · <strong>Windows</strong>
</p>

<p align="center">
  <a href="https://github.com/D0CTT/GameJamShift/releases">Download for Windows (.exe)</a> ·
  <a href="https://github.com/D0CTT/GameJamShift/issues">Report an issue</a>
</p>

---

## About the Game

**MAKESHIFT CHRISTMAS** is a first-person video game developed in **Godot** by our team for **SHIFT Game Jam 2026**, organized by the professor of the **Video Game Development and Artificial Intelligence** course. It combines exploration, puzzle-solving, Christmas horror, and combat in a low-poly 3D world.

The story begins when Santa Claus's sleigh crashes in the middle of a snowy forest. With Santa and Rudolph out of action, a little elf must improvise solutions to try to save Christmas. What seems like an innocent holiday adventure soon turns into something much stranger.

The **SHIFT** theme is reflected in both the mechanics and the story: the environments change, the atmosphere grows darker, and even the player's understanding of the protagonist shifts.

### Features

- **Four levels** featuring exploration, puzzles, chases, and cinematics.
- **First-person 3D environments** with a low-poly Christmas aesthetic and horror elements.
- **Object interactions:** pick up, drop, throw, combine, and place items in the environment.
- **Reactive enemy behavior**, including the Nutcracker and the final bosses.
- **Multi-phase boss battles** with different attacks and boss health bars.
- **Music and sound effects** tailored to each part of the adventure.
- **Checkpoint-based saving**, a Continue option, and an in-game pause menu.
- **Keyboard and mouse support**, plus compatible DualSense and generic controllers.

## Levels

| Level | Setting | Overview |
| --- | --- | --- |
| **1 — The Crash** | Snowy forest | Explore the sleigh crash site and rebuild a snowman to clear the way forward. |
| **2 — The Cabin** | Wooden cabin | Find objects, decorate the cabin, solve puzzles, and survive the Nutcracker. |
| **3 — The Chase** | Mountain trail | Escape a pursuer and open a gate by operating its chain. |
| **4 — The Summit** | Giant Christmas tree | Climb toward the top using a staircase of Christmas lights. |

<details>
<summary><strong>Show story spoilers</strong></summary>

The adventure changes completely when the **evil elf** appears. The climb becomes a descent, **MAKESHIFT CHRISTMAS** gives way to **MAKE SHIT CHRISTMAS**, and the goal is no longer to save Christmas.

The story culminates in battles against **Santa Claus and Rudolph**, followed by the **CHRISTMAS IS OVER** ending. This reversal is our main interpretation of the *SHIFT* theme.

</details>

## Controls

### Keyboard and Mouse

| Action | Input |
| --- | --- |
| Move | `W` `A` `S` `D` |
| Look around | Mouse |
| Interact / pick up / place | `E` |
| Drop an object | `Q` |
| Jump | `Space` |
| Sprint | `Shift` |
| Throw / attack / shoot | Left mouse button |
| Pause | `Esc` |
| Level 3 chain | Alternate `E` and `Q` |

### DualSense and Generic Controllers

| Action | DualSense | Xbox-style / Generic Controller |
| --- | --- | --- |
| Move | Left stick | Left stick |
| Look around | Right stick | Right stick |
| Interact / pick up / place | **□ Square** | **X** |
| Jump | **✕ Cross** | **A** |
| Drop objects | **○ Circle** | **B** |
| Sprint | **L3** | **LS** |
| Throw / attack / shoot | **R2** | **RT** |
| Level 3 chain | **L2 / R2** | **LT / RT** |
| Pause | **Options** | **Start** |

Some actions depend on the equipped item or the current situation. Controller compatibility may vary by device and operating system.

## Artificial Intelligence

One of our goals was to make enemies react to the player instead of relying exclusively on scripted events. To achieve this, we implemented several examples of **classic game AI** using rules, player detection, and behavioral states.

### Nutcracker — Level 2

The Nutcracker is the clearest example: **it can only approach the player when it is not being watched**.

1. It checks where the player is looking.
2. If the Nutcracker is within the player's field of view, it remains still.
3. When the player looks away, it waits briefly and begins moving slowly and quietly.
4. It attempts to approach from behind and triggers a scare if it reaches the player.
5. After its first successful encounter, it stops pursuing the player.

This behavior is based on **vector calculations, visibility checks, and behavioral rules**. It does not rely on neural networks or machine learning, and it currently **does not use `NavigationAgent3D`** for pathfinding.

Its main implementation is in `scripts/levels/level_02_cabin.gd`.

### Other Enemies

- **Chasing elf:** creates pressure during the Level 3 escape sequence.
- **Santa Claus and Rudolph:** use attack patterns, timers, and phase changes in their boss fights.

## Technology Stack

| Component | Technology |
| --- | --- |
| Engine | **Godot 4.7** |
| Programming language | **GDScript** |
| Game type | **3D / First-person** |
| Renderer | **Forward+** |
| Physics | **Jolt Physics** |
| Reference resolution | **1920 × 1080** |
| Target platform | **Windows x64** |
| Audio formats | **OGG and WAV** |

## Installation and Running the Game

### Running from Godot

You need a compatible version of **[Godot Engine](https://godotengine.org/download/)**, preferably the version used during development (**4.7**).

1. Clone the repository:

   ```bash
   git clone https://github.com/D0CTT/GameJamShift.git
   cd GameJamShift
   ```

2. Open Godot and import `project.godot`.
3. Allow the asset import process to finish.
4. Press **F5** to launch the game.

The main scene is located at `res://scenes/main_menu.tscn`.

### Playing on Windows (Compiled Version Available)

**A Windows executable is available on [GitHub Releases](https://github.com/D0CTT/GameJamShift/releases).** Godot is not required to play the compiled version.

1. Visit **[Releases](https://github.com/D0CTT/GameJamShift/releases)**.
2. Download the game file under the release's **Assets** section.
3. Extract the download if it is packaged in an archive.
4. Run `MakeShiftChristmas.exe`. If the release includes additional game files, keep them in the same folder as the executable.

## Exporting for Windows

The project includes an `export_presets.cfg` configuration for **Windows Desktop x86_64**.

1. Install the **export templates** matching your Godot version.
2. Open **Project → Export** in Godot.
3. Select **Windows Desktop**.
4. Export a *Release* build as `build/MakeShiftChristmas.exe`.
5. Test the exported game outside the editor, especially audio, interactions, saving, and scene transitions.

> Windows builds are distributed through **[GitHub Releases](https://github.com/D0CTT/GameJamShift/releases)** rather than being committed to the repository's source history.

## Save System

The game uses **checkpoint-based saving** rather than saving the player's exact position at any moment.

- **PLAY:** starts a new game.
- **CONTINUE:** loads saved progress when available.
- **ESC → RESUME:** returns to the game.
- **ESC → SAVE & MAIN MENU:** saves progress and returns to the main menu.

When resuming, some cinematics or unfinished tasks may restart. Save data is stored in Godot's user data directory using `user://makeshift_save.cfg`.

## Project Structure

```text
GameJamShift/
├── assets/                 # Images, textures, music, and sound effects
├── scenes/                 # Levels, interfaces, and objects
├── scripts/
│   ├── components/         # Reusable components and interactions
│   ├── levels/             # Level logic, cinematics, and combat
│   ├── managers/           # Global state and level management
│   ├── player/             # Player movement and actions
│   └── ui/                 # Menus and interface elements
├── shaders/                # Visual effects
├── project.godot           # Main Godot configuration
└── export_presets.cfg      # Export configuration
```

Key source files include:

- `scripts/managers/game_state.gd`: global game state.
- `scripts/player/player.gd`: player movement and interactions.
- `scripts/levels/level_02_cabin.gd`: cabin puzzles and Nutcracker AI.
- `scripts/levels/level_03_chase.gd`: chase sequence and chain mechanic.
- `scripts/levels/level_04_summit.gd`: ascent, descent, and Level 4 cinematics.
- `scripts/levels/santa_combat.gd`: final battle against Santa and Rudolph.

## Art, Music, and Assets

To develop the game's identity, we combined **our design and programming work with AI-assisted tools for audiovisual asset creation**.

We aimed to create a contrast between traditional Christmas imagery and horror: snow, warm lights, cozy decorations, and holiday-inspired music that changes character as the story progresses.

AI-assisted asset creation is separate from the **enemy AI systems** that run as part of the gameplay.

## SHIFT Game Jam 2026

We developed **MAKESHIFT CHRISTMAS** for the **SHIFT Game Jam**, organized by the professor of the **Video Game Development and Artificial Intelligence** course. We used the concept of change as the foundation of the adventure: our goal was for *SHIFT* to be more than a plot twist, extending into the mechanics, atmosphere, and progression of the story.

The game targets **Windows** and includes AI behaviors that directly affect the player's experience.

## Development Team

**MAKESHIFT CHRISTMAS** was developed by:

- **ARGANDOÑA MACOLLUNCO ARACELI**
- **CORDERO RODRIGUEZ ISAAC**
- **HERNANDEZ GALLARDO DANIEL ALONSO**
- **RODRIGUEZ DE NOBREGA DANIEL**

The project is the result of our teamwork in design, programming, asset creation, and gameplay integration for **SHIFT Game Jam 2026**.

## Bugs and Suggestions

If you encounter a bug or have a suggestion, please open an **[Issue](https://github.com/D0CTT/GameJamShift/issues)** in this repository.

---

<p align="center">
  <strong>MAKESHIFT CHRISTMAS</strong><br>
  Developed by our team for SHIFT Game Jam 2026, organized as part of the Video Game Development and Artificial Intelligence course.<br>
  <a href="https://github.com/D0CTT/GameJamShift">D0CTT/GameJamShift</a>
</p>
