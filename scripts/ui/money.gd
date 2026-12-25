class_name Money
extends RefCounted


## 12500 -> "$12,500"
static func text(amount: int) -> String:
	var digits := str(amount)
	var out := ""
	while digits.length() > 3:
		out = "," + digits.right(3) + out
		digits = digits.left(-3)
	return "$" + digits + out
