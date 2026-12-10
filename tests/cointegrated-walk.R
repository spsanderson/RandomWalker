library(RandomWalker)

stopifnot(all(c("cointegrated_walk", "add_event_gates") %in%
                getNamespaceExports("RandomWalker")))

# A one-step walk starts at the trend's initial value and can close its gate.
first <- cointegrated_walk(2, 1, .trend_sd = 0, .ar_sd = 0,
                           .event_prob = 1, .event_scale = 0, .initial_value = 4)
stopifnot(
  inherits(first, "tbl_df"),
  identical(first$walk_number, factor(1:2)),
  identical(first$step_number, c(1L, 1L)),
  all(first$trend == 4), all(first$residual_y == 0), all(first$event_gate),
  all(first$y == 0), all(first$cum_sum_y == 4), all(first$cum_prod_y == 4)
)

# The scale is the active multiplier. Disabling the event uses a multiplier of one.
level <- data.frame(walk_number = factor(1), step_number = 1L, y = 8)
generator_args <- list(.num_walks = 1, .n = 1, .trend_sd = 0,
                       .ar_sd = 0, .initial_value = 8, .event_prob = 1)
stopifnot(
  identical(do.call(cointegrated_walk, generator_args)$y, 2),
  identical(add_event_gates(level, .event_prob = 1)$gated_y, 2)
)
for (scale in c(0, 0.25, 1)) {
  generated <- do.call(cointegrated_walk, c(generator_args, list(.event_scale = scale)))
  modified <- add_event_gates(level, .event_prob = 1, .event_scale = scale)
  stopifnot(identical(generated$y, scale * 8),
            identical(modified$event_multiplier, scale),
            identical(modified$gated_y, generated$y))
}

# Without residuals or gates, the one-dimensional ensemble is one shared path.
set.seed(324)
shared <- cointegrated_walk(3, 5, .ar_sd = 0, .event_prob = 0)
set.seed(324)
expected_trend <- cumsum(c(0, stats::rnorm(4, sd = 0.2)))
stopifnot(identical(shared$trend, rep(expected_trend, 3)),
          identical(shared$y, shared$trend))

# Check the AR(1) recursion and stationary initialization against direct draws.
set.seed(324)
residual <- cointegrated_walk(1, 8, .trend_sd = 0, .ar_phi = -0.6,
                              .ar_sd = 0.1, .event_prob = 0)
set.seed(324)
expected <- stats::rnorm(8, sd = 0.1)
expected[1] <- expected[1] / sqrt(1 - (-0.6)^2)
for (step in 2:8) {
  expected[step] <- expected[step] - 0.6 * expected[step - 1]
}
stopifnot(isTRUE(all.equal(residual$y, expected)),
          identical(residual$y, residual$residual_y), !any(residual$event_gate))

# Reuse the pilot trend in 1D. Multidimensional walks draw their own trends.
for (dimensions in 1:3) {
  axes <- switch(dimensions, "y", c("x", "y"), c("x", "y", "z"))
  generate <- function(walks, trend = NULL) {
    cointegrated_walk(walks, 10, .event_prob = 0.5, .initial_value = 2,
                      .dimensions = dimensions, .trend = trend)
  }
  set.seed(99)
  direct <- generate(5)
  direct_seed <- .Random.seed
  set.seed(99)
  pilot <- generate(2)
  trend <- if (dimensions == 1L) pilot$trend[seq_len(10)]
  batches <- dplyr::bind_rows(pilot, generate(3, trend))
  payload <- setdiff(names(direct), "walk_number")
  stopifnot(
    identical(direct_seed, .Random.seed),
    all(vapply(payload, function(col) identical(direct[[col]], batches[[col]]),
               logical(1))),
    identical(names(direct)[seq_along(axes) + 2L], axes),
    identical(direct$walk_number, factor(rep(1:5, each = 10))),
    identical(direct$step_number, rep(1:10, 5)),
    all(direct$trend[direct$step_number == 1] == 2),
    length(unique(direct$trend[direct$step_number == 2])) ==
      if (dimensions == 1L) 1L else 5L,
    length(unique(direct$residual_y[direct$step_number == 1])) == 5L,
    !dplyr::is_grouped_df(direct)
  )
  for (walk in split(direct, direct$walk_number)) {
    for (axis in axes) {
      v <- walk[[axis]]
      stopifnot(
        identical(v, (walk$trend + walk[[paste0("residual_", axis)]]) *
                    ifelse(walk$event_gate, 0.25, 1)),
        identical(walk[[paste0("cum_sum_", axis)]], 2 + cumsum(v)),
        identical(walk[[paste0("cum_prod_", axis)]], 2 * cumprod(1 + v)),
        identical(walk[[paste0("cum_min_", axis)]], 2 + cummin(v)),
        identical(walk[[paste0("cum_max_", axis)]], 2 + cummax(v)),
        identical(walk[[paste0("cum_mean_", axis)]], 2 + cmean(v))
      )
    }
  }
}
stopifnot(any(direct$residual_x != direct$residual_y),
          attr(direct, "fns") == "cointegrated_walk",
          attr(direct, "dimensions") == 3L, attr(direct, "periods") == 10L)

