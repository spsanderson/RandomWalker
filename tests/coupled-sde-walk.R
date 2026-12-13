library(RandomWalker)

exports <- getNamespaceExports("RandomWalker")
stopifnot("coupled_sde_walk is exported" = "coupled_sde_walk" %in% exports,
          "coupled_sde_walk is the only public SDE generator" = !"sde_walk" %in% exports)

# Deterministic mean reversion evaluates drift at the current position.
deterministic <- coupled_sde_walk(
  .num_walks = 1, .n_coarse = 3, .delta_time = 0.5, .initial_value = 4,
  .drift_fn = function(x) -x, .diff_fn = function(x) 0
)
stopifnot(identical(deterministic$y, 4 * 0.75^(2 * (0:3))),
          identical(deterministic$y_coarse, c(4, 2, 1, 0.5)),
          identical(deterministic$step_number, 1:4))

# Replay the issue prototype with state-dependent drift and diffusion.
set.seed(335)
fine_dt <- 0.125 / 2
fine_noise <- stats::rnorm(8, sd = sqrt(fine_dt))
expected_fine <- expected_coarse <- 2
for (step in 1:8) {
  current <- expected_fine[step]
  expected_fine[step + 1L] <- current - 0.5 * (current - 1) * fine_dt +
    0.2 * sqrt(pmax(current, 1e-6)) * fine_noise[step]
}
for (step in 1:4) {
  current <- expected_coarse[step]
  noise <- fine_noise[2L * step - 1L] + fine_noise[2L * step]
  expected_coarse[step + 1L] <- current - 0.5 * (current - 1) * 0.125 +
    0.2 * sqrt(pmax(current, 1e-6)) * noise
}
expected_rng <- .Random.seed

set.seed(335)
paired <- coupled_sde_walk(1, 4, .delta_time = 0.125, .initial_value = 2)
stopifnot(identical(paired$step_number, 1:5),
          identical(paired$y, expected_fine[c(1, 3, 5, 7, 9)]),
          identical(paired$y_coarse, expected_coarse),
          identical(paired$ml_diff, paired$y - paired$y_coarse),
          identical(.Random.seed, expected_rng))

# Walk-major draws preserve all paths and the RNG state across batches.
for (dimensions in 1:3) {
  axes <- list("y", c("x", "y"), c("x", "y", "z"))[[dimensions]]
  set.seed(336)
  combined <- coupled_sde_walk(5, 6, .dimensions = dimensions)
  combined_rng <- .Random.seed
  set.seed(336)
  first <- coupled_sde_walk(2, 6, .dimensions = dimensions)
  second <- coupled_sde_walk(3, 6, .dimensions = dimensions)
  stopifnot(
    identical(names(combined)[seq_along(axes) + 2L], axes),
    identical(combined$walk_number, factor(rep(1:5, each = 7))),
    identical(combined$step_number, rep(1:7, 5)),
    identical(.Random.seed, combined_rng)
  )
  for (column in setdiff(names(combined), "walk_number")) {
    stopifnot(identical(combined[[column]], c(first[[column]], second[[column]])))
  }
  if (dimensions > 1L) {
    stopifnot(!identical(combined$x, combined$y))
  }
  for (axis in axes) {
    coarse <- combined[[paste0(axis, "_coarse")]]
    difference <- if (dimensions == 1L) "ml_diff" else paste0("ml_diff_", axis)
    stopifnot(is.numeric(coarse),
              identical(combined[[difference]], combined[[axis]] - coarse))
  }
}

# Cumulative summaries use the raw positions and reset at each walk.
walks <- coupled_sde_walk(2, 6, .initial_value = 3, .dimensions = 3)
stopifnot(inherits(walks, "tbl_df"), !dplyr::is_grouped_df(walks))
for (walk in split(walks, walks$walk_number)) {
  for (axis in c("x", "y", "z")) {
    values <- walk[[axis]]
    stopifnot(
      values[1L] == 3,
      identical(walk[[paste0("cum_sum_", axis)]], 3 + cumsum(values)),
      identical(walk[[paste0("cum_prod_", axis)]], 3 * cumprod(1 + values)),
      identical(walk[[paste0("cum_min_", axis)]], 3 + cummin(values)),
      identical(walk[[paste0("cum_max_", axis)]], 3 + cummax(values)),
      isTRUE(all.equal(walk[[paste0("cum_mean_", axis)]],
                       3 + cumsum(values) / seq_along(values)))
    )
  }
}

# A zero-initialized product stays zero after the unscaled product overflows.
long_walk <- coupled_sde_walk(1, 300, .delta_time = 1, .initial_value = 0,
                             .drift_fn = function(x) 1, .diff_fn = function(x) 0)
stopifnot(identical(long_walk$y, as.numeric(0:300)),
          is.infinite(tail(cumprod(1 + long_walk$y), 1L)),
          identical(long_walk$cum_prod_y, rep(0, 301)))

expect_argument_error <- function(expr, argument) {
  message <- tryCatch(force(expr), error = conditionMessage)
  stopifnot("error names the invalid argument" =
              is.character(message) && grepl(argument, message, fixed = TRUE))
}

# Invalid static arguments are rejected before drawing increments.
set.seed(337)
unchanged_rng <- .Random.seed
expect_argument_error(coupled_sde_walk(1, 1.5), ".n_coarse")
expect_argument_error(coupled_sde_walk(.num_walks = NA_real_), ".num_walks")
expect_argument_error(coupled_sde_walk(.delta_time = 0), ".delta_time")
expect_argument_error(coupled_sde_walk(.initial_value = Inf), ".initial_value")
expect_argument_error(coupled_sde_walk(.dimensions = 2.5), ".dimensions")
expect_argument_error(coupled_sde_walk(.drift_fn = 0), ".drift_fn")
expect_argument_error(coupled_sde_walk(.diff_fn = NULL), ".diff_fn")
expect_argument_error(coupled_sde_walk(1, 2^30), ".n_coarse")
expect_argument_error(coupled_sde_walk(1, 1, .delta_time = 2^-1074), ".delta_time")
stopifnot(identical(.Random.seed, unchanged_rng))

# Coefficients must be finite real scalars at every visited state.
expect_argument_error(coupled_sde_walk(1, 2, .delta_time = 1, .initial_value = 0,
                                      .drift_fn = function(x) if (x < 0.5) 1 else Inf,
                                      .diff_fn = function(x) 0), ".drift_fn")
expect_argument_error(coupled_sde_walk(1, 1, .diff_fn = function(x) c(0, 1)), ".diff_fn")

# Generator metadata describes the simulated grid and supports package summaries.
walks <- coupled_sde_walk(2, 3, .delta_time = 0.125, .initial_value = 2, .dimensions = 2)
stopifnot(identical(attr(walks, "n"), 3L),
          identical(attr(walks, "num_walks"), 2L),
          identical(attr(walks, "periods"), 4L),
          identical(attr(walks, "dimensions"), 2L),
          identical(attr(walks, "delta_time"), 0.125),
          identical(attr(walks, "initial_value"), 2),
          identical(attr(walks, "fns"), "coupled_sde_walk"),
          nrow(summarize_walks(walks, y, walk_number)) == 2L)
