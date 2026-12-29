library(RandomWalker)

# With no innovations the issue's recurrence halves the state on each step.
decay <- damped_random_walk(1, 4, .tau = 2, .sigma = 0,
                            .delta_time = 2 * log(2), .initial_value = 8)
stopifnot(isTRUE(all.equal(decay$y, c(8, 4, 2, 1))))

# Compare every simulated axis with an independent implementation of #344.
for (dimensions in 1:3) {
  axes <- switch(dimensions, "y", c("x", "y"), c("x", "y", "z"))
  set.seed(344)
  walks <- damped_random_walk(2, 7, 3, 0.8, 0.5, -2, dimensions)
  stopifnot(
    inherits(walks, "tbl_df"), !inherits(walks, "grouped_df"),
    identical(intersect(names(walks), c("x", "y", "z")), axes),
    identical(walks$walk_number, factor(rep(1:2, each = 7))),
    identical(walks$step_number, rep(1:7, 2))
  )
  set.seed(344)
  phi <- exp(-0.5 / 3)
  for (id in 1:2) {
    for (axis in axes) {
      eps <- stats::rnorm(6, sd = 0.8 * sqrt(1 - phi^2))
      path <- -2
      for (i in 1:6) path[i + 1L] <- phi * path[i] + eps[i]
      stopifnot(isTRUE(all.equal(walks[[axis]][walks$walk_number == id], path)))
    }
  }
}

# A one-observation walk contains only the starting state and consumes no RNG.
set.seed(344)
before <- .Random.seed
starts <- damped_random_walk(2, 1, .initial_value = -3, .dimensions = 2)
stopifnot(identical(starts$x, c(-3, -3)), identical(starts$y, starts$x),
          identical(.Random.seed, before))

# Long damping times must not round a nonzero innovation scale to zero.
set.seed(344)
slow <- damped_random_walk(1, 2, .tau = 1e20)
set.seed(344)
stopifnot(isTRUE(all.equal(slow$y[2] * 1e10, stats::rnorm(1) * sqrt(2))))

# The variance ratio may underflow while the innovation SD is still finite.
set.seed(344)
extreme <- damped_random_walk(1, 2, .tau = 1e100, .delta_time = 1e-300, .sigma = 1e200)
set.seed(344)
stopifnot(isTRUE(all.equal(extreme$y[2], stats::rnorm(1) * sqrt(2))))

# The five cumulative features restart at each walk and use the generated states.
for (walk in split(walks, walks$walk_number)) {
  for (axis in c("x", "y", "z")) {
    values <- walk[[axis]]
    expected <- list(
      sum = -2 + cumsum(values), prod = -2 * cumprod(1 + values),
      min = -2 + cummin(values), max = -2 + cummax(values),
      mean = -2 + cumsum(values) / seq_along(values)
    )
    for (stat in names(expected)) {
      actual <- walk[[paste("cum", stat, axis, sep = "_")]]
      stopifnot(isTRUE(all.equal(actual, expected[[stat]])))
    }
  }
}

# Initialize the product before an unscaled product would overflow.
for (start in c(0, 1e-200)) {
  set.seed(344)
  big <- damped_random_walk(1, 3, .sigma = 1e200, .initial_value = start)
  expected <- Reduce(`*`, 1 + big$y, init = start, accumulate = TRUE)[-1]
  stopifnot(is.infinite(cumprod(1 + big$y)[3]), all(is.finite(expected)),
            isTRUE(all.equal(big$cum_prod_y, expected)))
}

# The generator reports the simulation parameters used by downstream helpers.
stopifnot(
  identical(attr(walks, "fns"), "damped_random_walk"),
  identical(attr(walks, "n"), 7L), identical(attr(walks, "periods"), 7L),
  identical(attr(walks, "num_walks"), 2L), identical(attr(walks, "dimensions"), 3L),
  attr(walks, "tau") == 3, attr(walks, "sigma") == 0.8,
  attr(walks, "delta_time") == 0.5, attr(walks, "initial_value") == -2
)

# Invalid parameters are rejected before any draws.
invalid <- list(.num_walks = 1.5, .n = 0, .tau = 0, .sigma = -1, .delta_time = Inf,
                .initial_value = NA_real_, .dimensions = 4, .tau = c(1, 2))
set.seed(344)
before <- .Random.seed
for (i in seq_along(invalid)) {
  error <- tryCatch(do.call(damped_random_walk, invalid[i]), error = identity)
  stopifnot(inherits(error, "error"),
            grepl(names(invalid)[i], conditionMessage(error), fixed = TRUE),
            identical(before, .Random.seed))
}

# Separate batches must reproduce both values and final RNG state.
for (dimensions in 1:3) {
  generate <- function(n) damped_random_walk(n, 5, .initial_value = 2,
                                             .dimensions = dimensions)
  set.seed(344)
  direct <- generate(5)
  after <- .Random.seed
  set.seed(344)
  batches <- dplyr::bind_rows(generate(2), generate(3))
  stopifnot(identical(.Random.seed, after))
  for (column in setdiff(names(direct), "walk_number")) {
    stopifnot(identical(direct[[column]], batches[[column]]))
  }
}

# Scaling the target with the stationary SD leaves the adaptive budget unchanged.
set.seed(344)
pilot <- damped_random_walk(4, 4)
pilot_sd <- stats::sd(pilot$y[pilot$step_number == 4])
budget <- ceiling(1.2 * (pilot_sd / 0.3)^2)
for (magnitude in c(1e-170, 1e160)) {
  set.seed(344)
  adaptive <- adaptive_walk(damped_random_walk, .n = 4, .pilot_walks = 4,
                            .sigma = magnitude, .se_target = 0.3 * magnitude)
  stopifnot(attr(adaptive, "adaptive_n_walks") == budget,
            isTRUE(all.equal(attr(adaptive, "estimated_se") / magnitude,
                             pilot_sd / sqrt(budget))))
}
