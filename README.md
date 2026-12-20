# MAKESHIFT CHRISTMAS

**MAKESHIFT CHRISTMAS** is a Christmas horror game developed in **Godot 4.7** for the **SHIFT Game Jam 2026**, organized by the professor of the **Video Game Development and Artificial Intelligence** course.

What begins as a mission to save Christmas slowly turns into a darker story about corruption, inversion, and destruction. The core idea behind the game is **SHIFT**: a shift in tone, identity, gameplay, and purpose.

---

## Team

- **ARGANDOÑA MACOLLUNCO ARACELI**
- **CORDERO RODRIGUEZ ISAAC**
- **HERNANDEZ GALLARDO DANIEL ALONSO**
- **RODRIGUEZ DE NOBREGA DANIEL**

---

## About the Game

In **MAKESHIFT CHRISTMAS**, the player starts as a Christmas elf trying to recover from a disaster and restore the holiday spirit. As the game progresses, the tone becomes darker and the protagonist undergoes a major transformation, both narratively and mechanically.

The game combines:

- exploration
- environmental storytelling
- light puzzle solving
- horror sequences
- chase gameplay
- boss combat
- a final gameplay and story shift

---

## Main Features

- 4 connected levels with a continuous story
- Christmas horror atmosphere
- subtle dialogue-based guidance
- environmental puzzles
- contextual interaction system
- chase sequences
- boss fights against **Santa Claus** and **Rudolph**
- save/load system with **Continue**
- keyboard/mouse support
- controller support (generic gamepads and DualSense)
- original UI and custom audio integration

---

## Theme: SHIFT

The game was designed around the theme **SHIFT** in several ways:

- **Narrative shift:** the story changes from saving Christmas to ruining it
- **Character shift:** the protagonist shifts from a normal elf to a corrupted villain
- **Gameplay shift:** the player goes from exploration and puzzle solving to destruction and combat
- **Tone shift:** the game begins like a strange Christmas adventure and gradually becomes horror

---

## Story Overview

Santa’s sleigh crashes in a snowy forest.

At first, the elf tries to improvise Christmas by rebuilding a snowman, recovering lights, and reaching a nearby cabin. But the deeper the journey goes, the more disturbing the world becomes.

Inside the cabin, the player discovers signs that something is wrong. Then comes the chase through the forest, the climb toward the Christmas tree, and finally the betrayal that changes everything.

The second half of the game reveals the darker side of the story: Christmas is no longer being saved.

---

## Level Structure

### Level 1 — The Crash Site
- Explore the snowy forest
- Rebuild the snowman
- Recover lights
- Learn the core mechanics
- Reach the dark path toward the cabin

### Level 2 — The Cabin
- Decorate the indoor tree to light the room
- Solve small object-based puzzles
- Use stockings, coal, and matches
- Light the fireplace
- Discover the fate of the other elves
- Survive the Nutcracker encounter

### Level 3 — The Chase
- Escape from the hostile elf
- Avoid looking back
- Reach the gate
- Pull the chain repeatedly to open the way forward

### Level 4 — The Summit / Final Shift
- Climb the giant Christmas tree
- Witness the villain reveal
- Descend as the corrupted elf
- Fight Santa Claus
- Fight Rudolph
- Reach the final ending

---

## Artificial Intelligence

One of the main AI-driven gameplay elements in the project is the **Nutcracker** in Level 2.

### Nutcracker AI
The Nutcracker uses a **reactive rule-based AI system**:

- it checks whether the player is looking at it
- when the player looks at it, it remains still
- when the player looks away, it slowly advances
- it attempts to approach the player from behind
- after its first successful scare, it becomes inactive

This is not machine learning or generative AI. It is a gameplay AI system built around:

- visibility checks
- line-of-sight logic
- state changes
- reactive pursuit behavior

Other AI-like gameplay behaviors include:

- the chase enemy in Level 3
- attack patterns for Santa Claus
- attack patterns for Rudolph

---

## Controls

## Keyboard & Mouse

| Action | Input |
|--------|-------|
| Move | WASD |
| Look | Mouse |
| Jump | Space |
| Interact / Pick up | E |
| Drop object | Q |
| Throw / Attack / Shoot | Left Click |
| Pause | ESC |

---

## Controller

### DualSense
| Action | Input |
|--------|-------|
| Move | Left Stick |
| Look | Right Stick |
| Interact / Pick up | Square |
| Jump | Cross |
| Drop object | Circle |
| Attack / Shoot | R2 |
| Pause | Options |

### Generic Controller
| Action | Input |
|--------|-------|
| Move | Left Stick |
| Look | Right Stick |
| Interact / Pick up | X |
| Jump | A |
| Drop object | B |
| Attack / Shoot | RT |
| Pause | Start |

### Special Controller Notes
- In **Level 3**, the chain interaction alternates between **L2 / R2** on DualSense or **LT / RT** on generic controllers.
- Context prompts update depending on the active input device.

---

## Save System

The project includes a save system with **Continue** support.

### Features
- automatic progress saving between major stages
- pause menu with **Save & Main Menu**
- **Continue** button from the main menu
- state persistence for key progression variables

### Notes
The save system restores progress, but some cinematic or action-heavy sequences may restart from their level checkpoint for consistency.

---

## Download

A playable **Windows executable** is available in the repository **Releases** section.

**Latest release:**  
[Releases](https://github.com/D0CTT/GameJamShift/releases)

If you only want to play the game, download the `.exe` version from there.

---

## Running the Project in Godot

### Requirements
- **Godot 4.7**
- Windows recommended
- Forward+ renderer

### Steps
1. Clone or download this repository
2. Open **Godot 4.7**
3. Import the project folder
4. Open `project.godot`
5. Run the game

---

## Exporting the Game

To export the project as a Windows executable:

1. Open the project in Godot
2. Go to **Project -> Export**
3. Select **Windows Desktop**
4. Install export templates if needed
5. Export as `.exe`

If desired, the project can be exported with embedded PCK for a single executable build.

---

## Repository Structure

```text
assets/        # Audio, textures, UI images, and game resources
scenes/        # Main scenes, levels, UI scenes, and art scenes
scripts/       # Gameplay logic, managers, player logic, level scripts, UI logic
shaders/       # Shader files used by the project
build/         # Local builds (not required for source version)
