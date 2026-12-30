extends RefCounted
class_name Maths

static func get_prime_count(num: int) -> int:
	var total: int = 0

	for n in range(2, num):
		var is_prime := true

		for j in range(2, int(sqrt(n)) + 1):
			if n % j == 0:
				is_prime = false
				break

		if is_prime:
			total += n

	return total
