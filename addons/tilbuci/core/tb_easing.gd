# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciEasing
extends RefCounted
## Maps TilBuci/Actuate easing names to Godot Tween transitions.
##
## Names use the "family.mode" form (linear, bounce.out, quint.inout...).
## Unknown names fall back to linear/in-out instead of failing.


static func transition(easing_name: String) -> int:
	var family := easing_name.get_slice(".", 0).to_lower()
	match family:
		"quad":
			return Tween.TRANS_QUAD
		"cubic":
			return Tween.TRANS_CUBIC
		"quart":
			return Tween.TRANS_QUART
		"quint":
			return Tween.TRANS_QUINT
		"sine":
			return Tween.TRANS_SINE
		"expo":
			return Tween.TRANS_EXPO
		"circ", "circular":
			return Tween.TRANS_CIRC
		"elastic":
			return Tween.TRANS_ELASTIC
		"back":
			return Tween.TRANS_BACK
		"bounce":
			return Tween.TRANS_BOUNCE
		_:
			return Tween.TRANS_LINEAR


## Named "ease_type" because plain "ease" collides with Godot's global ease().
static func ease_type(easing_name: String) -> int:
	if not easing_name.contains("."):
		return Tween.EASE_IN_OUT
	var mode := easing_name.get_slice(".", 1).to_lower()
	match mode:
		"in":
			return Tween.EASE_IN
		"out":
			return Tween.EASE_OUT
		"outin", "outinout":
			return Tween.EASE_OUT_IN
		_:
			return Tween.EASE_IN_OUT


static func apply(tween: Tween, easing_name: String) -> Tween:
	if tween == null:
		return null
	tween.set_trans(transition(easing_name))
	tween.set_ease(ease_type(easing_name))
	return tween


static func is_known(easing_name: String) -> bool:
	return easing_name.get_slice(".", 0).to_lower() in [
		"linear", "quad", "cubic", "quart", "quint", "sine", "expo",
		"circ", "circular", "elastic", "back", "bounce",
	]
