extends Node
## Global event bus. Systems talk through these signals instead of holding
## references to each other, so a new system can listen without edits elsewhere.

## crime: {id, type, actor, victim_owner, position, severity, time}
signal crime_committed(crime: Dictionary)
signal crime_witnessed(witness: Node, crime: Dictionary)
signal crime_reported(reporter: Node, crime: Dictionary)
## A sound the world can perceive. kind: "gunshot", "crash", "glass", "alarm".
signal noise(position: Vector3, radius: float, kind: String, source: Node)
signal damaged(target: Node, amount: float, source: Node, position: Vector3)
signal died(entity: Node, killer: Node)
signal prop_broken(prop: Node, cause: Node)
signal wanted_changed(level: int)
signal player_busted()
signal toast(text: String)
## A vehicle blew up at `position`; `cause` is whoever wrecked it, or null.
signal exploded(vehicle: Node, position: Vector3, cause: Node)
## A text for the player's phone. from: the sender's persist id ("" for a
## service), name: what the phone shows, kind: a tag such as "bank".
signal phone_message(from: String, name: String, text: String, kind: String)
## World Interpreter. deltas: the IR.Delta list one step applied.
signal world_changed(deltas: Array)
signal run_ended(run_id: int, ok: bool, code: StringName)
signal commitment_settled(eid: int, kept: bool)
## A deed the world can react to; tags from Ontology.TAGS.
signal deed(actor: int, tags: PackedStringArray, cell: Vector2i)
