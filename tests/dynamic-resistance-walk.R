library(RandomWalker)

# Seeded path and next draw from the 1D prototype in issue #343.
set.seed(343)
walk <- dynamic_resistance_walk(1, 30, .alpha = 0.43, .beta = 0.82, .initial_value = -3)
stopifnot(
  identical(walk$y, c(-3, -4, -3, -4, -3, -4, -3, -4, -5, -4,
                      -5, -4, -5, -4, -3, -4, -3, -4, -5, -4,
                      -5, -4, -5, -4, -5, -4, -5, -6, -7, -6)),
  isTRUE(all.equal(stats::runif(1), 0.955669287592173))
)

# Independent axes are drawn in walk order, including across batch boundaries.
for (dimensions in 1:3) {
  axes <- list("y", c("x", "y"), c("x", "y", "z"))[[dimensions]]
  set.seed(344)
  combined <- dynamic_resistance_walk(5, 40, .dimensions = dimensions)
  next_draw <- stats::runif(1)
  set.seed(344)
  first <- dynamic_resistance_walk(2, 40, .dimensions = dimensions)
  second <- dynamic_resistance_walk(3, 40, .dimensions = dimensions)
  stopifnot(
    identical(names(combined)[2L + seq_along(axes)], axes),
    identical(combined$walk_number, factor(rep(1:5, each = 40))),
    identical(combined$step_number, rep(1:40, 5)),
    identical(stats::runif(1), next_draw)
  )
  for (axis in axes) {
    stopifnot(identical(combined[[axis]], c(first[[axis]], second[[axis]])))
  }
  if (dimensions > 1) stopifnot(!identical(combined$x, combined$y))
}

# Each cumulative statistic uses positions and resets at walk boundaries.
set.seed(345)
walks <- dynamic_resistance_walk(2, 12, .initial_value = 3, .dimensions = 3)
for (path in split(walks, walks$walk_number)) {
  for (axis in c("x", "y", "z")) {
    values <- path[[axis]]
    stopifnot(
      values[1] == 3, all(abs(diff(values)) == 1),
      identical(path[[paste0("cum_sum_", axis)]], 3 + cumsum(values)),
      identical(path[[paste0("cum_prod_", axis)]], 3 * cumprod(1 + values)),
      identical(path[[paste0("cum_min_", axis)]], 3 + cummin(values)),
      identical(path[[paste0("cum_max_", axis)]], 3 + cummax(values)),
      isTRUE(all.equal(path[[paste0("cum_mean_", axis)]],
                       3 + cumsum(values) / seq_along(values)))
    )
  }
}

# Preserve the simulation settings for downstream summaries of long paths.
set.seed(31)
long <- dynamic_resistance_walk(1, 300, .alpha = 0.99, .beta = 0.95)
stopifnot(
  any(is.infinite(cumprod(1 + long$y))),
  identical(long$cum_prod_y, numeric(300)),
  identical(attr(long, "fns"), "dynamic_resistance_walk"),
  identical(attr(long, "num_walks"), 1L), identical(attr(long, "n"), 300L),
  identical(attr(long, "periods"), 300L), identical(attr(long, "dimensions"), 1L),
  attr(long, "alpha") == 0.99, attr(long, "beta") == 0.95,
  identical(attr(long, "initial_value"), 0)
)

# Reject invalid inputs before drawing. One row requires no jumps.
set.seed(346)
before <- .Random.seed
start <- dynamic_resistance_walk(2, 1, .initial_value = -2, .dimensions = 2)
stopifnot(identical(start$x, c(-2, -2)), identical(start$x, start$y),
          identical(.Random.seed, before))

fails <- function(expr, argument) {
  error <- tryCatch(force(expr), error = conditionMessage)
  stopifnot(is.character(error), grepl(argument, error, fixed = TRUE))
}
invalid <- list(.alpha = list(0, 1, NA, Inf, -1, c(0.2, 0.5)),
                .beta = list(0, 1, 1.5, NaN, "0.7"),
                .num_walks = list(0, 1.5, NA, 2^31),
                .n = list(0, -1, Inf, 2^31, 2.1),
                .initial_value = list(0.5, NA, Inf, 2^53, -2^53),
                .dimensions = list(0, 4, NA, "1", 1:2))
for (argument in names(invalid)) {
  for (value in invalid[[argument]]) {
    args <- list(.num_walks = 1, .n = 2)
    args[[argument]] <- value
    fails(do.call(dynamic_resistance_walk, args), argument)
    stopifnot(identical(.Random.seed, before))
  }
}

# With tiny alpha and ordinary lifetimes every hold in this seed outlasts
# both edges. The smaller resistance determines the direction at each jump.
set.seed(347)
directions <- replicate(25, {
  draws <- stats::runif(4)
  stats::rexp(1)
  stats::runif(1)
  if (draws[3] < draws[1]) 1 else -1
})
set.seed(347)
extreme <- dynamic_resistance_walk(1, 26, .alpha = 1e-300)
stopifnot(identical(diff(extreme$y), directions))

# Average squared differences at observation lags, separately by walk.
paths <- data.frame(walk_number = rep(1:2, c(4, 2)),
                    step_number = c(4, 2, 1, 3, 1, 2),
                    y = c(2, 1, 0, 4, -10, -8))
moments <- increment_second_moment(paths, .lags = c(1, 2))
stopifnot(
  identical(moments$walk_number, c(1L, 1L, 2L, 2L)),
  identical(moments$lag, c(1L, 2L, 1L, 2L)),
  identical(moments$second_moment, c(14 / 3, 17 / 2, 4, NA_real_))
)

# Choose an axis for multidimensional paths. One-step jumps have magnitude one.
for (axis in c("x", "y", "z")) {
  summary <- increment_second_moment(walks, .axis = axis)
  stopifnot(identical(summary$walk_number, factor(1:2)),
            identical(summary$second_moment, c(1, 1)))
}

# A single large squared difference can overflow before averaging.
large <- data.frame(walk_number = 1, step_number = 1:5, y = c(0, rep(2e154, 4)))
stopifnot(isTRUE(all.equal(increment_second_moment(large)$second_moment, 1e308)))

# Require meaningful lag windows and unambiguous observations.
for (lag in list(0, -1, 1.5, 2^31, NA, Inf, numeric(), "1", c(1, 1))) {
  fails(increment_second_moment(paths, lag), ".lags")
}
fails(increment_second_moment(paths, .axis = "x"), ".axis")
fails(increment_second_moment(paths[-1]), "walk_number")
fails(increment_second_moment(transform(paths, walk_number = NA)), "walk_number")
fails(increment_second_moment(transform(paths, step_number = 1)), "step_number")
fails(increment_second_moment(transform(paths, step_number = Inf)), "step_number")
fails(increment_second_moment(transform(paths, y = NA_real_)), "y")
