# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciActionsDebug
extends RefCounted
## Debug plugin actions (trace and friends).
##
## They are registered on the core engine regardless of the movie's plugins
## section, so exported movies that keep a trace call still write to the Godot
## output console.

var engine


func _init(engine_ref) -> void:
	engine = engine_ref


func register() -> void:
	var map := {
		"trace": "action_trace",
	}
	for action_name in map:
		engine.handlers[action_name] = Callable(self, String(map[action_name]))


## Mirrors DebugPlugin.acTrace: every parameter is parsed like parseString and
## written to the Godot output console. Always returns true.
func action_trace(params: Array, _events: Dictionary) -> bool:
	for param in params:
		var text: String = engine.resolve_string(param)
		print("[TilBuci][trace] ", text)
	return true
