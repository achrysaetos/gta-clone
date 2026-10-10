class_name Pred
extends RefCounted
## A pure predicate over a store view, shared by step guards, goals, waits,
## commitment terms, reaction rules and agenda options. Every Pred derives a
## watch set of (eid, component) keys at parse, so commitments and waits
## re-evaluate only when something they read changed.

## Form -> argument count; -1 means an array of Preds.
##   has [Ent, Ent]                 holds or contains, transitively
##   at [Ent, Place]
##   near [Ent, Ent, meters]
##   qty [Ent, QtyKey, cmp, Int]
##   rel [Ent, edge, Ent, cmp, float]
##   knows [Ent, Ent(info)]
##   is [Ent, "comp.field", cmp, value]
##   tagged [Ent, Tag]
##   cat_is [Ent, Cat]              matches up the category parent chain
##   clock [cmp, hour]
##   after minutes
##   state [Ent, name]              alive dead detained retired kept broken
##   not Pred
const FORMS := {
	&"has": 2, &"at": 2, &"near": 3, &"qty": 4, &"rel": 5, &"knows": 2, &"is": 4, &"tagged": 2,
	&"cat_is": 2, &"clock": 2, &"after": 1, &"state": 2, &"all": -1, &"any": -1, &"not": 1,
}
const CMPS := [&"==", &"!=", &"<", &"<=", &">", &">="]
## Argument positions that hold an entity, per form.
const ENT_AT := {
	&"has": [0, 1], &"at": [0, 1], &"near": [0, 1], &"qty": [0], &"rel": [0, 2], &"knows": [0, 1],
	&"is": [0], &"tagged": [0], &"cat_is": [0], &"state": [0],
}
## Watch-key component index for what a form reads (Store.key_of).
const READS := {
	&"has": [&"at", &"contents"], &"at": [&"at", &"contents"], &"qty": [&"qty"], &"knows": [&"knows"],
	&"tagged": [&"tags"], &"cat_is": [&"cat"], &"state": [&"terms", &"retired"],
}
## Dotted handle suffixes: "?info.s" is the claim's subject, "@priya.home" her home.
const PATHS := {"s": [&"claim", "s"], "o": [&"claim", "o"], "owner": [&"owner", "by"], "door": [&"place", "door"], "in": [&"at", "in"]}

var ast: Dictionary
var watch: PackedInt64Array       ## eid << 8 | component index
var clock := false


## Pred | IR.Fault. `scope` maps handles to eids, as in IR.Program.parse.
static func parse(raw: Variant, scope: Dictionary) -> Variant:
	var why := _check(raw, scope)
	if why != "":
		return IR.fault(&"bad_program", {"why": why})
	return of(_resolve(raw, scope))


## A Pred from an AST that is already resolved (saved runs, macro rows).
static func of(resolved: Dictionary) -> Pred:
	var p := Pred.new()
	p.ast = resolved
	p.watch = p.watch_keys({})
	p.clock = _has_clock(resolved)
	return p


func eval(view: Store, slots: Dictionary) -> bool:
	return _eval(ast, view, slots)


## The AST with "$self", "#slot" and "?param" refs replaced by the eids they
## name now, for terms that outlive the run (commitments).
func bound(actor: int, slots: Dictionary) -> Dictionary:
	var s := slots.duplicate()
	s[&"$self"] = actor
	return _bind(ast, s)


static func _bind(v: Variant, slots: Dictionary) -> Variant:
	if v is Dictionary:
		var out := {}
		for k in v:
			out[k] = _bind(v[k], slots)
		return out
	if v is Array:
		return v.map(func(x): return _bind(x, slots))
	if (v is String or v is StringName) and String(v).substr(0, 1) in ["#", "?", "$"]:
		var base := String(v).get_slice(".", 0)
		var e := _static_ent(base, slots)
		if e >= 0:
			return e if not String(v).contains(".") else "%d.%s" % [e, String(v).get_slice(".", 1)]
	return v


