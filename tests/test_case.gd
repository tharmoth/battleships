## Base class for tests: extend it, write methods named test_*, use the checks below.
class_name TestCase
extends RefCounted

var failures: Array[String] = []
var current := ""


func check(cond: bool, msg: String = "check failed") -> bool:
	if not cond:
		failures.append("%s: %s" % [current, msg])
	return cond


func check_eq(a, b, msg: String = "") -> bool:
	if a != b:
		failures.append("%s: expected %s, got %s %s" % [current, str(b), str(a), msg])
		return false
	return true


func check_near(a: float, b: float, eps: float, msg: String = "") -> bool:
	if absf(a - b) > eps:
		failures.append("%s: expected %s ~ %s (eps %s) %s" % [current, str(a), str(b), str(eps), msg])
		return false
	return true
