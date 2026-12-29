library(RandomWalker)

# With dt = 1/2 the factors decay by 1/2 and 1/4. The shared inputs
# are 1 and 1/4, giving final factor values of 3/4 and 1/2.
path <- volterra_cir_walk(1, 3, .v0 = 1, .theta = 3, .kappa = 1, .xi = 0,
                          .weights = c(0.5, 1), .rates = 2 * log(c(2, 4)))
stopifnot(isTRUE(all.equal(path$y, c(1, 2.5, 1.875))))

# A negative shock crosses zero. Both schemes use zero diffusion on the
# next step, while retaining the negative factors with different decays.
set.seed(347)
shock <- 10 * stats::rnorm(1)
stopifnot(1 + shock < 0)
for (scheme in c("cir_trunc", "euler")) {
  set.seed(347)
  simulated <- volterra_cir_walk(1, 3, .t_max = 2, .v0 = 1, .kappa = 0,
                                 .xi = 10, .weights = c(0.25, 0.75),
                                 .rates = c(0.5, 0.75), .scheme = scheme)
  expected <- if (scheme == "cir_trunc") {
    c(1, 0, max(0, 1 + shock * (0.25 * exp(-0.5) + 0.75 * exp(-0.75))))
  } else {
    c(1, 1 + shock, 1 + shock * (0.25 * 0.5 + 0.75 * 0.25))
  }
  stopifnot(isTRUE(all.equal(simulated$y, expected)))
}

# On a two-point grid, each axis takes exactly one independent draw.
# Check ordering, integration and batch equivalence for every dimension.
for (dimensions in 1:3) {
  axes <- switch(dimensions, "y", c("x", "y"), c("x", "y", "z"))
  generate <- function(n) volterra_cir_walk(n, 2, .t_max = 0.25, .v0 = 1,
                                            .theta = 0, .xi = 3,
                                            .dimensions = dimensions)
  set.seed(347)
  direct <- generate(5)
  after <- .Random.seed
  stopifnot(inherits(direct, "tbl_df"), !inherits(direct, "grouped_df"),
            identical(intersect(names(direct), c("x", "y", "z")), axes),
            identical(direct$walk_number, factor(rep(1:5, each = 2))),
            identical(direct$step_number, rep(1:2, 5)))
  set.seed(347)
  for (id in 1:5) {
    rows <- direct$walk_number == id
    for (axis in axes) {
      expected <- c(1, max(0, 0.5 + 1.5 * stats::rnorm(1)))
      key <- if (dimensions == 1) "integrated_var" else paste0("integrated_var_", axis)
      stopifnot(isTRUE(all.equal(direct[[axis]][rows], expected)),
                isTRUE(all.equal(direct[[key]][rows], cumsum(expected * 0.25))))
    }
  }
  stopifnot(identical(.Random.seed, after))
  set.seed(347)
  batches <- dplyr::bind_rows(generate(2), generate(3))
  stopifnot(identical(.Random.seed, after))
  for (column in setdiff(names(direct), "walk_number")) {
    stopifnot(identical(direct[[column]], batches[[column]]))
  }
}

# Negative Euler observations make no contribution to integrated variance.
stopifnot(isTRUE(all.equal(simulated$integrated_var, cumsum(pmax(simulated$y, 0)))))

# The cumulative offset is independent of the starting variance.
set.seed(347)
walks <- volterra_cir_walk(2, 7, .v0 = 0.25, .initial_value = -2, .dimensions = 3)
for (walk in split(walks, walks$walk_number)) {
  for (axis in c("x", "y", "z")) {
    values <- walk[[axis]]
    expected <- list(
      sum = -2 + cumsum(values), prod = -2 * cumprod(1 + values),
      min = -2 + cummin(values), max = -2 + cummax(values),
      mean = -2 + cumsum(values) / seq_along(values)
    )
    stopifnot(values[1] == 0.25)
    for (stat in names(expected)) {
      actual <- walk[[paste("cum", stat, axis, sep = "_")]]
      stopifnot(isTRUE(all.equal(actual, expected[[stat]])))
    }
  }
}

# Applying the initial value after the accumulation would overflow.
large <- volterra_cir_walk(1, 2, .v0 = 1e308, .kappa = 0, .xi = 0,
                           .initial_value = -1e308)
stopifnot(identical(large$cum_sum_y, c(0, 1e308)))
for (start in c(0, 1e-200)) {
  big <- volterra_cir_walk(1, 2, .v0 = 1e200, .kappa = 0, .xi = 0,
                           .initial_value = start)
  stopifnot(is.infinite(cumprod(1 + big$y)[2]),
            isTRUE(all.equal(big$cum_prod_y, c(start * 1e200, start * 1e200 * 1e200))))
}

# Reject bad model inputs before changing the random-number stream.
invalid <- list(.num_walks = 0, .num_walks = 1.5, .n = 1, .n = Inf, .n = 2.5,
                .t_max = 0, .t_max = 5e-324, .v0 = -1, .theta = NA_real_,
                .kappa = -1, .xi = c(1, 2), .initial_value = Inf,
                .dimensions = 4, .dimensions = "2", .scheme = "unknown",
                .weights = numeric(), .weights = c(0, 1), .weights = c(1, Inf),
                .rates = c(1, -1), .rates = matrix(1:2), .rates = 1)
set.seed(347)
before <- .Random.seed
for (i in seq_along(invalid)) {
  error <- tryCatch(do.call(volterra_cir_walk, invalid[i]), error = identity)
  stopifnot(inherits(error, "error"),
            grepl(names(invalid)[i], conditionMessage(error), fixed = TRUE),
            identical(before, .Random.seed))
}

# Model parameters and the derived grid travel with the returned tibble.
stopifnot(identical(attr(walks, "fns"), "volterra_cir_walk"),
          identical(attr(walks, "num_walks"), 2L),
          identical(attr(walks, "n"), 7L), identical(attr(walks, "periods"), 7L),
          identical(attr(walks, "dimensions"), 3L),
          identical(attr(walks, "scheme"), "cir_trunc"),
          identical(attr(walks, "weights"), c(0.5, 0.5)),
          identical(attr(walks, "rates"), c(2, 20)),
          attr(walks, "initial_value") == -2, attr(walks, "v0") == 0.25,
          attr(walks, "theta") == 0.04, attr(walks, "kappa") == 2,
          attr(walks, "xi") == 0.3, attr(walks, "t_max") == 1,
          attr(walks, "delta_time") == 1 / 6)

# Rescaling variances by m and the diffusion coefficient by sqrt(m)
# preserves the adaptive budget and scales the standard error by m.
set.seed(347)
pilot <- volterra_cir_walk(4, 5, .v0 = 1, .theta = 1, .xi = 1)
pilot_sd <- stats::sd(pilot$y[pilot$step_number == 5])
budget <- ceiling(1.2 * (pilot_sd / 0.2)^2)
for (m in c(1e-170, 1e160)) {
  set.seed(347)
  adaptive <- adaptive_walk(RandomWalker::volterra_cir_walk, .n = 5, .pilot_walks = 4,
                            .v0 = m, .theta = m, .xi = sqrt(m), .se_target = 0.2 * m)
  after <- .Random.seed
  stopifnot(attr(adaptive, "adaptive_n_walks") == budget,
            isTRUE(all.equal(attr(adaptive, "estimated_se") / m, pilot_sd / sqrt(budget))))
  set.seed(347)
  single <- volterra_cir_walk(budget, 5, .v0 = m, .theta = m, .xi = sqrt(m))
  stopifnot(identical(single$y, adaptive$y), identical(after, .Random.seed))
}