## Keys this predicate reads once `slots` bind its refs. Unbound refs add nothing.
func watch_keys(slots: Dictionary) -> PackedInt64Array:
	var out := PackedInt64Array()
	_watch(ast, slots, out)
	return out


static func _check(raw: Variant, scope: Dictionary) -> String:
	if not (raw is Dictionary) or raw.size() != 1:
		return "a condition must be one {form: args}"
	var form := StringName(raw.keys()[0])
	if not FORMS.has(form):
		return "unknown condition %s" % form
	var args: Variant = raw.values()[0]
	match form:
		&"all", &"any":
			if not (args is Array) or args.is_empty():
				return "%s needs a list of conditions" % form
			for a in args:
				var w := _check(a, scope)
				if w != "":
					return w
			return ""
		&"not":
			return _check(args, scope)
		&"after":
			return "" if (args is int or args is float or (args is Array and args.size() == 1)) else "after needs minutes"
	if not (args is Array) or args.size() != FORMS[form]:
		return "%s needs %d arguments" % [form, FORMS[form]]
	for i in ENT_AT.get(form, []):
		var w := _check_ent(args[i], scope)
		if w != "":
			return w
	if form == &"is":
		if not (args[1] is String) or not Ontology.COMPONENTS.has(StringName(String(args[1]).get_slice(".", 0))):
			return "is needs comp.field"
		if args[3] is String and String(args[3]).begins_with("@"):
			return _check_ent(args[3], scope)
	var cmp_at := {&"qty": 2, &"rel": 3, &"is": 2, &"clock": 0}
	if cmp_at.has(form) and StringName(str(args[cmp_at[form]])) not in CMPS:
		return "unknown comparison %s" % args[cmp_at[form]]
	return ""


static func _check_ent(v: Variant, scope: Dictionary) -> String:
	if v is int:
		return ""
	if v is float and v == floorf(v):
		return ""
	if not (v is String or v is StringName):
		return "expected a handle, got %s" % str(v)
	var s := String(v)
	var base := s.get_slice(".", 0)
	if base.begins_with("@"):
		return "" if scope.has(base) or scope.has(base.substr(1)) or base.substr(1).is_valid_int() else "unknown handle %s" % base
	if base.begins_with("#") or base.begins_with("?") or base == "$self":
		return ""
	return "expected a handle, got %s" % s


static func _resolve(raw: Variant, scope: Dictionary) -> Variant:
	if raw is Dictionary:
		var out := {}
		for k in raw:
			out[StringName(k)] = _resolve(raw[k], scope)
		return out
	if raw is Array:
		return raw.map(func(x): return _resolve(x, scope))
	if raw is float and raw == floorf(raw) and absf(raw) < 1e12:
		return int(raw)
	if (raw is String or raw is StringName) and String(raw).begins_with("@"):
		var s := String(raw)
		var base := s.get_slice(".", 0)
		var e: int = scope.get(base, scope.get(base.substr(1), base.substr(1).to_int() if base.substr(1).is_valid_int() else -1))
		return e if s.get_slice_count(".") == 1 else "%d.%s" % [e, s.get_slice(".", 1)]
	return raw


static func _has_clock(a: Dictionary) -> bool:
	var form: StringName = a.keys()[0]
	var args: Variant = a[form]
	match form:
		&"clock", &"after", &"near":
			return true
		&"all", &"any":
			return args.any(func(x): return _has_clock(x))
		&"not":
			return _has_clock(args)
	return false


## An entity argument: an eid, a handle bound in `slots`, or "<ref>.<path>".
static func ent(v: Variant, view: Store, slots: Dictionary) -> int:
	if v is int:
		return v
	if v is float:
		return int(v)
	if not (v is String or v is StringName):
		return -1
	var s := String(v)
	var parts := s.split(".")
	var e := -1
	var base := parts[0]
	if base.is_valid_int():
		e = base.to_int()
	elif slots.has(StringName(base)):
		e = slots[StringName(base)]
	elif slots.has(StringName(base.substr(1))):
		e = slots[StringName(base.substr(1))]
	for i in range(1, parts.size()):
		if e < 0:
			return -1
		if parts[i] == "home":
			e = view.home_of(e)
			continue
		var path: Array = PATHS.get(parts[i], [])
		if path.is_empty():
			return -1
		e = int(view.get_c(e, path[0]).get(path[1], -1))
	return e


