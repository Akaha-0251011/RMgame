extends RefCounted

const BODY: Font = preload("res://assets/ui/fonts/body.tres")
const DISPLAY: Font = preload("res://assets/ui/fonts/display.tres")
const READOUT: Font = preload("res://assets/ui/fonts/readout.tres")

static func for_size(size: int) -> Font:
	return DISPLAY if size >= 20 else BODY
