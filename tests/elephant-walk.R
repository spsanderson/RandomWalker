library(RandomWalker)

# A walk of one step starts with the direction selected by the initial bias.
stopifnot(
  "random_elephant_walk must be exported" =
    "random_elephant_walk" %in% getNamespaceExports("RandomWalker")
)
first <- random_elephant_walk(.num_walks = 3, .n = 1, .initial_bias = 0,
                              .initial_value = 10)
stopifnot(
  inherits(first, "tbl_df"),
  identical(names(first), c("walk_number", "step_number", "y", "cum_sum_y",
                            "cum_prod_y", "cum_min_y", "cum_max_y", "cum_mean_y")),
  identical(first$walk_number, factor(1:3)),
  identical(first$step_number, rep(1L, 3)),
  all(first$y == -1L),
  all(first$cum_sum_y == 9),
  all(first$cum_prod_y == 0)
)

# Reversing a uniformly selected past step can select either of the first two.
set.seed(326)
history <- random_elephant_walk(.num_walks = 4000, .n = 3,
                                .memory_prob = 0, .initial_bias = 1)
by_step <- split(history$y, history$step_number)
stopifnot("three steps per walk" = length(by_step) == 3L)
stopifnot(
  all(by_step[[1L]] == 1L),
  all(by_step[[2L]] == -1L),
  abs(mean(by_step[[3L]] == 1L) - 0.5) < 0.04
)

# Independent axes follow the same copy rule and report their own positions.
for (dimensions in 2:3) {
  axes <- c("x", "y", "z")[seq_len(dimensions)]
  stats <- c("cum_sum_", "cum_prod_", "cum_min_", "cum_max_", "cum_mean_")
  cum_cols <- unlist(lapply(axes, function(axis) paste0(stats, axis)))
  set.seed(743)
  spatial <- random_elephant_walk(.num_walks = 100, .n = 6,
                                  .memory_prob = 1, .initial_value = 4,
                                  .dimensions = dimensions)
  stopifnot(identical(names(spatial), c("walk_number", "step_number", axes, cum_cols)))
  first_rows <- spatial$step_number == 1L
  directions <- as.matrix(spatial[first_rows, axes])
  stopifnot(
    all(directions %in% c(-1L, 1L)),
    all(apply(directions, 2, function(axis) length(unique(axis)) == 2L)),
    any(directions[, 1L] != directions[, dimensions])
  )
  for (axis in axes) {
    increments <- spatial[[axis]]
    initial_steps <- increments[first_rows]
    stopifnot(
      all(increments == rep(initial_steps, each = 6L)),
      all(spatial[[paste0("cum_sum_", axis)]] == 4 + spatial$step_number * increments)
    )
  }
}

# Standard walk attributes describe the simulation.
stopifnot(
  "dimension metadata" = identical(attr(spatial, "dimensions"), 3L),
  identical(attr(spatial, "fns"), "random_elephant_walk"),
  identical(attr(spatial, "num_walks"), 100L),
  identical(attr(spatial, "n"), 6L),
  identical(attr(spatial, "periods"), 6L),
  identical(attr(spatial, "initial_value"), 4),
  identical(attr(spatial, "memory_prob"), 1),
  identical(attr(spatial, "initial_bias"), 0.5)
)

# Mixed steps exercise all five statistics and their reset at each new walk.
set.seed(123)
mixed <- random_elephant_walk(3, 10, .memory_prob = 0, .initial_bias = 1,
                              .initial_value = 2.5, .dimensions = 3)
stopifnot(!dplyr::is_grouped_df(mixed))
for (walk in split(mixed, mixed$walk_number)) {
  for (axis in c("x", "y", "z")) {
    steps <- walk[[axis]]
    stopifnot(
      all(steps %in% c(-1L, 1L)),
      all(walk[[paste0("cum_sum_", axis)]] == 2.5 + cumsum(steps)),
      all(walk[[paste0("cum_prod_", axis)]] == 2.5 * cumprod(1 + steps)),
      all(walk[[paste0("cum_min_", axis)]] == 2.5 + cummin(steps)),
      all(walk[[paste0("cum_max_", axis)]] == 2.5 + cummax(steps)),
      all(walk[[paste0("cum_mean_", axis)]] == 2.5 + cumsum(steps) / seq_along(steps))
    )
  }
}

# Invalid parameters identify the offending argument before drawing steps.
invalid <- list(.memory_prob = 1.1, .initial_bias = -0.1, .num_walks = 0,
                .n = 1.5, .initial_value = Inf, .dimensions = 4)
seed_before <- .Random.seed
for (argument in names(invalid)) {
  error <- tryCatch(do.call(random_elephant_walk, invalid[argument]), error = identity)
  stopifnot(
    "invalid argument must raise an error" = inherits(error, "error"),
    grepl(argument, conditionMessage(error), fixed = TRUE)
  )
}
stopifnot(identical(.Random.seed, seed_before))

# A zero starting product stays zero even after 2^1024 would overflow.
long_walk <- random_elephant_walk(1, 1100, .memory_prob = 1, .initial_bias = 1)
wrapped <- adaptive_walk(random_elephant_walk, .n = 1100, .pilot_walks = 2,
                         .memory_prob = 1, .initial_bias = 1)
stopifnot(all(long_walk$cum_prod_y == 0), all(wrapped$cum_prod_y == 0))
