class_name Goods
## What money buys beyond the shelf: dealers' stock, the fence's rates, the
## apartment, and how an outfit changes the way a body looks. Clothes are
## Items rows with `wear: true` and a `look`.

## role -> item ids a dealer of that role carries for sale (from its own pockets).
const DEALERS := {"fence": ["lockpick", "pistol", "ammo_pistol"]}
## The fence pays this share of list price, plus FENCE_PER_STREET per point of
## street reputation, up to FENCE_MAX.
const FENCE_RATE := 0.4
const FENCE_PER_STREET := 0.0025
const FENCE_MAX := 0.6
const FENCE_ACCOUNT := "fence"
## The apartment: Arbor Court's room, rented from the landlord by the week.
const APARTMENT := {"place": "lobby", "rent": 60, "days": 7, "account": "landlord"}
const WAKE_HOUR := 8.0


static func fence_price(item: String, street: float) -> int:
	var rate := minf(FENCE_RATE + maxf(street, 0.0) * FENCE_PER_STREET, FENCE_MAX)
	return floori(Items.def(item)["price"] * rate)


## Redraws a body in an outfit ("" for its own clothes): the rig's own look
## with the outfit's garment, hat, sleeve, trouser ends and colors laid over.
static func dress(body: Humanoid, outfit: String) -> void:
	var look := HumanoidRig.look_for(body.palette, HumanoidRig.uniform_of(body))
	if outfit != "":
		var w: Dictionary = Items.def(outfit)["look"]
		for k in ["garment", "hat", "sleeve", "legs", "accent", "hat_color"]:
			if w.has(k):
				look[k] = w[k]
		for slot in ["shirt", "pants"]:
			look["colors"][slot] = w[slot]
	var mesh := body.rig.mesh
	for slot in look["colors"]:
		mesh.set_instance_shader_parameter(slot + "_color", look["colors"][slot])
	mesh.set_instance_shader_parameter("style", Vector4(look["hair"], look["sleeve"], look["legs"], 1.0 if look["beard"] else 0.0))
	mesh.set_instance_shader_parameter("outfit", Vector4(HumanoidRig.GARMENTS[look["garment"]], HumanoidRig.HATS[look["hat"]], 1.0 if look["skirt"] else 0.0, 0.0))
	mesh.set_instance_shader_parameter("accent_color", look["accent"])
	mesh.set_instance_shader_parameter("hat_color", look["hat_color"])
