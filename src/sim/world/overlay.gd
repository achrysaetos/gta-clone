class_name Overlay
extends Store
## Copy-on-write view over a Store for dry runs: reads fall through to the base,
## applies land here and are thrown away with the overlay.

var base: Store


func _init(of: Store) -> void:
	base = of
