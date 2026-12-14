extends RefCounted
## The live GameState autoload, looked up by path instead of by its global name.
##
## A bare `GameState` works when the game is launched from Godot. Summer's embedded runtime,
## though, can leave that global name bound to an instance it has already freed, and touching
## it then fails with "previously freed" and aborts the caller. That is how a screen came to
## draw its title and nothing else, how the town lost its camera, and how Continue read a
## good save and then restored nothing. The node under /root is healthy in both runtimes; only
## the NAME cannot be trusted.
##
## Screens shadow the name with a property that calls live(), so every `GameState.x` in the
## file keeps reading as before:
##
##     const GameStateRef := preload("res://scripts/game_state_ref.gd")
##     var GameState: Node:
##         get:
##             return GameStateRef.live()
##
## Static code, which has no instance to hang a property on, calls live() directly. The
## shadowing raises a SHADOWED_GLOBAL_IDENTIFIER warning per file, which is expected.
##
## Delete this, and the shadowing properties, once Summer's runtime keeps autoload names valid.


static func live() -> Node:
	## The autoload node, or null when there is no SceneTree or no autoload (an editor tool).
	var loop := Engine.get_main_loop()
	if not (loop is SceneTree):
		return null
	return (loop as SceneTree).root.get_node_or_null("GameState")
