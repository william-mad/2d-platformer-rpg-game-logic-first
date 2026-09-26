extends RefCounted
## Self-contained copy of the statistics tool's pure Welch t-test math.
## This gameplay module does not load or depend on the statistics UI.

const _LN_2PI := 1.8378770664093453
const _LANCZOS_G7: Array[float] = [
	0.99999999999980993, 676.5203681218851, -1259.1392167224028,
	771.32342877765313, -176.61502916214059, 12.507343278686905,
	-0.13857109526572012, 9.9843695780195716e-6, 1.5056327351493116e-7,
]


static func mean(values: Array) -> float:
	if values.is_empty():
		return NAN
	var total := 0.0
	for value in values:
		total += float(value)
	return total / float(values.size())


static func sample_variance(values: Array) -> float:
	var count := values.size()
	if count < 2:
		return 0.0
	var sample_mean := mean(values)
	var total := 0.0
	for value in values:
		var difference := float(value) - sample_mean
		total += difference * difference
	return total / float(count - 1)


static func sample_std_dev(values: Array) -> float:
	return sqrt(sample_variance(values))


## Welch's unequal-variance, two-sample t-test. Positive t means the current
## interaction window is above its active reference table.
static func welch_two_sample_t_test(
	reference_sample: Array,
	current_sample: Array
) -> Dictionary:
	var n_reference := reference_sample.size()
	var n_current := current_sample.size()
	var result := {
		"valid": false,
		"note": "",
		"t": NAN,
		"df": NAN,
		"p_two_tailed": NAN,
		"mean_reference": NAN,
		"mean_current": NAN,
		"mean_diff": NAN,
		"var_reference": NAN,
		"var_current": NAN,
		"se": NAN,
		"n_reference": n_reference,
		"n_current": n_current,
	}
	if n_reference < 2 or n_current < 2:
		result["note"] = "Both samples need at least 2 values each."
		return result

	var reference_mean := mean(reference_sample)
	var current_mean := mean(current_sample)
	var reference_variance := sample_variance(reference_sample)
	var current_variance := sample_variance(current_sample)
	var standard_error_squared := (
		reference_variance / float(n_reference)
		+ current_variance / float(n_current)
	)
	result["mean_reference"] = reference_mean
	result["mean_current"] = current_mean
	result["mean_diff"] = current_mean - reference_mean
	result["var_reference"] = reference_variance
	result["var_current"] = current_variance

	if standard_error_squared <= 0.0:
		result["valid"] = true
		result["df"] = INF
		result["se"] = 0.0
		if is_equal_approx(reference_mean, current_mean):
			result["t"] = 0.0
			result["p_two_tailed"] = 1.0
			result["note"] = "Both samples are constant with equal means."
		else:
			result["t"] = INF if current_mean > reference_mean else -INF
			result["p_two_tailed"] = 0.0
			result["note"] = "Both samples are constant with different means."
		return result

	var standard_error := sqrt(standard_error_squared)
	var t_value := (current_mean - reference_mean) / standard_error
	var degrees_denominator := (
		pow(reference_variance / float(n_reference), 2.0)
		/ float(n_reference - 1)
		+ pow(current_variance / float(n_current), 2.0)
		/ float(n_current - 1)
	)
	var degrees_freedom := (
		standard_error_squared * standard_error_squared / degrees_denominator
		if degrees_denominator > 0.0
		else INF
	)
	result["valid"] = true
	result["t"] = t_value
	result["df"] = degrees_freedom
	result["se"] = standard_error
	result["p_two_tailed"] = two_tailed_p_value(t_value, degrees_freedom)
	return result


static func two_tailed_p_value(t_value: float, degrees_freedom: float) -> float:
	if is_nan(t_value) or is_nan(degrees_freedom) or degrees_freedom <= 0.0:
		return NAN
	var absolute_t := absf(t_value)
	if absolute_t == 0.0:
		return 1.0
	if is_inf(absolute_t):
		return 0.0
	var x := degrees_freedom / (degrees_freedom + absolute_t * absolute_t)
	return clampf(
		_regularized_incomplete_beta(degrees_freedom * 0.5, 0.5, x),
		0.0,
		1.0
	)


static func _regularized_incomplete_beta(a: float, b: float, x: float) -> float:
	if x <= 0.0:
		return 0.0
	if x >= 1.0:
		return 1.0
	var log_front := (
		_ln_gamma(a + b) - _ln_gamma(a) - _ln_gamma(b)
		+ a * log(x) + b * log(1.0 - x)
	)
	var front := exp(log_front)
	if x < (a + 1.0) / (a + b + 2.0):
		return front * _beta_continued_fraction(a, b, x) / a
	return 1.0 - front * _beta_continued_fraction(b, a, 1.0 - x) / b


static func _ln_gamma(z: float) -> float:
	if z < 0.5:
		return log(PI / sin(PI * z)) - _ln_gamma(1.0 - z)
	var shifted := z - 1.0
	var sum := _LANCZOS_G7[0]
	for index in range(1, 9):
		sum += _LANCZOS_G7[index] / (shifted + float(index))
	var t := shifted + 7.5
	return 0.5 * _LN_2PI + (shifted + 0.5) * log(t) - t + log(sum)


static func _beta_continued_fraction(a: float, b: float, x: float) -> float:
	const MAX_ITERATIONS := 200
	const EPSILON := 3e-15
	const FLOOR_VALUE := 1e-300
	var qab := a + b
	var qap := a + 1.0
	var qam := a - 1.0
	var c := 1.0
	var d := 1.0 - qab * x / qap
	if absf(d) < FLOOR_VALUE:
		d = FLOOR_VALUE
	d = 1.0 / d
	var fraction := d
	for m in range(1, MAX_ITERATIONS + 1):
		var m_float := float(m)
		var m_twice := 2.0 * m_float
		var coefficient := (
			m_float * (b - m_float) * x
			/ ((qam + m_twice) * (a + m_twice))
		)
		d = 1.0 + coefficient * d
		if absf(d) < FLOOR_VALUE:
			d = FLOOR_VALUE
		c = 1.0 + coefficient / c
		if absf(c) < FLOOR_VALUE:
			c = FLOOR_VALUE
		d = 1.0 / d
		fraction *= d * c
		coefficient = (
			-(a + m_float) * (qab + m_float) * x
			/ ((a + m_twice) * (qap + m_twice))
		)
		d = 1.0 + coefficient * d
		if absf(d) < FLOOR_VALUE:
			d = FLOOR_VALUE
		c = 1.0 + coefficient / c
		if absf(c) < FLOOR_VALUE:
			c = FLOOR_VALUE
		d = 1.0 / d
		var delta := d * c
		fraction *= delta
		if absf(delta - 1.0) < EPSILON:
			break
	return fraction
