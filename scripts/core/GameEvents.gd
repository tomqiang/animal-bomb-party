extends Node
## Cross-system events. Systems publish here instead of depending on each other.

signal actor_defeated(actor: Node)
signal crate_destroyed(cell: Vector2i)
signal pickup_collected(player: Node, pickup_kind: String)
signal round_finished(players_win: bool)
