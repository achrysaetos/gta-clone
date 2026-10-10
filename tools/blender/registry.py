"""Single source of truth for every generated asset: how to build it and what
the validator must prove about the exported GLB."""
from dataclasses import dataclass, field
from typing import Callable

from assets import buildings, character, furniture, ground, interior, nyc, props, vehicles, weapons


@dataclass(frozen=True)
class AssetSpec:
    name: str
    build: Callable[[], dict | None]
    tris: int                       # triangle budget (visual meshes only)
    mats: int = 6                   # max distinct materials
    nodes: tuple = ()               # node names that must exist
    colliders: tuple = (1, 6)       # allowed count of *-colonly boxes
    min_z: float | None = 0.0       # expected visual min Z (Blender/Godot up); None = skip
    center_xy: bool = True          # visual bbox centered on origin in the ground plane
    size: tuple | None = None       # expected visual bbox (x, y, z) in Blender axes, +-tol
    size_tol: float = 0.15
    notes: str = ""
    bake: bool = False              # collapse palette materials into vertex colors + one "Palette" material
    kept: tuple = ()                # baked assets: materials that must survive as their own surfaces


SPECS = [
    AssetSpec("car_sedan", vehicles.car_sedan, tris=5000, mats=6, nodes=("Body", "BumperFront", "BumperRear"),
              colliders=(0, 0), min_z=vehicles.BODY_BOTTOM, size=(1.85, 4.4, 1.45), size_tol=0.25,
              notes="origin on ground under footprint center; body floats at wheel clearance"),
    AssetSpec("car_hatch", vehicles.car_hatch, tris=5000, mats=6, nodes=("Body", "BumperFront", "BumperRear"),
              colliders=(0, 0), min_z=vehicles.BODY_BOTTOM, size=(1.72, 3.9, 1.5), size_tol=0.25),
    AssetSpec("car_van", vehicles.car_van, tris=5000, mats=6, nodes=("Body", "BumperFront", "BumperRear"),
              colliders=(0, 0), min_z=vehicles.BODY_BOTTOM, size=(2.0, 5.02, 2.12), size_tol=0.25),
    AssetSpec("car_police", vehicles.car_police, tris=5000, mats=10,
              nodes=("Body", "BumperFront", "BumperRear", "LightBar"),
              colliders=(0, 0), min_z=vehicles.BODY_BOTTOM, size=(1.88, 4.63, 1.62), size_tol=0.25,
              notes="sedan shell; LightBar node carries AccentRed (left) and GoodsBlue (right) lamps"),
    AssetSpec("wheel", vehicles.wheel, tris=600, mats=3, nodes=("Wheel",), colliders=(0, 0),
              min_z=-vehicles.WHEEL_R, size=(0.28, 0.72, 0.72), size_tol=0.05,
              notes="origin at hub center"),
    AssetSpec("character_parts", character.character_parts, tris=3000, mats=5,
              nodes=tuple(character.JOINTS), colliders=(0, 0), size=(0.66, 0.3, 1.78), size_tol=0.15,
              notes="parts placed at assembled positions; each node origin is its joint pivot"),
    AssetSpec("pistol", character.pistol, tris=400, mats=3, nodes=("Pistol",), colliders=(0, 0),
              min_z=None, center_xy=False, notes="origin at grip"),
    AssetSpec("shotgun", weapons.shotgun, tris=600, mats=3, nodes=("Shotgun",), colliders=(0, 0),
              min_z=None, center_xy=False, size=(0.05, 0.93, 0.13), size_tol=0.06, notes="pickup; barrel toward +Y"),
    AssetSpec("smg", weapons.smg, tris=500, mats=3, nodes=("SMG",), colliders=(0, 0),
              min_z=None, center_xy=False, size=(0.045, 0.47, 0.19), size_tol=0.06, notes="pickup; barrel toward +Y"),
    AssetSpec("bat", weapons.bat, tris=400, mats=3, nodes=("Bat",), colliders=(0, 0),
              min_z=None, center_xy=False, size=(0.07, 0.80, 0.075), size_tol=0.06, notes="pickup; barrel end toward +Y"),
    AssetSpec("ammo_box", weapons.ammo_box, tris=300, mats=4, nodes=("AmmoBox",), colliders=(0, 0),
              size=(0.21, 0.14, 0.115), size_tol=0.03, notes="pickup"),
    # architecture
    AssetSpec("corner_shop", buildings.corner_shop, tris=6000, mats=14,
              nodes=("WallFront", "WallBack", "WallLeft", "WallRight", "Floor", "Window", "Sign", "Awning",
                     "Roof", "RoofSlab", "Parapet", "ACUnit",
                     "FloorCol-colonly", "WallFrontACol-colonly", "WallFrontBCol-colonly", "WallBackCol-colonly",
                     "WallLeftCol-colonly", "WallRightCol-colonly"),
              colliders=(6, 6), size=(10.6, 9.6, 4.86), size_tol=0.1,
              notes="awning projects 1.0 m past the front wall; footprint centered", bake=True, kept=("Glass",)),
    AssetSpec("door", buildings.door, tris=600, mats=3, nodes=("Door",), colliders=(1, 1),
              center_xy=False, size=(1.2, 0.14, 2.3), size_tol=0.1, notes="origin at hinge edge bottom"),
    AssetSpec("apartment_a", buildings.apartment_a, tris=6000, mats=12, nodes=("Building",),
              colliders=(1, 1), bake=True),
    AssetSpec("apartment_b", buildings.apartment_b, tris=6000, mats=12, nodes=("Building",),
              colliders=(1, 1), notes="fire escape on +X side", bake=True),
    AssetSpec("office_c", buildings.office_c, tris=6000, mats=12, nodes=("Building",), colliders=(1, 1), bake=True),
    # shop interior
    AssetSpec("shelf", interior.shelf, tris=1500, mats=7, nodes=("Shelf",), colliders=(1, 1),
              size=(2.0, 0.5, 1.6), size_tol=0.1, bake=True),
    AssetSpec("counter", interior.counter, tris=1500, mats=7, nodes=("Counter", "Register"),
              colliders=(1, 1), size=(2.4, 0.7, 1.33), size_tol=0.1, bake=True),
    AssetSpec("fridge", interior.fridge, tris=1500, mats=8, nodes=("Fridge", "FridgeGlass"),
              colliders=(1, 1), size=(1.2, 0.84, 2.0), size_tol=0.1, bake=True, kept=("Glass",)),
    # pickups
    AssetSpec("soda_can", interior.soda_can, tris=400, mats=3, nodes=("SodaCan",), colliders=(0, 0)),
    AssetSpec("chips_bag", interior.chips_bag, tris=400, mats=2, nodes=("ChipsBag",), colliders=(0, 0)),
    AssetSpec("cash_bundle", interior.cash_bundle, tris=400, mats=2, nodes=("CashBundle",), colliders=(0, 0)),
    AssetSpec("watch_box", interior.watch_box, tris=400, mats=2, nodes=("WatchBox",), colliders=(0, 0)),
    AssetSpec("medkit", interior.medkit, tris=400, mats=3, nodes=("Medkit",), colliders=(0, 0)),
    # street props
    AssetSpec("lamp_post", props.lamp_post, tris=1500, mats=3, nodes=("LampPost",),
              size=(0.4, 1.7, 4.5), size_tol=0.15, notes="origin at pole base; arm overhangs toward -Z", bake=True, kept=("LampGlow",)),
    AssetSpec("lamp_post_broken", props.lamp_post_broken, tris=1500, mats=3, nodes=("LampPostBroken",),
              center_xy=False, notes="origin at stump base; pole lies toward Godot -Z", bake=True),
    AssetSpec("hydrant", props.hydrant, tris=1500, mats=2, nodes=("Hydrant",), bake=True),
    AssetSpec("hydrant_broken", props.hydrant_broken, tris=1500, mats=3, nodes=("HydrantBroken",), bake=True),
    AssetSpec("trash_bin", props.trash_bin, tris=1500, mats=3, nodes=("TrashBin",), bake=True),
    AssetSpec("bench", props.bench, tris=1500, mats=2, nodes=("Bench",), size=(1.8, 0.6, 0.86), bake=True),
    AssetSpec("traffic_cone", props.traffic_cone, tris=1500, mats=3, nodes=("TrafficCone",),
              size=(0.38, 0.38, 0.7), bake=True),
    AssetSpec("street_tree", props.street_tree, tris=1500, mats=6, nodes=("StreetTree",), bake=True),
    AssetSpec("dumpster", props.dumpster, tris=1500, mats=4, nodes=("Dumpster",), bake=True),
    AssetSpec("newspaper_box", props.newspaper_box, tris=1500, mats=4, nodes=("NewspaperBox",), bake=True, kept=("Glass",)),
    AssetSpec("barrier", props.barrier, tris=1500, mats=3, nodes=("Barrier",), size=(2.0, 0.6, 0.81), bake=True),
    # world track: diner, laundromat and lobby furnishings; park and alley dressing
    AssetSpec("booth", furniture.booth, tris=1500, mats=4, nodes=("Booth",), colliders=(1, 1), center_xy=False,
              notes="origin at footprint center; only the backrest collides", bake=True),
    AssetSpec("diner_table", furniture.diner_table, tris=1500, mats=4, nodes=("DinerTable",), colliders=(0, 0), bake=True),
    AssetSpec("stool", furniture.stool, tris=800, mats=2, nodes=("Stool",), colliders=(1, 1), bake=True),
    AssetSpec("washer", furniture.washer, tris=1500, mats=7, nodes=("Washer",), colliders=(1, 1), bake=True),
    AssetSpec("bed", furniture.bed, tris=1500, mats=4, nodes=("Bed",), colliders=(1, 1), bake=True),
    AssetSpec("sofa", furniture.sofa, tris=1500, mats=2, nodes=("Sofa",), colliders=(1, 1), center_xy=False, bake=True),
    AssetSpec("planter", furniture.planter, tris=1500, mats=4, nodes=("Planter",), colliders=(1, 1), bake=True),
    AssetSpec("hedge", furniture.hedge, tris=1500, mats=2, nodes=("Hedge",), colliders=(1, 1), bake=True),
    AssetSpec("fountain", furniture.fountain, tris=3000, mats=3, nodes=("Fountain",), colliders=(1, 1), bake=True),
    AssetSpec("picnic_table", furniture.picnic_table, tris=1500, mats=1, nodes=("PicnicTable",), colliders=(1, 1), bake=True),
    AssetSpec("mailboxes", furniture.mailboxes, tris=1500, mats=3, nodes=("Mailboxes",), colliders=(1, 1), bake=True),
    AssetSpec("crates", furniture.crates, tris=1500, mats=3, nodes=("Crates",), colliders=(1, 1), bake=True),
    AssetSpec("back_door", furniture.back_door, tris=800, mats=6, nodes=("BackDoor",), colliders=(0, 0),
              center_xy=False, notes="origin on the wall plane; step projects toward -Z", bake=True),
    AssetSpec("fire_escape", furniture.fire_escape, tris=3000, mats=1, nodes=("FireEscape",), colliders=(0, 0),
              min_z=None, center_xy=False, notes="origin on the wall plane at ground; landings project toward -Z", bake=True),
    AssetSpec("park_tree", furniture.park_tree, tris=1500, mats=4, nodes=("ParkTree",), colliders=(1, 1), bake=True),
    # ground kit
    AssetSpec("road_tile", ground.road_tile, tris=500, mats=3, nodes=("Road",), colliders=(1, 1),
              size=(8, 8, 0.03), size_tol=0.05, bake=True),
    AssetSpec("sidewalk_tile", ground.sidewalk_tile, tris=500, mats=2, nodes=("Sidewalk",),
              colliders=(1, 1), size=(4, 4, 0.17), size_tol=0.05, bake=True),
    AssetSpec("crosswalk_tile", ground.crosswalk_tile, tris=500, mats=2, nodes=("Crosswalk",),
              colliders=(1, 1), size=(8, 8, 0.03), size_tol=0.05, bake=True),
    # nyclook track: Madison Square street furniture, park dressing, landmark crowns
    AssetSpec("traffic_signal", nyc.traffic_signal, tris=1500, mats=8, nodes=("TrafficSignal",), center_xy=False,
              notes="origin at pole base; mast arm toward -Z", bake=True),
    AssetSpec("subway_entrance", nyc.subway_entrance, tris=3000, mats=6, nodes=("SubwayEntrance",), bake=True,
              kept=("LampGlow",), notes="open end and globes toward -Z"),
    AssetSpec("bus_shelter", nyc.bus_shelter, tris=1500, mats=6, nodes=("BusShelter",), center_xy=False, bake=True,
              kept=("Glass",), notes="open side toward -Z"),
    AssetSpec("bike_rack", nyc.bike_rack, tris=1500, mats=1, nodes=("BikeRack",), colliders=(0, 0), bake=True),
    AssetSpec("newsstand", nyc.newsstand, tris=1500, mats=8, nodes=("Newsstand",), center_xy=False, bake=True),
    AssetSpec("statue_standing", nyc.statue_standing, tris=1500, mats=2, nodes=("StatueStanding",), bake=True),
    AssetSpec("statue_seated", nyc.statue_seated, tris=1500, mats=2, nodes=("StatueSeated",), bake=True),
    AssetSpec("water_tower", nyc.water_tower, tris=1500, mats=3, nodes=("WaterTower",), colliders=(0, 0), bake=True),
    AssetSpec("street_tree_lo", nyc.street_tree_lo, tris=400, mats=4, nodes=("StreetTreeLo",), colliders=(0, 0),
              center_xy=False, bake=True, notes="LOD stand-in for street_tree"),
    AssetSpec("metlife_crown", nyc.metlife_crown, tris=3000, mats=3, nodes=("MetlifeCrown",), colliders=(0, 0),
              size=(25.2, 25.2, 30.5), bake=True, notes="base 24 m square; the level scales it to the footprint"),
    AssetSpec("nylife_crown", nyc.nylife_crown, tris=3000, mats=3, nodes=("NylifeCrown",), colliders=(0, 0),
              size=(25.0, 25.0, 28.8), bake=True, notes="base 24 m square; the level scales it to the footprint"),
]

BY_NAME = {s.name: s for s in SPECS}
