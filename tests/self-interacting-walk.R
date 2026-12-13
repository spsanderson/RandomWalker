library(RandomWalker)

# Reproduce the issue prototype with a seeded sequence of draws.
prototype_walk <- function(draws, weight, initial_value) {
  positions <- rep(initial_value, length(draws) + 1L)
  for (i in seq_along(draws)) {
    current <- positions[i]
    visited <- positions[seq_len(i)]
    left <- if ((current - 1) %in% visited) weight else 1 - weight
    right <- if ((current + 1) %in% visited) weight else 1 - weight
    positions[i + 1L] <- current + if (draws[i] < right / (left + right)) 1 else -1
  }
  positions
}

set.seed(334)
expected <- prototype_walk(stats::runif(49), weight = 0.7, initial_value = -4)
set.seed(334)
stopifnot("self_interacting_walk is exported" = "self_interacting_walk" %in%
            getNamespaceExports("RandomWalker"))
walk <- self_interacting_walk(1, 50, .bias_visited = 0.7, .initial_value = -4)
stopifnot(identical(walk$y, expected), identical(walk$step_number, 1:50))

# Splitting a seeded simulation into batches preserves paths and RNG state.
for (dimensions in 1:3) {
  axes <- list("y", c("x", "y"), c("x", "y", "z"))[[dimensions]]
  set.seed(335)
  combined <- self_interacting_walk(5, 40, .dimensions = dimensions)
  next_draw <- stats::runif(1)
  set.seed(335)
  first <- self_interacting_walk(2, 40, .dimensions = dimensions)
  second <- self_interacting_walk(3, 40, .dimensions = dimensions)
  stopifnot(
    identical(names(combined)[seq_along(axes) + 2L], axes),
    identical(combined$walk_number, factor(rep(1:5, each = 40))),
    identical(combined$step_number, rep(1:40, 5)),
    identical(stats::runif(1), next_draw)
  )
  for (axis in axes) {
    stopifnot(identical(combined[[axis]], c(first[[axis]], second[[axis]])))
  }
  if (dimensions > 1L) {
    stopifnot(!identical(combined$x, combined$y))
  }
}

# Cumulative statistics reset for each walk and use the unmodified positions.
walks <- self_interacting_walk(2, 20, .initial_value = 3, .dimensions = 3)
stopifnot(identical(attr(walks, "periods"), 20L),
          identical(attr(walks, "dimensions"), 3L),
          identical(attr(walks, "fns"), "self_interacting_walk"))
for (walk_id in levels(walks$walk_number)) {
  one_walk <- walks[walks$walk_number == walk_id, ]
  for (axis in c("x", "y", "z")) {
    values <- one_walk[[axis]]
    stopifnot(
      values[1L] == 3,
      identical(one_walk[[paste0("cum_sum_", axis)]], 3 + cumsum(values)),
      identical(one_walk[[paste0("cum_prod_", axis)]], 3 * cumprod(1 + values)),
      identical(one_walk[[paste0("cum_min_", axis)]], 3 + cummin(values)),
      identical(one_walk[[paste0("cum_max_", axis)]], 3 + cummax(values)),
      isTRUE(all.equal(one_walk[[paste0("cum_mean_", axis)]],
                       3 + cumsum(values) / seq_along(values)))
    )
  }
}

set.seed(1)
long_walk <- self_interacting_walk(1, 300, .bias_visited = 0)
stopifnot(identical(long_walk$y, as.numeric(0:299)),
          is.infinite(tail(cumprod(1 + long_walk$y), 1L)),
          identical(long_walk$cum_prod_y, rep(0, 300)))

# Boundary biases and single-point walks have defined behavior.
set.seed(1)
trapped <- self_interacting_walk(1, 9, .bias_visited = 1)
stopifnot(identical(trapped$y, rep(c(0, 1), length.out = 9)))
set.seed(336)
unchanged_seed <- .Random.seed
start <- self_interacting_walk(2, 1, .initial_value = -2)
stopifnot(identical(start$y, c(-2, -2)), identical(.Random.seed, unchanged_seed))

# The weight argument from the issue prototype gives the same simulation.
set.seed(334)
prototype_args <- self_interacting_walk(1, 50, .weight_visited = 0.7, .initial_value = -4)
stopifnot(identical(prototype_args, walk))

fails <- function(expr, message) {
  result <- tryCatch(force(expr), error = conditionMessage)
  stopifnot(is.character(result), grepl(message, result, fixed = TRUE))
}

set.seed(337)
unchanged_seed <- .Random.seed
fails(self_interacting_walk(.num_walks = 1.5), ".num_walks must be a positive integer")
fails(self_interacting_walk(.n = 0), ".n must be a positive integer")
fails(self_interacting_walk(.n = c(1, 2)), ".n must be a positive integer")
fails(self_interacting_walk(.bias_visited = Inf), ".bias_visited must be between 0 and 1")
fails(self_interacting_walk(.weight_visited = -1), ".weight_visited must be between 0 and 1")
fails(self_interacting_walk(.bias_visited = 0.6, .weight_visited = 0.7),
      "Supply only one of .bias_visited and .weight_visited")
fails(self_interacting_walk(.initial_value = 0.5), ".initial_value must be a finite integer")
fails(self_interacting_walk(.n = 2, .initial_value = 2^53), ".initial_value is too large")
fails(self_interacting_walk(.dimensions = 4), ".dimensions must be 1, 2, or 3")
stopifnot(identical(.Random.seed, unchanged_seed))
