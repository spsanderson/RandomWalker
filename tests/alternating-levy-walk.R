library(RandomWalker)

stopifnot("alternating_levy_walk() must be exported" =
            "alternating_levy_walk" %in% getNamespaceExports("RandomWalker"))

# The issue's step recipe is reproducible for each axis and walk.
for (p_heavy in c(0, 0.35, 1)) {
  for (dimensions in 1:3) {
    axes <- switch(dimensions, "y", c("x", "y"), c("x", "y", "z"))
    set.seed(336)
    walks <- alternating_levy_walk(2, 7, .p_heavy = p_heavy, .scale = 2,
                                   .initial_value = 4, .dimensions = dimensions)

    set.seed(336)
    expected <- lapply(1:2, function(walk_id) {
      lapply(axes, function(axis) {
        alpha <- rep(1.8, 7)
        alpha[stats::runif(7) < p_heavy] <- 1.1
        step_length <- 2 * (1 - stats::runif(7))^(-1 / alpha)
        sample(c(-1, 1), 7, replace = TRUE) * step_length
      })
    })
    stopifnot(
      inherits(walks, "tbl_df"), !inherits(walks, "grouped_df"),
      identical(intersect(names(walks), c("x", "y", "z")), axes),
      identical(walks$walk_number, factor(rep(1:2, each = 7))),
      identical(walks$step_number, rep(1:7, 2))
    )
    for (axis in seq_along(axes)) {
      stopifnot(identical(walks[[axes[axis]]], c(expected[[1]][[axis]], expected[[2]][[axis]])))
    }
  }
}

# Cumulative statistics restart for each walk and use untouched step values.
set.seed(336)
walks <- alternating_levy_walk(3, 5, .initial_value = 2, .dimensions = 3)
for (walk_id in 1:3) {
  walk <- walks[walks$walk_number == walk_id, ]
  for (axis in c("x", "y", "z")) {
    step <- walk[[axis]]
    expected <- list(
      sum = 2 + cumsum(step), prod = 2 * cumprod(1 + step),
      min = 2 + cummin(step), max = 2 + cummax(step),
      mean = 2 + cumsum(step) / seq_along(step)
    )
    for (stat in names(expected)) {
      column <- paste("cum", stat, axis, sep = "_")
      stopifnot(isTRUE(all.equal(walk[[column]], expected[[stat]])))
    }
  }
}

# A zero starting product remains zero beyond floating-point overflow.
set.seed(336)
large <- alternating_levy_walk(1, 5, .scale = 1e200, .dimensions = 2)
stopifnot(is.infinite(cumprod(1 + large$x)[2]),
          identical(large$cum_prod_x, numeric(5)),
          identical(large$cum_prod_y, numeric(5)))

# A small nonzero starting value can keep the running product representable.
set.seed(336)
scaled_product <- alternating_levy_walk(1, 2, .scale = 1e200, .initial_value = 1e-200)
first_product <- 1e-200 * (1 + scaled_product$y[1])
expected_products <- c(first_product, first_product * (1 + scaled_product$y[2]))
stopifnot(is.infinite(cumprod(1 + scaled_product$y)[2]),
          isTRUE(all.equal(scaled_product$cum_prod_y, expected_products)))

# Consecutive batches consume exactly the same random stream as one call.
for (dimensions in 1:3) {
  generate <- function(n) {
    alternating_levy_walk(n, 9, .p_heavy = 0.3, .initial_value = 2,
                          .dimensions = dimensions)
  }
  set.seed(336)
  direct <- generate(5)
  direct_seed <- .Random.seed
  set.seed(336)
  batches <- dplyr::bind_rows(generate(2), generate(3))
  stopifnot(identical(.Random.seed, direct_seed))
  for (column in setdiff(names(direct), "walk_number")) {
    stopifnot(identical(direct[[column]], batches[[column]]))
  }
}

# Report the earliest outside position on any axis without dropping steps.
set.seed(336)
unbounded <- alternating_levy_walk(4, 10, .initial_value = 2, .dimensions = 3)
bounds <- c(-3, 5)
set.seed(336)
bounded <- alternating_levy_walk(4, 10, .initial_value = 2, .dimensions = 3,
                                 .domain_bounds = bounds)
