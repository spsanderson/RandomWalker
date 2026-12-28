library(RandomWalker)

# A no-argument call uses a two-node graph with equal stay and move weights.
set.seed(342)
default_walks <- random_graph_walk()
set.seed(342)
stopifnot(
  nrow(default_walks) == 2500L,
  identical(default_walks, random_graph_walk(matrix(1, 2, 2)))
)

# The first observation follows one transition. Node 3 has no outgoing edge.
chain <- rbind(c(0, 2, 0), c(0, 0, 3), c(0, 0, 0))
for (dimensions in 1:3) {
  axes <- switch(dimensions, "y", c("x", "y"), c("x", "y", "z"))
  paths <- random_graph_walk(chain, .num_walks = 2, .n = 4, .dimensions = dimensions)
  stopifnot(
    inherits(paths, "tbl_df"), !inherits(paths, "grouped_df"),
    identical(paths$walk_number, factor(rep(1:2, each = 4))),
    identical(paths$step_number, rep(1:4, 2)),
    identical(intersect(names(paths), c("x", "y", "z")), axes),
    identical(attr(paths, "fns"), "random_graph_walk"),
    identical(attr(paths, "dimensions"), dimensions),
    identical(attr(paths, "n"), 4L)
  )
  for (axis in axes) {
    stopifnot(identical(paths[[axis]], rep(c(2L, 3L, 3L, 3L), 2)))
  }
}

# Check each transition against independent uniform draws in walk/axis order.
weighted <- rbind(c(1, 3), c(2, 1))
simulate <- function(n) {
  random_graph_walk(weighted, .num_walks = n, .n = 12, .dimensions = 3, .start_node = 2)
}
set.seed(342)
whole <- simulate(3)
after <- .Random.seed
set.seed(342)
for (id in 1:3) {
  for (axis in c("x", "y", "z")) {
    node <- 2L
    draws <- runif(12)
    for (i in 1:12) {
      node <- if (draws[i] < c(1/4, 2/3)[node]) 1L else 2L
      stopifnot(whole[[axis]][(id - 1) * 12 + i] == node)
    }
  }
}
set.seed(342)
parts <- dplyr::bind_rows(simulate(1), simulate(2))
stopifnot(identical(after, .Random.seed))
for (axis in c("x", "y", "z")) {
  stopifnot(identical(whole[[axis]], parts[[axis]]))
}

# Running statistics use visited indices and restart for each walk.
paths <- random_graph_walk(chain, .num_walks = 2, .n = 4, .dimensions = 3,
                           .initial_value = 2)
for (axis in c("x", "y", "z")) {
  visits <- c(2, 3, 3, 3)
  expected <- list(sum = 2 + cumsum(visits), prod = 2 * cumprod(1 + visits),
                   min = 2 + cummin(visits), max = 2 + cummax(visits),
                   mean = 2 + cumsum(visits) / 1:4)
  for (stat in names(expected)) {
    column <- paste("cum", stat, axis, sep = "_")
    stopifnot(isTRUE(all.equal(paths[[column]], rep(expected[[stat]], 2))))
  }
}

# The unscaled product would overflow after 1023 steps.
zero <- random_graph_walk(matrix(1), 1, 1100)
small <- random_graph_walk(matrix(1), 1, 1100, .initial_value = 2^-1000)
stopifnot(all(zero$cum_prod_y == 0), small$cum_prod_y[1100] == 2^100)

# Validate before drawing, including when the start lies outside the graph.
set.seed(342)
before <- .Random.seed
invalid <- list(.adj_mat = matrix(-1), .num_walks = 1.2, .n = 0,
                .start_node = 4, .initial_value = Inf, .dimensions = c(1, 2))
for (argument in names(invalid)) {
  args <- list(.adj_mat = chain, .num_walks = 1, .n = 2)
  args[[argument]] <- invalid[[argument]]
  message <- tryCatch({ do.call(random_graph_walk, args); "" }, error = conditionMessage)
  stopifnot(grepl(argument, message, fixed = TRUE), identical(before, .Random.seed))
}

# Integer and double weights with the same proportions give the same paths.
set.seed(342)
reference <- random_graph_walk(matrix(1, 2, 2), 1, 20)
for (weight in list(.Machine$integer.max, .Machine$double.xmax)) {
  set.seed(342)
  scaled <- random_graph_walk(matrix(weight, 2, 2), 1, 20)
  stopifnot(identical(reference$y, scaled$y))
}
