library(RandomWalker)

# The issue's power summaries use the raw, two-sided FFT in step order.
signals <- data.frame(walk_number = rep(c("a", "b", "c"), each = 4),
                      step_number = rep(1:4, 3),
                      y = c(1, 2, 0, -1, 0, 1, 1, 0, 2, 0, 2, 0))
spectra <- drw_spectral_summary(signals[12:1, ])
coefficients <- t(vapply(split(signals$y, signals$walk_number), stats::fft, complex(4)))
power <- Mod(coefficients)^2 / 4
stopifnot(isTRUE(all.equal(spectra$mean_power, colMeans(power))),
          isTRUE(all.equal(spectra$cov_power, stats::cov(power))))

# Coefficient covariance retains phase and conjugates the second frequency.
centered <- scale(coefficients, scale = FALSE)
expected_cov <- Reduce(`+`, lapply(1:3, function(i) {
  outer(centered[i, ], Conj(centered[i, ]))
})) / 2
stopifnot(isTRUE(all.equal(spectra$coefficients, coefficients)),
          isTRUE(all.equal(spectra$cov_coefficients, expected_cov)))

# A selected axis is analyzed without mixing dimensions or grouping variables.
set.seed(344)
walks <- damped_random_walk(2, 7, .dimensions = 3)
selected <- drw_spectral_summary(dplyr::group_by(walks, step_number), .axis = "z")
stopifnot(isTRUE(all.equal(selected$coefficients["1", ], stats::fft(walks$z[1:7]))))

# Empirical per-bin false-alarm probabilities count ties and the observed series.
observed <- c(2, 0, 2, 0)
test <- drw_spectral_summary(signals, .observed = observed)
stopifnot(isTRUE(all.equal(test$false_alarm_probability, c(0.5, 1, 0.5, 1))))

# Changing units must preserve ranks even when squaring would underflow.
tiny <- drw_spectral_summary(transform(signals, y = y * 1e-200),
                             .observed = observed * 1e-200)
stopifnot(identical(tiny$false_alarm_probability, test$false_alarm_probability))

# Covariance needs replicated walks on one complete, regular step grid.
bad_inputs <- list(
  list(signals[1:4, ]), list(signals[-1, ]), list(rbind(signals, signals[1, ])),
  list(transform(signals, step_number = step_number^2)),
  list(transform(signals, step_number = step_number + (walk_number == "a"))),
  list(transform(signals, walk_number = NA)), list(transform(signals, y = Inf)),
  list(signals["y"]), list(signals, .axis = "x"),
  list(signals, .observed = 1:3), list(signals, .observed = c(1:3, NA))
)
for (args in bad_inputs) {
  error <- tryCatch(do.call(drw_spectral_summary, args), error = identity)
  stopifnot(inherits(error, "rlang_error"))
}