stopifnot(!"first_exit_step" %in% names(unbounded))
for (column in names(unbounded)) {
  stopifnot(identical(bounded[[column]], unbounded[[column]]))
}
for (walk_id in 1:4) {
  walk <- bounded[bounded$walk_number == walk_id, ]
  positions <- cbind(walk$cum_sum_x, walk$cum_sum_y, walk$cum_sum_z)
  outside <- which(rowSums(positions < bounds[1] | positions > bounds[2]) > 0)
  stopifnot(identical(walk$first_exit_step, rep(outside[1], 10)))
}

# The displacements can overflow a zero-based sum even while the path stays inside.
set.seed(16)
large_path <- alternating_levy_walk(1, 2, .scale = 8e307, .initial_value = 1.6e308,
                                   .domain_bounds = c(-1.6e308, 1.6e308))
expected_positions <- (1.6 + cumsum(large_path$y / 1e308)) * 1e308
stopifnot(is.infinite(cumsum(large_path$y)[2]),
          isTRUE(all.equal(large_path$cum_sum_y, expected_positions)),
          identical(large_path$first_exit_step, rep(NA_integer_, 2)))

# Positions exactly on either boundary are inside the domain.
set.seed(336)
edge <- alternating_levy_walk(2, 1)$y
set.seed(336)
on_boundary <- alternating_levy_walk(2, 1, .domain_bounds = range(c(0, edge)))
stopifnot(identical(on_boundary$first_exit_step, rep(NA_integer_, 2)))

# Exit tracking requires the walk to start inside or on the closed interval.
set.seed(1)
rng_before <- .Random.seed
for (initial_value in c(-2, 2)) {
  error <- tryCatch(alternating_levy_walk(1, 1, .initial_value = initial_value,
                                         .domain_bounds = c(-1, 1)), error = identity)
  stopifnot(inherits(error, "error"),
            grepl(".initial_value must lie within .domain_bounds", conditionMessage(error),
                  fixed = TRUE),
            identical(.Random.seed, rng_before))
}
for (initial_value in c(-1, 1)) {
  edge_walk <- alternating_levy_walk(1, 1, .initial_value = initial_value,
                                    .domain_bounds = c(-1, 1))
  stopifnot(nrow(edge_walk) == 1L)
}

# Invalid parameters fail before any random draws.
invalid <- list(
  .num_walks = list(0, 1.5, .Machine$integer.max + 1),
  .n = list(NA_real_, Inf, c(1, 2)),
  .alpha_base = list(0, NA_real_),
  .alpha_heavy = list(-1, 2),
  .p_heavy = list(-0.01, 1.01, NaN),
  .scale = list(0, Inf),
  .initial_value = list(NA_real_, "0"),
  .dimensions = list(0, 4, "2", c(1, 2)),
  .domain_bounds = list(1, c(1, 1), c(1, -1), c(-Inf, 1), c("0", "1"))
)
set.seed(336)
rng_before <- .Random.seed
for (argument in names(invalid)) {
  for (value in invalid[[argument]]) {
    args <- list(.num_walks = 1, .n = 2)
    args[argument] <- list(value)
    error <- tryCatch(do.call(alternating_levy_walk, args), error = identity)
    stopifnot(inherits(error, "error"),
              grepl(argument, conditionMessage(error), fixed = TRUE),
              identical(.Random.seed, rng_before))
  }
}

# Standard generator metadata is available to package summaries.
set.seed(336)
walks <- alternating_levy_walk(2, 8, .initial_value = 1000, .dimensions = 2)
summary <- summarize_walks(walks, cum_sum_y, walk_number)
stopifnot(nrow(summary) == 2L, all(summary$fns == "alternating_levy_walk"),
          identical(summary$obs, rep(8L, 2)), identical(summary$dimensions, rep(2L, 2)))

# A small scale can keep a step representable even when its unscaled length overflows.
set.seed(336)
scaled <- alternating_levy_walk(1, 20, .alpha_base = 0.001, .p_heavy = 0,
                                .alpha_heavy = 0.001, .scale = 1e-300)
set.seed(336)
invisible(stats::runif(20))
log_lengths <- -log1p(-stats::runif(20)) / 0.001
rescued <- log_lengths > log(.Machine$double.xmax) &
  log_lengths + log(1e-300) < log(.Machine$double.xmax)
stopifnot(any(rescued),
          isTRUE(all.equal(abs(scaled$y[rescued]), exp(log_lengths[rescued] + log(1e-300)))))
