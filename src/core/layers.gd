class_name Layers
## Physics layer bits. Keep in sync with project.godot layer names.

const WORLD := 1
const ACTOR := 2
const VEHICLE := 4
const PROP := 8
const INTERACT := 16

## What bullets and line-of-sight rays stop on.
const SHOT_MASK := WORLD | ACTOR | VEHICLE | PROP
const SIGHT_MASK := WORLD | VEHICLE
