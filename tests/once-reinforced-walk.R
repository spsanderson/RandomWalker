library(RandomWalker)

# Recompute the issue #345 transition probabilities directly from the path.
reference_walk <- function(n, d, reinforce) {
  moves <- diag(d)[rep(seq_len(d), each = 2L), , drop = FALSE] * c(-1, 1)
  path <- matrix(0, n, d)
  edges <- character(n)
  for (i in seq_len(n - 1L)) {
    candidates <- sweep(moves, 2L, path[i, ], "+")
    from <- paste(path[i, ], collapse = ",")
    keys <- apply(candidates, 1L, function(to) {
      paste(sort(c(from, paste(to, collapse = ","))), collapse = "|")
    })
    pick <- sample.int(2L * d, 1L, prob = 1 + reinforce * (keys %in% edges))
    path[i + 1L, ] <- candidates[pick, ]
    edges[i] <- keys[pick]
  }
  list(distance = sqrt(rowSums(path^2)), revisits = cumsum(duplicated(path)))
}

# A crossed edge has the same fixed boost in either direction, even after reuse.
for (d in c(1L, 2L, 4L, 5L)) {
  set.seed(345)
  expected <- reference_walk(60, d, 3)
  set.seed(345)
  walk <- once_reinforced_walk(1, 60, .dim = d, .reinforce = 3)
  stopifnot(identical(walk$y, expected$distance),
            identical(walk$cum_revisits, expected$revisits))
}

# Each output axis is an independent lattice walk with its own past range.
for (dimensions in 1:3) {
  axes <- switch(dimensions, "y", c("x", "y"), c("x", "y", "z"))
  set.seed(345)
  walks <- once_reinforced_walk(2, 20, .dimensions = dimensions)
  stopifnot(
    inherits(walks, "tbl_df"), !inherits(walks, "grouped_df"),
    identical(walks$walk_number, factor(rep(1:2, each = 20))),
    identical(walks$step_number, rep(1:20, 2)),
    identical(intersect(names(walks), c("x", "y", "z")), axes)
  )
  set.seed(345)
  for (id in 1:2) {
    for (axis in axes) {
      expected <- reference_walk(20, 4L, 0.2)
      count <- if (dimensions == 1) "cum_revisits" else paste0("cum_revisits_", axis)
      rows <- walks$walk_number == id
      stopifnot(identical(walks[[axis]][rows], expected$distance),
                identical(walks[[count]][rows], expected$revisits))
    }
  }
}

# Cumulative features use the generated distances and restart for each walk.
set.seed(345)
offset <- once_reinforced_walk(2, 20, .dimensions = 3, .initial_value = -2)
for (walk in split(offset, offset$walk_number)) {
  for (axis in c("x", "y", "z")) {
    values <- walk[[axis]]
    stopifnot(identical(values, walks[[axis]][walks$walk_number == walk$walk_number[1]]))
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

# The initial multiplier applies before a long unscaled product overflows.
for (start in c(0, 1e-200)) {
  set.seed(345)
  long <- once_reinforced_walk(1, 600, .initial_value = start)
  overflow <- which(is.infinite(cumprod(1 + long$y)))[1]
  expected <- Reduce(`*`, 1 + long$y[seq_len(overflow)], init = start, accumulate = TRUE)[-1]
  stopifnot(is.finite(expected[overflow]),
            isTRUE(all.equal(long$cum_prod_y[seq_len(overflow)], expected)))
  if (start == 0) stopifnot(all(long$cum_prod_y == 0))
}

# Downstream helpers need the series count separately from the lattice dimension.
stopifnot(
  identical(attr(offset, "fns"), "once_reinforced_walk"),
  identical(attr(offset, "n"), 20L), identical(attr(offset, "periods"), 20L),
  identical(attr(offset, "num_walks"), 2L), identical(attr(offset, "dimensions"), 3L),
  identical(attr(offset, "lattice_dim"), 4L), attr(offset, "reinforce") == 0.2,
  attr(offset, "initial_value") == -2,
  identical(summarize_walks(offset, y)$dimensions, 3L)
)

# Reject invalid parameters before consuming any random numbers.
bad_inputs <- list(
  .num_walks = list(0, 1.5, NA, Inf, "2"),
  .n = list(-1, 0, 2.5, NULL, 2^31),
  .dim = list(0, 1.5, NA_real_, 2^30, 1:2),
  .reinforce = list(-0.1, Inf, NA_real_, 1:2, "1"),
  .initial_value = list(NaN, -Inf, TRUE, matrix(1)),
  .dimensions = list(0, 1.5, 4, "1", 1:2)
)
set.seed(345)
before <- .Random.seed
for (argument in names(bad_inputs)) {
  for (value in bad_inputs[[argument]]) {
    args <- list(.num_walks = 1, .n = 5)
    args[argument] <- list(value)
    error <- tryCatch(do.call(once_reinforced_walk, args), error = identity)
    stopifnot(inherits(error, "error"),
              grepl(argument, conditionMessage(error), fixed = TRUE),
              identical(.Random.seed, before))
  }
}

# A one-row path starts at the origin without drawing, even in high dimensions.
origin <- once_reinforced_walk(2, 1, .dim = 5001, .reinforce = 0)
stopifnot(identical(origin$y, c(0, 0)), identical(origin$cum_revisits, c(0L, 0L)),
          identical(.Random.seed, before))

# The exported generator preserves the seeded stream across adaptive batches.
stopifnot("once_reinforced_walk" %in% getNamespaceExports("RandomWalker"))
set.seed(345)
batched <- adaptive_walk(once_reinforced_walk, .n = 20, .dim = 3, .dimensions = 2,
                         .pilot_walks = 3, .max_walks = 5, .se_target = 1e-170)
after_batches <- .Random.seed
set.seed(345)
direct <- once_reinforced_walk(5, 20, .dim = 3, .dimensions = 2)
pilot_sd <- stats::sd(direct$y[direct$step_number == 20][1:3])
stopifnot(identical(batched$x, direct$x), identical(batched$y, direct$y),
          identical(batched$walk_number, direct$walk_number),
          identical(.Random.seed, after_batches),
          identical(attr(batched, "adaptive_n_walks"), 5L),
          isTRUE(all.equal(attr(batched, "estimated_se"), pilot_sd / sqrt(5))))
