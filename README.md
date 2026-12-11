# Vanilla Deluxe Godot port

The Godot 4 migration starts with the gameplay layer. The scripts use native
`CharacterBody2D`, `Area2D` and deterministic dictionaries for snapshots.

Controls in the test project are A/D or arrow keys to move, Space to jump, J to
shoot the Ice Flower and K to activate the leaf tail.

The extracted models and textures remain in the UnityPort package. Godot can
import OBJ, PNG and sprite sheets directly. The next asset step is to copy the
approved files into `GodotPort/assets` and build the player and enemy scenes.
