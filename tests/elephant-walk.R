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
  identical(names(first), c("walk_number", "step_number", "step", "y")),
  identical(first$walk_number, factor(1:3)),
  identical(first$step_number, rep(1L, 3)),
  all(first$step == -1),
  all(first$y == 9)
)

# Reversing a uniformly selected past step can select either of the first two.
set.seed(326)
history <- random_elephant_walk(.num_walks = 4000, .n = 3,
                                .memory_prob = 0, .initial_bias = 1)
by_step <- split(history$step, history$step_number)
stopifnot("three steps per walk" = length(by_step) == 3L)
stopifnot(
  all(by_step[[1L]] == 1L),
  all(by_step[[2L]] == -1L),
  abs(mean(by_step[[3L]] == 1L) - 0.5) < 0.04
)

# Independent axes follow the same copy rule and report their own positions.
for (dimensions in 2:3) {
  axes <- c("x", "y", "z")[seq_len(dimensions)]
  step_cols <- paste0("step_", axes)
  set.seed(743)
  spatial <- random_elephant_walk(.num_walks = 100, .n = 6,
                                  .memory_prob = 1, .initial_value = 4,
                                  .dimensions = dimensions)
  stopifnot(identical(names(spatial), c("walk_number", "step_number", step_cols, axes)))
  first_rows <- spatial$step_number == 1L
  directions <- as.matrix(spatial[first_rows, step_cols])
  stopifnot(
    all(directions %in% c(-1L, 1L)),
    all(apply(directions, 2, function(axis) length(unique(axis)) == 2L)),
    any(directions[, 1L] != directions[, dimensions])
  )
  for (axis in axes) {
    increments <- spatial[[paste0("step_", axis)]]
    initial_steps <- increments[first_rows]
    stopifnot(
      all(increments == rep(initial_steps, each = 6L)),
      all(spatial[[axis]] == 4 + spatial$step_number * increments)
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