# A supplied trend is reused in any dimension without drawing random increments.
fixed_trend <- c(4, 2, 5)
set.seed(42)
before <- .Random.seed
fixed <- cointegrated_walk(2, 3, .ar_sd = 0, .event_prob = 0,
                           .dimensions = 3, .trend = fixed_trend)
stopifnot(identical(before, .Random.seed),
          identical(fixed$trend, rep(fixed_trend, 2)),
          identical(fixed$x, fixed$trend), identical(fixed$y, fixed$trend),
          identical(fixed$z, fixed$trend))

set.seed(91)
adaptive <- adaptive_walk(cointegrated_walk, .n = 3, .pilot_walks = 2,
                          .max_walks = 4, .se_target = 1e-8, .trend = fixed_trend)
adaptive_seed <- .Random.seed
set.seed(91)
direct <- cointegrated_walk(4, 3, .trend = fixed_trend)
stopifnot(identical(adaptive$y, direct$y), identical(adaptive_seed, .Random.seed))

# A zero initial product stays zero when cumprod() would overflow.
set.seed(325)
large <- cointegrated_walk(1, 20, .trend_sd = 1e100, .ar_sd = 0, .event_prob = 0)
stopifnot(any(is.infinite(cumprod(1 + large$y))), all(large$cum_prod_y == 0))

# Closed rows are zero even when an ungated level would be nonfinite.
set.seed(42)
limit <- .Machine$double.xmax
closed <- cointegrated_walk(1, 1, .trend_sd = 0, .ar_phi = 0,
                            .ar_sd = limit / 2, .event_prob = 1,
                            .event_scale = 0, .initial_value = limit)
stopifnot(is.finite(closed$residual_y), is.infinite(closed$trend + closed$residual_y),
          identical(closed$y, 0), identical(closed$cum_sum_y, limit))
nonfinite <- data.frame(walk_number = 1L, step_number = 1:3, y = c(Inf, -Inf, NA_real_))
stopifnot(
  identical(add_event_gates(nonfinite, .event_prob = 1, .event_scale = 0)$gated_y,
            rep(0, 3)),
  identical(add_event_gates(nonfinite, .event_prob = 0, .event_scale = 0)$gated_y,
            nonfinite$y)
)

# The modifier adds aligned values to an existing walk without replacing data.
original <- random_elephant_walk(2, 5, .dimensions = 3)
set.seed(26)
gated <- add_event_gates(original, .event_prob = 0.5, .event_scale = 0)
set.seed(26)
multiplier <- 1 - stats::rbinom(nrow(original), 1L, 0.5)
stopifnot(identical(as.list(gated[names(original)]), as.list(original)),
          identical(attr(gated, "fns"), attr(original, "fns")),
          identical(gated$event_multiplier, multiplier))
for (axis in c("x", "y", "z")) {
  stopifnot(identical(gated[[paste0("gated_", axis)]], original[[axis]] * multiplier))
}
stopifnot(identical(add_event_gates(first, .event_prob = 0)$gated_y, first$y),
          nrow(add_event_gates(original[0, ])) == 0L)

expect_error <- function(expr, argument) {
  err <- tryCatch(expr, error = identity)
  stopifnot(inherits(err, "error"), grepl(argument, conditionMessage(err), fixed = TRUE))
}
expect_error(cointegrated_walk(.num_walks = 2.5), ".num_walks")
expect_error(cointegrated_walk(.n = NA), ".n")
expect_error(cointegrated_walk(.trend_sd = -1), ".trend_sd")
expect_error(cointegrated_walk(.ar_phi = 1), ".ar_phi")
expect_error(cointegrated_walk(.ar_sd = Inf), ".ar_sd")
expect_error(cointegrated_walk(.event_prob = 1.1), ".event_prob")
expect_error(cointegrated_walk(.event_scale = -1), ".event_scale")
expect_error(cointegrated_walk(.initial_value = c(0, 1)), ".initial_value")
expect_error(cointegrated_walk(.dimensions = 4), ".dimensions")
expect_error(cointegrated_walk(.n = 3, .trend = 1:2), ".trend")
expect_error(cointegrated_walk(.n = 3, .trend = c(0, NA, 1)), ".trend")
expect_error(cointegrated_walk(.n = 3, .trend = matrix(1:3)), ".trend")
expect_error(add_event_gates(original, .event_prob = NA), ".event_prob")
expect_error(add_event_gates(original, .event_scale = Inf), ".event_scale")
expect_error(add_event_gates(original, .event_scale = -1), ".event_scale")
expect_error(add_event_gates(data.frame(y = 1)), "walk_number")
expect_error(add_event_gates(dplyr::select(original, walk_number, step_number)), "axis")
expect_error(add_event_gates(gated), "event_multiplier")
