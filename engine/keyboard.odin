package engine

import k2 "../vendor/karl2d"

Keyboard_Key :: k2.Keyboard_Key
Keyboard_Modifier :: k2.Modifier

keyboard_key_went_down :: proc(key: Keyboard_Key) -> bool {
	return k2.key_went_down(key)
}

keyboard_key_went_up :: proc(key: Keyboard_Key) -> bool {
	return k2.key_went_up(key)
}

keyboard_key_is_held :: proc(key: Keyboard_Key) -> bool {
	return k2.key_is_held(key)
}

keyboard_get_held_modifiers :: proc() -> bit_set[Keyboard_Modifier] {
	return k2.get_held_modifiers()
}