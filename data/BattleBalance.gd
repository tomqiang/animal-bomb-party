class_name BattleBalance
## Single source of truth for battle pacing.  Modes ask this file for numbers
## instead of scattering caps, drop rates, and fuse times through gameplay code.

const BASE_MOVE_SPEED: float = 360.0
const SPEED_PICKUP_STEP: float = 35.0

const ROUND_TIME_SECONDS: float = 90.0
const PARTY_ROUND_TIME_SECONDS: float = 75.0
const ROUNDS_TO_WIN: int = 2
const CLASSIC_BOMB_FUSE_SECONDS: float = 2.40
const PARTY_BOMB_FUSE_SECONDS: float = 1.80
# Closing a whole ring is a major board-state change. Keep enough time between
# rings for both players to read the new routes and contest the centre.
const SUDDEN_DEATH_RING_SECONDS: float = 4.50
const SUDDEN_DEATH_WARNING_SECONDS: float = 3.00
const PARTY_BUBBLE_SECONDS: float = 2.50
const PARTY_BUBBLE_TOUCH_DISTANCE: float = 68.0
const PARTY_GUARD_HIT_STOP_SECONDS: float = 0.035
const PARTY_BUBBLE_HIT_STOP_SECONDS: float = 0.050
const PARTY_FINISH_HIT_STOP_SECONDS: float = 0.085
const MOONLIGHT_BOOST_SECONDS: float = 1.15
const MOONLIGHT_BOOST_COOLDOWN_SECONDS: float = 4.50
const MOONLIGHT_SPEED_MULTIPLIER: float = 1.28
const FLOWER_SUPPLY_FIRST_DELAY_SECONDS: float = 3.50
const FLOWER_SUPPLY_INTERVAL_SECONDS: float = 7.00
const MOON_BOMB_RANGE_BONUS: int = 2
const MOON_BOMB_FUSE_SECONDS: float = 1.45

const INITIAL_BOMBS: int = 1
const INITIAL_BLAST_RANGE: int = 2
const CLASSIC_MAX_BOMBS: int = 3
const PARTY_MAX_BOMBS: int = 4
const CLASSIC_MAX_BLAST_RANGE: int = 5
const PARTY_MAX_BLAST_RANGE: int = 6
const CLASSIC_MAX_SPEED_BONUS: float = 70.0
const PARTY_MAX_SPEED_BONUS: float = 105.0

const CAMPAIGN_PICKUP_DROP_CHANCE: float = 0.44
const CLASSIC_PICKUP_DROP_CHANCE: float = 0.35
const PARTY_PICKUP_DROP_CHANCE: float = 0.50
const CLASSIC_CRATE_TARGET: int = 24
const PARTY_CRATE_TARGET: int = 28

static func round_time_seconds(ruleset: int = 0) -> float:
	return PARTY_ROUND_TIME_SECONDS if uses_party_item_rules(ruleset) else ROUND_TIME_SECONDS

static func bomb_fuse_seconds(ruleset: int) -> float:
	return PARTY_BOMB_FUSE_SECONDS if uses_party_item_rules(ruleset) else CLASSIC_BOMB_FUSE_SECONDS

static func maximum_bombs(ruleset: int) -> int:
	return PARTY_MAX_BOMBS if uses_party_item_rules(ruleset) else CLASSIC_MAX_BOMBS

static func maximum_blast_range(ruleset: int) -> int:
	return PARTY_MAX_BLAST_RANGE if uses_party_item_rules(ruleset) else CLASSIC_MAX_BLAST_RANGE

static func maximum_speed_bonus(ruleset: int) -> float:
	return PARTY_MAX_SPEED_BONUS if uses_party_item_rules(ruleset) else CLASSIC_MAX_SPEED_BONUS

static func crate_target(ruleset: int) -> int:
	return PARTY_CRATE_TARGET if uses_party_item_rules(ruleset) else CLASSIC_CRATE_TARGET

static func pickup_drop_chance(ruleset: int) -> float:
	return PARTY_PICKUP_DROP_CHANCE if uses_party_item_rules(ruleset) else CLASSIC_PICKUP_DROP_CHANCE

static func roll_versus_pickup(ruleset: int, roll: float) -> String:
	# Classic keeps the readable three-item economy. Party uses a weighted pool:
	# basic growth is common, while disruptive tools are deliberately rarer.
	if not uses_party_item_rules(ruleset):
		if roll < 0.40:
			return "bomb"
		if roll < 0.80:
			return "range"
		return "speed"
	if roll < 0.25:
		return "bomb"
	if roll < 0.50:
		return "range"
	if roll < 0.60:
		return "speed"
	if roll < 0.72:
		return "shield"
	if roll < 0.82:
		return "kick"
	if roll < 0.90:
		return "remote"
	return "curse"

static func uses_party_item_rules(ruleset: int) -> bool:
	# Mirrors VersusCatalog.Ruleset.PARTY/SKILL without introducing a catalogue
	# dependency cycle: 0 is classic, every current non-zero ruleset is party-like.
	return ruleset != 0