static func cmp(a: Variant, op: StringName, b: Variant) -> bool:
	match op:
		&"==": return a == b
		&"!=": return a != b
		&"<": return a < b
		&"<=": return a <= b
		&">": return a > b
		&">=": return a >= b
	return false


static func _eval(a: Dictionary, view: Store, slots: Dictionary) -> bool:
	var form: StringName = a.keys()[0]
	var x: Variant = a[form]
	match form:
		&"all":
			return x.all(func(p): return _eval(p, view, slots))
		&"any":
			return x.any(func(p): return _eval(p, view, slots))
		&"not":
			return not _eval(x, view, slots)
		&"after":
			var m: float = x[0] if x is Array else x
			return view.now_min() - float(slots.get(&"$since", 0.0)) >= m
		&"clock":
			return cmp(fmod(view.now_min() / 60.0, 24.0), StringName(x[0]), float(x[1]))
	var e := ent(x[0], view, slots)
	if e < 0:
		return false
	match form:
		&"has":
			var b := ent(x[1], view, slots)
			return b >= 0 and b != e and view.within(b, e)
		&"at":
			var p := ent(x[1], view, slots)
			return p >= 0 and view.within(e, p)
		&"near":
			var b := ent(x[1], view, slots)
			return b >= 0 and view.distance(e, b) <= float(x[2])
		&"qty":
			return cmp(view.qty(e, StringName(x[1])), StringName(x[2]), int(x[3]))
		&"rel":
			var b := ent(x[2], view, slots)
			return b >= 0 and cmp(view.rel(e, StringName(x[1]), b), StringName(x[3]), float(x[4]))
		&"knows":
			var b := ent(x[1], view, slots)
			return b >= 0 and view.knows(e, b)
		&"is":
			var cf := String(x[1]).split(".")
			var have: Variant = view.get_c(e, StringName(cf[0])).get(cf[1] if cf.size() > 1 else "", null)
			var want: Variant = x[3]
			if want is String and (want.begins_with("#") or want.begins_with("?") or want.begins_with("$") or want.get_slice(".", 0).is_valid_int()):
				want = ent(want, view, slots)
			if have == null:
				return StringName(x[2]) == &"!=" and want != null
			if have is StringName and want is String:
				want = StringName(want)
			if typeof(have) != typeof(want) and not ((have is int or have is float) and (want is int or want is float)):
				return StringName(x[2]) == &"!="
			return cmp(have, StringName(x[2]), want)
		&"tagged":
			return view.tagged(e, StringName(x[1]))
		&"cat_is":
			return view.cat_is(e, StringName(x[1]))
		&"state":
			return view.state_of(e) == StringName(x[1])
	return false


static func _watch(a: Dictionary, slots: Dictionary, out: PackedInt64Array) -> void:
	var form: StringName = a.keys()[0]
	var x: Variant = a[form]
	match form:
		&"all", &"any":
			for p in x:
				_watch(p, slots, out)
			return
		&"not":
			_watch(x, slots, out)
			return
	for i in ENT_AT.get(form, []):
		var e := _static_ent(x[i], slots)
		if e < 0:
			continue
		var reads: Array = READS.get(form, [])
		if form == &"is":
			reads = [StringName(String(x[1]).get_slice(".", 0))]
		elif form == &"rel":
			reads = [StringName(x[1])]
		for c in reads:
			out.append(Store.key_of(e, c))


## The eid an arg names without reading the store, or -1.
static func _static_ent(v: Variant, slots: Dictionary) -> int:
	if v is int:
		return v
	if not (v is String or v is StringName) or String(v).contains("."):
		return -1
	var s := String(v)
	if slots.has(StringName(s)):
		return slots[StringName(s)]
	if slots.has(StringName(s.substr(1))):
		return slots[StringName(s.substr(1))]
	return -1
